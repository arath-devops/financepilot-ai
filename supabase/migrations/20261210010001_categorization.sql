-- =====================================================================
-- Fase 7: categorización que aprende.
--
-- Orden al guardar un movimiento sin categoría:
--   1. Regla aprendida del hogar (lo que el usuario ya corrigió)   confianza 1.0
--   2. Palabra clave del sistema (OXXO, CFE, Netflix…)             confianza 0.85
--   3. IA en lote (Edge Function `categorize`), sólo si ninguna aplica.
--      Con confianza menor a 0.6 queda "por revisar".
-- =====================================================================

-- Texto comparable: sin acentos ni signos, en minúsculas.
create or replace function private.plain_text(p text)
returns text language sql immutable parallel safe set search_path = '' as $$
  select trim(regexp_replace(
    translate(lower(coalesce(p, '')), 'áéíóúüñ', 'aeiouun'),
    '[^a-z0-9 ]+', ' ', 'g'))
$$;

create table public.category_keywords (
  id bigint generated always as identity primary key,
  pattern text not null unique check (pattern = private.plain_text(pattern) and pattern <> ''),
  category_slug text not null
);
comment on table public.category_keywords is
  'Diccionario del sistema: palabra o frase del comercio -> categoría. La más larga gana.';

alter table public.category_keywords enable row level security;
revoke all on public.category_keywords from anon, authenticated;
grant select on public.category_keywords to authenticated;
grant all on public.category_keywords to service_role;
create policy category_keywords_read on public.category_keywords for select to authenticated using (true);

