# Diccionario físico de suscripciones, facturación SaaS y continuidad operativa — NaturalGestion

**Estado:** especificación física preliminar; no es DDL ni implementación.  
**Ámbito:** relación contractual y económica entre la plataforma NaturalGestion y cada comercio (tenant), control de acceso SaaS, cobro de suscripciones, cancelación, retención y recuperación.  
**Separación obligatoria:** los cobros de la plataforma no forman parte de las cajas, fondos, cuentas corrientes ni ledgers comerciales del tenant.

## 1. Objetivos e invariantes

1. La suscripción corresponde al comercio, no a cada sucursal. Un comercio tiene como máximo una suscripción vigente en cada instante; el historial de suscripciones y períodos anteriores se conserva.
2. El ciclo comercial es mensual. La fecha de inicio, vencimiento, renovación y zona horaria efectiva deben quedar fijadas por período y ser inequívocas.
3. La falta de pago concede siete días corridos de gracia. Durante la gracia el comercio mantiene la operación normal.
4. Finalizada la gracia sin pago suficiente, el acceso comercial pasa a suspendido: no se aceptan nuevas operaciones de escritura; se permite consultar y exportar los datos autorizados.
5. Tras el pago válido que regulariza la deuda exigible, el servicio puede reactivarse mediante validación server-side. Un pago informado por el cliente o pendiente de confirmación no reactiva.
6. La cancelación solicitada no corta el servicio ya abonado: se mantiene la operación normal hasta el fin del período pagado. Desde entonces se habilita solo lectura y exportación.
7. Después de la cancelación efectiva se conserva la información durante 90 días para exportación/recuperación. Las obligaciones legales, contractuales, de auditoría y conservación prevalecen; vencidos los 90 días no se ejecuta un borrado automático si existe obligación o bloqueo legal.
8. La suspensión y la cancelación no borran documentos, ledgers, archivos, auditoría ni operaciones pendientes offline.
9. El control de acceso se aplica en backend y base de datos; ocultar botones o bloquear solo la interfaz no constituye control de seguridad.
10. La plataforma administra catálogo de planes, suscripciones y cobros SaaS. No obtiene por ello acceso ordinario a datos comerciales de los tenants.
11. Los pagos SaaS pertenecen a la plataforma. No se registran en `receivable_payments`, `supplier_payments`, `cash_movements`, `fund_movements`, `settlements` ni ledgers del comercio.
12. Toda transición relevante y toda intervención privilegiada queda auditada con hora de servidor e idempotencia.

## 2. Alcance de planes y precios

### 2.1 Catálogo global

`subscription_plans` reemplaza o formaliza el concepto global `plans` ya presente en la matriz maestra. Debe existir una única denominación física final; no mantener ambas tablas duplicando catálogo.

Cada plan/versionado define como mínimo:
- código estable, nombre y descripción;
- estado publicable/no publicable y vigencia;
- precio, moneda y periodicidad;
- prestaciones incluidas y límites cuantitativos;
- reglas de alta, renovación, cambio de plan y límites;
- versión inmutable y fecha de publicación.

Los límites y prestaciones se resuelven desde la versión contratada por cada período. Cambiar el catálogo no reescribe suscripciones ni períodos anteriores.

### 2.2 Precios y cambios

- El precio aplicado queda snapshot en el período/factura correspondiente.
- Un cambio de precio publicado no modifica períodos ya iniciados ni importes ya facturados.
- El precio nuevo se aplica desde el próximo período que corresponda, con aviso previo y trazabilidad.
- No se define todavía un catálogo comercial definitivo, precios, descuentos, pruebas gratuitas, límites por plan ni política de prorrateo.
- Los cambios de plan no deben borrar prestaciones históricas ni habilitar límites retroactivamente.

## 3. Ciclo de suscripción y períodos

### 3.1 Estados

