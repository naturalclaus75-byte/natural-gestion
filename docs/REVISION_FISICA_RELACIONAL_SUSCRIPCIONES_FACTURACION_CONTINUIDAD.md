# Revisión física relacional — suscripciones SaaS, facturación y continuidad operativa

**Fecha:** 18 de diciembre de 2026.  
**Estado:** revisión documental de cierre relacional; no es DDL ejecutable ni prueba PostgreSQL.  
**Alcance:** catálogo y versiones de planes, suscripciones por comercio, períodos, facturas SaaS, pagos, aplicaciones, ajustes, eventos, avisos, grants offline, retención, backups y restauración tenant-level.  
**Fuentes:** diccionario físico de suscripciones SaaS y continuidad, matriz maestra de 193 entidades, inventario RLS, matriz de relaciones, arquitectura, reglas operativas, modelo de datos y documentos de seguridad/sincronización.

## 1. Dictamen

La separación conceptual es correcta: las suscripciones, períodos, facturas, pagos y aplicaciones son datos del plano de control de plataforma (G/H); avisos, grants y jobs son G/X; las notificaciones y entregas se materializan en el tenant por un servicio confiable. Los cobros SaaS no deben ingresar a cajas, fondos, proveedores, cuentas corrientes ni ledgers comerciales del tenant.

El diccionario funcional contiene las decisiones esenciales de acceso, gracia, cancelación, retención, backup y continuidad offline. Sin embargo, todavía no alcanza cierre físico: no define claves candidatas completas, no demuestra todas las correspondencias entre tenant, suscripción, período, factura, pago y dispositivo, no cierra los invariantes agregados de aplicaciones, y deja ambigua la prueba temporal de operaciones offline cuando una suspensión ocurre mientras el dispositivo está desconectado.

Esta revisión no agrega entidades a las 193 existentes ni elige proveedor de pagos, proveedor de infraestructura o régimen fiscal. Establece las relaciones y controles que deben cerrarse antes del DDL, separando los bloqueantes técnicos de las decisiones contractuales/legales aún pendientes.

## 2. Principios de integridad del plano de control

1. G/H de plataforma no significa tenant-owned: `business_id` es referencia contractual, no habilita RLS comercial ni acceso directo del tenant a tablas de control.
2. Una suscripción pertenece a un comercio, no a una sucursal. No puede haber dos contratos operativos vigentes superpuestos para el mismo comercio.
3. La historia de contratos, períodos, facturas, pagos, aplicaciones y eventos se conserva. No se reemplazan ni borran hechos financieros.
4. Una FK válida no concede acceso: identidad, membresía, permiso, alcance y estado contractual se validan por servicio confiable.
5. Los pagos de plataforma no se mezclan con pagos de clientes/proveedores, caja, fondos ni créditos comerciales.
6. El estado contractual autoritativo y su historial no pueden restaurarse hacia atrás al restaurar datos del tenant.
7. Toda operación de cobro, aplicación, transición, aviso, grant, exportación, retención o restauración debe ser idempotente y segura ante concurrencia.
8. Toda fecha de corte, vencimiento, suspensión y decisión de acceso se calcula o valida en servidor, con zona horaria contractual explícita.

## 3. Claves candidatas y unicidad

