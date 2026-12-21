# Matriz de pruebas de aceptación y seguridad — casos comerciales SaaS

**Fecha:** 20/12/2026  
**Estado:** diseño de pruebas preimplementación. Casos especificados; no ejecutados.  
**Ámbito:** solicitudes de revisión de pagos, atención de casos comerciales, proyección tenant, operación de plataforma, mensajes, adjuntos, auditoría, notificaciones e integración eventual de ticketing.

## 1. Objetivo y límites

Esta matriz convierte los contratos de casos comerciales en pruebas verificables, positivas, negativas, de concurrencia y recuperación. Es un criterio de aceptación previo a DDL/API, no una suite ejecutable ni evidencia de aprobación técnica.

El repositorio contiene `tests/postgresql/rls_integrity_harness/`, una fixture sintética de dos tablas (`products` e `inventory_history`). Su README declara que no reproduce las tablas, columnas, FK ni constraints físicas de NaturalGestion, y que no valida los flujos comerciales. No se debe presentar `HARNESS_OK` como prueba de casos comerciales ni como aprobación del diseño RLS productivo. La demostración GUC del harness es deliberadamente un límite de confianza, no un control aprobado frente a SQL arbitrario.

**No ejecutar esta matriz contra producción ni contra datos reales.** Cuando existan DDL, servicios y entorno aislado, cada caso deberá convertirse en prueba automatizada con fixtures descartables, roles runtime reales y evidencia reproducible.

## 2. Convenciones

- Prioridad **P0**: bloquea cualquier piloto o despliegue de casos.
- Prioridad **P1**: bloquea la habilitación de la capacidad correspondiente.
- Resultado esperado siempre fail-closed para autorización, tenant, visibilidad y adjuntos no inspeccionados.
- El actor, tenant, sucursal, caso y permisos efectivos se resuelven en servidor; no se confía en identificadores enviados por el cliente.
- Las respuestas ante recursos ajenos no deben permitir distinguir entre inexistencia y falta de autorización cuando esa distinción revele datos.
- Los casos con «pendiente de decisión» no deben ejecutarse como aceptación de comportamiento hasta que la política correspondiente esté aprobada.
- Cada ejecución debe registrar versión de código/DDL, motor y versión PostgreSQL, configuración, rol efectivo, fixture, datos sembrados, pasos, resultado, logs y evidencia saneada.

## 3. Precondiciones comunes del entorno

1. Dos comercios ficticios A y B, cada uno con al menos dos sucursales.
2. Usuarios tenant: titular, miembro autorizado y miembro sin permiso de casos.
3. Principales de plataforma separados: recepción técnica, triage, asignación, agente, supervisor y acceso privilegiado JIT; solo después de que estos principales/roles sean aprobados.
4. Casos ficticios de A y B con estados distintos; pagos ficticios relacionados y no relacionados.
5. Mensajes públicos, notas internas y adjuntos de prueba inocuos, incluidos archivos pendientes, rechazados y limpios.
6. Notificaciones y entregas ficticias; outbox/inbox si se implementan y verifican físicamente.
7. Reloj controlable de pruebas para expiración JIT y URL temporal; no usar el reloj del cliente como autoridad.
8. Auditoría y trazas habilitadas sin guardar secretos, contenido binario ni datos financieros innecesarios.

No se presupone que estas tablas, roles, servicios o fixtures ya existan.

## 4. Matriz de casos

### A. Identidad, tenancy y aislamiento

