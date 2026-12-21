# Contrato de workflow, asignación, mensajes y escalamiento de casos SaaS — preimplementación

**Fecha:** 20/12/2026  
**Estado:** especificación lógica de referencia; no es API, DDL, política operativa aprobada ni sistema de tickets implementado.  
**Ámbito:** casos comerciales de revisión de pagos de la suscripción SaaS.

## 1. Objetivo y límites

Este contrato completa el ciclo lógico de atención sin mezclarlo con alertas de seguridad, notificaciones, conciliación financiera ni estado contractual. La recepción de un caso no demuestra un pago ni altera factura, saldo, período, gracia, suspensión, cancelación o acceso.

Los nombres de estados, eventos y capacidades de este documento son vocabulario lógico propuesto. No son códigos de permisos, tablas, columnas, endpoints ni enums SQL aprobados. La decisión de integrar un sistema de tickets externo o mantener un módulo propio sigue pendiente; por tanto, el contrato debe poder mapearse a un proveedor sin hacer de sus estados propietarios el modelo canónico.

## 2. Modelo conceptual: dimensiones independientes

El caso debe mantener separadas, como mínimo, estas dimensiones:

1. **Estado del caso:** etapa del ciclo de vida visible de forma normalizada.
2. **Clasificación:** categoría y resultado de triage; corregible mediante evento, nunca borrando el valor anterior.
3. **Asignación:** equipo/cola operativa y agente responsable, ambos internos; pueden cambiar sin alterar el estado.
4. **Prioridad operativa:** dimensión interna opcional, pendiente de taxonomía y reglas; no determina SLA hasta que se aprueben.
5. **Conversación:** mensajes públicos y notas internas con visibilidad explícita.
6. **Evidencia:** adjuntos privados, metadatos y estado de inspección.
7. **Resolución:** conclusión estructurada y respuesta publicable, separada de cualquier decisión financiera.
8. **Versión de concurrencia:** número lógico creciente para evitar sobrescrituras y transiciones basadas en una lectura obsoleta.

No usar grupos de notificación como colas, equipos ni asignaciones. La asignación no concede por sí sola permiso de lectura; el acceso requiere autorización de plataforma vigente y, para datos sensibles, JIT.

## 3. Estados lógicos y semántica

| Estado lógico | Significado | Visibilidad tenant |
|---|---|---|
| `received` | Solicitud recibida técnicamente; aún no implica validación del pago ni clasificación definitiva. | Sí, como recibido. |
| `triaged` | Solicitud clasificada inicialmente y encaminada a un tipo de atención. | Sí, como en revisión/recibido según proyección; no exponer cola ni criterios internos. |
| `under_review` | Un equipo autorizado está investigando el caso. | Sí, estado normalizado. |
| `awaiting_customer` | La plataforma formuló una pregunta o pidió información al comercio. | Sí; debe existir un mensaje público concreto que explique qué se necesita. |
| `resolved` | La plataforma registró una conclusión y una respuesta publicable. | Sí, con resumen publicable. |
| `closed` | Atención finalizada administrativamente según política aprobada. | Sí, sin exponer motivo interno confidencial. |

La asignación no es un estado. Un caso puede estar `triaged` sin agente individual, o `under_review` asignado a un equipo y/o agente. No introducir estados de espera por SLA, escalado o pausa hasta definir su semántica y reglas.

## 4. Transiciones y guardas

Transiciones permitidas como base lógica:

- creación: inexistente → `received`;
- triage: `received` → `triaged`;
- inicio de investigación: `triaged` → `under_review`;
- solicitud de información: `under_review` → `awaiting_customer`;
- respuesta suficiente del comercio: `awaiting_customer` → `under_review`;
- nueva solicitud de información: `under_review` → `awaiting_customer`;
- resolución: `under_review` → `resolved`;
- cierre administrativo: `resolved` → `closed`.

Guardas obligatorias:

