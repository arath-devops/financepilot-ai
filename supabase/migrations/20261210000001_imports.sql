-- =====================================================================
-- Fase 5 · Importación de movimientos (CSV / XLSX)
-- La app lee el archivo, el usuario confirma el mapeo de columnas y manda
-- las filas normalizadas a import_transactions. El archivo original se
-- guarda en storage (statements/<household_id>/...) para auditoría.
-- =====================================================================

-- Huella estable de un movimiento importado: misma cuenta, fecha, importe y
-- descripción normalizada. p_seq distingue filas idénticas dentro de un archivo
-- (dos cafés iguales el mismo día), y se repite igual al reimportarlo.
create or replace function public.import_dedupe_hash(
  p_account uuid, p_posted_at date, p_signed_amount numeric, p_description text, p_seq integer
) returns text language sql immutable set search_path = '' as $$
  select encode(extensions.digest(
    concat_ws('|', p_account, p_posted_at, round(p_signed_amount, 2),
              coalesce(public.normalize_merchant(p_description), lower(trim(p_description))), p_seq),
    'sha256'), 'hex')
$$;

-- Categoría aprendida para un comercio: regla exacta, luego prefijo, luego contiene.
create or replace function private.rule_category(p_household uuid, p_merchant text)
returns uuid language sql stable security definer set search_path = '' as $$
  select r.category_id
    from public.categorization_rules r
   where r.household_id = p_household
     and p_merchant is not null
     and case r.match_type
           when 'exact' then p_merchant = r.merchant_pattern
           when 'prefix' then p_merchant like r.merchant_pattern || '%'
           else p_merchant like '%' || r.merchant_pattern || '%'
         end
   order by case r.match_type when 'exact' then 0 when 'prefix' then 1 else 2 end, r.hits desc
   limit 1
$$;

-- Inserta las filas de un trabajo de importación.
-- p_rows: [{"posted_at":"2026-12-01","description":"OXXO","amount":-85.5,"seq":0}, ...]
-- amount con signo desde el punto de vista de la cuenta (cargo negativo).
create or replace function public.import_transactions(p_job uuid, p_rows jsonb)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_job public.import_jobs;
  v_account public.accounts;
  v_total integer;
  v_inserted integer;
begin
  select * into v_job from public.import_jobs where id = p_job for update;
  if v_job.id is null or v_job.uploaded_by <> (select auth.uid()) then
    raise exception 'import job not found' using errcode = 'no_data_found';
  end if;
  if v_job.status <> 'queued' then
    raise exception 'import job already processed' using errcode = 'check_violation';
  end if;
  select * into v_account from public.accounts where id = v_job.account_id;
  if v_account.id is null
     or not private.can_write(v_job.household_id)
     or not private.can_view_account(v_account.id) then
    raise exception 'not allowed' using errcode = 'insufficient_privilege';
  end if;
  if jsonb_typeof(p_rows) <> 'array' or jsonb_array_length(p_rows) > 5000 then
    raise exception 'rows must be an array of at most 5000 items' using errcode = 'check_violation';
  end if;

  update public.import_jobs set status = 'processing', started_at = now() where id = p_job;

  with src as (
    select (r->>'posted_at')::date as posted_at,
           left(trim(r->>'description'), 500) as description,
           round((r->>'amount')::numeric, 2) as signed_amount,
           coalesce((r->>'seq')::integer, 0) as seq
      from jsonb_array_elements(p_rows) r
  ), valid as (
    select * from src
     where posted_at is not null and description <> '' and signed_amount <> 0
  ), ins as (
    insert into public.transactions
      (household_id, account_id, import_job_id, created_by, posted_at, description_raw,
       direction, amount, currency, category_id, category_source, dedupe_hash)
    select v_job.household_id, v_account.id, p_job, (select auth.uid()), v.posted_at, v.description,
           case when v.signed_amount > 0 then 'income' else 'expense' end::public.tx_direction,
           abs(v.signed_amount), v_account.currency,
           private.rule_category(v_job.household_id, public.normalize_merchant(v.description)),
           case when private.rule_category(v_job.household_id, public.normalize_merchant(v.description)) is not null
                then 'rule' end::public.category_source,
           public.import_dedupe_hash(v_account.id, v.posted_at, v.signed_amount, v.description, v.seq)
      from valid v
    on conflict (account_id, dedupe_hash) do nothing
    returning 1
  )
  select (select count(*) from valid), (select count(*) from ins) into v_total, v_inserted;

  update public.import_jobs
     set status = 'completed',
         rows_total = jsonb_array_length(p_rows),
         rows_imported = v_inserted,
         duplicates_skipped = v_total - v_inserted,
         period_start = (select min((r->>'posted_at')::date) from jsonb_array_elements(p_rows) r),
         period_end = (select max((r->>'posted_at')::date) from jsonb_array_elements(p_rows) r),
         finished_at = now()
   where id = p_job;

  return jsonb_build_object(
    'total', jsonb_array_length(p_rows),
    'imported', v_inserted,
    'duplicates', v_total - v_inserted,
    'invalid', jsonb_array_length(p_rows) - v_total);
end $$;

revoke all on function public.import_transactions(uuid, jsonb) from public, anon;
grant execute on function public.import_transactions(uuid, jsonb) to authenticated, service_role;
revoke all on function public.import_dedupe_hash(uuid, date, numeric, text, integer) from public, anon;
grant execute on function public.import_dedupe_hash(uuid, date, numeric, text, integer) to authenticated, service_role;
revoke all on function private.rule_category(uuid, text) from public, anon, authenticated;
