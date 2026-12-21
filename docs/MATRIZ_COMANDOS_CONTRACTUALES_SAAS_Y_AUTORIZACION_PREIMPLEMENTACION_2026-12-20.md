# Matriz de comandos contractuales SaaS y autorización — preimplementación

**Fecha:** 20/12/2026  
**Estado:** especificación lógica de comandos y permisos existentes; no crea permisos, endpoints ni servicios.  
**Fuentes cotejadas:** catálogo atómico, matriz de segregación, matriz de ciclo de vida, contrato de proyección comercial y cierre de seguridad del plano de control.

## 1. Objetivo y regla de autoridad

Esta matriz define qué puede solicitar un usuario del comercio, qué debe ejecutar la plataforma y qué queda reservado al plano de control. No agrega códigos de permiso ni modifica las clases de segregación existentes.

La autorización comercial se resuelve sobre la membresía autenticada, roles vigentes, alcance de comercio y estado contractual. El identificador de comercio aportado por el cliente nunca es autoridad. La suscripción es propiedad contractual del plano de control: un usuario tenant puede consultar y presentar solicitudes permitidas, pero no alterar su estado, períodos, cargos, pagos, conciliación, grants ni retención.

Los comandos son operaciones de dominio, no endpoints ni escrituras SQL directas. Toda ejecución debe validar estado/versión, idempotencia, concurrencia, actor, precondiciones temporales server-side y auditoría.

## 2. Matriz de comandos y permisos

| Comando lógico | Actor iniciador | Permiso tenant existente | Ejecutor/autoridad final | Efecto permitido |
|---|---|---|---|---|
| Consultar resumen de suscripción, plan, período, facturas y pagos propios | Usuario autenticado del comercio | `subscription.read_own` | Servicio de proyección SaaS | Lectura de datos propios; no concede escritura ni descarga |
| Descargar documento SaaS propio | Usuario autenticado del comercio | `subscription.documents.download_own` | Servicio documental/plataforma | Acceso temporal y auditado al documento propio |
| Solicitar cambio de plan | Usuario autorizado del comercio | `subscription.plan.change_request` | Servicio de contratación/plataforma | Registrar solicitud/intención; no modifica inmediatamente el plan ni el período |
| Solicitar cancelación al fin del período abonado | Usuario autorizado del comercio | `subscription.cancel.request` | Servicio de suscripciones/plataforma | Registrar intención y fecha efectiva calculada server-side; no cancelar inmediatamente |
| Retirar cancelación programada | Usuario autorizado del comercio | `subscription.cancel.withdraw` | Servicio de suscripciones/plataforma | Registrar retirada antes de la fecha efectiva; no borrar solicitud original ni saldar deuda |
| Administrar instrucciones/medio de pago propio | Usuario autorizado del comercio | `subscription.payment_method.manage_own` | Adaptador neutral/plataforma | Crear o actualizar una referencia/instrucción permitida; nunca exponer secretos del proveedor |
| Exportar datos propios de NaturalGestion | Usuario autorizado del comercio | `subscription.data.export_own` | Servicio de exportación | Solicitar/descargar exportación propia, sujeto al estado contractual y alcance autorizado |
| Solicitar revisión de una discrepancia de pago propio | Usuario autorizado del comercio | `subscription.payment_review.request_own` | Servicio de casos de soporte; resolución por personal/servicio de plataforma segregado | Registrar caso y evidencia propia; no altera estado de pago, conciliación ni suscripción |
| Activar suscripción inicial | Servicio de contratación/plataforma | No aplica; nunca permiso tenant | Servicio de suscripciones | Transición SUB-02 tras precondiciones contractuales y de pago |
| Abrir período y renovar | Worker/servicio contractual | No aplica; nunca permiso tenant | Servicio de suscripciones | Crear período nuevo y cargo según política aprobada |
| Confirmar, conciliar y aplicar pago SaaS | Servicio de pagos/conciliación | No aplica; nunca permiso tenant | Servicio de pagos/conciliación | Registrar hechos y aplicaciones con evidencia; tenant no puede forzar el resultado |
| Suspender/reactivar por impago | Worker/servicio contractual | No aplica; nunca permiso tenant | Servicio de suscripciones | Aplicar SUB-04 a SUB-07 según deuda, gracia, confirmación, conciliación y aplicación |
| Aplicar cambio de plan aceptado | Servicio contractual | No aplica como ejecución tenant | Servicio de suscripciones | Aplicar según vigencia y política comercial aprobadas |
| Cancelar efectivamente, iniciar retención y cerrar | Worker/servicio contractual/retención | No aplica; nunca permiso tenant | Servicio de suscripciones/retención | Aplicar SUB-12 a SUB-16 con sus precondiciones |
| Administrar planes, contratos, conciliación, suspensión y retención | Operador/servicio de plataforma con privilegios segregados | Ninguno; permisos `platform.*` excluidos del catálogo tenant | Servicios de plataforma separados | Operación privilegiada según GRANT/REVOKE, RLS y segregación aún por materializar |

