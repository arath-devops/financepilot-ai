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
- **Leer un PDF o una foto del estado de cuenta**. La app sube el archivo, un servicio de lectura
  de documentos saca la tabla de movimientos y tú la revisas con la misma vista previa de siempre.
- **Dejar que la app categorice por ti**. Reconoce cientos de comercios mexicanos, aprende de cada
  corrección que haces y, lo que no conoce, se lo pregunta a la IA.
- **Ver cómo vas de un vistazo**. El inicio te muestra tu saldo, lo que entró y salió, cuánto
  ahorraste y siete gráficas para entender a dónde se va el dinero.
- **Ponerle tope a tus gastos** *(en curso, fase 9)*. Creas presupuestos por categoría y la app te
  avisa antes de que te pases.

Lo que viene después (suscripciones, metas, el copiloto con IA…) está en el
[plan de fases](docs/ARCHITECTURE.md).

## Documentación

- [Producto (PRD)](docs/PRD.md): qué hace la app, para quién y qué sigue.
- [Arquitectura](docs/ARCHITECTURE.md): cómo está construida y el plan de fases.
- [API del servidor](docs/API.md): funciones RPC y Edge Functions.
- [Base de datos](docs/DATABASE.md): tablas, permisos y reglas.
- [Lanzamiento](docs/LAUNCH.md): qué está listo y qué falta para publicar.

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

## Categorías que aprenden

La idea es que casi nunca tengas que categorizar a mano. Cuando entra un movimiento sin categoría,
la app prueba tres cosas, en este orden:

1. **Lo que ya le enseñaste.** Si alguna vez corregiste la categoría de ese comercio, usa tu
   decisión. Esto siempre gana.
2. **El nombre del comercio.** Trae un diccionario con los comercios más comunes en México (OXXO,
   Walmart, CFE, Telmex, Uber, Netflix, Liverpool…) que vive en la tabla `category_keywords`.
   Si un comercio aparece seguido y no está, basta con agregarlo ahí en una migración.
3. **La IA.** Lo que nadie reconoce se queda pendiente hasta que tocas *Categorizar con IA* en
   Más → Categorías inteligentes. La función `categorize` manda los movimientos de 50 en 50, sin
   números de cuenta, RFC ni correos, y solo deja que la IA elija entre tus categorías. Si no está
   segura (menos de 60 %), el movimiento queda "por revisar" para que tú decidas.

Cuando corriges una categoría, la app se acuerda: crea una regla para ese comercio y reacomoda sus
otros movimientos, sin tocar los que tú ya elegiste a mano. En Categorías inteligentes puedes ver
todo lo que aprendió, cambiarlo u olvidarlo.

Para activar la parte de IA necesitas una llave de OpenAI:

```bash
supabase secrets set OPENAI_API_KEY=<tu-llave>
supabase secrets set OPENAI_MODEL=gpt-6-luna   # opcional, es el valor por defecto
supabase functions deploy categorize
supabase functions deploy copilot   # el chat de la pestaña Copiloto
```

Cada llamada queda registrada en `ai_usage` (tokens, costo estimado y si salió bien), para que
siempre sepas cuánto estás gastando. El código de la IA vive en `supabase/functions/_shared/ai`
y está pensado para sumar Claude o Gemini después sin tocar la app.

## Tu dashboard

Al abrir la app llegas a un resumen de cómo van tus finanzas. Arriba eliges el periodo (este mes,
el mes pasado, los últimos tres meses o lo que va del año), si quieres ver todo el hogar o solo las
cuentas de una persona, y en qué moneda quieres los números.

Las tarjetas de arriba responden las preguntas de siempre:

- **Saldo disponible**: lo que tienes en débito, ahorro, efectivo y monederos.
- **Ingresos y gastos** del periodo, comparados con el periodo anterior. Las transferencias entre
  tus propias cuentas no cuentan como gasto ni como ingreso.
