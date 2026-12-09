-- =====================================================================
-- Inteligencia (alertas, score, forecast, copiloto) y operación (auditoría)
-- Lo calculado por workers se escribe sólo con service_role.
-- =====================================================================

create table public.alerts (
  id uuid primary key default gen_random_uuid(),
  household_id uuid not null references public.households (id) on delete cascade,
  user_id uuid references auth.users (id) on delete cascade,     -- null = para todo el hogar
  type public.alert_type not null,
  severity public.alert_severity not null default 'info',
  title text not null,
  body text,
  data jsonb not null default '{}'::jsonb,
  dedupe_key text not null,
  read_at timestamptz,
  pushed_at timestamptz,
  emailed_at timestamptz,
  created_at timestamptz not null default now(),
  unique (household_id, dedupe_key)
);
create index alerts_household_created_idx on public.alerts (household_id, created_at desc);
create index alerts_user_unread_idx on public.alerts (user_id) where read_at is null;

create table public.insights (
  id uuid primary key default gen_random_uuid(),
  household_id uuid not null references public.households (id) on delete cascade,
  period_month date not null check (extract(day from period_month) = 1),
  kind text not null,
  title text not null,
  body text not null,
  impact_amount numeric(14,2),
  data jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now()
);
create index insights_household_period_idx on public.insights (household_id, period_month desc);

create table public.financial_scores (
  id uuid primary key default gen_random_uuid(),
  household_id uuid not null references public.households (id) on delete cascade,
  user_id uuid references auth.users (id) on delete cascade,      -- null = score del hogar
  computed_on date not null default current_date,
  score smallint not null check (score between 0 and 100),
  components jsonb not null,
  created_at timestamptz not null default now()
);
create unique index financial_scores_daily_uq on public.financial_scores
  (household_id, coalesce(user_id, '00000000-0000-0000-0000-000000000000'::uuid), computed_on);
create index financial_scores_user_idx on public.financial_scores (user_id);

create table public.forecasts (
  id uuid primary key default gen_random_uuid(),
  household_id uuid not null references public.households (id) on delete cascade,
  horizon_days smallint not null check (horizon_days in (30, 90, 180, 365)),
  scenario public.forecast_scenario not null,
  series jsonb not null,            -- [{date, balance}]
  negative_on date,                 -- primera fecha con saldo negativo, si existe
  model_version text not null,
  generated_at timestamptz not null default now(),
  unique (household_id, horizon_days, scenario)
);