## 3. Mapeo a códigos canónicos existentes

Se reutilizan sin alias ni comodines:

- `subscription.read_own`: consulta de estado, plan, períodos, facturas y pagos propios.
- `subscription.documents.download_own`: descarga documental propia.
- `subscription.plan.change_request`: solicitud de cambio de plan.
- `subscription.cancel.request`: solicitud de cancelación.
- `subscription.cancel.withdraw`: retiro de solicitud antes de fecha efectiva.
- `subscription.payment_method.manage_own`: administración de instrucciones/medios propios sin acceso a secretos.
- `subscription.data.export_own`: exportación de datos propios.
- `platform.plans.manage`, `platform.subscriptions.manage`, `platform.billing.reconcile`, `platform.suspensions.manage` y `platform.retention.manage`: capacidades exclusivas del plano de control.

Se incorpora únicamente `subscription.payment_review.request_own` al catálogo para presentar una solicitud sobre un pago propio. No se crean permisos para resolver, conciliar o aprobar pagos tenant; tampoco `subscription.payment.review`, `subscription.change.approve` ni `subscription.cancel.approve`. La falta de permiso para solicitar revisión de discrepancia se registra como brecha de catálogo, no se cubre indebidamente con un permiso de lectura ni con un permiso de plataforma.

## 4. Segregación y límites de los permisos

La matriz de segregación clasifica `subscription.cancel.request`, `subscription.cancel.withdraw`, `subscription.payment_method.manage_own` y `subscription.data.export_own` como `second_actor_conditional`. Se conserva esa clasificación exacta: no se interpreta como aprobación doble universal ni se rebaja a `none`.

Antes de ejecutar cualquiera de estos comandos, el servicio debe resolver la política versionada aplicable, su regla y disparadores. Cuando la política exija segundo actor:
1. La aprobación debe existir antes de la ejecución.
2. El aprobador debe ser distinto del solicitante y del ejecutor.
3. La aprobación queda vinculada a acción, recurso, versión de política/regla, hash de datos materiales, alcance y vencimiento.
4. La aprobación es de uso único y se consume atómicamente con la operación.
5. No se permite autoaprobación, aprobación posterior ni reutilización para otro recurso/datos.

Para comandos cuya segregación no exige aprobación adicional en forma general, siguen vigentes autenticación, permiso específico, alcance, auditoría y cualquier política de dominio aplicable. La clasificación `second_actor_conditional` exige evaluar la política; no autoriza saltársela.

## 5. Contratos específicos de comandos

### 5.1 Solicitud de cambio de plan

Entrada lógica mínima: identificador opaco de la suscripción resuelto desde la membresía, plan/version destino elegible, aceptación explícita de las condiciones mostradas, clave idempotente y versión esperada de la proyección.

Validaciones:
- el actor tiene `subscription.plan.change_request`;
- el plan/version está publicado y disponible para contratación;
- el comercio es titular de la suscripción según contexto server-side;
- se presenta el precio/condiciones vigentes sin recalcular ni inferir impuestos;
- la solicitud no modifica el período actual ni sus snapshots;
- el servicio registra actor, instante server-side, versión solicitada y consentimiento.

