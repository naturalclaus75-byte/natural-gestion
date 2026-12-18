# Diccionario físico — auditoría, accesos sensibles y alertas de seguridad

**Estado:** especificación física preliminar; no es DDL, migración ni funcionalidad implementada.
**Dependencias:** `MODELO_DE_DATOS.md`, `MATRIZ_ENTIDADES_POSTGRESQL.md`, `INVENTARIO_FISICO_Y_PERFILES_RLS.md`, `MATRIZ_ROLES_PERMISOS.md`, `MATRIZ_POLITICAS_RLS.md`, `SEGURIDAD_AUTENTICACION_SESIONES_RLS.md`, diccionario de informes/consultas/exportaciones y modelo común de notificaciones.
**Alcance:** eventos de auditoría, lectura sensible, consulta/exportación de auditoría, detección y clasificación de alertas, políticas versionadas, atención, escalamiento reiterado, destinatarios principales y de respaldo, canales, entregas, alertas preventivas y fallas críticas de configuración.
**Fuera de alcance:** proveedor definitivo de correo/WhatsApp, motor de detección, reglas comerciales exhaustivas, SIEM externo, DDL, políticas SQL ejecutables y despliegue operativo.

## 1. Principios e invariantes

1. `audit_events` es el registro común e inmutable de hechos de auditoría. Es append-only y se conserva indefinidamente, sujeto al análisis legal/privacidad ya pendiente; no se purga por baja del comercio ni por antigüedad.
2. Los registros de auditoría no sustituyen los documentos ni ledgers del dominio. Una venta, cobro, ajuste, acceso o autorización mantiene su entidad transaccional; auditoría conserva quién, cuándo, dónde, qué acción y resultado.
3. La auditoría registra tanto acciones de escritura como lecturas sensibles y denegaciones relevantes, incluso cuando no hay modificación de datos.
4. Los eventos deben ser útiles para investigar, pero no replicar datos protegidos: guardar identificadores, referencias, categorías y filtros estructurados mínimos; nunca contraseñas, tokens, secretos, URL firmadas ni payloads sensibles completos.
5. Ningún usuario comercial, incluido propietario o administrador, puede editar o borrar eventos históricos. Las correcciones excepcionales se representan mediante un nuevo evento vinculado al original, nunca sobrescribiendo el hecho.
6. El evento de auditoría, la alerta derivada, la atención, la ejecución de escalamiento y la entrega por canal son conceptos y ciclos de vida separados.
7. La severidad de una alerta no es el resultado del evento de origen ni el estado de entrega. La notificación enviada, vista o fallida no equivale a revisar o atender una alerta.
8. Las alertas críticas permanecen abiertas hasta atención explícita de un usuario autorizado. El escalamiento no las atiende ni las cierra.
9. Cada comercio configura sus canales, políticas, intervalos y destinatarios dentro de los límites de plataforma. Los cambios son versionados y auditables; las ejecuciones históricas conservan la versión aplicada.
10. El tenant, actor, membresía, sucursal y destinatarios se resuelven desde contexto confiable del servidor. Ningún identificador enviado por el cliente amplía alcance o autorización.
11. La generación, evaluación, resolución, entrega, reintento y escalamiento deben ser idempotentes y seguros ante concurrencia.
12. Las fallas de un canal no cancelan otros canales ni borran la alerta. Los estados de entrega se registran por separado.
13. Una configuración sin destinatarios no se resuelve inventando usuarios ni marcando alertas como atendidas.
14. Las alertas preventivas, las incidencias de configuración crítica y las alertas críticas de auditoría son clases diferentes y no deben fusionarse en una sola entidad o estado.

## 2. Alcance de auditoría y contrato de `audit_events`

### 2.1 Atributos funcionales mínimos

La entidad existente `audit_events` debe soportar, como mínimo:

- Identificador inmutable y secuencia/orden autoritativo dentro del ámbito definido.
- `business_id` cuando el evento pertenece a un comercio; para eventos de plataforma/globales, ámbito global separado y explícito.
- `branch_id` nullable cuando el evento se atribuye a una sucursal; mantener alcance consolidado o de comercio sin inventar sucursal.
- Actor: `user_id`, `membership_id`, tipo de actor y origen (usuario, sistema, worker, integración o soporte autorizado). No atribuir acciones automáticas a un usuario humano ficticio.
- Sesión/dispositivo/correlación técnica cuando corresponda, con identificadores no secretos.
- Acción estable y versionada, dominio, entidad/recurso, identificador de recurso y clasificación de sensibilidad.
- Operación/resultado: permitido, denegado, fallido, completado o resultado específico tipado; no confundirlo con severidad de alerta.
- Fecha/hora del servidor en UTC; fecha del dispositivo solo como dato no autoritativo cuando sea útil para operaciones offline.
- Motivo, referencia a autorización especial, solicitud, operación de dominio y evento original cuando corresponda.
- Metadatos estructurados y minimizados: filtros, alcance, campos consultados/cambiados por nombre lógico y resumen de cambios; sin valores secretos ni copias completas de datos sensibles.
- Clave idempotente/correlación para evitar duplicación ante reintentos.

Los nombres físicos definitivos, tipos, índices y estrategia de secuencia se fijarán en DDL. No depender exclusivamente de timestamps para ordenar eventos concurrentes; evaluar secuencia monotónica o cursor seguro dentro del tenant.

### 2.2 Taxonomía mínima de eventos

- Autenticación y sesión: inicio/cierre, fallo, nuevo dispositivo, cambio de credenciales/factores, revocación, expiración y actividad anómala.
- Tenant y autorización: selección de comercio, cambios de membresía, roles, permisos, alcances y titularidad.
- Operaciones sensibles: autorizaciones especiales, excepciones de crédito, cambios de costo, ajustes de inventario/caja, reaperturas y acciones administrativas.
- Acceso sensible de lectura: clientes/contactos, cuenta corriente, deuda/saldos, costos/márgenes, caja/fondos, Club, archivos y demás recursos clasificados.
- Seguridad y soporte: acceso excepcional, restauración, backups, cambios de política, configuración de canales y destinatarios.
- Informes y exportaciones: consulta, generación, descarga, denegación, expiración y revocación.
- Auditoría: consultas al historial, exportaciones y accesos denegados al propio historial.
- Sistema: trabajos automáticos relevantes, fallos de integridad, conflictos de sincronización y decisiones de aceptación/rechazo con efecto de seguridad.

Cada dominio mantiene su registro transaccional propio. El evento de auditoría referencia la operación, pero no reemplaza su ledger.

### 2.3 Accesos sensibles

El sistema instrumentará la lectura sensible en backend, no solo en pantallas o clientes. El evento identificará actor/membresía, tenant, sucursal o conjunto de sucursales, recurso/entidad, clase de dato, instante server-side, resultado y correlación. Los intentos denegados relevantes también se registran.

La auditoría de acceso debe ejecutarse sin devolver información adicional al usuario que fue denegado. Evitar registrar valores consultados. Para lecturas masivas, registrar el alcance y volumen agregado, no una copia de cada fila; umbrales de detección se definirán en reglas versionadas.

Los permisos de auditoría permiten examinar los eventos dentro del alcance autorizado; no conceden permiso operativo para abrir la ficha, cuenta, archivo o documento subyacente.

### 2.4 Inmutabilidad, correcciones y conservación

- Runtime y usuarios comerciales solo pueden anexar eventos mediante servicio confiable; UPDATE/DELETE ordinarios denegados.
- Corrección excepcional: nuevo evento de corrección relacionado al original, con solicitud, autorización, responsable/origen, fecha/hora, motivo, referencia a los datos corregidos y resultado. El evento original permanece intacto.
- Integridad a largo plazo: considerar hash encadenado, lotes firmados o mecanismo equivalente, con verificación periódica y evidencia de restauración. La tecnología se seleccionará antes del DDL; no se afirma que un hash por sí solo impida manipulación por un administrador de base de datos.
- Conservación indefinida ya acordada. Los backups y recuperación deben preservar integridad y orden; una baja comercial no autoriza purga.
- Las obligaciones legales de privacidad/conservación deberán validarse jurídicamente antes de producción, sin introducir borrado automático incompatible con la decisión funcional actual.

