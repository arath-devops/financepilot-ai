begin;
select plan(8);

select tests.create_user('ana@test.mx');
select tests.create_user('beto@test.mx');
insert into public.accounts (household_id, owner_id, name, type, currency, current_balance)
values (tests.household_of('ana@test.mx'), tests.uid('ana@test.mx'), 'Nómina', 'debit', 'MXN', 1000);
insert into public.categorization_rules (household_id, merchant_pattern, category_id)
select tests.household_of('ana@test.mx'), 'oxxo', id from public.categories where slug = 'alimentacion';

select tests.login('ana@test.mx');
set local role authenticated;

insert into public.import_jobs (household_id, account_id, uploaded_by, file_name, file_type)
select household_id, id, tests.uid('ana@test.mx'), 'enero.csv', 'csv' from public.accounts where name = 'Nómina';

select is(
  public.import_transactions(
    (select id from public.import_jobs where file_name = 'enero.csv'),
    '[{"posted_at":"2026-01-02","description":"OXXO 1234","amount":-85.5,"seq":0},
      {"posted_at":"2026-01-02","description":"OXXO 1234","amount":-85.5,"seq":1},
      {"posted_at":"2026-01-15","description":"NOMINA EMPRESA","amount":15000,"seq":0},
      {"posted_at":"2026-01-16","description":"","amount":-10,"seq":0}]'::jsonb),
  '{"total": 4, "imported": 3, "invalid": 1, "duplicates": 0}'::jsonb,
  'imports valid rows and reports invalid ones');

select is((select count(*)::int from public.transactions where import_job_id is not null), 3,
          'identical rows in one file are both kept');
select is((select category_source::text from public.transactions where description_raw = 'OXXO 1234' limit 1), 'rule',
          'learned rules categorize imported rows');
select is((select direction::text from public.transactions where description_raw = 'NOMINA EMPRESA'), 'income',
          'positive amounts become income');
select is((select current_balance from public.accounts where name = 'Nómina'), 1000.00::numeric,
          'imports do not move the declared balance');
select is((select status::text || '/' || period_start || '/' || period_end from public.import_jobs where file_name = 'enero.csv'),
          'completed/2026-01-02/2026-01-16', 'job records status and period');

insert into public.import_jobs (household_id, account_id, uploaded_by, file_name, file_type)
select household_id, id, tests.uid('ana@test.mx'), 'enero-otra-vez.csv', 'csv' from public.accounts where name = 'Nómina';
select is(
  public.import_transactions(
    (select id from public.import_jobs where file_name = 'enero-otra-vez.csv'),
    '[{"posted_at":"2026-01-02","description":"OXXO 1234","amount":-85.5,"seq":0},
      {"posted_at":"2026-01-02","description":"OXXO 1234","amount":-85.5,"seq":1}]'::jsonb) ->> 'duplicates',
  '2', 'reimporting the same file skips duplicates');
reset role;

select tests.login('beto@test.mx');
set local role authenticated;
select throws_ok(
  format($$select public.import_transactions(%L, '[]'::jsonb)$$,
         (select id from public.import_jobs where file_name = 'enero.csv')),
  'P0002', null, 'others cannot run someone else''s import');
reset role;

select * from finish();
rollback;