- **Ahorro**: lo que te quedó (ingresos menos gastos) y qué porcentaje de tus ingresos fue.
- **Flujo de caja**: cuánto dinero entró o salió de tus cuentas líquidas, contando transferencias.
- **Patrimonio, deudas e inversiones**: lo que tienes menos lo que debes, convertido con el tipo de
  cambio del día.

Debajo hay siete gráficas: ingresos contra gastos de los últimos doce meses, en qué categorías se
fue el dinero y, en pestañas, cómo ha cambiado tu patrimonio, tu flujo de caja, cada categoría
contra el periodo anterior, este año contra el pasado y tu ritmo de gasto día a día. El periodo
anterior siempre aparece en gris o punteado para que no se confunda con el actual.

Un detalle honesto: la curva de patrimonio se reconstruye hacia atrás a partir de tus saldos de hoy
y de los movimientos registrados, así que es una estimación. Si faltan movimientos viejos, la curva
lo reflejará.

Todos los números salen de una sola función de la base de datos, `dashboard`, que respeta los mismos
permisos que el resto de la app: nadie ve números de otro hogar ni de cuentas privadas ajenas. El
score financiero, las alertas, los presupuestos y los consejos de la IA llegarán al dashboard en las
siguientes fases.

## Presupuestos y avisos

Un presupuesto es un tope para una categoría: "no quiero gastar más de $4,000 al mes en comida".
Lo creas en Más → Presupuestos, y puedes hacerlo por semana, por mes o por año, para todo el hogar
o solo para una persona. Lo que gastes en subcategorías también cuenta (por ejemplo, Café dentro de
Alimentación).

Cada presupuesto te dice cuánto llevas, cuánto te queda y, si vas muy rápido, en cuánto cerrarías
el periodo a ese ritmo. Si activas *pasar lo que sobre*, lo que no gastaste el periodo anterior se
suma al siguiente. En el inicio verás los tres presupuestos más apretados.

La app te avisa al llegar al 80 %, al 90 % y al 100 %. Para no llenarte de avisos:

- Cada aviso llega una sola vez por periodo.
- Si de golpe pasas de 50 % a 120 % (por ejemplo, al importar un estado de cuenta), recibes un solo
  aviso, el más alto.
- Importar movimientos de meses anteriores no despierta a nadie: solo cuenta el periodo en curso.

Los avisos aparecen en la campanita del inicio. Los de un presupuesto del hogar los ve todo el
hogar; los de un presupuesto personal, solo esa persona.

Sobre privacidad: un presupuesto del hogar solo cuenta cuentas compartidas. Uno personal cuenta
también las cuentas privadas de esa persona, pero esas cifras solo las ve ella.

### Avisos en el celular (push)

La función `dispatch-alerts` manda los avisos nuevos como notificación push con Firebase Cloud
Messaging. Corre sola cada 5 minutos, respeta si alguien apagó ese tipo de aviso y sus horas de
silencio (en su zona horaria), y borra los dispositivos que ya no existen. Para activarla:

| Variable | Para qué sirve |
|---|---|
| `DISPATCH_ALERTS_SECRET` | Contraseña compartida con el programador de tareas |
| `FCM_SERVICE_ACCOUNT` | El JSON de la cuenta de servicio de Firebase (con permiso para enviar mensajes) |

```bash
supabase secrets set DISPATCH_ALERTS_SECRET=<secreto> FCM_SERVICE_ACCOUNT="$(cat cuenta-servicio.json)"
supabase functions deploy dispatch-alerts
```

Y en el editor SQL (la `project_url` ya la diste para los tipos de cambio):

```sql
select vault.create_secret('<el mismo DISPATCH_ALERTS_SECRET>', 'dispatch_alerts_secret');
```

Mientras no tenga la cuenta de servicio, la función responde que el push no está configurado y los
avisos siguen apareciendo dentro de la app. Falta un paso del lado de la app: registrar cada celular
en Firebase. Lo haremos en cuanto exista el proyecto de Firebase.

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
