# Matriz de transiciones del ciclo de vida de suscripciones SaaS

**Fecha:** 20/12/2026  
**Estado:** especificación funcional y de control pre-DDL. No es máquina de estados ejecutable, DDL, API ni prueba PostgreSQL.  
**Ámbito:** plano de control de NaturalGestion; suscripción mensual por comercio, períodos, facturación, pagos, acceso SaaS, offline y retención.

## 1. Criterios normativos

Esta matriz complementa, y no reemplaza, el diccionario físico de suscripciones y continuidad ni el cierre de seguridad del plano de control. Se mantienen separadas:
- estado contractual de la suscripción;
- estado de cada período;
- estado documental de la factura;
- estado de recepción/conciliación del pago;
- estado de acceso efectivo y grants offline;
- estado de retención/cierre del tenant.

No se debe inferir un estado a partir de otro sin una regla explícita. Un pago pendiente no equivale a pago conciliado; una factura emitida no prueba cobro; una cancelación solicitada no suspende antes del fin del período abonado; la ventana offline no extiende el contrato.

La hora de servidor y los registros autoritativos del plano de control determinan las transiciones temporales. Toda transición confirmada genera un evento append-only; las proyecciones de estado pueden actualizarse, pero no sustituyen la historia.

## 2. Estados y modos de acceso

| Estado | Significado | Acceso comercial |
|---|---|---|
| `pending_activation` | Alta aceptada administrativamente, aún no habilitada | Sin escrituras; portal de alta/pago |
| `active` | Período vigente sin impago que haya agotado gracia | Operación normal |
| `grace_period` | Vencimiento impago dentro de 7 días corridos de gracia | Operación normal |
| `suspended_nonpayment` | Gracia agotada sin regularización suficiente | Solo lectura/exportación autorizada; sin nuevas operaciones |
| `cancel_at_period_end` | Cancelación solicitada, aún dentro del período abonado | Operación normal hasta fecha efectiva, salvo suspensión por impago |
| `cancelled_read_only` | Cancelación efectiva | Solo lectura/exportación por 90 días |
| `retention_expired` | Ventana de 90 días vencida | Sin acceso comercial ordinario; procesos excepcionales autorizados |
| `closed` | Cierre definitivo autorizado y verificado | Sin acceso |

El acceso efectivo se calcula considerando todas las restricciones aplicables. Si coinciden cancelación pendiente e impago con gracia agotada, prevalece el modo más restrictivo: la cancelación no rehabilita escrituras.

## 3. Matriz de transiciones

