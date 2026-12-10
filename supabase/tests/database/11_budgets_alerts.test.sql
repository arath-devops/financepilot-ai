begin;
select plan(17);

-- Hogar de Ana con Beto como miembro; Carlos es de otro hogar.
select tests.create_user('ana@test.mx');
select tests.create_user('beto@test.mx');
select tests.create_user('carlos@test.mx');
insert into public.household_members (household_id, user_id, role, relationship)
values (tests.household_of('ana@test.mx'), tests.uid('beto@test.mx'), 'member', 'spouse');

insert into public.accounts (household_id, owner_id, name, type, currency, visibility) values
  (tests.household_of('ana@test.mx'), tests.uid('ana@test.mx'), 'Nómina', 'debit', 'MXN', 'household'),
  (tests.household_of('ana@test.mx'), tests.uid('beto@test.mx'), 'Cuenta Beto', 'debit', 'MXN', 'household'),
  (tests.household_of('ana@test.mx'), tests.uid('beto@test.mx'), 'Privada Beto', 'debit', 'MXN', 'private');

-- Subcategoría del hogar: lo que se gasta en Café cuenta para Alimentación.
insert into public.categories (household_id, slug, name, kind, parent_id)
values (tests.household_of('ana@test.mx'), 'cafe', 'Café', 'expense',
        (select id from public.categories where slug = 'alimentacion' and household_id is null));

create temp table cat on commit drop as
  select slug, id from public.categories
   where household_id is null or household_id = tests.household_of('ana@test.mx');
create temp table acc on commit drop as select name, id, household_id, owner_id from public.accounts;
grant select on cat, acc to authenticated;

create or replace function pg_temp.spend(p_account text, p_category text, p_amount numeric,
                                         p_day date default current_date)
returns void language sql as $$
  insert into public.transactions (household_id, account_id, created_by, posted_at, description_raw,
                                   direction, amount, category_id)
  select a.household_id, a.id, a.owner_id, p_day, 'GASTO ' || p_category, 'expense', p_amount, c.id
    from acc a, cat c where a.name = p_account and c.slug = p_category;
$$;

create or replace function pg_temp.budget_alerts(p_budget uuid)
returns setof public.alerts language sql as $$
  select * from public.alerts where data ->> 'budget_id' = p_budget::text order by created_at, (data ->> 'threshold')::numeric;
$$;

-- Un gasto viejo (otro periodo) nunca dispara ni cuenta.
select pg_temp.spend('Nómina', 'alimentacion', 5000, (date_trunc('month', current_date) - interval '40 days')::date);

-- Ana crea los presupuestos con su sesión.
select tests.login('ana@test.mx');
set local role authenticated;

select throws_ok(
  $$insert into public.budgets (household_id, category_id, amount)
    values (tests.household_of('ana@test.mx'), (select id from cat where slug = 'ingresos'), 1000)$$,
  '23514', null, 'a budget only makes sense for an expense category');
select throws_ok(
  $$insert into public.budgets (household_id, category_id, member_id, amount)
    values (tests.household_of('ana@test.mx'), (select id from cat where slug = 'salud'), tests.uid('carlos@test.mx'), 1000)$$,
  '23514', null, 'a personal budget must belong to someone in the household');

insert into public.budgets (household_id, category_id, amount)
values (tests.household_of('ana@test.mx'), (select id from cat where slug = 'alimentacion'), 1000);
insert into public.budgets (household_id, category_id, member_id, amount)
values (tests.household_of('ana@test.mx'), (select id from cat where slug = 'entretenimiento'), tests.uid('beto@test.mx'), 500);
insert into public.budgets (household_id, category_id, amount, rollover)
values (tests.household_of('ana@test.mx'), (select id from cat where slug = 'transporte'), 1000, true);
reset role;

create temp table bud on commit drop as
  select c.slug, b.id from public.budgets b join public.categories c on c.id = b.category_id;
grant select on bud to authenticated;

select is((select count(*) from public.alerts)::int, 0, 'new budgets with nothing spent stay quiet');

-- 85 %: primer aviso.
select pg_temp.spend('Nómina', 'alimentacion', 850);
select results_eq(
  $$select title, body, severity::text, user_id is null, (data ->> 'threshold')::numeric
      from pg_temp.budget_alerts((select id from bud where slug = 'alimentacion'))$$,
  $$values ('Llevas el 85 % de Alimentación', 'Has gastado $850.00 de $1,000.00 este mes.', 'info', true, 0.80)$$,
  'crossing 80 % creates one household alert with a friendly message');

-- 90 %: segundo aviso.
select pg_temp.spend('Nómina', 'alimentacion', 50);
select is(
  (select array_agg(severity::text) from pg_temp.budget_alerts((select id from bud where slug = 'alimentacion'))),
  array['info', 'warning'], 'crossing 90 % adds a warning');

