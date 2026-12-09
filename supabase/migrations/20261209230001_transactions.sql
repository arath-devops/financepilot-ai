-- =====================================================================
-- Fase 4 · Movimientos: captura manual, transferencias y saldos
-- =====================================================================

-- Los movimientos manuales no traen hash del banco: uno aleatorio basta.
alter table public.transactions
  alter column dedupe_hash set default gen_random_uuid()::text,
  -- Transferencias: dos filas (salida y entrada) con el mismo transfer_group.
  add column transfer_group uuid,
  add column transfer_in boolean,
  add constraint transactions_transfer_shape check (
    (direction = 'transfer') = (transfer_group is not null and transfer_in is not null)
  );
create index transactions_transfer_group_idx on public.transactions (transfer_group)
  where transfer_group is not null;

-- Importe con signo desde el punto de vista de la cuenta (entra +, sale -).
create or replace function public.tx_signed_amount(
  p_direction public.tx_direction, p_transfer_in boolean, p_amount numeric
) returns numeric language sql immutable set search_path = '' as $$
  select case
    when p_direction = 'income' then p_amount
    when p_direction = 'expense' then -p_amount
    when p_transfer_in then p_amount
    else -p_amount
  end
$$;

-- ---------------------------------------------------------------------
-- Saldos: los movimientos manuales ajustan current_balance.
-- Los importados (import_job_id) no: el estado de cuenta trae su propio saldo.
-- En tarjetas y préstamos el saldo es lo que se debe, así que el signo se invierte.
-- ---------------------------------------------------------------------
create or replace function private.apply_balance(p_account uuid, p_delta numeric)
returns void language sql security definer set search_path = '' as $$
  update public.accounts a
     set current_balance = a.current_balance
       + case when a.type in ('credit_card', 'loan') then -p_delta else p_delta end
   where a.id = p_account and p_delta <> 0
$$;

create or replace function private.tx_update_balance()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if tg_op in ('UPDATE', 'DELETE') and old.import_job_id is null then
    perform private.apply_balance(old.account_id,
      -public.tx_signed_amount(old.direction, old.transfer_in, old.amount));
  end if;
  if tg_op in ('INSERT', 'UPDATE') and new.import_job_id is null then
    perform private.apply_balance(new.account_id,
      public.tx_signed_amount(new.direction, new.transfer_in, new.amount));
  end if;
  return null;
end $$;
create trigger transactions_balance
  after insert or delete or update of account_id, amount, direction, transfer_in, import_job_id
  on public.transactions for each row execute function private.tx_update_balance();

-- Borrar un lado de una transferencia borra el otro.
create or replace function private.tx_delete_transfer_peer()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if old.transfer_group is not null then
    delete from public.transactions t
     where t.transfer_group = old.transfer_group and t.id <> old.id;
  end if;
  return null;
end $$;
create trigger transactions_transfer_peer after delete on public.transactions
  for each row when (pg_trigger_depth() = 0) execute function private.tx_delete_transfer_peer();

-- ---------------------------------------------------------------------
-- Transferencia entre dos cuentas del mismo hogar. security invoker: la RLS
-- de transactions decide si el usuario puede escribir en ambas cuentas.
-- ---------------------------------------------------------------------
create or replace function public.create_transfer(
  p_from uuid, p_to uuid, p_amount numeric, p_posted_at date, p_description text,
  p_to_amount numeric default null
) returns uuid language plpgsql security invoker set search_path = '' as $$
declare
  v_group uuid := gen_random_uuid();
  v_from public.accounts;
  v_to public.accounts;
begin
  if p_from = p_to then
    raise exception 'source and destination must differ' using errcode = 'check_violation';
  end if;
  select * into v_from from public.accounts where id = p_from;
  select * into v_to from public.accounts where id = p_to;
  if v_from.id is null or v_to.id is null or v_from.household_id <> v_to.household_id then
    raise exception 'accounts not found in the same household' using errcode = 'no_data_found';
  end if;

  insert into public.transactions
    (household_id, account_id, created_by, posted_at, description_raw, direction, amount, currency,
     category_id, category_source, transfer_group, transfer_in, reviewed)
  values
    (v_from.household_id, v_from.id, (select auth.uid()), p_posted_at, p_description, 'transfer',
     p_amount, v_from.currency,
     (select id from public.categories where slug = 'transferencias' and household_id is null),
     'user', v_group, false, true),
    (v_to.household_id, v_to.id, (select auth.uid()), p_posted_at, p_description, 'transfer',
     -- Entre monedas distintas el usuario indica cuánto llegó; si no, se convierte.
     coalesce(p_to_amount,
              round(p_amount * coalesce(public.fx_rate(v_from.currency, v_to.currency, p_posted_at), 1), 2)),
     v_to.currency,
     (select id from public.categories where slug = 'transferencias' and household_id is null),
     'user', v_group, true, true);
  return v_group;
end $$;
revoke all on function public.create_transfer(uuid, uuid, numeric, date, text, numeric) from public, anon;
grant execute on function public.create_transfer(uuid, uuid, numeric, date, text, numeric)
  to authenticated, service_role;
revoke all on function public.tx_signed_amount(public.tx_direction, boolean, numeric) from public, anon;
grant execute on function public.tx_signed_amount(public.tx_direction, boolean, numeric)
  to authenticated, service_role;
revoke all on function private.apply_balance(uuid, numeric) from public, anon, authenticated;

-- ---------------------------------------------------------------------
-- Vista para la lista: movimiento + cuenta + categoría, con importe con signo.
-- security_invoker: hereda la RLS de transactions (cuentas privadas incluidas).
-- ---------------------------------------------------------------------
create or replace view public.v_transactions
with (security_invoker = true) as
select
  t.id, t.household_id, t.account_id, a.name as account_name, a.type as account_type,
  t.posted_at, t.description_raw, t.concept, t.merchant_normalized, t.direction,
  t.amount, t.currency,
  public.tx_signed_amount(t.direction, t.transfer_in, t.amount) as signed_amount,
  round(public.tx_signed_amount(t.direction, t.transfer_in, t.amount) * t.fx_rate, 2) as signed_amount_base,
  t.category_id, c.name as category_name, c.slug as category_slug, c.icon as category_icon,
  c.color as category_color, t.category_source, t.notes, t.reviewed,
  t.transfer_group, t.transfer_in, t.import_job_id, t.created_by, t.created_at
from public.transactions t
join public.accounts a on a.id = t.account_id
left join public.categories c on c.id = t.category_id;

revoke all on public.v_transactions from anon, authenticated;
grant select on public.v_transactions to authenticated, service_role;
