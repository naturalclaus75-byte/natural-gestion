# Matriz consolidada de bloqueantes para M06 — 21/12/2026

**Estado:** control documental pre-DDL. No habilita M06, no es DDL ni certificación PostgreSQL.

## 1. Dictamen

M06 permanece **BLOQUEADO**. Hay contratos e invariantes documentados, pero faltan fuentes físicas completas, decisiones de negocio/fiscalidad, definición ejecutable de permisos y evidencia de pruebas PostgreSQL. La cobertura nominal de entidades o la existencia de matrices no equivale a un esquema validado.

## 2. Bloqueantes consolidados

| ID | Dominio | Bloqueante | Clase | Criterio de salida |
|---|---|---|---|---|
| M06-B01 | Fuente física | Columnas completas y autoritativas de entidades parciales | Columnas | Diccionario por columna con nombre, tipo, nulabilidad, default, PK/FK y semántica. |
| M06-B02 | Gastos | Cabeceras físicas de `expenses`, `expense_payments` y `expense_allocations` incompletas | Columnas | Completar cabeceras y conciliar FK/índices con caja/fondos y capitalización. |
| M06-B03 | SaaS | Campos físicos de planes, períodos, facturas, pagos y aplicaciones no demostrados | Columnas | Fuente autoritativa, snapshots y columnas de cada entidad. |
| M06-B04 | Relaciones | FK compuestas tenant-safe, claves candidatas e índices hijos no verificados | Físico | Conciliar columnas reales, PK/UNIQUE/FK/índices y reglas ON DELETE/UPDATE. |
| M06-B05 | Moneda | Moneda funcional tenant, moneda contractual SaaS, snapshots y reglas entre dominios | Negocio | Política por dominio aprobada; no extrapolar moneda tenant a plataforma. |
| M06-B06 | Precisión | Precisión intermedia/final, escala, redondeo, prorrateo y residuo | Contable | Política por moneda/documento y casos de conciliación aprobados. |
| M06-B07 | Fiscalidad SaaS | Emisor, jurisdicción, régimen, impuestos, numeración y documentos correctivos | Legal/contable | Validación legal/contable y contrato documental/físico. |
| M06-B08 | Pagos SaaS | Proveedor, cuenta/ambiente, webhooks, firma, conciliación, comisiones y reversos | Negocio/integración | Proveedor seleccionado y flujo verificado; o fase explícita sin cobro automatizado. |
| M06-B09 | Gastos | Cancelación de gasto confirmado y reversión de pagos/asignaciones | Autorización | Política de reversos, permisos y compensaciones aprobada; sin borrar hechos confirmados. |
| M06-B10 | Roles | Matriz funcional no equivale a GRANT/REVOKE ni autorización de sucursal | Permisos | Catálogo final de roles/permisos y alcance tenant/sucursal; casos positivos/negativos. |
| M06-B11 | RLS | Separación tenant T/B, plataforma G/H y workers G/X | Seguridad | Ownership, GRANT/REVOKE, RLS/FORCE RLS, vistas/funciones y bypass controlado probados. |
| M06-B12 | SaaS offline | Evidencia temporal verificable ante operaciones recibidas tras suspensión | Técnica/contractual | Regla de aceptación/revisión y fuente temporal aprobadas; no confiar solo en reloj local. |
| M06-B13 | SaaS ajustes | Habilitación y reglas de `subscription_adjustments` | Negocio | Mantener deshabilitada o aprobar tipos, autorización, documento afectado y saldo. |
| M06-B14 | Gastos | Capitalización de gastos a costo de adquisición | Contable | Definir categorías, prorrateo, moneda, snapshot y reversión. |
| M06-B15 | Transacciones | Locks, orden global, idempotencia y atomicidad entre ledgers/outbox | Arquitectura | Procedimientos y pruebas concurrentes/rollback en PostgreSQL. |
| M06-B16 | Integridad agregada | Aplicaciones, saldos, asignaciones y no solapamiento temporal | Constraints/ejecución | Estrategia transaccional aprobada y testeada; FK/CHECK simple no bastan. |
| M06-B17 | DDL | Migraciones versionadas, orden de dependencias y reversibilidad | Ejecución | Plan de migración, staging aislado, rollback y verificación. |
| M06-B18 | Pruebas | Suite PostgreSQL de RLS, FK, concurrencia, idempotencia, reversos y reconciliación | Ejecución | Resultados reproducibles y cero fallos bloqueantes. |
| M06-B19 | Seguridad operativa | Secretos, cuentas de servicio, webhooks y soporte privilegiado/JIT | Seguridad | Gestión de secretos, rotación, auditoría y elevación temporal verificadas. |
| M06-B20 | Retención/backup | Jobs, exportación, restauración tenant-level y verdad contractual | Operación | Procedimientos, permisos, manifiestos y ensayos de restauración probados. |

