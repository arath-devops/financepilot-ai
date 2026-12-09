begin;
select plan(10);

select tests.create_user('ana@test.mx');
select tests.create_user('beto@test.mx');
insert into public.household_members (household_id, user_id, role, relationship)
values (tests.household_of('ana@test.mx'), tests.uid('beto@test.mx'), 'viewer', 'spouse');

insert into public.accounts (household_id, owner_id, name, type, currency, current_balance)
values
  (tests.household_of('ana@test.mx'), tests.uid('ana@test.mx'), 'Nómina', 'debit', 'MXN', 1000),
  (tests.household_of('ana@test.mx'), tests.uid('ana@test.mx'), 'TDC', 'credit_card', 'MXN', 500);

select tests.login('ana@test.mx');
set local role authenticated;

insert into public.transactions (household_id, account_id, created_by, posted_at, description_raw, direction, amount)
select household_id, id, tests.uid('ana@test.mx'), current_date, 'OXXO', 'expense', 100
  from public.accounts where name = 'Nómina';
select is((select current_balance from public.accounts where name = 'Nómina'), 900.00::numeric,
          'manual expense lowers a debit balance');

insert into public.transactions (household_id, account_id, created_by, posted_at, description_raw, direction, amount)
select household_id, id, tests.uid('ana@test.mx'), current_date, 'Amazon', 'expense', 200
  from public.accounts where name = 'TDC';
select is((select current_balance from public.accounts where name = 'TDC'), 700.00::numeric,
          'expense on a credit card raises what is owed');

update public.transactions set amount = 150 where description_raw = 'OXXO';
select is((select current_balance from public.accounts where name = 'Nómina'), 850.00::numeric,
          'editing the amount adjusts the balance');

select lives_ok($$
  select public.create_transfer(
    (select id from public.accounts where name = 'Nómina'),
    (select id from public.accounts where name = 'TDC'),
    300, current_date, 'Pago tarjeta')
$$, 'transfer between own accounts');
select is((select current_balance from public.accounts where name = 'Nómina'), 550.00::numeric,
          'transfer takes money out of the source');
select is((select current_balance from public.accounts where name = 'TDC'), 400.00::numeric,
          'transfer pays down the card');
select is((select sum(signed_amount)::numeric from public.v_transactions where direction = 'transfer'), 0::numeric,
          'transfer legs net to zero');

delete from public.transactions where direction = 'transfer' and transfer_in = false;
select is((select count(*)::int from public.transactions where direction = 'transfer'), 0,
          'deleting one leg deletes the other');
select is((select current_balance from public.accounts where name = 'TDC'), 700.00::numeric,
          'deleting a transfer restores both balances');
reset role;

select tests.login('beto@test.mx');
set local role authenticated;
select throws_ok($$
  insert into public.transactions (household_id, account_id, created_by, posted_at, description_raw, direction, amount)
  select household_id, id, tests.uid('beto@test.mx'), current_date, 'x', 'expense', 1
    from public.accounts where name = 'Nómina'
$$, '42501', null, 'viewers cannot add movements');
reset role;

select * from finish();
rollback;
