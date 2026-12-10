begin;
select plan(12);

-- Hogar de Ana con Beto; Beto tiene además una cuenta privada.
select tests.create_user('ana@test.mx');
select tests.create_user('beto@test.mx');
insert into public.household_members (household_id, user_id, role, relationship)
values (tests.household_of('ana@test.mx'), tests.uid('beto@test.mx'), 'member', 'spouse');
insert into public.accounts (household_id, owner_id, name, type, currency, visibility) values
  (tests.household_of('ana@test.mx'), tests.uid('ana@test.mx'), 'Nómina', 'debit', 'MXN', 'household'),
  (tests.household_of('ana@test.mx'), tests.uid('beto@test.mx'), 'Privada Beto', 'debit', 'MXN', 'private');

create temp table acc on commit drop as select name, id, household_id, owner_id from public.accounts;

create or replace function pg_temp.charge(p_account text, p_desc text, p_amount numeric, p_day date)
returns void language sql as $$
  insert into public.transactions (household_id, account_id, created_by, posted_at, description_raw,
                                   direction, amount)
  select a.household_id, a.id, a.owner_id, p_day, p_desc, 'expense', p_amount from acc a where a.name = p_account;
$$;

-- Netflix cada mes, con alza en el último cargo.
select pg_temp.charge('Nómina', 'NETFLIX.COM', 199, (current_date - interval '2 months')::date);
select pg_temp.charge('Nómina', 'NETFLIX.COM', 199, (current_date - interval '1 month')::date);
select is((select count(*) from public.subscriptions)::int, 0, 'two charges are not a pattern yet');
select pg_temp.charge('Nómina', 'NETFLIX.COM', 249, current_date);

select results_eq(
  $$select name, amount, frequency::text, last_charge_date, next_charge_date, status::text from public.subscriptions$$,
  $$values ('Netflix', 249.00::numeric, 'monthly', current_date, (current_date + interval '1 month')::date, 'active')$$,
  'three monthly charges become a subscription with its next charge');
select results_eq(
  $$select title, body, user_id is null from public.alerts where type = 'subscription_price_increase'$$,
  $$values ('Subió el precio de Netflix', 'Pasó de $199.00 a $249.00.', true)$$,
  'a price increase is announced to the household');

-- Irregular (no es suscripción) y privado (no se comparte).
select pg_temp.charge('Nómina', 'OXXO', 80, current_date - 50);
select pg_temp.charge('Nómina', 'OXXO', 80, current_date - 45);
select pg_temp.charge('Nómina', 'OXXO', 80, current_date - 2);
select pg_temp.charge('Privada Beto', 'SPOTIFY', 129, (current_date - interval '2 months')::date);
select pg_temp.charge('Privada Beto', 'SPOTIFY', 129, (current_date - interval '1 month')::date);
select pg_temp.charge('Privada Beto', 'SPOTIFY', 129, current_date);
select is((select array_agg(name) from public.subscriptions), array['Netflix'],
  'irregular charges and private accounts never become household subscriptions');

-- Duplicado: lo capturó a mano y luego volvió a aparecer.
select pg_temp.charge('Privada Beto', 'AMAZON MX', 500, current_date - 1);
select pg_temp.charge('Privada Beto', 'AMAZON MX', 500, current_date);
select is((select count(*) from public.transactions where duplicate_of is not null)::int, 1,
  'the second identical charge points to the first');
select results_eq(
  $$select title, user_id = tests.uid('beto@test.mx') from public.alerts where type = 'duplicate_charge'$$,
  $$values ('Posible cargo duplicado: Amazon', true)$$,
  'a duplicate on a private account only reaches its owner');

-- Dos filas iguales del mismo archivo son normales.
insert into public.import_jobs (household_id, account_id, uploaded_by, file_name, file_type)
select household_id, id, owner_id, 'nov.csv', 'csv' from acc where name = 'Nómina';
insert into public.transactions (household_id, account_id, created_by, import_job_id, posted_at, description_raw,
                                 direction, amount)
select a.household_id, a.id, a.owner_id, j.id, current_date - 3, 'STARBUCKS', 'expense', 75
  from acc a, public.import_jobs j, generate_series(1, 2)
 where a.name = 'Nómina' and j.file_name = 'nov.csv';
select is((select count(*) from public.transactions where description_raw = 'STARBUCKS' and duplicate_of is not null)::int, 0,
  'identical rows of the same statement are not duplicates');

-- Sospechoso: 10 veces lo de siempre.
select pg_temp.charge('Nómina', 'GASOLINERA PEMEX', 800, current_date - 20);
select pg_temp.charge('Nómina', 'GASOLINERA PEMEX', 800, current_date - 10);
select pg_temp.charge('Nómina', 'GASOLINERA PEMEX', 800, current_date - 5);
select pg_temp.charge('Nómina', 'GASOLINERA PEMEX', 8000, current_date);
select results_eq(
  $$select suspicious_score, suspicious_reason from public.transactions where amount = 8000$$,
  $$values (0.7::real, 'amount_outlier')$$,
  'an outlier amount is flagged');
select is((select count(*) from public.alerts where type = 'suspicious_charge')::int, 1,
  'and announced once');

-- Recordatorio 3 días antes.
update public.subscriptions set next_charge_date = current_date + 2;
select is(private.subscription_reminders(), 1, 'a charge in two days gets a reminder');
select is(private.subscription_reminders(), 0, 'only once');

-- Beto (miembro) puede marcarla como ignorada; un hogar ajeno no la ve.
select tests.login('beto@test.mx');
set local role authenticated;
update public.subscriptions set status = 'ignored';
reset role;
select is((select status::text from public.subscriptions), 'ignored', 'members can ignore a subscription');

select * from finish();
rollback;
