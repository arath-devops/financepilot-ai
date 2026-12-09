begin;
select plan(6);

select is(
  (select count(*)::int from pg_tables where schemaname = 'public' and not rowsecurity),
  0, 'RLS enabled on every public table');

select is(
  (select array_agg(t.tablename::text order by t.tablename) from pg_tables t
    where t.schemaname = 'public'
      and not exists (select 1 from pg_policies p where p.schemaname = 'public' and p.tablename = t.tablename)),
  null, 'every public table has at least one policy');

select is(
  (select count(*)::int from information_schema.role_table_grants
    where grantee = 'anon' and table_schema = 'public'),
  0, 'anon has no table privileges');

select ok(
  not has_function_privilege('anon', 'private.is_member(uuid)', 'execute'),
  'anon cannot execute RLS helpers');

select ok(
  not has_table_privilege('authenticated', 'public.audit_log', 'insert'),
  'authenticated cannot write audit_log');

select is(
  (select count(*)::int from public.categories where household_id is null),
  14, 'system categories seeded');

select * from finish();
rollback;