create table public.chat_conversations (
  id uuid primary key default gen_random_uuid(),
  household_id uuid not null references public.households (id) on delete cascade,
  user_id uuid not null references auth.users (id) on delete cascade,
  title text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index chat_conversations_user_idx on public.chat_conversations (user_id, updated_at desc);
create index chat_conversations_household_idx on public.chat_conversations (household_id);

create table public.chat_messages (
  id uuid primary key default gen_random_uuid(),
  conversation_id uuid not null references public.chat_conversations (id) on delete cascade,
  role text not null check (role in ('user', 'assistant', 'tool')),
  content text not null check (char_length(content) <= 20000),
  tool_calls jsonb,
  created_at timestamptz not null default now()
);
create index chat_messages_conversation_idx on public.chat_messages (conversation_id, created_at);

create table public.ai_usage (
  id bigint generated always as identity primary key,
  user_id uuid references auth.users (id) on delete set null,
  household_id uuid references public.households (id) on delete set null,
  feature text not null check (feature in ('categorize', 'ocr', 'extract', 'copilot', 'insights')),
  provider text not null,
  model text not null,
  input_tokens integer not null default 0,
  output_tokens integer not null default 0,
  pages integer,
  cost_usd numeric(10,6) not null default 0,
  latency_ms integer,
  success boolean not null default true,
  created_at timestamptz not null default now()
);
create index ai_usage_created_idx on public.ai_usage (created_at desc);
create index ai_usage_user_idx on public.ai_usage (user_id, created_at desc);
create index ai_usage_household_idx on public.ai_usage (household_id);

create table public.reports (
  id uuid primary key default gen_random_uuid(),
  household_id uuid not null references public.households (id) on delete cascade,
  created_by uuid not null references auth.users (id) on delete cascade,
  period_start date not null,
  period_end date not null check (period_end >= period_start),
  format public.report_format not null,
  status text not null default 'queued' check (status in ('queued', 'ready', 'failed')),
  storage_path text,
  created_at timestamptz not null default now()
);
create index reports_household_idx on public.reports (household_id, created_at desc);
create index reports_created_by_idx on public.reports (created_by);

-- Auditoría inmutable de cambios sensibles. Sin datos financieros en claro.
create table public.audit_log (
  id bigint generated always as identity primary key,
  actor_id uuid,                        -- sin FK: el registro sobrevive al borrado del usuario
  household_id uuid,
  table_name text not null,
  record_id text,
  operation text not null check (operation in ('INSERT', 'UPDATE', 'DELETE')),
  old_data jsonb,
  new_data jsonb,
  changed_fields text[],
  ip inet,
  created_at timestamptz not null default now()
);
create index audit_log_created_idx on public.audit_log (created_at desc);
create index audit_log_household_idx on public.audit_log (household_id, created_at desc);
create index audit_log_actor_idx on public.audit_log (actor_id, created_at desc);

create table public.activity_log (
  id bigint generated always as identity primary key,
  user_id uuid references auth.users (id) on delete set null,
  household_id uuid references public.households (id) on delete cascade,
  action text not null check (char_length(action) <= 80),
  metadata jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now()
);
create index activity_log_created_idx on public.activity_log (created_at desc);
create index activity_log_user_idx on public.activity_log (user_id);
create index activity_log_household_idx on public.activity_log (household_id);

create trigger chat_conversations_updated_at before update on public.chat_conversations
  for each row execute function private.set_updated_at();

-- ---------------------------------------------------------------------
-- Trigger genérico de auditoría
-- ---------------------------------------------------------------------
create or replace function private.audit_row()
returns trigger language plpgsql security definer set search_path = '' as $$
declare
  -- Columnas que nunca se copian al log.
  v_redact constant text[] := array['last4', 'notes', 'description_raw', 'concept', 'token_hash', 'email'];
  v_old jsonb := case when tg_op <> 'INSERT' then to_jsonb(old) end;
  v_new jsonb := case when tg_op <> 'DELETE' then to_jsonb(new) end;
  v_changed text[];
  v_ip text := nullif(split_part(coalesce(current_setting('request.headers', true)::jsonb ->> 'x-forwarded-for', ''), ',', 1), '');
  k text;
begin
  if tg_op = 'UPDATE' then
    select array_agg(key order by key) into v_changed
      from jsonb_each(v_new) n where n.value is distinct from v_old -> n.key and n.key <> 'updated_at';
    if v_changed is null then return null; end if;
  end if;
  foreach k in array v_redact loop
    v_old := v_old - k;
    v_new := v_new - k;
  end loop;
  insert into public.audit_log (actor_id, household_id, table_name, record_id, operation, old_data, new_data, changed_fields, ip)
  values (
    (select auth.uid()),
    coalesce((v_new ->> 'household_id'), (v_old ->> 'household_id'),
             case when tg_table_name = 'households' then coalesce(v_new ->> 'id', v_old ->> 'id') end)::uuid,
    tg_table_name,
    coalesce(v_new ->> 'id', v_old ->> 'id', v_new ->> 'user_id', v_old ->> 'user_id'),
    tg_op, v_old, v_new, v_changed,
    case when v_ip ~ '^[0-9a-fA-F:.]+$' then v_ip::inet end
  );
  return null;
end $$;

do $$
declare t text;
begin
  foreach t in array array[
    'households', 'household_members', 'household_invitations', 'profiles', 'accounts',
    'budgets', 'debts', 'goals', 'investments', 'categorization_rules'
  ] loop
    execute format(
      'create trigger %1$s_audit after insert or update or delete on public.%1$s
         for each row execute function private.audit_row()', t);
  end loop;
end $$;

-- En movimientos sólo se auditan ediciones y borrados (no las importaciones masivas).
create trigger transactions_audit after update or delete on public.transactions
  for each row execute function private.audit_row();