## 3. Consulta y exportación de auditoría

Los usuarios con permiso específico podrán consultar por período, usuario, sucursal, acción, entidad, resultado, clase de evento y, para accesos sensibles, cliente/recurso o tipo de dato. El filtro no amplía el alcance del usuario.

La consulta y exportación son de solo lectura. PDF y Excel están confirmados; CSV puede habilitarse como formato técnico si respeta los controles del diccionario de informes. La exportación conserva período, filtros, alcance, corte, versión y actor. Cada consulta del historial y cada exportación se registran en `audit_events`.

Para evitar recursión infinita, el evento de consulta de auditoría se registra como un evento de primer nivel mediante una ruta dedicada que no vuelve a auditar la escritura de ese mismo evento. La clave de solicitud evita duplicación; las denegaciones no se omiten. No se registra el contenido de los eventos leídos.

La exportación usa `report_runs` y `report_exports` del diccionario de informes, con permiso de exportación de auditoría y almacenamiento privado. No crear una segunda entidad de exportación de auditoría.

## 4. Alertas de seguridad: clasificación y ciclo de vida

### 4.1 Detección y clasificación

Una regla de detección versionada evalúa eventos o patrones agregados y puede originar una alerta. Cada alerta conserva referencia al evento disparador o conjunto de eventos, regla y versión, fecha/hora de evaluación, tenant, sucursal/alcance, severidad y estado de atención.

Severidades confirmadas:
- `informativa`
- `advertencia`
- `alta`
- `crítica`

La alerta registra también la severidad inicial y las reclasificaciones posteriores como eventos anexados. No reescribir la clasificación histórica. El resultado del evento de origen se mantiene independiente.

### 4.2 Estado de atención

Ciclo funcional mínimo:
- `pending`: pendiente de revisión/atención.
- `reviewed`: revisada, aún no atendida.
- `acknowledged`: atendida explícitamente por usuario autorizado.

Si una alerta requiere un estado operativo adicional, se definirá sin sustituir estos hitos. La acción de atención requiere permiso específico y conserva actor/membresía, timestamp de servidor, estado anterior/nuevo, observación y vínculo a alerta. La atención detiene escalonamientos futuros; no elimina eventos, etapas ni intentos previos.

No marcar automáticamente una alerta como atendida por envío, lectura de notificación, apertura del panel, vencimiento de plazo, transición de etapa ni resolución de incidencia de configuración.

## 5. Entidades físicas y responsabilidades

Las entidades listadas son propuestas físicas preliminares. Las relaciones deberán incluir `business_id` y FK compuestas tenant-safe donde corresponda. Se reutilizan `notifications` y `notification_deliveries` para evitar duplicar el motor general de notificaciones. Los grupos se materializan en `notification_groups` y `notification_group_memberships`; no se aceptan destinos `group` sin esas relaciones.

### 5.1 `audit_events` — libro común de auditoría

Entidad H/T ya incluida en la matriz. Append-only, consulta con permiso específico y alcance por tenant/sucursal. Incluye eventos de lectura sensible, autorizaciones, exportaciones, denegaciones y acciones automáticas relevantes. No contiene secretos ni snapshots completos de datos protegidos.

### 5.2 `security_alerts` — alertas derivadas

Entidad X/T. Campos funcionales:

- `id`, `business_id`, sucursal/alcance nullable.
- Clase/tipo de alerta, regla y versión, referencia a evento disparador o correlación del conjunto de eventos.
- Severidad actual e inicial, fecha/hora de detección, descripción saneada y referencias.
- Estado de atención, timestamps de revisión/atención y referencia a actor/membresía cuando corresponda.
- Referencia a política de escalamiento y versión aplicadas.
- Clave de deduplicación/idempotencia, estado de procesamiento y timestamps.
- Referencia a episodio anterior cuando una condición vuelve a ocurrir después de resolverse.

Una alerta representa una incidencia lógica deduplicada según regla y ventana. La política de agrupación no puede ocultar nuevos eventos relevantes: conserva referencias y contadores/ventana de agregación. La alerta no reemplaza a los eventos que la originaron.

### 5.3 `security_alert_events` — historial append-only de alerta