Estados funcionales separados:
- `pending_activation`: alta iniciada, pendiente de validación/primer pago si la política lo exige.
- `active`: período vigente y sin deuda que haya agotado la gracia.
- `grace_period`: pago vencido, dentro de los siete días corridos de gracia.
- `suspended_nonpayment`: gracia agotada por impago; solo lectura/exportación.
- `cancel_at_period_end`: cancelación solicitada; conserva operación normal hasta fin del período abonado.
- `cancelled_read_only`: período abonado finalizado y servicio cancelado; solo lectura/exportación durante la ventana de retención.
- `retention_expired`: ventana operativa de 90 días finalizada; acceso comercial deshabilitado, sujeto a bloqueos legales y procesos de conservación.
- `closed`: baja definitiva completada cuando no hay obligación legal/contractual pendiente y la eliminación o anonimización fue autorizada y verificada.

No confundir `suspended_nonpayment` con cancelación: el primero puede reactivarse al regularizar el pago. Tampoco confundir el estado de suscripción con el estado de la membresía de un usuario.

### 3.2 Períodos

Cada período conserva:
- comercio y suscripción;
- plan y versión contratados;
- inicio y fin exclusivos/inclusivos definidos sin ambigüedad;
- zona horaria de calendario aplicada;
- importe, moneda y snapshot de prestaciones/límites;
- estado de facturación y pago;
- fecha/hora de creación y corte server-side.

La renovación mensual se calcula desde la fecha contractual de anclaje, no sumando una cantidad fija de días. Para meses sin día equivalente, se debe fijar una regla determinista antes del DDL (por ejemplo, último día del mes); la regla se conserva por contrato y no cambia períodos ya emitidos.

### 3.3 Impago y gracia

- El vencimiento se evalúa con hora de servidor y calendario de la zona horaria contractual de la plataforma/contrato, que deberá quedar definida.
- La gracia es de siete días corridos completos a partir del vencimiento. El sistema conserva `due_at`, inicio y fin exactos de gracia y el instante efectivo de suspensión.
- Un pago confirmado y aplicado antes de la suspensión evita el bloqueo; un pago parcial solo lo evita si cubre el importe exigible o si una política contractual aprobada permite explícitamente otra condición.
- El pago iniciado, en revisión, rechazado o no conciliado no se considera cobrado.
- La suspensión no cambia la deuda, el período ni la fecha de vencimiento original.

### 3.4 Cancelación

- La cancelación solicitada registra actor, motivo opcional/obligatorio según política final, instante de solicitud y fecha efectiva al fin del período abonado.
- Hasta esa fecha se mantiene el acceso normal, incluso si el usuario solicita cancelar antes.
- La cancelación no revierte pagos ni elimina facturas.
- Si existe un impago que ya agotó la gracia, el estado de acceso será el más restrictivo aplicable; la solicitud de cancelación no restablece escrituras.
- Una cancelación retirada antes de su fecha efectiva requiere una transición explícita autorizada y auditada.
- La renovación automática, la forma de aviso y la política de reembolso quedan sujetas al contrato y revisión legal.

## 4. Facturación SaaS, pagos y aplicaciones

### 4.1 Separación de dominios

Los comprobantes y pagos SaaS se emiten/reciben en nombre de la entidad operadora de NaturalGestion. No pertenecen a la contabilidad operativa del comercio cliente.

La especificación v1 de documentos internos no fiscales del tenant no determina las obligaciones fiscales de la plataforma. La emisión fiscal, jurisdicción, impuestos, numeración y proveedor de facturación SaaS requieren revisión legal/contable específica. No se presume integración con ARCA ni exención de obligaciones.

### 4.2 Entidades y reglas

- `subscription_invoices`: documento de cargo del período, con número/referencia, emisor, destinatario contractual, plan/versión, conceptos, base/impuestos cuando aplique, total, moneda, fechas, estado y snapshot. No se modifica una factura emitida; las correcciones se registran mediante nota/ajuste o documento compensatorio según régimen aplicable.
- `subscription_payments`: hecho de pago recibido por la plataforma, con importe/moneda, fecha, canal/proveedor, referencia externa, estado de confirmación, idempotencia y datos mínimos de conciliación. No guardar datos completos de tarjetas ni secretos del proveedor.
- `subscription_payment_applications`: distribución de un pago a una o varias facturas/cargos SaaS, con importe aplicado, moneda, fecha, actor/proceso y clave idempotente. Un pago puede quedar parcialmente no aplicado; el remanente no se convierte automáticamente en crédito comercial del tenant.
- `subscription_events`: historial append-only de altas, cambios de plan, períodos, pagos, gracia, suspensión, reactivación, cancelación, retención y cierre.
- `subscription_notices`: intención/planificación de avisos de vencimiento, pago, gracia, suspensión, cancelación y retención, con tenant, evento/periodo/factura de origen, tipo, plantilla/versión, fecha prevista, destinatario lógico, estado de preparación e idempotencia. No almacena intentos por canal ni estado del proveedor. Para cada destinatario autorizado, el servicio crea la notificación tenant-scoped en `notifications`; los intentos y resultados por canal se guardan exclusivamente en `notification_deliveries`.
- `subscription_adjustments` (si se habilitan créditos, descuentos o notas): ajustes de plataforma ligados a factura/contrato, con motivo, autorización, moneda y trazabilidad; nunca reutilizar `customer_credit_ledger` del tenant.