| ID | Origen → destino | Actor/servicio autorizado | Condición y validaciones | Efectos obligatorios |
|---|---|---|---|---|
| SUB-01 | inexistente → `pending_activation` | Servicio de contratación; operador de plataforma solo por flujo autorizado | Comercio identificado; plan publicado/versionado; aceptación contractual; no existe otra suscripción operativa superpuesta | Crear contrato y evento de alta; congelar versión y condiciones aceptadas; iniciar flujo de primer período/factura según política |
| SUB-02 | `pending_activation` → `active` | Servicio de activación de plataforma | Alta válida; período inicial definido; requisito de primer pago satisfecho si el contrato lo exige; validación server-side | Activar período; emitir confirmación de acceso; generar evento y outbox/notificaciones; emitir grant offline solo tras decisión de acceso |
| SUB-03 | `pending_activation` → permanece | Servicio de pagos/conciliación | Pago ausente, pendiente, rechazado, no verificado o no conciliado | No habilitar escrituras ni grant offline; conservar estado de pago y evidencia; permitir reintento idempotente |
| SUB-04 | `active` → `grace_period` | Worker de vencimientos / servicio contractual | Vencimiento alcanzado según calendario/instante contractual y saldo exigible no regularizado | Registrar vencimiento, inicio/fin de gracia y evento; conservar operación normal durante los siete días corridos; programar avisos |
| SUB-05 | `grace_period` → `active` | Servicio de conciliación y suscripciones | Pago conciliado/aplicado cubre deuda exigible conforme política; validación server-side | Registrar aplicaciones; cerrar mora exigible; confirmar acceso; emitir evento y renovar confirmación/grant offline |
| SUB-06 | `grace_period` → `suspended_nonpayment` | Worker contractual de plataforma | Fin de gracia alcanzado y deuda exigible sigue sin regularizarse | Cambiar acceso server-side a solo lectura/exportación; revocar/invalidar grants para nuevas operaciones; conservar cola offline; emitir evento/avisos |
| SUB-07 | `suspended_nonpayment` → `active` | Servicio de conciliación y suscripciones | Pago conciliado y aplicado que regulariza toda la deuda exigible; no basta comprobante del cliente, webhook sin verificar ni pago pendiente | Reactivar server-side; emitir confirmación nueva; habilitar escrituras; grants nuevos solo después de la revalidación del dispositivo |
| SUB-08 | `active` → `active` + cancelación programada | Titular/usuario con permiso contractual; portal autenticado | Identidad y permiso verificados; período abonado y fecha efectiva calculados; solicitud idempotente | Registrar intención de cancelación, actor, fecha y evento; mantener operación normal hasta fin abonado; desactivar renovación futura según contrato |
| SUB-09 | `grace_period` → `grace_period` + cancelación programada | Titular/usuario con permiso contractual | Solicitud válida; cancelación no elimina deuda ni cambia vencimiento/gracia | Registrar intención futura; conservar modo normal mientras siga la gracia; si se agota, aplicar SUB-06 sin borrar la cancelación programada |
| SUB-10 | `suspended_nonpayment` → `suspended_nonpayment` + cancelación programada | Titular/usuario con permiso contractual | Solicitud válida; contrato y deuda conservados | Registrar intención de cancelación en dimensión independiente; mantener solo lectura/exportación; no borrar deuda ni acortar retención |
| SUB-11 | Cancelación programada → cancelación retirada; estado principal sin cambio | Titular/usuario autorizado | Solicitud retirada antes de fecha efectiva; identidad, permiso y contrato vigentes | Registrar evento compensatorio; conservar solicitud original; reponer renovación solo según condiciones contractuales confirmadas; no rehabilitar una suscripción suspendida |
| SUB-12 | `active` o `grace_period` + cancelación programada → `cancelled_read_only` | Worker contractual de plataforma | Fecha efectiva de cancelación alcanzada; no existe renovación/continuación válida | Cerrar acceso de escritura; iniciar retención de 90 días; preservar datos, auditoría y cola offline; evento y avisos |
| SUB-13 | `suspended_nonpayment` + cancelación programada → `cancelled_read_only` | Worker contractual de plataforma | Fecha efectiva de cancelación alcanzada; conservar deuda y documentos | Mantener solo lectura/exportación e iniciar retención; no convertir cancelación en pago ni condonar saldo |
| SUB-14 | `cancelled_read_only` → `retention_expired` | Worker de retención | 90 días corridos desde cancelación efectiva; cálculo temporal server-side; evaluación de obligaciones y bloqueos | Deshabilitar acceso ordinario; conservar evidencia y datos bajo legal hold; generar expediente de retención y evento |
| SUB-15 | `retention_expired` → `retention_expired` (bloqueo) | Servicio legal/retención autorizado | Obligación legal/contractual, auditoría o litigio vigente | Registrar motivo, alcance, autoridad y revisión; impedir eliminación alcanzada por el bloqueo; reevaluación explícita |
| SUB-16 | `retention_expired` → `closed` | Servicio de retención con autorización independiente | No hay obligación ni legal hold; exportación/recuperación cumplida o vencida; dependencias/archivos/backups tratados; aprobación y verificación | Ejecutar plan aprobado de anonimización/eliminación; preservar registros que deban sobrevivir; emitir resultado verificable y evento final |
| SUB-17 | `closed` → cualquier estado operativo | No permitido como transición ordinaria | Una reapertura comercial requiere nuevo contrato/alta y revisión de identidad/retención; nunca resucitar el contrato cerrado | Crear nueva suscripción vinculada por referencia histórica, sin reescribir la anterior |

## 4. Cambios de plan y renovación

1. La renovación crea un nuevo período contractual; no modifica el período anterior ni su snapshot.
2. La renovación automática solo se ejecuta si la autorización/mandato contractual está vigente y la versión/condiciones aplicables fueron comunicadas según contrato.
3. Un cambio de plan solicitado se registra como intención/orden con actor, plan/version destino, vigencia prevista y consentimiento requerido. Se aplica en el siguiente período permitido, salvo que una política de prorrateo aprobada defina otro tratamiento.
4. El cambio no reescribe facturas, pagos, límites ni prestaciones de períodos pasados.
5. Si el nuevo período no puede facturarse o cobrarse, se aplica el flujo de vencimiento y gracia; no se inventa una extensión.
6. La publicación de una versión de plan no cambia contratos existentes por sí sola.

