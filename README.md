# FinancePilot AI

Finanzas personales y familiares con IA. Flutter (Web, Android, iOS) + Supabase.

## Estructura

```
apps/mobile/            App Flutter (Riverpod, GoRouter, Clean Architecture por feature)
supabase/               Config local, migraciones, tests pgTAP y Edge Functions (Deno)
docs/ARCHITECTURE.md    Enlace al diseño técnico y plan de fases
.cursor/rules/          Reglas de arquitectura para Cursor
```

## Requisitos

- Flutter 3.50.2 (Dart 3.14)
- Docker + Supabase CLI (`npx supabase` funciona)
- Deno 2 para Edge Functions

## Arranque local

```bash
# 1. Backend
npx supabase start            # muestra la URL y la publishable key

# 2. App
cd apps/mobile
cp config/example.json config/dev.json   # pega la URL y la key
flutter pub get
flutter gen-l10n
dart run build_runner build -d
flutter run -d chrome --dart-define-from-file=config/dev.json
# Android: flutter run --flavor dev --dart-define-from-file=config/dev.json
```

Sin `config/dev.json` la app arranca sin backend (útil para UI y tests).

## Base de datos

Migraciones en `supabase/migrations` (sólo hacia adelante) y tests pgTAP en `supabase/tests/database`.

```bash
npx supabase db reset     # aplica migraciones + seed.sql en local
npx supabase test db      # corre los tests de RLS y esquema
```

En proyectos remotos (stg/prod) desactiva "Automatically expose new tables" en la Data API
para que coincida con `auto_expose_new_tables: false` de `config.jsonc`.

## Autenticación

Email y contraseña (con confirmación de correo), Google, Apple y Microsoft vía Supabase Auth.
Los proveedores OAuth vienen apagados en `supabase/config.jsonc`; para probarlos en local exporta
`SUPABASE_AUTH_EXTERNAL_<GOOGLE|APPLE|AZURE>_CLIENT_ID` y `_SECRET` y cambia `enabled` a `true`.
En stg/prod se configuran en el dashboard, junto con estas URLs de redirección:

- Web: el dominio de la app (`https://app.financepilot.app`, `https://stg.financepilot.app`)
- Móvil: `app.financepilot://login-callback`

Los correos de confirmación llegan a Inbucket en local: http://127.0.0.1:54324

## Hogar, invitaciones y monedas

- Las invitaciones generan un enlace `<WEB_APP_URL>/invite?token=…` que vence en 7 días. Solo se
  guarda el hash del token. Define `WEB_APP_URL` en `config/<flavor>.json` (en web se usa el
  dominio actual si falta). Quien recibe el enlace también puede pegar el código en
  Más → Mi hogar → Unirme con una invitación.
- Los saldos se convierten a la moneda base del hogar con `v_account_balances`. Cambiar la moneda
  base recalcula los movimientos existentes.

### Tipos de cambio (Edge Function `fx-sync`)

La función descarga USD/MXN, EUR/MXN y EUR/USD y los guarda en `fx_rates`. Usa Frankfurter (BCE)
por defecto, o Banxico (FIX) si existe `BANXICO_TOKEN`. La llama `pg_cron` de lunes a viernes a las
12:30 y 19:00 UTC.

Secretos de la función (`supabase secrets set …`):

| Variable | Uso |
|---|---|
| `FX_SYNC_SECRET` | Valor compartido con el cron; sin él la función responde 401 |
| `BANXICO_TOKEN` | Opcional. Token del SIE de Banxico para usar el FIX oficial |

Secretos en Vault (SQL editor del proyecto), para que el cron sepa a dónde llamar:

```sql
select vault.create_secret('https://<ref>.supabase.co', 'project_url');
select vault.create_secret('<el mismo FX_SYNC_SECRET>', 'fx_sync_secret');
```

En local puedes probarla con:

```bash
supabase functions serve fx-sync --env-file supabase/functions/.env
curl -X POST http://127.0.0.1:54321/functions/v1/fx-sync -H "x-fx-sync-secret: <secreto>"
```

## Movimientos

- Los movimientos capturados a mano ajustan el saldo de su cuenta (en tarjetas y préstamos, un gasto
  aumenta lo que se debe). Los importados de estados de cuenta (fase 5) no lo tocan.
- Una transferencia son dos filas con el mismo `transfer_group`; `create_transfer` las crea juntas y
  borrar una borra la otra. Entre monedas distintas se puede indicar el monto recibido.
- La lista lee `v_transactions` (respeta cuentas privadas) con paginación de 50 en 50.

## Importación CSV / XLSX

- La app lee el archivo en el dispositivo (`features/imports/domain/statement_parser.dart`): detecta
  la fila de encabezados, las columnas de fecha, descripción e importe (o cargo/abono), fechas
  `dd/mm/aaaa`, `aaaa-mm-dd` o `15/ENE/2026`, y archivos en UTF-8 o Latin-1. El usuario confirma el
  mapeo con una vista previa.
- El archivo original se guarda en `statements/<household_id>/…` y las filas van a
  `import_transactions`, que omite duplicados con una huella por cuenta, fecha, importe y
  descripción, y aplica las categorías aprendidas. Reimportar el mismo archivo no duplica nada.
- Importar no cambia el saldo declarado de la cuenta.

## Calidad

```bash
cd apps/mobile && flutter analyze && flutter test
cd supabase/functions && deno task check
```

CI (`.github/workflows/ci.yml`) corre lo mismo en cada PR más un escaneo de secretos.

## Flavors

| Flavor | Android applicationId | Config |
|---|---|---|
| dev | `app.financepilot.dev` | `config/dev.json` |
| stg | `app.financepilot.stg` | `config/stg.json` |
| prod | `app.financepilot` | `config/prod.json` |

Los esquemas de iOS por flavor se configuran en Xcode (pendiente, requiere una Mac).