### 4.3 Conciliación e idempotencia

- La referencia externa del proveedor debe ser única dentro de la cuenta/entorno del proveedor cuando exista.
- Webhooks y callbacks se verifican criptográficamente y se procesan de forma idempotente.
- La recepción duplicada de un evento no duplica pagos ni aplicaciones.
- Los importes aplicados no pueden superar el pago disponible ni el saldo exigible de la factura, salvo que se registre un remanente explícito con tratamiento contractual definido.
- Una reversión, contracargo o devolución de pago genera evento/ajuste compensatorio; no se borra el pago original.
- La reactivación se decide por el saldo exigible conciliado y la política contractual, nunca por la mera llegada de una notificación del proveedor.
- Los pagos en monedas distintas no se convierten silenciosamente; tipo de cambio, comisiones y diferencias quedan pendientes de política.

### 4.4 Proveedor y medios de pago

No se selecciona pasarela ni medio de pago. El diseño deberá admitir proveedor externo y conciliación sin acoplar el modelo a uno solo. Quedan pendientes: proveedor, métodos aceptados, moneda, comisiones, reembolsos/contracargos, verificación de webhooks, credenciales, sandbox/producción y proceso de conciliación manual de contingencia.

## 5. Control de acceso SaaS

### 5.1 Decisión server-side

Cada solicitud comercial debe validar, además de identidad, membresía, permiso y sucursal:
- suscripción y estado efectivo;
- período contractual vigente;
- gracia y vencimiento calculados con hora de servidor;
- modo de acceso permitido;
- límites y prestaciones de la versión contratada.

La decisión se aplica en endpoints, servicios, workers, procesos batch, exportaciones y accesos directos a datos. No basta con un estado cacheado en la aplicación.

### 5.2 Matriz de acceso por estado

| Estado | Consultar datos autorizados | Exportar datos autorizados | Nuevas operaciones comerciales | Administración de usuarios/configuración |
|---|---:|---:|---:|---:|
| `active` | Sí | Según permiso | Sí | Según permiso |
| `grace_period` | Sí | Según permiso | Sí | Según permiso |
| `suspended_nonpayment` | Sí | Sí | No | Solo acciones necesarias para pago/regularización y recuperación |
| `cancel_at_period_end` | Sí | Según permiso | Sí hasta fecha efectiva | Según permiso hasta fecha efectiva |
| `cancelled_read_only` | Sí | Sí | No | No, salvo exportación/recuperación y gestión contractual |
| `retention_expired` | No por acceso comercial ordinario | No por acceso ordinario; solo proceso excepcional autorizado | No | No |
| `closed` | No | No | No | No |

La consulta/exportación posterior a suspensión o cancelación requiere identidad válida y permisos de lectura/exportación previamente autorizados; no habilita escrituras. La plataforma puede ofrecer un portal contractual separado para pagos y exportación, sin reactivar el tenant.

### 5.3 Roles de plataforma y soporte

- Los roles de plataforma son independientes de roles y membresías de comercio.
- El personal de plataforma puede administrar catálogo de planes, facturación SaaS, suscripciones y soporte contractual.
- Administrar una suscripción no concede acceso a productos, clientes, ventas, saldos, costos ni documentos comerciales del tenant.
- El soporte excepcional a datos comerciales será just-in-time, con motivo, alcance, duración, autorización específica y auditoría de cada lectura/acción sensible. Debe poder revocarse y no ser un permiso permanente.
- Las operaciones de infraestructura, backups y restauración quedan fuera del runtime comercial y usan identidades privilegiadas separadas.