**Pendiente de decisión:** prorrateo por cambio intra-período, fecha/hora efectiva del cambio y política de comunicación/aceptación de aumento de precio.

## 5. Estados de factura y pago: separación obligatoria

Los estados documentales y monetarios no se fusionan con los estados de suscripción.

### 5.1 Factura

La factura sigue su propio ciclo: preparación → emisión/inmutabilidad → cancelación/corrección solo mediante documento compensatorio tipado cuando la normativa lo permita. La factura emitida no se edita para reflejar pagos, contracargos o cambios posteriores.

### 5.2 Pago

Como mínimo, el proceso debe distinguir:
- iniciado/pendiente de proveedor;
- recibido y verificado;
- conciliado;
- rechazado/fallido;
- reversado/reembolsado/contracargado, con evidencia compensatoria.

Estos rótulos son estados funcionales de proceso, no nombres de columnas aprobados. Solo un pago verificado y conciliado, aplicado correctamente, puede participar en la regularización que habilita SUB-05 o SUB-07.

Un webhook duplicado, fuera de orden o reintentado no puede duplicar el pago, aplicación, notificación ni transición. El estado final debe derivarse de evidencia del proveedor y conciliación, no del orden de llegada de mensajes.

## 6. Contrato de ejecución de cada transición

Toda transición debe ejecutarse como comando de dominio autenticado, no como actualización libre de estado.

1. **Autenticación y autoridad:** identificar actor humano o servicio; validar rol de plataforma/contrato, alcance y permiso. El tenant no puede autoasignarse estado contractual ni confirmar su pago.
2. **Precondición:** leer estado y versión vigente del contrato/período; validar transición permitida y fechas con reloj de servidor.
3. **Consistencia monetaria:** cuando corresponda, comprobar moneda, importe, saldo exigible, aplicaciones y conciliación dentro de una operación serializada. No comparar ni compensar monedas distintas sin política aprobada.
4. **Concurrencia:** bloquear/serializar por suscripción y por los documentos/pagos afectados; aplicar control optimista de versión o mecanismo equivalente. Dos workers no pueden emitir períodos duplicados ni aplicar un pago dos veces.
5. **Atomicidad:** persistir cambio de proyección, evento append-only, clave idempotente y outbox en la misma transacción de dominio. La entrega externa ocurre después del commit.
6. **Idempotencia:** clave estable por comando/evento/proveedor y ámbito de plataforma; mismo identificador + mismo hash devuelve resultado previo; mismo identificador + hash distinto se rechaza como conflicto y se audita.
7. **Auditoría:** registrar actor/servicio, instante server-side, estado previo/nuevo, causa, contrato/período, correlación, clave idempotente, hash de datos materiales y resultado. No guardar secretos ni payloads sensibles innecesarios.
8. **Reintentos:** reintentar fallos transitorios con backoff y límites; errores de regla/conflicto no se convierten en éxito. Mensajes agotados van a dead-letter con alerta y recuperación idempotente.
9. **Notificaciones:** crear intención/outbox solo tras commit; deduplicar por transición, destinatario, canal y versión de plantilla. El fallo de envío no revierte el contrato.
10. **Seguridad:** las escrituras se realizan por servicios privilegiados segregados del runtime comercial. RLS no sustituye GRANT/REVOKE, ownership ni controles de función/vista.

## 7. Offline, grants y operaciones pendientes

- El grant offline es una autorización temporal derivada del estado server-side, con vigencia máxima de 72 horas desde la última confirmación válida del servidor.
- El grant no puede prolongar el contrato, gracia comercial ni estado de acceso; el cliente no puede renovar su propia vigencia.
- Tras 72 horas sin revalidación se bloquean nuevas operaciones locales, pero se preserva la cola.
- Ante suspensión/cancelación, el servidor invalida grants para nuevas escrituras en cuanto recibe la transición; no depende de que cada dispositivo esté conectado.
- Las operaciones en cola se evalúan individualmente al sincronizar. La hora local no demuestra anterioridad a suspensión. Se conserva evidencia y se acepta, rechaza o deja en revisión conforme al contrato de sincronización y evidencia temporal.
- Reactivar la suscripción no confirma automáticamente operaciones pendientes; cada comando sigue sujeto a idempotencia, permisos, integridad y conciliación.
- Una restauración tenant-level nunca revierte el estado contractual ni restaura grants revocados: el control de plataforma se reconcilia desde su fuente autoritativa.

