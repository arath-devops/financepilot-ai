# FinancePilot AI · API del servidor

Todo lo que la app (o pg_cron) puede llamar. Las tablas con RLS se leen directo con el cliente de
Supabase; ver [DATABASE.md](DATABASE.md).

## Funciones RPC (`supabase.rpc`)

Todas exigen sesión (`authenticated`) salvo que se indique.

| Función | Devuelve | Para qué |
|---|---|---|
| `create_household_invitation(p_household_id, p_email, p_role='member', p_relationship='other')` | token | Invitar a alguien al hogar (admin o dueño) |
| `accept_household_invitation(p_token)` | hogar | Aceptar invitación |
| `create_transfer(p_from, p_to, p_amount, p_posted_at, p_description, p_to_amount=null)` | `transfer_group` | Transferencia entre cuentas, también entre monedas |
| `import_transactions(p_job, p_rows jsonb)` | resumen | Guardar filas revisadas de un import; deduplica con `import_dedupe_hash` |
| `apply_ai_categories(p_household, p_items jsonb)` | `{categorized, review}` | Aplicar categorías de la IA (≥ 0.6 se aplica, si no queda por revisar) |
| `categorization_stats(p_household)` | jsonb | Cómo se categorizó cada movimiento |
| `dashboard(p_household, p_from, p_to, p_member=null, p_currency=null)` | jsonb | KPIs y series del inicio (periodo ≤ 731 días) |
| `budget_status(p_household, p_on=current_date)` | jsonb[] | Presupuestos con gasto, restante, ritmo y estado |
| `preview_rule(p_rule, p_on=current_date)` | jsonb[] | Qué haría una regla hoy, sin guardar nada |
| `debt_plan(p_household, p_strategy='avalanche', p_extra=0)` | jsonb | Plan de pago de deudas (`avalanche` o `snowball`) |
| `refresh_financial_health(p_household)` | void | Recalcula hoy la proyección y el score del hogar (cualquier miembro) |
| `fx_rate(p_from, p_to, p_date)` | numeric | Tipo de cambio vigente a una fecha |
| `admin_stats()` | jsonb | Métricas globales (solo `app_role = admin`); ver abajo |

Errores comunes: `P0002` hogar no visible, `23514` validación (`check_violation`), `42501` sin
permiso, `23505` duplicado.

### `dashboard` (resumen de la respuesta)

`{currency, from, to, prev_from, prev_to, kpis{balance, income, expense, savings, savings_rate,
cash_flow, net_worth, debts, investments, prev_income, prev_expense}, monthly[12], net_worth[12],
by_category[], category_compare[≤6], daily[], yearly[12]}`

### `budget_status` (cada elemento)

`{id, category_id, slug, name, icon, color, member_id, period, amount, currency, thresholds,
rollover, from, to, spent, carried, available, remaining, ratio, projected, days_left,
status: ok|warning|over}`. Ordenados del más agotado al menos.

### `preview_rule` (cada elemento)

`{subject, value, limit, matched, title, body, severity, data}`. Solo muestra lo que quien llama
puede ver (no incluye cuentas, metas ni gasto privado de otros).

### Reglas (tabla `financial_rules`)

Se crean, editan, encienden o apagan directo con el cliente (RLS). Al guardarse se evalúan al momento.
Columnas editables: `name, description, params, operator, threshold, action, severity,
title_template, body_template, enabled`. Detalle de métricas en [DATABASE.md](DATABASE.md).
La app (`features/rules`) edita `name, operator, threshold, action, enabled` y no cambia la métrica
de una regla guardada. Muestra el umbral en % para las métricas de razón (0.3 = 30 %).

### Suscripciones (tabla `subscriptions`)

Las crea el servidor al detectar cargos recurrentes. La app las lee directo (RLS) ordenadas por
`annual_cost` y solo cambia `status` (`active`, `paused`, `cancelled`, `ignored`). Una `ignored` ya
no se actualiza. Detalle en [DATABASE.md](DATABASE.md).

### `debt_plan`

`{strategy, currency, extra, months, total_interest, debts[{id, name, priority, annual_rate, payment,
recommended_payment, interest, months, payoff_date}]}`. Cifras en la moneda base del hogar. `months`
nulo = con esos pagos alguna deuda no se termina (tope 600 meses). Solo usa las deudas que quien llama
puede ver.

### Deudas y metas (tablas `debts`, `goals`, `goal_contributions`; vista `v_goals`)