Entidad H/T. Registra creación, reclasificación, revisión, atención, reapertura, asignación de política, cambios de estado y referencias a eventos adicionales. Cada fila conserva actor/origen, timestamp de servidor, estado anterior/nuevo, motivo y correlación. No actualizar ni borrar eventos históricos.

### 5.4 `security_alert_policies` y `security_alert_policy_versions`

Configuración por comercio y severidad. La entidad raíz identifica la política lógica; cada versión inmutable contiene vigencia, criterios de escalamiento, canales habilitados, intervalos, etapas y reglas de reiteración. Una nueva modificación crea una nueva versión; las alertas y ejecuciones antiguas mantienen la versión usada.

La configuración admite políticas distintas por severidad y comercio. Una política nueva no cambia plazos ni destinatarios de alertas ya abiertas, salvo migración explícita, autorizada y auditada que genere una nueva referencia/versión sin alterar el historial.

### 5.5 `security_alert_escalation_stages` — etapas versionadas

Cada etapa pertenece a una versión de política, tiene orden, plazo desde el hito anterior y condición de avance. La última etapa define intervalo de reiteración hasta atención. La secuencia y los intervalos se configuran por comercio y severidad.

No fijar aquí un máximo arbitrario de etapas ni plazos. La aplicación deberá imponer límites de plataforma contra configuraciones abusivas y validar que no existan ciclos, órdenes duplicados ni etapas sin transición definida.

### 5.6 `security_alert_recipient_assignments` — destinatarios por etapa

Asignaciones principales y de respaldo, por etapa y versión de política. Cada asignación tiene tipo de destino (`user`, `role`, `group`), referencia tipada, alcance/sucursal cuando aplique, vigencia y prioridad. No usar una referencia polimórfica sin validar integridad mediante relaciones tipadas o constraints equivalentes.

Al ejecutar, resolver a usuarios efectivos con membresía activa, permiso requerido, canales disponibles y alcance válido. Conservar procedencia de todas las asignaciones que resolvieron al mismo usuario.

### 5.7 `security_alert_escalation_runs` — ejecuciones de etapa/reiteración

Entidad X/T. Cada fila registra alerta, política/versión, etapa, número/ordinal de ejecución, causa, hito/plazo evaluado, timestamp server-side, resultado de resolución de destinatarios, transición a etapa siguiente cuando aplique y clave idempotente.

La ejecución de una etapa sin destinatarios efectivos se registra. Si existe etapa posterior, transición inmediata sin esperar el plazo. Si es la última, se mantiene alerta abierta y continúa la reiteración de último nivel, además de generar/resolver la incidencia de configuración crítica correspondiente.

La concurrencia se resuelve con bloqueo/claim transaccional y restricción única por alerta, versión, etapa y ordinal/idempotencia. El job no puede crear ejecuciones duplicadas ni avanzar una alerta ya atendida.

### 5.8 `security_alert_escalation_recipients` — resolución efectiva y procedencia

Snapshot de destinatarios efectivos para cada ejecución: usuario/membresía, conjunto de asignaciones que lo originó, rol/grupo de procedencia, condición principal/respaldo, razón de suplencia, alcance y canales elegibles. La identidad efectiva se deduplica por comercio, ejecución, usuario y canal, sin duplicar notificaciones.

Resolución parcial: mantener principales válidos e incorporar respaldos solo para cubrir principales sin asignación vigente, inactivos, sin permiso o fuera del alcance. Un fallo de entrega del proveedor no convierte por sí solo al principal en inelegible y no activa un respaldo como si fuera una ausencia de asignación.

### 5.9 Reutilización de `notifications` y `notification_deliveries`

Una ejecución crea notificaciones dirigidas a destinatarios efectivos y canales habilitados. Se agregan referencias opcionales desde `notifications` a `security_alerts` y `security_alert_escalation_runs`; la entrega por canal permanece en `notification_deliveries`.

La entrega conserva canal, destinatario lógico/efectivo, estado, proveedor, referencia externa segura, intento, timestamps, error técnico saneado y clave idempotente. Estados mínimos: pendiente, en proceso, enviado/entregado solo cuando el proveedor lo confirme, fallido y reintento programado. No interpretar aceptación del proveedor como lectura ni atención.

