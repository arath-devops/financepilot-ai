-- Fase 15: panel admin. admin_stats suma usuarios activos, almacenamiento y uso de IA por función.
-- La actividad y la auditoría las lee la app directo (RLS ya deja leer sólo al admin).
create or replace function public.admin_stats()
returns jsonb language plpgsql stable security definer set search_path = '' as $$
begin
  if not private.is_admin() then
    raise exception 'admin only' using errcode = 'insufficient_privilege';
  end if;
  return jsonb_build_object(
    'users', (select count(*) from public.profiles where deleted_at is null),
    'new_users_last_30d', (select count(*) from public.profiles
                            where deleted_at is null and created_at > now() - interval '30 days'),
    'active_users_last_7d', (select count(*) from auth.users where last_sign_in_at > now() - interval '7 days'),
    'households', (select count(*) from public.households),
    'accounts', (select count(*) from public.accounts),
    'transactions', (select count(*) from public.transactions),
    'imports_last_7d', (select count(*) from public.import_jobs where created_at > now() - interval '7 days'),
    'imports_failed_last_7d', (select count(*) from public.import_jobs
                                where status = 'failed' and created_at > now() - interval '7 days'),
    'storage_bytes', (select coalesce(sum((metadata ->> 'size')::bigint), 0) from storage.objects),
    'ai_cost_usd_last_30d', (select coalesce(sum(cost_usd), 0) from public.ai_usage
                              where created_at > now() - interval '30 days'),
    'ai_calls_last_30d', (select count(*) from public.ai_usage where created_at > now() - interval '30 days'),
    'ai_failed_last_30d', (select count(*) from public.ai_usage
                            where not success and created_at > now() - interval '30 days'),
    'ai_by_feature', (select coalesce(jsonb_object_agg(feature, jsonb_build_object('calls', calls, 'cost_usd', cost)), '{}'::jsonb)
                        from (select feature, count(*) as calls, sum(cost_usd) as cost from public.ai_usage
                               where created_at > now() - interval '30 days' group by feature) f)
  );
end $$;