| Entidad | Claves candidatas / unicidad requerida |
|---|---|
| `subscription_plans` | PK `(id)`; UNIQUE `(plan_code,version)`; UNIQUE `(id,version)` si las referencias snapshot requieren ambas |
| `subscriptions` | PK `(id)`; UNIQUE `(business_id,id)`; índice único parcial por `business_id` para contratos operativos no finalizados |
| `subscription_periods` | PK `(id)`; UNIQUE `(subscription_id,id)`; UNIQUE `(business_id,id)`; UNIQUE `(subscription_id,period_number)`; no solapamiento por comercio |
| `subscription_invoices` | PK `(id)`; UNIQUE `(business_id,id)`; UNIQUE `(issuer_id,series,document_number)`; UNIQUE por factura base del período/tipo |
| `subscription_payments` | PK `(id)`; UNIQUE `(business_id,id)`; UNIQUE `(provider_account_id,environment,external_payment_id)` cuando exista; UNIQUE por clave idempotente |
| `subscription_payment_applications` | PK `(id)`; UNIQUE `(business_id,id)`; UNIQUE `(business_id,idempotency_key)`; UNIQUE parcial por referencia de aplicación/reversión externa |
| `subscription_adjustments` | PK `(id)`; UNIQUE `(business_id,id)`; UNIQUE por referencia/tipo de documento correctivo cuando corresponda |
| `subscription_events` | PK `(id)`; UNIQUE `(business_id,id)`; UNIQUE por idempotency key; secuencia única por suscripción |
| `subscription_notices` | PK `(id)`; UNIQUE por evento origen + tenant + tipo + destinatario lógico + versión |
| `subscription_access_grants` | PK `(id)`; UNIQUE `(business_id,id)` para FK tenant-safe; UNIQUE `(business_id,device_id,grant_sequence)`; identificador/nonce único |
| `subscription_retention_jobs` | PK `(id)`; UNIQUE parcial por tenant + tipo + ventana/objetivo mientras exista ejecución activa |
| `subscription_retention_events` | PK `(id)`; UNIQUE por idempotency key y secuencia del expediente/tenant |
| `subscription_backup_jobs` | Reutilizar motor general de jobs si ya existe; si se conserva como entidad, UNIQUE por alcance + punto temporal + tipo de backup/restauración |

Las claves exactas de emisor, cuenta de proveedor, ambiente, destinatario lógico y secuencia deben definirse como columnas físicas en el diccionario antes del DDL. No se debe declarar una UNIQUE sobre una referencia externa sin incluir la cuenta y el ambiente cuando el proveedor los distingue.

## 4. Relaciones tenant-safe y cardinalidades

### 4.1 Planes, contratos y períodos

- `subscriptions.business_id` referencia `businesses(id)` como relación contractual de plataforma.
- `subscriptions.plan_id` referencia una versión publicada e inmutable de `subscription_plans`; no debe apuntar a un registro mutable cuyo precio/prestaciones cambien sin versionado.
- `subscription_periods` referencia `subscriptions` y la versión exacta de plan contratada. La FK debe demostrar que el plan snapshot pertenece al período/contrato correspondiente.
- `subscription_periods.business_id`, cuando se almacene como columna redundante para FK tenant-safe, debe coincidir con `subscriptions.business_id` mediante FK compuesta.
- La suscripción puede tener muchos períodos históricos, pero como máximo un período vigente en el instante actual.
- Los períodos son intervalos semiabiertos `[starts_at,ends_at)`, con `starts_at < ends_at`. No se solapan entre sí para el mismo comercio, incluso si por un error se intentaran asociar a dos suscripciones distintas.
- No basta un índice único sobre estado `active`: los estados `active`, `grace_period`, `suspended_nonpayment` y `cancel_at_period_end` representan el contrato actual y deben quedar bajo una unicidad parcial común por comercio. `cancelled_read_only` y estados terminales pueden conservarse históricamente sin bloquear un contrato posterior.
- El cierre del contrato anterior y el alta del siguiente se realizan bajo bloqueo del comercio/contrato, sin intervalo de doble vigencia.

### 4.2 Facturas y documentos SaaS