El efecto temporal y económico sigue pendiente: aplicación en próximo período versus cambio intra-período/prorrateo, fecha efectiva y comunicación de aumentos. Hasta su aprobación, el comando solo registra solicitud; no crea cargo, documento, devolución ni prorrateo.

### 5.2 Solicitud y retiro de cancelación

La solicitud usa `subscription.cancel.request` y registra una intención separada del estado principal. La fecha efectiva se calcula desde el período abonado con calendario contractual server-side; el cliente no puede suministrarla como autoridad.

La solicitud:
- no cancela inmediatamente el acceso;
- no elimina deuda, facturas ni pagos;
- no cambia una suspensión por impago;
- no acorta el plazo de retención;
- desactiva renovación futura conforme al contrato cuando la solicitud queda confirmada.

El retiro usa `subscription.cancel.withdraw`, solo antes de la fecha efectiva y mientras la suscripción siga siendo recuperable. Registra un evento nuevo y conserva el evento de solicitud. No reactiva una suscripción suspendida ni regulariza saldos. La reposición de renovación requiere validar condiciones y consentimiento vigentes.

### 5.3 Medio/instrucción de pago propio

`subscription.payment_method.manage_own` permite gestionar únicamente la relación/instrucción propia que el futuro proveedor soporte. La capa neutral no revela tokens, credenciales, PAN, CVV ni identificadores externos innecesarios. No permite confirmar un pago, conciliarlo, cambiar importes, alterar factura ni forzar reactivación.

Hasta elegir proveedor, se especifica solo el puerto neutral; no se definen SDK, API, campos, tokenización, autenticación reforzada ni UX específica.

### 5.4 Descarga y exportación

Descarga documental SaaS exige `subscription.documents.download_own`. Exportación de datos del comercio exige `subscription.data.export_own` y se ejecuta por el servicio de exportación sujeto a estado contractual, política de retención, alcance y permisos de datos correspondientes.

Ninguno de esos permisos se deriva de `subscription.read_own`. Los artefactos deben ser tenant-scoped, con acceso temporal, auditoría, expiración y revocación; TTL y mecanismo físico quedan pendientes. La exportación permitida en suspensión/cancelación es solo lectura y no habilita nuevas operaciones.

### 5.5 Revisión de discrepancia de pago

El catálogo actual permite consultar pagos propios con `subscription.read_own`, pero no contiene un permiso atómico para presentar/gestionar una solicitud formal de revisión. No se reutiliza `platform.billing.reconcile`: es exclusivo de plataforma y habilita conciliación, no una petición del comercio.

Hasta resolver el código y el flujo de soporte, la interfaz puede mostrar información de pago y canales generales de contacto ya aprobados, pero no se debe representar una solicitud formal como registrada ni habilitar una mutación sin permiso específico. Este punto queda marcado como brecha para decisión de catálogo.

## 6. Comandos internos de plataforma

Los comandos internos no heredan permisos tenant ni se exponen al cliente:

- **Alta/activación:** validar aceptación, unicidad contractual, plan/version y período inicial.
- **Renovación:** worker crea un período nuevo; no modifica el anterior. Calendario 29–31, zona horaria y período inicial siguen bloqueados.
- **Conciliación:** validar evento autenticado, pago confirmado, moneda/importe/referencia y aplicación suficiente; el proveedor permanece abstracto.
- **Suspensión/reactivación:** servicio aplica gracia de siete días corridos y solo reactiva con pago confirmado, conciliado y aplicado suficientemente.
- **Cancelación efectiva:** worker aplica fecha contractual y cambia acceso a solo lectura/exportación.
- **Retención/cierre:** proceso segregado evalúa 90 días, legal hold, exportación, obligaciones y backups; no elimina por el solo vencimiento del plazo.

Los nombres `platform.*` del catálogo identifican capacidades, no autorizan que un único proceso monolítico acumule todos los privilegios. La separación efectiva por credenciales/roles de servicio y funciones debe verificarse contra el esquema real.

## 7. Sobre de ejecución común

