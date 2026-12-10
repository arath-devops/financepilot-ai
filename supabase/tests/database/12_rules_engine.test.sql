begin;
select plan(21);

-- Hogar de Ana con Beto como miembro; Carlos es de otro hogar.
select tests.create_user('ana@test.mx');
select tests.create_user('beto@test.mx');
select tests.create_user('carlos@test.mx');
insert into public.household_members (household_id, user_id, role, relationship)
values (tests.household_of('ana@test.mx'), tests.uid('beto@test.mx'), 'member', 'spouse');

insert into public.accounts (household_id, owner_id, name, type, currency, visibility, current_balance, low_balance_threshold) values
  (tests.household_of('ana@test.mx'), tests.uid('ana@test.mx'), 'Nómina', 'debit', 'MXN', 'household', 0, null),
  (tests.household_of('ana@test.mx'), tests.uid('beto@test.mx'), 'Privada Beto', 'debit', 'MXN', 'private', 1500, 1000);

create temp table cat on commit drop as
  select slug, id from public.categories where household_id is null;
create temp table acc on commit drop as select name, id, household_id, owner_id from public.accounts;
create temp table rul on commit drop as
  select template_key, id from public.financial_rules where household_id = tests.household_of('ana@test.mx');
grant select on cat, acc, rul to authenticated;
select set_config('test.prev_month', private.month_name((date_trunc('month', current_date) - interval '1 month')::date), true);

create or replace function pg_temp.tx(p_account text, p_category text, p_amount numeric,
                                      p_day date default current_date, p_direction text default 'expense')
returns void language sql as $$
  insert into public.transactions (household_id, account_id, created_by, posted_at, description_raw,
                                   direction, amount, category_id)
  select a.household_id, a.id, a.owner_id, p_day, 'MOV ' || p_category, p_direction::public.tx_direction, p_amount, c.id
    from acc a, cat c where a.name = p_account and c.slug = p_category;
$$;

-- ---------------------------------------------------------------------
-- Plantillas y copia por hogar
-- ---------------------------------------------------------------------
select is((select count(*)::int from public.financial_rules where household_id is null), 6, 'six system templates');
select results_eq(
  $$select template_key, enabled from public.financial_rules
     where household_id = tests.household_of('carlos@test.mx') order by template_key$$,
  $$values ('budget_overrun_10', false), ('budget_thresholds', true), ('category_spike', true),
           ('goal_behind', true), ('low_balance', true), ('savings_rate_low', true)$$,
  'every new household gets its own copy of the templates');

-- ---------------------------------------------------------------------
-- Permisos y validación
-- ---------------------------------------------------------------------
set local role anon;
select throws_ok($$select * from public.financial_rules$$, '42501', null, 'anonymous users cannot read rules');
reset role;

select tests.login('carlos@test.mx');
set local role authenticated;
select is((select count(*)::int from public.financial_rules where household_id = tests.household_of('ana@test.mx')), 0,
  'other households cannot see the rules');
select throws_ok($$select public.preview_rule((select id from rul where template_key = 'low_balance'))$$, 'P0002', null,
  'nor preview them');
reset role;

select tests.login('ana@test.mx');
set local role authenticated;
select throws_ok(
  $$insert into public.financial_rules (household_id, user_id, name, metric, operator, threshold, action)
    values (tests.household_of('ana@test.mx'), tests.uid('beto@test.mx'), 'De Beto', 'savings_rate', '<', 0.2, 'insight')$$,
  '42501', null, 'nobody can create a personal rule for someone else');
select throws_ok(
  $$insert into public.financial_rules (household_id, name, metric, operator, action)
    values (tests.household_of('ana@test.mx'), 'Sin umbral', 'category_spend_change', '>', 'insight')$$,
  '23514', null, 'a rule needs a threshold unless its metric has a default');
select throws_ok(
  $$insert into public.financial_rules (household_id, name, metric, params, operator, threshold, action)
    values (tests.household_of('ana@test.mx'), 'Cuenta ajena', 'account_balance',
            jsonb_build_object('account_id', (select id from acc where name = 'Privada Beto')), '<', 500, 'alert')$$,
  '23514', null, 'a household rule cannot point at someone''s private account');

-- Ejemplo 1: gasto > presupuesto + 10 % → alerta. Ana la enciende.
update public.financial_rules set enabled = true where id = (select id from rul where template_key = 'budget_overrun_10');
insert into public.budgets (household_id, category_id, amount)
values (tests.household_of('ana@test.mx'), (select id from cat where slug = 'compras'), 1000);
reset role;

-- ---------------------------------------------------------------------
-- Resultados
-- ---------------------------------------------------------------------
select pg_temp.tx('Nómina', 'compras', 1150);
select results_eq(
  $$select title, severity::text, type::text from public.alerts where data ->> 'category_id' = (select id::text from cat where slug = 'compras')
     order by data ->> 'rule_id' = (select id::text from rul where template_key = 'budget_overrun_10')$$,
  $$values ('Te pasaste del presupuesto de Compras', 'critical', 'budget_threshold'),
           ('Vas 115 % del presupuesto de Compras', 'critical', 'budget_threshold')$$,
  'budget > 110 % fires the custom rule next to the built-in 100 % alert');

