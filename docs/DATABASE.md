# FinancePilot AI · Base de datos

Postgres 16 en Supabase. Fuente de verdad: `supabase/migrations/` (en orden por fecha). Pruebas:
`supabase/tests/database/NN_*.test.sql`. Este documento resume; ante dudas, manda la migración.

## Convenciones

- Todo vive en `public` (expuesto) o `private` (ayudantes, no expuesto).
- Montos siempre positivos; el signo lo da `direction` (`income`, `expense`, `transfer`).
- Cada movimiento guarda `amount` (moneda de la cuenta) y `amount_base` (moneda base del hogar,
  convertida con `fx_rate` al día del movimiento).
- `updated_at` lo mantiene `private.set_updated_at()`.
- Funciones: `set search_path = ''`; vistas y funciones nuevas revocan `public` y `anon` antes de
  dar permisos a `authenticated`.

## Enums

| Tipo | Valores |
|---|---|
| `currency_code` | MXN, USD, EUR |
| `household_role` | owner, admin, member, viewer |
| `visibility` | private, household |
| `account_type` | debit, savings, credit_card, loan, investment, cash, wallet |
| `tx_direction` | income, expense, transfer |
| `category_source` | ai, rule, keyword, user, import |
| `import_status` | queued, processing, needs_review, completed, failed |
| `alert_type` | budget_threshold, duplicate_charge, suspicious_charge, subscription_upcoming, subscription_price_increase, debt_payment_due, negative_forecast, goal_behind, score_drop, low_balance, import_finished, spending_spike, custom_rule |
| `alert_severity` | info, warning, critical |
| `notification_channel` | in_app, push, email |

Además: `app_role`, `member_relationship`, `import_file_type`, `frequency`, `subscription_status`,
`debt_type`, `goal_type`, `investment_type`, `forecast_scenario`, `report_format`.

## Tablas

### Identidad y hogar
| Tabla | Para qué | Notas |
|---|---|---|
| `profiles` | Datos de la persona (nombre, idioma, zona horaria, moneda) | Se crea al registrarse (`on_auth_user_created`) |
| `households` | Hogar y su moneda base | Cambiar la moneda base recalcula `amount_base` |
| `household_members` | Quién pertenece y con qué rol | |
| `household_invitations` | Invitaciones por token | |
| `consents` | Aceptación de términos y privacidad | Inmutable |
| `user_devices` | Tokens FCM por dispositivo | Cada quien los suyos |
| `notification_preferences` | Canal activo y horas de silencio por tipo de alerta | Sin fila = activo |

### Dinero
| Tabla | Para qué | Notas |
|---|---|---|
| `institutions` | Catálogo de bancos | |
| `accounts` | Cuentas | `visibility`, `low_balance_threshold`, solo `last4` |
| `transactions` | Movimientos | Triggers: FX, saldo, transferencia espejo, auto-categoría, aprendizaje, auditoría, motor de reglas |
| `fx_rates` | Tipos de cambio diarios | Escribe `fx-sync` |
| `import_jobs` | Cada archivo importado | Archivo en bucket `statements` |

### Categorización
| Tabla | Para qué |
|---|---|
| `categories` | Categorías del sistema (`household_id` nulo) y del hogar; `parent_id` para subcategorías |
| `category_keywords` | Diccionario de comercios MX → categoría (gana el patrón más largo) |
| `categorization_rules` | Lo que el hogar enseñó (comercio → categoría) |
| `merchants` | Comercios normalizados |

Orden al insertar un movimiento sin categoría: regla aprendida (confianza 1) → palabra clave (0.85)
→ queda pendiente para la IA.

### Planeación
| Tabla | Para qué | Fase |
|---|---|---|
| `budgets` | Tope por categoría, persona opcional, `period` weekly/monthly/yearly, `thresholds`, `rollover` | 9 |
| `subscriptions` | Cargos recurrentes | 10 |
| `debts` | Deudas | 11 |
| `goals`, `goal_contributions` | Metas y aportaciones | 11 |
| `investments` | Inversiones | 11 |
| `financial_rules` | Reglas *condición → acción* del motor; `household_id` nulo = plantilla del sistema | 9b |

### Calculado por el servidor (solo service role escribe)
| Tabla | Para qué | Fase |
|---|---|---|
| `alerts` | Avisos; `dedupe_key` único por hogar; `user_id` nulo = todo el hogar | 9 |
| `forecasts` | Proyección de saldo por horizonte y escenario, con `history_months`, `monthly_income`, `monthly_expense` | 12 |
| `financial_scores` | Score financiero | 12 |
| `insights` | Recomendaciones e insights (`kind`), con `user_id`, `rule_id`, `dedupe_key` y `read_at` | 9b / 12 |
| `reports` | Reportes generados en el servidor (sin uso aún: la fase 14 arma los reportes en la app) | 14 |
| `ai_usage` | Tokens, costo y resultado de cada llamada a IA | 7 |
| `audit_log`, `activity_log` | Auditoría y actividad; solo el admin las lee (panel de la fase 15) | 15 |
| `chat_conversations`, `chat_messages` | Copiloto, privado por persona | 13 |

