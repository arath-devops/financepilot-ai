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
| `alert_type` | budget_threshold, duplicate_charge, suspicious_charge, subscription_upcoming, subscription_price_increase, debt_payment_due, negative_forecast, goal_behind, score_drop, low_balance, import_finished |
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
| `transactions` | Movimientos | Triggers: FX, saldo, transferencia espejo, auto-categoría, aprendizaje, auditoría, alertas de presupuesto |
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

### Calculado por el servidor (solo service role escribe)
| Tabla | Para qué | Fase |
|---|---|---|
| `alerts` | Avisos; `dedupe_key` único por hogar; `user_id` nulo = todo el hogar | 9 |
| `forecasts` | Proyección de saldo por escenario | 12 |
| `financial_scores` | Score financiero | 12 |
| `insights` | Hallazgos mensuales | 12 |
| `reports` | Reportes generados | 14 |
| `ai_usage` | Tokens, costo y resultado de cada llamada a IA | 7 |
| `audit_log`, `activity_log` | Auditoría y actividad | 15 |
| `chat_conversations`, `chat_messages` | Copiloto, privado por persona | 13 |

## Vistas

| Vista | Para qué |
|---|---|
| `v_account_balances` | Saldo por cuenta, en moneda base y como patrimonio |
| `v_transactions` | Lista de movimientos con cuenta y categoría |
| `v_latest_fx_rates` | Último tipo de cambio por par |

## Seguridad (RLS)

- Miembro del hogar lee; `owner`, `admin` y `member` escriben; `viewer` solo lee.
- Cuentas `private` y sus movimientos: solo el dueño.
- Deudas, metas e inversiones: privadas u hogar según `visibility`.
- Alertas: las del hogar o las mías; solo se puede actualizar `read_at`.
- Presupuesto del hogar: cuenta solo cuentas compartidas. Presupuesto personal: también las privadas
  de esa persona, pero solo ella ve esas cifras y sus avisos.

## Alertas de presupuesto (fase 9)

- Trigger por sentencia en `transactions` (insert y update) y por fila en `budgets`.
- Solo el periodo en curso. Se crea un aviso por el umbral más alto cruzado;
  `dedupe_key = budget:<id>:<inicio_periodo>:<umbral>` evita repetidos.
- `dispatch-alerts` envía por push las que tienen `pushed_at` nulo (últimas 24 h).

## Storage

Bucket privado `statements` (20 MB, PDF/CSV/Excel/imagen). Ruta `<household_id>/<archivo>`; las
políticas permiten leer y escribir solo a miembros de ese hogar.
