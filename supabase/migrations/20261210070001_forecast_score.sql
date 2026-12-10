-- =====================================================================
-- Fase 12: proyección de flujo de efectivo y score financiero.
--
--   * private.refresh_financial_health(hogar): guarda la proyección a 3, 6
--     y 12 meses (3 escenarios) en forecasts y el score 0-100 del día en
--     financial_scores. Avisa negative_forecast y score_drop.
--   * public.refresh_financial_health(hogar): lo mismo, a pedido de la app.
--   * Diario 13:15 UTC para todos los hogares (financial-health).
--
-- Son cifras del hogar: sólo cuentas, deudas, metas y presupuestos
-- compartidos. Lo privado de cada quien nunca entra.
-- =====================================================================

alter table public.forecasts
  add column history_months smallint not null default 0,   -- meses de historial usados (< 3 = pocos datos)
  add column monthly_income numeric(14,2) not null default 0,
  add column monthly_expense numeric(14,2) not null default 0;

-- Ingreso y gasto (moneda base, cuentas compartidas, sin transferencias) de
-- cada uno de los últimos 6 meses cerrados que tuvieron movimientos.
create or replace function private.household_months(p_household uuid, p_on date)
returns table (month date, income numeric, expense numeric)
language sql stable security definer set search_path = '' as $$
  select date_trunc('month', t.posted_at)::date,
         coalesce(sum(t.amount_base) filter (where t.direction = 'income'), 0),
         coalesce(sum(t.amount_base) filter (where t.direction = 'expense'), 0)
    from public.transactions t
    join public.accounts a on a.id = t.account_id and a.visibility = 'household'
   where t.household_id = p_household
     and t.transfer_group is null
     and t.direction in ('income', 'expense')
     and t.posted_at >= (date_trunc('month', p_on) - interval '6 months')::date
     and t.posted_at < date_trunc('month', p_on)::date
   group by 1;
$$;

create or replace function private.refresh_financial_health(p_household uuid, p_on date default current_date)
returns void language plpgsql security definer set search_path = '' as $$
declare
  v_base public.currency_code;
  v_months integer;
  v_balance numeric;
  v_income numeric;
  v_expense numeric;
  v_cv numeric;
  v_debt_pay numeric;
  v_credit numeric;
  v_budgets numeric;
  v_goals numeric;
  v_neg date;
  v_score integer;
  v_prev integer;
  v_comp jsonb;
  s record;