Canales confirmados: bandeja interna, correo electrónico y WhatsApp. Cada comercio podrá habilitar varios simultáneamente. Correo/WhatsApp requieren canal configurado y destinatario autorizado; no se presume conectividad. Un fallo no bloquea otros canales. Reintentos independientes e idempotentes. No guardar credenciales, tokens ni contenido sensible innecesario.

### 5.10 `security_alert_configuration_incidents` — falta crítica de destinatarios finales

Incidencia vinculada a alerta crítica, etapa final y versión de política cuando no queda ningún destinatario efectivo tras evaluar principales y respaldos.

Conserva tenant, alerta origen, etapa, política/versión, fecha/hora de detección, causas de ausencia/inelegibilidad, resultado de evaluación, estado de resolución, fecha/hora y actor/origen de corrección. La creación es idempotente y segura ante concurrencia.

Visibilidad restringida al propietario y administradores autorizados. La incidencia no atiende ni cierra la alerta original, no detiene reiteraciones y no crea destinatarios ficticios. Se resuelve automáticamente cuando una reevaluación válida encuentra al menos un destinatario efectivo en la etapa final; conserva la evidencia de la resolución.

### 5.12 `notification_groups` y `notification_group_memberships` — grupos de destinatarios

Los destinos de tipo `group` utilizados por `security_alert_recipient_assignments` se resuelven mediante estas entidades tenant-scoped. No se admite una referencia libre a un grupo inexistente ni perteneciente a otro comercio.

**`notification_groups` (T):** `id`, `business_id`, código único por comercio, nombre, descripción opcional, estado activo/inactivo, timestamps y actor creador/modificador. UNIQUE `(business_id,id)` y `(business_id,code)`; baja lógica, sin DELETE físico de grupos referenciados.

**`notification_group_memberships` (T/H):** `id`, `business_id`, `notification_group_id`, `membership_id`, vigencia, `created_at`, `created_by_membership_id`, `revoked_at`, `revoked_by_membership_id`. FK compuestas al grupo y a `business_memberships` del mismo tenant; índice único parcial para una asignación vigente por grupo/membresía. Solo miembros activos son elegibles al resolver destinatarios; cambios se auditan y no reescriben ejecuciones históricas.

Los grupos solo agrupan destinatarios para notificaciones: no son roles, no conceden permisos y no modifican el alcance de sucursales. La resolución final vuelve a comprobar membresía, permiso, estado, canal y alcance de cada integrante. El grupo puede contener varios usuarios; la deduplicación por usuario/canal/ejecución se mantiene.

### 5.11 `security_alert_preventions` — riesgo preventivo de pérdida de cobertura

Alerta preventiva por vencimiento próximo de asignaciones o cambios conocidos en usuarios, roles, grupos, permisos o alcances que puedan dejar una etapa sin destinatarios efectivos.

Conserva comercio, política/versión, etapa, causa/evento disparador, fecha prevista si existe, evaluación de destinatarios, fecha/hora de detección y estado. Es distinta de la alerta crítica y de la incidencia por ausencia efectiva.

Se resuelve automáticamente cuando una reevaluación válida confirma que desapareció el riesgo y hay destinatarios efectivos suficientes. Si reaparece, crea un nuevo episodio o reapertura correlacionada, sin sobrescribir el historial. La validación final se repite al ejecutar cada escalamiento.

## 6. Reglas de escalamiento y destinatarios