## 8. Retención, restauración y cierre

- El plazo de 90 días comienza en la fecha efectiva de cancelación, no en la fecha de solicitud.
- La expiración de la ventana bloquea acceso comercial ordinario, pero no autoriza por sí sola borrar datos sujetos a conservación.
- La transición a `closed` requiere legal hold ausente, revisión de retención de auditoría/facturación, manifiesto de objetos y exportación, tratamiento de backups y aprobación.
- La eliminación/anonimización debe ser por lotes idempotentes, registrando alcance, conteos, errores y evidencia. No se borra historia financiera de plataforma que deba conservarse.
- Tras cualquier restore, reconciliar contratos, cancelaciones, pagos, membresías, permisos, dispositivos y revocaciones desde fuentes de control autoritativas.

## 9. Avisos y eventos mínimos

Los nombres siguientes son tipos conceptuales, no valores ENUM ni columnas físicas aprobadas:
- `subscription.created`, `subscription.activated`;
- `period.opened`, `period.renewal_due`, `period.invoiced`;
- `payment.pending`, `payment.verified`, `payment.reconciled`, `payment.failed`, `payment.reversed`;
- `subscription.grace_started`, `subscription.reactivated`, `subscription.suspended`;
- `subscription.cancellation_requested`, `subscription.cancellation_withdrawn`, `subscription.cancelled`;
- `subscription.retention_started`, `subscription.retention_expired`, `subscription.legal_hold_applied`, `subscription.closed`;
- `subscription.plan_change_scheduled`, `subscription.plan_changed`;
- `offline.grant_issued`, `offline.grant_revoked`, `offline.operation_reviewed`.

Cada evento debe incluir identificador único, tipo/versionado, suscripción y comercio asociados, secuencia autoritativa, instante de servidor, actor/servicio, clave idempotente, correlación, hash del contenido material y referencias tipadas al período/documento afectado. No duplicar importes monetarios en eventos de estado si la fuente financiera tipada ya conserva el hecho.

## 10. Decisiones que permanecen abiertas

No se inventan ni se cierran por inferencia:
1. Instante exacto de inicio/fin de los siete días de gracia respecto del vencimiento y zona horaria contractual.
2. Definición operacional de pago conciliado, fuentes de evidencia y tratamiento de conciliación manual.
3. Anclaje mensual para días 29–31 y período inicial.
4. Proveedor de pagos, cuenta/ambiente, firma de webhook, política de reintentos y mensajes fuera de orden.
5. Moneda contractual de plataforma, precisión, redondeo, impuestos, emisor legal, numeración y documentos correctivos.
6. Reembolsos, contracargos, reversos, comisiones y deuda resultante después de la reactivación.
7. Política de saldo no aplicado/remanente de pagos.
8. Evidencia temporal verificable para resolver operaciones offline previas/posteriores a suspensión; el reloj local no es suficiente.
9. RPO/RTO, proveedor/región, cifrado y custodia/recuperación de claves.
10. Criterios legales de conservación, anonimización y eliminación por categoría documental.

## 11. Pruebas de aceptación requeridas (no ejecutadas)

- Cada transición permitida se acepta una sola vez; cada transición no permitida falla sin efectos parciales.
- Dos workers concurrentes no generan períodos, facturas, aplicaciones ni eventos duplicados.
- Pago pendiente, rechazado, sin firma válida o no conciliado nunca reactiva.
- Pago conciliado aplicado a la deuda exigible permite reactivar una vez.
- Pago parcial insuficiente no elimina suspensión ni evita su inicio, salvo política aprobada.
- La gracia conserva operación normal durante el intervalo contractual exacto; al agotarse, no admite escrituras.
- Cancelar no corta acceso antes del fin abonado; retirar cancelación antes de la fecha efectiva conserva evento original y registra compensación.
- Impago prevalece sobre cancelación programada al calcular acceso.
- Cancelación efectiva abre 90 días de solo lectura/exportación; no habilita escritura.
- Legal hold impide eliminación aunque los 90 días hayan vencido.
- Restauración no revierte suspensión, cancelación, cierre, permisos ni revocaciones.
- Grant offline no supera 72 horas ni se extiende con reloj local.
- Cola offline se preserva y cada operación obtiene decisión explícita al sincronizar.
- Reintentos de webhook/outbox/worker no duplican efectos; mismo idempotency key con hash distinto genera conflicto.
- Eventos, auditoría y outbox se confirman atómicamente; falla de notificación no revierte transición.
- Ningún flujo SaaS crea movimientos en cajas, fondos o cuentas corrientes del tenant.

