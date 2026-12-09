-- =====================================================================
-- Alta de usuarios e invitaciones familiares
-- =====================================================================

-- Al registrarse: perfil + hogar personal (el trigger del hogar lo agrega como owner).
-- Los nombres llegan en raw_user_meta_data desde el registro (fase 2) o del proveedor OAuth.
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

  insert into public.profiles (id, first_name, last_name, second_last_name, email, avatar_url, default_household_id)
  values (new.id, v_first, v_last, nullif(left(v_meta ->> 'second_last_name', 80), ''), new.email,
          v_meta ->> 'avatar_url', v_household);

  insert into public.activity_log (user_id, household_id, action) values (new.id, v_household, 'user.signup');
  return new;
end $$;

create trigger on_auth_user_created after insert on auth.users
  for each row execute function private.handle_new_user();

-- Crea una invitación y devuelve el token en claro UNA sola vez (se guarda su hash).
create or replace function public.create_household_invitation(
  p_household_id uuid,
  p_email text,
  p_role public.household_role default 'member',
  p_relationship public.member_relationship default 'other'
) returns text language plpgsql security definer set search_path = '' as $$
declare
  v_token text := encode(extensions.gen_random_bytes(32), 'hex');
begin
  if not private.can_manage(p_household_id) then
    raise exception 'not allowed' using errcode = 'insufficient_privilege';
  end if;
  if p_role = 'owner' then
    raise exception 'cannot invite as owner' using errcode = 'check_violation';
  end if;
  insert into public.household_invitations (household_id, email, role, relationship, token_hash, invited_by)
  values (p_household_id, lower(trim(p_email)), p_role, p_relationship,
          encode(extensions.digest(v_token, 'sha256'), 'hex'), (select auth.uid()));
  return v_token;
end $$;

-- Acepta una invitación: el correo del usuario debe coincidir y no haber expirado.
create or replace function public.accept_household_invitation(p_token text)
returns uuid language plpgsql security definer set search_path = '' as $$
declare
  v_inv public.household_invitations;
  v_email text;
begin
  select u.email into v_email from auth.users u where u.id = (select auth.uid());
  select * into v_inv from public.household_invitations i
   where i.token_hash = encode(extensions.digest(p_token, 'sha256'), 'hex')
     and i.accepted_at is null and i.expires_at > now()
   for update;
  if v_inv.id is null then
    raise exception 'invalid or expired invitation' using errcode = 'no_data_found';
  end if;
  if lower(v_inv.email) <> lower(coalesce(v_email, '')) then
    raise exception 'invitation belongs to another email' using errcode = 'insufficient_privilege';
  end if;

  insert into public.household_members (household_id, user_id, role, relationship)
  values (v_inv.household_id, (select auth.uid()), v_inv.role, v_inv.relationship)
  on conflict (household_id, user_id) do nothing;

  update public.household_invitations
     set accepted_at = now(), accepted_by = (select auth.uid())
   where id = v_inv.id;
  return v_inv.household_id;
end $$;

-- Métricas agregadas para el panel admin (sin datos personales).
create or replace function public.admin_stats()
returns jsonb language plpgsql stable security definer set search_path = '' as $$
begin
  if not private.is_admin() then
    raise exception 'admin only' using errcode = 'insufficient_privilege';
  end if;
  return jsonb_build_object(
    'users', (select count(*) from public.profiles where deleted_at is null),
    'households', (select count(*) from public.households),
    'accounts', (select count(*) from public.accounts),
    'transactions', (select count(*) from public.transactions),
    'imports_last_7d', (select count(*) from public.import_jobs where created_at > now() - interval '7 days'),
    'imports_failed_last_7d', (select count(*) from public.import_jobs
                                where status = 'failed' and created_at > now() - interval '7 days'),
    'ai_cost_usd_last_30d', (select coalesce(sum(cost_usd), 0) from public.ai_usage
                              where created_at > now() - interval '30 days')
  );
end $$;
