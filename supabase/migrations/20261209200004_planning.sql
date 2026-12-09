-- =====================================================================
-- Planeación: presupuestos, deudas, metas e inversiones
-- =====================================================================

create table public.budgets (
  id uuid primary key default gen_random_uuid(),
  household_id uuid not null references public.households (id) on delete cascade,
  category_id uuid not null references public.categories (id) on delete cascade,
  member_id uuid references auth.users (id) on delete cascade,   -- null = todo el hogar
  amount numeric(14,2) not null check (amount > 0),
  currency public.currency_code not null default 'MXN',
  period text not null default 'monthly' check (period in ('weekly', 'monthly', 'yearly')),
  thresholds numeric(3,2)[] not null default '{0.80,0.90,1.00}',
  rollover boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create unique index budgets_unique_idx on public.budgets
  (household_id, category_id, coalesce(member_id, '00000000-0000-0000-0000-000000000000'::uuid), period);
create index budgets_category_idx on public.budgets (category_id);
create index budgets_member_idx on public.budgets (member_id);

create table public.debts (
  id uuid primary key default gen_random_uuid(),
  household_id uuid not null references public.households (id) on delete cascade,
  owner_id uuid not null references auth.users (id) on delete cascade,
  account_id uuid references public.accounts (id) on delete set null,
  name text not null,
  type public.debt_type not null,
  currency public.currency_code not null default 'MXN',
  original_amount numeric(14,2) check (original_amount >= 0),
  balance numeric(14,2) not null check (balance >= 0),
  annual_rate numeric(7,4) not null default 0 check (annual_rate between 0 and 5), -- 0.45 = 45 %
  minimum_payment numeric(14,2) not null default 0 check (minimum_payment >= 0),
  planned_payment numeric(14,2) check (planned_payment >= 0),
  statement_day smallint check (statement_day between 1 and 31),  -- día de corte
  due_day smallint check (due_day between 1 and 31),              -- día de pago
  visibility public.visibility not null default 'household',
  paid_off_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index debts_household_idx on public.debts (household_id);
create index debts_owner_idx on public.debts (owner_id);
create index debts_account_idx on public.debts (account_id);

create table public.goals (
  id uuid primary key default gen_random_uuid(),
  household_id uuid not null references public.households (id) on delete cascade,
  owner_id uuid not null references auth.users (id) on delete cascade,
  type public.goal_type not null default 'other',
  name text not null,
  icon text,
  target_amount numeric(14,2) not null check (target_amount > 0),
  current_amount numeric(14,2) not null default 0 check (current_amount >= 0),
  monthly_contribution numeric(14,2) check (monthly_contribution >= 0),
  currency public.currency_code not null default 'MXN',
  target_date date,
  visibility public.visibility not null default 'household',
  completed_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index goals_household_idx on public.goals (household_id);
create index goals_owner_idx on public.goals (owner_id);

create table public.goal_contributions (
  id uuid primary key default gen_random_uuid(),
  goal_id uuid not null references public.goals (id) on delete cascade,
  household_id uuid not null references public.households (id) on delete cascade,
  amount numeric(14,2) not null check (amount <> 0),   -- negativo = retiro
  contributed_on date not null default current_date,
  transaction_id uuid references public.transactions (id) on delete set null,
  created_by uuid references auth.users (id) on delete set null,
  note text,
  created_at timestamptz not null default now()
);
create index goal_contributions_goal_idx on public.goal_contributions (goal_id, contributed_on desc);
create index goal_contributions_household_idx on public.goal_contributions (household_id);
create index goal_contributions_transaction_idx on public.goal_contributions (transaction_id);
create index goal_contributions_created_by_idx on public.goal_contributions (created_by);

-- Mantiene goals.current_amount con la suma de aportaciones.
create or replace function private.sync_goal_amount()
returns trigger language plpgsql security definer set search_path = '' as $$
declare
  v_goal uuid := coalesce(new.goal_id, old.goal_id);
begin
  update public.goals g
     set current_amount = greatest(0, coalesce((select sum(c.amount) from public.goal_contributions c where c.goal_id = v_goal), 0))
   where g.id = v_goal;
  return null;
end $$;
create trigger goal_contributions_sync after insert or update or delete on public.goal_contributions
  for each row execute function private.sync_goal_amount();

create table public.investments (
  id uuid primary key default gen_random_uuid(),
  household_id uuid not null references public.households (id) on delete cascade,
  owner_id uuid not null references auth.users (id) on delete cascade,
  account_id uuid references public.accounts (id) on delete set null,
  name text not null,
  type public.investment_type not null,
  ticker text,
  units numeric(20,8),
  cost_basis numeric(14,2) check (cost_basis >= 0),
  market_value numeric(14,2) not null default 0 check (market_value >= 0),
  currency public.currency_code not null default 'MXN',
  valued_at date not null default current_date,
  visibility public.visibility not null default 'household',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index investments_household_idx on public.investments (household_id);
create index investments_owner_idx on public.investments (owner_id);
create index investments_account_idx on public.investments (account_id);

create trigger budgets_updated_at before update on public.budgets
  for each row execute function private.set_updated_at();
create trigger debts_updated_at before update on public.debts
  for each row execute function private.set_updated_at();
create trigger goals_updated_at before update on public.goals
  for each row execute function private.set_updated_at();
create trigger investments_updated_at before update on public.investments
  for each row execute function private.set_updated_at();