## 12. Dictamen

La matriz completa la especificación funcional de estados y operaciones del ciclo SaaS y define el contrato lógico de ejecución, idempotencia, concurrencia, auditoría, outbox y pruebas. No certifica el modelo físico, no decide las cuestiones monetarias/fiscales/proveedor pendientes y no habilita implementación.

**Resultado:** cierre documental de la matriz de transiciones; cierre físico y ejecutable pendiente. No se creó DDL, no se modificó PostgreSQL, no se implementaron workers/API/webhooks/grants y no se ejecutaron pruebas. M06 permanece bloqueado.


## 13. Conciliación integral y precisión de dimensiones — 20/12/2026

La auditoría [AUDITORIA_CONCILIACION_INTEGRAL_SUSCRIPCIONES_FACTURACION_PAGOS_AVISOS_GRANTS_2026-12-20.md](AUDITORIA_CONCILIACION_INTEGRAL_SUSCRIPCIONES_FACTURACION_PAGOS_AVISOS_GRANTS_2026-12-20.md) precisa las siguientes reglas:

- El estado principal de servicio y la intención de cancelación son dimensiones independientes. Una suscripción puede permanecer en `suspended_nonpayment` y tener cancelación programada. SUB-09/SUB-10 representan el registro/cambio de esa intención; no deben forzar una transición de estado principal ni habilitar escrituras.
- `cancel_at_period_end` puede ser una proyección de presentación, pero no la única fuente de verdad. El acceso efectivo se deriva de estado principal, período abonado, deuda/gracia, cancelación efectiva y retención.
- El pipeline de pago distingue evento recibido, autenticado, pago identificado, confirmado por proveedor, conciliado, aplicado y regularización contractual. Solo pago confirmado, conciliado y aplicado de forma suficiente puede reactivar.
- Un inbox durable idempotente para eventos externos es requisito. Su entidad física se definirá después de verificar si existe infraestructura genérica reutilizable.
- Factura emitida, saldo exigible derivado y estado contractual son dimensiones separadas. Aplicaciones y compensaciones no reescriben la factura.
- Aviso lógico, notificación por destinatario y entrega por canal son capas distintas; fallo de entrega no altera contrato.
- Grant offline acredita autorización temporal e integridad, no tiempo absoluto de creación de una operación. Se preserva la cola y la decisión se toma por operación al sincronizar.
- La regla de anclaje mensual 29–31 documentada en continuidad es propuesta no aprobada; permanece bloqueada para DDL.

La auditoría es documental. No define columnas SQL ni crea tablas, inbox, workers o servicios; M06 permanece bloqueado.


## 14. Comandos tenant y autoridad de plataforma — 20/12/2026

La matriz [MATRIZ_COMANDOS_CONTRACTUALES_SAAS_Y_AUTORIZACION_PREIMPLEMENTACION_2026-12-20.md](MATRIZ_COMANDOS_CONTRACTUALES_SAAS_Y_AUTORIZACION_PREIMPLEMENTACION_2026-12-20.md) enlaza cada solicitud comercial con el permiso canónico existente y el servicio de plataforma responsable.

- Cancelación solicitada y retirada se ejecutan como comandos autenticados del tenant, bajo `subscription.cancel.request` y `subscription.cancel.withdraw`, conservando la intención como dimensión separada del estado principal.
- Cambio de plan solo se solicita con `subscription.plan.change_request`; no se aplica hasta aprobar fecha efectiva, comunicación y prorrateo.
- Consulta, descarga, administración de instrucción de pago y exportación usan permisos propios separados; la lectura no implica descarga ni exportación.
- Renovación, confirmación/conciliación de pago, suspensión/reactivación, cancelación efectiva y retención permanecen bajo servicios de plataforma, no bajo permisos tenant.
- El catálogo no contiene aún permiso específico para presentar una solicitud formal de revisión de discrepancia de pago; no se reutiliza un permiso de plataforma ni uno de lectura para simular esa capacidad.
- Se conserva `second_actor_conditional` de la matriz de segregación existente y se exige evaluar la versión de política aplicable, sin imponer aprobación doble universal por inferencia.

Esta precisión no cambia las transiciones SUB-01 a SUB-17 ni cierra las decisiones comerciales/calendario pendientes. No hay endpoints ni ejecución PostgreSQL; M06 permanece bloqueado.
