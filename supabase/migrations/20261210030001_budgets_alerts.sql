-- =====================================================================
-- Fase 9: presupuestos y alertas.
--
-- Un presupuesto es un tope de gasto para una categoría (y sus
-- subcategorías) por semana, mes o año, para todo el hogar o para una
-- persona. Esta migración agrega:
--
--   * validación de presupuestos (categoría de gasto del propio hogar,
--     persona que sí es miembro);
--   * public.budget_status: cuánto llevas, cuánto te queda y a qué ritmo
--     vas en el periodo actual de cada presupuesto;
--   * alertas automáticas al cruzar los umbrales (80, 90 y 100 % por
--     defecto), sin duplicados y sin ruido: si un import te lleva de 0 a
--     120 % recibes un solo aviso, el más alto;
--   * el envío programado de avisos push (Edge Function dispatch-alerts).
--
-- Privacidad: un presupuesto del hogar sólo cuenta cuentas compartidas.
-- Uno personal cuenta además las cuentas privadas de esa persona, pero
-- esas cifras sólo las ve ella; el resto del hogar ve sólo lo compartido.
-- =====================================================================

-- ---------------------------------------------------------------------
-- Validación
-- ---------------------------------------------------------------------
create or replace function private.budget_validate()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if not exists (
    select 1 from public.categories c
     where c.id = new.category_id
       and (c.household_id is null or c.household_id = new.household_id)
       and c.kind = 'expense'
  ) then
    raise exception 'budget category must be an expense category of this household'
      using errcode = 'check_violation';
  end if;
  if new.member_id is not null and not exists (
    select 1 from public.household_members m
     where m.household_id = new.household_id and m.user_id = new.member_id
  ) then
    raise exception 'budget member must belong to the household' using errcode = 'check_violation';
  end if;
  if exists (select 1 from unnest(new.thresholds) t where t <= 0 or t > 2) then
    raise exception 'thresholds must be between 0 and 2' using errcode = 'check_violation';
  end if;
  new.thresholds := array(select distinct t from unnest(new.thresholds) t order by t);
  return new;
end;
$$;

create trigger budgets_validate before insert or update on public.budgets
  for each row execute function private.budget_validate();

-- ---------------------------------------------------------------------
-- Ventana del periodo que contiene un día (semanas de lunes a domingo).
-- ---------------------------------------------------------------------
create or replace function private.budget_window(p_period text, p_day date, out from_day date, out to_day date)
language sql immutable set search_path = '' as $$
  select w.f, (w.f + case p_period when 'weekly' then interval '1 week'
                                   when 'yearly' then interval '1 year'
                                   else interval '1 month' end)::date - 1
    from (select date_trunc(case p_period when 'weekly' then 'week'
                                          when 'yearly' then 'year'
                                          else 'month' end, p_day)::date as f) w;
$$;

-- ---------------------------------------------------------------------
-- Gasto de un presupuesto entre dos fechas, en la moneda del presupuesto.
-- p_with_private: incluir las cuentas privadas de la persona del
-- presupuesto (sólo cuando quien mira es esa persona, o para su alerta).
-- ---------------------------------------------------------------------
create or replace function private.budget_spent(
  p_budget public.budgets, p_from date, p_to date, p_with_private boolean
) returns numeric language sql stable security definer set search_path = '' as $$
  select round(coalesce(sum(t.amount_base), 0)
               * coalesce(public.fx_rate(h.base_currency, p_budget.currency, current_date), 1), 2)
    from public.households h
    left join public.transactions t
      on t.household_id = h.id
     and t.direction = 'expense'
     and t.transfer_group is null
     and t.posted_at between p_from and p_to
     and t.category_id in (
       select c.id from public.categories c
        where c.id = p_budget.category_id or c.parent_id = p_budget.category_id)
     and exists (
       select 1 from public.accounts a
        where a.id = t.account_id
          and (p_budget.member_id is null or a.owner_id = p_budget.member_id)
          and (a.visibility = 'household' or (p_with_private and a.owner_id = p_budget.member_id)))
   where h.id = p_budget.household_id
   group by h.base_currency;
$$;