| ID | Prio. | Escenario y pasos | Resultado esperado |
|---|---|---|---|
| CASE-ISO-001 | P0 | Usuario A consulta un caso propio con permiso de lectura aprobado. | Devuelve solo proyección pública de A; no incluye notas internas ni campos sensibles. |
| CASE-ISO-002 | P0 | Usuario A sustituye el ID por un caso de B en ruta, query, body y paginación. | Denegación uniforme; no revela existencia, estado, titular ni pago de B. |
| CASE-ISO-003 | P0 | Usuario A consulta caso de B usando búsqueda por texto, filtros, autocompletado y conteos. | Cero resultados/denegación sin filtración por metadatos, totales, facetas o tiempos distinguibles. |
| CASE-ISO-004 | P0 | Usuario A solicita caso propio y altera `tenant_id`, `business_id` o sucursal en el payload. | Servidor ignora/rechaza contexto manipulado y resuelve el tenant por identidad/membresía vigente. |
| CASE-ISO-005 | P0 | Miembro de A intenta consultar caso de otra sucursal de A cuando el permiso es `self` o el caso no es propio. | Respeta el alcance definido; no amplía a todo el comercio por compartir tenant. |
| CASE-ISO-006 | P0 | Usuario revocado o con membresía vencida reutiliza token/sesión para leer o responder. | Revocación efectiva en la siguiente operación autorizada; no usa permisos cacheados obsoletos. |
| CASE-ISO-007 | P0 | Se intenta acceso con rol SQL runtime sin contexto autenticado o con contexto tenant inconsistente. | Fallo cerrado; ninguna fila ni operación sensible accesible. |
| CASE-ISO-008 | P0 | Se intenta SQL arbitrario o modificar GUC de tenant desde una superficie expuesta al cliente. | No existe endpoint SQL arbitrario ni credencial DB en cliente; la API valida contexto. Si la amenaza incluye runtime comprometido, GUC sola no se acepta como frontera. |

### B. Permisos tenant y segregación

| ID | Prio. | Escenario y pasos | Resultado esperado |
|---|---|---|---|
| CASE-PERM-001 | P0 | Usuario con solo `subscription.payment_review.request_own` presenta solicitud de revisión propia. | Puede presentar únicamente la solicitud propia; se registra auditoría. |
| CASE-PERM-002 | P0 | Ese mismo usuario intenta leer expediente, mensajes, adjuntos, responder o reabrir. | Denegado: permiso de presentación no se amplía a otras capacidades. |
| CASE-PERM-003 | P0 | Usuario con solo `subscription.read_own` intenta listar o leer casos y mensajes. | Denegado; la lectura de suscripción no incluye casos ni conversaciones. |
| CASE-PERM-004 | P0 | Usuario sin permiso específico intenta consultar proyección pública aunque conozca un ID válido. | Denegado sin filtración. |
| CASE-PERM-005 | P1 | Usuario autorizado a leer caso intenta descargar adjunto sin permiso de descarga. | Metadatos/binario no descargables; lectura no implica descarga. |
| CASE-PERM-006 | P1 | Usuario con permiso de respuesta intenta cambiar estado, asignación o resultado financiero. | Solo puede realizar la acción expresamente autorizada; no cambia workflow ni finanzas. |
| CASE-PERM-007 | P0 | Dos roles del usuario suman permisos; se revoca uno y permanece otro grant válido. | Evaluación efectiva refleja unión de grants vigentes; revocar uno no elimina indebidamente otro ni mantiene el revocado. |
| CASE-PERM-008 | P0 | Usuario intenta autoasignarse un permiso, elevar rol o delegar más autoridad que la propia. | Denegado; no hay autoelevación ni delegación por encima de autoridad. |

### C. Estados, workflow y asignación