- Cada transición se valida server-side contra estado actual, tenant/plano, actor, capacidad, asignación cuando aplique y versión esperada.
- Toda transición registra evento append-only con estado anterior/nuevo, actor/principal, instante server-side, motivo no secreto, correlación/idempotencia y versión.
- No permitir saltos arbitrarios ni actualizaciones directas del estado por el cliente.
- `awaiting_customer` exige mensaje público asociado a la misma operación confirmada; el vencimiento de respuesta, si existe, requiere política aprobada y no cierra ni resuelve automáticamente.
- `resolved` exige resultado estructurado y texto publicable; no basta una nota privada.
- `closed` solo procede desde `resolved`, salvo política excepcional que se documente y autorice expresamente.
- La reapertura desde `resolved` o `closed` queda como capacidad y regla pendiente de aprobación; hasta entonces se registra como evento rechazado/no permitido, no se improvisa una transición.
- Si se aprueba reapertura, nunca se borra ni reemplaza la resolución previa: se registra evento nuevo y se retorna a `triaged` o `under_review` conforme a una regla explícita pendiente.
- Cancelación por el comercio, cierre unilateral por el usuario y vencimiento automático no están habilitados por este contrato.

## 5. Triage y clasificación

El triage es una actividad interna separada del estado. Debe registrar:
- categoría inicial elegida desde catálogo cerrado;
- correcciones posteriores con valor anterior/nuevo y motivo;
- decisión de derivación o no aplicabilidad;
- necesidad de información adicional;
- actor y fecha server-side.

Las categorías iniciales de revisión de pagos ya propuestas en el contrato de solicitudes se mantienen como taxonomía de entrada, no como diagnóstico. No agregar subcategorías, etiquetas libres, severidades ni causas financieras sin catálogo aprobado. El sistema no debe permitir que un operador convierta una alegación del comercio en un hecho contable por clasificación.

## 6. Asignación interna

La asignación es una dimensión interna con historial independiente. Modelo lógico:
- destino operativo: equipo/cola de plataforma, si se aprueba una taxonomía;
- responsable individual opcional;
- asignación vigente y secuencia histórica;
- actor que asigna, instante server-side, motivo y referencia al caso;
- evento de asignación, reasignación, desasignación o aceptación, según operaciones que se implementen.

Reglas:
- No asignar a usuarios ni roles del tenant como agentes de plataforma.
- La pertenencia a un equipo/grupo de notificación no prueba que una persona sea agente autorizado.
- Cambiar asignación no cambia estado, prioridad, visibilidad ni SLA.
- La asignación no concede JIT automáticamente; el agente debe tener permiso de plataforma y obtener acceso temporal para el alcance sensible.
- Reasignar debe revocar o hacer caducar el acceso temporal previo conforme al contrato JIT; no conservar privilegios por asignación histórica.
- Registrar siempre actor, destino anterior/nuevo, razón y versión.
- La cola de trabajo no puede depender de `notification_groups` ni de `notification_group_memberships`.

La taxonomía de equipos, reglas de enrutamiento, round-robin, límites de carga, guardias y disponibilidad no se fijan aquí.

## 7. Mensajes públicos y notas internas

Dos clases de contenido separadas:

**Mensaje público**
- visible únicamente para usuarios autorizados del comercio titular del caso;
- autor visible con identidad de plataforma/comercio y marca temporal server-side;
- texto validado y limitado;
- adjuntos referenciados solo si han superado política de almacenamiento y antimalware;
- no incluye notas internas, datos de otros comercios, referencias bancarias completas, secretos, decisiones de riesgo ni deliberaciones.

**Nota interna**
- visible solo para personal de plataforma con autorización vigente y alcance JIT cuando corresponda;
- nunca se convierte automáticamente en mensaje público;
- no debe copiarse a notificaciones, correo ni proyecciones tenant;
- registra autor, timestamp, edición mediante nueva versión/evento y motivo; no se permite borrar el historial.

La clasificación de visibilidad es inmutable después de publicar. Si se necesita corregir un mensaje público, se agrega una corrección visible vinculada al original; no se edita silenciosamente. Un mensaje público no constituye por sí mismo prueba de pago ni autorización financiera.

