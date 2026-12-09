-- =====================================================================
-- Fase 3 · Hogar, cuentas y monedas
-- =====================================================================

-- Saldos por cuenta convertidos a la moneda base del hogar.
-- security_invoker: respeta la RLS de accounts (las privadas sólo las ve su dueño).
create or replace view public.v_account_balances
with (security_invoker = true) as
select
  a.id,
  a.household_id,
  a.owner_id,
  a.institution_id,
  a.name,
  a.type,
  a.currency,
  a.current_balance,
  a.credit_limit,
  a.last4,
  a.visibility,
  a.is_active,
  h.base_currency,
  coalesce(public.fx_rate(a.currency, h.base_currency, current_date), 1) as fx_rate,
  round(a.current_balance * coalesce(public.fx_rate(a.currency, h.base_currency, current_date), 1), 2) as balance_base,
  -- Para patrimonio: tarjetas y préstamos restan.
  round(
    case when a.type in ('credit_card', 'loan') then -abs(a.current_balance) else a.current_balance end
    * coalesce(public.fx_rate(a.currency, h.base_currency, current_date), 1), 2) as net_worth_base,
  a.created_at
from public.accounts a
join public.households h on h.id = a.household_id;

revoke all on public.v_account_balances from anon, authenticated;
grant select on public.v_account_balances to authenticated, service_role;

-- Último tipo de cambio por par, para mostrar en la app.
create or replace view public.v_latest_fx_rates
with (security_invoker = true) as
select distinct on (base, quote) base, quote, rate, rate_date, source
from public.fx_rates
order by base, quote, rate_date desc;

revoke all on public.v_latest_fx_rates from anon, authenticated;
grant select on public.v_latest_fx_rates to authenticated, service_role;

-- Cambiar la moneda base recalcula amount_base de los movimientos del hogar.
-- ---------------------------------------------------------------------
-- Corrección: la política households_update consultaba households dentro
-- de su propio with check (recursión infinita). El dueño se valida con un
-- helper security definer.
-- ---------------------------------------------------------------------
create or replace function private.household_owner(p_household uuid)
returns uuid language sql stable security definer set search_path = '' as $$
  select owner_id from public.households where id = p_household
$$;
revoke all on function private.household_owner(uuid) from public, anon;
grant execute on function private.household_owner(uuid) to authenticated;

drop policy households_update on public.households;
create policy households_update on public.households for update to authenticated
  using ((select private.can_manage(id)))
  with check ((select private.can_manage(id)) and owner_id = private.household_owner(id));

create or replace function private.household_rebase()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if new.base_currency is distinct from old.base_currency then
    update public.transactions t
       set fx_rate = coalesce(public.fx_rate(t.currency, new.base_currency, t.posted_at), 1),
           amount_base = round(t.amount * coalesce(public.fx_rate(t.currency, new.base_currency, t.posted_at), 1), 2)
     where t.household_id = new.id;
  end if;
  return new;
end $$;
create trigger households_rebase after update of base_currency on public.households
  for each row execute function private.household_rebase();

-- ---------------------------------------------------------------------
-- Sincronización diaria de tipos de cambio (Edge Function fx-sync).
-- Requiere en Vault: project_url y fx_sync_secret (ver README).
-- Se omite donde no existen pg_cron / pg_net (p. ej. Postgres de pruebas).
-- ---------------------------------------------------------------------
do $$
begin
  if exists (select 1 from pg_available_extensions where name = 'pg_cron')
     and exists (select 1 from pg_available_extensions where name = 'pg_net') then
    create extension if not exists pg_cron;
    create extension if not exists pg_net;
    -- 12:30 UTC (06:30 CDMX, después de la publicación del FIX de Banxico del día anterior) y 19:00 UTC.
    perform cron.schedule('fx-sync', '30 12,19 * * 1-5', $job$
      select net.http_post(
        url := (select decrypted_secret from vault.decrypted_secrets where name = 'project_url') || '/functions/v1/fx-sync',
        headers := jsonb_build_object(
          'Content-Type', 'application/json',
          'x-fx-sync-secret', (select decrypted_secret from vault.decrypted_secrets where name = 'fx_sync_secret')
        ),
        body := '{}'::jsonb
      );
    $job$);
  end if;
end $$;