begin
  select h.base_currency into v_base from public.households h where h.id = p_household;
  if v_base is null then
    return;
  end if;

  select count(*), coalesce(avg(income), 0), coalesce(avg(expense), 0),
         case when avg(income) > 0 then stddev_pop(income) / avg(income) end
    into v_months, v_income, v_expense, v_cv
    from private.household_months(p_household, p_on);

  select coalesce(sum(round(a.current_balance * coalesce(public.fx_rate(a.currency, v_base, p_on), 1), 2)), 0)
    into v_balance
    from public.accounts a
   where a.household_id = p_household and a.visibility = 'household' and a.is_active
     and a.type in ('debit', 'savings', 'cash', 'wallet');

  -- -------------------------------------------------------------------
  -- Proyección. Probable = mediana de ingreso y gasto mensual;
  -- conservador = ingreso p20 y gasto p80; optimista = al revés.
  -- shortcut: tendencia plana sin estacionalidad ni cargos recurrentes por fecha; mejorar con backtesting.
  -- -------------------------------------------------------------------
  for s in
    select x.scenario, coalesce(x.inc, 0)::numeric as inc, coalesce(x.exp, 0)::numeric as exp
      from (select 'conservative'::public.forecast_scenario as scenario,
                   percentile_cont(0.2) within group (order by income) as inc,
                   percentile_cont(0.8) within group (order by expense) as exp
              from private.household_months(p_household, p_on)
            union all
            select 'probable', percentile_cont(0.5) within group (order by income),
                   percentile_cont(0.5) within group (order by expense)
              from private.household_months(p_household, p_on)
            union all
            select 'optimistic', percentile_cont(0.8) within group (order by income),
                   percentile_cont(0.2) within group (order by expense)
              from private.household_months(p_household, p_on)) x
  loop
    -- Saldo lineal: el día en que cruza cero, si cruza.
    v_neg := case when v_balance < 0 then p_on
                  when s.inc < s.exp then p_on + ceil(v_balance / ((s.exp - s.inc) / 30.44))::int end;

    insert into public.forecasts (household_id, horizon_days, scenario, series, negative_on, model_version,
                                  history_months, monthly_income, monthly_expense, generated_at)
    select p_household, h.days, s.scenario,
           (select jsonb_agg(jsonb_build_object(
                     'date', (p_on + make_interval(months => i))::date,
                     'balance', round(v_balance + (s.inc - s.exp) * i, 2)) order by i)
              from generate_series(0, h.months) i),
           case when v_neg <= p_on + h.days then v_neg end,
           'v1', v_months, round(s.inc, 2), round(s.exp, 2), now()
      from (values (90, 3), (180, 6), (365, 12)) h(days, months)
    on conflict (household_id, horizon_days, scenario) do update
      set series = excluded.series, negative_on = excluded.negative_on,
          model_version = excluded.model_version, history_months = excluded.history_months,
          monthly_income = excluded.monthly_income, monthly_expense = excluded.monthly_expense,
          generated_at = excluded.generated_at;

    if s.scenario = 'probable' and v_neg <= p_on + 30 then
      insert into public.alerts (household_id, type, severity, title, body, data, dedupe_key)
      values (p_household, 'negative_forecast', 'critical',
              'Tu saldo podría quedar en negativo',
              'Al ritmo de los últimos meses, el saldo de tus cuentas llegaría a cero cerca del '
                || to_char(v_neg, 'DD/MM') || '.',
              jsonb_build_object('negative_on', v_neg, 'balance', v_balance, 'currency', v_base),
              'neg_forecast:' || to_char(p_on, 'YYYY-MM'))
      on conflict (household_id, dedupe_key) do nothing;
    end if;
  end loop;

  -- -------------------------------------------------------------------
  -- Score: cada componente vale 0..1; sin datos (null) no cuenta y su
  -- peso se reparte entre los demás.
  -- -------------------------------------------------------------------
  select coalesce(sum(greatest(d.minimum_payment, coalesce(d.planned_payment, 0))
                      * coalesce(public.fx_rate(d.currency, v_base, p_on), 1)), 0)
    into v_debt_pay
    from public.debts d
   where d.household_id = p_household and d.visibility = 'household' and d.balance > 0;

  select sum(abs(a.current_balance)) / nullif(sum(a.credit_limit), 0)
    into v_credit
    from public.accounts a
   where a.household_id = p_household and a.visibility = 'household' and a.is_active
     and a.type = 'credit_card' and a.credit_limit > 0;

  -- Presupuestos del hogar que cerraron el mes pasado dentro del límite.
  select avg(case when (private.budget_state(b, (date_trunc('month', p_on) - interval '1 day')::date, false)
                        ->> 'ratio')::numeric <= 1 then 1 else 0 end)
    into v_budgets
    from public.budgets b
   where b.household_id = p_household and b.member_id is null;

  -- shortcut: "inversión y metas" sólo mide el avance de metas compartidas; sumar inversiones cuando tengan lógica.
  select avg(least(g.current_amount / g.target_amount, 1))
    into v_goals
    from public.goals g
   where g.household_id = p_household and g.visibility = 'household';

  v_comp := jsonb_build_object(
    'savings_rate', jsonb_build_object('weight', 20,
      'value', case when v_income > 0 then round((v_income - v_expense) / v_income, 4) end,
      'score', case when v_income > 0 then least(greatest((v_income - v_expense) / v_income / 0.20, 0), 1) end),
    'emergency_fund', jsonb_build_object('weight', 15,
      'value', case when v_expense > 0 then round(v_balance / v_expense, 2) end,
      'score', case when v_expense > 0 then least(greatest(v_balance / v_expense / 6, 0), 1) end),
    'debt_load', jsonb_build_object('weight', 15,
      'value', case when v_income > 0 then round(v_debt_pay / v_income, 4) end,
      'score', case when v_income > 0 then least(greatest(1 - (v_debt_pay / v_income - 0.30) / 0.30, 0), 1) end),
    'credit_use', jsonb_build_object('weight', 10,
      'value', round(v_credit, 4),
      'score', case when v_credit is not null then least(greatest(1 - (v_credit - 0.30) / 0.70, 0), 1) end),
    'budget_adherence', jsonb_build_object('weight', 15, 'value', round(v_budgets, 4), 'score', v_budgets),
    'income_stability', jsonb_build_object('weight', 10,
      'value', case when v_months >= 3 then round(v_cv, 4) end,
      'score', case when v_months >= 3 then least(greatest(1 - v_cv / 0.5, 0), 1) end),
    'goals', jsonb_build_object('weight', 15, 'value', round(v_goals, 4), 'score', v_goals));

  select round(100 * sum((c.value ->> 'weight')::numeric * (c.value ->> 'score')::numeric)
                   / sum((c.value ->> 'weight')::numeric))::int
    into v_score
    from jsonb_each(v_comp) c
   where c.value ->> 'score' is not null;

  if v_score is null then
    return;  -- sin un solo dato no hay score
  end if;

  -- Puntos de cada componente, para que la app sólo los dibuje.
  select jsonb_object_agg(c.key, c.value || jsonb_build_object('points',
           case when c.value ->> 'score' is not null
                then round((c.value ->> 'weight')::numeric * (c.value ->> 'score')::numeric, 1) end))
    into v_comp
    from jsonb_each(v_comp) c;

  select f.score into v_prev
    from public.financial_scores f
   where f.household_id = p_household and f.user_id is null and f.computed_on < p_on
   order by f.computed_on desc
   limit 1;

  insert into public.financial_scores (household_id, computed_on, score, components)
  values (p_household, p_on, v_score, v_comp)
  on conflict (household_id, coalesce(user_id, '00000000-0000-0000-0000-000000000000'::uuid), computed_on)
  do update set score = excluded.score, components = excluded.components;

  if v_prev - v_score >= 5 then
    insert into public.alerts (household_id, type, severity, title, body, data, dedupe_key)
    values (p_household, 'score_drop', 'warning',
            'Tu score financiero bajó a ' || v_score,
            'Antes estaba en ' || v_prev || '. Revisa en Más → Proyección y score qué lo movió.',
            jsonb_build_object('score', v_score, 'previous', v_prev),
            'score_drop:' || p_on)
    on conflict (household_id, dedupe_key) do nothing;
  end if;
end;
$$;

-- La app lo pide al abrir la pantalla para no esperar al job diario.
create or replace function public.refresh_financial_health(p_household uuid)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if not private.is_member(p_household) then
    raise exception 'household not found' using errcode = 'P0002';
  end if;
  perform private.refresh_financial_health(p_household);
end;
$$;

revoke execute on function public.refresh_financial_health(uuid) from public, anon;
grant execute on function public.refresh_financial_health(uuid) to authenticated, service_role;

create or replace function private.refresh_all_financial_health()
returns integer language plpgsql security definer set search_path = '' as $$
declare
  h uuid;
  v_n integer := 0;
begin
  for h in select id from public.households loop
    perform private.refresh_financial_health(h);
    v_n := v_n + 1;
  end loop;
  return v_n;
end;
$$;

revoke all on all functions in schema private from public, anon;

-- 13:15 UTC, después de los recordatorios. Se omite sin pg_cron (pruebas).
do $$
begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.schedule('financial-health', '15 13 * * *', 'select private.refresh_all_financial_health()');
  end if;
end $$;