La app crea, edita y borra deudas y metas directo (RLS) y aporta o retira con una fila en
`goal_contributions` (monto negativo = retiro). Lee las metas de `v_goals`, que ya trae `progress`,
`remaining`, `monthly_needed` y `estimated_date`.

### Reportes

Sin endpoint propio: la app llama `dashboard` del mes y lee `v_transactions` (RLS), así que el reporte
solo trae lo que quien lo pide puede ver. Detalle en [ARCHITECTURE.md](ARCHITECTURE.md).

### Admin

`admin_stats()` devuelve conteos sin datos personales: `users`, `new_users_last_30d`,
`active_users_last_7d`, `households`, `accounts`, `transactions`, `imports_last_7d`,
`imports_failed_last_7d`, `storage_bytes` (suma de `storage.objects`), `ai_cost_usd_last_30d`,
`ai_calls_last_30d`, `ai_failed_last_30d` y `ai_by_feature` (`{feature: {calls, cost_usd}}`).
Actividad y auditoría se leen directo de `activity_log` y `audit_log` (RLS: solo admin).

### Proyección y score (tablas `forecasts`, `financial_scores`)

La app llama `refresh_financial_health` al abrir Más → Proyección y score y luego lee las tablas (RLS):
`forecasts` (9 filas: 3 horizontes × 3 escenarios; `series` = `[{date, balance}]` mensual) y los
últimos 30 `financial_scores` con `user_id` nulo. Detalle del cálculo en [DATABASE.md](DATABASE.md).

## Edge Functions (`/functions/v1/<nombre>`)

| Función | Quién la llama | Auth | Entrada → salida | Secretos |
|---|---|---|---|---|
| `health` | Monitoreo (sin JWT; la consulta `uptime.yml`) | ninguna | GET → `{status}` | — |
| `fx-sync` | pg_cron (L-V 12:30 y 19:00 UTC) | header `x-fx-sync-secret` | POST → `{status, source, rows}` | `FX_SYNC_SECRET`, `BANXICO_TOKEN` (opcional) |
| `ocr-statement` | App | JWT del usuario | `{storage_path}` → `{rows: string[][], pages}` | `AZURE_DI_ENDPOINT`, `AZURE_DI_KEY` |
| `categorize` | App (al terminar cada importación y desde Categorización) | JWT del usuario | `{household_id}` → `{processed, categorized, review, more}` (lotes de 50) | `OPENAI_API_KEY`, `OPENAI_MODEL` (opcional) |
| `copilot` | App | JWT del usuario | `{household_id, message, conversation_id?}` → `{conversation_id, answer}` | `OPENAI_API_KEY`, `OPENAI_MODEL` (opcional) |
| `dispatch-alerts` | pg_cron (cada 5 min) | header `x-dispatch-secret` | POST → `{alerts, sent, deferred, failed}` | `DISPATCH_ALERTS_SECRET`, `FCM_SERVICE_ACCOUNT` |

- Sin su servicio configurado, `ocr-statement`, `categorize`, `copilot` y `dispatch-alerts` responden **503**
  (`ocr_not_configured`, `ai_not_configured`, `push_not_configured`) y la app lo explica.
- Las funciones con JWT usan el cliente del usuario: la RLS decide qué ven.
- `copilot`: pregunta de 1 a 2000 caracteres. Arma con la sesión del usuario (RLS) un resumen del
  hogar (`dashboard` del mes, `budget_status`, suscripciones activas, deudas, metas, último score y
  proyección probable) y lo manda con los últimos 10 mensajes, enmascarados. Guarda pregunta y
  respuesta en `chat_messages` (crea la conversación si no viene) y registra el uso en `ai_usage`.
  `404 conversation_not_found` si la conversación no es de quien llama; `502 ai_failed` sin guardar.
- pg_cron toma `project_url` y los secretos de Vault (ver README).

## Tareas programadas

| Job | Horario | Llama a |
|---|---|---|
| `fx-sync` | `30 12,19 * * 1-5` | `fx-sync` |
| `dispatch-alerts` | `*/5 * * * *` | `dispatch-alerts` |
| `evaluate-rules` | `0 13 * * *` | SQL `private.evaluate_all_rules()` |
| `subscription-reminders` | `5 13 * * *` | SQL `private.subscription_reminders()` |
| `debt-reminders` | `10 13 * * *` | SQL `private.debt_reminders()` |
| `financial-health` | `15 13 * * *` | SQL `private.refresh_all_financial_health()` |