-- El mes pasado: ingreso 10,000; gastos 1,000 en viajes y 8,500 en vivienda → ahorro 5 %.
select pg_temp.tx('Nómina', 'ingresos', 10000, (date_trunc('month', current_date) - interval '1 month')::date, 'income');
select pg_temp.tx('Nómina', 'viajes', 1000, (date_trunc('month', current_date) - interval '1 month')::date);
select pg_temp.tx('Nómina', 'vivienda', 8500, (date_trunc('month', current_date) - interval '1 month')::date);
select results_eq(
  $$select kind, title from public.insights where rule_id = (select id from rul where template_key = 'savings_rate_low')$$,
  $$values ('recommendation', 'En ' || private.month_name((date_trunc('month', current_date) - interval '1 month')::date)
                              || ' ahorraste el 5 % de tus ingresos')$$,
  'example: saving less than 10 % of income → recommendation');

-- Ejemplo 3: este mes ya van 1,500 en viajes contra 1,000 → +50 %.
select pg_temp.tx('Nómina', 'viajes', 1500, date_trunc('month', current_date)::date);
select results_eq(
  $$select kind, title, body, impact_amount from public.insights where rule_id = (select id from rul where template_key = 'category_spike')$$,
  $$values ('insight', 'Tu gasto en Viajes subió 50 %',
            'Llevas $1,500.00 este mes; a estas alturas del mes pasado ibas en $1,000.00.', 500.00)$$,
  'example: a category growing 30 % or more → insight');
select pg_temp.tx('Nómina', 'viajes', 300, date_trunc('month', current_date)::date);
select is((select count(*)::int from public.insights where rule_id = (select id from rul where template_key = 'category_spike')), 1,
  'the same insight never repeats within the month');

-- Ejemplo 2: ahorro de la meta < lo esperado → recomendación.
insert into public.goals (household_id, owner_id, name, target_amount, target_date, created_at)
values (tests.household_of('ana@test.mx'), tests.uid('ana@test.mx'), 'Vacaciones', 12000,
        current_date + 182, now() - interval '182 days');
select results_eq(
  $$select kind, title, body from public.insights where rule_id = (select id from rul where template_key = 'goal_behind')$$,
  $$values ('recommendation', 'Tu meta Vacaciones va atrasada',
            'Llevas $0.00 de $12,000.00; a estas alturas deberías ir en $6,000.00. Ahorrar $2,000.00 al mes te pone al día.')$$,
  'example: a goal behind schedule → recommendation with what to save');

-- Saldo bajo en la cuenta privada de Beto: sólo le llega a él.
select pg_temp.tx('Privada Beto', 'salud', 600);
select results_eq(
  $$select user_id, title, body, severity::text from public.alerts where type = 'low_balance'$$,
  $$values (tests.uid('beto@test.mx'), 'Saldo bajo en Privada Beto', 'Te quedan $900.00; tu mínimo es $1,000.00.', 'warning')$$,
  'low balance alerts the account owner');

select tests.login('ana@test.mx');
set local role authenticated;
select is((select count(*)::int from public.alerts where type = 'low_balance'), 0,
  'others in the household do not see it');
select is(jsonb_array_length(public.preview_rule((select id from rul where template_key = 'low_balance'))), 1,
  'preview hides other people''s private accounts');
select is((select count(*)::int from public.insights), 3, 'household insights are visible to members');

-- Apagar una regla la detiene.
update public.financial_rules set enabled = false where id = (select id from rul where template_key = 'category_spike');
reset role;
select pg_temp.tx('Nómina', 'salud', 200, (date_trunc('month', current_date) - interval '1 month')::date);
select pg_temp.tx('Nómina', 'salud', 3000, date_trunc('month', current_date)::date);
select is((select count(*)::int from public.insights where data ->> 'category_id' = (select id::text from cat where slug = 'salud')), 0,
  'a disabled rule stays quiet');

-- Regla personal de Beto: sólo él la ve.
select tests.login('beto@test.mx');
set local role authenticated;
select is(
  (select (e ->> 'matched')::boolean from jsonb_array_elements(public.preview_rule((select id from rul where template_key = 'low_balance'))) e
    where e -> 'data' ->> 'account_id' = (select id::text from acc where name = 'Privada Beto')),
  true, 'the owner previews their own account');
insert into public.financial_rules (household_id, user_id, name, metric, operator, threshold, action, title_template)
values (tests.household_of('ana@test.mx'), tests.uid('beto@test.mx'), 'Mi ahorro', 'savings_rate', '<', 0.5, 'insight',
        'Ahorro de {month}: {rate_pct} %');
select is((select title from public.insights where user_id = tests.uid('beto@test.mx')),
  'Ahorro de ' || current_setting('test.prev_month') || ': 3 %',
  'a personal rule runs right away with its own template');
reset role;

select tests.login('ana@test.mx');
set local role authenticated;
select is((select count(*)::int from public.financial_rules where user_id is not null), 0,
  'personal rules are private to their owner');
reset role;

select * from finish();
rollback;
