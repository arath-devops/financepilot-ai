-- =====================================================================
-- Cuentas, catálogos, importaciones y movimientos
-- =====================================================================

-- Tipos de cambio diarios (sync desde Banxico / BCE en fase 3)
create table public.fx_rates (
  rate_date date not null,
  base public.currency_code not null,
  quote public.currency_code not null check (quote <> base),
  rate numeric(18,8) not null check (rate > 0),
  source text not null default 'banxico',
  primary key (rate_date, base, quote)
);
create index fx_rates_pair_date_idx on public.fx_rates (base, quote, rate_date desc);

-- Último tipo de cambio disponible a una fecha (directo o inverso).
create or replace function public.fx_rate(p_from public.currency_code, p_to public.currency_code, p_date date)
returns numeric language sql stable set search_path = '' as $$
  select case when p_from = p_to then 1::numeric else coalesce(
    (select r.rate from public.fx_rates r
      where r.base = p_from and r.quote = p_to and r.rate_date <= p_date
      order by r.rate_date desc limit 1),
    (select 1 / r.rate from public.fx_rates r
      where r.base = p_to and r.quote = p_from and r.rate_date <= p_date
      order by r.rate_date desc limit 1)
  ) end;
$$;

create table public.institutions (
  id text primary key check (id ~ '^[a-z0-9_]+$'),
  name text not null,
  country text not null default 'MX',
  color text,
  parser_profile jsonb not null default '{}'::jsonb,
  is_active boolean not null default true
);

create table public.categories (
  id uuid primary key default gen_random_uuid(),
  household_id uuid references public.households (id) on delete cascade, -- null = sistema
  slug text not null check (slug ~ '^[a-z0-9_]+$'),
  name text not null,
  kind public.tx_direction not null default 'expense',
  icon text,
  color text,
  parent_id uuid references public.categories (id) on delete set null,
  sort_order smallint not null default 100,
  created_at timestamptz not null default now()
);
create unique index categories_system_slug_uq on public.categories (slug) where household_id is null;
create unique index categories_household_slug_uq on public.categories (household_id, slug) where household_id is not null;
create index categories_parent_idx on public.categories (parent_id);

-- Catálogo compartido de comercios (lo alimentan los workers con service_role).
create table public.merchants (
  id uuid primary key default gen_random_uuid(),
  normalized_name text not null unique,
  display_name text not null,
  aliases text[] not null default '{}',
  logo_url text,
  suggested_category_id uuid references public.categories (id) on delete set null,
  created_at timestamptz not null default now()
);
create index merchants_suggested_category_idx on public.merchants (suggested_category_id);