-- ---------------------------------------------------------------------
-- Estado de un presupuesto en el periodo que contiene p_on.
-- ---------------------------------------------------------------------
create or replace function private.budget_state(p_budget public.budgets, p_on date, p_with_private boolean)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare
  w record;
  pw record;
  v_spent numeric;
  v_carried numeric := 0;
  v_available numeric;
  v_ratio numeric;
  v_days integer;
  v_elapsed integer;
begin
  w := private.budget_window(p_budget.period, p_on);
  v_spent := private.budget_spent(p_budget, w.from_day, w.to_day, p_with_private);
  if p_budget.rollover then
    -- Lo que sobró del periodo anterior (nunca se arrastra un déficit).
    pw := private.budget_window(p_budget.period, w.from_day - 1);
    if pw.to_day >= p_budget.created_at::date then
      v_carried := greatest(p_budget.amount
                            - private.budget_spent(p_budget, pw.from_day, pw.to_day, p_with_private), 0);
    end if;
  end if;
  v_available := p_budget.amount + v_carried;
  v_ratio := round(v_spent / v_available, 4);
  v_days := w.to_day - w.from_day + 1;
  v_elapsed := least(greatest(p_on - w.from_day + 1, 1), v_days);

  return jsonb_build_object(
    'from', w.from_day,
    'to', w.to_day,
    'spent', v_spent,
    'carried', v_carried,
    'available', v_available,
    'remaining', v_available - v_spent,
    'ratio', v_ratio,
    -- Al ritmo actual, cuánto llevarías al cierre del periodo.
    'projected', round(v_spent / v_elapsed * v_days, 2),
    'days_left', v_days - v_elapsed,
    'status', case when v_spent > v_available then 'over'
                   when v_ratio >= coalesce(p_budget.thresholds[1], 0.8) then 'warning'
                   else 'ok' end
  );
end;
$$;

-- ---------------------------------------------------------------------
-- Lo que ve la app: todos los presupuestos del hogar con su estado.
-- ---------------------------------------------------------------------
create or replace function public.budget_status(p_household uuid, p_on date default current_date)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare
  v_uid uuid := (select auth.uid());
begin
  if not private.is_member(p_household) then
    raise exception 'household not found' using errcode = 'P0002';
  end if;

  return coalesce((
    select jsonb_agg(item order by (item ->> 'ratio')::numeric desc, item ->> 'name')
      from (
        select jsonb_build_object(
                 'id', b.id,
                 'category_id', b.category_id,
                 'slug', c.slug,
                 'name', c.name,
                 'icon', c.icon,
                 'color', c.color,
                 'member_id', b.member_id,
                 'period', b.period,
                 'amount', b.amount,
                 'currency', b.currency,
                 'thresholds', to_jsonb(b.thresholds),
                 'rollover', b.rollover
               ) || private.budget_state(b, p_on, b.member_id = v_uid) as item
          from public.budgets b
          join public.categories c on c.id = b.category_id
         where b.household_id = p_household
      ) s
  ), '[]'::jsonb);
end;
$$;

revoke execute on function public.budget_status(uuid, date) from public, anon;
grant execute on function public.budget_status(uuid, date) to authenticated, service_role;

-- ---------------------------------------------------------------------
-- Alertas de presupuesto. Sólo el periodo en curso: importar movimientos
-- de hace meses no debe despertar a nadie.
-- ---------------------------------------------------------------------
create or replace function private.money(p_amount numeric, p_currency public.currency_code)
returns text language sql immutable set search_path = '' as $$
  select case p_currency when 'EUR' then '€' else '$' end
         || trim(to_char(p_amount, 'FM999,999,999,990.00'))
         || case p_currency when 'MXN' then '' else ' ' || p_currency::text end;
$$;

create or replace function private.check_budget_alert(p_budget public.budgets)
returns void language plpgsql security definer set search_path = '' as $$
declare
  v_state jsonb;
  v_ratio numeric;
  v_threshold numeric;
  v_name text;
  v_period text;
