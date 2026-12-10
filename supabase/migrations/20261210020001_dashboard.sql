-- =====================================================================
-- Fase 8: dashboard.
--
-- Una sola función calcula todas las cifras y series del inicio. Es la
-- "consulta de referencia": la app sólo dibuja lo que devuelve, así que lo
-- que ves en pantalla es exactamente lo que dice la base de datos.
--
-- Corre con los permisos de quien la llama (security invoker): las cuentas
-- privadas de otros miembros nunca entran en las cifras.
--
-- Definiciones (en la moneda pedida, convertida desde la moneda base):
--   balance      saldo disponible: débito, ahorro, efectivo y monederos
--   income       ingresos del periodo (sin transferencias)
--   expense      gastos del periodo (sin transferencias)
--   savings      income - expense
--   cash_flow    lo que entró menos lo que salió de las cuentas disponibles,
--                incluidas transferencias (por ejemplo, pagar la tarjeta)
--   net_worth    activos menos tarjetas y préstamos
--   debts        lo que se debe en tarjetas y préstamos
--   investments  saldo de cuentas de inversión
-- =====================================================================

create or replace function public.dashboard(
  p_household uuid,
  p_from date,
  p_to date,
  p_member uuid default null,
  p_currency public.currency_code default null
) returns jsonb language plpgsql stable security invoker set search_path = '' as $$
declare
  v_base public.currency_code;
  v_currency public.currency_code;
  v_rate numeric;
  v_days integer;
  v_prev_from date;
  v_prev_to date;
  v_month date;
  v_result jsonb;
