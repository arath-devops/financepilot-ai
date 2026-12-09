-- =====================================================================
-- Identidad y hogar (frontera de seguridad de RLS)
-- =====================================================================

create table public.households (
  id uuid primary key default gen_random_uuid(),
  name text not null check (char_length(name) between 1 and 80),
  owner_id uuid not null references auth.users (id) on delete cascade,
  base_currency public.currency_code not null default 'MXN',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index households_owner_idx on public.households (owner_id);

create table public.profiles (
  id uuid primary key references auth.users (id) on delete cascade,
  first_name text not null default '' check (char_length(first_name) <= 80),
  last_name text not null default '' check (char_length(last_name) <= 80),
  second_last_name text check (char_length(second_last_name) <= 80),
  email text,
  avatar_url text,
  locale text not null default 'es-MX' check (locale in ('es-MX', 'en-US', 'pt-BR')),
  timezone text not null default 'America/Mexico_City',
  base_currency public.currency_code not null default 'MXN',
  role public.app_role not null default 'user',
  default_household_id uuid references public.households (id) on delete set null,
  deleted_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index profiles_default_household_idx on public.profiles (default_household_id);

create table public.household_members (
  household_id uuid not null references public.households (id) on delete cascade,
  user_id uuid not null references auth.users (id) on delete cascade,
  role public.household_role not null default 'member',
  relationship public.member_relationship not null default 'other',
  monthly_allowance numeric(14,2) check (monthly_allowance >= 0),
  joined_at timestamptz not null default now(),
  primary key (household_id, user_id)
);
create index household_members_user_idx on public.household_members (user_id);

-- El token sólo existe en claro en la respuesta de create_household_invitation();
-- aquí se guarda su SHA-256.
create table public.household_invitations (
  id uuid primary key default gen_random_uuid(),
  household_id uuid not null references public.households (id) on delete cascade,
  email text not null check (email ~* '^[^@\s]+@[^@\s]+\.[^@\s]+$'),
  role public.household_role not null default 'member' check (role <> 'owner'),
  relationship public.member_relationship not null default 'other',
  token_hash text not null unique,
  invited_by uuid not null references auth.users (id) on delete cascade,
  expires_at timestamptz not null default now() + interval '7 days',
  accepted_at timestamptz,
  accepted_by uuid references auth.users (id) on delete set null,
  created_at timestamptz not null default now()
);
create index household_invitations_household_idx on public.household_invitations (household_id);
create index household_invitations_invited_by_idx on public.household_invitations (invited_by);
create index household_invitations_accepted_by_idx on public.household_invitations (accepted_by);
create index household_invitations_email_idx on public.household_invitations (lower(email));

create table public.user_devices (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users (id) on delete cascade,
  fcm_token text not null unique,
  platform text not null check (platform in ('android', 'ios', 'web')),
  app_version text,
  last_seen_at timestamptz not null default now(),
  created_at timestamptz not null default now()
);
create index user_devices_user_idx on public.user_devices (user_id);

create table public.notification_preferences (
  user_id uuid not null references auth.users (id) on delete cascade,
  alert_type public.alert_type not null,
  channel public.notification_channel not null,
  enabled boolean not null default true,
  quiet_hours_start time,
  quiet_hours_end time,
  updated_at timestamptz not null default now(),
  primary key (user_id, alert_type, channel)
);

-- Registro inmutable de aceptación de términos y aviso de privacidad (LFPDPPP / GDPR).
create table public.consents (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users (id) on delete cascade,
  document text not null check (document in ('terms', 'privacy', 'marketing', 'ai_processing')),
  version text not null,
  accepted boolean not null default true,
  created_at timestamptz not null default now()
);
create index consents_user_idx on public.consents (user_id, document, created_at desc);

create trigger households_updated_at before update on public.households
  for each row execute function private.set_updated_at();
create trigger profiles_updated_at before update on public.profiles
  for each row execute function private.set_updated_at();
create trigger notification_preferences_updated_at before update on public.notification_preferences
  for each row execute function private.set_updated_at();

-- ---------------------------------------------------------------------
-- Helpers de RLS: security definer, evaluados una vez por consulta
-- cuando las políticas los envuelven en (select ...).
-- ---------------------------------------------------------------------
create or replace function private.is_member(hid uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from public.household_members m
    where m.household_id = hid and m.user_id = (select auth.uid())
  );
$$;

create or replace function private.can_write(hid uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from public.household_members m
    where m.household_id = hid and m.user_id = (select auth.uid())
      and m.role in ('owner', 'admin', 'member')
  );
$$;

create or replace function private.can_manage(hid uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from public.household_members m
    where m.household_id = hid and m.user_id = (select auth.uid())
      and m.role in ('owner', 'admin')
  );
$$;

create or replace function private.is_admin()
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from public.profiles p
    where p.id = (select auth.uid()) and p.role = 'admin' and p.deleted_at is null
  );
$$;

create or replace function private.my_households()
returns setof uuid language sql stable security definer set search_path = '' as $$
  select m.household_id from public.household_members m where m.user_id = (select auth.uid());
$$;

-- Quien crea un hogar queda como owner automáticamente.
create or replace function private.add_owner_member()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  insert into public.household_members (household_id, user_id, role, relationship)
  values (new.id, new.owner_id, 'owner', 'self')
  on conflict (household_id, user_id) do update set role = 'owner';
  return new;
end $$;
create trigger households_add_owner after insert on public.households
  for each row execute function private.add_owner_member();
