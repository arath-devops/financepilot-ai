begin;
select plan(13);

select tests.create_user('ana@test.mx', 'Ana');
select tests.create_user('beto@test.mx', 'Beto');
select tests.create_user('hijo@test.mx', 'Hijo');
select tests.create_user('extra@test.mx', 'Extraño');

-- Familia: Beto (member) y el hijo (viewer) en el hogar de Ana
insert into public.household_members (household_id, user_id, role, relationship) values
  (tests.household_of('ana@test.mx'), tests.uid('beto@test.mx'), 'member', 'spouse'),
  (tests.household_of('ana@test.mx'), tests.uid('hijo@test.mx'), 'viewer', 'child');
insert into public.fx_rates (rate_date, base, quote, rate) values (current_date - 1, 'USD', 'MXN', 18.20)
  on conflict (rate_date, base, quote) do update set rate = excluded.rate;
delete from public.fx_rates where base = 'USD' and quote = 'MXN' and rate_date = current_date;

create temp table ids (k text primary key, v uuid) on commit drop;
grant all on ids to authenticated;

select tests.login('ana@test.mx');
set local role authenticated;
with a as (
  insert into public.accounts (household_id, owner_id, name, type)
  values (tests.household_of('ana@test.mx'), auth.uid(), 'BBVA nómina', 'debit') returning id)
insert into ids select 'shared', id from a;
with b as (
  insert into public.accounts (household_id, owner_id, name, type, visibility)
  values (tests.household_of('ana@test.mx'), auth.uid(), 'Ahorro personal', 'savings', 'private') returning id)
insert into ids select 'private', id from b;

insert into public.transactions (household_id, account_id, created_by, posted_at, description_raw, direction, amount, currency, dedupe_hash)
values
  (tests.household_of('ana@test.mx'), (select v from ids where k = 'shared'), auth.uid(), current_date, 'NETFLIX.COM 1234 MX', 'expense', 10, 'USD', 'h1'),
  (tests.household_of('ana@test.mx'), (select v from ids where k = 'shared'), auth.uid(), current_date, 'NETFLIX.COM 9876', 'expense', 249, 'MXN', 'h2'),
  (tests.household_of('ana@test.mx'), (select v from ids where k = 'private'), auth.uid(), current_date, 'Retiro cajero', 'expense', 500, 'MXN', 'h3');

select is((select amount_base from public.transactions where dedupe_hash = 'h1'), 182.00::numeric, 'USD converted to household MXN');
select throws_ok(
  format($$insert into public.transactions (household_id, account_id, created_by, posted_at, description_raw, direction, amount, dedupe_hash)
           values (%L, %L, auth.uid(), current_date, 'dup', 'expense', 1, 'h1')$$,
         tests.household_of('ana@test.mx'), (select v from ids where k = 'shared')),
  '23505', null, 'same dedupe_hash on the same account is rejected');

-- Aprendizaje: corregir h1 (que la palabra clave puso en suscripciones) reclasifica h2
update public.transactions
   set category_id = (select id from public.categories where slug = 'entretenimiento' and household_id is null),
       category_source = 'user'
 where dedupe_hash = 'h1';
select is((select category_source::text from public.transactions where dedupe_hash = 'h2'), 'rule', 'correction re-categorizes same merchant');
select is((select count(*)::int from public.categorization_rules where merchant_pattern = 'netflix'), 1, 'rule learned for merchant');
reset role;

-- Beto (pareja): ve la cuenta compartida, no la privada
select tests.login('beto@test.mx');
set local role authenticated;
select is((select count(*)::int from public.accounts), 1, 'spouse sees only shared account');
select is((select count(*)::int from public.transactions), 2, 'spouse sees only shared transactions');
select throws_ok(
  format($$insert into public.transactions (household_id, account_id, created_by, posted_at, description_raw, direction, amount, dedupe_hash)
           values (%L, %L, auth.uid(), current_date, 'x', 'expense', 1, 'b1')$$,
         tests.household_of('ana@test.mx'), (select v from ids where k = 'private')),
  '42501', null, 'spouse cannot write into a private account');
reset role;

-- Hijo (viewer): lee pero no escribe
select tests.login('hijo@test.mx');
set local role authenticated;
select is((select count(*)::int from public.transactions), 2, 'viewer reads shared transactions');
select throws_ok(
  format($$insert into public.transactions (household_id, account_id, created_by, posted_at, description_raw, direction, amount, dedupe_hash)
           values (%L, %L, auth.uid(), current_date, 'x', 'expense', 1, 'v1')$$,
         tests.household_of('ana@test.mx'), (select v from ids where k = 'shared')),
  '42501', null, 'viewer cannot insert transactions');
update public.transactions set amount = 1 where dedupe_hash = 'h2';
reset role;
select is((select amount from public.transactions where dedupe_hash = 'h2'), 249.00::numeric, 'viewer update has no effect');

-- Extraño: no ve nada y no puede usar cuentas ajenas en su hogar
select tests.login('extra@test.mx');
set local role authenticated;
select is((select count(*)::int from public.transactions), 0, 'stranger sees no transactions');
select is((select count(*)::int from public.accounts), 0, 'stranger sees no accounts');
select throws_ok(
  format($$insert into public.transactions (household_id, account_id, created_by, posted_at, description_raw, direction, amount, dedupe_hash)
           values (%L, %L, auth.uid(), current_date, 'x', 'expense', 1, 'e1')$$,
         tests.household_of('extra@test.mx'), (select v from ids where k = 'shared')),
  null, null, 'stranger cannot attach a foreign account to own household');
reset role;

select * from finish();
rollback;