create table public.accounts (
  id uuid primary key default gen_random_uuid(),
  household_id uuid not null references public.households (id) on delete cascade,
  owner_id uuid not null references auth.users (id) on delete cascade,
  institution_id text references public.institutions (id),
  name text not null check (char_length(name) between 1 and 80),
  type public.account_type not null,
  currency public.currency_code not null default 'MXN',
  current_balance numeric(14,2) not null default 0,
  credit_limit numeric(14,2) check (credit_limit >= 0),
  -- Sólo los últimos 4 dígitos (permitido por PCI DSS); nunca el número completo.
  last4 text check (last4 ~ '^[0-9]{4}$'),
  visibility public.visibility not null default 'household',
  low_balance_threshold numeric(14,2),
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index accounts_household_idx on public.accounts (household_id);
create index accounts_owner_idx on public.accounts (owner_id);
create index accounts_institution_idx on public.accounts (institution_id);

-- Las cuentas "private" sólo las ve su dueño, aunque sea del mismo hogar.
create or replace function private.can_view_account(aid uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from public.accounts a
    join public.household_members m on m.household_id = a.household_id and m.user_id = (select auth.uid())
    where a.id = aid and (a.visibility = 'household' or a.owner_id = (select auth.uid()))
  );
$$;

create table public.import_jobs (
  id uuid primary key default gen_random_uuid(),
  household_id uuid not null references public.households (id) on delete cascade,
  account_id uuid references public.accounts (id) on delete set null,
  institution_id text references public.institutions (id),
  uploaded_by uuid not null references auth.users (id) on delete cascade,
  file_name text not null,
  file_type public.import_file_type not null,
  storage_path text,
  size_bytes bigint check (size_bytes between 0 and 20971520),
  status public.import_status not null default 'queued',
  ocr_provider text,
  pages integer,
  rows_total integer not null default 0,
  rows_imported integer not null default 0,
  duplicates_skipped integer not null default 0,
  period_start date,
  period_end date,
  error text,
  created_at timestamptz not null default now(),
  started_at timestamptz,
  finished_at timestamptz
);
create index import_jobs_household_created_idx on public.import_jobs (household_id, created_at desc);
create index import_jobs_account_idx on public.import_jobs (account_id);
create index import_jobs_institution_idx on public.import_jobs (institution_id);
create index import_jobs_uploaded_by_idx on public.import_jobs (uploaded_by);

-- Va antes de transactions por la FK subscription_id.
create table public.subscriptions (
  id uuid primary key default gen_random_uuid(),
  household_id uuid not null references public.households (id) on delete cascade,
  account_id uuid references public.accounts (id) on delete set null,
  merchant_id uuid references public.merchants (id) on delete set null,
  merchant_normalized text not null,
  name text not null,
  amount numeric(14,2) not null check (amount >= 0),
  currency public.currency_code not null default 'MXN',
  frequency public.frequency not null default 'monthly',
  annual_cost numeric(14,2) generated always as (
    amount * case frequency when 'weekly' then 52 when 'biweekly' then 26 when 'monthly' then 12
                            when 'quarterly' then 4 else 1 end) stored,
  last_charge_date date,
  next_charge_date date,
  status public.subscription_status not null default 'active',
  detected_automatically boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (household_id, merchant_normalized, currency)
);
create index subscriptions_account_idx on public.subscriptions (account_id);
create index subscriptions_merchant_idx on public.subscriptions (merchant_id);
create index subscriptions_next_charge_idx on public.subscriptions (household_id, next_charge_date) where status = 'active';

create table public.transactions (
  id uuid primary key default gen_random_uuid(),
  household_id uuid not null references public.households (id) on delete cascade,
  account_id uuid not null references public.accounts (id) on delete cascade,
  import_job_id uuid references public.import_jobs (id) on delete set null,
  created_by uuid references auth.users (id) on delete set null,
  posted_at date not null,
  description_raw text not null check (char_length(description_raw) between 1 and 500),
  concept text,
  merchant_id uuid references public.merchants (id) on delete set null,
  merchant_normalized text generated always as (public.normalize_merchant(description_raw)) stored,
  direction public.tx_direction not null,
  amount numeric(14,2) not null check (amount > 0),   -- siempre positivo; el signo lo da direction
  currency public.currency_code not null default 'MXN',
  fx_rate numeric(18,8) not null default 1,           -- a la moneda base del hogar
  amount_base numeric(14,2) not null default 0,
  category_id uuid references public.categories (id) on delete set null,
  category_source public.category_source,
  ai_confidence real check (ai_confidence between 0 and 1),
  subscription_id uuid references public.subscriptions (id) on delete set null,
  duplicate_of uuid references public.transactions (id) on delete set null,
  suspicious_score real not null default 0 check (suspicious_score between 0 and 1),
  suspicious_reason text,
  reviewed boolean not null default false,
  notes text check (char_length(notes) <= 1000),
  dedupe_hash text not null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (account_id, dedupe_hash)
);
create index transactions_household_posted_idx on public.transactions (household_id, posted_at desc);
create index transactions_account_posted_idx on public.transactions (account_id, posted_at desc);
create index transactions_household_merchant_idx on public.transactions (household_id, merchant_normalized);
create index transactions_category_idx on public.transactions (category_id);
create index transactions_import_job_idx on public.transactions (import_job_id);
create index transactions_created_by_idx on public.transactions (created_by);
create index transactions_merchant_idx on public.transactions (merchant_id);
create index transactions_subscription_idx on public.transactions (subscription_id);
create index transactions_duplicate_idx on public.transactions (duplicate_of) where duplicate_of is not null;
create index transactions_suspicious_idx on public.transactions (household_id, posted_at desc) where suspicious_score > 0.4;
create index transactions_search_trgm_idx on public.transactions using gin (description_raw extensions.gin_trgm_ops);

create table public.categorization_rules (
  id uuid primary key default gen_random_uuid(),
  household_id uuid not null references public.households (id) on delete cascade,
  merchant_pattern text not null,
  match_type text not null default 'exact' check (match_type in ('exact', 'prefix', 'contains')),
  category_id uuid not null references public.categories (id) on delete cascade,
  source public.category_source not null default 'user',
  hits integer not null default 1 check (hits >= 0),
  created_by uuid references auth.users (id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (household_id, merchant_pattern, match_type)
);
create index categorization_rules_category_idx on public.categorization_rules (category_id);
create index categorization_rules_created_by_idx on public.categorization_rules (created_by);

-- ---------------------------------------------------------------------
-- Triggers de movimientos
-- ---------------------------------------------------------------------

-- La cuenta debe pertenecer al mismo hogar que el movimiento.
create or replace function private.tx_check_household()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if not exists (
    select 1 from public.accounts a where a.id = new.account_id and a.household_id = new.household_id
  ) then
    raise exception 'account % does not belong to household %', new.account_id, new.household_id
      using errcode = 'check_violation';
  end if;
  return new;
end $$;
create trigger transactions_household_check before insert or update of account_id, household_id
  on public.transactions for each row execute function private.tx_check_household();

-- Convierte a la moneda base del hogar.
create or replace function private.tx_fill_fx()
returns trigger language plpgsql security definer set search_path = '' as $$
declare
  v_base public.currency_code;
  v_rate numeric;
begin
  select h.base_currency into v_base from public.households h where h.id = new.household_id;
  v_rate := coalesce(public.fx_rate(new.currency, v_base, new.posted_at), 1);
  new.fx_rate := v_rate;
  new.amount_base := round(new.amount * v_rate, 2);
  return new;
end $$;
create trigger transactions_fx before insert or update of amount, currency, posted_at, household_id
  on public.transactions for each row execute function private.tx_fill_fx();

-- Aprendizaje: al corregir una categoría se guarda la regla del comercio y se
-- reclasifican los demás movimientos del comercio que no fueron editados a mano.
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
       set category_id = new.category_id, category_source = 'rule'
     where t.household_id = new.household_id
       and t.merchant_normalized = new.merchant_normalized
       and t.id <> new.id
       and coalesce(t.category_source, 'ai') <> 'user';
  end if;
  return new;
end $$;
create trigger transactions_learn after update of category_id on public.transactions
  for each row when (pg_trigger_depth() = 0) execute function private.learn_from_correction();

create trigger accounts_updated_at before update on public.accounts
  for each row execute function private.set_updated_at();
create trigger transactions_updated_at before update on public.transactions
  for each row execute function private.set_updated_at();
create trigger subscriptions_updated_at before update on public.subscriptions
  for each row execute function private.set_updated_at();
create trigger categorization_rules_updated_at before update on public.categorization_rules
  for each row execute function private.set_updated_at();
