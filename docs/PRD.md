# FinancePilot AI · Producto (PRD)

Documento de referencia del producto. Para cómo está construido, ver
[ARCHITECTURE.md](ARCHITECTURE.md); para la base de datos, [DATABASE.md](DATABASE.md); para las
funciones del servidor, [API.md](API.md).

## Qué es

Una app de finanzas personales y del hogar para México (y quien maneje MXN, USD o EUR). Junta las
cuentas de la familia, ordena los movimientos sola y ayuda a decidir: cuánto gastamos, en qué, si
vamos a llegar a fin de mes y qué hacer al respecto. Web, Android e iOS. Español primero; también
inglés y portugués.

## Para quién

- **Hogares** que comparten gastos (pareja, familia) y quieren ver todo junto sin perder privacidad.
- **Personas** que hoy usan hojas de cálculo o no llevan control y quieren algo que trabaje solo.

## Principios

1. **Poco trabajo manual.** Importar el estado de cuenta y que la app categorice y aprenda.
2. **Privacidad por defecto.** Las cuentas privadas solo las ve su dueño, aunque sea del mismo hogar.
3. **Números confiables.** Cada cifra sale de la base de datos con los permisos de quien la ve.
4. **Avisar, no regañar.** Avisos útiles y sin ruido: uno por evento, nunca repetidos.
5. **IA con límites.** Solo ve lo necesario (sin números de cuenta, RFC ni correos), su costo se
   registra y siempre hay una alternativa sin IA.

## Funcionalidades

| Área | Qué hace el usuario | Fase | Estado |
|---|---|---|---|
| Cuenta | Registro con correo o Google, Apple, Microsoft; recuperar contraseña | 2 | hecho |
| Hogar | Crear hogar, invitar por enlace, roles (dueño, admin, miembro, lector) | 3 | hecho |
| Cuentas | Débito, crédito, efectivo, inversión, préstamos; privadas o compartidas | 3 | hecho |
| Monedas | MXN, USD, EUR; tipo de cambio diario (Frankfurter o FIX de Banxico) | 3 | hecho |
| Movimientos | Capturar, buscar, filtrar, transferir entre cuentas y monedas | 4 | hecho |
| Importar | CSV y Excel con vista previa; sin duplicados al reimportar | 5 | hecho |
| OCR | PDF o foto del estado de cuenta → misma vista previa | 6 | hecho |
| Categorías | Reglas aprendidas, diccionario de comercios MX, IA para el resto | 7 | hecho |
| Dashboard | 8 KPIs y 7 gráficas con filtros de periodo, persona y moneda | 8 | hecho |
| Presupuestos | Topes por categoría, ritmo, rollover; avisos 80/90/100 %; push | 9 | hecho |
| Reglas | Motor *condición → acción*: alertas, recomendaciones e insights configurables por hogar o persona; pantalla en Más → Reglas y recomendaciones | 9b | hecho |
| Suscripciones | Detectar cargos recurrentes, duplicados y sospechosos; avisos de alza y de próximo cargo; pantalla en Más → Suscripciones | 10 | hecho |
| Deudas y metas | Plan de pago avalancha o bola de nieve con extra mensual y fecha de liquidación; aviso 3 días antes del pago; metas con aportaciones, progreso y fecha estimada; pantallas en Más → Deudas y Más → Metas | 11 | hecho |
| Forecast y score | Proyección de saldo a 3, 6 y 12 meses (conservador, probable, optimista) con aviso si se acaba el saldo en 30 días; score financiero 0-100 con 7 componentes, tendencia, consejo por componente y aviso si baja 5 puntos; pantalla en Más → Proyección y score | 12 | hecho |
| Copiloto | "Pregúntale a tus finanzas": chat con IA que responde con el mes en curso, 12 meses, categorías, presupuestos, suscripciones, deudas, metas, score y proyección que quien pregunta puede ver; conversaciones privadas; pestaña Copiloto | 13 | hecho |
| Reportes | Reporte de un mes (últimos 12) en PDF, Excel o CSV: resumen, gasto por categoría y movimientos; pantalla en Más → Reportes | 14 | hecho |
| Admin | Panel en Más → Administración (solo `profiles.role = admin`): usuarios registrados, nuevos y activos; uso del sistema; almacenamiento; IA de 30 días por función con costo; actividad y auditoría recientes | 15 | hecho |
| Lanzamiento | Seguridad, rendimiento, tiendas y monitoreo listos en código; faltan cuentas de producción y tiendas ([LAUNCH.md](LAUNCH.md)) | 16 | hecho |

## Pendientes conocidos

- Registrar los celulares en Firebase para recibir push (el servidor ya envía). Requiere crear el
  proyecto de Firebase.
- Preferencias de notificación en la app (la tabla ya existe).
- Reglas en la app: aún no se editan `params` (categoría, presupuesto, meta o cuenta concreta), textos
  propios, severidad ni reglas personales; la app crea reglas del hogar y respeta lo demás al editar.

- Suscripciones: solo se detectan en cuentas compartidas, con 3 cargos regulares; aún no se crean a
  mano ni se marcan como canceladas solas cuando dejan de cobrar.
- Deudas y metas: el saldo de una deuda se actualiza a mano (aún no sigue a la cuenta ligada); las
  metas no se editan (solo se crean, se aporta o se borran) y las inversiones siguen sin pantalla.
- Proyección: tendencia plana (mediana de los últimos 6 meses), aún sin estacionalidad, cargos
  recurrentes por fecha ni backtesting. Score y proyección son del hogar (solo lo compartido); aún
  no hay versión personal.
- Copiloto: la IA recibe un resumen fijo (no consulta movimientos sueltos ni otros meses) y la
  app aún no lista conversaciones pasadas (se guardan, pero cada visita empieza una nueva).
- Reportes: se arman en el dispositivo y no se guardan en el servidor (la tabla `reports` y el
  bucket `reports` siguen sin uso); el PDF aún no trae gráficas ni recomendaciones de IA, ni hay
  envío por correo o programado. El PDF usa Helvetica: caracteres fuera de Latin-1 salen como `?`.

- Admin: solo lectura. Aún no se buscan, suspenden ni cambian de rol usuarios desde la app (el rol se
  pone en la base de datos) y la actividad muestra los últimos 20 registros sin filtros.

## Fuera de alcance por ahora

Conexión directa a bancos (open banking), pagos, facturación CFDI y monedas fuera de MXN/USD/EUR.
