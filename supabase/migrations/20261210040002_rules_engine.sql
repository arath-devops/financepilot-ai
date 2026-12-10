-- =====================================================================
-- Motor de reglas financieras (2/2).
--
-- Una regla es "si <métrica> <operador> <umbral> → <acción>", guardada en
-- la base de datos y evaluada sola:
--
--   * cada vez que entran o cambian movimientos, presupuestos, metas o
--     saldos (triggers por sentencia o por fila, según el caso);
--   * una vez al día con pg_cron (07:00 CDMX), para lo que depende del
--     calendario (metas, cierre de mes).
--
-- Acciones:
--   alert          → public.alerts (in-app + push con dispatch-alerts)
--   recommendation → public.insights (kind = 'recommendation')
--   insight        → public.insights (kind = 'insight')
--
-- Métricas (cada una devuelve un "sujeto" por presupuesto, categoría,
-- meta, cuenta u hogar, con su valor):
--   budget_usage           gastado / disponible del periodo (1.0 = 100 %)
--   category_spend_change  cambio del gasto por categoría, mes en curso vs
--                          el mismo tramo del mes anterior (0.30 = +30 %)
--   goal_progress          ahorrado / lo que deberías llevar hoy (1.0 = al día)
--   account_balance        saldo de la cuenta, en su moneda
--   savings_rate           (ingresos - gastos) / ingresos del mes cerrado
--
-- Alcance: household_id nulo = plantilla del sistema (no se evalúa; se
-- copia a cada hogar). user_id nulo = regla del hogar; con user_id es
-- personal: cuenta también las cuentas privadas de esa persona y sólo
-- ella ve sus resultados.
--
-- Nunca repite: cada resultado lleva un dedupe_key por regla, sujeto y
-- periodo. Los avisos de presupuesto 80/90/100 % de la fase 9 pasan a ser
-- la regla "budget_thresholds" y conservan su dedupe_key de siempre.
-- =====================================================================

