-- Fase 16: endurecimiento para lanzamiento.
-- pg_net quedó en el esquema public (advisor "extension_in_public"). No es reubicable, así que se
-- recrea en extensions. Sus funciones siguen en el esquema net y los jobs de pg_cron no cambian.
do $$
begin
  if exists (
    select 1 from pg_extension e join pg_namespace n on n.oid = e.extnamespace
    where e.extname = 'pg_net' and n.nspname = 'public'
  ) then
    drop extension pg_net;
    create extension pg_net with schema extensions;
  end if;
end
$$;