- Cada factura referencia el comercio contractual, la suscripción y el período que originó el cargo.
- La tupla `(business_id,subscription_id,period_id)` debe probar que el período pertenece a esa suscripción y comercio; no se admiten FKs independientes que permitan combinar un período de otro contrato.
- La factura conserva emisor legal, destinatario, moneda, importes, impuestos cuando correspondan, conceptos, plan/versionado, fecha de emisión, vencimiento y snapshots.
- La numeración se garantiza por emisor + punto/serie + tipo + número, según el régimen que se defina; no usar UNIQUE global solo por número.
- La factura base de un período se emite una sola vez. Notas de crédito, débito y ajustes son documentos compensatorios tipados y vinculados a la factura/documento de origen; no se reescribe una factura emitida.
- Una factura puede recibir varias aplicaciones parciales; su saldo se calcula desde total exigible y aplicaciones/reversiones contabilizadas, no desde un valor editable.
- Si se permiten cargos fuera del ciclo mensual, cada concepto debe tener origen/idempotencia propios y no crear una segunda factura base accidental.

### 4.3 Pagos y aplicaciones

- Cada pago se asocia a un comercio/contrato y a una cuenta/ambiente de proveedor, o a una referencia de cobro manual autorizada. No mezclar pagos de tenants distintos en una misma aplicación.
- La referencia externa se hace única por proveedor, cuenta y ambiente; el evento webhook conserva su identificador de origen y hash/verificación, sin guardar secretos.
- `subscription_payment_applications` referencia pago y factura del mismo comercio mediante FK compuestas con `business_id`.
- Si la moneda de pago difiere de la factura, la aplicación no se realiza silenciosamente: requiere tipo de cambio, fecha, fuente, comisión y diferencia contabilizados conforme a política aprobada. Hasta definir esa política, solo se aceptan aplicaciones en la misma moneda.
- `amount_applied > 0`; moneda coincide con factura y pago; la suma aplicada no supera el importe confirmado del pago ni el saldo exigible de la factura.
- Los remanentes de pago quedan como no aplicados en la cuenta contractual de plataforma. No se convierten en crédito del tenant ni se aplican a otro comercio.
- La aplicación, el cambio de saldo y el evento contractual se confirman atómicamente. Locks de pago y facturas, ordenados de forma determinista, evitan sobreaplicaciones concurrentes.
- Una devolución, contracargo o reversión de pago genera eventos y aplicaciones compensatorias vinculadas al asiento original. No se modifica ni elimina la aplicación contabilizada.
- El pago parcial no evita la suspensión salvo que cubra toda la deuda exigible o exista una política contractual explícita aprobada; el criterio se calcula server-side.

### 4.4 Ajustes y conciliación

- `subscription_adjustments` se utiliza solo si se aprueba el mecanismo de créditos, descuentos, notas o compensaciones de plataforma. Si no se habilita, no se simula mediante importes negativos libres en facturas o pagos.
- Cada ajuste debe indicar tipo, moneda, importe, motivo, actor/autorizador, documento afectado y evento compensatorio. UNIQUE de referencia externa o idempotencia impide duplicarlo.
- Una corrección no puede cambiar retroactivamente el precio snapshot del período; crea un ajuste nuevo o un documento correctivo conforme al régimen legal.
- Conciliación de proveedor debe distinguir: pago iniciado, pendiente, confirmado, rechazado, revertido, contracargado y conciliación manual. Un webhook recibido no implica pago confirmado sin validación de firma, cuenta, ambiente, importe, moneda y referencia.

## 5. Eventos y transición del estado contractual

- `subscriptions` conserva la proyección autoritativa del estado actual; `subscription_events` es el historial append-only de cada transición. Ambas escrituras se confirman en una transacción.
- Cada evento conserva suscripción, comercio, tipo, estado anterior/nuevo, instante efectivo, instante de registro server-side, actor humano o principal de servicio, origen, correlación, clave idempotente y motivo.
- La FK del evento demuestra que `business_id` coincide con la suscripción. El actor de plataforma no se representa como UUID humano ficticio: debe ser usuario de plataforma o principal de servicio tipado.
- Las transiciones válidas se modelan explícitamente; no se permite saltar de `pending_activation` a `active` por un callback no verificado ni de `suspended_nonpayment` a `active` por un pago iniciado.
- La fecha efectiva de suspensión es un hecho de servidor inmutable. La hora de entrega de la notificación al dispositivo no la desplaza.
- El cambio de plan, precio o prestaciones se aplica al próximo período permitido y no reescribe snapshots históricos.
- La reactivación requiere deuda exigible conciliada y validación del contrato; se registra evento y nuevo estado de acceso. Si hay pago disputado o reversión posterior, se aplica la política contractual mediante nuevo evento, no borrando la reactivación previa.
- El cierre definitivo requiere completar retención, bloqueos legales y procedimiento autorizado. No se infiere automáticamente por haber transcurrido 90 días.