1. El escalamiento automático aplica a alertas críticas no atendidas, conforme a la política versionada del comercio y severidad.
2. Las etapas se recorren en orden. Cada una tiene plazo, asignaciones y canales propios. Mientras no exista atención explícita, el proceso avanza sucesivamente.
3. La última etapa repite notificaciones con intervalo configurable hasta la atención. No hay cierre automático por agotar etapas.
4. La política se versiona; las ejecuciones conservan versión, intervalos, etapas y destinatarios aplicados.
5. La resolución de principales y respaldos se realiza en el momento de cada ejecución, no al crear la política. Se valida membresía, estado, permiso, vigencia, canal y sucursal.
6. Se preservan principales elegibles. Se incorporan respaldos solo para cubrir principales no elegibles; no se reemplaza a todos si algunos siguen válidos.
7. Las asignaciones de usuario, rol y grupo que resuelvan al mismo usuario se deduplican. Se conserva la procedencia completa, pero una sola entrega por usuario/canal/ejecución.
8. Si una etapa intermedia no tiene destinatarios efectivos, se registra el resultado y se pasa inmediatamente a la etapa siguiente, sin consumir el plazo. La etapa final sin destinatarios crea incidencia crítica de configuración y continúa el ciclo de reiteración de máximo nivel sin inventar receptores.
9. La falla de proveedor se registra por canal y se reintenta según política técnica; no se confunde con falta de destinatarios ni activa suplencia automáticamente.
10. La atención autorizada detiene nuevas etapas y reiteraciones. Los trabajos encolados vuelven a validar estado antes de despachar; si ya fue atendida, se cancelan los envíos futuros que no hayan comenzado, registrando la decisión.
11. El motor usa hora de servidor, no reloj de dispositivo. Todas las transiciones son idempotentes, transaccionales y seguras ante ejecuciones concurrentes.
12. La ausencia de destinatarios y las alertas preventivas no pueden suprimir ni cerrar la alerta crítica original.

## 7. Permisos y RLS

### 7.1 Permisos atómicos

La matriz de permisos debe distinguir:

- Consultar eventos de auditoría.
- Consultar historial de accesos sensibles.
- Exportar auditoría.
- Consultar alertas por severidad/alcance.
- Revisar alertas.
- Atender alertas críticas.
- Administrar reglas/políticas y versiones de escalamiento.
- Administrar asignaciones de destinatarios principales y de respaldo.
- Consultar/resolver incidencias críticas de configuración (propietario/administradores autorizados).
- Consultar alertas preventivas y administrar configuración relacionada.

Consultar auditoría no permite modificar políticas ni atender alertas. Atender alertas no concede administración de reglas. Administrar destinatarios no amplía el alcance operativo de quien configura.

### 7.2 RLS y alcance

- `audit_events` admite dos ámbitos explícitos: H/T para eventos de comercios y G/H para eventos globales/de plataforma. SELECT de eventos tenant requiere permiso de auditoría y alcance tenant/sucursal; SELECT de eventos de plataforma requiere rol específico de plataforma. INSERT solo por servicio confiable del ámbito correspondiente. UPDATE/DELETE ordinarios prohibidos.
- `security_alerts`, políticas, asignaciones y grupos llevan `business_id`; las políticas son visibles a administradores autorizados. Los grupos y sus integrantes se consultan/administran dentro del tenant y no conceden permisos. Las alertas son visibles según permisos y alcance de sucursal/tenant.
- Historiales, asignaciones, ejecuciones y destinatarios heredan tenant y validan FK compuestas. No se permite consultar un usuario/grupo de otro comercio mediante referencia tipada.
- La incidencia por ausencia de destinatarios se restringe a propietario y administradores autorizados.
- Alertas preventivas visibles a administradores responsables de la política y alcance correspondiente.
- Los workers recuperan tenant y política desde registros confiables; no aceptan tenant, actor, sucursal o destinatarios arbitrarios en payload.
- El envío externo utiliza un servicio de notificaciones con destinatarios ya resueltos y validados. Los proveedores no reciben acceso directo a tablas.
- Las entregas se consultan según permiso y relación con la alerta; las preferencias personales no revelan canales o direcciones de otros usuarios.
- El acceso al propio historial de auditoría también queda auditado mediante ruta dedicada, evitando recursión infinita.

## 8. Auditoría del propio mecanismo

Deben quedar registrados: creación y reclasificación de alertas; revisión y atención; cambios y publicación de políticas; asignaciones y suplencias; evaluación de destinatarios; transiciones y reiteraciones; intentos/resultado por canal; ausencia de destinatarios; apertura y resolución de incidencias; creación/resolución de alertas preventivas; consulta/exportación de auditoría; y acciones excepcionales de corrección.

