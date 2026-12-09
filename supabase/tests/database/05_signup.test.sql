begin;
select plan(4);

insert into auth.users (id, email, raw_user_meta_data) values
  ('11111111-1111-1111-1111-111111111111', 'reg@test.mx',
   '{"first_name":"Regina","last_name":"López","second_last_name":"Pérez","locale":"en-US","terms_version":"2026-12","privacy_version":"2026-12"}'),
  ('22222222-2222-2222-2222-222222222222', 'oauth@test.mx', '{"full_name":"Olga Ruiz","avatar_url":"https://x/y.png"}');

select results_eq(
  $$select first_name, last_name, second_last_name, locale from public.profiles where id = '11111111-1111-1111-1111-111111111111'$$,
  $$values ('Regina', 'López', 'Pérez', 'en-US')$$,
  'registration metadata fills the profile');
select is((select count(*)::int from public.consents where user_id = '11111111-1111-1111-1111-111111111111'), 2,
          'terms and privacy consents recorded at signup');
select is((select first_name from public.profiles where id = '22222222-2222-2222-2222-222222222222'), 'Olga',
          'OAuth full_name falls back to first name');
select is((select count(*)::int from public.consents where user_id = '22222222-2222-2222-2222-222222222222'), 0,
          'no consents without versions');

select * from finish();
rollback;
