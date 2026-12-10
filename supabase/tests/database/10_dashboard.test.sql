begin;
select plan(15);

-- Hogar de Ana (MXN) con Beto como editor. Beto tiene una cuenta privada.
select tests.create_user('ana@test.mx');
select tests.create_user('beto@test.mx');
select tests.create_user('carlos@test.mx');
insert into public.household_members (household_id, user_id, role, relationship)
values (tests.household_of('ana@test.mx'), tests.uid('beto@test.mx'), 'member', 'spouse');
insert into public.fx_rates (rate_date, base, quote, rate) values ('2026-01-01', 'USD', 'MXN', 20)
  on conflict (rate_date, base, quote) do update set rate = excluded.rate;
delete from public.fx_rates where base = 'USD' and quote = 'MXN' and rate_date > '2026-01-01';
delete from public.fx_rates where base = 'MXN' and quote = 'USD';

insert into public.accounts (household_id, owner_id, name, type, currency, current_balance, visibility) values
  (tests.household_of('ana@test.mx'), tests.uid('ana@test.mx'), 'Nómina', 'debit', 'MXN', 0, 'household'),
  (tests.household_of('ana@test.mx'), tests.uid('ana@test.mx'), 'Tarjeta', 'credit_card', 'MXN', 0, 'household'),
  (tests.household_of('ana@test.mx'), tests.uid('ana@test.mx'), 'Inversión', 'investment', 'MXN', 0, 'household'),
  (tests.household_of('ana@test.mx'), tests.uid('beto@test.mx'), 'Ahorro Beto', 'savings', 'MXN', 0, 'household'),
  (tests.household_of('ana@test.mx'), tests.uid('beto@test.mx'), 'Privada Beto', 'debit', 'MXN', 0, 'private');

create temp table fx (account text, posted date, description text, direction public.tx_direction, amount numeric);
insert into fx values
  ('Nómina', '2026-10-02', 'NOMINA EMPRESA', 'income', 18000),
  ('Nómina', '2026-10-15', 'WALMART SUC 1', 'expense', 1000),
  ('Nómina', '2026-11-01', 'NOMINA EMPRESA', 'income', 20000),
  ('Nómina', '2026-11-05', 'OXXO 1234', 'expense', 500),
  ('Nómina', '2026-11-10', 'WALMART SUC 1', 'expense', 1500),
  ('Tarjeta', '2026-11-12', 'NETFLIX.COM', 'expense', 300),
  ('Ahorro Beto', '2026-11-15', 'CINEPOLIS', 'expense', 200),
  ('Privada Beto', '2026-11-16', 'REGALO SORPRESA', 'expense', 999),
  ('Nómina', '2026-12-01', 'NOMINA EMPRESA', 'income', 20000);
insert into public.transactions (household_id, account_id, created_by, posted_at, description_raw, direction, amount)
select a.household_id, a.id, a.owner_id, f.posted, f.description, f.direction, f.amount
  from fx f join public.accounts a on a.name = f.account;

select tests.login('ana@test.mx');
set local role authenticated;
select public.create_transfer(
  (select id from public.accounts where name = 'Nómina'), (select id from public.accounts where name = 'Tarjeta'),
  2000, '2026-11-20', 'PAGO TARJETA');
reset role;

-- Saldos declarados al día de hoy.
update public.accounts set current_balance = case name
  when 'Nómina' then 10000 when 'Tarjeta' then 3000 when 'Inversión' then 5000
  when 'Ahorro Beto' then 2000 else 999 end;

select tests.login('ana@test.mx');
set local role authenticated;
select set_config('test.dash', public.dashboard(tests.household_of('ana@test.mx'), '2026-11-01', '2026-11-30')::text, true);

select is(
  (select j -> 'kpis' from (select current_setting('test.dash')::jsonb as j) d),
  '{"balance": 12000, "income": 20000, "expense": 2500, "savings": 17500, "savings_rate": 0.8750,
    "cash_flow": 15800, "net_worth": 14000, "debts": 3000, "investments": 5000,
    "prev_income": 18000, "prev_expense": 1000}'::jsonb,
  'the 8 KPIs match the hand-computed reference (private account and transfers excluded)');