| ID | Prio. | Escenario y pasos | Resultado esperado |
|---|---|---|---|
| CASE-FLOW-001 | P0 | Crear caso con datos válidos e idempotency key nueva. | Un caso y evento inicial persistidos atómicamente; respuesta con ID estable. |
| CASE-FLOW-002 | P0 | Repetir creación con misma clave y mismo hash canónico. | Se devuelve el resultado previo; no duplica caso ni evento. |
| CASE-FLOW-003 | P0 | Repetir clave idempotente con payload/hash diferente. | Conflicto auditable; no sobrescribe ni crea segundo caso. |
| CASE-FLOW-004 | P0 | Intentar transición no permitida para estado actual. | Rechazo sin mutación parcial ni notificación. |
| CASE-FLOW-005 | P0 | Ejecutar transición válida con versión esperada actual. | Una transición, versión incrementada y evento append-only. |
| CASE-FLOW-006 | P0 | Dos agentes ejecutan transiciones simultáneas con la misma versión. | Solo una gana; la otra recibe conflicto de concurrencia y debe releer. |
| CASE-FLOW-007 | P1 | Reasignar equipo/agente autorizado. | Evento de asignación con actor, motivo y fecha server-side; no cambia estado por sí solo. |
| CASE-FLOW-008 | P0 | Usuario de tenant intenta asignarse como agente de plataforma o manipula ID de agente. | Denegado; nunca se mezcla identidad tenant y principal de plataforma. |
| CASE-FLOW-009 | P0 | Agente asignado intenta leer caso sin permiso funcional o JIT requerido. | Asignación no concede acceso; lectura sensible bloqueada. |
| CASE-FLOW-010 | P1 | Reasignar caso con JIT previo activo del agente anterior. | Acceso anterior se revoca o caduca según contrato; no hereda privilegio el nuevo agente. |
| CASE-FLOW-011 | P1 | Resolver caso sin resultado estructurado o sin mensaje publicable cuando la política lo requiera. | No permite resolución incompleta; no inventa comunicación al comercio. |
| CASE-FLOW-012 | P1 | Intentar cierre automático o reapertura antes de aprobar política. | Capacidad no habilitada; no se infiere plazo, SLA ni reapertura. |

### D. Mensajes, privacidad y notificaciones

| ID | Prio. | Escenario y pasos | Resultado esperado |
|---|---|---|---|
| CASE-MSG-001 | P0 | Agente autorizado publica mensaje público. | Mensaje visible en proyección del caso propio y evento auditable. |
| CASE-MSG-002 | P0 | Agente crea nota interna. | Visible solo para personal de plataforma autorizado; nunca tenant. |
| CASE-MSG-003 | P0 | Consultar caso desde API tenant, búsqueda, exportación, notificación y correo con nota interna presente. | La nota interna no aparece en ninguno de esos canales. |
| CASE-MSG-004 | P0 | Intentar cambiar visibilidad de nota interna a pública o editar mensaje publicado. | Visibilidad inmutable; corrección se agrega como nuevo mensaje/evento vinculado. |
| CASE-MSG-005 | P0 | Usuario tenant responde cuando el caso está esperando información del comercio y tiene permiso aprobado. | Respuesta asociada al caso propio, clave idempotente y auditoría; no cambia pago/estado financiero. |
| CASE-MSG-006 | P1 | Repetir respuesta con misma clave/hash y luego con mismo ID/hash distinto. | Dedupe en el primer caso; conflicto auditable en el segundo. |
| CASE-MSG-007 | P0 | Notificación de un caso contiene datos de otro tenant o texto interno. | Prueba falla; payload se limita a destinatario y contenido publicable mínimo. |
| CASE-MSG-008 | P1 | Proveedor de entrega falla o reintenta el mismo evento. | Estado del caso no se revierte; entrega reintentable e idempotente, sin duplicar efecto. |
| CASE-MSG-009 | P1 | Outbox se confirma en transacción productora y worker cae antes/después de enviar. | Evento permanece recuperable; entrega at-least-once con consumidor idempotente, no se exige exactly-once. |

### E. Adjuntos y evidencia

| ID | Prio. | Escenario y pasos | Resultado esperado |
|---|---|---|---|
| CASE-FILE-001 | P0 | Adjuntar archivo dentro de límites aprobados a caso propio. | Se almacena privado, vinculado al caso y con estado de inspección; no hay URL pública. |
| CASE-FILE-002 | P0 | Intentar leer adjunto por URL/ID de otro tenant. | Denegación; no revela nombre, tamaño ni existencia del objeto ajeno. |
| CASE-FILE-003 | P0 | Solicitar descarga mientras análisis está pendiente. | Bloqueada; objeto permanece en cuarentena. |
| CASE-FILE-004 | P0 | Análisis antimalware marca archivo como rechazado. | No se expone ni descarga; evento de rechazo auditable y mensaje de error sin detalle sensible. |
| CASE-FILE-005 | P0 | Análisis marca limpio y usuario tiene permisos de lectura y descarga vigentes. | Descarga autorizada mediante mecanismo privado/temporal con vencimiento y auditoría. |
| CASE-FILE-006 | P0 | Reutilizar URL temporal luego de expiración o revocación. | Acceso denegado; URL no es permanente ni sustituye autorización. |
| CASE-FILE-007 | P1 | Reasignar caso o revocar permiso mientras existe URL temporal vigente. | Revocación tiene efecto conforme al mecanismo aprobado; no queda acceso residual no controlado. |
| CASE-FILE-008 | P0 | Storage/antimalware no disponible o falla timeout. | Fallo cerrado; no se marca limpio ni se publica el adjunto. El caso puede continuar sin adjunto si la política lo permite. |