Cada comando debe recibir datos mínimos y no confiar en atributos de autorización enviados por el cliente. El sobre lógico incluye:
- clave idempotente y hash canónico del comando;
- referencia opaca del recurso;
- versión esperada para control optimista;
- consentimiento/aceptación explícita cuando cambian condiciones contractuales;
- datos estrictamente necesarios para la acción.

El servicio resuelve actor, membresía, tenant, permisos, política de segregación, estado contractual y tiempo desde fuentes server-side.

En una transacción atómica se consumen aprobaciones aplicables, se registra el hecho/evento append-only, se actualiza la proyección interna y se inserta outbox. Las llamadas a proveedor, correo, push o almacenamiento externo ocurren después del commit. Misma clave/hash devuelve resultado previo; misma clave con hash distinto se rechaza y audita.

## 8. Reglas de denegación

- Sin sesión o membresía vigente: denegar.
- Sin permiso exacto: denegar; no inferir por cargo, nombre de rol o lectura general.
- Tenant intentando usar `platform.*`: denegar.
- Solicitud para recurso de otro comercio: respuesta segura sin revelar existencia.
- Suscripción suspendida/cancelada: bloquear comandos comerciales que generen nuevas obligaciones u operaciones; permitir solo lectura/exportación expresamente autorizadas y acciones contractuales de cancelación/retiro si el contrato y estado las permiten.
- Aprobación requerida ausente, vencida, consumida, con hash/alcance distinto o emitida por actor no independiente: denegar.
- Proyección/cache desactualizada o control de suscripción no disponible: no autorizar mutación por fallback.
- Reintento con misma clave y hash distinto: conflicto auditable.

## 9. Brechas y decisiones pendientes

1. **Flujo de revisión de pago:** permiso tenant incorporado como `subscription.payment_review.request_own`; faltan infraestructura de casos/adjuntos, proyección de seguimiento, plazos de atención y reglas de decisión/resolución internas.
2. **Cambio de plan:** prorrateo, fecha efectiva, comunicación/aceptación de aumento y autoridad de aprobación/ejecución no están cerrados.
3. **Cancelación y retirada:** conservar la segregación condicional ya registrada y concretar disparadores exactos en la política versionada; no imponer segundo actor en todos los casos sin decisión.
4. **Descargas/exportaciones:** TTL, almacenamiento, revocación, límites de volumen y retención legal.
5. **Medios de pago:** proveedor, métodos, autenticación y tratamiento de token quedan diferidos.
6. **Plataforma:** mapear capacidades `platform.*` a roles/credenciales reales segregados y probar privilegio mínimo.
7. **Materialización:** cotejar permisos con esquema real, RLS, GRANT/REVOKE, funciones, API y pruebas de seguridad.

No se bloquea el resto del diseño neutral por el proveedor de pagos. Los puntos anteriores no se resuelven por inferencia.

## 10. Criterios de aceptación

- [x] Los siete permisos tenant SaaS se reutilizan con sus códigos canónicos, sin alias.
- [x] Se separan comandos de consulta y autoridad de plataforma.
- [x] Cancelación y retirada preservan historial y no regularizan deuda.
- [x] Cambio de plan se limita a solicitud hasta aprobar temporalidad/prorrateo.
- [x] Pago/conciliación/reactivación quedan reservados a servicios de plataforma.
- [x] Se conserva la clasificación `second_actor_conditional` sin convertirla en aprobación universal.
- [x] Se agrega el permiso específico `subscription.payment_review.request_own` para solicitar revisión de un pago propio, sin conceder conciliación ni soporte privilegiado.
- [ ] Materializar el nuevo permiso en catálogo/roles y completar la política versionada de segregación y atención de casos.
- [ ] Cerrar contratos API y esquemas de comandos.
- [ ] Materializar controles SQL/servicios y pruebas integrales.

## 11. Estado de implementación

Documento exclusivamente especificativo. No agrega ni modifica códigos del catálogo, no crea endpoints, vistas, tablas, funciones, roles, grants, RLS, workers ni adaptadores. No se conectó ni ejecutó PostgreSQL y no se ejecutaron pruebas. M06 continúa bloqueado.
