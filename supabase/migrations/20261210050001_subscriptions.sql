-- =====================================================================
-- Fase 10: suscripciones, cargos duplicados y cargos sospechosos.
--
--   * Al insertar un gasto se marca solo:
--       - duplicate_of: mismo monto, comercio y cuenta en ±3 días, que no
--         venga del mismo archivo importado (dos cafés iguales en un mismo
--         estado de cuenta son normales; capturarlo a mano y luego
--         importarlo, no);
--       - suspicious_score 0.7: más de 3 veces el promedio de al menos 3
--         cargos previos de ese comercio en esa cuenta.
--     Cada caso deja una alerta (duplicate_charge / suspicious_charge).
--   * Después de cada inserción se detectan suscripciones del hogar: 3+
--     cargos del mismo comercio y moneda en 400 días, con separación
--     regular (semanal, quincenal, mensual, trimestral o anual) y montos
--     que no varían más de 50 %. Se guardan en public.subscriptions; si el
--     último cargo subió más de 5 % se avisa (subscription_price_increase).
--   * Diario: aviso 3 días antes del siguiente cargo (subscription_upcoming).
--
-- Privacidad: las suscripciones sólo salen de cuentas compartidas, porque
-- la tabla la ve todo el hogar. Los avisos de duplicado o sospechoso de una
-- cuenta privada le llegan sólo a su dueño.
-- =====================================================================

-- ---------------------------------------------------------------------
-- Duplicados y sospechosos (antes de insertar: no hace falta un UPDATE).
-- Un BEFORE por fila ve las filas previas de la misma sentencia.
-- ---------------------------------------------------------------------
create or replace function private.tx_flag_charge()
returns trigger language plpgsql security definer set search_path = '' as $$
declare
  v_merchant text := public.normalize_merchant(new.description_raw);
  v_avg numeric;
begin
  if new.direction <> 'expense' or new.transfer_group is not null or v_merchant is null then
    return new;
  end if;

  select t.id into new.duplicate_of
    from public.transactions t
   where t.account_id = new.account_id
     and t.direction = 'expense'
     and t.amount = new.amount
     and t.merchant_normalized = v_merchant
     and t.posted_at between new.posted_at - 3 and new.posted_at + 3
     and t.duplicate_of is null
     and (new.import_job_id is null or t.import_job_id is distinct from new.import_job_id)
   order by abs(t.posted_at - new.posted_at)
   limit 1;

  select avg(x.amount) into v_avg
    from (select t.amount from public.transactions t
           where t.account_id = new.account_id
             and t.direction = 'expense'
             and t.merchant_normalized = v_merchant
             and t.posted_at between new.posted_at - 365 and new.posted_at
           order by t.posted_at desc
           limit 12) x
  having count(*) >= 3;
  if v_avg > 0 and new.amount > v_avg * 3 then
    new.suspicious_score := 0.7;
    new.suspicious_reason := 'amount_outlier';
  end if;
  return new;
end;
$$;

create trigger transactions_flag_charge before insert on public.transactions
  for each row execute function private.tx_flag_charge();

-- ---------------------------------------------------------------------
-- Detección de suscripciones de un hogar. Devuelve cuántas guardó.
-- ---------------------------------------------------------------------
create or replace function private.detect_subscriptions(p_household uuid)
returns integer language plpgsql security definer set search_path = '' as $$
declare
  r record;
  v_id uuid;
  v_total integer := 0;
begin
  for r in
    with tx as (
      select t.merchant_normalized as m, t.currency, t.posted_at, t.amount, t.account_id, t.merchant_id,
             t.posted_at - lag(t.posted_at) over w as gap,
             lag(t.amount) over w as prev_amount,
             row_number() over (partition by t.merchant_normalized, t.currency
                                order by t.posted_at desc, t.created_at desc) as rn
        from public.transactions t
        join public.accounts a on a.id = t.account_id and a.visibility = 'household'
       where t.household_id = p_household
         and t.direction = 'expense'
         and t.transfer_group is null
         and t.duplicate_of is null
         and t.merchant_normalized is not null
         and t.posted_at between current_date - 400 and current_date
      window w as (partition by t.merchant_normalized, t.currency order by t.posted_at, t.created_at)
    ), g as (
      select m, currency, min(gap) as min_gap, max(gap) as max_gap,
             percentile_cont(0.5) within group (order by gap) as med_gap
        from tx
       group by m, currency
      having count(*) >= 3 and max(amount) <= min(amount) * 1.5
    )
    select l.*, f.freq, f.step, coalesce(mer.display_name, initcap(l.m)) as name
      from g
      join lateral (values ('weekly', 5, 9, interval '7 days'), ('biweekly', 12, 17, interval '14 days'),
                           ('monthly', 26, 35, interval '1 month'), ('quarterly', 80, 100, interval '3 months'),
                           ('yearly', 350, 380, interval '1 year')) f(freq, lo, hi, step)
        on g.med_gap between f.lo and f.hi and g.min_gap >= f.lo and g.max_gap <= f.hi
      join tx l on l.m = g.m and l.currency = g.currency and l.rn = 1
      left join public.merchants mer on mer.id = l.merchant_id
  loop
    v_id := null;
    insert into public.subscriptions as s (household_id, account_id, merchant_id, merchant_normalized, name,
                                           amount, currency, frequency, last_charge_date, next_charge_date)
    values (p_household, r.account_id, r.merchant_id, r.m, r.name, r.amount, r.currency,
            r.freq::public.frequency, r.posted_at, (r.posted_at + r.step)::date)
    on conflict (household_id, merchant_normalized, currency) do update
      set account_id = excluded.account_id, amount = excluded.amount, frequency = excluded.frequency,
          last_charge_date = excluded.last_charge_date, next_charge_date = excluded.next_charge_date
      where s.status <> 'ignored'
        and s.last_charge_date is distinct from excluded.last_charge_date
    returning id into v_id;
    continue when v_id is null;
    v_total := v_total + 1;

    if r.prev_amount is not null and r.amount > r.prev_amount * 1.05 then
      insert into public.alerts (household_id, type, severity, title, body, data, dedupe_key)
      values (p_household, 'subscription_price_increase', 'warning',
              'Subió el precio de ' || r.name,
              'Pasó de ' || private.money(r.prev_amount, r.currency) || ' a '
                || private.money(r.amount, r.currency) || '.',
              jsonb_build_object('subscription_id', v_id, 'previous', r.prev_amount, 'amount', r.amount,
                                 'currency', r.currency),
              'sub_price:' || v_id || ':' || r.posted_at)
      on conflict (household_id, dedupe_key) do nothing;
    end if;
  end loop;
  return v_total;
