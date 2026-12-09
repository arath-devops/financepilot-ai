-- Helpers compartidos por los tests: tests.create_user(email), tests.uid(email),
-- tests.household_of(email) y tests.login(email) + 'set local role authenticated'. Corre primero.
begin;
create extension if not exists pgtap with schema extensions;
select plan(1);

create schema if not exists tests;
grant usage on schema tests to authenticated;

create or replace function tests.create_user(p_email text, p_first text default 'Test')
returns uuid language plpgsql security definer set search_path = '' as $$
declare v_id uuid := gen_random_uuid();
begin
  insert into auth.users (id, email, raw_user_meta_data)
  values (v_id, p_email, jsonb_build_object('first_name', p_first, 'last_name', 'Pruebas'));
  return v_id;
end $$;

create or replace function tests.uid(p_email text)
returns uuid language sql stable security definer set search_path = '' as $$
  select id from auth.users where email = p_email;
$$;

create or replace function tests.household_of(p_email text)
returns uuid language sql stable security definer set search_path = '' as $$
  select h.id from public.households h join auth.users u on u.id = h.owner_id where u.email = p_email;
$$;

-- Fija el usuario del JWT; después del llamado usar: set local role authenticated;
create or replace function tests.login(p_email text)
returns void language sql set search_path = '' as $$
  select set_config('request.jwt.claims', json_build_object('sub', tests.uid(p_email), 'role', 'authenticated')::text, true);
$$;

grant execute on all functions in schema tests to authenticated;

select pass('helpers created');
select * from finish();
commit;