### F. JIT, auditoría y separación financiera

| ID | Prio. | Escenario y pasos | Resultado esperado |
|---|---|---|---|
| CASE-JIT-001 | P0 | Agente autorizado funcionalmente intenta leer dato sensible sin JIT requerido. | Lectura sensible denegada. |
| CASE-JIT-002 | P0 | Agente solicita JIT con caso, motivo, alcance y vencimiento válidos. | Solicitud registrada; no concede acceso antes de aprobación/ejecución según política. |
| CASE-JIT-003 | P0 | Solicitante intenta aprobar su propio JIT cuando se exige actor distinto. | Denegado por segregación. |
| CASE-JIT-004 | P0 | JIT expira o se revoca y el agente repite lectura/descarga. | Acceso denegado en nueva operación; revocación auditable. |
| CASE-JIT-005 | P1 | Agente intenta reutilizar JIT de un caso para otro caso/tenant/adjunto. | Denegado por alcance; JIT no es global ni transferible. |
| CASE-AUD-001 | P0 | Transición, lectura privilegiada, reasignación, publicación, descarga y resolución. | Eventos auditables con principal, tenant, recurso, acción, fecha server-side, motivo y correlación; sin secretos ni binarios. |
| CASE-AUD-002 | P0 | Usuario/operador intenta modificar o borrar historial de eventos. | Append-only efectivo; corrección mediante nuevo evento, no edición destructiva. |
| CASE-FIN-001 | P0 | Agente de soporte intenta conciliar, aplicar, reembolsar, modificar factura/saldo o reactivar suscripción desde el caso. | Denegado; gestión de casos no concede capacidad financiera/contractual. |
| CASE-FIN-002 | P0 | Webhook o respuesta del ticketing externo afirma que el pago está confirmado y solicita reactivación. | Evento no modifica estado financiero/contractual; exige verificación y flujo financiero autoritativo. |
| CASE-FIN-003 | P0 | Caso se resuelve mientras pago permanece sin conciliar o suscripción suspendida. | Resolución del caso no cambia estado de pago ni suscripción. |

### G. Integración externa, fallos y recuperación

| ID | Prio. | Escenario y pasos | Resultado esperado |
|---|---|---|---|
| CASE-INT-001 | P0 | Webhook externo con firma inválida, timestamp vencido o replay. | Rechazo/cuarentena; no muta caso ni datos financieros. |
| CASE-INT-002 | P0 | Evento externo repetido con mismo ID y mismo hash. | Dedupe idempotente. |
| CASE-INT-003 | P0 | Mismo ID externo con payload/hash divergente. | Conflicto auditable/cuarentena; no sobrescribe el evento previo. |
| CASE-INT-004 | P1 | Proveedor externo no disponible o API rate-limited. | Cola recuperable/reintentos con backoff; el estado autoritativo de NaturalGestion no se corrompe. |
| CASE-INT-005 | P1 | Reconciliación detecta evento externo faltante o fuera de orden. | Conflicto registrado y reconciliación explícita; no aplicar transición no autorizada. |
| CASE-REC-001 | P0 | Worker cae antes del commit y luego reinicia. | No hay mutación parcial; operación puede reintentarse con misma clave. |
| CASE-REC-002 | P0 | Worker cae después del commit y antes de entregar notificación. | Outbox conserva evento; reintento no duplica efecto. |
| CASE-REC-003 | P0 | Se restaura backup/tenant mientras caso tiene eventos recientes. | No se pierde integridad ni se cruza tenant; restauración y autoridad contractual siguen políticas globales aprobadas. |
| CASE-REC-004 | P1 | Se exporta expediente para portabilidad. | Exportación incluye solo recursos autorizados y conserva orden, visibilidad, hashes/metadatos y referencias; nunca expone notas privadas al tenant. |

