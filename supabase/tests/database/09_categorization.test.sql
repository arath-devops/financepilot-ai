begin;
select plan(13);

select tests.create_user('ana@test.mx');
select tests.create_user('beto@test.mx');
insert into public.accounts (household_id, owner_id, name, type, currency, current_balance)
values (tests.household_of('ana@test.mx'), tests.uid('ana@test.mx'), 'Nómina', 'debit', 'MXN', 1000);

-- Conjunto de prueba: descripciones como vienen en estados de cuenta de bancos mexicanos.
create temp table fixture (description text, direction public.tx_direction, expected text);
insert into fixture values
  ('OXXO 1234 CDMX', 'expense', 'alimentacion'),
  ('OXXO GAS SUC 22', 'expense', 'transporte'),
  ('STARBUCKS POLANCO', 'expense', 'alimentacion'),
  ('UBER *TRIP HELP.UBER.COM', 'expense', 'transporte'),
  ('UBER EATS PENDING', 'expense', 'alimentacion'),
  ('DIDI FOOD MX', 'expense', 'alimentacion'),
  ('RAPPI*RESTAURANTES', 'expense', 'alimentacion'),
  ('WALMART EXPRESS 3342', 'expense', 'supermercado'),
  ('BODEGA AURRERA SUC 0012', 'expense', 'supermercado'),
  ('SORIANA HIPER 123', 'expense', 'supermercado'),
  ('COSTCO WHOLESALE 456', 'expense', 'supermercado'),
  ('SAM''S CLUB SATELITE', 'expense', 'supermercado'),
  ('CHEDRAUI SELECTO', 'expense', 'supermercado'),
  ('CFE SUMINISTRADOR DE SERV', 'expense', 'servicios'),
  ('TELMEX PAGO REF 123456', 'expense', 'servicios'),
  ('TOTALPLAY TELECOMUNICAC', 'expense', 'servicios'),
  ('IZZI TELECOM', 'expense', 'servicios'),
  ('TELCEL RECARGA', 'expense', 'servicios'),
  ('PEMEX ES 5678', 'expense', 'transporte'),
  ('GASOLINERA G500', 'expense', 'transporte'),
  ('CASETA IAVE 9988', 'expense', 'transporte'),
  ('FARMACIAS DEL AHORRO 77', 'expense', 'salud'),
  ('FARMACIA SAN PABLO', 'expense', 'salud'),
  ('LABORATORIO CHOPO', 'expense', 'salud'),
  ('COLEGIATURA ENERO', 'expense', 'educacion'),
  ('CINEPOLIS VIP', 'expense', 'entretenimiento'),
  ('TICKETMASTER MEXICO', 'expense', 'entretenimiento'),
  ('AMAZON MX MARKETPLACE', 'expense', 'compras'),
  ('MERCADOLIBRE*COMPRA', 'expense', 'compras'),
  ('LIVERPOOL INSURGENTES', 'expense', 'compras'),
  ('COPPEL TIENDA 34', 'expense', 'compras'),
  ('AEROMEXICO WEB', 'expense', 'viajes'),
  ('VOLARIS BOLETOS', 'expense', 'viajes'),
  ('AIRBNB * HMXYZ', 'expense', 'viajes'),
  ('NETFLIX.COM', 'expense', 'suscripciones'),
  ('SPOTIFY P1234', 'expense', 'suscripciones'),
  ('DISNEY PLUS', 'expense', 'suscripciones'),
  ('APPLE.COM/BILL', 'expense', 'suscripciones'),
  ('SMART FIT MENSUALIDAD', 'expense', 'suscripciones'),
  ('NÓMINA EMPRESA SA DE CV', 'income', 'ingresos'),
  ('DEPOSITO SUELDO QUINCENA', 'income', 'ingresos'),
  ('RENDIMIENTOS CETES', 'income', 'ingresos'),
  ('SPEI ENVIADO A JUAN', 'expense', 'transferencias'),
  ('SPEI RECIBIDO DE MARIA', 'income', 'transferencias'),
  ('RENTA DEPARTAMENTO', 'expense', 'vivienda'),
  ('INFONAVIT CREDITO', 'expense', 'vivienda'),
  ('TACOS EL GÜERO', 'expense', 'alimentacion'),
  ('PAPELERIA LUPITA', 'expense', null),
  ('CONSULTORIA ABC SC', 'expense', null),
  ('ABONO TDC', 'expense', null);

select ok(
  (select count(*) filter (where c.slug = f.expected)::numeric / nullif(count(c.slug), 0)
     from fixture f
     left join public.categories c on c.id = private.keyword_category(f.description, f.direction)) >= 0.85,
  'keyword dictionary is right at least 85% of the times it answers');
