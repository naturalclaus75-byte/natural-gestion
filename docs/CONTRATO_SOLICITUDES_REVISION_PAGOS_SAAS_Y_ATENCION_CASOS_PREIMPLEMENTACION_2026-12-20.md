# Contrato de solicitudes de revisión de pagos SaaS y atención de casos — preimplementación

**Fecha:** 20/12/2026  
**Estado:** especificación lógica; no acredita un sistema de tickets, almacenamiento ni API.  
**Ámbito:** solicitudes iniciadas por un comercio sobre pagos de su propia suscripción.

## 1. Principio de separación

El comercio puede informar una discrepancia y aportar evidencia limitada. Solo la plataforma puede autenticar eventos de pago, identificar la operación externa, conciliar, aplicar, reembolsar, ajustar cargos, reactivar el servicio o resolver controversias contractuales.

Presentar una solicitud no prueba el pago, no detiene la gracia/suspensión/cancelación, no crea crédito y no modifica factura, saldo, período ni estado de suscripción. La decisión contractual sigue derivándose de hechos autoritativos del plano de control.

## 2. Permiso y alcance

Permiso canónico: `subscription.payment_review.request_own`.

- Ámbito `self`: pago y suscripción propios resueltos server-side desde identidad y membresía vigentes.
- Delegable mediante rol solo por actor con autoridad de delegación; nunca autoasignación ni ampliación de tenant.
- Presentación auditada; sin segunda aprobación por defecto, ya que no produce efecto contractual ni financiero.
- No concede `platform.billing.reconcile`, `platform.support_access.*`, acceso a notas internas ni lectura de otros casos.
- El comercio consulta estado/respuesta pública mediante proyección de lectura propia; la capacidad de consulta debe mapearse a permiso de lectura existente o específico antes de implementar. No inferirla de la capacidad de presentar.

## 3. Datos permitidos

Campos lógicos mínimos:
- referencia opaca del pago/documento propio;
- categoría cerrada de discrepancia;
- descripción de longitud limitada;
- fecha/importe/moneda mostrados en la proyección, sin permitir que el cliente los reescriba como hechos;
- referencia externa parcialmente enmascarada, cuando exista;
- adjunto opcional solo si la política de archivos y el almacenamiento privado están aprobados;
- clave idempotente y hash canónico.

No aceptar contraseñas, tokens, PAN/CVV, códigos OTP, credenciales bancarias, secretos de proveedor ni payloads íntegros. Rechazar tipos de archivo ejecutables y contenido no permitido; inspección antimalware obligatoria antes de habilitar lectura interna. No usar URLs públicas permanentes.

## 4. Categorías iniciales

Catálogo cerrado propuesto:
- `payment_not_reflected`: el usuario afirma haber pagado, pero no ve el pago reflejado;
- `unexpected_charge`: débito que el usuario no reconoce;
- `amount_mismatch`: diferencia aparente de importe;
- `currency_mismatch`: diferencia aparente de moneda;
- `duplicate_charge`: posible duplicidad;
- `document_mismatch`: discrepancia entre documento y pago;
- `other`: otro motivo, requiere descripción.

Estas categorías clasifican la petición, no son diagnóstico ni prueba del hecho.

## 5. Ciclo de vida lógico

`received → triaged → under_review ↔ awaiting_customer → resolved → closed`.

- Cada transición genera evento append-only con actor/plataforma, instante server-side, motivo y versión.
- `awaiting_customer` registra pregunta pública y vencimiento de respuesta solo cuando exista política aprobada; el vencimiento no cierra automáticamente ni cambia contrato.
- Reapertura se registra como evento nuevo y conserva resolución anterior.
- Correcciones de clasificación/asignación son eventos compensatorios; no se reescribe el historial.
- Notas privadas, señales de riesgo, asignación interna y deliberaciones no se exponen al comercio.
- El comercio ve estado normalizado, mensajes expresamente publicables y documentos propios autorizados.

## 6. Flujo y controles

1. Autenticar sesión y validar membresía activa.
2. Resolver tenant, suscripción y pago desde el servidor; rechazar referencias ajenas sin revelar existencia.
3. Verificar permiso exacto y estado del caso/pago.
4. Validar categoría, límites de texto, tipos/tamaño de adjuntos y ausencia de secretos.
5. Aplicar idempotencia: misma clave/hash devuelve caso previo; misma clave/hash distinto produce conflicto auditable.
6. Registrar caso y evento inicial de forma atómica con outbox, si la infraestructura común está implementada y validada.
7. Confirmar recepción técnica con identificador opaco; no afirmar que el pago fue verificado.
8. Notificar por el subsistema común, si sus columnas, RLS, destinatarios y entregas están verificados.
9. El equipo de plataforma procesa el caso bajo identidad y permisos segregados. Toda lectura privilegiada usa acceso JIT separado, con caso, motivo, alcance, vencimiento y auditoría.
10. La resolución de soporte no cambia por sí sola el pago. La conciliación y eventual regularización contractual se ejecutan por los comandos/servicios de pago autorizados y dejan evidencia propia.

