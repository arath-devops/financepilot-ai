-- =====================================================================
-- Fase 11: deudas y metas.
--
--   * debts.paid_off_at y goals.completed_at se llenan solos al llegar a
--     saldo 0 / a la meta (y se borran si se vuelve atrás).
--   * public.debt_plan(): plan de pago avalancha (tasa más alta primero) o
--     bola de nieve (saldo más chico primero) con un extra mensual.
--   * public.v_goals: metas con progreso, lo que falta, ahorro mensual
--     necesario y fecha estimada.
--   * Diario: aviso debt_payment_due 3 días antes del día de pago.
--
-- Todo respeta la RLS de debts y goals (privadas sólo para su dueño).
-- =====================================================================

create or replace function private.debt_paid_off()
returns trigger language plpgsql set search_path = '' as $$
begin
  new.paid_off_at := case when new.balance = 0 then coalesce(new.paid_off_at, now()) end;
  return new;
end;
$$;
create trigger debts_paid_off before insert or update of balance on public.debts
  for each row execute function private.debt_paid_off();

create or replace function private.goal_completed()
returns trigger language plpgsql set search_path = '' as $$
begin
  new.completed_at := case when new.current_amount >= new.target_amount then coalesce(new.completed_at, now()) end;
  return new;
end;
$$;
create trigger goals_completed before insert or update of current_amount, target_amount on public.goals
  for each row execute function private.goal_completed();

-- ---------------------------------------------------------------------
-- Plan de pago. Cada mes: interés de cada deuda, su pago (el mayor entre
-- mínimo y planeado), y el extra más lo que liberan las ya pagadas va a
-- la deuda prioritaria. Cifras en la moneda base del hogar.
-- ---------------------------------------------------------------------
create or replace function public.debt_plan(p_household uuid, p_strategy text default 'avalanche', p_extra numeric default 0)
returns jsonb language plpgsql stable set search_path = '' as $$
declare
  v_base public.currency_code;
  v_ids uuid[]; v_names text[]; v_rates numeric[]; v_bal numeric[]; v_pay numeric[];
  v_first numeric[]; v_int numeric[]; v_months integer[];
  v_n integer; v_m integer := 0; v_pool numeric; v_x numeric; v_i numeric;
begin
  if p_strategy not in ('avalanche', 'snowball') or coalesce(p_extra, 0) < 0 then
    raise exception 'invalid plan' using errcode = '23514';
  end if;
  select h.base_currency into v_base from public.households h where h.id = p_household;
  if v_base is null then
    raise exception 'household not found' using errcode = 'P0002';
  end if;

  -- La RLS de debts deja fuera las privadas de otros.
  -- shortcut: una deuda sin tipo de cambio a la moneda base no entra al plan; mejorar si se pide.
  select array_agg(d.id order by d.k1 desc, d.k2), array_agg(d.name order by d.k1 desc, d.k2),
         array_agg(d.annual_rate order by d.k1 desc, d.k2), array_agg(d.bal order by d.k1 desc, d.k2),
         array_agg(d.pay order by d.k1 desc, d.k2)
    into v_ids, v_names, v_rates, v_bal, v_pay
    from (select x.id, x.name, x.annual_rate,
                 round(x.balance * x.fx, 2) as bal,
                 round(greatest(x.minimum_payment, coalesce(x.planned_payment, 0)) * x.fx, 2) as pay,
                 case when p_strategy = 'avalanche' then x.annual_rate else -x.balance * x.fx end as k1,
                 x.balance * x.fx as k2
            from (select de.*, public.fx_rate(de.currency, v_base, current_date) as fx
                    from public.debts de
                   where de.household_id = p_household and de.balance > 0) x
           where x.fx is not null) d;

  v_n := coalesce(array_length(v_ids, 1), 0);
  v_first := array_fill(0::numeric, array[v_n]);
  v_int := array_fill(0::numeric, array[v_n]);
  v_months := array_fill(null::integer, array[v_n]);

  -- 50 años como tope: lo que no se paga en ese plazo no se paga nunca.
  while v_m < 600 and exists (select 1 from unnest(v_bal) b where b > 0) loop
    v_m := v_m + 1;
    v_pool := coalesce(p_extra, 0);
    for i in 1 .. v_n loop
      if v_bal[i] <= 0 then
        v_pool := v_pool + v_pay[i];
        continue;
      end if;
      v_i := round(v_bal[i] * v_rates[i] / 12, 2);
      v_int[i] := v_int[i] + v_i;
      v_x := least(v_pay[i], v_bal[i] + v_i);
      v_bal[i] := v_bal[i] + v_i - v_x;
      v_pool := v_pool + v_pay[i] - v_x;
      if v_m = 1 then v_first[i] := v_x; end if;
    end loop;
    for i in 1 .. v_n loop
      continue when v_bal[i] <= 0 or v_pool <= 0;
      v_x := least(v_pool, v_bal[i]);
      v_bal[i] := v_bal[i] - v_x;
      v_pool := v_pool - v_x;
      if v_m = 1 then v_first[i] := v_first[i] + v_x; end if;
    end loop;
    for i in 1 .. v_n loop
      if v_bal[i] <= 0 and v_months[i] is null then v_months[i] := v_m; end if;
    end loop;
  end loop;

  return jsonb_build_object(
    'strategy', p_strategy,
    'currency', v_base,
    'extra', coalesce(p_extra, 0),
    'months', case when v_n > 0 and array_position(v_months, null) is null
                   then (select max(m) from unnest(v_months) m) end,
    'total_interest', (select coalesce(sum(x), 0) from unnest(v_int) x),
    'debts', coalesce((
      select jsonb_agg(jsonb_build_object(
               'id', v_ids[i], 'name', v_names[i], 'priority', i, 'annual_rate', v_rates[i],
               'payment', v_pay[i], 'recommended_payment', v_first[i], 'interest', v_int[i],
               'months', v_months[i],
               'payoff_date', (date_trunc('month', current_date) + make_interval(months => v_months[i]))::date)
             order by i)
        from generate_series(1, v_n) i), '[]'::jsonb));
