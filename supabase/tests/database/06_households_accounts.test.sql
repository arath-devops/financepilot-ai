begin;
select plan(7);

select tests.create_user('ana@test.mx', 'Ana');
select tests.create_user('beto@test.mx', 'Beto');
insert into public.household_members (household_id, user_id, role, relationship)
  values (tests.household_of('ana@test.mx'), tests.uid('beto@test.mx'), 'member', 'spouse');
insert into public.fx_rates (rate_date, base, quote, rate) values (current_date, 'USD', 'MXN', 20)
  on conflict (rate_date, base, quote) do update set rate = excluded.rate;

insert into public.accounts (household_id, owner_id, name, type, currency, current_balance, visibility) values
  (tests.household_of('ana@test.mx'), tests.uid('ana@test.mx'), 'Nómina', 'debit', 'MXN', 10000, 'household'),
  (tests.household_of('ana@test.mx'), tests.uid('ana@test.mx'), 'Dólares', 'savings', 'USD', 100, 'household'),
  (tests.household_of('ana@test.mx'), tests.uid('ana@test.mx'), 'Tarjeta', 'credit_card', 'MXN', 3000, 'household'),
  (tests.household_of('ana@test.mx'), tests.uid('ana@test.mx'), 'Privada', 'savings', 'MXN', 5000, 'private');

select tests.login('ana@test.mx');
set local role authenticated;
select is((select balance_base from public.v_account_balances where name = 'Dólares'), 2000.00::numeric,
          'USD balance converted to MXN base');
select is((select sum(net_worth_base) from public.v_account_balances), 14000.00::numeric,
          'net worth subtracts credit cards and includes own private account');
reset role;

select tests.login('beto@test.mx');
set local role authenticated;
select is((select count(*)::int from public.v_account_balances), 3, 'balances view respects private accounts');
select ok((select count(*) from public.v_latest_fx_rates where base = 'USD' and quote = 'MXN') = 1,
          'latest fx view returns one row per pair');
reset role;

-- Cambiar moneda base del hogar recalcula movimientos
insert into public.transactions (household_id, account_id, posted_at, description_raw, direction, amount, currency, dedupe_hash)
select tests.household_of('ana@test.mx'), id, current_date, 'compra', 'expense', 200, 'MXN', 'rb1'
  from public.accounts where name = 'Nómina';
select tests.login('ana@test.mx');
set local role authenticated;
update public.households set base_currency = 'USD' where id = tests.household_of('ana@test.mx');
select throws_ok(
  $$update public.households set owner_id = tests.uid('beto@test.mx') where id = tests.household_of('ana@test.mx')$$,
  '42501', null, 'ownership cannot be reassigned through update');
reset role;
select is((select amount_base from public.transactions where dedupe_hash = 'rb1'), 10.00::numeric,
          'changing base currency recalculates amount_base');

select tests.login('beto@test.mx');
set local role authenticated;
update public.households set base_currency = 'EUR' where id = tests.household_of('ana@test.mx');
reset role;
select is((select base_currency::text from public.households where id = tests.household_of('ana@test.mx')), 'USD',
          'plain members cannot change household settings');

select * from finish();
rollback;
