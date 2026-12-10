# FinancePilot AI

FinancePilot es una app para llevar las finanzas personales y del hogar sin pelearte con hojas de
cálculo. Juntas tus cuentas, ves tus movimientos en un solo lugar, subes el estado de cuenta del
banco (CSV, Excel, PDF o una foto) y la app se encarga de ordenarlo. Funciona en web, Android e iOS,
en pesos, dólares y euros, y por ahora habla español, inglés y portugués.

Por dentro usa Flutter para la app y Supabase (Postgres, autenticación, almacenamiento y funciones)
para el backend.

## ¿Qué puedes hacer hoy?

- **Crear tu cuenta** con correo y contraseña, o entrar con Google, Apple o Microsoft.
- **Armar tu hogar** e invitar a tu pareja o familia con un enlace. Cada quien ve lo compartido, y
  las cuentas que marques como privadas siguen siendo solo tuyas.
- **Registrar tus cuentas** (débito, crédito, efectivo, inversión, préstamos…) y ver tu patrimonio
  neto convertido a la moneda principal del hogar con el tipo de cambio del día.
- **Capturar movimientos** a mano, buscarlos, filtrarlos y hacer transferencias entre cuentas,
  incluso entre monedas distintas.
- **Importar el estado de cuenta** del banco en CSV o Excel. Antes de guardar nada te enseñamos una
  vista previa para que confirmes que las columnas están bien, y si subes el mismo archivo dos veces
  no se duplica nada.
- **Leer un PDF o una foto del estado de cuenta** *(en curso, fase 6)*. La app sube el archivo, un
  servicio de lectura de documentos saca la tabla de movimientos y tú la revisas con la misma vista
  previa de siempre.

Lo que viene después (categorías que aprenden de ti, dashboard, presupuestos, metas, el copiloto
con IA…) está en el [plan de fases](docs/ARCHITECTURE.md).

## Cómo está organizado

```
apps/mobile/            La app en Flutter, organizada por funcionalidad
supabase/               Base de datos, pruebas y funciones del servidor
docs/ARCHITECTURE.md    Enlace al diseño completo y al plan de fases
.cursor/rules/          Reglas de arquitectura para Cursor
```

## Para echarla a andar en tu compu

Necesitas Flutter 3.50.2, Docker con el CLI de Supabase (`npx supabase` funciona) y Deno 2 si vas a
tocar las funciones del servidor.

```bash
# 1. Levanta el backend local (te mostrará la URL y la publishable key)
npx supabase start

# 2. Arranca la app
cd apps/mobile
cp config/example.json config/dev.json   # pega aquí la URL y la key
flutter pub get
flutter gen-l10n
dart run build_runner build -d
flutter run -d chrome --dart-define-from-file=config/dev.json
# En Android: flutter run --flavor dev --dart-define-from-file=config/dev.json
```

¿Solo quieres ver pantallas o correr pruebas? Sin `config/dev.json` la app arranca igual, solo que
sin backend.

## Base de datos

Los cambios a la base de datos viven en `supabase/migrations` y siempre van hacia adelante (nunca se
edita una migración ya publicada). Las pruebas que revisan que cada quien solo vea lo suyo están en
`supabase/tests/database`.

```bash
npx supabase db reset     # aplica todas las migraciones y los datos de ejemplo
npx supabase test db      # corre las pruebas de permisos y esquema
```

Un detalle para staging y producción: en el dashboard de Supabase desactiva *Automatically expose
new tables* en la Data API, para que se comporte igual que en local.

## Inicio de sesión