## 6. Android offline y suspensión tardía

### 6.1 Confirmación y gracia offline

- Android puede operar offline hasta 72 horas desde la última confirmación válida de suscripción emitida por servidor.
- La confirmación incluye tenant, estado, instante server-side, vencimiento/gracia aplicable y versión de política; el cliente la conserva protegida y no puede extender su validez modificando el reloj local.
- Agotadas las 72 horas sin revalidación, se bloquean nuevas operaciones offline. Se preservan íntegramente datos locales y cola pendiente.
- La ventana offline no extiende el período contractual ni la gracia por impago. Es una tolerancia de conectividad, no un derecho de acceso adicional.
- La apertura de caja continúa siendo online-only; una sesión previamente confirmada puede operar offline según el alcance aprobado.

### 6.2 Suspensión comunicada tarde

- La fecha efectiva de suspensión la determina el servidor, no la hora en que el dispositivo recibe la notificación.
- Operaciones offline creadas antes de la fecha efectiva pueden enviarse y serán evaluadas por el servidor usando evidencia disponible: confirmación firmada/emitida, secuencia, identificador idempotente, dispositivo, hora local declarada y recepción server-side.
- El reloj local no es autoridad suficiente para demostrar que una operación precede a la suspensión.
- Operaciones con evidencia insuficiente, posterior a la suspensión o contradictoria quedan en revisión/conflicto; no se confirman automáticamente ni se descartan.
- Se preserva la cola completa para resolución autorizada. No se permite eludir la suspensión cambiando reloj, reinstalando o alterando el estado local.
- El servidor conserva la decisión y el motivo de aceptación, rechazo o revisión por operación.

### 6.3 Revalidación

Al recuperar conexión, el dispositivo debe revalidar estado de suscripción, identidad, membresía, permisos, sucursal, caja y cada operación pendiente. Una reactivación confirmada restablece nuevas operaciones online y, tras nueva confirmación válida, la tolerancia offline de 72 horas.

## 7. Retención, exportación y baja definitiva

### 7.1 Ventana de 90 días

Desde la fecha efectiva de cancelación se abre una ventana de 90 días para exportación/recuperación. Se conserva el conjunto de datos del tenant, archivos referenciados y metadatos necesarios para producir exportaciones coherentes.

La ventana:
- no habilita operaciones comerciales;
- no equivale a backup ni sustituye las copias de seguridad;
- no altera la retención indefinida de auditoría ya aprobada ni otras retenciones legales;
- debe informar fecha de inicio, vencimiento, zona horaria y restricciones;
- puede quedar suspendida por litigio, investigación, obligación legal o contractual.

### 7.2 Exportación

La exportación debe ser completa, legible y documentada, con archivos adjuntos cuando corresponda, formatos abiertos y manifiesto de contenido, fechas, zona horaria y checksums. La generación y descarga se autorizan y auditan. No exponer datos de otros tenants ni generar URLs públicas permanentes.

### 7.3 Cierre y eliminación

Al vencer la ventana, un proceso evalúa:
1. obligaciones legales/contractuales y bloqueos de conservación;
2. auditoría y eventos que deban conservarse;
3. pagos/facturas SaaS y documentación de plataforma;
4. archivos, exportaciones y referencias;
5. backups y plazos de expiración de copias.

Solo después de autorización y validación se ejecuta baja definitiva, anonimización o eliminación por lotes, con informe de resultados. Las copias de seguridad vencen según su propia política; no se promete eliminación instantánea de cada bloque físico si sigue dentro de una copia retenida. El procedimiento debe impedir restaurar accidentalmente un tenant eliminado sin reaplicar su estado de baja.

## 8. Backups, PITR y recuperación

### 8.1 Política base ya aprobada

- Copia automática diaria de base de datos.
- PITR con ventana de siete días.
- Retención de copias diarias durante 30 días.
- Archivos y objetos privados incluidos en el plan de respaldo.
- Restauración selectiva por tenant, aislada y autorizada.
- Pruebas periódicas de restauración e integridad.
- Registro/auditoría de solicitante, autorizador, operador, tenant, punto temporal, alcance, resultado y validaciones.
- RPO/RTO cuantitativos, proveedor, región, cifrado y gestión de claves pendientes de selección.