Los eventos de auditoría no deben generar una cascada ilimitada de alertas por el solo hecho de registrar el propio procesamiento de alertas. Las reglas de detección definirán exclusiones técnicas acotadas y explícitas para eventos internos de telemetría del motor, sin excluir cambios administrativos, accesos humanos, fallos de seguridad ni modificaciones de configuración. Cada exclusión se documenta, versiona y audita.

## 9. Casos de aceptación mínimos

1. Evento de auditoría registra actor, membresía, tenant, sucursal/alcance, acción, recurso, resultado y timestamp server-side.
2. Lectura sensible permitida y denegada genera evento minimizado sin revelar valores consultados.
3. Ningún usuario comercial puede modificar/borrar auditoría; una corrección añade evento vinculado y conserva el original.
4. Consulta de auditoría respeta período, filtros y alcance de sucursales; no concede acceso al dato subyacente.
5. Consultar el propio historial genera evento de primer nivel sin recursión ni duplicación; también se registran denegaciones.
6. La conservación indefinida no se altera por baja del comercio; backups/restauración preservan integridad.
7. Alerta conserva evento(s) de origen, regla/versión, severidad, tenant y estado de atención independientes de la entrega.
8. Reclasificar severidad agrega evento y no reescribe la clasificación previa.
9. Notificar, enviar, entregar o leer no equivale a revisar ni atender.
10. Solo un usuario con permiso específico puede atender alerta crítica; atención registra actor, hora, observación y detiene futuras etapas.
11. Cambio de política crea versión nueva; ejecuciones anteriores conservan política y destinatarios originales.
12. Una alerta crítica no atendida recorre etapas sucesivas y reitera en última etapa hasta atención explícita.
13. Destinatarios individuales, roles y grupos que resuelven al mismo usuario generan una sola entrega por canal, conservando procedencia.
14. La suplencia es parcial: principales válidos permanecen y respaldos cubren solo ausencias/no elegibilidad.
15. Un fallo de correo no impide notificación interna/WhatsApp; estados e idempotencia son independientes por canal.
16. Una etapa sin destinatarios pasa inmediatamente a la siguiente; la última genera incidencia crítica y mantiene reiteración.
17. La incidencia se resuelve al restablecerse destinatarios, pero no atiende ni cierra la alerta original.
18. La alerta preventiva se resuelve si desaparece el riesgo; si reaparece, se registra nuevo episodio.
19. Una alerta atendida antes del worker evita despachos futuros; las ejecuciones ya realizadas permanecen trazables.
20. Workers concurrentes no duplican etapas, destinatarios, alertas ni entregas.
21. Una referencia de tenant, usuario, rol, grupo o sucursal de otro comercio no puede incorporarse ni consultarse.
22. Los registros y notificaciones no contienen secretos, tokens, URL firmadas ni datos sensibles completos.
23. El usuario sin permiso de administración no puede modificar política, destinatarios o intervalos aunque pueda consultar alertas.

## 10. Pendientes antes del DDL e implementación

- Catálogo de eventos de auditoría por dominio, sensibilidad y severidad; criterios de detección y ventanas de correlación.
- Reglas exactas de deduplicación/agrupación de alertas y límites de volumen.
- Catálogo final de permisos y quién puede asignar/administrar cada permiso.
- Plazos por etapa, intervalos por severidad, máximos técnicos de etapas, reintentos y límites de frecuencia.
- Criterios de elegibilidad/indisponibilidad de destinatarios y tiempo de reevaluación preventiva.
- Semántica final de estados de revisión/atención y acciones permitidas por severidad.
- Proveedor y configuración segura de correo/WhatsApp; verificación de direcciones/números y consentimiento cuando corresponda.
- Política de contenido mínimo por canal, plantillas, idioma y protección de datos personales.
- Estrategia de integridad de largo plazo (secuencia, hash/firmas, verificación, backups y restauración).
- Volumen esperado de eventos, particionado, índices, retención técnica de índices/materializaciones y rendimiento.
- Reglas legales de conservación y privacidad para auditoría indefinida, incluyendo solicitudes de acceso/supresión.
- DDL, FK compuestas, constraints, índices, RLS, workers, pruebas de carga, seguridad y recuperación.

No se presupone una integración de correo o WhatsApp activa ni un motor de alertas implementado. No se fijan plazos, umbrales o proveedores sin validación técnica y operativa.