## 6. Avisos SaaS y materialización en notificaciones tenant

- `subscription_notices` registra la intención de avisar, su evento de origen, tipo, versión de plantilla, fecha prevista y destinatario lógico. No duplica estado del proveedor ni intentos por canal.
- La unicidad debe impedir más de un aviso lógico para el mismo evento/tenant/tipo/destinatario/versión, permitiendo reintento de entrega sobre el mismo aviso.
- La materialización en `notifications` se realiza una vez por destinatario autorizado; `notification_deliveries` registra cada canal/intento/resultado y tiene idempotencia por notificación + destinatario + canal + secuencia de intento.
- La notificación materializada debe conservar referencia verificable al aviso de plataforma y tenant correspondiente, mediante una FK compuesta o correlación opaca validada por servicio. Nunca debe habilitar acceso directo desde RLS tenant a `subscription_notices`.
- La resolución de destinatarios consulta membresías vigentes y permisos actuales en el momento de materializar. Una persona revocada no recibe avisos posteriores por el solo hecho de haber sido destinataria histórica.
- Los avisos contractuales críticos (vencimiento, suspensión, cancelación y retención) deben conservar fecha prevista, fecha de materialización, canal y resultado. La ausencia de entrega no modifica vencimiento ni suspensión.
- Preferencias de notificación del usuario pueden controlar canales no obligatorios, pero no alteran el estado contractual ni deben suprimir avisos legalmente obligatorios. La política de canales y plazos queda pendiente de contrato.

## 7. Grants offline y vinculación con dispositivos

- `subscription_access_grants` referencia un comercio y un dispositivo registrado; la FK compuesta debe demostrar que el dispositivo está vinculado a ese mismo comercio mediante `business_device_registrations`.
- Cuando se conserve `user_id` o `membership_id` en el grant, debe demostrarse su correspondencia con el dispositivo y la membresía del mismo tenant. No se concede un grant a un dispositivo revocado ni a un usuario sin membresía vigente.
- Cada grant contiene identificador único, secuencia, instante de emisión server-side, instante máximo de expiración, versión de política, estado contractual observado, alcance de operaciones permitido y firma verificable. No contiene secretos reutilizables.
- La expiración del grant no supera 72 horas desde la confirmación válida del servidor. Esta tolerancia no extiende la fecha contractual ni el período de gracia por impago.
- Revocación de dispositivo, membresía o grant se evalúa server-side al sincronizar. El dispositivo no puede autorrevocar ni extender un grant.
- El grant debe estar vinculado al cursor/dispositivo y a la versión de la política offline; los reintentos no pueden emitir múltiples grants activos con secuencias contradictorias.
- Una nueva confirmación de estado genera grant/versión posterior y deja trazabilidad de la anterior; los grants expirados/revocados son históricos y no se reactivan.

### 7.1 Límite probatorio de la operación offline

La hora del dispositivo, una firma del grant y una secuencia local prueban integridad/origen y orden relativo, pero por sí solas no prueban el instante absoluto en que se creó una venta offline. Por lo tanto:

1. El servidor conserva para cada operación su hora local declarada, secuencia monotónica, grant asociado, firma/huella de payload, dispositivo, recepción server-side y decisión.
2. Si se adopta una fuente de tiempo confiable/atestada en hardware, debe documentarse qué garantiza y cómo se verifica; no presumir que Android ofrece una marca temporal inviolable en todos los dispositivos.
3. Si no existe evidencia temporal confiable que ubique la operación antes de la suspensión efectiva, la operación queda en revisión y no se confirma automáticamente.
4. Operaciones cuya evidencia válida demuestra que son anteriores a la suspensión pueden continuar las restantes validaciones de negocio; operaciones posteriores no se confirman como operaciones comerciales ordinarias.
5. La recepción tardía de una notificación no desplaza la fecha efectiva de suspensión. No se confía exclusivamente en reloj local, reinstalación, secuencia o grant vigente.
6. La decisión por operación es atómica, idempotente y auditable; no se descarta la cola ni se aplican efectos parciales.

Este punto es un bloqueo de diseño para prometer aceptación automática de operaciones offline durante una suspensión que ocurrió mientras el dispositivo estaba desconectado.

## 8. Retención, exportaciones y baja

- `subscription_retention_jobs` pertenece a G/X. Cada job referencia tenant/contrato y tipo de tarea; claim, lease, heartbeat, reintentos y estado terminal se controlan en servidor.
- Debe existir una sola ejecución activa por tenant + tipo + ventana/objetivo. Un worker caído puede ser recuperado al vencer lease; el reintento continúa el mismo trabajo lógico sin repetir eliminaciones/exportaciones.
- `subscription_retention_events` es append-only y registra transición, fecha de corte, política/version, actor/worker, autorización, bloqueos legales, alcance, resultado y correlación.
- La ventana de 90 días comienza en la fecha efectiva de cancelación, no en la fecha de solicitud ni en la fecha de recepción de un aviso. Se conservan los datos necesarios para exportación y recuperación.
- La expiración de 90 días no dispara borrado automático si existe obligación legal, contractual, litigio, investigación o hold. El hold debe tener fuente, responsable, fecha y revisión.
- Exportación completa conserva manifiesto, checksums, versión del formato, zona horaria, rango temporal, archivos asociados y auditoría de generación/descarga. La URL de descarga es temporal, autenticada y no pública.
- Cierre, anonimización o purga se ejecutan por lotes idempotentes, con precondiciones verificadas y evidencia de lo procesado. No se borran pagos/facturas de plataforma sujetos a conservación.
- Un tenant en `retention_expired` no tiene acceso comercial ordinario; solo proceso excepcional autorizado. `closed` requiere cierre efectivo y no es sinónimo de vencimiento de la ventana.

## 9. Backups, restauración y verdad contractual

- La política aprobada sigue siendo: backup diario de base, PITR de siete días, retención de 30 días, archivos incluidos, restauración tenant-level autorizada y pruebas periódicas.
- `subscription_backup_jobs` es opcional y no debe duplicar un motor general de jobs. Si se conserva, referencia el job/ejecución de infraestructura y no almacena credenciales ni secretos.
- La restauración tenant-level debe ejecutarse primero en un entorno aislado; extraer/conciliar únicamente filas del tenant y sus dependencias, manteniendo intactos los demás tenants.
- Base y objetos se restauran desde un manifiesto de consistencia temporal que vincula snapshot, versiones, hashes, referencias y corte. Restaurar metadatos sin objeto o viceversa genera inconsistencia/incidente.
- La restauración conserva secuencias, FK, idempotencia y ledgers; cualquier merge/reemplazo debe definirse y aprobarse antes de producción. No se mezclan silenciosamente operaciones posteriores al corte.
- La verdad contractual (suscripción, pagos confirmados, suspensión, cancelación, retención y grants revocados) proviene del plano de control independiente. Después de restaurar un tenant se vuelve a consultar esa verdad y se aplica la política actual.
- Restaurar una copia antigua nunca reactiva suscripción, usuarios, membresías, permisos, dispositivos o grants revocados.
- La identidad que solicita, autoriza y ejecuta una restauración debe estar separada según la política de privilegios; todas las lecturas sensibles del staging y resultados se auditan.
- RPO/RTO, proveedor, región, cifrado, custodia/recuperación de claves y pruebas cuantitativas permanecen pendientes de infraestructura.