### 8.2 Restauración tenant-level

Una restauración selectiva no debe sobrescribir ni alterar datos de otros comercios. El proceso deberá:
- restaurar en entorno aislado;
- identificar filas, dependencias, archivos y referencias del tenant;
- validar consistencia referencial, integridad de ledgers, secuencias e idempotencia;
- reconciliar el punto temporal con operaciones recibidas después del corte;
- aplicar un plan explícito de reemplazo/merge, sin mezclar silenciosamente estados;
- requerir autorización privilegiada y aprobación según política de infraestructura;
- generar evidencia de pruebas y resultado;
- volver a validar estado de suscripción, cancelación, retención y revocaciones después de restaurar.

La restauración de un tenant no reactiva una suscripción suspendida/cancelada ni revive permisos revocados. La verdad contractual y los eventos de plataforma deben reconciliarse desde un registro de control independiente de la copia restaurada.

### 8.3 Backups de archivos

Base de datos y objetos deben tener estrategia de consistencia temporal. Se conservarán inventario, hash, versión, tenant propietario y referencias. Restaurar metadatos sin el objeto correspondiente (o viceversa) debe detectarse como inconsistencia y generar incidente. Las claves de cifrado y su recuperación deben probarse sin exponerlas en logs.

## 9. Entidades físicas propuestas

Las tablas tenant-scoped incluyen `business_id` y FK compuestas tenant-safe. Las entidades globales de plataforma no deben recibir un `business_id` ficticio.

| Entidad | Ámbito | Responsabilidad / invariantes |
|---|---|---|
| `subscription_plans` | G | Catálogo/versiones globales; formaliza el actual `plans`, sin duplicarlo |
| `subscriptions` | G/H plataforma asociada a tenant | Suscripción contractual autoritativa; `business_id` es referencia, no acceso tenant directo; el comercio consulta proyección por API |
| `subscription_periods` | G/H plataforma | Períodos mensuales, fechas, zona horaria, precio/moneda y snapshot de prestaciones; consulta por API/proyección |
| `subscription_invoices` | G/H de plataforma con tenant contractual | Cargos SaaS, emisor/destinatario, importes, documentos y estados |
| `subscription_payments` | G/H de plataforma con tenant contractual | Pago recibido por la plataforma y conciliación externa |
| `subscription_payment_applications` | G/H de plataforma | Aplicación parcial/total de pagos a facturas SaaS |
| `subscription_events` | G/H plataforma | Historial append-only de transiciones contractuales; lectura limitada por servicio al comercio correspondiente |
| `subscription_notices` | G/X plataforma | Intención y planificación de avisos; la entrega efectiva reutiliza `notifications` y `notification_deliveries` tenant-scoped, sin duplicar canales/proveedor |
| `subscription_access_grants` | G/X plataforma | Grant emitido/revocado por plano de control y entregado por API al dispositivo; no accesible como tabla por el tenant |
| `subscription_retention_jobs` | G/X plataforma | Evaluación y ejecución de ventana de retención/cierre |
| `subscription_retention_events` | G/H plataforma | Evidencia append-only de exportación, bloqueo, retención, anonimización o baja |
| `subscription_adjustments` | G/H opcional | Créditos, descuentos, notas y compensaciones de plataforma, si se aprueban |
| `subscription_backup_jobs` | G/X opcional | Inventario/estado de backup y restauración si no existe ya un catálogo común de jobs |

**Clasificación definida para el diseño:** suscripción, períodos, facturas, pagos, aplicaciones, ajustes y eventos son G/H del plano de control de plataforma, asociados a un `business_id` contractual. Avisos, grants y jobs de retención/backup son G/X. El tenant no consulta ni modifica directamente esas tablas: usa una API/proyección que filtra el comercio y permisos. Los grants se entregan al dispositivo por API. La clasificación no sustituye el DDL, pero ya no queda abierta como decisión conceptual.

### 9.1 Reglas de relaciones

