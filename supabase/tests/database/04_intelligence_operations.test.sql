begin;
select plan(10);

select tests.create_user('ana@test.mx', 'Ana');
select tests.create_user('beto@test.mx', 'Beto');
select tests.create_user('admin@test.mx', 'Admin');
update public.profiles set role = 'admin' where id = tests.uid('admin@test.mx');
insert into public.household_members (household_id, user_id, role, relationship)
  values (tests.household_of('ana@test.mx'), tests.uid('beto@test.mx'), 'member', 'spouse');

-- Lo que escriben los workers (service_role / postgres)
insert into public.alerts (household_id, type, severity, title, dedupe_key)
  values (tests.household_of('ana@test.mx'), 'budget_threshold', 'warning', 'Comida al 80%', 'budget:comida:2026-12:80');
insert into public.chat_conversations (household_id, user_id, title)
  values (tests.household_of('ana@test.mx'), tests.uid('ana@test.mx'), 'Privada de Ana');

select tests.login('beto@test.mx');
set local role authenticated;
select is((select count(*)::int from public.alerts), 1, 'member sees household alert');
select lives_ok($$update public.alerts set read_at = now()$$, 'member can mark alert as read');
select throws_ok($$update public.alerts set title = 'hack'$$, '42501', null, 'member cannot edit alert content');
select throws_ok(
  format($$insert into public.alerts (household_id, type, title, dedupe_key) values (%L, 'score_drop', 'x', 'x')$$,
         tests.household_of('ana@test.mx')),
  '42501', null, 'clients cannot create alerts');
select is((select count(*)::int from public.chat_conversations), 0, 'copilot chats are private to their author');
select is((select count(*)::int from public.audit_log), 0, 'non-admin cannot read audit log');
select throws_ok($$select public.admin_stats()$$, '42501', 'admin only', 'admin_stats rejects non-admins');
reset role;

select ok((select count(*) from public.audit_log where table_name = 'household_members') >= 1,
          'membership changes are audited');
select ok((select bool_and(not (coalesce(new_data, '{}') ? 'email')) from public.audit_log),
          'audit log redacts sensitive columns');

select tests.login('admin@test.mx');
set local role authenticated;
select is((public.admin_stats() ->> 'users')::int >= 3, true, 'admin can read aggregate stats');
reset role;

select * from finish();
rollback;