## 10. RLS, autorización y segregación de funciones

| Familia | Ámbito | Acceso |
|---|---|---|
| `subscription_plans` | G | Lectura publicable limitada; escritura plataforma/migración |
| `subscriptions`, períodos, facturas, pagos, aplicaciones, ajustes y eventos | G/H plataforma | Servicios de control; tenant solo por API/proyección filtrada |
| `subscription_notices`, grants y jobs | G/X plataforma | Workers/servicios privilegiados; no lectura directa tenant |
| `notifications`, `notification_deliveries` materializadas | X/T | RLS tenant y permiso del destinatario; no exponen tablas de control |
| Jobs/backups/restauración | G/X infraestructura | Identidades separadas; fuera del runtime comercial |

Reglas:
- No asignar `business_id` ficticio a eventos globales ni aplicar RLS tenant genérica a las tablas G/H.
- Runtime comercial no tiene SELECT/INSERT/UPDATE/DELETE directo sobre tablas de control. La API/proyección solo devuelve datos del comercio autenticado y los campos permitidos.
- Los servicios de plataforma usan credenciales separadas, privilegio mínimo, contexto explícito y auditoría. No comparten credenciales con runtime comercial.
- Administrar suscripciones no otorga acceso a productos, clientes, ventas, saldos, costos ni archivos del tenant.
- Soporte a datos comerciales es just-in-time, temporal, aprobado, limitado y auditado; no se obtiene por un rol de facturación SaaS.
- No guardar datos completos de tarjetas, tokens secretos ni claves de proveedor en tablas de negocio o auditoría.
- Pruebas de aislamiento deben demostrar que un tenant no puede consultar, modificar ni inferir datos contractuales/financieros de otro.

## 11. Invariantes transaccionales y concurrencia

1. Alta: crear comercio/contrato inicial/período y evento mediante operación de onboarding coordinada; no dejar contrato parcial visible.
2. Renovación: bloquear suscripción/comercio; crear un único período y factura base; snapshot de plan/precio; registrar evento y aviso lógico una sola vez.
3. Cambio de plan: bloquear contrato; programar para período permitido; no reescribir períodos/facturas ya emitidos.
4. Pago: validar proveedor/cuenta/ambiente, firma, referencia, importe y moneda; insertar una sola vez por clave y referencia externa.
5. Aplicación: bloquear pago y facturas en orden determinista; validar moneda y saldos disponibles; insertar aplicaciones y evento en una transacción.
6. Suspensión: comparar deuda exigible conciliada con corte de gracia; cambiar estado y anexar evento de forma atómica con instante efectivo server-side.
7. Reactivación: bloquear contrato; recalcular deuda exigible y pagos aplicados; reactivar solo si cumple política; evento y estado en una transacción.
8. Cancelación: registrar solicitud y fecha efectiva; mantener acceso hasta fin abonado; retirada de cancelación antes de la fecha efectiva requiere transición autorizada y auditada.
9. Aviso: insertar intención con clave idempotente; resolver destinatarios autorizados; materializar notificación; entregas por canal con su propia idempotencia.
10. Grant: emitir secuencia posterior firmada, expiración ≤72 h y vínculo al dispositivo/tenant vigente.
11. Retención: claim de job con lease; evaluar holds; exportar/purgar por lotes idempotentes; anexar eventos y resultado.
12. Restauración: bloquear expediente, aislar staging, reconciliar con plano de control y aplicar decisión autorizada; nunca reactivar por snapshot restaurado.
13. Todas las operaciones reintentables: misma clave y mismo payload devuelven el resultado original; misma clave con payload distinto genera conflicto.

## 12. Casos de aceptación

