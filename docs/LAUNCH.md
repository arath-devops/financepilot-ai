# FinancePilot AI · Lanzamiento (fase 16)

Qué quedó listo en el código y qué falta hacer con cuentas propias. Arquitectura en
[ARCHITECTURE.md](ARCHITECTURE.md).

## Listo en el repo

| Área | Qué | Dónde |
|---|---|---|
| Seguridad | Revisión tipo *advisors*: RLS y políticas en todas las tablas, `search_path` fijo en funciones `security definer`, sin extensiones en `public` (`pg_net` pasa a `extensions`). Guardas en pgTAP para que no regrese | `20261210090001_launch_hardening.sql`, `17_launch.test.sql` |
| Seguridad | Cambio de contraseña con sesión reciente; reenvío de correos cada 60 s | `supabase/config.jsonc` |
| Seguridad | Android sin respaldo en la nube (`allowBackup=false`) para no copiar la sesión | `AndroidManifest.xml` |
| Rendimiento | Todas las llaves foráneas tienen índice (guarda en pgTAP); `max_rows` 1000 en la API | `17_launch.test.sql` |
| Monitoreo | Errores y fallos de la app en Sentry cuando hay `SENTRY_DSN` (sin datos personales) | `lib/app/bootstrap.dart` |
| Monitoreo | Revisión de `health` cada 15 min con GitHub Actions; si falla, GitHub avisa por correo | `.github/workflows/uptime.yml` |
| Tiendas | Permiso de internet en release (antes solo en debug: la app de tienda no habría conectado) | `AndroidManifest.xml` |
| Tiendas | Firma de release con `android/key.properties` (sin él, usa llaves de debug) | `android/app/build.gradle.kts` |
| Tiendas | Nombre "FinancePilot AI" en iOS y web | `Info.plist`, `web/` |

## Lo que necesita tus cuentas

1. **Supabase producción**
   - Crear el proyecto (y uno de staging si quieres) y correr `supabase link` + `supabase db push`.
   - `supabase functions deploy` y los secretos: `OPENAI_API_KEY`, `AZURE_DI_ENDPOINT`,
     `AZURE_DI_KEY`, `FCM_SERVICE_ACCOUNT`, el secreto compartido de pg_cron (ver API.md).
   - En el dashboard (no se copia de `config.jsonc`): Site URL y redirect URLs de tu dominio y
     `app.financepilot://login-callback`; contraseña mínima 10 con mayúsculas y números; protección
     de contraseñas filtradas; "secure password change"; confirmación de correo.
   - SMTP propio (Resend, SendGrid…): el correo de Supabase solo manda unos pocos por hora.
   - Plan Pro para backups diarios y PITR; revisar *Advisors* (Security y Performance) tras el push.
2. **Login social**: credenciales de Google Cloud, Apple Developer y Azure (Microsoft Entra) en
   Auth → Providers.
3. **OpenAI**: llave con límite de gasto mensual. **Azure Document Intelligence**: recurso y llave.
4. **Firebase**: proyecto para push (Android `google-services.json`, iOS APNs).
5. **Sentry**: proyecto Flutter; pon el DSN en `config/prod.json` (`SENTRY_DSN`).
6. **Monitoreo**: en GitHub → Settings → Variables, crea `HEALTH_URL` =
   `https://<proyecto>.supabase.co/functions/v1/health`. Corre en `main`.
7. **Google Play** (cuenta de desarrollador):
   - Llave de subida: `keytool -genkey -v -keystore upload.jks -keyalg RSA -keysize 2048 -validity 10000 -alias upload`
     y `android/key.properties` con `storePassword`, `keyPassword`, `keyAlias`, `storeFile`
     (nunca se sube al repo). Activar Play App Signing.
   - `flutter build appbundle --flavor prod --dart-define-from-file=config/prod.json`.
   - Ficha, capturas, política de privacidad (URL pública) y el formulario de *Data safety*
     (datos financieros, correo; cifrado en tránsito; borrado de cuenta).
8. **App Store** (Apple Developer, hace falta una Mac): bundle id, esquemas por versión en Xcode,
   *Privacy Nutrition Labels*, Sign in with Apple activo (obligatorio si hay Google).
9. **Web (Vercel)**: importar el repo con *Root Directory* = `apps/mobile` (usa `vercel.json` y
   `vercel-build.sh`, que instala Flutter y hace `flutter build web`). Variables: `SUPABASE_URL`,
   `SUPABASE_PUBLISHABLE_KEY`, `WEB_APP_URL` (el dominio final) y `SENTRY_DSN` opcional. El dominio
   va también en los redirects de Auth y en el secreto `ALLOWED_ORIGINS` de las Edge Functions.

## Antes de publicar

- [ ] `supabase db push` en prod y *Advisors* sin errores.
- [ ] Crear una cuenta real, importar un estado de cuenta y ver el dashboard.
- [ ] Un error de prueba llega a Sentry.
- [ ] El workflow *Uptime* sale en verde.
- [ ] Prueba interna en Play (y TestFlight) antes de producción.
- [ ] Merge de `dev` a `main`.