begin
  if p_to < p_from or p_to - p_from > 731 then
    raise exception 'invalid period' using errcode = 'check_violation';
  end if;

  select h.base_currency into v_base from public.households h where h.id = p_household;
  if v_base is null then
    raise exception 'household not found' using errcode = 'P0002';
  end if;
  v_currency := coalesce(p_currency, v_base);
  v_rate := coalesce(public.fx_rate(v_base, v_currency, current_date), 1);
  v_days := p_to - p_from + 1;
  v_prev_to := p_from - 1;
  v_prev_from := p_from - v_days;
  v_month := date_trunc('month', p_to)::date;

  with tx as materialized (
    -- Movimientos visibles del hogar (la RLS de transactions ya filtra), ya convertidos.
    select t.posted_at, t.direction, t.amount_base * v_rate as amount,
           public.tx_signed_amount(t.direction, t.transfer_in, t.amount_base) * v_rate as signed,
           a.type in ('debit', 'savings', 'cash', 'wallet') as liquid,
           t.transfer_group is null and t.direction <> 'transfer'
             and coalesce(c.kind::text, '') <> 'transfer' as counts,
           t.category_id
      from public.transactions t
      join public.accounts a on a.id = t.account_id
      left join public.categories c on c.id = t.category_id
     where t.household_id = p_household
       and (p_member is null or a.owner_id = p_member)
       and t.posted_at >= least(v_prev_from, (v_month - interval '23 months')::date)
  ), acc as (
    select * from public.v_account_balances b
     where b.household_id = p_household and b.is_active
       and (p_member is null or b.owner_id = p_member)
  ), kpi as (
    select
      (select coalesce(sum(balance_base), 0) from acc where type in ('debit', 'savings', 'cash', 'wallet')) * v_rate as balance,
      (select coalesce(sum(net_worth_base), 0) from acc) * v_rate as net_worth,
      (select coalesce(sum(abs(balance_base)), 0) from acc where type in ('credit_card', 'loan')) * v_rate as debts,
      (select coalesce(sum(balance_base), 0) from acc where type = 'investment') * v_rate as investments,
      coalesce(sum(amount) filter (where counts and direction = 'income' and posted_at between p_from and p_to), 0) as income,
      coalesce(sum(amount) filter (where counts and direction = 'expense' and posted_at between p_from and p_to), 0) as expense,
      coalesce(sum(amount) filter (where counts and direction = 'income' and posted_at between v_prev_from and v_prev_to), 0) as prev_income,
      coalesce(sum(amount) filter (where counts and direction = 'expense' and posted_at between v_prev_from and v_prev_to), 0) as prev_expense,
      coalesce(sum(signed) filter (where liquid and posted_at between p_from and p_to), 0) as cash_flow
    from tx
  ), months as (
    select m::date as month from generate_series(v_month - interval '11 months', v_month, interval '1 month') m
  ), monthly as (
    select m.month,
           coalesce(sum(t.amount) filter (where t.counts and t.direction = 'income'), 0) as income,
           coalesce(sum(t.amount) filter (where t.counts and t.direction = 'expense'), 0) as expense,
           coalesce(sum(t.signed) filter (where t.liquid), 0) as cash_flow
      from months m
      left join tx t on date_trunc('month', t.posted_at) = m.month
     group by m.month
  ), net_flow_after as (
    -- Patrimonio al cierre de cada mes: el actual menos lo que se ganó o gastó después.
    select m.month,
           coalesce((select sum(case when t.direction = 'income' then t.amount else -t.amount end)
                       from tx t
                      where t.counts and t.posted_at > (m.month + interval '1 month' - interval '1 day')::date), 0) as after
      from months m
  ), cats as (
    select t.category_id,
           coalesce(sum(t.amount) filter (where t.posted_at between p_from and p_to), 0) as current,
           coalesce(sum(t.amount) filter (where t.posted_at between v_prev_from and v_prev_to), 0) as previous
      from tx t
     where t.counts and t.direction = 'expense'
     group by t.category_id
  ), cats_named as (
    select c.slug, c.name, c.color, c.icon, x.current, x.previous
      from cats x left join public.categories c on c.id = x.category_id
  ), daily as (
    select d as day,
           (select coalesce(sum(t.amount), 0) from tx t
             where t.counts and t.direction = 'expense' and t.posted_at between p_from and p_from + d) as current,
           (select coalesce(sum(t.amount), 0) from tx t
             where t.counts and t.direction = 'expense' and t.posted_at between v_prev_from and v_prev_from + d) as previous
      from generate_series(0, v_days - 1) d
  ), yearly as (
    select mo as month,
           (select coalesce(sum(t.amount), 0) from tx t
             where t.counts and t.direction = 'expense'
               and t.posted_at >= make_date(extract(year from p_to)::int, mo, 1)
               and t.posted_at < make_date(extract(year from p_to)::int, mo, 1) + interval '1 month') as current,
           (select coalesce(sum(t.amount), 0) from tx t
             where t.counts and t.direction = 'expense'
               and t.posted_at >= make_date(extract(year from p_to)::int - 1, mo, 1)
               and t.posted_at < make_date(extract(year from p_to)::int - 1, mo, 1) + interval '1 month') as previous
      from generate_series(1, 12) mo
  )
  select jsonb_build_object(
    'currency', v_currency,
    'from', p_from, 'to', p_to,
    'prev_from', v_prev_from, 'prev_to', v_prev_to,
    'kpis', (select jsonb_build_object(
        'balance', round(balance, 2),
        'income', round(income, 2),
        'expense', round(expense, 2),
        'savings', round(income - expense, 2),
        'savings_rate', case when income > 0 then round((income - expense) / income, 4) end,
        'cash_flow', round(cash_flow, 2),
        'net_worth', round(net_worth, 2),
        'debts', round(debts, 2),
        'investments', round(investments, 2),
        'prev_income', round(prev_income, 2),
        'prev_expense', round(prev_expense, 2)) from kpi),
    'monthly', (select jsonb_agg(jsonb_build_object(
        'month', month, 'income', round(income, 2), 'expense', round(expense, 2),
        'cash_flow', round(cash_flow, 2)) order by month) from monthly),
    'net_worth', (select jsonb_agg(jsonb_build_object(
        'month', n.month, 'value', round((select net_worth from kpi) - n.after, 2)) order by n.month)
        from net_flow_after n),
    'by_category', coalesce((select jsonb_agg(jsonb_build_object(
        'slug', slug, 'name', name, 'color', color, 'icon', icon, 'amount', round(current, 2),
        'share', round(current / nullif((select expense from kpi), 0), 4)) order by current desc, name)
        from cats_named where current > 0), '[]'::jsonb),
    'category_compare', coalesce((select jsonb_agg(jsonb_build_object(
        'slug', slug, 'name', name, 'current', round(current, 2), 'previous', round(previous, 2))
        order by current desc, name)
        from (select * from cats_named where current > 0 or previous > 0
               order by greatest(current, previous) desc limit 6) top), '[]'::jsonb),
    'daily', (select jsonb_agg(jsonb_build_object(
        'day', day, 'current', round(current, 2), 'previous', round(previous, 2)) order by day) from daily),
    'yearly', (select jsonb_agg(jsonb_build_object(
        'month', month, 'current', round(current, 2), 'previous', round(previous, 2)) order by month) from yearly)
  ) into v_result;

  return v_result;
end $$;

revoke all on function public.dashboard(uuid, date, date, uuid, public.currency_code) from public, anon;
grant execute on function public.dashboard(uuid, date, date, uuid, public.currency_code)
  to authenticated, service_role;