1. Dos suscripciones operativas concurrentes del mismo comercio: rechazo, incluso si una está en gracia o cancel_at_period_end.
2. Suscripciones históricas finalizadas pueden conservarse y un contrato nuevo puede comenzar sin solapar períodos.
3. Dos períodos del mismo comercio no se solapan, aunque pertenezcan a distintas suscripciones.
4. Período con plan/versionado de otro contrato o comercio: rechazo.
5. Cambio de precio/plan no modifica períodos ni facturas emitidas.
6. Reintento de renovación no duplica período, factura, evento ni aviso.
7. Dos facturas base para el mismo período: rechazo.
8. Número de factura duplicado dentro de emisor/serie/tipo: rechazo.
9. Pago externo duplicado para la misma cuenta/ambiente: rechazo idempotente.
10. Webhook con firma, cuenta, ambiente, importe o moneda inválidos: no confirma pago.
11. Aplicación que combina pago y factura de distintos comercios: rechazo por FK compuesta.
12. Aplicaciones concurrentes que superan pago disponible o saldo de factura: no pueden confirmarse.
13. Pago parcial no evita suspensión si no cubre la deuda exigible y no existe política aprobada de excepción.
14. Pago iniciado o pendiente no reactiva la suscripción.
15. Pago confirmado y aplicado regulariza la deuda según política y reactiva solo mediante servicio de control.
16. Reversión/contracargo agrega compensación y no borra el pago ni la aplicación originales.
17. Pago SaaS no genera cash_movement, fund_movement, supplier_payment ni customer_credit_ledger.
18. Aviso repetido para el mismo evento/destinatario/versión no duplica notificación; reintentar canal no duplica aviso.
19. Miembro revocado no recibe avisos nuevos por conservar una asignación histórica.
20. Grant de dispositivo de otro tenant o dispositivo revocado: rechazo.
21. Grant no puede extenderse más allá de 72 horas ni alterar vigencia contractual.
22. Operación offline con evidencia temporal insuficiente ante suspensión: revisión, no aceptación automática.
23. Operación offline demostrablemente anterior a suspensión sigue validaciones ordinarias sin saltarlas.
24. Suspensión efectiva no se desplaza por aviso tardío ni por reloj local.
25. Dos workers no ejecutan simultáneamente la misma purga/exportación lógica.
26. Hold legal impide purga aun después de 90 días.
27. Exportación contiene manifiesto/checksums y solo datos del tenant autorizado.
28. Restaurar tenant no cambia ningún otro tenant ni estado del plano de control.
29. Restaurar backup anterior no reactiva contrato, permisos, dispositivos ni grants revocados.
30. Restauración con objetos faltantes o hashes inválidos se detiene y genera incidencia.
31. Runtime tenant no puede consultar ni modificar tablas G/H/G/X del plano de control.
32. Toda transición contractual y acción privilegiada deja evento append-only con actor/principal y hora de servidor.

## 13. Hallazgos y acciones previas al DDL

