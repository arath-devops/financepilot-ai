begin;
select plan(14);

select tests.create_user('ana@test.mx', 'Ana');
select tests.create_user('beto@test.mx', 'Beto');
select tests.create_user('hijo@test.mx', 'Hijo');
select tests.create_user('extra@test.mx', 'Extraño');

-- Alta
select is((select first_name from public.profiles where id = tests.uid('ana@test.mx')), 'Ana', 'profile created with first name');
select is((select name from public.households where id = tests.household_of('ana@test.mx')), 'Finanzas de Ana', 'personal household created');
select is((select role::text from public.household_members
            where household_id = tests.household_of('ana@test.mx') and user_id = tests.uid('ana@test.mx')),
          'owner', 'creator is owner');

-- Invitaciones
select tests.login('ana@test.mx');
set local role authenticated;
create temp table tok on commit drop as
  select public.create_household_invitation(tests.household_of('ana@test.mx'), 'beto@test.mx', 'admin', 'spouse') as beto,
         public.create_household_invitation(tests.household_of('ana@test.mx'), 'hijo@test.mx', 'viewer', 'child') as hijo;
select isnt((select token_hash from public.household_invitations where email = 'beto@test.mx'),
            (select beto from tok), 'only the token hash is stored');
reset role;

select tests.login('extra@test.mx');
set local role authenticated;
select throws_ok(format('select public.accept_household_invitation(%L)', (select beto from tok)),
                 '42501', 'invitation belongs to another email', 'cannot accept an invitation for another email');
select throws_ok(format('select public.create_household_invitation(%L, %L)', tests.household_of('ana@test.mx'), 'x@test.mx'),
                 '42501', 'not allowed', 'non-member cannot invite');
select is((select count(*)::int from public.households), 1, 'stranger only sees own household');
reset role;

select tests.login('beto@test.mx');
set local role authenticated;
select is(public.accept_household_invitation((select beto from tok)), tests.household_of('ana@test.mx'), 'spouse accepts invitation');
select throws_ok(format('select public.accept_household_invitation(%L)', (select beto from tok)),
                 'P0002', 'invalid or expired invitation', 'invitation cannot be reused');
select is((select count(*)::int from public.households), 2, 'spouse sees own and shared household');
reset role;

select tests.login('hijo@test.mx');
set local role authenticated;
select lives_ok(format('select public.accept_household_invitation(%L)', (select hijo from tok)), 'child accepts invitation');
-- Un viewer no puede ascenderse ni cambiar su rol de app
update public.household_members set role = 'admin'
 where household_id = tests.household_of('ana@test.mx') and user_id = tests.uid('hijo@test.mx');
reset role;
select is((select role::text from public.household_members
            where household_id = tests.household_of('ana@test.mx') and user_id = tests.uid('hijo@test.mx')),
          'viewer', 'viewer cannot promote itself');

select tests.login('beto@test.mx');
set local role authenticated;
select throws_ok($$update public.profiles set role = 'admin' where id = auth.uid()$$,
                 '42501', null, 'user cannot make itself admin');
-- El owner no se puede quitar
delete from public.household_members where household_id = tests.household_of('ana@test.mx') and role = 'owner';
reset role;
select is((select count(*)::int from public.household_members
            where household_id = tests.household_of('ana@test.mx') and role = 'owner'), 1, 'owner cannot be removed');

select * from finish();
rollback;