## Vistas

| Vista | Para qué |
|---|---|
| `v_account_balances` | Saldo por cuenta, en moneda base y como patrimonio |
| `v_transactions` | Lista de movimientos con cuenta y categoría |
| `v_latest_fx_rates` | Último tipo de cambio por par |
| `v_goals` | Metas con `progress`, `remaining`, `monthly_needed` y `estimated_date` |

## Seguridad (RLS)

- Miembro del hogar lee; `owner`, `admin` y `member` escriben; `viewer` solo lee.
- Cuentas `private` y sus movimientos: solo el dueño.
- Deudas, metas e inversiones: privadas u hogar según `visibility`.
- Alertas e insights: los del hogar o los míos; solo se puede actualizar `read_at`.
- Reglas: plantillas visibles para todos; las del hogar las ven los miembros y las editan quienes
  escriben; las personales (`user_id`) solo su dueño.
- Presupuesto del hogar: cuenta solo cuentas compartidas. Presupuesto personal: también las privadas
  de esa persona, pero solo ella ve esas cifras y sus avisos.

## Motor de reglas (fase 9b)

Regla = *si `metric` `operator` `threshold` → `action`*. Vive en `financial_rules`.

| Métrica | Valor que compara | Sujeto | Parámetros (`params`) |
|---|---|---|---|
| `budget_usage` | gastado / disponible del periodo (1.0 = 100 %) | presupuesto | `budget_id`, `category_id` |
| `category_spend_change` | cambio del mes en curso vs el mismo tramo del mes anterior (0.30 = +30 %) | categoría de primer nivel | `category_id`, `min_amount` (1000) |
| `goal_progress` | ahorrado / lo que deberías llevar hoy | meta | `goal_id` |
| `account_balance` | saldo en la moneda de la cuenta (sin tarjetas ni préstamos) | cuenta | `account_id` |
| `savings_rate` | (ingresos − gastos) / ingresos del mes cerrado | hogar | — |

- **Acciones:** `alert` → `alerts` (con push); `recommendation` e `insight` → `insights`.
- **Umbral nulo:** en `budget_usage` (`>=`) usa los `thresholds` de cada presupuesto; en
  `account_balance` (`<`) usa `accounts.low_balance_threshold`.
- **Textos:** `title_template` / `body_template` con `{variables}` de la métrica (p. ej. `{category}`,
  `{spent}`, `{change_pct}`, `{goal}`, `{monthly_needed}`, `{balance}`, `{rate_pct}`, `{month}`). Sin
  plantilla, cada métrica trae su texto.
- **Alcance:** regla del hogar = solo cuentas compartidas; lo privado (presupuesto personal, cuenta o
  meta privada) le llega solo a su dueño. Regla personal = también las cuentas privadas de esa persona.
- **Sin repetidos:** `dedupe_key = rule:<regla>:<sujeto>:<periodo>`. La regla `budget_thresholds`
  conserva la llave de la fase 9 (`budget:<id>:<inicio_periodo>:<umbral>`).
- **Cuándo corre:** trigger por sentencia en `transactions` (solo si tocan este año o el mes pasado),
  por fila en `budgets`, `goals`, `accounts` (saldo o mínimo) y al crear o editar una regla; además,
  diario a las 13:00 UTC (`evaluate-rules`, pg_cron).
- **Plantillas:** cada hogar nuevo recibe una copia (`template_key`): `budget_thresholds` (80/90/100 %,
  antes fijo), `budget_overrun_10` (apagada), `goal_behind`, `category_spike`, `low_balance`,
  `savings_rate_low`.
- `dispatch-alerts` envía por push las alertas que tienen `pushed_at` nulo (últimas 24 h).

## Suscripciones, duplicados y sospechosos (fase 10)

Todo por triggers en `transactions`, solo para gastos que no son transferencia:

- **Duplicado** (antes de insertar): mismo monto, comercio y cuenta en ±3 días → `duplicate_of`.
  Dos filas iguales del mismo `import_job` no cuentan (dos cafés iguales son normales).
- **Sospechoso** (antes de insertar): más de 3× el promedio de los últimos cargos (≥ 3, máx. 12, un
  año) de ese comercio en esa cuenta → `suspicious_score = 0.7`, `suspicious_reason = 'amount_outlier'`.