- Una suscripción referencia un comercio y una versión de plan.
- Los períodos pertenecen a una suscripción y no se solapan.
- Cada factura SaaS se vincula al período/contrato que la originó.
- Un pago puede aplicarse a varias facturas; una factura puede recibir varias aplicaciones.
- La suma aplicada no supera el pago confirmado ni el saldo exigible.
- Los eventos no se actualizan ni eliminan; una corrección añade un nuevo evento.
- Los avisos se vinculan a período, factura o transición; su preparación no confirma pagos. La entrega se materializa en `notifications` y `notification_deliveries` tenant-scoped, con una fila por destinatario/canal y sin duplicar estado de entrega en `subscription_notices`.
- Los grants offline tienen tenant/dispositivo, fecha de emisión, expiración máxima, estado y firma/validación verificable; no contienen secretos reutilizables.
- Jobs de retención/restauración tienen claim/idempotencia, estado, alcance y resultado; las ejecuciones concurrentes no duplican acciones.
- No crear una tabla nueva de backup si el inventario técnico ya define un job genérico reutilizable.

## 10. RLS, permisos y auditoría

### 10.1 Separación de acceso

- Catálogo de planes y cuentas de plataforma: solo servicio/roles de plataforma.
- Datos contractuales visibles al comercio: solo su tenant y miembros autorizados.
- Detalles de pagos/facturas SaaS: propietario o membresía con permiso específico de facturación/administración de suscripción.
- Datos de tarjeta, tokens y credenciales del proveedor: nunca accesibles desde RLS comercial ni almacenados en claro.
- Pagos, aplicaciones y eventos de plataforma: escritura solo por servicios confiables y procesos autorizados.
- Backups/restauraciones: fuera del runtime comercial; roles privilegiados separados.
- Soporte: acceso temporal just-in-time, auditado y limitado al caso.

### 10.2 Permisos mínimos

Separar al menos:
- consultar estado/plan/períodos de suscripción;
- consultar facturas y pagos SaaS;
- descargar documentos de facturación SaaS;
- administrar/cambiar plan cuando esté permitido;
- solicitar cancelación y retirar solicitud;
- administrar medios de pago o instrucciones de cobro;
- exportar datos del comercio durante suspensión/cancelación;
- consultar eventos de retención;
- soporte excepcional a datos comerciales;
- solicitar, autorizar y ejecutar restauración (roles de plataforma separados).

El permiso comercial de suscripción no concede permisos de administración de plataforma. Ningún propietario de tenant puede cambiar su propio estado a activo ni crear pagos confirmados.

### 10.3 Auditoría

Registrar: alta y activación; plan/versiones y cambios; facturación; pagos, aplicaciones y conciliación; vencimiento; inicio/fin de gracia; suspensión; reactivación; solicitud/retiro/efectividad de cancelación; exportaciones; acceso de soporte; inicio/fin de retención; bloqueos legales; backup/restauración; anonimización y baja. Guardar actor/servicio, tenant, correlación, hora server-side, estado anterior/nuevo y motivo, sin secretos ni datos de tarjeta.

## 11. Casos de aceptación

1. Un comercio tiene una única suscripción vigente; no se crea otra vigente concurrente.
2. Cada período mensual conserva plan, precio, moneda, zona horaria y prestaciones snapshot.
3. Cambiar el precio del plan no modifica períodos ya iniciados ni facturas emitidas.
4. El vencimiento inicia siete días corridos de gracia y el comercio opera normalmente durante toda esa ventana.
5. Al agotarse la gracia sin pago exigible confirmado, se suspenden escrituras y se mantiene lectura/exportación.
6. Un pago iniciado pero no confirmado no reactiva la cuenta.
7. Un pago confirmado y aplicado regulariza el saldo y permite reactivación server-side según contrato.
8. Cancelar a mitad de período no corta la operación abonada; el acceso normal llega a la fecha efectiva.
9. Desde la fecha efectiva de cancelación se bloquean nuevas operaciones y se habilitan lectura/exportación por 90 días.
10. Al terminar 90 días, la baja no elimina auditoría ni datos sujetos a conservación legal.
11. Un pago SaaS no genera movimiento en caja, fondos, proveedores ni cuenta corriente del tenant.
12. Webhooks duplicados no duplican pagos, aplicaciones ni reactivaciones.
13. Un pago aplicado parcialmente conserva saldo no aplicado sin convertirlo automáticamente en crédito comercial.
14. Un usuario sin permiso de facturación no ve detalles financieros SaaS aunque tenga acceso operativo al comercio.
15. El personal de plataforma no obtiene acceso comercial por administrar una suscripción.
16. Un acceso excepcional de soporte tiene motivo, alcance, duración y auditoría de lecturas/acciones.
17. Un Android con grant vigente puede operar offline dentro de 72 horas desde la confirmación server-side.
18. Vencidas las 72 horas sin revalidación, Android bloquea nuevas operaciones y conserva la cola local.
19. El reloj local alterado no extiende la tolerancia offline ni demuestra por sí solo que una operación precede a la suspensión.
20. Operaciones offline previas con evidencia suficiente se evalúan; posteriores o dudosas quedan en revisión y no se aceptan automáticamente.
21. Suspender/cancelar no elimina datos, archivos, auditoría ni cola pendiente.
22. La exportación de datos respeta tenant, permisos, sucursales, integridad y trazabilidad.
23. Restaurar un tenant no modifica otros tenants ni reactiva permisos/suscripción revocados.
24. Restaurar una copia anterior no revierte el estado contractual autoritativo de plataforma.
25. La restauración valida consistencia entre base y archivos.
26. Jobs de retención, pagos, conciliación y restauración son idempotentes y seguros ante concurrencia.
27. Toda transición de estado y toda acción privilegiada quedan auditadas.

