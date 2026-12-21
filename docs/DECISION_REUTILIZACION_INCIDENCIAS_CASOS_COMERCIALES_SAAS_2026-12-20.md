# Cotejo de reutilización del modelo de incidencias para casos comerciales SaaS — 20/12/2026

**Estado:** decisión de arquitectura documental previa a DDL.  
**Ámbito:** solicitudes de revisión de pagos y atención de casos iniciados por comercios.  
**Fuentes cotejadas:** `DICCIONARIO_FISICO_AUDITORIA_ALERTAS_SEGURIDAD.md`, `REVISION_FISICA_RELACIONAL_AUDITORIA_SEGURIDAD_ALERTAS_NOTIFICACIONES.md`, catálogo atómico de permisos y contrato de solicitudes de revisión de pagos.

## 1. Dictamen

**No reutilizar como entidad de negocio el subsistema `security_alerts` ni `security_alert_configuration_incidents` para reclamos de pagos.** Son dominios diferentes.

El modelo existente atiende:
- alertas derivadas de eventos de seguridad/auditoría;
- severidad, revisión y atención explícita de alertas;
- escalamiento por etapas y reiteración;
- incidencias críticas de configuración causadas por falta de destinatarios efectivos en etapas finales;
- alertas preventivas de pérdida de cobertura de destinatarios.

La incidencia `security_alert_configuration_incidents` tiene una causa y una resolución automáticas específicas: ausencia crítica de destinatarios y recuperación de cobertura. No representa una conversación de soporte, controversia de facturación ni expediente de pago. Reutilizarla cambiaría su semántica, contaminaría métricas de seguridad y podría exponer datos comerciales a usuarios que solo tienen permisos de seguridad.

## 2. Componentes que sí se reutilizan

| Componente existente | Decisión | Límite |
|---|---|---|
| `audit_events` | Reutilizar | Registrar creación, consulta sensible, cambios internos, adjuntos/accesos y resolución. No reemplaza el historial de dominio del caso. |
| `notifications` | Reutilizar | Avisos dirigidos al usuario autorizado sobre cambios publicables del caso. No almacenar el expediente ni notas internas en el payload de notificación. |
| `notification_deliveries` | Reutilizar | Entregas por canal, reintentos e idempotencia según contrato común. No duplicar una cola de soporte. |
| `notification_preferences` | Reutilizar | Preferencias no silencian avisos obligatorios ni conceden permisos. |
| `notification_groups` / `notification_group_memberships` | No usar como asignación de casos por defecto | Son listas de destinatarios, no colas de trabajo ni autorización. |
| `security_alerts` / `security_alert_events` | No reutilizar | Alertas de seguridad y su historial tienen ciclo de vida propio. |
| `security_alert_configuration_incidents` | No reutilizar | Solo ausencia crítica de destinatarios de alertas. |
| `security_alert_policies` y etapas | No reutilizar como workflow de soporte | Escalamiento de alertas no define SLA ni flujo de atención de pagos. |
| `report_runs` / `report_exports` | No necesario en v1 | No se requiere exportación de expedientes para presentar/revisar reclamos; si aparece un caso de exportación se aplicará su contrato existente. |

El uso de `audit_events` y notificaciones es reutilización lógica. La auditoría física ya identificó pendientes de DDL, claves, RLS, workers y pruebas; no se considera implementación disponible.

## 3. Dominio comercial separado

El caso de revisión de pago necesita su propio agregado lógico, separado de alertas:
- **Caso:** identidad opaca, tenant contractual, suscripción/pago referenciado, categoría, estado actual, prioridad interna si se aprueba, timestamps y versión.
- **Eventos del caso:** historial append-only de recepción, clasificación, asignación, solicitud de información, respuesta, resolución, cierre y reapertura.
- **Mensajes:** separar texto público al comercio de notas internas. No asumir que el historial de eventos debe contener el cuerpo completo de mensajes.
- **Adjuntos:** metadatos y referencias a almacenamiento privado; no incrustar binarios en eventos ni notificaciones. Cuarentena y análisis antimalware antes de lectura.
- **Asignación interna:** cola/equipo/agente de plataforma y vencimientos, sin utilizar membresías/roles del tenant como personal de soporte.
- **Proyección del comercio:** muestra únicamente estado, referencias propias y mensajes marcados publicables. Nunca incluye notas privadas, señales internas, datos de otros comercios o permisos de soporte.

