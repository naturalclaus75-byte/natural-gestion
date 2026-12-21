# Matriz de autorización de casos comerciales SaaS — pre-DDL

**Fecha:** 20/12/2026  
**Estado:** análisis de brechas y contrato lógico; no es catálogo de códigos aprobado, seed, DDL, grants ni autorización desplegada.  
**Fuentes:** catálogo atómico, matriz técnica de clasificación, matriz de segregación, conciliación física del catálogo, contratos de solicitudes y workflow de casos.

## 1. Dictamen ejecutivo

El catálogo actual cubre la **presentación** de una solicitud de revisión de pago propio mediante `subscription.payment_review.request_own`. No cubre de forma inequívoca la lectura de un expediente, la respuesta a una pregunta de soporte, la carga/descarga de adjuntos ni la reapertura.

`subscription.read_own` se limita en su descripción normativa a estado, plan, períodos, facturas y pagos propios. No debe ampliarse implícitamente a mensajes, notas, casos ni adjuntos.

Los permisos `platform.support_access.request`, `platform.support_access.approve` y `platform.support_access.execute` gobiernan la autorización de acceso privilegiado JIT a datos comerciales. No constituyen por sí solos permisos funcionales para clasificar, asignar, contestar, resolver o cerrar un caso. El acceso JIT y la capacidad de ejecutar una operación de soporte son controles diferentes y acumulativos.

**No se agregan códigos en esta etapa.** Primero debe aprobarse la matriz de principales/roles de plataforma y el modelo de delegación tenant para estas operaciones.

## 2. Matriz tenant

| Capacidad lógica | Código actual | Alcance/condición | Dictamen |
|---|---|---|---|
| Presentar solicitud sobre pago propio | `subscription.payment_review.request_own` | `self`; servidor resuelve comercio, suscripción y pago | Cubierta. No acredita pago ni concede otras capacidades. |
| Consultar estado público del caso propio | Ninguno específico | Caso propio y proyección pública; sin notas internas | Brecha. No inferir de `subscription.read_own`. |
| Leer mensajes públicos del caso propio | Ninguno específico | Solo mensajes marcados publicables | Brecha. Debe autorizarse expresamente. |
| Responder a una solicitud de información | Ninguno específico | Solo en el caso propio y cuando esté pendiente del comercio | Brecha. Presentar solicitud no concede respuesta ilimitada. |
| Adjuntar evidencia adicional | Ninguno específico | Caso propio; almacenamiento privado y análisis antimalware aprobados | Brecha de permiso y de infraestructura. |
| Descargar/ver adjuntos propios | Ninguno específico | Solo evidencia autorizada, limpia y asociada al caso propio | Brecha de permiso y de infraestructura. |
| Solicitar reapertura/revisión | Ninguno específico | Solo si se aprueba política de reapertura | No habilitada. |
| Cerrar/cancelar caso por decisión del comercio | Ninguno específico | No definido en el workflow | No habilitada. |

Reglas:
- El sujeto autenticado, el tenant y el caso se resuelven server-side; no confiar en IDs de tenant/caso suministrados por el cliente.
- No revelar si existe un caso o pago de otro comercio.
- Lectura pública no implica descarga; descarga no implica acceso a notas internas.
- Delegación futura debe respetar `is_delegable`, `scope_type=self`, membresía vigente y autoridad del delegante. No permitir autoelevación.
- Los permisos de consulta/respuesta no deben convertirse en permisos financieros ni de administración de suscripción.

## 3. Matriz de capacidades de plataforma

| Capacidad lógica | Código específico actual | Condición necesaria |
|---|---|---|
| Recepción técnica automática | No definido como permiso de operador; principal de servicio pendiente | Identidad técnica de mínimo privilegio, validación, idempotencia y auditoría. |
| Consultar metadatos mínimos para triage | No definido | Capacidad funcional separada; no requiere acceso indiscriminado a adjuntos. |
| Clasificar y corregir clasificación | No definido | Capacidad de triage; cada cambio conserva antes/después y motivo. |
| Asignar/reasignar equipo o agente | No definido | Capacidad de asignación separada; pertenencia a grupo de notificación no basta. |
| Leer mensajes públicos | No definido | Autorización de caso y alcance funcional. |
| Leer notas internas | No definido | Capacidad más restringida y JIT cuando el contenido sea sensible. |
| Publicar mensaje al comercio | No definido | Capacidad de respuesta pública, distinta de redactar nota privada. |
| Crear/leer nota interna | No definido | Capacidad interna específica y auditoría. |
| Registrar resolución | No definido | Capacidad de resolución con resultado y respuesta publicable. |
| Cerrar/reabrir | No definido | Política de ciclo de vida y capacidades separadas pendientes. |
| Acceder a adjuntos | No definido | Capacidad funcional + JIT cuando corresponda + análisis antimalware satisfactorio. |
| Conciliar, aplicar o reembolsar pago | `platform.billing.reconcile` solo en el alcance de conciliación definido | Flujo financiero independiente; no se deriva de soporte. Reembolso y ajuste requieren su política propia. |
| Solicitar/aprobar/ejecutar acceso privilegiado | `platform.support_access.*` | Solo control JIT; no otorga automáticamente funciones de gestión de casos. |