-- Un import que salta de 90 % a 120 %: un solo aviso, el más alto.
insert into public.transactions (household_id, account_id, created_by, posted_at, description_raw, direction, amount, category_id)
select a.household_id, a.id, a.owner_id, current_date, d, 'expense', 150, (select id from cat where slug = 'alimentacion')
  from acc a, (values ('IMPORT 1'), ('IMPORT 2')) v(d) where a.name = 'Nómina';
select results_eq(
  $$select title, body, severity::text from pg_temp.budget_alerts((select id from bud where slug = 'alimentacion'))
     where (data ->> 'threshold')::numeric = 1$$,
  $$values ('Te pasaste del presupuesto de Alimentación', 'Has gastado $1,200.00 de $1,000.00 este mes.', 'critical')$$,
  'a bulk import jumping past 100 % sends a single critical alert');
select is((select count(*) from pg_temp.budget_alerts((select id from bud where slug = 'alimentacion')))::int, 3,
  'no alert for thresholds the import skipped over');

update public.transactions set concept = 'editado' where description_raw = 'IMPORT 1';
select is((select count(*) from public.alerts)::int, 3, 'editing a movement never repeats an alert');

-- Subcategoría.
select pg_temp.spend('Nómina', 'cafe', 100);

-- Presupuesto personal de Beto: 400 en su cuenta privada + 50 en la compartida = 90 %.
select pg_temp.spend('Privada Beto', 'entretenimiento', 400);
select pg_temp.spend('Cuenta Beto', 'entretenimiento', 50);
select results_eq(
  $$select user_id, severity::text from pg_temp.budget_alerts((select id from bud where slug = 'entretenimiento'))
     order by 2 desc limit 1$$,
  $$values (tests.uid('beto@test.mx'), 'warning')$$,
  'a personal budget alerts only its owner, counting their private accounts');

-- Rollover: el mes pasado sobraron 700 de transporte.
update public.budgets set created_at = now() - interval '60 days' where id = (select id from bud where slug = 'transporte');
select pg_temp.spend('Nómina', 'transporte', 300, (date_trunc('month', current_date) - interval '5 days')::date);
select pg_temp.spend('Nómina', 'transporte', 200);

select tests.login('ana@test.mx');
set local role authenticated;
select set_config('test.status', public.budget_status(tests.household_of('ana@test.mx'))::text, true);

select is(
  (select jsonb_build_object('slug', e ->> 'slug', 'spent', e -> 'spent', 'available', e -> 'available',
                             'remaining', e -> 'remaining', 'ratio', e -> 'ratio', 'status', e -> 'status')
     from jsonb_array_elements(current_setting('test.status')::jsonb) e where e ->> 'slug' = 'alimentacion'),
  '{"slug": "alimentacion", "spent": 1300.00, "available": 1000.00, "remaining": -300.00, "ratio": 1.3000, "status": "over"}'::jsonb,
  'status counts this period and subcategories, not last month');
select is(
  (select e ->> 'slug' from jsonb_array_elements(current_setting('test.status')::jsonb) with ordinality x(e, n) where n = 1),
  'alimentacion', 'the most exhausted budget comes first');
select is(
  (select jsonb_build_object('carried', e -> 'carried', 'available', e -> 'available', 'spent', e -> 'spent')
     from jsonb_array_elements(current_setting('test.status')::jsonb) e where e ->> 'slug' = 'transporte'),
  '{"carried": 700.00, "available": 1700.00, "spent": 200.00}'::jsonb,
  'rollover carries what was left last period');
select is(
  (select (e ->> 'spent')::numeric from jsonb_array_elements(current_setting('test.status')::jsonb) e
    where e ->> 'slug' = 'entretenimiento'),
  50.00, 'others in the household do not see a member''s private spending');
select is(
  (select count(*) from public.alerts where type = 'budget_threshold')::int, 3,
  'and they do not see that member''s personal alerts');
reset role;

select tests.login('beto@test.mx');
set local role authenticated;
select is(
  (select (e ->> 'spent')::numeric from jsonb_array_elements(public.budget_status(tests.household_of('ana@test.mx'))) e
    where e ->> 'slug' = 'entretenimiento'),
  450.00, 'the owner sees their full personal budget');
reset role;

select tests.login('carlos@test.mx');
set local role authenticated;
select throws_ok($$select public.budget_status(tests.household_of('ana@test.mx'))$$, 'P0002', null,
  'someone outside the household cannot read its budgets');
reset role;

set local role anon;
select throws_ok($$select public.budget_status(gen_random_uuid())$$, '42501', null, 'anonymous users cannot call it');
reset role;

select * from finish();
rollback;
