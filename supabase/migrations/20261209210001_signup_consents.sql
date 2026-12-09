-- =====================================================================
-- Fase 2 · Registro: guarda los consentimientos aceptados en el formulario.
-- La app envía terms_version / privacy_version en raw_user_meta_data
-- (al confirmar el correo todavía no hay sesión para insertarlos desde el cliente).
-- =====================================================================

create or replace function private.handle_new_user()
returns trigger language plpgsql security definer set search_path = '' as $$
declare
  v_meta jsonb := coalesce(new.raw_user_meta_data, '{}'::jsonb);
  v_first text := left(coalesce(v_meta ->> 'first_name', v_meta ->> 'given_name',
                                split_part(coalesce(v_meta ->> 'full_name', v_meta ->> 'name', ''), ' ', 1),
                                ''), 80);
  v_last text := left(coalesce(v_meta ->> 'last_name', v_meta ->> 'family_name', ''), 80);
  v_household uuid;
begin
  if v_first = '' then v_first := split_part(coalesce(new.email, 'usuario'), '@', 1); end if;

  insert into public.households (name, owner_id)
  values (left('Finanzas de ' || v_first, 80), new.id)
  returning id into v_household;

  insert into public.profiles (id, first_name, last_name, second_last_name, email, avatar_url, default_household_id, locale)
  values (new.id, v_first, v_last, nullif(left(v_meta ->> 'second_last_name', 80), ''), new.email,
          v_meta ->> 'avatar_url', v_household,
          case when v_meta ->> 'locale' in ('es-MX', 'en-US', 'pt-BR') then v_meta ->> 'locale' else 'es-MX' end);

  insert into public.consents (user_id, document, version)
  select new.id, d.document, left(d.version, 20)
    from (values ('terms', v_meta ->> 'terms_version'), ('privacy', v_meta ->> 'privacy_version')) d(document, version)
   where nullif(d.version, '') is not null;

  insert into public.activity_log (user_id, household_id, action) values (new.id, v_household, 'user.signup');
  return new;
end $$;