-- ---------------------------------------------------------------------
-- Tabla
-- ---------------------------------------------------------------------
create table public.financial_rules (
  id uuid primary key default gen_random_uuid(),
  household_id uuid references public.households (id) on delete cascade,  -- null = plantilla
  user_id uuid references auth.users (id) on delete cascade,             -- null = todo el hogar
  template_key text check (template_key ~ '^[a-z0-9_]{1,60}$'),
  name text not null check (char_length(name) between 1 and 80),
  description text check (char_length(description) <= 280),
  metric text not null check (metric in ('budget_usage', 'category_spend_change', 'goal_progress',
                                         'account_balance', 'savings_rate')),
  params jsonb not null default '{}'::jsonb check (jsonb_typeof(params) = 'object'),
  operator text not null check (operator in ('>', '>=', '<', '<=')),
  threshold numeric(14,4),
  action text not null check (action in ('alert', 'recommendation', 'insight')),
  severity public.alert_severity,                 -- null = la que sugiera la métrica
  title_template text check (char_length(title_template) <= 140),
  body_template text check (char_length(body_template) <= 500),
  enabled boolean not null default true,
  created_by uuid references auth.users (id) on delete set null default auth.uid(),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create unique index financial_rules_template_uq on public.financial_rules
  (coalesce(household_id, '00000000-0000-0000-0000-000000000000'::uuid), template_key)
  where template_key is not null;
create index financial_rules_household_idx on public.financial_rules (household_id) where enabled;
create index financial_rules_user_idx on public.financial_rules (user_id);
create index financial_rules_created_by_idx on public.financial_rules (created_by);

create trigger financial_rules_updated_at before update on public.financial_rules
  for each row execute function private.set_updated_at();

-- Resultados "recommendation" e "insight" del motor.
alter table public.insights
  add column user_id uuid references auth.users (id) on delete cascade,     -- null = todo el hogar
  add column rule_id uuid references public.financial_rules (id) on delete set null,
  add column dedupe_key text,
  add column read_at timestamptz;
create unique index insights_dedupe_uq on public.insights (household_id, dedupe_key);
create index insights_user_idx on public.insights (user_id);
create index insights_rule_idx on public.insights (rule_id);

-- ---------------------------------------------------------------------
-- Validación: lo que una regla referencia debe ser del hogar, y una regla
-- del hogar no puede apuntar a algo privado de alguien.
-- ---------------------------------------------------------------------
create or replace function private.rule_validate()
returns trigger language plpgsql security definer set search_path = '' as $$
declare
  p jsonb := new.params;
  v_owner uuid;
  v_vis public.visibility;
begin
  if new.household_id is null then
    return new;  -- plantillas: sólo las crea una migración
  end if;

  if new.user_id is not null and not exists (
    select 1 from public.household_members m
     where m.household_id = new.household_id and m.user_id = new.user_id
  ) then
    raise exception 'rule owner must belong to the household' using errcode = 'check_violation';
  end if;

  if new.threshold is null and not (
       (new.metric = 'budget_usage' and new.operator = '>=')
    or (new.metric = 'account_balance' and new.operator in ('<', '<='))
  ) then
    raise exception 'threshold is required for this metric' using errcode = 'check_violation';
  end if;

  if exists (select 1 from jsonb_object_keys(p) k
              where k not in ('category_id', 'budget_id', 'goal_id', 'account_id', 'min_amount')) then
    raise exception 'unknown rule parameter' using errcode = 'check_violation';
  end if;
  if p ? 'min_amount' and (jsonb_typeof(p -> 'min_amount') <> 'number' or (p ->> 'min_amount')::numeric < 0) then
    raise exception 'min_amount must be a positive number' using errcode = 'check_violation';
  end if;

  if p ? 'category_id' and not exists (
    select 1 from public.categories c
     where c.id = (p ->> 'category_id')::uuid and c.kind = 'expense'
       and (c.household_id is null or c.household_id = new.household_id)
  ) then
    raise exception 'category must be an expense category of this household' using errcode = 'check_violation';
  end if;

  if p ? 'budget_id' and not exists (
    select 1 from public.budgets b
     where b.id = (p ->> 'budget_id')::uuid and b.household_id = new.household_id
  ) then
    raise exception 'budget must belong to the household' using errcode = 'check_violation';
  end if;

  if p ? 'goal_id' then
    select g.owner_id, g.visibility into v_owner, v_vis
      from public.goals g where g.id = (p ->> 'goal_id')::uuid and g.household_id = new.household_id;
    if not found or (v_vis = 'private' and new.user_id is distinct from v_owner) then
      raise exception 'goal must be visible to the rule' using errcode = 'check_violation';
    end if;
  end if;

  if p ? 'account_id' then
    select a.owner_id, a.visibility into v_owner, v_vis
      from public.accounts a where a.id = (p ->> 'account_id')::uuid and a.household_id = new.household_id;
    if not found or (v_vis = 'private' and new.user_id is distinct from v_owner) then
      raise exception 'account must be visible to the rule' using errcode = 'check_violation';
    end if;
  end if;

  return new;
end;
$$;

create trigger financial_rules_validate before insert or update on public.financial_rules
  for each row execute function private.rule_validate();

-- ---------------------------------------------------------------------
-- Ayudantes
-- ---------------------------------------------------------------------
create or replace function private.rule_compare(p_value numeric, p_op text, p_limit numeric)
returns boolean language sql immutable set search_path = '' as $$
  select case p_op when '>' then p_value > p_limit
                   when '>=' then p_value >= p_limit
                   when '<' then p_value < p_limit
                   when '<=' then p_value <= p_limit
                   else false end;
$$;

-- Sustituye {variable} por su valor. Variables desconocidas quedan tal cual.
create or replace function private.rule_render(p_template text, p_vars jsonb)
returns text language plpgsql immutable set search_path = '' as $$
declare
  v_out text := p_template;
  r record;
begin
  if p_template is null then
    return null;
  end if;
  for r in select key, value from jsonb_each_text(coalesce(p_vars, '{}'::jsonb)) loop
    v_out := replace(v_out, '{' || r.key || '}', coalesce(r.value, ''));
  end loop;
  return v_out;
end;
$$;

create or replace function private.pct(p_ratio numeric)
returns text language sql immutable set search_path = '' as $$
  select trim(to_char(round(p_ratio * 100), 'FM9999990'));
$$;

create or replace function private.month_name(p_day date)
returns text language sql immutable set search_path = '' as $$
  select (array['enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio', 'julio', 'agosto',
                'septiembre', 'octubre', 'noviembre', 'diciembre'])[extract(month from p_day)::int];
$$;

-- Gasto e ingreso del hogar (moneda base) entre dos fechas, por categoría
-- de primer nivel, con la visibilidad de la regla. Sin transferencias.
create or replace function private.rule_flows(p_rule public.financial_rules, p_from date, p_to date)
returns table (category_id uuid, direction public.tx_direction, total numeric)
language sql stable security definer set search_path = '' as $$
  select coalesce(c.parent_id, c.id), t.direction, sum(t.amount_base)
    from public.transactions t
    join public.accounts a on a.id = t.account_id
    left join public.categories c on c.id = t.category_id
   where t.household_id = p_rule.household_id
     and t.transfer_group is null
     and t.direction in ('income', 'expense')
     and t.posted_at between p_from and p_to
     and (a.visibility = 'household' or (p_rule.user_id is not null and a.owner_id = p_rule.user_id))
   group by 1, 2;
$$;

-- Cada métrica devuelve sujetos con:
--   subject      identifica el sujeto (presupuesto, categoría…)
--   period_key   periodo al que pertenece el resultado (para no repetir)
--   value        el número que se compara
--   limit_value  contra qué se compara (null = no aplica, se ignora)
--   recipient    a quién va (null = todo el hogar)
--   ctx          {vars, data, title, body, severity, impact, dedupe}
-- p_viewer: null cuando evalúa el motor; el usuario cuando es una vista
-- previa (entonces se ocultan cosas privadas de otros).

-- ---------------------------------------------------------------------
-- budget_usage
-- ---------------------------------------------------------------------
create or replace function private.metric_budget_usage(p_rule public.financial_rules, p_on date, p_viewer uuid)
returns table (subject text, period_key text, value numeric, limit_value numeric, recipient uuid, ctx jsonb)
language plpgsql stable security definer set search_path = '' as $$
declare
  b public.budgets;
  v_state jsonb;
  v_ratio numeric;
  v_limit numeric;
  v_name text;
  v_period text;
  v_from text;
begin
  for b in
    select bu.* from public.budgets bu
     where bu.household_id = p_rule.household_id
       and (not p_rule.params ? 'budget_id' or bu.id = (p_rule.params ->> 'budget_id')::uuid)
       and (not p_rule.params ? 'category_id' or bu.category_id = (p_rule.params ->> 'category_id')::uuid)
       and (p_rule.user_id is null or bu.member_id is null or bu.member_id = p_rule.user_id)
  loop
    -- Lo privado de un presupuesto personal sólo cuenta para su dueño.
    v_state := private.budget_state(b, p_on,
      b.member_id is not null and (p_viewer is null or p_viewer = b.member_id));
    v_ratio := (v_state ->> 'ratio')::numeric;
    v_from := v_state ->> 'from';
    if p_rule.threshold is null then
      -- Umbrales propios del presupuesto: el más alto que se cruzó.
      select max(t) into v_limit from unnest(b.thresholds) t where v_ratio >= t;
    else
      v_limit := p_rule.threshold;
    end if;

    select c.name into v_name from public.categories c where c.id = b.category_id;
    v_period := case b.period when 'weekly' then 'esta semana' when 'yearly' then 'este año' else 'este mes' end;

    subject := b.id::text || case when p_rule.threshold is null then ':' || coalesce(v_limit::text, '') else '' end;
    period_key := v_from;
    value := v_ratio;
    limit_value := v_limit;
    recipient := coalesce(p_rule.user_id, b.member_id);
    ctx := jsonb_build_object(
      'vars', jsonb_build_object(
        'category', v_name,
        'spent', private.money((v_state ->> 'spent')::numeric, b.currency),
        'available', private.money((v_state ->> 'available')::numeric, b.currency),
        'remaining', private.money((v_state ->> 'remaining')::numeric, b.currency),
        'ratio_pct', floor(v_ratio * 100)::int,
        'limit_pct', private.pct(coalesce(v_limit, 0)),
        'period', v_period),
      'data', jsonb_build_object(
        'budget_id', b.id,
        'category_id', b.category_id,
        'threshold', v_limit,
        'ratio', v_ratio,
        'spent', (v_state ->> 'spent')::numeric,
        'available', (v_state ->> 'available')::numeric,
        'currency', b.currency,
        'from', v_from,
        'to', v_state ->> 'to'),
      'title', case when v_ratio > 1 then 'Te pasaste del presupuesto de ' || v_name
                    when v_limit >= 1 then 'Llegaste al tope de ' || v_name
                    else 'Llevas el ' || floor(v_ratio * 100)::int || ' % de ' || v_name end,
      'body', 'Has gastado ' || private.money((v_state ->> 'spent')::numeric, b.currency)
              || ' de ' || private.money((v_state ->> 'available')::numeric, b.currency) || ' ' || v_period || '.',
      'severity', case when v_limit >= 1 then 'critical' when v_limit >= 0.9 then 'warning' else 'info' end,
      'impact', greatest((v_state ->> 'spent')::numeric - (v_state ->> 'available')::numeric, 0),
      -- Misma llave que la fase 9: migrar al motor no repite avisos ya enviados.
      'dedupe', case when p_rule.threshold is null and p_rule.template_key = 'budget_thresholds'
                     then 'budget:' || b.id || ':' || v_from || ':' || v_limit end);
    return next;
  end loop;
end;
$$;

-- ---------------------------------------------------------------------
-- category_spend_change: mes en curso hasta hoy vs el mismo número de
-- días del mes anterior. min_amount (moneda base, 1000 por defecto) evita
-- ruido por montos chicos.
-- ---------------------------------------------------------------------
create or replace function private.metric_category_spend_change(p_rule public.financial_rules, p_on date, p_viewer uuid)
returns table (subject text, period_key text, value numeric, limit_value numeric, recipient uuid, ctx jsonb)
language plpgsql stable security definer set search_path = '' as $$
declare
  v_from date := date_trunc('month', p_on)::date;
  v_prev_from date := (date_trunc('month', p_on) - interval '1 month')::date;
  v_prev_to date := least(v_prev_from + (p_on - v_from), v_from - 1);
  v_min numeric := coalesce((p_rule.params ->> 'min_amount')::numeric, 1000);
  v_currency public.currency_code;
  r record;
  v_change numeric;
begin
  select h.base_currency into v_currency from public.households h where h.id = p_rule.household_id;
  for r in
    select c.id, c.name, coalesce(cur.total, 0) as cur, coalesce(prev.total, 0) as prev
      from public.categories c
      left join private.rule_flows(p_rule, v_from, p_on) cur on cur.category_id = c.id and cur.direction = 'expense'
      left join private.rule_flows(p_rule, v_prev_from, v_prev_to) prev on prev.category_id = c.id and prev.direction = 'expense'
     where c.kind = 'expense' and c.parent_id is null
       and (c.household_id is null or c.household_id = p_rule.household_id)
       and (not p_rule.params ? 'category_id' or c.id = (p_rule.params ->> 'category_id')::uuid)
  loop
    continue when r.prev <= 0 or greatest(r.cur, r.prev) < v_min;
    v_change := round((r.cur - r.prev) / r.prev, 4);
    subject := r.id::text;
    period_key := v_from::text;
    value := v_change;
    limit_value := p_rule.threshold;
    recipient := p_rule.user_id;
    ctx := jsonb_build_object(
      'vars', jsonb_build_object(
        'category', r.name,
        'current', private.money(r.cur, v_currency),
        'previous', private.money(r.prev, v_currency),
        'difference', private.money(abs(r.cur - r.prev), v_currency),
        'change_pct', private.pct(abs(v_change)),
        'limit_pct', private.pct(abs(coalesce(p_rule.threshold, 0)))),
      'data', jsonb_build_object('category_id', r.id, 'current', r.cur, 'previous', r.prev,
                                 'change', v_change, 'currency', v_currency,
                                 'from', v_from, 'to', p_on, 'prev_from', v_prev_from, 'prev_to', v_prev_to),
      'title', 'Tu gasto en ' || r.name || case when v_change >= 0 then ' subió ' else ' bajó ' end
               || private.pct(abs(v_change)) || ' %',
      'body', 'Llevas ' || private.money(r.cur, v_currency) || ' este mes; a estas alturas del mes pasado ibas en '
              || private.money(r.prev, v_currency) || '.',
      'severity', 'info',
      'impact', r.cur - r.prev);
    return next;
  end loop;
end;
$$;

-- ---------------------------------------------------------------------
-- goal_progress: lo ahorrado contra lo que deberías llevar hoy, en línea
-- recta hasta target_date (o con monthly_contribution si no hay fecha).
-- Da un mes de gracia desde que se creó la meta.
-- ---------------------------------------------------------------------
create or replace function private.metric_goal_progress(p_rule public.financial_rules, p_on date, p_viewer uuid)
returns table (subject text, period_key text, value numeric, limit_value numeric, recipient uuid, ctx jsonb)
language plpgsql stable security definer set search_path = '' as $$
declare
  g public.goals;
  v_start date;
  v_expected numeric;
  v_months_left integer;
  v_needed numeric;
  v_ratio numeric;
begin
  for g in
    select go.* from public.goals go
     where go.household_id = p_rule.household_id
       and go.completed_at is null
       and go.current_amount < go.target_amount
       and (not p_rule.params ? 'goal_id' or go.id = (p_rule.params ->> 'goal_id')::uuid)
       and (go.visibility = 'household'
            or (p_rule.user_id is null and p_viewer is null)           -- el motor avisa a su dueño
            or go.owner_id = coalesce(p_rule.user_id, p_viewer))
  loop
    v_start := g.created_at::date;
    continue when p_on - v_start < 30;
    if g.target_date is not null and g.target_date > v_start then
      v_expected := round(g.target_amount * least(1, (p_on - v_start)::numeric / (g.target_date - v_start)), 2);
      v_months_left := greatest(1, ceil((g.target_date - p_on) / 30.44)::int);
      v_needed := round(greatest(g.target_amount - g.current_amount, 0) / v_months_left, 2);
    elsif coalesce(g.monthly_contribution, 0) > 0 then
      v_expected := least(g.target_amount, round(g.monthly_contribution * floor((p_on - v_start) / 30.44), 2));
      v_needed := g.monthly_contribution;
    else
      continue;
    end if;
    continue when v_expected <= 0;
    v_ratio := round(g.current_amount / v_expected, 4);

    subject := g.id::text;
    period_key := date_trunc('month', p_on)::date::text;
    value := v_ratio;
    limit_value := p_rule.threshold;
    recipient := case when g.visibility = 'private' then g.owner_id else p_rule.user_id end;
    ctx := jsonb_build_object(
      'vars', jsonb_build_object(
        'goal', g.name,
        'current', private.money(g.current_amount, g.currency),
        'expected', private.money(v_expected, g.currency),
        'target', private.money(g.target_amount, g.currency),
        'missing', private.money(greatest(v_expected - g.current_amount, 0), g.currency),
        'monthly_needed', private.money(v_needed, g.currency),
        'progress_pct', private.pct(v_ratio)),
      'data', jsonb_build_object('goal_id', g.id, 'current', g.current_amount, 'expected', v_expected,
                                 'target', g.target_amount, 'monthly_needed', v_needed, 'currency', g.currency,
                                 'target_date', g.target_date),
      'title', 'Tu meta ' || g.name || case when v_ratio < 1 then ' va atrasada' else ' va al día' end,
      'body', 'Llevas ' || private.money(g.current_amount, g.currency) || ' de '
              || private.money(g.target_amount, g.currency) || '; a estas alturas deberías ir en '
              || private.money(v_expected, g.currency) || '.'
              || case when v_ratio < 1 then ' Ahorrar ' || private.money(v_needed, g.currency)
                                            || ' al mes te pone al día.' else '' end,
      'severity', 'info',
      'impact', greatest(v_expected - g.current_amount, 0));
    return next;
  end loop;
end;
$$;

-- ---------------------------------------------------------------------
-- account_balance: saldo en la moneda de la cuenta. Sin umbral en la
-- regla se usa accounts.low_balance_threshold. Tarjetas y préstamos no
-- aplican (su saldo es deuda).
-- ---------------------------------------------------------------------
create or replace function private.metric_account_balance(p_rule public.financial_rules, p_on date, p_viewer uuid)
returns table (subject text, period_key text, value numeric, limit_value numeric, recipient uuid, ctx jsonb)
language plpgsql stable security definer set search_path = '' as $$
declare
  a public.accounts;
  v_limit numeric;
begin
  for a in
    select ac.* from public.accounts ac
     where ac.household_id = p_rule.household_id
       and ac.is_active
       and ac.type not in ('credit_card', 'loan')
       and (not p_rule.params ? 'account_id' or ac.id = (p_rule.params ->> 'account_id')::uuid)
       and (ac.visibility = 'household'
            or (p_rule.user_id is null and p_viewer is null)           -- el motor avisa a su dueño
            or ac.owner_id = coalesce(p_rule.user_id, p_viewer))
  loop
    v_limit := coalesce(p_rule.threshold, a.low_balance_threshold);
    subject := a.id::text;
    period_key := date_trunc('month', p_on)::date::text;
    value := a.current_balance;
    limit_value := v_limit;
    recipient := case when a.visibility = 'private' then a.owner_id else p_rule.user_id end;
    ctx := jsonb_build_object(
      'vars', jsonb_build_object(
        'account', a.name,
        'balance', private.money(a.current_balance, a.currency),
        'limit', private.money(coalesce(v_limit, 0), a.currency)),
      'data', jsonb_build_object('account_id', a.id, 'balance', a.current_balance, 'limit', v_limit,
                                 'currency', a.currency),
      'title', 'Saldo bajo en ' || a.name,
      'body', 'Te quedan ' || private.money(a.current_balance, a.currency) || '; tu mínimo es '
              || private.money(coalesce(v_limit, 0), a.currency) || '.',
      'severity', 'warning',
      'impact', greatest(coalesce(v_limit, 0) - a.current_balance, 0));
    return next;
  end loop;
end;
$$;

-- ---------------------------------------------------------------------
-- savings_rate: del último mes cerrado.
-- ---------------------------------------------------------------------
create or replace function private.metric_savings_rate(p_rule public.financial_rules, p_on date, p_viewer uuid)
returns table (subject text, period_key text, value numeric, limit_value numeric, recipient uuid, ctx jsonb)
language plpgsql stable security definer set search_path = '' as $$
declare
  v_from date := (date_trunc('month', p_on) - interval '1 month')::date;
  v_to date := (date_trunc('month', p_on) - interval '1 day')::date;
  v_currency public.currency_code;
  v_income numeric;
  v_expense numeric;
  v_rate numeric;
begin
  select h.base_currency into v_currency from public.households h where h.id = p_rule.household_id;
  select coalesce(sum(f.total) filter (where f.direction = 'income'), 0),
         coalesce(sum(f.total) filter (where f.direction = 'expense'), 0)
    into v_income, v_expense
    from private.rule_flows(p_rule, v_from, v_to) f;
  if v_income <= 0 then
    return;
  end if;
  v_rate := round((v_income - v_expense) / v_income, 4);

  subject := 'household';
  period_key := v_from::text;
  value := v_rate;
  limit_value := p_rule.threshold;
  recipient := p_rule.user_id;
  ctx := jsonb_build_object(
    'vars', jsonb_build_object(
      'month', private.month_name(v_from),
      'income', private.money(v_income, v_currency),
      'expense', private.money(v_expense, v_currency),
      'saved', private.money(v_income - v_expense, v_currency),
      'rate_pct', private.pct(v_rate),
      'limit_pct', private.pct(coalesce(p_rule.threshold, 0))),
    'data', jsonb_build_object('income', v_income, 'expense', v_expense, 'rate', v_rate,
                               'currency', v_currency, 'from', v_from, 'to', v_to),
    'title', 'En ' || private.month_name(v_from) || ' ahorraste el ' || private.pct(v_rate) || ' % de tus ingresos',
    'body', 'Entraron ' || private.money(v_income, v_currency) || ' y salieron ' || private.money(v_expense, v_currency)
            || '. Apartar al menos el ' || private.pct(coalesce(p_rule.threshold, 0.1))
            || ' % apenas llega el ingreso ayuda a lograrlo.',
    'severity', 'info',
    'impact', greatest(round(v_income * coalesce(p_rule.threshold, 0.1), 2) - (v_income - v_expense), 0));
  return next;
end;
$$;

create or replace function private.rule_subjects(p_rule public.financial_rules, p_on date, p_viewer uuid)
returns table (subject text, period_key text, value numeric, limit_value numeric, recipient uuid, ctx jsonb)
language plpgsql stable security definer set search_path = '' as $$
begin
  case p_rule.metric
    when 'budget_usage' then return query select * from private.metric_budget_usage(p_rule, p_on, p_viewer);
    when 'category_spend_change' then return query select * from private.metric_category_spend_change(p_rule, p_on, p_viewer);
    when 'goal_progress' then return query select * from private.metric_goal_progress(p_rule, p_on, p_viewer);
    when 'account_balance' then return query select * from private.metric_account_balance(p_rule, p_on, p_viewer);
    when 'savings_rate' then return query select * from private.metric_savings_rate(p_rule, p_on, p_viewer);
  end case;
end;
$$;

-- Texto final de un resultado: plantilla de la regla o el de la métrica.
create or replace function private.rule_output(p_rule public.financial_rules, p_ctx jsonb, out title text, out body text, out severity public.alert_severity)
language sql immutable set search_path = '' as $$
  select coalesce(nullif(private.rule_render(p_rule.title_template, p_ctx -> 'vars'), ''), p_ctx ->> 'title', p_rule.name),
         coalesce(nullif(private.rule_render(p_rule.body_template, p_ctx -> 'vars'), ''), p_ctx ->> 'body', ''),
         coalesce(p_rule.severity, (p_ctx ->> 'severity')::public.alert_severity, 'info');
$$;

-- ---------------------------------------------------------------------
-- Evaluación
-- ---------------------------------------------------------------------
create or replace function private.evaluate_rule(p_rule public.financial_rules, p_on date default current_date)
returns integer language plpgsql security definer set search_path = '' as $$
declare
  s record;
  o record;
  v_data jsonb;
  v_key text;
  v_rows integer;
  v_total integer := 0;
begin
  if p_rule.household_id is null or not p_rule.enabled then
    return 0;
  end if;

  for s in select * from private.rule_subjects(p_rule, p_on, null) loop
    continue when s.limit_value is null or not private.rule_compare(s.value, p_rule.operator, s.limit_value);

    o := private.rule_output(p_rule, s.ctx);
    v_key := coalesce(s.ctx ->> 'dedupe', 'rule:' || p_rule.id || ':' || s.subject || ':' || s.period_key);
    v_data := coalesce(s.ctx -> 'data', '{}'::jsonb) || jsonb_build_object(
      'rule_id', p_rule.id, 'metric', p_rule.metric, 'value', s.value, 'limit', s.limit_value);

    if p_rule.action = 'alert' then
      insert into public.alerts (household_id, user_id, type, severity, title, body, data, dedupe_key)
      values (p_rule.household_id, s.recipient,
              (case p_rule.metric when 'budget_usage' then 'budget_threshold'
                                  when 'account_balance' then 'low_balance'
                                  when 'goal_progress' then 'goal_behind'
                                  when 'category_spend_change' then 'spending_spike'
                                  else 'custom_rule' end)::public.alert_type,
              o.severity, o.title, o.body, v_data, v_key)
      on conflict (household_id, dedupe_key) do nothing;
    else
      insert into public.insights (household_id, user_id, rule_id, period_month, kind, title, body,
                                   impact_amount, data, dedupe_key)
      values (p_rule.household_id, s.recipient, p_rule.id, date_trunc('month', p_on)::date, p_rule.action,
              o.title, o.body, round((s.ctx ->> 'impact')::numeric, 2),
              v_data || jsonb_build_object('severity', o.severity), v_key)
      on conflict (household_id, dedupe_key) do nothing;
    end if;
    get diagnostics v_rows = row_count;
    v_total := v_total + v_rows;
  end loop;
  return v_total;
end;
$$;

create or replace function private.evaluate_household_rules(p_household uuid, p_metrics text[] default null)
returns integer language plpgsql security definer set search_path = '' as $$
declare
  r public.financial_rules;
  v_total integer := 0;
begin
  for r in
    select * from public.financial_rules
     where household_id = p_household and enabled
       and (p_metrics is null or metric = any (p_metrics))
     order by created_at
  loop
    v_total := v_total + private.evaluate_rule(r);
  end loop;
  return v_total;
end;
$$;

create or replace function private.evaluate_all_rules()
returns integer language plpgsql security definer set search_path = '' as $$
declare
  h uuid;
  v_total integer := 0;
begin
  for h in select distinct household_id from public.financial_rules where enabled and household_id is not null loop
    v_total := v_total + private.evaluate_household_rules(h);
  end loop;
  return v_total;
end;
$$;

-- ---------------------------------------------------------------------
-- Disparadores. Los avisos fijos de la fase 9 se reemplazan por el motor.
-- ---------------------------------------------------------------------
drop trigger transactions_budget_alerts_ins on public.transactions;
drop trigger transactions_budget_alerts_upd on public.transactions;
drop trigger budgets_alert on public.budgets;
drop function private.tx_budget_alerts();
drop function private.budget_changed_alert();
drop function private.check_budget_alert(public.budgets);

-- Movimientos: por sentencia, una vez por hogar afectado. Sólo si tocan un
-- periodo que el motor mira (este año o el mes pasado); importar
-- movimientos viejos no despierta a nadie.
create or replace function private.tx_evaluate_rules()
returns trigger language plpgsql security definer set search_path = '' as $$
declare
  h uuid;
begin
  for h in
    select distinct n.household_id from new_rows n
     where n.posted_at >= least(date_trunc('year', current_date), date_trunc('month', current_date) - interval '1 month')::date
       and n.posted_at <= current_date
  loop
    perform private.evaluate_household_rules(h, array['budget_usage', 'category_spend_change', 'savings_rate']);
  end loop;
  return null;
end;
$$;

create trigger transactions_rules_ins after insert on public.transactions
  referencing new table as new_rows
  for each statement execute function private.tx_evaluate_rules();
create trigger transactions_rules_upd after update on public.transactions
  referencing new table as new_rows
  for each statement execute function private.tx_evaluate_rules();

-- Crear o bajar un presupuesto también puede dejarte ya pasado.
create or replace function private.budget_evaluate_rules()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  perform private.evaluate_household_rules(new.household_id, array['budget_usage']);
  return null;
end;
$$;
create trigger budgets_rules after insert or update of amount, thresholds, period, member_id, rollover
  on public.budgets for each row execute function private.budget_evaluate_rules();

-- Saldo o mínimo de una cuenta.
create or replace function private.account_evaluate_rules()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  perform private.evaluate_household_rules(new.household_id, array['account_balance']);
  return null;
end;
$$;
create trigger accounts_rules after update of current_balance, low_balance_threshold on public.accounts
  for each row
  when (new.current_balance is distinct from old.current_balance
        or new.low_balance_threshold is distinct from old.low_balance_threshold)
  execute function private.account_evaluate_rules();

-- Metas: crear, aportar o cambiar el objetivo.
create or replace function private.goal_evaluate_rules()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  perform private.evaluate_household_rules(new.household_id, array['goal_progress']);
  return null;
end;
$$;
create trigger goals_rules after insert or update of current_amount, target_amount, target_date, monthly_contribution
  on public.goals for each row execute function private.goal_evaluate_rules();

-- Una regla nueva o editada se evalúa de inmediato.
create or replace function private.rule_changed()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  perform private.evaluate_rule(new);
  return null;
end;
$$;
create trigger financial_rules_evaluate
  after insert or update of metric, params, operator, threshold, action, user_id, enabled
  on public.financial_rules for each row execute function private.rule_changed();

-- Cada hogar nuevo recibe una copia de las plantillas (y puede editarlas).
create or replace function private.household_seed_rules(p_household uuid)
returns void language sql security definer set search_path = '' as $$
  insert into public.financial_rules (household_id, template_key, name, description, metric, params, operator,
                                      threshold, action, severity, title_template, body_template, enabled, created_by)
  select p_household, t.template_key, t.name, t.description, t.metric, t.params, t.operator,
         t.threshold, t.action, t.severity, t.title_template, t.body_template, t.enabled, null
    from public.financial_rules t
   where t.household_id is null
  on conflict do nothing;
$$;

create or replace function private.household_rules_trigger()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  perform private.household_seed_rules(new.id);
  return null;
end;
$$;
create trigger households_seed_rules after insert on public.households
  for each row execute function private.household_rules_trigger();

-- ---------------------------------------------------------------------
-- Vista previa para la app: qué haría la regla hoy, sin guardar nada.
-- ---------------------------------------------------------------------
create or replace function public.preview_rule(p_rule uuid, p_on date default current_date)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare
  v_uid uuid := (select auth.uid());
  r public.financial_rules;
begin
  select * into r from public.financial_rules fr
   where fr.id = p_rule and fr.household_id is not null
     and private.is_member(fr.household_id)
     and (fr.user_id is null or fr.user_id = v_uid);
  if not found then
    raise exception 'rule not found' using errcode = 'P0002';
  end if;

  return coalesce((
    select jsonb_agg(jsonb_build_object(
             'subject', s.subject,
             'value', s.value,
             'limit', s.limit_value,
             'matched', s.limit_value is not null and private.rule_compare(s.value, r.operator, s.limit_value),
             'title', o.title,
             'body', o.body,
             'severity', o.severity,
             'data', s.ctx -> 'data')
           order by s.value desc)
      from private.rule_subjects(r, p_on, v_uid) s
      cross join lateral private.rule_output(r, s.ctx) o
     -- Lo que el motor mandaría sólo a otra persona no se muestra.
     where s.recipient is null or s.recipient = v_uid
  ), '[]'::jsonb);
end;
$$;

revoke execute on function public.preview_rule(uuid, date) from public, anon;
grant execute on function public.preview_rule(uuid, date) to authenticated, service_role;
revoke all on all functions in schema private from public, anon;

-- ---------------------------------------------------------------------
-- RLS
-- ---------------------------------------------------------------------
alter table public.financial_rules enable row level security;

-- Plantillas: cualquiera con sesión. Del hogar: miembros. Personales: su dueño.
create policy financial_rules_select on public.financial_rules for select to authenticated using (
  household_id is null
  or ((select private.is_member(household_id)) and (user_id is null or user_id = (select auth.uid())))
);
create policy financial_rules_insert on public.financial_rules for insert to authenticated with check (
  (select private.can_write(household_id)) and (user_id is null or user_id = (select auth.uid()))
);
create policy financial_rules_update on public.financial_rules for update to authenticated
  using ((select private.can_write(household_id)) and (user_id is null or user_id = (select auth.uid())))
  with check ((select private.can_write(household_id)) and (user_id is null or user_id = (select auth.uid())));
create policy financial_rules_delete on public.financial_rules for delete to authenticated using (
  (select private.can_write(household_id)) and (user_id is null or user_id = (select auth.uid()))
);

revoke all on public.financial_rules from anon, authenticated;
grant select, delete on public.financial_rules to authenticated;
grant insert (household_id, user_id, name, description, metric, params, operator, threshold, action, severity,
              title_template, body_template, enabled)
  on public.financial_rules to authenticated;
grant update (name, description, params, operator, threshold, action, severity, title_template, body_template, enabled)
  on public.financial_rules to authenticated;
grant all on public.financial_rules to service_role;

-- Insights: los del hogar o los míos; sólo se marcan como leídos.
drop policy insights_select on public.insights;
create policy insights_select on public.insights for select to authenticated using (
  (select private.is_member(household_id)) and (user_id is null or user_id = (select auth.uid()))
);
create policy insights_update on public.insights for update to authenticated
  using ((select private.is_member(household_id)) and (user_id is null or user_id = (select auth.uid())))
  with check ((select private.is_member(household_id)) and (user_id is null or user_id = (select auth.uid())));
grant update (read_at) on public.insights to authenticated;

-- ---------------------------------------------------------------------
-- Plantillas del sistema (incluye los ejemplos pedidos: presupuesto + 10 %,
-- meta atrasada y categoría que sube 30 %).
-- ---------------------------------------------------------------------
insert into public.financial_rules (household_id, template_key, name, description, metric, params, operator,
                                    threshold, action, severity, title_template, body_template, enabled, created_by)
values
  (null, 'budget_thresholds', 'Avisos de presupuesto',
   'Te avisa al llegar a los umbrales de cada presupuesto (80, 90 y 100 % por defecto).',
   'budget_usage', '{}', '>=', null, 'alert', null, null, null, true, null),
  (null, 'budget_overrun_10', 'Presupuesto rebasado más de 10 %',
   'Aviso crítico cuando el gasto supera el presupuesto en más de 10 %. Apagada por defecto: el aviso del 100 % ya te avisa.',
   'budget_usage', '{}', '>', 1.10, 'alert', 'critical',
   'Vas {ratio_pct} % del presupuesto de {category}',
   'Llevas {spent} de {available} {period}. Revisa qué gastos puedes mover al siguiente periodo.', false, null),
  (null, 'goal_behind', 'Meta de ahorro atrasada',
   'Recomendación cuando lo ahorrado va por debajo del 90 % de lo que deberías llevar.',
   'goal_progress', '{}', '<', 0.90, 'recommendation', null, null, null, true, null),
  (null, 'category_spike', 'Gasto que se dispara',
   'Insight cuando una categoría sube 30 % o más contra el mismo tramo del mes pasado.',
   'category_spend_change', '{"min_amount": 1000}', '>=', 0.30, 'insight', null, null, null, true, null),
  (null, 'low_balance', 'Saldo bajo',
   'Aviso cuando una cuenta baja de su saldo mínimo (el que pongas en la cuenta).',
   'account_balance', '{}', '<', null, 'alert', 'warning', null, null, true, null),
  (null, 'savings_rate_low', 'Ahorro del mes bajo',
   'Recomendación al cerrar un mes en el que ahorraste menos del 10 % de tus ingresos.',
   'savings_rate', '{}', '<', 0.10, 'recommendation', null, null, null, true, null);

-- Hogares que ya existen.
select private.household_seed_rules(h.id) from public.households h;

-- ---------------------------------------------------------------------
-- Evaluación diaria, 13:00 UTC (07:00 CDMX). Sin Edge Function: es SQL.
-- Se omite donde no existe pg_cron (p. ej. Postgres de pruebas).
-- ---------------------------------------------------------------------
do $$
begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.schedule('evaluate-rules', '0 13 * * *', 'select private.evaluate_all_rules()');
  end if;
end $$;