## 3. Secuencia de cierre

**Antes del DDL:** completar fuentes de columnas; resolver nombres canónicos; conciliar claves e índices; aprobar moneda, precisión, snapshots, fiscalidad y autorizaciones; definir constraints temporales/agregadas.

**Antes de ejecutar DDL aislado:** ordenar migraciones; diseñar locks, idempotencia y reversos; cerrar ownership/GRANT/RLS y secretos; preparar rollback y fixtures.

**Antes de habilitar M06:** ejecutar migraciones en PostgreSQL aislado; correr pruebas de aislamiento tenant/branch/platform, concurrencia, idempotencia, rollback, integridad monetaria y reconciliación; validar restauración, retención y continuidad offline; resolver y evidenciar todos los bloqueantes del alcance.

## 4. Decisiones expresamente diferidas

No forzar decisiones que fueron dejadas para más adelante. Mantener pendientes: proveedor de pagos SaaS; moneda contractual y política multimoneda de plataforma; emisor/régimen fiscal/numeración; ajustes SaaS; cancelación/reversión de gastos confirmados; capitalización de gastos; evidencia temporal de operaciones offline ante suspensión. No inventar defaults ni implementaciones que las presupongan.

## 5. Estado y declaración

- **Documentado:** existe contrato/auditoría con límites explícitos.
- **Pendiente de decisión:** requiere aprobación de negocio, contabilidad, legal o arquitectura.
- **Pendiente físico:** faltan columnas, constraints o índices verificables.
- **Pendiente de ejecución:** faltan DDL, pruebas o evidencia operativa.

Ningún bloqueante se cierra por estar listado. M06 solo pasa a evaluación de habilitación al cerrar criterios y verificar pruebas. Esta matriz no aprueba implementación: no se generó DDL, no se ejecutó PostgreSQL, no se modificaron roles/RLS ejecutables ni se corrieron pruebas. **M06 permanece bloqueado.**

## 2.1 Bloqueantes transversales añadidos — conciliación 21/12/2026

| ID | Dominio | Bloqueante | Clase | Criterio de salida |
|---|---|---|---|---|
| M06-B21 | Moneda compartida | FK de `business_settings.functional_currency_code` y columnas monetarias tenant al catálogo global `currency_definitions`, más inventario completo de columnas `currency_code` | Físico/monetario | Diccionarios fuente enumeran cada columna y FK; validación transaccional con moneda funcional al publicar/confirmar; SaaS conserva moneda contractual independiente. |
| M06-B22 | Puente SaaS/tenant | Materialización segura de `subscription_notices` G/X a `notifications` X/T y permiso self de revisión de pago propio | Seguridad/ejecución | Servicio idempotente y destinatario revalidado server-side; runtime sin acceso G/H/G/X; proyección self limitada sin confirmación, conciliación, aplicación, reembolso ni reactivación; pruebas negativas. |

Estos dos puntos afinan bloqueantes ya existentes (M06-B04, B05 y B11); no los sustituyen ni reducen su alcance.


## 2.2 Bloqueantes transversales añadidos — integridad de ledgers financieros 21/12/2026

