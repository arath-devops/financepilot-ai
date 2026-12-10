begin;
select plan(13);

-- Hogar de Ana con Beto.
select tests.create_user('ana@test.mx');
select tests.create_user('beto@test.mx');
insert into public.household_members (household_id, user_id, role, relationship)
values (tests.household_of('ana@test.mx'), tests.uid('beto@test.mx'), 'member', 'spouse');

insert into public.debts (household_id, owner_id, name, type, balance, annual_rate, minimum_payment, due_day, visibility) values
  (tests.household_of('ana@test.mx'), tests.uid('ana@test.mx'), 'Tarjeta', 'credit_card', 3000, 0.48, 500,
   extract(day from current_date + 2)::int, 'household'),
  (tests.household_of('ana@test.mx'), tests.uid('ana@test.mx'), 'Préstamo', 'personal_loan', 1000, 0, 200, null, 'household'),
  (tests.household_of('ana@test.mx'), tests.uid('beto@test.mx'), 'Privada Beto', 'other', 9000, 0, 100, null, 'private');

select tests.login('ana@test.mx');
set local role authenticated;

select is(
  (select array_agg(d ->> 'name' order by (d ->> 'priority')::int)
     from jsonb_array_elements(public.debt_plan(tests.household_of('ana@test.mx'), 'avalanche', 300) -> 'debts') d),
  array['Tarjeta', 'Préstamo'], 'avalanche pays the highest rate first and hides private debts of others');
select is(
  (select array_agg(d ->> 'name' order by (d ->> 'priority')::int)
     from jsonb_array_elements(public.debt_plan(tests.household_of('ana@test.mx'), 'snowball', 300) -> 'debts') d),
  array['Préstamo', 'Tarjeta'], 'snowball pays the smallest balance first');
select cmp_ok(
  (public.debt_plan(tests.household_of('ana@test.mx'), 'avalanche', 300) ->> 'total_interest')::numeric, '<',
  (public.debt_plan(tests.household_of('ana@test.mx'), 'snowball', 300) ->> 'total_interest')::numeric,
  'avalanche costs less interest');
select results_eq(
  $$select (p ->> 'months')::int, (p -> 'debts' -> 0 ->> 'recommended_payment')::numeric
      from public.debt_plan(tests.household_of('ana@test.mx'), 'avalanche', 300) p$$,
  $$values (5, 800::numeric)$$,
  'the plan says when it ends and what to pay this month');
select throws_ok(
  $$select public.debt_plan(tests.household_of('ana@test.mx'), 'random', 0)$$,
  '23514', null, 'unknown strategies are rejected');

-- Un pago menor que el interés nunca termina.
update public.debts set minimum_payment = 10, annual_rate = 1 where name = 'Tarjeta';
select is(public.debt_plan(tests.household_of('ana@test.mx'), 'avalanche', 0) ->> 'months', null,
  'a debt that never ends has no end date');

-- Liquidada: se marca sola.
update public.debts set balance = 0 where name = 'Préstamo';
select isnt((select paid_off_at from public.debts where name = 'Préstamo'), null, 'a debt at zero is paid off');

-- Metas.
insert into public.goals (household_id, owner_id, name, target_amount)
values (tests.household_of('ana@test.mx'), tests.uid('ana@test.mx'), 'Fondo de emergencia', 10000);
insert into public.goal_contributions (goal_id, household_id, amount, created_by)
select id, household_id, 3000, tests.uid('ana@test.mx') from public.goals;
select results_eq(
  $$select progress, remaining, estimated_date from public.v_goals$$,
  $$values (0.3::numeric, 7000::numeric, (current_date + interval '7 months')::date)$$,
  'a goal shows progress, what is left and when it will be reached at this pace');

insert into public.goal_contributions (goal_id, household_id, amount, created_by)
select id, household_id, 7000, tests.uid('ana@test.mx') from public.goals;
select isnt((select completed_at from public.goals), null, 'reaching the target completes the goal');
delete from public.goal_contributions where amount = 7000;
select is((select completed_at from public.goals), null, 'withdrawing reopens it');

-- Beto no ve metas privadas de Ana.
update public.goals set visibility = 'private';
reset role;
select tests.login('beto@test.mx');
set local role authenticated;
select is((select count(*) from public.v_goals)::int, 0, 'private goals stay private');
reset role;

-- Recordatorio 3 días antes del pago.
select is(private.debt_reminders(), 1, 'a payment due in two days gets a reminder');
select is(private.debt_reminders(), 0, 'only once');

select * from finish();
rollback;