Nombres como `saas_support_cases`, `saas_support_case_events`, `saas_support_messages` y `saas_support_attachments` son **candidatos semánticos**, no tablas aprobadas. No se fija el número final de entidades ni columnas. Primero se debe cotejar si existe un sistema de casos fuera del árbol del repositorio y evaluar si un modelo mínimo puede evitar entidades redundantes.

## 4. Autorización y segregación

### Comercio
- Presentar: `subscription.payment_review.request_own`.
- Ámbito: `self`; el servidor deriva tenant, suscripción y pago.
- Consultar estado/respuesta pública: requiere permiso de lectura de caso propio; la capacidad no queda implícita en el permiso de presentación. Se debe definir el mapeo de lectura antes de API/DDL.
- Responder a una solicitud de información: permiso específico o alcance propio del caso, aún por definir; no concede lectura de notas internas.
- No puede asignar agentes, cambiar prioridad interna, alterar estados internos, cerrar por decisión de plataforma, conciliar, reembolsar ni reactivar.

### Plataforma
- Recepción técnica automatizada con principal de servicio de mínimo privilegio.
- Clasificación, asignación, respuesta pública, resolución y cierre bajo capacidades de plataforma separadas.
- Acceso a datos/adjuntos solo para el caso asignado y mediante JIT cuando corresponda, con motivo, alcance, vencimiento y auditoría.
- Quien investiga no debe poder cambiar hechos financieros por el solo hecho de gestionar el caso. Conciliación/reembolso/reactivación continúan en servicios financieros segregados.
- Aprobación de reembolso, ajuste o decisión excepcional se rige por política financiera propia; no se deriva de resolver el caso.

No se inventan códigos `platform.support_cases.*` en este cotejo. El catálogo de principales, roles y permisos de plataforma sigue siendo bloqueante.

## 5. Integración con notificaciones y auditoría

1. El caso y su primer evento deben confirmarse atómicamente cuando exista almacenamiento transaccional validado.
2. La intención de notificar se publica post-commit mediante outbox común si se verifica su implementación; no enviar correo dentro de la transacción.
3. `notifications` recibe contenido mínimo y una referencia opaca al caso; la consulta del detalle vuelve a autorizarse.
4. `notification_deliveries` gestiona canal, destinatario, estado e idempotencia. No se crean tablas de entrega de soporte.
5. `audit_events` registra hechos relevantes con minimización; el historial de caso conserva la secuencia del dominio.
6. Fallos de notificación no revierten el caso ni una transición ya confirmada.
7. Las preferencias no suprimen avisos contractuales obligatorios que se definan.

## 6. Límites de confidencialidad

- Las alertas/incidencias de seguridad no deben recibir categorías, referencias ni cuerpos de reclamos de pagos.
- Los roles comerciales `security.incidents.read` y `security.incidents.resolve` no autorizan lectura ni resolución de casos SaaS.
- La pertenencia a grupos de notificación no otorga acceso al expediente.
- Los avisos externos no deben incluir importes, referencias bancarias completas, adjuntos ni detalles de conciliación.
- Los adjuntos se mantienen privados, con acceso temporal autorizado, registro de lectura y protección contra malware.
- No guardar PAN/CVV, OTP, contraseñas, tokens ni credenciales.
- Las búsquedas y respuestas deben evitar confirmar la existencia de un pago/caso de otro tenant.

## 7. Decisiones abiertas antes de DDL

1. Confirmar si hay un sistema de tickets/casos corporativo externo al repositorio y si se integrará o se implementará internamente.
2. Definir consulta y respuesta del comercio, permisos exactos y límites de delegación.
3. Definir taxonomía de categorías, prioridad interna, equipos, asignación, SLA, horario hábil/corrido, pausas y escalamiento.
4. Definir cuándo un caso puede reabrirse, cuándo se considera cerrado y si el usuario puede cerrarlo o solo confirmar resolución.
5. Definir retención por tipo de dato y relación con documentos fiscales/contables, auditoría y litigios.
6. Definir almacenamiento privado, formatos/tamaño, antivirus, cuarentena, cifrado, claves, URLs temporales y borrado legal.
7. Verificar DDL real de `audit_events`, `notifications`, `notification_deliveries`, outbox y jobs antes de depender de ellos.
8. Cerrar roles/principales de plataforma, permisos, RLS, JIT y pruebas negativas.