| ID | Dominio | Bloqueante | Clase | Criterio de salida |
|---|---|---|---|---|
| M06-B23 | Crédito de clientes | CHECK/FK y límites agregados del ledger customer_credit_ledger para aplicaciones y reversiones de crédito | Integridad/contable | Definir CHECK/XOR exhaustivos por event_type, fuentes tipadas obligatorias/prohibidas, signo, elegibilidad, titular/moneda, reversión limitada e idempotencia. Aclarar si revertir una aplicación de crédito exige solo credit_application_reversed en customer_credit_ledger o además un asiento vinculado en receivable_applications, cuyo discriminador actual solo tipa fuentes de cobro; impedir doble efecto sobre obligación. El saldo de crédito deriva del ledger. |
| M06-B24 | Caja/fondos | Exclusión ejecutable entre cash_movements y fund_movements para el mismo componente | Integridad/concurrencia | Constraint/procedimiento transaccional serializado que impida doble efecto incluso con reintentos y carreras; pruebas PostgreSQL concurrentes. |
| M06-B25 | Fuentes financieras | Cobertura de FK/UNIQUE/índices para componentes de cobros iniciales/posteriores, pagos, gastos y reversos; etapas de transferencias | Físico/transaccional | Matriz exhaustiva de fuentes tipadas, dirección, etapa, moneda y unicidad; transferencias parciales sin duplicación; pruebas de conciliación. |

La distinción documental es: receivable_applications registra aplicaciones de cobros; customer_credit_ledger registra consumos de crédito comercial. No se presume duplicación entre ambos. Estos bloqueantes afinan M06-B04, B15, B16 y B18; no los sustituyen ni habilitan M06.


## 2.3 Precisión adicional de fuentes y reversiones — 21/12/2026

M06-B25 incluye además el cierre semántico de supplier_credit_entry_id en fund_movements: solo puede representar reintegro monetario efectivamente recibido. Un crédito comercial para compras futuras no genera entrada de caja/fondos; un pago no liquidado no genera entrada ni crédito ficticio. Debe existir exclusión por tipo, fuente y porción bajo concurrencia.

La matriz de fuentes tipadas también establece que transferencias entre cuentas tienen dos lados por dirección, transferencias físicas entre cajas se identifican por evento/etapa y cash_fund_transfers no puede habilitar recepciones parciales repetibles sin referencia tipada por evento. Liquidaciones y ajustes se concilian separadamente de los componentes originales.


## 2.4 Precisión de transacciones, locks y publicación de eventos — 21/12/2026

M06-B15 y M06-B16 incluyen la conciliación de una precedencia global de locks entre ventas/devoluciones, inventario/costo, obligaciones/créditos, pagos, caja/fondos y Club. Los órdenes específicos de compras y reversión de devoluciones todavía no están armonizados; la salida exige matriz global de clases, orden estable de claves y pruebas concurrentes/deadlock/reintento.

M06-B17 incluye cerrar si la publicación de eventos externos utilizará una outbox transaccional server-side, un registro existente o mecanismo equivalente. La outbox local de Android no satisface ese requisito. Deben quedar definidos persistencia, idempotencia, lease/worker, reintentos, dead-letter, retención y confirmación del consumidor, sin crear entidades duplicadas.

M06-B18 incluye pruebas de crash/recovery y reentrega de eventos además de RLS, concurrencia, idempotencia y conciliación financiera.


## 2.5 Bloqueantes específicos de orden global y publicación recuperable — 21/12/2026

| ID | Dominio | Bloqueante | Clase | Criterio de salida |
|---|---|---|---|---|
| M06-B26 | Concurrencia transversal | La precedencia global ya está documentada y propagada a los contratos principales; falta formalizar excepciones restantes y demostrar su implementación | Arquitectura/concurrencia | Cotejar todos los dominios/servicios, cerrar rangos de documentos y claves, y ejecutar pruebas PostgreSQL cruzadas de deadlocks, filas ausentes, rollback y reintentos. |
| M06-B27 | Publicación de eventos | Se definió que v1 no tendrá outbox genérica; falta cerrar físicamente y probar la entrega recuperable de notifications/notification_deliveries y la materialización de subscription_notices | Arquitectura/ejecución | Completar columnas/FK/RLS/índices/lease/idempotencia/backoff/retención de las entidades existentes; probar crash/recovery y reentrega. Cualquier integración externa distinta exige revisión formal del inventario. |