insert into public.category_keywords (pattern, category_slug) values
  -- Comida y antojos
  ('oxxo', 'alimentacion'), ('7 eleven', 'alimentacion'), ('seven eleven', 'alimentacion'),
  ('circle k', 'alimentacion'), ('starbucks', 'alimentacion'), ('mcdonalds', 'alimentacion'),
  ('burger king', 'alimentacion'), ('kfc', 'alimentacion'), ('dominos', 'alimentacion'),
  ('little caesars', 'alimentacion'), ('uber eats', 'alimentacion'), ('didi food', 'alimentacion'),
  ('rappi', 'alimentacion'), ('restaurante', 'alimentacion'), ('taqueria', 'alimentacion'),
  ('tacos', 'alimentacion'), ('cafe', 'alimentacion'), ('sanborns', 'alimentacion'),
  ('vips', 'alimentacion'), ('toks', 'alimentacion'), ('italiannis', 'alimentacion'),
  ('pizza', 'alimentacion'), ('panaderia', 'alimentacion'), ('el porton', 'alimentacion'),
  -- Súper
  ('walmart', 'supermercado'), ('bodega aurrera', 'supermercado'), ('soriana', 'supermercado'),
  ('chedraui', 'supermercado'), ('la comer', 'supermercado'), ('costco', 'supermercado'),
  ('sams', 'supermercado'), ('sam s club', 'supermercado'), ('superama', 'supermercado'),
  ('heb', 'supermercado'), ('city market', 'supermercado'), ('fresko', 'supermercado'),
  ('3b', 'supermercado'), ('tiendas neto', 'supermercado'), ('merza', 'supermercado'),
  -- Casa
  ('renta', 'vivienda'), ('hipoteca', 'vivienda'), ('infonavit', 'vivienda'),
  ('fovissste', 'vivienda'), ('mantenimiento', 'vivienda'), ('predial', 'vivienda'),
  -- Servicios
  ('cfe', 'servicios'), ('telmex', 'servicios'), ('totalplay', 'servicios'), ('izzi', 'servicios'),
  ('megacable', 'servicios'), ('telcel', 'servicios'), ('att', 'servicios'), ('movistar', 'servicios'),
  ('bait', 'servicios'), ('sacmex', 'servicios'), ('naturgy', 'servicios'), ('gas natural', 'servicios'),
  ('gas lp', 'servicios'), ('agua potable', 'servicios'), ('sky', 'servicios'),
  -- Transporte
  ('uber', 'transporte'), ('didi', 'transporte'), ('cabify', 'transporte'), ('pemex', 'transporte'),
  ('gasolina', 'transporte'), ('gasolinera', 'transporte'), ('oxxo gas', 'transporte'),
  ('shell', 'transporte'), ('bp', 'transporte'), ('mobil', 'transporte'), ('g500', 'transporte'),
  ('metrobus', 'transporte'), ('estacionamiento', 'transporte'), ('caseta', 'transporte'),
  ('iave', 'transporte'), ('televia', 'transporte'), ('pase urbano', 'transporte'), ('ado', 'transporte'),
  ('verificacion', 'transporte'), ('tenencia', 'transporte'),
  -- Salud
  ('farmacia', 'salud'), ('farmacias', 'salud'), ('benavides', 'salud'), ('similares', 'salud'),
  ('hospital', 'salud'), ('laboratorio', 'salud'), ('chopo', 'salud'), ('salud digna', 'salud'),
  ('dentista', 'salud'), ('consultorio', 'salud'), ('medica', 'salud'), ('optica', 'salud'),
  -- Educación
  ('colegiatura', 'educacion'), ('escuela', 'educacion'), ('colegio', 'educacion'),
  ('universidad', 'educacion'), ('udemy', 'educacion'), ('coursera', 'educacion'),
  ('platzi', 'educacion'), ('libreria', 'educacion'), ('gandhi', 'educacion'),
  -- Entretenimiento
  ('cinepolis', 'entretenimiento'), ('cinemex', 'entretenimiento'), ('ticketmaster', 'entretenimiento'),
  ('eticket', 'entretenimiento'), ('steam', 'entretenimiento'), ('playstation', 'entretenimiento'),
  ('xbox', 'entretenimiento'), ('nintendo', 'entretenimiento'), ('six flags', 'entretenimiento'),
  -- Compras
  ('amazon', 'compras'), ('mercado libre', 'compras'), ('mercadolibre', 'compras'),
  ('liverpool', 'compras'), ('palacio de hierro', 'compras'), ('coppel', 'compras'),
  ('elektra', 'compras'), ('home depot', 'compras'), ('zara', 'compras'), ('shein', 'compras'),
  ('sears', 'compras'), ('suburbia', 'compras'), ('sanborns tienda', 'compras'), ('temu', 'compras'),
  ('office depot', 'compras'), ('best buy', 'compras'), ('miniso', 'compras'),
  -- Viajes
  ('aeromexico', 'viajes'), ('volaris', 'viajes'), ('viva aerobus', 'viajes'), ('vivaaerobus', 'viajes'),
  ('airbnb', 'viajes'), ('booking', 'viajes'), ('expedia', 'viajes'), ('hotel', 'viajes'),
  ('despegar', 'viajes'),
  -- Suscripciones
  ('netflix', 'suscripciones'), ('spotify', 'suscripciones'), ('disney', 'suscripciones'),
  ('hbo', 'suscripciones'), ('prime video', 'suscripciones'), ('amazon prime', 'suscripciones'),
  ('apple', 'suscripciones'), ('icloud', 'suscripciones'), ('youtube', 'suscripciones'),
  ('google one', 'suscripciones'), ('chatgpt', 'suscripciones'), ('openai', 'suscripciones'),
  ('microsoft', 'suscripciones'), ('adobe', 'suscripciones'), ('smart fit', 'suscripciones'),
  ('sport city', 'suscripciones'), ('gimnasio', 'suscripciones'), ('vix', 'suscripciones'),
  ('crunchyroll', 'suscripciones'), ('paramount', 'suscripciones'),
  -- Ingresos (sólo aplican a entradas de dinero)
  ('nomina', 'ingresos'), ('sueldo', 'ingresos'), ('salario', 'ingresos'), ('honorarios', 'ingresos'),
  ('intereses', 'ingresos'), ('rendimiento', 'ingresos'), ('rendimientos', 'ingresos'),
  ('reembolso', 'ingresos'), ('devolucion', 'ingresos'), ('aguinaldo', 'ingresos'),
  ('bono', 'ingresos'), ('deposito', 'ingresos'),
  -- Transferencias (en cualquier dirección)
  ('spei', 'transferencias'), ('transferencia', 'transferencias'), ('traspaso', 'transferencias');

-- Categoría por palabra clave. Respeta el tipo: un ingreso no cae en una categoría de gasto.
create or replace function private.keyword_category(p_description text, p_direction public.tx_direction)
returns uuid language sql stable security definer set search_path = '' as $$
  select c.id
    from public.category_keywords k
    join public.categories c on c.slug = k.category_slug and c.household_id is null
   where private.plain_text(p_description) ~ ('\m' || k.pattern || '\M')
     and (c.kind::text = p_direction::text or c.kind = 'transfer')
   order by length(k.pattern) desc, k.id
   limit 1
$$;

-- Al insertar sin categoría: regla aprendida, luego palabra clave.
create or replace function private.tx_auto_category()
returns trigger language plpgsql security definer set search_path = '' as $$
declare
  v_category uuid;
begin
  if new.category_id is not null or new.transfer_group is not null then
    return new;
  end if;
  v_category := private.rule_category(new.household_id, public.normalize_merchant(new.description_raw));
  if v_category is not null then
    new.category_id := v_category;
    new.category_source := 'rule';
    new.ai_confidence := 1;
    return new;
  end if;
  v_category := private.keyword_category(new.description_raw, new.direction);
  if v_category is not null then
    new.category_id := v_category;
    new.category_source := 'keyword';
    new.ai_confidence := 0.85;
  end if;
  return new;
