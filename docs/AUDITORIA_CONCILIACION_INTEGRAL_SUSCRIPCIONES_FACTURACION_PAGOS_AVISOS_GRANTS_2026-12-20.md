# Auditoría de conciliación integral del ciclo SaaS

**Fecha:** 20/12/2026  
**Estado:** auditoría documental pre-DDL. No es esquema físico aprobado, DDL, implementación ni prueba PostgreSQL.

## 1. Dictamen ejecutivo

Los documentos de suscripciones, continuidad, revisión relacional, auditoría monetaria, seguridad y matriz de transiciones coinciden en sus principios centrales: el contrato pertenece al plano de control; los pagos SaaS no ingresan a ledgers del tenant; el pago pendiente no reactiva; la gracia es de siete días corridos; la cancelación conserva el acceso abonado; la retención es de 90 días; los grants offline duran como máximo 72 horas; los eventos son append-only; los efectos externos se procesan mediante outbox después del commit.

La conciliación detecta siete puntos que deben quedar explícitos antes del DDL: separar cancelación programada del estado de acceso; distinguir las etapas del pago; definir inbox durable para webhooks; separar estado documental de factura y saldo de cobranza; precisar cardinalidad aviso/notificación/entrega; correlacionar grant y operación offline sin presumir prueba temporal; y mantener la regla 29–31 como propuesta no aprobada.

## 2. Estado contractual y cancelación: dimensiones separadas

La cancelación programada y el estado de acceso no deben competir por una sola columna.

- Estado principal de servicio: pending_activation, active, grace_period, suspended_nonpayment, cancelled_read_only, retention_expired y closed.
- Cancelación: intención/orden contractual independiente, con solicitud, actor, fecha efectiva, estado de la solicitud y eventual retiro.
- cancel_at_period_end puede conservarse como etiqueta/proyección de presentación para una suscripción operativa con cancelación programada, pero no debe ser la única fuente de verdad.
- Una suscripción puede estar suspendida por impago y, simultáneamente, tener cancelación programada. La suspensión permanece; la cancelación no habilita escrituras.
- Al alcanzar la fecha efectiva, se pasa a cancelled_read_only y comienza la retención de 90 días, conservando deuda y documentos.
- Retirar cancelación antes de su fecha efectiva revierte solo la intención futura, mediante comando autorizado e idempotente; no borra los eventos anteriores ni regulariza deuda.
- La decisión de acceso se deriva del estado principal, período abonado, deuda/gracia, cancelación efectiva y retención. Prevalece la restricción más severa.

**Ajuste requerido a la matriz:** SUB-09 y SUB-10 deben expresar cambios de la dimensión de cancelación, no transiciones ambiguas del estado principal.

## 3. Períodos, renovación y facturas

- Un período contractual es un intervalo semiabierto [starts_at, ends_at), con hora de servidor y zona contractual explícita.
- Renovar crea un período nuevo; no modifica el anterior.
- La factura base de un período se emite una sola vez. Emitirla no confirma el pago ni habilita por sí solo un nuevo período como pagado.
- Separar estado documental de factura (preparación, emisión y corrección mediante documento tipado) del saldo de cobranza y del estado contractual.
- El saldo exigible deriva del total documental y las aplicaciones/reversiones contabilizadas; no debe ser un valor editable sincronizado manualmente.
- La cobranza puede estar pendiente, parcial o saldada sin modificar la inmutabilidad de la factura emitida.
- La propuesta para anclajes 29–31 (conservar día original y usar último día disponible en meses cortos) sigue sin aprobación contractual. No incorporarla a validaciones físicas.
- Fecha/hora de corte, zona horaria y período inicial siguen bloqueados.

## 4. Pipeline de pago y conciliación

Los términos deben tener significado único:

1. **Evento recibido:** mensaje entrante conservado de forma durable, todavía no confiable.
2. **Evento autenticado:** firma, cuenta, ambiente, emisor y estructura verificados.
3. **Pago identificado:** correlación con referencia de cobro, contrato y comercio esperados.
4. **Pago confirmado por proveedor:** evidencia autoritativa de captura/recepción efectiva, no mero inicio o autorización.
5. **Pago conciliado:** importe, moneda, cuenta/ambiente, referencia y estado cotejados contra fuente autoritativa o conciliación manual autorizada.
6. **Aplicación contabilizada:** importe asignado a factura/cargo exigible, con moneda y límites validados transaccionalmente.
7. **Regularización contractual:** saldo exigible cubierto conforme al contrato y transición server-side registrada.