M06-B26 y B27 precisan M06-B15 a B18. La precedencia y la decisión de no agregar outbox genérica están documentadas, pero los cierres físicos, RLS, workers y pruebas PostgreSQL siguen pendientes. No habilitan DDL por sí solos.


## 2.6 Estado actualizado de M06-B26/B27 — 21/12/2026

El contrato global de precedencia de locks ya está documentado y propagado a los contratos principales. M06-B26 pasa de brecha de diseño global a pendiente de conciliación exhaustiva de excepciones, materialización y pruebas de concurrencia. La arquitectura v1 decide no crear una outbox genérica: M06-B27 se limita al cierre físico/operativo de notifications, notification_deliveries y subscription_notices, y a mantener diferidas las integraciones externas no definidas. No se considera resuelto ninguno de los dos bloqueantes hasta tener evidencia PostgreSQL.


## 2.7 Conciliación de dominios restantes y notificaciones — 21/12/2026

La auditoría `AUDITORIA_CONCILIACION_LOCKS_DOMINIOS_RESTANTES_NOTIFICACIONES_2026-12-21.md` revisa pedidos, reservas, entregas, producción, ajustes, conteos, transferencias, plano SaaS y notificaciones.

M06-B26 continúa abierto: los flujos documentales son compatibles en términos generales con la precedencia global, pero faltan cierres de orden estable para operaciones cruzadas (entrega/venta, producción con productos compartidos, transferencias parciales y conteos concurrentes), cotejo exhaustivo de servicios y pruebas PostgreSQL. Se agregan ocho hallazgos RLN-01 a RLN-08 y doce casos RLN-T01 a RLN-T12.

M06-B27 continúa abierto: no se agrega outbox genérica. Se mantiene la separación entre `sync_operations` (comandos entrantes), `audit_events` (auditoría), `notifications` (evento lógico tenant), `notification_deliveries` (entrega por canal) y `subscription_notices` (planificación G/X SaaS). Falta demostrar columnas, FK, índices, estados, deduplicación, claim/lease, backoff, retención, RLS, revalidación de destinatarios y recuperación tras caída.

Esta actualización no cierra bloqueantes ni habilita DDL. No se ejecutaron pruebas PostgreSQL.


## 2.8 Precisión terminológica de M06-B27 — 21/12/2026

La etiqueta histórica «outbox server-side» de versiones anteriores de este bloqueante queda reemplazada por **publicación recuperable de notificaciones**. La decisión vigente para v1 es no crear outbox genérica: el cierre físico y operativo se limita a `notifications`, `notification_deliveries` y la materialización de `subscription_notices`. No se debe interpretar M06-B27 como autorización para diseñar una tabla outbox nueva. Los requisitos pendientes y el criterio de salida de §2.5/§2.6/§2.7 se mantienen.


## 2.9 Aprobación individual WhatsApp como condición de M06-B27 — 21/12/2026

El cierre físico de `notification_deliveries` debe incluir la evidencia de aprobación individual por mensaje ya establecida en la matriz de disparadores y el cotejo de aprobaciones: solicitante, aprobador/fecha, cinco campos comunes de política/hash/vencimiento/consumo y hash del contenido exacto/versionado más destinatario normalizado. El worker debe denegar el despacho si la aprobación falta, venció, fue consumida, no corresponde al hash/destinatario o si el consentimiento/destino/canal dejó de ser válido. El reintento conserva el mismo hash y clave; cualquier cambio exige nueva entrega y aprobación.

Este requisito no crea una tabla nueva ni una outbox. Se incorpora a la salida de M06-B27 y a las pruebas GL-13/GL-14 del contrato global. M06-B27 continúa abierto hasta definición de columnas/constraints/RLS y pruebas PostgreSQL de concurrencia, rollback y recuperación.