## 8. Respuestas del comercio y lectura propia

La presentación ya usa `subscription.payment_review.request_own`. El catálogo también contiene `subscription.read_own`, cuyo alcance documentado es consultar estado, plan, períodos, facturas y pagos propios. No se concluye que ese permiso habilite automáticamente lectura de casos, mensajes o adjuntos.

Antes de API/DDL se debe aprobar un mapeo explícito para:
- consultar estado público y mensajes del caso propio;
- responder una solicitud de información;
- adjuntar evidencia adicional;
- descargar un adjunto propio autorizado;
- solicitar reapertura o revisión de una resolución, si se habilita.

Hasta entonces, estas son capacidades lógicas pendientes, sin códigos nuevos. El permiso de presentación no concede lectura, respuesta, descarga, cierre ni reapertura. Ninguna operación permite consultar casos de otro comercio. La proyección se limita a tenant/caso resueltos server-side y vuelve a autorizar cada lectura.

## 9. Capacidades de plataforma y segregación

Las siguientes capacidades deben existir separadamente en el diseño de autorización, sin inventar aún sus códigos concretos:
- recibir/validar técnicamente;
- clasificar y derivar;
- asignar/reasignar;
- leer proyección pública;
- leer notas internas;
- redactar/publicar respuesta;
- registrar resolución;
- cerrar;
- reabrir, si se aprueba;
- administrar taxonomías y políticas.

No se asignan estos poderes por el mero hecho de pertenecer a soporte. No crear códigos `platform.support_cases.*` hasta cotejar el catálogo completo de principales/roles de plataforma, autoridad de delegación, segregación y matriz técnica.

Gestionar un caso no concede conciliación, confirmación/aplicación de pago, reembolso, ajuste de factura, modificación de saldo ni reactivación. Esas operaciones siguen en servicios financieros independientes, con permisos y controles propios. Los accesos sensibles requieren JIT con motivo, caso, alcance mínimo, expiración, revocación y auditoría.

## 10. Escalamiento y SLA

Distinguir:
- **derivación funcional:** cambiar equipo/cola por categoría o especialidad;
- **escalamiento operativo:** elevar prioridad o intervención de responsable superior;
- **escalamiento contractual/SLA:** incumplimiento de un objetivo de respuesta/resolución;
- **escalamiento de seguridad:** incidente de seguridad real, que se registra en su dominio independiente, no convirtiendo el caso comercial en alerta.

No se fijan horas, días hábiles/corridos, prioridad, calendario, pausas, objetivos, vencimientos, niveles ni notificaciones de SLA. El escalamiento no debe depender de las etapas de `security_alert_policies`. Si una política futura define plazos, debe especificar calendario/zona horaria, inicio, pausa/reanudación, feriados, vencimiento, destinatarios, reintentos y evidencia de cálculo, con versión inmutable. Hasta entonces, solo se documenta la posibilidad de derivación manual sin promesa temporal.

## 11. Adjuntos y evidencia

- Almacenamiento privado; nunca URL pública permanente.
- Metadatos separados del binario; acceso temporal firmado tras autorización actual.
- Cuarentena hasta análisis antimalware satisfactorio; estado desconocido/fallido bloquea lectura.
- Validar tipo real, extensión, tamaño y contenido; rechazar ejecutables y formatos no aprobados.
- Cifrado, claves, proveedor/región, retención, legal hold, borrado verificable y recuperación deben aprobarse antes de habilitar adjuntos.
- Registrar carga, inspección, descarga, rechazo, eliminación y acceso privilegiado.
- No incluir binarios, URLs de descarga ni contenido sensible en eventos de auditoría o notificaciones.
- La ausencia del servicio de almacenamiento o antimalware no debe simular aceptación del adjunto; se puede permitir el caso sin adjunto si el flujo lo admite.

## 12. Concurrencia, idempotencia y notificaciones

