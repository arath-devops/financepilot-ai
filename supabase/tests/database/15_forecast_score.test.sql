begin;
select plan(10);

-- Ana: cuenta compartida con 3 meses de ingreso 20,000 y gasto 15,000, y una
-- cuenta privada que no debe entrar a las cifras del hogar.
select tests.create_user('ana@test.mx');
select tests.create_user('beto@test.mx');
insert into public.accounts (household_id, owner_id, name, type, visibility) values
  (tests.household_of('ana@test.mx'), tests.uid('ana@test.mx'), 'Nómina', 'debit', 'household'),
  (tests.household_of('ana@test.mx'), tests.uid('ana@test.mx'), 'Privada', 'debit', 'private'),
  (tests.household_of('beto@test.mx'), tests.uid('beto@test.mx'), 'Beto', 'debit', 'household');

insert into public.transactions (household_id, account_id, created_by, posted_at, description_raw, direction, amount)
select a.household_id, a.id, a.owner_id, (date_trunc('month', current_date) - make_interval(months => m))::date + 14 + d.k,
       d.what, d.dir::public.tx_direction, d.amount
  from public.accounts a, generate_series(1, 3) m,
       (values (0, 'NOMINA', 'income', 20000), (1, 'SUPER', 'expense', 15000)) d(k, what, dir, amount)
 where a.name = 'Nómina';
insert into public.transactions (household_id, account_id, created_by, posted_at, description_raw, direction, amount)
select a.household_id, a.id, a.owner_id, (date_trunc('month', current_date) - interval '1 month')::date + 3, 'BONO', 'income', 100000
  from public.accounts a where a.name = 'Privada';
-- Beto: sólo gasta.
insert into public.transactions (household_id, account_id, created_by, posted_at, description_raw, direction, amount)
select a.household_id, a.id, a.owner_id, (date_trunc('month', current_date) - interval '1 month')::date + 5, 'RENTA', 'expense', 5000
  from public.accounts a where a.name = 'Beto';
update public.accounts set current_balance = 45000 where name = 'Nómina';
update public.accounts set current_balance = 1000 where name = 'Beto';

-- Ayer tenía 95 puntos.
insert into public.financial_scores (household_id, computed_on, score, components)
values (tests.household_of('ana@test.mx'), current_date - 1, 95, '{}');

-- Ana lo pide desde la app.
select tests.login('ana@test.mx');
set local role authenticated;
select lives_ok($$select public.refresh_financial_health(tests.household_of('ana@test.mx'))$$,
  'a member can refresh the forecast and score');
select is((select count(*) from public.forecasts)::int, 9, '3 horizons x 3 scenarios');
select results_eq(
  $$select history_months::int, monthly_income, monthly_expense, (series -> -1 ->> 'balance')::numeric,
           jsonb_array_length(series), negative_on
      from public.forecasts where scenario = 'probable' and horizon_days = 90$$,
  $$values (3, 20000::numeric, 15000::numeric, 60000::numeric, 4, null::date)$$,
  'probable: median income and expense of shared accounts, one point per month');
select is((select monthly_income from public.forecasts where scenario = 'conservative' and horizon_days = 365),
  20000::numeric, 'private income never enters the household forecast');

-- 20 (ahorro 25 %) + 7.5 (3 de 6 meses) + 15 (sin deudas) + 10 (ingreso estable) de 60 posibles.
select results_eq(
  $$select score::int, (components -> 'emergency_fund' ->> 'points')::numeric, components -> 'budget_adherence' ->> 'points'
      from public.financial_scores where computed_on = current_date$$,
  $$values (88, 7.5::numeric, null::text)$$,
  'the score weighs only the components with data');
select is((select count(*) from public.alerts where type = 'score_drop')::int, 1, 'a drop of 5 points or more warns');
select lives_ok($$select public.refresh_financial_health(tests.household_of('ana@test.mx'))$$, 'refreshing twice is fine');
select is((select count(*) from public.alerts where type = 'score_drop')::int, 1, 'only once a day');
select throws_ok($$select public.refresh_financial_health(tests.household_of('beto@test.mx'))$$,
  'P0002', null, 'other households are off limits');
reset role;

-- El job diario: Beto se queda sin saldo en menos de 30 días.
select private.refresh_all_financial_health();
select is((select negative_on from public.alerts a join public.forecasts f on f.household_id = a.household_id
            where a.type = 'negative_forecast' and f.scenario = 'probable' and f.horizon_days = 90),
  current_date + 7, 'a balance running out within 30 days warns, with the day it hits zero');

select * from finish();
rollback;