Solo un pago confirmado, conciliado y aplicado de forma suficiente puede habilitar la reactivación. Un webhook autenticado no equivale por sí solo a dinero recibido; una conciliación tampoco implica que el pago se haya aplicado a la deuda correcta.

### Inbox durable de eventos externos

El diseño necesita un inbox durable de eventos del proveedor o mecanismo equivalente. Debe conservar proveedor, cuenta, ambiente, ID externo, tipo/versionado, recepción server-side, hash del contenido material, resultado de verificación, correlación con pago/contrato, estado de procesamiento, lease/reintentos y resultado terminal.

La clave única debe abarcar proveedor + cuenta + ambiente + ID externo. Mismo ID con hash distinto se pone en conflicto/cuarentena y genera alerta; nunca sobrescribe el evento previo. No se aprueba todavía nombre de tabla: primero se coteja si existe inbox genérico reutilizable. No almacenar secretos ni datos completos de tarjetas.

### Reversos y contracargos

No borrar pagos, aplicaciones ni reactivaciones históricas. Reversos, reembolsos y contracargos son hechos compensatorios tipados, vinculados al original y con evidencia/idempotencia propia. Un evento posterior puede crear deuda exigible nueva y una transición futura de acceso, sin retrotraer el tiempo ni borrar estados previos. El tratamiento comercial/legal de deuda, reembolso parcial, comisión y acceso después del contracargo sigue pendiente.

## 5. Aplicaciones y consistencia monetaria

- Aplicación solo entre pago y factura del mismo comercio contractual y misma moneda, hasta aprobar política multimoneda.
- Importe aplicado positivo; suma de aplicaciones y compensaciones no supera el pago confirmado disponible ni el saldo exigible de la factura.
- Validación agregada concurrente con locks/serialización de pago y factura, orden determinista y transacción atómica.
- Misma clave idempotente + mismo hash devuelve el resultado anterior; mismo identificador + hash distinto se rechaza.
- Remanente queda no aplicado en el plano de control de plataforma; no se asigna automáticamente a otra factura ni se convierte en crédito comercial del tenant.
- Pago, aplicación y hechos internos relacionados se confirman en la misma transacción. Outbox comunica después del commit y no sustituye atomicidad.
- Moneda contractual, precisión, redondeo, impuestos, comisiones y documentos correctivos siguen bloqueando el cierre monetario.

## 6. Eventos, outbox y transacciones

Separar tres capas:
1. **Hechos autoritativos:** pago, aplicación, período, factura emitida, cambio contractual y grant emitido/revocado.
2. **Historial append-only:** eventos de suscripción y auditoría, ligados transaccionalmente a la transición.
3. **Efectos externos/proyecciones:** avisos, email/push, proveedor de pagos, portal y materialización de notificaciones, despachados mediante outbox después del commit.

La transacción que regulariza deuda debe serializar suscripción, pago y facturas afectadas; actualizar proyecciones necesarias; registrar aplicaciones, eventos, idempotencia y outbox en el mismo commit. El orden físico definitivo de locks no queda certificado sin DDL y pruebas concurrentes.

El consumidor de outbox opera al menos una vez, deduplica por evento/destino y conserva secuencia por agregado. No se promete exactly-once extremo a extremo. Un fallo de email/push no revierte una activación, suspensión o cancelación ya confirmada.

## 7. Avisos, notificaciones y entregas

Cardinalidad consolidada:
- Un aviso lógico de plataforma nace de una transición, período, factura o evento contractual.
- Los destinatarios se resuelven con membresías y permisos vigentes al momento de materializar.
- Cada destinatario autorizado recibe como máximo una notificación lógica por aviso/versión.
- Las entregas por canal e intentos se registran separadamente en notification_deliveries.
- Reintentos reutilizan la notificación lógica; no generan avisos ni mensajes duplicados.
- Una persona revocada no recibe avisos futuros por conservar relación histórica.
- La correlación aviso → notificación → entrega debe ser verificable sin dar al tenant acceso directo a tablas G/X.
- Fallar la entrega no modifica vencimiento, gracia, suspensión ni cancelación.

Pendiente: cotejar claves físicas de notifications y notification_deliveries; definir avisos obligatorios por contrato/canal, retención y privacidad.

## 8. Grants offline y sincronización