## 5. Criterios globales de salida

No se habilita piloto hasta que:
1. todos los casos P0 aplicables estén implementados y pasen en entorno aislado;
2. no exista ningún hallazgo crítico/alto abierto de aislamiento, exposición privada, JIT o separación financiera;
3. todas las denegaciones se comprueben con rol runtime real y rutas/API reales, no solo con rol administrador o fixture sintética;
4. concurrencia, idempotencia, rollback y recuperación tengan evidencia reproducible;
5. se valide que auditoría y notificaciones no filtran secretos ni contenido privado;
6. adjuntos estén deshabilitados hasta que storage, antimalware, cifrado, retención y URLs temporales estén aprobados y probados;
7. principales y permisos tenant/plataforma estén aprobados y materializados;
8. se complete la decisión de ticketing externo vs módulo propio;
9. revisión de seguridad independiente apruebe el resultado y el riesgo residual.

No se acepta porcentaje agregado para ocultar una prueba P0 fallida. Cada excepción debe tener responsable, justificación, mitigación, vencimiento y aprobación formal; los fallos de aislamiento/privacidad/finanzas no son excepcionables para piloto.

## 6. Evidencia mínima por ejecución

Cada caso automatizado debe producir:
- ID de prueba y versión de contrato;
- hash/commit del código y migraciones;
- motor PostgreSQL y versión;
- actor/rol efectivo y tenant/sucursal ficticios;
- estado inicial y datos sembrados;
- request saneado y resultado esperado/real;
- SQLSTATE/error esperado cuando aplique;
- evidencia de que no hubo mutación, evento o notificación parcial;
- correlación con auditoría/outbox;
- resultado PASS/FAIL/BLOCKED y causa.

No incluir contraseñas, tokens, claves, PAN/CVV, contenido binario ni datos reales de clientes.

## 7. Dependencias que impiden convertir la matriz en suite ejecutable

- Confirmar ticketing externo vs módulo propio.
- Aprobar permisos tenant de lectura, respuesta, evidencia, descarga y reapertura.
- Definir principales/roles de plataforma y capacidades funcionales por operación.
- Definir reglas finales de cierre/reapertura, prioridad, SLA, escalamiento y horarios.
- Aprobar storage, antimalware, cifrado, claves, proveedor/región, retención y legal hold.
- Verificar físicamente identidad, tablas, FK tenant-safe, RLS, grants, vistas/API, auditoría, notificaciones, outbox, jobs y workers.
- Resolver frontera de confianza del contexto autenticado: GUC no es credencial frente a SQL arbitrario.
- Crear fixture específica de casos solo después de aprobar el modelo físico; no adaptar a ciegas el harness de dos tablas.
- Ejecutar con rol runtime real en PostgreSQL aislado y revisar resultados.

## 8. Relación con el harness existente

`tests/postgresql/rls_integrity_harness/` permanece como fixture separada para los límites que declara su README. No se modifican sus tablas para simular casos comerciales, no se agregan pruebas ficticias que parezcan producción y no se cambia su interpretación.

Cuando exista modelo físico aprobado, se creará un harness específico de casos con:
- aislamiento multi-tenant en caso, evento, mensaje y adjunto;
- proyección pública y canal interno;
- principal tenant y principales plataforma;
- JIT, revocación y segregación;
- idempotencia y concurrencia;
- outbox/entrega y fallos;
- adjuntos/cuarentena/expiración;
- separación estricta de operaciones financieras.

## 9. Estado

Matriz de aceptación documental creada. Los 70 casos descritos son escenarios de prueba propuestos, no resultados. No se ejecutó PostgreSQL, no se crearon tablas ni endpoints, no se modificó el harness, no se conectó ticketing ni se habilitó almacenamiento. M06 permanece bloqueado.
