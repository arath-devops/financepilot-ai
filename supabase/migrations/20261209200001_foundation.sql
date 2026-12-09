-- =====================================================================
-- FinancePilot AI · Fase 1 · Fundamentos
-- Extensiones, esquema privado, tipos y utilidades compartidas.
-- Doc: Arquitectura y diseño técnico, sección 5.
-- =====================================================================

create extension if not exists pgcrypto with schema extensions;
create extension if not exists pg_trgm with schema extensions;

-- Esquema privado: helpers de RLS y triggers. No se expone por la Data API.
create schema if not exists private;
revoke all on schema private from public;
grant usage on schema private to authenticated, service_role;

-- ---------------------------------------------------------------------
-- Tipos
-- ---------------------------------------------------------------------
create type public.currency_code as enum ('MXN', 'USD', 'EUR');
create type public.app_role as enum ('user', 'admin');
create type public.household_role as enum ('owner', 'admin', 'member', 'viewer');
create type public.member_relationship as enum ('self', 'spouse', 'partner', 'child', 'parent', 'other');
create type public.visibility as enum ('private', 'household');
create type public.account_type as enum ('debit', 'savings', 'credit_card', 'loan', 'investment', 'cash', 'wallet');
create type public.tx_direction as enum ('income', 'expense', 'transfer');
create type public.category_source as enum ('ai', 'rule', 'keyword', 'user', 'import');
create type public.import_file_type as enum ('pdf', 'csv', 'xlsx', 'image');
create type public.import_status as enum ('queued', 'processing', 'needs_review', 'completed', 'failed');
create type public.frequency as enum ('weekly', 'biweekly', 'monthly', 'quarterly', 'yearly');
create type public.subscription_status as enum ('active', 'paused', 'cancelled', 'ignored');
create type public.debt_type as enum ('credit_card', 'personal_loan', 'mortgage', 'auto_loan', 'student_loan', 'other');
create type public.goal_type as enum ('emergency', 'home', 'car', 'vacation', 'retirement', 'education', 'other');
create type public.investment_type as enum ('stocks', 'etf', 'fund', 'bonds', 'cetes', 'crypto', 'real_estate', 'retirement', 'other');
create type public.alert_type as enum (
  'budget_threshold', 'duplicate_charge', 'suspicious_charge', 'subscription_upcoming',
  'subscription_price_increase', 'debt_payment_due', 'negative_forecast', 'goal_behind',
  'score_drop', 'low_balance', 'import_finished'
);
create type public.alert_severity as enum ('info', 'warning', 'critical');
create type public.notification_channel as enum ('in_app', 'push', 'email');
create type public.forecast_scenario as enum ('conservative', 'probable', 'optimistic');
create type public.report_format as enum ('pdf', 'xlsx', 'csv');

-- ---------------------------------------------------------------------
-- Utilidades
-- ---------------------------------------------------------------------
create or replace function private.set_updated_at()
returns trigger language plpgsql set search_path = '' as $$
begin
  new.updated_at := now();
  return new;
end $$;

-- Normaliza descripciones bancarias a un comercio estable:
-- 'UBER *TRIP 8XK2 CDMX MX' -> 'uber trip'
create or replace function public.normalize_merchant(raw text)
returns text language sql immutable parallel safe set search_path = '' as $$
  select nullif(trim(regexp_replace(
    regexp_replace(
      regexp_replace(lower(coalesce(raw, '')), '[0-9]{3,}|\*|#|/|\.com|\.mx', ' ', 'g'),
      '\m(cdmx|mx|mex|mexico|gdl|mty|sa de cv|s a de c v|pago|compra|cargo|tarjeta|tdc|tdd|ref|folio)\M', ' ', 'g'),
    '\s+', ' ', 'g')), '');
$$;