- Cada grant deriva del estado contractual y de acceso autoritativo server-side; se vincula a tenant, dispositivo, identidad/membresía aplicable, secuencia y versión de política.
- Vigencia máxima de 72 horas desde confirmación válida server-side; no extiende suscripción ni gracia comercial.
- Emisión/revocación deja evento y auditoría; grant revocado/expirado no se reactiva.
- Revocar no borra operaciones pendientes. Al sincronizar, cada comando se evalúa con permisos, dispositivo, estado contractual, integridad, idempotencia y evidencia temporal.
- Firma del grant acredita integridad/origen de la autorización, no el instante absoluto de creación de cada operación offline.
- Reloj local y secuencia monotónica no prueban por sí solos anterioridad a suspensión. Sin evidencia temporal confiable, la operación queda en revisión; no se confirma automáticamente ni se descarta.
- Tras reactivación se emite confirmación/grant nuevo; las operaciones en cola no se aceptan automáticamente por ese solo hecho.

Pendiente: cerrar correlación física grant/dispositivo/operación offline y decidir fuente temporal atestada o proceso de revisión.

## 9. Retención y restauración

- Los 90 días comienzan en la fecha efectiva de cancelación, no en solicitud, suspensión por impago ni fecha de aviso.
- La expiración cambia el acceso a retention_expired; no ordena borrado automático si hay obligación o legal hold.
- Backup diario, PITR de siete días y retención de 30 días son una política separada.
- Restauración tenant-level no revierte estado contractual, pagos conciliados, cancelación, legal hold ni grants revocados; debe reconciliarse con el plano de control independiente.
- Cierre definitivo requiere autorización, ausencia de bloqueos, tratamiento de auditoría/facturación y ejecución idempotente con evidencia.

## 10. Bloqueantes antes del DDL

1. Moneda contractual de plataforma, precisión, redondeo, fiscalidad, emisor y numeración.
2. Proveedor/cuenta/ambiente; semántica de captura, conciliación, reembolsos y contracargos.
3. Regla contractual de anclaje mensual 29–31, período inicial, vencimiento y zona horaria.
4. Inbox durable de eventos externos, firma, idempotencia, reintentos, eventos fuera de orden y retención.
5. Entidad/relación de intención de cancelación separada del estado de acceso.
6. Claves y cardinalidades de avisos → notificaciones → entregas.
7. Correlación grant/dispositivo/operación offline y evidencia temporal.
8. Matriz de locks SaaS y pruebas concurrentes PostgreSQL.
9. Roles/grants/RLS/funciones y proyecciones del plano de control.
10. Legal hold, retención documental y cierre definitivo.

## 11. Pruebas de aceptación propuestas (no ejecutadas)

- Cancelación en estado suspendido registra intención sin rehabilitar escrituras; retiro antes de fecha efectiva es idempotente.
- Factura emitida no cambia al recibir pagos; saldo deriva de aplicaciones y compensaciones.
- Webhook duplicado produce un solo pago/aplicación; mismo ID con hash distinto queda en conflicto.
- Evento no autenticado o con cuenta/ambiente/importe/moneda/referencia discordantes no confirma pago.
- Pago confirmado pero no conciliado no reactiva; pago conciliado pero no aplicado tampoco reactiva.
- Aplicaciones concurrentes no exceden pago disponible ni saldo exigible.
- Contracargo conserva pago/aplicación/reactivación originales y genera compensación auditable.
- Fallo de notificación no revierte transición; reintento no duplica aviso lógico.
- Grant expirado/revocado no autoriza nuevas operaciones; cola se conserva y cada comando obtiene decisión.
- Restauración no revierte contrato, pagos, legal hold ni revocaciones.
- Ningún pago SaaS crea movimiento financiero en el tenant.

## 12. Resolución documental

Se recomienda adoptar la separación entre estado principal e intención de cancelación; la taxonomía de etapas de pago; un inbox idempotente sin fijar tabla física hasta cotejar reutilización; saldo de factura derivado; aviso, notificación y entrega como capas distintas; y grant offline como autorización temporal, no prueba temporal absoluta. La regla 29–31 permanece propuesta pendiente.

**Dictamen:** conciliación documental avanzada, pero las decisiones comerciales, legales, monetarias, temporales y físicas enumeradas siguen abiertas. No se creó DDL, no se modificó PostgreSQL, no se implementaron servicios/webhooks/workers/grants ni se ejecutaron pruebas. M06 permanece bloqueado.