end;
$$;

revoke execute on function public.debt_plan(uuid, text, numeric) from public, anon;
grant execute on function public.debt_plan(uuid, text, numeric) to authenticated, service_role;

-- ---------------------------------------------------------------------
-- Metas con su avance. Ritmo = monthly_contribution o, si no hay, lo
-- aportado en los últimos 90 días entre 3.
-- ---------------------------------------------------------------------
create or replace view public.v_goals
with (security_invoker = true) as
select g.id, g.household_id, g.owner_id, g.type, g.name, g.icon, g.target_amount, g.current_amount,
       g.monthly_contribution, g.currency, g.target_date, g.visibility, g.completed_at, g.created_at,
       round(least(g.current_amount / g.target_amount, 1), 4) as progress,
       greatest(g.target_amount - g.current_amount, 0) as remaining,
       case when g.completed_at is null and g.target_date > current_date
            then round(greatest(g.target_amount - g.current_amount, 0)
                       / greatest(1, ceil((g.target_date - current_date) / 30.44)), 2) end as monthly_needed,
       case when g.completed_at is null and p.pace > 0
            then (current_date + make_interval(months => ceil((g.target_amount - g.current_amount) / p.pace)::int))::date
       end as estimated_date
  from public.goals g
  cross join lateral (
    select coalesce(nullif(g.monthly_contribution, 0),
                    (select sum(c.amount) / 3 from public.goal_contributions c
                      where c.goal_id = g.id and c.contributed_on > current_date - 90)) as pace
  ) p;

revoke all on public.v_goals from public, anon;
grant select on public.v_goals to authenticated, service_role;

-- ---------------------------------------------------------------------
-- Recordatorio diario: el pago de una deuda vence en 3 días o menos.
-- ---------------------------------------------------------------------
create or replace function private.next_day_of_month(p_day integer, p_from date)
returns date language sql immutable set search_path = '' as $$
  select min(d) from (
    select (m + (least(p_day, extract(day from m + interval '1 month - 1 day')::int) - 1) * interval '1 day')::date as d
      from (values (date_trunc('month', p_from)), (date_trunc('month', p_from) + interval '1 month')) v(m)
  ) x where d >= p_from;
$$;

create or replace function private.debt_reminders()
returns integer language plpgsql security definer set search_path = '' as $$
declare
  v_rows integer;
begin
  insert into public.alerts (household_id, user_id, type, severity, title, body, data, dedupe_key)
  select d.household_id,
         case when d.visibility = 'private' then d.owner_id end,
         'debt_payment_due', 'warning',
         'Se acerca el pago de ' || d.name,
         'Vence el ' || to_char(x.due, 'DD/MM') || '. Pago mínimo: '
           || private.money(d.minimum_payment, d.currency) || '.',
         jsonb_build_object('debt_id', d.id, 'due_date', x.due, 'minimum_payment', d.minimum_payment,
                            'currency', d.currency),
         'debt_due:' || d.id || ':' || x.due
    from public.debts d
   cross join lateral (select private.next_day_of_month(d.due_day, current_date) as due) x
   where d.balance > 0 and d.due_day is not null
     and x.due <= current_date + 3
  on conflict (household_id, dedupe_key) do nothing;
  get diagnostics v_rows = row_count;
  return v_rows;
end;
$$;

revoke all on all functions in schema private from public, anon;

-- 13:10 UTC, después de subscription-reminders. Se omite sin pg_cron (pruebas).
do $$
begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.schedule('debt-reminders', '10 13 * * *', 'select private.debt_reminders()');
  end if;
end $$;