end;
$$;

-- ---------------------------------------------------------------------
-- Después de insertar: alertas de duplicados/sospechosos y detección.
-- Por sentencia: un import de 300 filas detecta una vez por hogar.
-- ---------------------------------------------------------------------
create or replace function private.tx_charge_alerts()
returns trigger language plpgsql security definer set search_path = '' as $$
declare
  h uuid;
begin
  insert into public.alerts (household_id, user_id, type, severity, title, body, data, dedupe_key)
  select n.household_id,
         case when a.visibility = 'private' then a.owner_id end,
         k.type::public.alert_type, 'warning',
         k.title || coalesce(m.display_name, initcap(n.merchant_normalized)),
         private.money(n.amount, n.currency) || ' en ' || a.name || ' el '
           || to_char(n.posted_at, 'DD/MM') || '. ' || k.hint,
         jsonb_build_object('transaction_id', n.id, 'account_id', n.account_id, 'amount', n.amount,
                            'currency', n.currency, 'duplicate_of', n.duplicate_of),
         k.prefix || n.id
    from new_rows n
    join public.accounts a on a.id = n.account_id
    left join public.merchants m on m.id = n.merchant_id
    join lateral (values
      ('duplicate_charge', 'Posible cargo duplicado: ', 'Ya hay otro igual con pocos días de diferencia.', 'dup:',
       n.duplicate_of is not null),
      ('suspicious_charge', 'Cargo inusual: ', 'Es más de 3 veces lo que sueles pagar ahí.', 'sus:',
       n.suspicious_score > 0.4)
    ) k(type, title, hint, prefix, hit) on k.hit
   -- Importar movimientos viejos no despierta a nadie.
   where n.posted_at >= current_date - 60
  on conflict (household_id, dedupe_key) do nothing;

  for h in
    select distinct n.household_id from new_rows n
     where n.direction = 'expense' and n.posted_at >= current_date - 400
  loop
    perform private.detect_subscriptions(h);
  end loop;
  return null;
end;
$$;

create trigger transactions_charge_alerts after insert on public.transactions
  referencing new table as new_rows
  for each statement execute function private.tx_charge_alerts();

-- ---------------------------------------------------------------------
-- Recordatorio diario: el cargo llega en 3 días o menos.
-- ---------------------------------------------------------------------
create or replace function private.subscription_reminders()
returns integer language plpgsql security definer set search_path = '' as $$
declare
  v_rows integer;
begin
  insert into public.alerts (household_id, type, severity, title, body, data, dedupe_key)
  select s.household_id, 'subscription_upcoming', 'info',
         'Pronto se cobra ' || s.name,
         private.money(s.amount, s.currency) || ' el ' || to_char(s.next_charge_date, 'DD/MM') || '.',
         jsonb_build_object('subscription_id', s.id, 'amount', s.amount, 'currency', s.currency,
                            'next_charge_date', s.next_charge_date),
         'sub_next:' || s.id || ':' || s.next_charge_date
    from public.subscriptions s
   where s.status = 'active'
     and s.next_charge_date between current_date and current_date + 3
  on conflict (household_id, dedupe_key) do nothing;
  get diagnostics v_rows = row_count;
  return v_rows;
end;
$$;

revoke all on all functions in schema private from public, anon;

-- 13:05 UTC, después de evaluate-rules. Se omite sin pg_cron (pruebas).
do $$
begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.schedule('subscription-reminders', '5 13 * * *', 'select private.subscription_reminders()');
  end if;
end $$;