## 12. Pendientes antes del DDL y puesta en producción

- Catálogo definitivo de planes, precios, límites, prestaciones, promociones y período de prueba.
- Entidad legal operadora, jurisdicción, impuestos, facturación fiscal, numeración y documentos correctivos.
- Proveedor de pagos SaaS, medios aceptados, moneda, comisiones, reembolsos, contracargos y conciliación.
- Regla contractual de anclaje mensual para altas en días 29–31 y zona horaria de corte.
- Tratamiento de pagos parciales, remanentes, créditos, descuentos, prorrateos y cambios de plan.
- Plazos de aviso y canales de comunicación contractual.
- Política de reactivación cuando existen varias facturas vencidas o pagos disputados.
- Formatos, alcance, límites y plazo operativo de exportación.
- Política legal de retención, bloqueo, anonimización y eliminación tras 90 días.
- RPO/RTO, proveedor/región, cifrado, claves, pruebas y estrategia de consistencia de archivos.
- Diseño de plano de control, firma/validación de grants offline y protección contra rollback/reloj alterado.
- Catálogo de permisos de plataforma, soporte just-in-time y separación de funciones.
- DDL, índices, FK compuestas, constraints de no solapamiento, RLS, servicios, workers, webhooks, pruebas de concurrencia, seguridad y recuperación.

## 13. Documentos relacionados

- `MODELO_DE_DATOS.md`
- `MATRIZ_ENTIDADES_POSTGRESQL.md`
- `INVENTARIO_FISICO_Y_PERFILES_RLS.md`
- `MATRIZ_ROLES_PERMISOS.md`
- `MATRIZ_POLITICAS_RLS.md`
- `SEGURIDAD_AUTENTICACION_SESIONES_RLS.md`
- `RELEVAMIENTO_IMPORTACIONES_INFORMES_CATALOGO_BACKUPS.md` (si corresponde al nombre definitivo del relevamiento)
- `ROADMAP.md`

**Estado final:** especificación física preliminar. No crea tablas, DDL, políticas RLS ejecutables, pasarela de pago, jobs, procesos de restauración ni funcionalidades en producción.


## 14. Cierre de revisión física relacional

La revisión complementaria [REVISION_FISICA_RELACIONAL_SUSCRIPCIONES_FACTURACION_CONTINUIDAD.md](REVISION_FISICA_RELACIONAL_SUSCRIPCIONES_FACTURACION_CONTINUIDAD.md) precisa las claves candidatas, FK tenant-safe, unicidad temporal, relaciones factura/pago/aplicación, eventos, avisos, grants, retención y restauración. Sus hallazgos SaaS-01 a SaaS-16 forman parte del contrato previo al DDL.

Reglas incorporadas:

- La unicidad de contrato vigente comprende los estados operativos no finalizados: `pending_activation`, `active`, `grace_period`, `suspended_nonpayment` y `cancel_at_period_end`. Los estados terminales históricos no bloquean un contrato futuro.
- Los períodos no se solapan por comercio, incluso si pertenecen a suscripciones diferentes. Se debe aplicar exclusión temporal o serialización transaccional demostrada.
- Toda relación período/factura/pago/aplicación debe demostrar coincidencia de comercio y contrato mediante FK compuestas; los pagos SaaS no ingresan a ledgers del tenant.
- Facturas emitidas y pagos/aplicaciones confirmados son inmutables; sus correcciones se registran mediante eventos y documentos/aplicaciones compensatorias.
- Las referencias externas de pago se hacen únicas por proveedor, cuenta y ambiente. Webhooks se verifican y procesan idempotentemente.
- `subscription_events` se anexa en la misma transacción que la actualización de la proyección autoritativa `subscriptions`.
- Los avisos lógicos se deduplican por evento, tenant, tipo, destinatario y versión; los intentos se registran en `notification_deliveries`.
- Los grants offline se vinculan mediante FK tenant-safe al dispositivo registrado y tienen expiración máxima de 72 horas desde la confirmación server-side.
- Firma del grant y secuencia local no prueban por sí solas el instante absoluto de una operación offline. Sin evidencia temporal confiable, una operación cuya precedencia a la suspensión sea dudosa queda en revisión, no se acepta automáticamente.
- Los jobs de retención usan claim/lease e idempotencia; no duplican un motor general de jobs. La restauración tenant-level se reconcilia siempre contra el plano de control independiente.

La regla mensual para anclajes en días 29–31 queda propuesta técnicamente como conservación del día original y uso del último día disponible en meses cortos; debe quedar formalizada en contrato antes del DDL. Hasta definir política de cambio de moneda, las aplicaciones se realizan solo en la misma moneda. La numeración fiscal, proveedor de pago, RPO/RTO y fuente temporal atestada continúan pendientes de arquitectura/contrato.

Esta sección complementa la especificación física. No constituye DDL ni implementación.


## 12. Matriz de transiciones del ciclo de vida SaaS — 20/12/2026

La [matriz de transiciones del ciclo de vida de suscripciones](MATRIZ_TRANSICIONES_CICLO_VIDA_SUSCRIPCIONES_SAAS_2026-12-20.md) formaliza actores autorizados, precondiciones, efectos contractuales y de acceso, pagos conciliados, cancelación, retención, grants offline, idempotencia, concurrencia, eventos append-only y pruebas de aceptación.

La matriz mantiene separados el estado contractual, el período, la factura, el pago, el acceso y la retención. No define nombres físicos de columnas, proveedor de pago, fiscalidad ni decisiones monetarias pendientes. Es especificación pre-DDL; no hay implementación ni pruebas PostgreSQL y M06 permanece bloqueado.


## 13. Conciliación integral del ciclo SaaS — 20/12/2026

La auditoría [AUDITORIA_CONCILIACION_INTEGRAL_SUSCRIPCIONES_FACTURACION_PAGOS_AVISOS_GRANTS_2026-12-20.md](AUDITORIA_CONCILIACION_INTEGRAL_SUSCRIPCIONES_FACTURACION_PAGOS_AVISOS_GRANTS_2026-12-20.md) y su alineación con la matriz de transiciones precisan:

- Estado principal de servicio y cancelación programada son dimensiones separadas; una suscripción suspendida puede conservar una solicitud de cancelación futura.
- Pago recibido, autenticado, identificado, confirmado, conciliado, aplicado y regularización contractual son etapas distintas.
- Se requiere inbox durable/idempotente para eventos externos; no se fija tabla física hasta verificar reutilización de infraestructura existente.
- Estado documental de factura, saldo de cobranza derivado y estado de suscripción no se fusionan.
- Aviso lógico, notificación por destinatario y entrega por canal mantienen responsabilidades separadas.
- El grant offline no prueba el instante absoluto de creación de una operación. La hora local no basta; la cola se preserva y cada operación se evalúa al sincronizar.
- La regla mensual 29–31 que aparece como propuesta en este documento no está aprobada contractualmente y no debe materializarse en DDL.

Este cierre es documental: no agrega columnas confirmadas, tablas, constraints, workers ni endpoints. Las decisiones monetarias, fiscales, proveedor, evidencia temporal y RLS/grants siguen pendientes; M06 permanece bloqueado.
