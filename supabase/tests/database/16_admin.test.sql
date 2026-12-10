begin;
select plan(5);

select tests.create_user('ana@test.mx', 'Ana');
select tests.create_user('admin@test.mx', 'Admin');
update public.profiles set role = 'admin' where id = tests.uid('admin@test.mx');
insert into public.ai_usage (user_id, feature, provider, model, cost_usd, success) values
  (tests.uid('ana@test.mx'), 'copilot', 'openai', 'gpt', 0.5, true),
  (tests.uid('ana@test.mx'), 'copilot', 'openai', 'gpt', 0.25, false),
  (tests.uid('ana@test.mx'), 'ocr', 'openai', 'gpt', 0.1, true);
insert into public.activity_log (user_id, action) values (tests.uid('ana@test.mx'), 'report.download');

select tests.login('ana@test.mx');
set local role authenticated;
select is((select count(*)::int from public.activity_log), 0, 'non-admin cannot read activity');
reset role;

select tests.login('admin@test.mx');
set local role authenticated;
select results_eq(
  $$select (s ->> 'ai_calls_last_30d')::int, (s ->> 'ai_failed_last_30d')::int,
           (s -> 'ai_by_feature' -> 'copilot' ->> 'calls')::int, (s -> 'ai_by_feature' -> 'copilot' ->> 'cost_usd')::numeric
      from public.admin_stats() s$$,
  $$values (3, 1, 2, 0.75)$$,
  'admin_stats counts AI usage by feature');
select ok((public.admin_stats() ->> 'new_users_last_30d')::int >= 2, 'counts new users');
select ok((public.admin_stats() ->> 'storage_bytes')::bigint >= 0, 'reports storage used');
select ok((select count(*) from public.activity_log where action = 'report.download') = 1, 'admin reads activity');
reset role;

select * from finish();
rollback;
