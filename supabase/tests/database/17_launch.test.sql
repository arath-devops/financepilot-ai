begin;
select plan(3);

-- Guardas de lanzamiento: lo mismo que revisan los advisors de Supabase.
select is(
  (select array_agg(e.extname::text) from pg_extension e
    join pg_namespace n on n.oid = e.extnamespace where n.nspname = 'public'),
  null, 'no extensions in public');

select is(
  (select array_agg(c.conname::text order by c.conname) from pg_constraint c
    where c.contype = 'f' and c.connamespace = 'public'::regnamespace
      and not exists (
        select 1 from pg_index i
        where i.indrelid = c.conrelid
          and (i.indkey::int2[])[0:cardinality(c.conkey) - 1] @> c.conkey)),
  null, 'every foreign key has a covering index');

select is(
  (select array_agg(p.oid::regprocedure::text) from pg_proc p
    where p.pronamespace in ('public'::regnamespace, 'private'::regnamespace)
      and p.prosecdef
      and not exists (select 1 from unnest(p.proconfig) c where c like 'search_path=%')),
  null, 'security definer functions pin search_path');

select * from finish();
rollback;
