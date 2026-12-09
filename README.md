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