select is((select j ->> 'prev_from' from (select current_setting('test.dash')::jsonb as j) d), '2026-10-02', 'previous period has the same length');
select is(
  (select j -> 'by_category' from (select current_setting('test.dash')::jsonb as j) d),
  '[{"slug": "supermercado", "name": "Supermercado", "color": "#EAB308", "icon": "shopping_cart", "amount": 1500, "share": 0.6000},
    {"slug": "alimentacion", "name": "Alimentación", "color": "#F97316", "icon": "restaurant", "amount": 500, "share": 0.2000},
    {"slug": "suscripciones", "name": "Suscripciones", "color": "#A855F7", "icon": "autorenew", "amount": 300, "share": 0.1200},
    {"slug": "entretenimiento", "name": "Entretenimiento", "color": "#EC4899", "icon": "movie", "amount": 200, "share": 0.0800}]'::jsonb,
  'spending by category with shares');
select is(
  (select j -> 'category_compare' -> 0 from (select current_setting('test.dash')::jsonb as j) d),
  '{"slug": "supermercado", "name": "Supermercado", "current": 1500, "previous": 1000}'::jsonb,
  'category compare puts this period next to the previous one');
select is(
  (select j -> 'monthly' -> 11 from (select current_setting('test.dash')::jsonb as j) d),
  '{"month": "2026-11-01", "income": 20000, "expense": 2500, "cash_flow": 15800}'::jsonb,
  'monthly series ends on the selected month');
select is((select jsonb_array_length(j -> 'monthly') from (select current_setting('test.dash')::jsonb as j) d), 12, 'twelve months of income vs expenses');
select is(
  (select j -> 'net_worth' -> 11 from (select current_setting('test.dash')::jsonb as j) d),
  '{"month": "2026-11-01", "value": -6000}'::jsonb,
  'net worth at month end subtracts what came in afterwards');
select is(
  (select j -> 'net_worth' -> 10 from (select current_setting('test.dash')::jsonb as j) d),
  '{"month": "2026-10-01", "value": -23500}'::jsonb,
  'and keeps walking back month by month');
select is(
  (select j -> 'daily' -> 29 from (select current_setting('test.dash')::jsonb as j) d),
  '{"day": 29, "current": 2500, "previous": 1000}'::jsonb,
  'cumulative daily spending against the previous period');
select is(
  (select jsonb_build_array(j -> 'yearly' -> 9, j -> 'yearly' -> 10) from (select current_setting('test.dash')::jsonb as j) d),
  '[{"month": 10, "current": 1000, "previous": 0}, {"month": 11, "current": 2500, "previous": 0}]'::jsonb,
  'year over year by month');

select is(
  public.dashboard(tests.household_of('ana@test.mx'), '2026-11-01', '2026-11-30', tests.uid('beto@test.mx')) -> 'kpis'
    -> 'expense', '200'::jsonb, 'member filter only counts that member''s accounts');
select is(
  public.dashboard(tests.household_of('ana@test.mx'), '2026-11-01', '2026-11-30', null, 'USD') -> 'kpis'
    -> 'expense', '125.00'::jsonb, 'amounts convert to the requested currency');
reset role;

select tests.login('beto@test.mx');
set local role authenticated;
select is(
  public.dashboard(tests.household_of('ana@test.mx'), '2026-11-01', '2026-11-30', tests.uid('beto@test.mx')) -> 'kpis'
    -> 'expense', '1199'::jsonb, 'the owner of a private account does see it');
reset role;

select tests.login('carlos@test.mx');
set local role authenticated;
select throws_ok(
  format($$select public.dashboard(%L, '2026-11-01', '2026-11-30')$$, tests.household_of('ana@test.mx')),
  'P0002', null, 'outsiders get nothing');
select throws_ok(
  format($$select public.dashboard(%L, '2026-11-30', '2026-11-01')$$, tests.household_of('carlos@test.mx')),
  '23514', null, 'periods must make sense');
reset role;

select * from finish();
rollback;