## 7. Errores y reglas fail-closed

- Sin sesión, membresía o permiso: denegar.
- Pago ajeno/inexistente: respuesta indistinguible cuando revelar existencia sea sensible.
- Suscripción suspendida/cancelada: puede recibirse la solicitud de soporte, pero no habilita escritura comercial.
- Pago pendiente/no autenticado/no conciliado: no se presenta como confirmado.
- Adjuntos no inspeccionados, tipo prohibido o infraestructura no disponible: no aceptar adjunto; permitir solicitud sin adjunto si el flujo puede continuar.
- Servicio de casos no disponible: no simular recepción; devolver error reintentable con clave estable.
- Duplicado idéntico: devolver referencia existente; contenido distinto con misma clave: conflicto y auditoría.
- Acceso a notas internas, cambio de estado, conciliación o reembolso desde rol tenant: denegar.

## 8. Límites y decisiones pendientes

- No se define SLA, horario de atención, canal, escalamiento ni obligación de respuesta.
- No se define política de retención de evidencia; la retención SaaS de 90 días no se aplica automáticamente a casos, pagos ni documentos legales.
- No se decide si el modelo de incidencias de seguridad puede reutilizarse: debe evaluarse aislamiento de dominio, confidencialidad, permisos, retención y RLS.
- No se aprueba almacenamiento, antimalware, límites de archivo, formatos, proveedor ni URL temporal.
- No se define si soporte puede solicitar datos adicionales por correo, app u otro canal.
- No se elige proveedor de pagos ni se exponen campos propietarios.

## 9. Estado de implementación

Documento especificativo. No crea tablas, endpoints, permisos desplegados, vistas, storage, workers ni interfaz. No se conectó PostgreSQL ni se ejecutaron pruebas. M06 continúa bloqueado.


## 10. Cotejo del modelo de incidencias existente — 20/12/2026

La revisión de `DICCIONARIO_FISICO_AUDITORIA_ALERTAS_SEGURIDAD.md` y `REVISION_FISICA_RELACIONAL_AUDITORIA_SEGURIDAD_ALERTAS_NOTIFICACIONES.md` concluye que `security_alerts` y `security_alert_configuration_incidents` no son reutilizables como expediente de revisión de pagos: atienden alertas de seguridad y ausencia crítica de destinatarios, con permisos y ciclo de vida diferentes. Se reutilizarán conceptualmente `audit_events`, `notifications` y `notification_deliveries` como componentes transversales, sujetos a verificación física; grupos de notificación no son colas ni permisos.

El dominio de casos comerciales permanece separado, con candidatos semánticos para caso, eventos, mensajes y adjuntos privados, sin aprobar nombres/tablas ni cardinalidad definitiva. Consulta/respuesta del comercio, permisos de lectura, asignación interna, SLA, almacenamiento y retención continúan pendientes. Detalle: `DECISION_REUTILIZACION_INCIDENCIAS_CASOS_COMERCIALES_SAAS_2026-12-20.md`.


## 11. Contrato complementario de workflow y asignación — 20/12/2026

Se incorpora `CONTRATO_WORKFLOW_ASIGNACION_MENSAJES_Y_ESCALAMIENTO_CASOS_SAAS_PREIMPLEMENTACION_2026-12-20.md` como especificación lógica complementaria.

- Se separan estado, clasificación/triage, asignación, prioridad interna, conversación, evidencia y resolución.
- Se formaliza el flujo base `received → triaged → under_review ↔ awaiting_customer → resolved → closed`; asignar equipo/agente no es un estado ni concede acceso.
- Se separan mensajes públicos y notas privadas; la visibilidad queda fijada al publicar y las correcciones se agregan sin reescritura silenciosa.
- Lectura de caso, respuesta del comercio, adjuntos, descarga y reapertura requieren mapeo explícito pendiente; no se infieren de `subscription.read_own` ni de `subscription.payment_review.request_own`.
- No se fijan SLA, horario, prioridades, equipos, regla de cierre/reapertura ni retención.
- Las capacidades de plataforma quedan segregadas; gestionar el caso no autoriza conciliación, reembolso, ajuste ni reactivación.
- Se mantiene pendiente confirmar si existe un sistema externo de tickets antes de decidir integración o módulo propio.

El documento no aprueba entidades/tablas ni códigos nuevos, no implementa API/DDL/almacenamiento y no habilita M06.

## 12. Contrato físico preliminar — 20/12/2026

La propuesta de entidades, claves tenant-safe, referencias al plano de control, historial, mensajes, adjuntos, concurrencia y proyección tenant se encuentra en `CONTRATO_FISICO_PRELIMINAR_CASOS_COMERCIALES_SAAS_PRE_DDL_2026-12-20.md`. Los cuatro nombres de entidad son candidatos, no entidades aprobadas ni añadidas al inventario maestro. Se mantienen pendientes la elección ticketing externo/módulo propio, permisos de lectura/respuesta/descarga, principales de plataforma, FK financieras, RLS/GRANT, storage/retención y DDL compartido. No se genera DDL ni se habilita M06.