Los plazos de respuesta, horario, canales de escalamiento y retención legal no se fijan por inferencia. La selección del proveedor de pagos permanece diferida y no altera este diseño.

## 8. Casos de aceptación

- Una solicitud de pago no crea ni modifica una alerta de seguridad.
- Un usuario con `security.incidents.read` no obtiene acceso a casos comerciales por ese permiso.
- Un agente de soporte no puede conciliar ni reembolsar por gestionar el caso.
- Un miembro de un grupo de notificación no accede al expediente sin permiso propio.
- El comercio A no puede descubrir casos/pagos de B.
- Notificar no cambia el estado del caso ni confirma pago.
- El fallo de correo/push no revierte la recepción.
- La proyección pública no expone notas internas ni adjuntos no autorizados.
- Las acciones de soporte y accesos a adjuntos quedan auditados.
- Reintentos no duplican casos, eventos ni notificaciones.
- Una resolución de caso no reactiva automáticamente una suscripción.
- El modelo de seguridad mantiene intacta su semántica y ciclo de vida.

## 9. Estado

Cotejo documental completado: reutilización de auditoría/notificaciones, no reutilización del agregado de incidencias de seguridad. No se ha inspeccionado un sistema externo de tickets, no se ha demostrado DDL ejecutable y no se ha aprobado ni creado tabla alguna. M06 permanece bloqueado.


## 10. Modelo de atención: asignación, estados y conversación — 20/12/2026

El workflow complementario queda documentado en `CONTRATO_WORKFLOW_ASIGNACION_MENSAJES_Y_ESCALAMIENTO_CASOS_SAAS_PREIMPLEMENTACION_2026-12-20.md`.

- El estado del caso es independiente de clasificación, asignación, prioridad interna, conversación y evidencia.
- La asignación interna no utiliza grupos de notificación y no concede acceso/JIT por sí misma.
- Los mensajes públicos y notas internas tienen canales de visibilidad separados e inmutables; las correcciones se registran como nuevos eventos/mensajes.
- La secuencia lógica propuesta es `received → triaged → under_review ↔ awaiting_customer → resolved → closed`; reapertura y cierre excepcional permanecen sujetos a política aprobada.
- No se define SLA, calendario, prioridad, equipos, vencimientos ni retención por inferencia.
- Las capacidades tenant de lectura/respuesta/adjuntos y las capacidades de plataforma siguen pendientes de mapeo explícito al catálogo.
- No se elige ticketing externo ni se determina aún la cardinalidad física del agregado.

Este avance no cambia el dictamen de no reutilizar alertas de seguridad ni acredita DDL, servicios o almacenamiento. M06 permanece bloqueado.


## 11. Evaluación de ticketing externo frente a módulo propio — 20/12/2026

Se incorpora `MARCO_EVALUACION_TICKETING_EXTERNO_VS_MODULO_PROPIO_SAAS_PREIMPLEMENTACION_2026-12-20.md` como método de decisión. Define condiciones eliminatorias de aislamiento tenant, permisos, confidencialidad, auditoría, idempotencia, control financiero, adjuntos, retención, portabilidad y operación. No asigna puntajes ni recomienda proveedor sin conocer producto/plan, contrato y evidencia técnica. Si se integra un proveedor, NaturalGestion conserva autoridad sobre identidad, permisos, suscripción, pagos y proyección pública; el ticketing es solo sistema de trabajo operativo. No se inspeccionaron cuentas externas ni se eligió herramienta. La decisión de proveedor externo vs módulo propio sigue pendiente.

## 8. Contrato físico preliminar — 20/12/2026

Se incorpora `CONTRATO_FISICO_PRELIMINAR_CASOS_COMERCIALES_SAAS_PRE_DDL_2026-12-20.md` como propuesta de trabajo, neutral a la decisión entre proveedor externo y módulo propio. Propone cuatro entidades candidatas (caso, eventos, mensajes y metadatos de adjuntos), sin agregarlas al inventario ni aprobar DDL.

El documento establece límites de confianza, tenant y plano de control, claves/FK candidatas, append-only, idempotencia, concurrencia, proyección tenant, auditoría y notificaciones compartidas. Mantiene bloqueados actores/principales de plataforma, permisos tenant de lectura/respuesta/descarga, FK a pagos/suscripciones, almacenamiento, retención, outbox/inbox/jobs y RLS físico.

La propuesta no implica construir módulo propio ni sustituye la diligencia de ticketing externo. No se crean tablas ni se habilita M06.