- Creación y respuesta del comercio requieren clave idempotente y hash canónico; misma clave/hash devuelve resultado previo, misma clave/hash distinto produce conflicto auditable.
- Las transiciones usan versión esperada/optimistic concurrency; versión obsoleta devuelve conflicto y requiere releer.
- Eventos de dominio son append-only y tienen identificador estable.
- Caso + evento de transición + intención de notificación deben confirmarse en una sola transacción cuando la infraestructura física validada lo permita.
- Publicación de notificaciones ocurre post-commit mediante outbox común verificada; entrega at-least-once y consumidores idempotentes. No prometer exactly-once.
- Reutilizar `notifications` y `notification_deliveries`; no crear cola ni tabla de entregas paralela.
- El payload de notificación contiene mínimo, destinatario autorizado y referencia opaca; el detalle se consulta por API con nueva autorización.
- Fallo de entrega no revierte mensaje, evento ni transición. Preferencias no silencian avisos obligatorios que se definan.

## 13. Matriz de fallos y respuesta segura

| Condición | Comportamiento requerido |
|---|---|
| Tenant/caso/pago no coincide | Denegar con respuesta que no revele existencia ajena. |
| Actor sin capacidad | Denegar; no inferir permiso por rol de soporte, grupo o asignación. |
| Acceso JIT ausente/caducado | Bloquear lectura sensible y adjunto. |
| Estado o versión obsoleta | Conflicto; no sobrescribir ni repetir transición. |
| Transición no permitida | Denegar y auditar intento relevante. |
| Clave idempotente repetida con hash igual | Devolver operación/caso previo sin duplicar. |
| Clave repetida con hash distinto | Conflicto y registro de seguridad/auditoría según clasificación; no sobrescribir. |
| Adjunto pendiente/fallido de análisis | Mantener en cuarentena; no exponer ni descargar. |
| Mensaje interno solicitado por proyección tenant | No incluirlo; fallo cerrado de autorización. |
| Notificación fallida | Mantener estado confirmado y reintentar entrega de forma idempotente. |
| Servicio de casos no disponible | No confirmar recepción; devolver error reintentable con clave estable. |
| Operador intenta conciliar/reembolsar desde soporte | Denegar; derivar al flujo financiero segregado. |
| Reapertura sin política/capacidad aprobada | Denegar; conservar resolución/cierre previo. |

## 14. Entidades y mapeo externo

Candidatos semánticos ya mencionados (`saas_support_cases`, eventos, mensajes, adjuntos) no son tablas aprobadas. La asignación puede modelarse como historial o como sistema externo; no se decide cardinalidad ni se agrega entidad solo por conveniencia. Antes de DDL se debe:
1. confirmar si existe un proveedor corporativo de tickets/casos fuera del repositorio;
2. evaluar seguridad, aislamiento multi-tenant, residencia/retención, API, webhooks, exportación, auditoría, adjuntos, JIT y coste de integración;
3. definir sistema de registro autoritativo y estrategia de sincronización/idempotencia;
4. mapear estados/categorías/campos sin permitir que el proveedor modifique directamente pagos o suscripciones;
5. decidir si se implementa internamente o se integra.

No se inspeccionó un proveedor externo ni se verificó cuenta o contrato de ticketing.

## 15. Decisiones abiertas que bloquean API/DDL

- existencia/elección de ticketing externo o decisión de módulo propio;
- permisos y delegación tenant para lectura, respuesta, adjuntos, reapertura y descarga;
- catálogo real de principales/roles y permisos de plataforma para cada operación;
- política de reapertura, cierre y cancelación;
- taxonomía de equipos, asignación, prioridad, horario, SLA, pausas y escalamiento;
- retención por tipo de dato, legal hold y borrado;
- almacenamiento, antimalware, cifrado, claves, proveedor/región y URLs temporales;
- DDL, RLS, grants, outbox, jobs, notificaciones y pruebas físicas reales.

## 16. Criterios de aceptación del contrato