| ID | Hallazgo | Acción de cierre |
|---|---|---|
| SaaS-01 | No hay clave candidata detallada para plan/versionado | UNIQUE por código+versión; FK a versión inmutable |
| SaaS-02 | “Una suscripción vigente” no define el conjunto de estados que bloquea otra | UNIQUE parcial por comercio para todos los estados contractuales no finalizados |
| SaaS-03 | No se impide solapamiento de períodos entre suscripciones distintas del mismo comercio | Exclusión temporal por business_id o serialización probada |
| SaaS-04 | FK de período/factura no demuestra coincidencia contrato-comercio | FK compuestas tenant-safe y claves candidatas |
| SaaS-05 | Numeración de factura solo “referencia única” sin emisor/serie/tipo | Clave única documental por emisor/serie/tipo/número |
| SaaS-06 | Referencia externa de pago no incluye cuenta/ambiente del proveedor | UNIQUE por proveedor/cuenta/ambiente/referencia |
| SaaS-07 | Aplicaciones no detallan FK compuestas ni moneda/sumas concurrentes | FK pago-factura tenant-safe; locks, CHECK y constraint trigger/transacción |
| SaaS-08 | Reversiones/contracargos no tienen contrato relacional completo | Aplicaciones/eventos compensatorios tipados e idempotentes |
| SaaS-09 | Estado actual y eventos no declaran atomicidad explícita | Proyección y evento append-only en la misma transacción |
| SaaS-10 | Aviso lógico y notificación materializada no declaran vínculo/idempotencia completa | Correlación tenant-safe; UNIQUE aviso/destinatario/versión y entrega por canal |
| SaaS-11 | Grant no declara FK de correspondencia tenant-dispositivo-membresía | FK compuesta a business_device_registrations y expiración ≤72 h |
| SaaS-12 | Firma/secuencia/grant no prueban por sí solos hora absoluta de una operación offline | Definir fuente de tiempo confiable; sin evidencia suficiente, revisión obligatoria |
| SaaS-13 | Jobs de retención/restauración pueden duplicarse por workers concurrentes | Claim/lease, UNIQUE parcial de job activo e idempotencia por lote |
| SaaS-14 | Backups dedicados pueden duplicar el motor general de jobs | Reutilizar jobs comunes; mantener tabla opcional solo con FK al job real |
| SaaS-15 | Restauración puede revertir estado contractual si se restaura junto con datos tenant | Plano de control independiente y reconciliación posterior obligatoria |
| SaaS-16 | Retención de 90 días puede interpretarse como borrado automático | Hold legal/contractual, autorización, purga por lotes y eventos append-only |

## 14. Pendientes de arquitectura, contrato e infraestructura

1. Proveedor/cuenta de pagos, medios aceptados, webhooks, conciliación manual, comisiones, contracargos y reembolsos.
2. Entidad legal operadora, jurisdicción, impuestos, régimen y numeración fiscal de la plataforma; revisión legal/contable específica.
3. Catálogo de planes, precios, límites, prestaciones, promociones, prueba gratuita y política de prorrateo.
4. Regla de anclaje mensual para altas en días 29–31 y zona horaria contractual. Propuesta técnica: conservar el día de anclaje original y usar el último día del mes cuando no exista ese día, sin derivar el siguiente ciclo desde el día ajustado.
5. Tratamiento de pagos en monedas distintas; hasta resolverlo, aplicaciones solo en la misma moneda.
6. Política de pago parcial, remanentes, créditos de plataforma y ajustes.
7. Plazos/canales obligatorios de avisos contractuales.
8. Fuente temporal confiable y alcance de atestación para operaciones Android offline; si no existe, los casos ambiguos quedan en revisión.
9. RPO/RTO, proveedor/región, cifrado, custodia de claves y pruebas cuantitativas.
10. Estrategia de backup/restore de base compartida y objetos con manifiesto de consistencia.
11. Definición de funciones/roles de plataforma y segregación de soporte, facturación, seguridad e infraestructura.
12. DDL, índices, FK, exclusiones temporales, triggers/servicios transaccionales, RLS efectivo y pruebas PostgreSQL.

## 15. Conclusión

El modelo de suscripción SaaS puede conservarse sin agregar entidades, siempre que se cierren las claves compuestas, la unicidad temporal, las aplicaciones financieras, la correlación de avisos y grants, y la idempotencia de procesos. El mayor riesgo técnico es aceptar una operación offline como anterior a una suspensión basándose únicamente en reloj local, firma del grant o secuencia; esa evidencia no acredita por sí sola tiempo absoluto.

La restauración tenant-level también necesita una frontera estricta: el estado contractual y las revocaciones viven en el plano de control independiente y siempre prevalecen sobre una copia restaurada del tenant.

Esta revisión es documental. No se creó DDL, migración, tabla PostgreSQL, pasarela de pagos, servicio, worker, API ni código de aplicación. No se ejecutaron pruebas SQL. No se modificó Natural Claus.
