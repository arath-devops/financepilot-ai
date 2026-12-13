# FinancePilot AI · Arquitectura

Resumen técnico. El documento original aprobado vive en Claude Docs
(https://claude.ai/artifact/G85td2Qk9sZh7aLkaFsSWh); este archivo es la versión que se mantiene al
día. Producto: [PRD.md](PRD.md) · Base de datos: [DATABASE.md](DATABASE.md) · Servidor: [API.md](API.md).

## Piezas

```
apps/mobile/               App Flutter (web, Android, iOS)
supabase/migrations/       Esquema, RLS y funciones SQL (una migración por fase)
supabase/tests/database/   Pruebas pgTAP (una por fase)
supabase/functions/        Edge Functions en Deno (cada una con handler.ts + pruebas)
docs/                      Estos documentos
```

- **Backend:** Supabase (Postgres 17, Auth, Storage, Edge Functions, pg_cron + pg_net).
- **Lógica de negocio en la base de datos** cuando toca datos (saldos, categorías, dashboard,
  presupuestos, alertas). Las Edge Functions solo hablan con servicios externos (OCR, IA, FX, FCM).
- **La app solo dibuja.** Lee tablas y vistas con RLS o llama funciones RPC; nunca recalcula cifras.

## App (Flutter 3.x, Dart 3.14)

- **Estado:** Riverpod 3 con generación de código (`@riverpod`).
- **Navegación:** GoRouter con `StatefulShellRoute` (Inicio, Movimientos, Copiloto, Más). `AppShell`
  muestra una barra lateral con todas las secciones en pantallas ≥ 840 px (contraíble) y, en teléfono,
  barra inferior + menú hamburguesa (`shellMenuButton`) con el mismo listado.
- **Estructura por funcionalidad:** `lib/features/<f>/{domain,data,presentation/{controllers,pages,widgets}}`.
  - `domain`: modelos y la interfaz del repositorio.
  - `data`: `Supabase<F>Repository` y `Unavailable<F>Repository` (sin backend configurado).
  - `presentation/controllers`: providers.
- **Funcionalidades:** auth, household, accounts, transactions, imports, categorization, dashboard,
  budgets, alerts, rules (reglas e insights), subscriptions, debts, goals, forecast (proyección y
  score), copilot, reports, admin, settings.
- **UI:** `material_ui`, gráficas con `fl_chart`, textos en `lib/l10n/app_{es,en,pt}.arb`. Tokens y
  tema en `core/theme` (degradado de marca, modo claro/oscuro con `themeModeProvider`). Animaciones
  en `core/widgets/motion.dart` (`FadeSlideIn`, `staggered`/`staggerAll` para listas, `HoverLift`, `Shimmer`/`PageSkeleton`, `TypingDots`; las gráficas crecen con `_Reveal`); los bucles se
  detienen con "reducir movimiento" (las pruebas lo activan en `pumpApp`). `web/index.html` trae una
  pantalla de carga que se quita en `flutter-first-frame`.
- **Reportes:** `features/reports` arma PDF (`pdf`), Excel (`excel`) y CSV (`csv`) en el dispositivo
  con el RPC `dashboard` del mes y sus movimientos (`v_transactions`, RLS), y los guarda con
  `FilePicker.saveFile` (descarga en web). El CSV lleva BOM y neutraliza fórmulas (`=`, `+`, `-`, `@`).
- **Admin:** `features/admin` muestra la entrada en Más solo si `profiles.role = admin`; lee
  `admin_stats()` y las últimas 20 filas de `activity_log` y `audit_log`. El servidor valida el rol en
  cada lectura (RPC y RLS), así que ocultar la entrada es solo comodidad.
- **Dinero:** `core/money` (`Currency`, `formatMoney`, `parseAmount`).
- **Pruebas:** widget tests con repositorios falsos en `test/helpers/` y `pumpApp`.

## Servidor

| Pieza | Dónde | Detalle en |
|---|---|---|
| Esquema y RLS | `supabase/migrations/` | DATABASE.md |
| Funciones RPC | SQL `public.*` | API.md |
| Edge Functions | `supabase/functions/` | API.md |
| Tareas programadas | pg_cron → Edge Function con secreto compartido | API.md |
| Archivos | Bucket privado `statements` (`<household_id>/<archivo>`) | DATABASE.md |

**IA:** `_shared/ai/llm.ts` define `LlmProvider` con `OpenAiProvider` (modelo por defecto
`gpt-6-luna`, salida JSON estricta) y `FallbackProvider`; listo para sumar Claude o Gemini. Antes de
enviar datos se enmascara información personal (`maskPii`) y cada llamada se registra en `ai_usage`.

**Motor de reglas:** reglas *condición → acción* en `financial_rules`, evaluadas en SQL por triggers
y un job diario. Generan alertas, recomendaciones o insights sin repetir. Los avisos de presupuesto
son una regla más. Detalle en DATABASE.md.

**OCR:** Azure Document Intelligence (modelo de layout) desde `ocr-statement`.

## Seguridad

- RLS en todas las tablas; ayudantes `private.is_member / can_write / can_manage / can_view_account`.
- Cuentas `private`: solo su dueño ve la cuenta y sus movimientos.
- Funciones `security definer` solo cuando hace falta, siempre con `set search_path = ''` y revisión
  de pertenencia al hogar. Toda función o vista nueva revoca `anon` antes de dar permisos.
- Tablas calculadas (alertas, score, forecast, insights, auditoría): solo la service role escribe.
- Secretos en `supabase secrets` y Vault; gitleaks en CI.
- Extensiones fuera de `public`; toda llave foránea con índice (guardas en `17_launch.test.sql`).

## Monitoreo

- **App:** Sentry (`sentry_flutter`) se activa solo si `SENTRY_DSN` viene en la config; sin PII.
- **Servidor:** logs de Supabase y la Edge Function `health`, revisada cada 15 min por
  `.github/workflows/uptime.yml` (variable `HEALTH_URL`).
- Checklist de lanzamiento y lo que requiere cuentas propias: [LAUNCH.md](LAUNCH.md).

## Calidad y flujo de trabajo

- CI en cada PR: Flutter (analyze + test), base de datos (migraciones + pgTAP), Edge Functions
  (fmt + lint + test) y escaneo de secretos.
- Una rama y un PR por fase hacia `dev`; `main` recibe `dev` cuando se libera.
- Cada funcionalidad nueva se trabaja en su propio hilo, leyendo estos documentos primero.

## Plan de fases

| # | Fase | Estado |
|---|---|---|
| 0 | Cimientos (monorepo, Flutter, Supabase local, CI) | hecho |
| 1 | Base de datos y RLS | hecho |
| 2 | Autenticación | hecho |
| 3 | Hogar, cuentas y monedas | hecho |
| 4 | Transacciones | hecho |
| 5 | Importación CSV/XLSX | hecho |
| 6 | OCR PDF e imagen | hecho |
| 7 | Categorización que aprende | hecho |
| 8 | Dashboard | hecho |
| 9 | Presupuestos y alertas | hecho |
| 9b | Motor de reglas financieras | hecho |
| 10 | Suscripciones, duplicados y sospechosos | hecho |
| 11 | Deudas y metas | hecho |
| 12 | Forecast y score | hecho |
| 13 | Copiloto | hecho |
| 14 | Reportes | hecho |
| 15 | Admin y auditoría | hecho |
| 16 | Endurecimiento y lanzamiento | hecho (falta lo de tus cuentas, ver LAUNCH.md) |

Las tablas de las fases 10 a 15 ya existen desde la fase 1 (ver DATABASE.md); cada fase agrega la
lógica, las pruebas y la pantalla.