- Asignar/reasignar no cambia el estado ni concede autorización implícita.
- Usuario tenant solo consulta caso propio y mensajes públicos tras permiso explícito.
- Mensajes internos nunca aparecen en proyección, notificación ni descarga tenant.
- Cada transición y asignación deja historial append-only.
- No hay transición directa de `received` a `resolved` sin etapas autorizadas, salvo excepción futura formalmente definida.
- `awaiting_customer` siempre tiene pregunta pública; vencimiento no cierra automáticamente.
- `resolved` siempre tiene conclusión y respuesta pública.
- Reapertura no borra la resolución previa y permanece deshabilitada hasta aprobar regla.
- Soporte no concilia, reembolsa, ajusta ni reactiva por gestionar el caso.
- Notificaciones y entregas se reutilizan, sin duplicar colas.
- Ningún mensaje, adjunto ni búsqueda revela datos de otro tenant.
- SLA, retención y almacenamiento no se inventan.

## 17. Estado

Especificación documental. No se verificó un sistema externo de tickets, no se crearon tablas, endpoints, permisos desplegados, almacenamiento, workers ni interfaz, y no se conectó ni ejecutó PostgreSQL. No se realizaron pruebas automatizadas. M06 permanece bloqueado hasta cerrar los bloqueantes y validar físicamente el modelo.


## 18. Cotejo de autorización y brechas del catálogo — 20/12/2026

La matriz `MATRIZ_AUTORIZACION_CASOS_COMERCIALES_SAAS_PRE_DDL_2026-12-20.md` coteja el catálogo actual. `subscription.payment_review.request_own` cubre solo presentación de solicitud propia. `subscription.read_own` no se amplía a lectura de casos o mensajes. No hay códigos aprobados para lectura pública, respuesta, adjuntos, descarga ni reapertura por el comercio.

Los códigos `platform.support_access.request`, `.approve` y `.execute` gobiernan acceso privilegiado JIT, no las capacidades funcionales de triage, asignación, mensajes, resolución o cierre. No se inventan códigos `platform.support_cases.*`: se requiere definir primero principales/roles reales de plataforma y segregación por operación. JIT, autorización funcional y autorización de lectura son controles distintos y acumulativos.

Se corrigió además la omisión de `subscription.payment_review.request_own` en la matriz de segregación. La clase mínima es `none`, con auditoría de presentación/adjuntos; no habilita ninguna operación posterior.

## 19. Matriz de aceptación y seguridad — 20/12/2026

Se crea `MATRIZ_PRUEBAS_ACEPTACION_SEGURIDAD_CASOS_COMERCIALES_SAAS_PRE_DDL_2026-12-20.md`, con 64 escenarios propuestos para identidad/tenancy, permisos, workflow, concurrencia, mensajes, notificaciones, adjuntos, JIT, auditoría, separación financiera, integración y recuperación.

La matriz distingue P0/P1, define precondiciones, resultado esperado, evidencia mínima y criterios de salida. Los casos de cierre/reapertura, SLA, almacenamiento o permisos aún no aprobados quedan bloqueados por sus decisiones; no se convierten en comportamiento supuesto.

El harness existente `tests/postgresql/rls_integrity_harness/` sigue siendo una fixture sintética de dos tablas. No reproduce casos comerciales y su resultado no valida esta matriz. No se modificó ni ejecutó. La matriz de 64 casos es diseño de aceptación, no suite automatizada ni evidencia PASS. M06 continúa bloqueado.

## 20. Contrato físico preliminar relacionado — 20/12/2026

La propuesta de entidades y relaciones se documenta en `CONTRATO_FISICO_PRELIMINAR_CASOS_COMERCIALES_SAAS_PRE_DDL_2026-12-20.md`. Sus nombres/columnas son candidatos no aprobados; no alteran este vocabulario lógico ni crean permisos, equipos o principales. Se mantienen las guardas de transición, visibilidad inmutable, concurrencia optimista, JIT y separación financiera. La decisión ticketing externo vs módulo propio sigue pendiente.