- Ambos dejan una alerta (`duplicate_charge`, `suspicious_charge`; llave `dup:<tx>` / `sus:<tx>`) si el
  movimiento es de los últimos 60 días. En cuenta privada le llega solo a su dueño.
- **Suscripción** (después de insertar, una vez por hogar): 3+ cargos del mismo comercio y moneda en
  400 días, en cuentas compartidas, sin duplicados, con todos los intervalos en el rango de una
  frecuencia (semanal 5–9 días, quincenal 12–17, mensual 26–35, trimestral 80–100, anual 350–380) y
  montos que no varían más de 50 %. Se guarda o actualiza en `subscriptions` (monto y fechas del
  último cargo, `next_charge_date`). Si el último cargo subió más de 5 % → alerta
  `subscription_price_increase` (`sub_price:<sub>:<fecha>`).
- **Próximo cargo:** diario (`subscription-reminders`), alerta `subscription_upcoming` cuando faltan
  3 días o menos (`sub_next:<sub>:<fecha>`).
- `transactions.subscription_id` aún no se llena.

## Deudas y metas (fase 11)

- `debts.paid_off_at` y `goals.completed_at` se llenan solos (saldo 0 / meta alcanzada) y se borran
  si se vuelve atrás. `goals.current_amount` es la suma de `goal_contributions`.
- **Plan de pago** (`debt_plan`): cada mes suma el interés (`annual_rate / 12`), paga el mayor entre
  `minimum_payment` y `planned_payment`, y el extra más lo que liberan las deudas ya pagadas va a la
  prioritaria: avalancha = tasa más alta, bola de nieve = saldo más chico. Todo en moneda base; una
  deuda sin tipo de cambio queda fuera.
- **Metas** (`v_goals`): `monthly_needed` = lo que falta / meses hasta `target_date`. `estimated_date`
  usa `monthly_contribution` o, si no hay, lo aportado en los últimos 90 días entre 3.
- **Aviso de pago:** diario (`debt-reminders`), alerta `debt_payment_due` cuando el `due_day` cae en
  3 días o menos (`debt_due:<deuda>:<fecha>`). Deuda privada: solo a su dueño.
- `investments` sigue sin lógica ni pantalla.

## Proyección y score (fase 12)

Los calcula `private.refresh_financial_health(hogar)`: diario 13:15 UTC (`financial-health`) y cada vez
que la app abre la pantalla (`refresh_financial_health`). Solo usa lo compartido del hogar (cuentas,
deudas, metas y presupuestos `household`); lo privado nunca entra.

- **Historial:** ingreso y gasto (moneda base, sin transferencias) de los últimos 6 meses cerrados con
  movimientos. Menos de 3 meses = pocos datos (`history_months`).
- **Proyección** (`forecasts`, 90/180/365 días): parte del saldo disponible (débito, ahorro, efectivo,
  monederos) y suma cada mes ingreso − gasto. Probable = medianas; conservador = ingreso p20 y gasto
  p80; optimista = ingreso p80 y gasto p20. Serie con un punto por mes. `negative_on` = día en que el
  saldo cruza cero dentro del horizonte. Si el probable cruza en 30 días o menos → alerta
  `negative_forecast` (`neg_forecast:<AAAA-MM>`, una por mes).
- **Score** (`financial_scores`, uno por día, `user_id` nulo = hogar). Cada componente vale de 0 a su
  peso; uno sin datos no cuenta y su peso se reparte entre los demás:

| Componente (`components`) | Peso | Puntos completos cuando |
|---|---|---|
| `savings_rate` | 20 | (ingreso − gasto) / ingreso ≥ 20 % |
| `emergency_fund` | 15 | saldo disponible ≥ 6 meses de gasto |
| `debt_load` | 15 | pagos de deuda / ingreso ≤ 30 % (0 puntos en 60 %) |
| `credit_use` | 10 | saldo / límite de tarjetas ≤ 30 % (0 en 100 %) |
| `budget_adherence` | 15 | todos los presupuestos del hogar cerraron el mes pasado en su límite |
| `income_stability` | 10 | variación del ingreso mensual 0 (0 puntos con coeficiente ≥ 0.5; requiere 3 meses) |
| `goals` | 15 | metas compartidas al 100 % (promedio del avance) |

Cada componente guarda `{weight, value, score, points}`. Si baja 5 puntos o más respecto al último
score → alerta `score_drop` (`score_drop:<fecha>`).

## Storage

Bucket privado `statements` (20 MB, PDF/CSV/Excel/imagen). Ruta `<household_id>/<archivo>`; las
políticas permiten leer y escribir solo a miembros de ese hogar.