El correo con contraseña funciona tal cual (en local los correos de confirmación llegan a
http://127.0.0.1:54324). Google, Apple y Microsoft vienen apagados en `supabase/config.jsonc`; para
probarlos en local exporta `SUPABASE_AUTH_EXTERNAL_<GOOGLE|APPLE|AZURE>_CLIENT_ID` y `_SECRET` y
cambia `enabled` a `true`. En staging y producción se configuran desde el dashboard con estas
direcciones de regreso:

- Web: el dominio de la app (`https://app.financepilot.app`, `https://stg.financepilot.app`)
- Móvil: `app.financepilot://login-callback`

## Hogar, invitaciones y monedas

- Al invitar a alguien se genera un enlace `<WEB_APP_URL>/invite?token=…` que dura 7 días. Por
  seguridad no guardamos el token, solo su huella. Define `WEB_APP_URL` en `config/<flavor>.json`
  (en web, si falta, se usa el dominio actual). Si el enlace no abre, la persona puede pegar el
  código en Más → Mi hogar → Unirme con una invitación.
- Todos los saldos se muestran en la moneda principal del hogar. Si la cambias, la app recalcula
  los movimientos que ya tenías.

### Tipos de cambio

Una función del servidor (`fx-sync`) trae cada día hábil el precio de USD/MXN, EUR/MXN y EUR/USD.
Por defecto lo toma del Banco Central Europeo (vía Frankfurter); si le das un token de Banxico usa
el FIX oficial. Se ejecuta sola de lunes a viernes a las 12:30 y 19:00 UTC.

Para que funcione en un proyecto real hay que darle estos secretos (`supabase secrets set …`):

| Variable | Para qué sirve |
|---|---|
| `FX_SYNC_SECRET` | Una contraseña compartida con el programador de tareas; sin ella la función no responde |
| `BANXICO_TOKEN` | Opcional. Tu token del SIE de Banxico para usar el tipo de cambio oficial |

Y decirle a la base de datos a dónde llamar, desde el editor SQL del proyecto:

```sql
select vault.create_secret('https://<ref>.supabase.co', 'project_url');
select vault.create_secret('<el mismo FX_SYNC_SECRET>', 'fx_sync_secret');
```

Para probarla en local:

```bash
supabase functions serve fx-sync --env-file supabase/functions/.env
curl -X POST http://127.0.0.1:54321/functions/v1/fx-sync -H "x-fx-sync-secret: <secreto>"
```

## Movimientos

- Lo que capturas a mano mueve el saldo de la cuenta. En tarjetas y préstamos funciona al revés de
  lo que uno esperaría: un gasto aumenta lo que debes. Lo que importas de un estado de cuenta no
  toca el saldo, porque el banco ya lo trae calculado.
- Una transferencia se guarda como dos movimientos enlazados (sale de una cuenta, entra a otra). Si
  borras uno, se borra el otro. Entre monedas distintas puedes indicar cuánto llegó realmente.
- La lista carga de 50 en 50 y respeta las cuentas privadas de cada quien.

## Importar estados de cuenta

### CSV y Excel

La app lee el archivo directo en tu dispositivo. Busca sola la fila de encabezados y adivina qué
columna es la fecha, la descripción y el importe (o cargo y abono por separado). Entiende fechas
como `31/01/2026`, `2026-01-31` o `15/ENE/2026` y archivos con acentos guardados de cualquier forma.
Tú confirmas que lo adivinó bien en la vista previa y listo.

El archivo original se guarda en tu espacio del hogar, y al importar se saltan los movimientos que
ya existían. Así que si subes el mismo archivo dos veces, no pasa nada.

### PDF y fotos

Aquí la app no puede leer el archivo por sí sola, así que lo sube y una función del servidor
(`ocr-statement`) se lo pasa a **Azure Document Intelligence**, que encuentra la tabla de
movimientos aunque ocupe varias páginas. De vuelta en la app ves la misma vista previa que con un
CSV. Muchos bancos ponen fechas sin año ("02/ENE"); en ese caso se asume la fecha pasada más
reciente.

Para activarla necesitas un recurso de Document Intelligence en Azure (el plan gratuito sirve para
probar) y darle a la función su dirección y su clave:

```bash
supabase secrets set AZURE_DI_ENDPOINT=https://<tu-recurso>.cognitiveservices.azure.com
supabase secrets set AZURE_DI_KEY=<tu-clave>
supabase functions deploy ocr-statement
```

Mientras no estén configuradas, la app te avisa amablemente que la lectura de PDF y fotos aún no
está disponible, y lo demás sigue funcionando. La función descarga el archivo con los permisos de
quien lo subió, así que nadie puede leer estados de cuenta de otro hogar.

## Calidad

Antes de cada cambio corremos esto (y CI lo repite en cada PR, junto con un escaneo de secretos):

```bash
cd apps/mobile && flutter analyze && flutter test
cd supabase/functions && deno task check
```

## Versiones de la app

| Versión | Android applicationId | Configuración |
|---|---|---|
| dev | `app.financepilot.dev` | `config/dev.json` |
| stg | `app.financepilot.stg` | `config/stg.json` |
| prod | `app.financepilot` | `config/prod.json` |

Los esquemas de iOS por versión se configuran en Xcode (pendiente, hace falta una Mac).