No crear una familia `platform.support_cases.*` por inferencia. Antes hay que definir los principales reales de plataforma, sus roles, la autoridad de delegación, las operaciones sensibles y la segregación entre solicitante, aprobador y ejecutor.

## 4. Separación entre tres controles

1. **Capacidad funcional:** qué acción puede ejecutar el actor sobre el caso (triage, asignación, mensaje, resolución).
2. **Acceso a datos:** qué campos, mensajes o adjuntos puede leer, y bajo qué alcance.
3. **JIT:** autorización temporal para acceder a datos comerciales sensibles, con caso, motivo, alcance, aprobador, expiración, revocación y auditoría.

Ninguno sustituye a los otros. Ser responsable asignado no concede acceso. Tener JIT no concede facultad de resolver, conciliar o reembolsar. Tener capacidad de publicar una respuesta no permite leer notas privadas fuera del alcance autorizado.

## 5. Reglas de segregación

- Personal de soporte y roles comerciales son identidades y planos de autorización distintos.
- El agente asignado no puede autoaprobar su acceso JIT cuando la política exige actor distinto.
- El actor que gestiona un caso no obtiene autoridad financiera por el contexto del caso.
- Los permisos de conciliación/reembolso/ajuste/reactivación siguen en dominios separados y sujetos a sus políticas versionadas.
- Las capacidades de plataforma deben tener auditoría append-only, motivo y correlación con el caso.
- Workers usan principales técnicos acotados; no heredan permisos humanos ni rol titular tenant.
- Revocación de rol, asignación o JIT debe surtir efecto en nuevas lecturas/acciones; no se confía en caché obsoleta.

## 6. Dependencias y bloqueos

1. Confirmar si existe un sistema corporativo de tickets/casos externo al repositorio.
2. Aprobar códigos y ámbitos tenant para consulta, respuesta, evidencia, descarga y eventual reapertura.
3. Inventariar principales/roles reales de plataforma y decidir capacidades funcionales mínimas por operación.
4. Definir segregación/JIT por operación, incluidos actores distintos cuando corresponda.
5. Verificar físicamente identidad, grants, RLS, vistas/API, auditoría, notificaciones y outbox.
6. Aprobar almacenamiento privado, análisis antimalware, cifrado, URLs temporales, retención y legal hold.
7. Ejecutar pruebas negativas multi-tenant, de visibilidad pública/privada, JIT, revocación y separación financiera.

## 7. Conciliación de la matriz de segregación

El permiso `subscription.payment_review.request_own` aparece en el catálogo y en la matriz técnica con ámbito `self`, delegabilidad condicionada a autoridad y sin segunda aprobación por defecto, porque presentar el reclamo no altera hechos financieros ni el estado contractual.

Faltaba su fila en `MATRIZ_SEGREGACION_POR_PERMISO.md`. Se incorpora con clase mínima `none`, manteniendo auditoría obligatoria de presentación/adjuntos y sin habilitar otras acciones. La matriz se actualiza a 203 códigos, conforme a la cobertura declarada por la matriz técnica. La conciliación física y el conteo ejecutable siguen pendientes.

## 8. Estado

Análisis documental. No se agregaron códigos al catálogo, no se crearon tablas, grants, roles, endpoints ni políticas RLS. No se inspeccionó una cuenta externa de ticketing ni se conectó PostgreSQL. M06 continúa bloqueado.

## 9. Trazabilidad a pruebas de aceptación — 20/12/2026

La matriz `MATRIZ_PRUEBAS_ACEPTACION_SEGURIDAD_CASOS_COMERCIALES_SAAS_PRE_DDL_2026-12-20.md` contiene 64 escenarios propuestos. La cobertura de permisos se verifica principalmente en `CASE-PERM-*`, y se complementa con aislamiento `CASE-ISO-*`, JIT `CASE-JIT-*`, mensajes/adjuntos y separación financiera. Ningún caso puede marcarse PASS hasta disponer de DDL/API/roles reales y ejecutarlo en entorno aislado con rol runtime. La matriz no aprueba permisos ni suple las decisiones pendientes de principales/roles.