select ok(
  (select count(*) filter (where c.slug = f.expected)::numeric / count(*) filter (where f.expected is not null)
     from fixture f
     left join public.categories c on c.id = private.keyword_category(f.description, f.direction)) >= 0.85,
  'keyword dictionary covers at least 85% of the known merchants');
select is(private.keyword_category('DEPOSITO EN EFECTIVO', 'expense'), null,
          'income keywords never land on an expense');

select tests.login('ana@test.mx');
set local role authenticated;

insert into public.transactions (household_id, account_id, created_by, posted_at, description_raw, direction, amount)
select household_id, id, tests.uid('ana@test.mx'), current_date, d, 'expense', 100
  from public.accounts, (values ('NETFLIX.COM'), ('PAPELERIA LUPITA 123'), ('PAPELERIA LUPITA 456'),
                                ('TIENDA DOÑA MARY'), ('TIENDA DOÑA MARY'), ('CAFE TACUBA'))
                        as v(d)
 where name = 'Nómina';

select is(
  (select c.slug || '/' || t.category_source || '/' || t.ai_confidence
     from public.transactions t join public.categories c on c.id = t.category_id
    where t.description_raw = 'NETFLIX.COM'),
  'suscripciones/keyword/0.85', 'new movements get a keyword category');
select is((select count(*)::int from public.transactions where category_id is null), 4,
          'unknown merchants stay pending');

-- La IA propone categorías: alta confianza se aplica, baja queda por revisar.
select is(
  public.apply_ai_categories(tests.household_of('ana@test.mx'), (
    select jsonb_agg(jsonb_build_object('id', id, 'slug',
             case when description_raw like 'PAPELERIA%' then 'educacion' else 'compras' end,
             'confidence', case when description_raw like 'PAPELERIA%' then 0.9 else 0.4 end))
      from public.transactions where category_id is null)),
  '{"review": 2, "categorized": 2}'::jsonb, 'AI results above 0.6 apply, the rest wait for review');
select is(
  public.apply_ai_categories(tests.household_of('ana@test.mx'), (
    select jsonb_agg(jsonb_build_object('id', id, 'slug', 'compras', 'confidence', 1))
      from public.transactions)),
  '{"review": 0, "categorized": 0}'::jsonb, 'AI never overwrites a movement that already went through it');

-- El usuario corrige uno: se aprende la regla y se reclasifican los del mismo comercio.
update public.transactions set category_id = (select id from public.categories where slug = 'compras'),
                               category_source = 'user'
 where id = (select id from public.transactions where description_raw = 'PAPELERIA LUPITA 123');
select is(
  (select string_agg(distinct c.slug || '/' || t.category_source, ',')
     from public.transactions t join public.categories c on c.id = t.category_id
    where t.description_raw like 'PAPELERIA LUPITA%'),
  'compras/rule,compras/user', 'a correction re-categorizes the same merchant');
select is(
  (select merchant_pattern || '/' || hits from public.categorization_rules),
  'papeleria lupita/1', 'the correction becomes a rule');

insert into public.transactions (household_id, account_id, created_by, posted_at, description_raw, direction, amount)
select household_id, id, tests.uid('ana@test.mx'), current_date, 'PAPELERIA LUPITA 789', 'expense', 50
  from public.accounts where name = 'Nómina';
select is(
  (select t.category_source::text from public.transactions t where description_raw = 'PAPELERIA LUPITA 789'),
  'rule', 'next time the rule wins');

-- Cambiar la regla desde la app reclasifica, pero respeta lo editado a mano.
update public.categorization_rules set category_id = (select id from public.categories where slug = 'educacion');
select is(
  (select string_agg(c.slug || '/' || t.category_source, ',' order by t.description_raw)
     from public.transactions t join public.categories c on c.id = t.category_id
    where t.description_raw like 'PAPELERIA LUPITA%'),
  'compras/user,educacion/rule,educacion/rule', 'editing a rule re-applies it except to manual edits');

select is(
  public.categorization_stats(tests.household_of('ana@test.mx')),
  '{"ai": 0, "rule": 2, "user": 1, "total": 7, "import": 0, "review": 2, "keyword": 2, "pending": 0}'::jsonb,
  'stats count each source');
reset role;

select tests.login('beto@test.mx');
set local role authenticated;
select is(
  public.apply_ai_categories(tests.household_of('ana@test.mx'), (
    select jsonb_agg(jsonb_build_object('id', id, 'slug', 'compras', 'confidence', 1))
      from public.transactions)),
  '{"review": 0, "categorized": 0}'::jsonb, 'outsiders cannot categorize someone else''s movements');
reset role;

select * from finish();
rollback;