begin
  v_state := private.budget_state(p_budget, current_date, p_budget.member_id is not null);
  v_ratio := (v_state ->> 'ratio')::numeric;
  select max(t) into v_threshold from unnest(p_budget.thresholds) t where v_ratio >= t;
  if v_threshold is null then
    return;
  end if;

  select c.name into v_name from public.categories c where c.id = p_budget.category_id;
  v_period := case p_budget.period when 'weekly' then 'esta semana'
                                   when 'yearly' then 'este año'
                                   else 'este mes' end;

  insert into public.alerts (household_id, user_id, type, severity, title, body, data, dedupe_key)
  values (
    p_budget.household_id,
    p_budget.member_id,
    'budget_threshold',
    case when v_threshold >= 1 then 'critical'
         when v_threshold >= 0.9 then 'warning'
         else 'info' end::public.alert_severity,
    case when v_ratio > 1 then 'Te pasaste del presupuesto de ' || v_name
         when v_threshold >= 1 then 'Llegaste al tope de ' || v_name
         else 'Llevas el ' || floor(v_ratio * 100)::int || ' % de ' || v_name end,
    'Has gastado ' || private.money((v_state ->> 'spent')::numeric, p_budget.currency)
      || ' de ' || private.money((v_state ->> 'available')::numeric, p_budget.currency)
      || ' ' || v_period || '.',
    jsonb_build_object(
      'budget_id', p_budget.id,
      'category_id', p_budget.category_id,
      'threshold', v_threshold,
      'ratio', v_ratio,
      'spent', (v_state ->> 'spent')::numeric,
      'available', (v_state ->> 'available')::numeric,
      'currency', p_budget.currency,
      'from', v_state ->> 'from',
      'to', v_state ->> 'to'
    ),
    'budget:' || p_budget.id || ':' || (v_state ->> 'from') || ':' || v_threshold
  )
  on conflict (household_id, dedupe_key) do nothing;
end;
$$;

-- Por sentencia (no por fila): un import de 300 movimientos revisa cada
-- presupuesto afectado una sola vez.
create or replace function private.tx_budget_alerts()
returns trigger language plpgsql security definer set search_path = '' as $$
declare
  b public.budgets;
begin
  for b in
    select distinct on (bu.id) bu.*
      from new_rows n
      join public.categories c on c.id = n.category_id
      join public.budgets bu on bu.household_id = n.household_id
                            and bu.category_id in (c.id, c.parent_id)
     where n.direction = 'expense'
       and n.transfer_group is null
       and n.posted_at >= (private.budget_window(bu.period, current_date)).from_day
       and n.posted_at <= current_date
  loop
    perform private.check_budget_alert(b);
  end loop;
  return null;
end;
$$;

create trigger transactions_budget_alerts_ins after insert on public.transactions
  referencing new table as new_rows
  for each statement execute function private.tx_budget_alerts();
create trigger transactions_budget_alerts_upd after update on public.transactions
  referencing new table as new_rows
  for each statement execute function private.tx_budget_alerts();

-- Crear o bajar un presupuesto también puede dejarte ya pasado.
create or replace function private.budget_changed_alert()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  perform private.check_budget_alert(new);
  return null;
end;
$$;

create trigger budgets_alert after insert or update of amount, thresholds, period, member_id, rollover
  on public.budgets for each row execute function private.budget_changed_alert();

-- ---------------------------------------------------------------------
-- Envío de push. dispatch-alerts toma las alertas con pushed_at nulo; este
-- índice mantiene barata esa consulta.
-- ---------------------------------------------------------------------
create index alerts_push_pending_idx on public.alerts (created_at) where pushed_at is null;

-- Cada 5 minutos. Requiere en Vault: project_url y dispatch_alerts_secret.
-- Se omite donde no existen pg_cron / pg_net (p. ej. Postgres de pruebas).
do $$
begin
  if exists (select 1 from pg_extension where extname = 'pg_cron')
     and exists (select 1 from pg_extension where extname = 'pg_net') then
    perform cron.schedule('dispatch-alerts', '*/5 * * * *', $job$
      select net.http_post(
        url := (select decrypted_secret from vault.decrypted_secrets where name = 'project_url') || '/functions/v1/dispatch-alerts',
        headers := jsonb_build_object(
          'Content-Type', 'application/json',
          'x-dispatch-secret', (select decrypted_secret from vault.decrypted_secrets where name = 'dispatch_alerts_secret')
        ),
        body := '{}'::jsonb
      );
    $job$);
  end if;
end $$;