end $$;
create trigger transactions_auto_category before insert on public.transactions
  for each row execute function private.tx_auto_category();

-- El aprendizaje ahora también deja la confianza en 1 y registra la corrección.
create or replace function private.learn_from_correction()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if new.category_source = 'user' and new.category_id is not null
     and new.category_id is distinct from old.category_id and new.merchant_normalized is not null then
    insert into public.categorization_rules (household_id, merchant_pattern, category_id, source, created_by)
    values (new.household_id, new.merchant_normalized, new.category_id, 'user', (select auth.uid()))
    on conflict (household_id, merchant_pattern, match_type)
      do update set category_id = excluded.category_id,
                    hits = public.categorization_rules.hits + 1,
                    updated_at = now();
    update public.transactions t
       set category_id = new.category_id, category_source = 'rule', ai_confidence = 1
     where t.household_id = new.household_id
       and t.merchant_normalized = new.merchant_normalized
       and t.id <> new.id
       and t.transfer_group is null
       and coalesce(t.category_source, 'ai') <> 'user';
  end if;
  return new;
end $$;

-- Cambiar la categoría de una regla desde la app reclasifica lo que no se editó a mano.
create or replace function private.rule_reapply()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if new.category_id is distinct from old.category_id and new.match_type = 'exact' then
    update public.transactions t
       set category_id = new.category_id, category_source = 'rule', ai_confidence = 1
     where t.household_id = new.household_id
       and t.merchant_normalized = new.merchant_pattern
       and t.transfer_group is null
       and coalesce(t.category_source, 'ai') <> 'user';
  end if;
  return new;
end $$;
create trigger categorization_rules_reapply after update of category_id on public.categorization_rules
  for each row when (pg_trigger_depth() = 0) execute function private.rule_reapply();

-- Guarda lo que propuso la IA. Corre con los permisos de quien llama (RLS aplica):
-- sólo toca movimientos visibles, sin categoría y que nadie ha revisado.
create or replace function public.apply_ai_categories(p_household uuid, p_items jsonb)
returns jsonb language plpgsql security invoker set search_path = '' as $$
declare
  v_categorized integer;
  v_review integer;
begin
  if jsonb_typeof(p_items) <> 'array' or jsonb_array_length(p_items) > 200 then
    raise exception 'items must be an array of at most 200 elements' using errcode = 'check_violation';
  end if;
  with items as (
    select (x->>'id')::uuid as id,
           least(greatest(coalesce((x->>'confidence')::real, 0), 0), 1) as confidence,
           (select c.id from public.categories c
             where c.slug = x->>'slug' and (c.household_id is null or c.household_id = p_household)
             order by c.household_id nulls last limit 1) as category_id
      from jsonb_array_elements(p_items) x
  ), upd as (
    update public.transactions t
       set category_id = case when i.confidence >= 0.6 then i.category_id end,
           category_source = 'ai',
           ai_confidence = i.confidence
      from items i
     where t.id = i.id
       and t.household_id = p_household
       and t.category_id is null
       and t.category_source is null
       and t.transfer_group is null
    returning t.category_id
  )
  select count(category_id), count(*) - count(category_id) into v_categorized, v_review from upd;
  return jsonb_build_object('categorized', v_categorized, 'review', v_review);
end $$;
revoke all on function public.apply_ai_categories(uuid, jsonb) from public, anon;
grant execute on function public.apply_ai_categories(uuid, jsonb) to authenticated, service_role;

-- Resumen para la pantalla "Categorías inteligentes" (respeta RLS).
create or replace function public.categorization_stats(p_household uuid)
returns jsonb language sql stable security invoker set search_path = '' as $$
  select jsonb_build_object(
    'total', count(*),
    'user', count(*) filter (where category_source = 'user'),
    'rule', count(*) filter (where category_source = 'rule'),
    'keyword', count(*) filter (where category_source = 'keyword'),
    'ai', count(*) filter (where category_source = 'ai' and category_id is not null),
    'import', count(*) filter (where category_source = 'import'),
    'pending', count(*) filter (where category_id is null and category_source is null),
    'review', count(*) filter (where category_id is null and category_source is not null))
  from public.transactions
  where household_id = p_household and transfer_group is null
$$;
revoke all on function public.categorization_stats(uuid) from public, anon;
grant execute on function public.categorization_stats(uuid) to authenticated, service_role;

revoke all on function private.keyword_category(text, public.tx_direction) from public, anon, authenticated;

-- Para encontrar rápido lo que falta por categorizar.
create index transactions_pending_category_idx on public.transactions (household_id, posted_at desc)
  where category_id is null and transfer_group is null;