## 11. Documentos relacionados

- `MODELO_DE_DATOS.md`
- `MATRIZ_ENTIDADES_POSTGRESQL.md`
- `INVENTARIO_FISICO_Y_PERFILES_RLS.md`
- `MATRIZ_ROLES_PERMISOS.md`
- `MATRIZ_POLITICAS_RLS.md`
- `SEGURIDAD_AUTENTICACION_SESIONES_RLS.md`
- `DICCIONARIO_FISICO_INFORMES_CONSULTAS_EXPORTACIONES.md`

**Estado final:** especificación física preliminar. No crea tablas, políticas RLS ejecutables, jobs, integraciones ni funcionalidades en producción.

## 12. Cierre de revisión física relacional

La revisión [`REVISION_FISICA_RELACIONAL_AUDITORIA_SEGURIDAD_ALERTAS_NOTIFICACIONES.md`](`REVISION_FISICA_RELACIONAL_AUDITORIA_SEGURIDAD_ALERTAS_NOTIFICACIONES.md`) precisa los contratos previos al DDL. Se consideran obligatorios: separación excluyente H/T y G/H para `audit_events`; actor tipado y correspondencia usuario-membresía-servicio; secuencia e idempotencia; referencias concretas cuando se requiera integridad; historial de alertas append-only y actualización atómica de proyección; versiones inmutables; destinos tipados; grupos sin efecto de autorización; snapshots únicos de destinatarios; y reutilización del motor común de notificaciones/entregas.

La revisión identifica 18 hallazgos AUD-01 a AUD-18 y 34 casos de aceptación. No agrega entidades. Quedan pendientes catálogo de principales de servicio, columnas/FK exactas, representación física de destinos tipados, deduplicación por episodio, algoritmo de integridad de auditoría, plazos/proveedores, retención legal, RLS SQL y pruebas de concurrencia/recuperación. No es DDL ni implementación.


## 10. Separación respecto de políticas de segregación transaccional

Las entidades `security_alert_policies` y `security_alert_policy_versions` de este documento gobiernan severidad, escalamiento, etapas y destinatarios de alertas. **No** gobiernan aprobación de ventas, pagos, ajustes, devoluciones ni otras operaciones comerciales.

Las políticas de segregación transaccional tienen especificación independiente en [REGISTRO_VERSIONADO_POLITICAS_SEGREGACION.md](REGISTRO_VERSIONADO_POLITICAS_SEGREGACION.md). Ambas familias reutilizan `audit_events` como libro append-only, pero mantienen versiones, reglas y ciclo de vida separados. Una alerta puede informar de una infracción o anomalía; no aprueba ni sustituye la autorización de la operación.


## 13. Aprobaciones individuales de entregas WhatsApp

La entrega WhatsApp requiere autorización individual previa sobre el mensaje y destinatario exactos. `notification_deliveries` es el anclaje tipado por canal/destinatario y debe conservar solicitante, aprobador/fecha, hash del contenido y destinatario, versión/regla, vencimiento y consumo. Un reintento mantiene la misma clave/hash; cualquier cambio de contenido o destinatario requiere una nueva entrega y aprobación. La activación del canal o plantilla no autoriza envíos automáticos. Las extensiones se detallan en [COTEJO_FISICO_CAMPOS_APROBACION_POR_DOMINIO.md](COTEJO_FISICO_CAMPOS_APROBACION_POR_DOMINIO.md).


## 13. Aprobaciones individuales de entregas WhatsApp

La entrega WhatsApp requiere autorización individual previa sobre el mensaje y destinatario exactos. `notification_deliveries` es el anclaje tipado por canal/destinatario y debe conservar solicitante, aprobador/fecha, hash del contenido y destinatario, versión/regla, vencimiento y consumo. Un reintento mantiene la misma clave/hash; cualquier cambio de contenido o destinatario requiere una nueva entrega y aprobación. La activación del canal o plantilla no autoriza envíos automáticos. Las extensiones se detallan en [COTEJO_FISICO_CAMPOS_APROBACION_POR_DOMINIO.md](COTEJO_FISICO_CAMPOS_APROBACION_POR_DOMINIO.md).
