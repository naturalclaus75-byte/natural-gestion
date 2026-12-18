# Revisión física relacional — identidad, tenancy y gobierno de acceso

**Fecha:** 18 de diciembre de 2026.  
**Estado:** revisión documental de cierre relacional; no es DDL ejecutable ni prueba PostgreSQL.  
**Alcance:** identidad global, comercios, sucursales, membresías, roles/permisos, alcances, titularidad, invitaciones, transferencias, recuperación, sesiones y dispositivos.  
**Fuentes:** diccionarios físicos de core y gobierno de identidad, modelo de datos, matriz maestra de entidades, inventario RLS, matriz de relaciones, matriz de roles/permisos, matriz de políticas RLS y seguridad/autenticación.

## 1. Dictamen

La separación entre identidad global (G), tenant/comercio (T), sucursal (B), histórico (H) y operación técnica (X) es correcta como principio. También son correctas las decisiones de no convertir al propietario en un rol ordinario, mantener el catálogo de permisos global, exigir membresía explícita para cada comercio, separar dispositivo global de su vinculación a cada comercio y ejecutar onboarding, aceptación de invitaciones y transferencia de titularidad online y transaccionalmente.

Sin embargo, la documentación aún no alcanza cierre físico. Se detectaron inconsistencias entre el diccionario core y el de gobierno, referencias actoras sin FK tenant-safe completas, relaciones que no prueban que el usuario coincide con la membresía, una contradicción entre la unicidad de membresía y la posibilidad de crear una nueva tras revocación, y controles de alcance que hoy dependen exclusivamente de la API.

Esta revisión no agrega entidades a la matriz maestra de 193 entidades ni selecciona proveedor de identidad. Define las claves y controles que deben cerrarse antes del DDL. Los puntos que requieren una decisión de arquitectura se identifican expresamente como pendientes bloqueantes, sin inventar una implementación.

## 2. Claves candidatas y relaciones base

| Entidad | Clave candidata / unicidad requerida |
|---|---|
| users | PK (id); UNIQUE (email_normalized) |
| businesses | PK (id) |
| branches | PK (id); UNIQUE (business_id,id); UNIQUE (business_id,code); UNIQUE parcial una sucursal principal activa |
| business_memberships | PK (id); UNIQUE (business_id,id); UNIQUE (business_id,user_id); UNIQUE (business_id,id,user_id) |
| roles | PK (id); UNIQUE (business_id,id); UNIQUE (business_id,code) |
| permissions | PK (id); UNIQUE (code) |
| role_permissions | PK (business_id,role_id,permission_id) |
| membership_roles | PK (id); UNIQUE (business_id,id); UNIQUE parcial (business_id,membership_id,role_id) para asignación vigente |
| membership_branch_scopes | PK (business_id,membership_id) |
| membership_branches | PK (business_id,membership_id,branch_id) |
| business_ownership_periods | PK (id); UNIQUE (business_id,id); UNIQUE parcial por business_id para titular vigente |
| business_invitations | PK (id); UNIQUE (business_id,id); UNIQUE (token_hash); UNIQUE (business_id,idempotency_key) |
| business_invitation_roles | PK (business_id,invitation_id,role_id) |
| business_invitation_branches | PK (business_id,invitation_id,branch_id) |
| ownership_transfer_requests | PK (id); UNIQUE (business_id,id); UNIQUE parcial una solicitud abierta por comercio |
| business_recovery_cases | PK (id); expediente global/plataforma con referencia contractual al comercio |
| business_recovery_case_evidence | PK (id); referencia al expediente y al objeto privado |
| business_recovery_case_events | PK (id); historial append-only |
| business_recovery_case_notifications | PK (id); requiere idempotencia por expediente/evento/canal/destinatario |
| auth_sessions | PK (id); índices por usuario/estado/expiración; FK a identidad y dispositivo del mismo usuario |
| registered_devices | PK (id); UNIQUE (user_id,id); UNIQUE (user_id,device_public_id) |
| business_device_registrations | PK (id); UNIQUE (business_id,id); UNIQUE (business_id,device_id) |
| role_permission_events | PK (id); historial append-only; idempotencia por operación/evento |
| membership_scope_events | PK (id); historial append-only; idempotencia por operación/evento |

## 3. Integridad tenant-safe e identidad de los actores

### 3.1 Membresías

- business_memberships(business_id,user_id) es la relación de pertenencia autorizante; una identidad global no obtiene acceso comercial por existir en users.
- Las claves candidatas (business_id,id,user_id) deben utilizarse en toda FK que necesite demostrar simultáneamente que una membresía pertenece al comercio y corresponde a una identidad concreta.
- Las FK de membresía no deben ser reemplazadas por dos FK independientes (una a users y otra a business_memberships) cuando la regla exige que ambos usuarios sean el mismo.
- La recuperación de la identidad global no reactiva membresías suspendidas/revocadas ni roles revocados.

### 3.2 Roles y permisos

- role_permissions(business_id,role_id) referencia roles(business_id,id); permission_id referencia el catálogo global permissions(id).
- membership_roles referencia la membresía y el rol del mismo comercio.
- granted_by_membership_id, assigned_by_membership_id, revoked_by_membership_id, updated_by_membership_id, assigned_by_membership_id de sucursales y actor_membership_id de eventos deben tener FK compuestas a business_memberships(business_id,id). La nulabilidad puede mantenerse para acciones de sistema, pero el tipo de actor debe distinguirlas de una acción humana.
- La concesión/revocación de permisos del rol debe actualizar la proyección role_permissions y anexar role_permission_events en la misma transacción. No permitir que un actor se autoeleve por una modificación de rol que él mismo controla.
- El rol “Propietario” no se asigna en membership_roles; se deriva exclusivamente del período de titularidad vigente.

### 3.3 Alcance por sucursal

- membership_branch_scopes referencia una membresía del mismo comercio.
- membership_branches referencia tanto la membresía como la sucursal con business_id común.
- membership_scope_events.branch_id, cuando no sea NULL, referencia branches(business_id,id); actor_membership_id referencia la membresía del mismo tenant.
- Debe imponerse la coherencia de modo: all_branches no conserva filas de selección; selected_branches requiere al menos una sucursal activa seleccionada. La transición de modo y las filas hijas se confirman juntas y fallan cerradas.
- No alcanza con validar el modo en la API: una escritura directa o una carrera concurrente podría dejar combinaciones incoherentes. Antes del DDL se debe decidir y probar un procedimiento transaccional/constraint trigger diferible que garantice el invariante.

## 4. Titularidad y transferencia

### 4.1 Períodos de titularidad

- business_ownership_periods(business_id,owner_membership_id) referencia la membresía del tenant.
- Además, (business_id,owner_membership_id,owner_user_id) debe referenciar una clave candidata de business_memberships(business_id,id,user_id). Esto garantiza que owner_user_id es realmente el usuario de esa membresía.
- opened_by_user_id y closed_by_user_id son actores globales; deben referenciar users(id). Cuando la acción la ejecuta un miembro del comercio, conservar también la membresía actora o asegurar la correspondencia en el evento de auditoría.
- El índice único parcial impide dos titulares vigentes, pero no garantiza que exista siempre uno. Onboarding y transferencia deben bloquear la fila de businesses y confirmar sin intervalo observable sin titular.
- Los períodos cerrados son inmutables; no se solapan. Para impedir solapamientos históricos, usar exclusión temporal por comercio o serialización transaccional con prueba concurrente.

### 4.2 Solicitudes de transferencia

- Las referencias de titular saliente y entrante deben usar FK compuestas que incluyan business_id, membership_id y user_id; dos FK separadas no prueban identidad coincidente.
- La solicitud debe demostrar que el titular saliente coincide con el período vigente al iniciar y al finalizar.
- La identidad entrante debe estar autenticada y aceptar expresamente; si no existe membresía, su creación/validación debe ocurrir antes de abrir el período de titularidad y dentro de la misma operación atómica.
- El titular entrante y saliente deben ser distintos.
- Índice único parcial para estados abiertos; transiciones de estado con marcas temporales coherentes y actor. La finalización bloquea comercio, solicitud y período vigente, y crea cierre/apertura/evento en una única transacción.
- Incorporar clave de idempotencia para iniciar/finalizar; reintentar no puede abrir dos períodos ni ejecutar dos transferencias.
- Una solicitud cancelada, rechazada o expirada no altera el titular vigente.

## 5. Invitaciones

- business_invitations.invited_by_membership_id y revoked_by_membership_id deben referenciar membresías del mismo comercio.
- invited_user_id, cuando exista, debe corresponder al email normalizado de destinatario verificado; la igualdad de email es una validación transaccional de identidad, no una FK.
- accepted_by_user_id debe coincidir con invited_user_id si este último fue fijado; además, el email verificado del usuario debe coincidir con recipient_email_normalized.
- business_invitation_roles y business_invitation_branches deben referenciar invitación, rol/sucursal y comercio mediante FK compuestas.
- CHECK/trigger diferible: si proposed_scope_mode='all_branches', no puede haber filas en business_invitation_branches; si es 'selected_branches', debe haber al menos una.
- Una invitación aceptada no vuelve a consumirse. Revocar, reemplazar o expirar invalida el token en servidor. token_hash es único global y nunca se almacena el token claro.
- Aceptación idempotente: bloquear invitación, validar hash, vencimiento, estado, email, autoridad del invitante, roles y alcance; crear o resolver membresía y asignaciones en una transacción.
- Los roles propuestos deben validarse nuevamente al aceptar: pueden haber sido desactivados o revocados desde la emisión de la invitación.

## 6. Contradicción de ciclo de vida de membresías

El diccionario core establece UNIQUE (business_id,user_id) y a la vez plantea que, tras revocar, se podría crear una nueva membresía. Ambas reglas son incompatibles si la fila revocada se conserva históricamente.

**Cierre recomendado sin agregar entidad:** mantener una sola fila de membresía por identidad y comercio durante toda la vida del tenant. Una nueva invitación a un usuario previamente revocado inicia una transición explícita y auditada de esa misma membresía (o un flujo de reactivación controlado), con alcance y roles revisados desde cero. Nunca reactivar automáticamente ni restaurar permisos previos. Si el negocio exige múltiples períodos independientes de membresía, será necesario separar la identidad estable de la historia de períodos y revisar la matriz maestra; no se debe simular esa historia duplicando filas que contradicen la unicidad actual.

## 7. Sesiones, dispositivos e identidad del proveedor

### 7.1 Sesiones

- auth_sessions.user_id referencia users(id).
- Si device_id no es NULL, usar FK compuesta (user_id,device_id) → registered_devices(user_id,id); así una sesión no puede asociarse al dispositivo de otra persona.
- provider_issuer y provider_subject identifican al sujeto del proveedor, pero el diccionario no define aún cómo se vinculan de manera durable y única con users. No utilizar email como sustituto de esa identidad.
- La sesión debe validar emisor, audiencia, sujeto, expiración, estado de usuario, revocación, membresía, permisos y suscripción. La sesión global no equivale a una sesión autorizada para un comercio.
- Si se emiten refresh tokens propios, definir familia, hash, rotación, detección de reutilización, revocación y caducidad. Si el proveedor los administra, no duplicarlos.
- No reactivar sesiones revocadas/expiradas/comprometidas. IP y agente se minimizan y retienen por plazo explícito.

### 7.2 Vinculación de identidad externa — pendiente bloqueante de arquitectura

La documentación deja pendiente el proveedor de identidad y el enlace issuer + subject. auth_sessions es un registro de sesiones, no necesariamente un registro permanente de identidades externas: un mismo usuario puede tener múltiples sesiones y, eventualmente, más de un proveedor.

Antes del DDL se debe elegir explícitamente una de estas estrategias:
1. Un único proveedor: incorporar al modelo de usuario una identidad externa única e inmutable, con restricción UNIQUE sobre emisor+sujeto.
2. Varios proveedores: modelar una relación de identidades externas vinculadas a users, con UNIQUE global por emisor+sujeto, verificación de control y flujo seguro de vinculación/desvinculación.

No se añade esa estructura en esta revisión porque requiere elegir la arquitectura de autenticación y podría modificar el conteo de entidades. No vincular cuentas por coincidencia de email sin prueba de control de ambas identidades.

### 7.3 Dispositivos y registros por comercio

- registered_devices(user_id,id) debe ser clave candidata para que sesiones y registros tenant puedan validar titular.
- business_device_registrations(user_id,device_id) referencia registered_devices(user_id,id); (business_id,membership_id,user_id) referencia business_memberships(business_id,id,user_id).
- revoked_by_membership_id referencia membresía del mismo comercio. revoked_by_user_id en dispositivo global referencia users(id).
- Revocar un vínculo comercio-dispositivo no revoca el dispositivo en otros comercios; revocar el dispositivo global invalida todos sus vínculos y sesiones.
- La revocación se valida server-side en cada sincronización. La cola offline pendiente se conserva para revisión; no se acepta una operación posterior solo por el reloj local.

## 8. Recuperación excepcional de comercio

- business_recovery_cases pertenece al plano de plataforma G/X aunque tenga business_id como referencia contractual; no debe recibir RLS tenant ordinaria ni ser visible a administradores del comercio.
- requester_user_id, revisores y actores humanos de evidencia deben referenciar users(id); el caso referencia businesses(id).
- Evidencia, eventos y notificaciones deben tener FK a business_recovery_cases(id); storage_object_id debe apuntar a metadatos privados de almacenamiento de plataforma, no a una URL pública.
- business_recovery_case_events.actor_type + actor_id es una referencia polimórfica sin integridad. Reemplazar por referencias actoras tipadas (usuario humano o principal de servicio) con CHECK XOR, o una tabla de principales de plataforma que pueda referenciarse con FK. No conservar un UUID libre como supuesto actor válido.
- business_recovery_case_notifications necesita clave idempotente por caso, evento, canal y destinatario lógico para evitar envíos duplicados.
- La lectura de expediente/evidencia se audita. El revisor no aprueba su propio expediente; solicitante, operador y decisor deben estar separados cuando corresponda.
- La recuperación no reactiva membresías ni concede acceso. Una decisión aprobada habilita un procedimiento separado y auditado para transferencia o recuperación de identidad.

## 9. Restricciones temporales, estados y borrado

- Todos los estados enumerados deben tener CHECK y coherencia entre estado y timestamps: accepted_at, revoked_at, vencimiento, completed_at, cancelled_at, etc. Si no existe columna de transición explícita, definirla antes del DDL.
- Vigencias de titularidad no se solapan; el período vigente es único. La existencia continua de titular se garantiza por procedimientos transaccionales de onboarding/transferencia.
- Sucursal principal: UNIQUE parcial por comercio; cambios de principal se realizan en una transacción para evitar cero o dos sucursales principales activas.
- businesses.status (active,closed) es independiente del estado de suscripción. Cerrar el comercio exige procedimiento definitivo de baja/retención; suspensión contractual no modifica el estado administrativo.
- Identidad, membresías, titularidad, eventos, sesiones relevantes y documentos de recuperación no se borran físicamente por endpoints comerciales. Se revocan/cierran y se conservan conforme a retención y obligaciones legales.
- Definir política de eliminación/anonimización de datos personales que concilie derecho aplicable con auditoría e integridad histórica; no incluir secretos en auditoría.

## 10. RLS, autorización y privilegios

| Grupo | Ámbito | Regla de SELECT | Escritura |
|---|---|---|---|
| users | G | Propia identidad; otros perfiles solo por flujos mínimos autorizados | Proveedor/servicio de identidad |
| permissions | G | Catálogo mínimo de solo lectura | Migración/plataforma |
| businesses, branches | T/B | Tenant exacto; sucursales según alcance | Onboarding y permisos administrativos |
| Membresías, roles, alcances e invitaciones | T/B/X | Propia membresía o administración autorizada; token de invitación solo por endpoint | Servicio transaccional; cambios auditados |
| Titularidad y transferencias | T/H | Titular/administración con permiso específico | Servicio de dominio; sin UPDATE/DELETE ordinario de historia |
| Sesiones y dispositivos globales | G/X | Usuario propietario; seguridad autorizada para revocar | Servicio de identidad/seguridad |
| Registros de dispositivo por comercio | T/X | Usuario y membresía vinculados dentro del tenant | API/worker con dispositivo validado |
| Expedientes de recuperación | G/X | Revisor asignado y servicio de plataforma | Servicio de recuperación segregado |
| Eventos de permisos/alcances | H/T | Permiso de auditoría/administración | Append-only por transacción de dominio |

Reglas obligatorias:
- RLS habilitado y forzado en tablas T/B/H/X tenant-scoped. Las tablas G/X de plataforma usan privilegios y servicios segregados, no un tenant ficticio.
- Runtime comercial no tiene SUPERUSER, BYPASSRLS ni propiedad de tablas; migraciones y servicios de plataforma usan credenciales separadas.
- El contexto de tenant/usuario/sucursal se fija localmente por transacción desde backend confiable; contexto ausente o inválido falla cerrado.
- RLS limita tenant; API aplica permisos, titularidad, membresía activa, estado de suscripción y alcance de sucursal.
- No exponer invitaciones, sesiones, dispositivos ni expedientes mediante consultas directas no autorizadas.
- No usar bypass general para recuperación. Toda función privilegiada debe tener propietario, search_path y permisos mínimos, y pruebas específicas.
- Los intentos denegados sensibles y las lecturas de expedientes se auditan sin registrar secretos.

## 11. Invariantes transaccionales y concurrencia

1. **Onboarding:** comercio, sucursal principal, membresía titular, alcance, roles iniciales y período de titularidad se crean como una unidad lógica; no publicar comercio incompleto.
2. **Invitación:** bloqueo de invitación; validación de token/email/estado/autoridad; creación o transición de membresía; asignación de roles y sucursales; consumo de token; todo o nada.
3. **Cambio de alcance:** bloqueo de membresía; preparar selección; cambiar modo y registrar evento en una transacción.
4. **Cambio de roles/permisos:** bloqueo de membresía/rol; comprobar autoridad y evitar autoelevación; modificar proyección y anexar evento en la misma transacción.
5. **Transferencia:** bloqueo de comercio, solicitud y titular vigente; comparar titular saliente; validar aceptación y autenticación reciente de ambos; cerrar/abrir períodos y auditar en una transacción.
6. **Recuperación:** expediente y decisión segregados; la decisión no cambia titularidad directamente; ejecución posterior con autorización reforzada.
7. **Sesión/dispositivo:** revocación server-side e invalidación de credenciales relacionadas; la propagación offline ocurre al reconectar, preservando operaciones pendientes para revisión.
8. Todas las operaciones reintentables usan idempotencia con ámbito claro; misma clave y payload distinto genera conflicto, no un segundo efecto.

## 12. Casos de aceptación

1. Una persona puede pertenecer a varios comercios; cada comercio solo ve su propia membresía.
2. Una FK compuesta rechaza una membresía/rol/sucursal de otro comercio.
3. Una membresía con user_id distinto al usuario declarado en titularidad, transferencia o dispositivo se rechaza.
4. Una persona revocada y nuevamente invitada no duplica membresía ni restaura roles/alcances anteriores.
5. No hay dos titulares vigentes ni transferencia confirmada sin titular.
6. Dos transferencias concurrentes del mismo comercio no pueden completar ambas.
7. Una transferencia requiere autenticación reciente y aceptación autenticada del entrante.
8. Invitación expirada, revocada, consumida o destinada a otro email no se acepta.
9. Reintentar aceptación no duplica membresía, roles, alcance ni evento.
10. Invitación con alcance all_branches y filas hijas de sucursal es rechazada; selected_branches vacío es rechazado.
11. Un actor no puede asignar permisos superiores a su autoridad ni autoelevarse.
12. El rol Propietario no puede asignarse como rol ordinario.
13. Una sesión no puede vincularse al dispositivo de otro usuario.
14. Revocar dispositivo global invalida todos sus vínculos; revocar vínculo tenant no afecta otros comercios.
15. Sesión revocada/expirada/comprometida y dispositivo revocado no autorizan operaciones nuevas.
16. Un expediente de recuperación no puede ser leído por roles comerciales ni autoaprobado por su solicitante/revisor.
17. Reutilización de refresh token rotado invalida la familia, si el backend adopta tokens propios.
18. RLS impide lectura/escritura cross-tenant, incluyendo tablas auxiliares e históricas.
19. Pool de conexiones no conserva tenant, actor ni sucursal entre transacciones.
20. Eventos históricos de gobierno no admiten UPDATE/DELETE desde runtime.

## 13. Hallazgos y acciones previas al DDL

| ID | Hallazgo | Acción de cierre |
|---|---|---|
| ID-01 | Titularidad guarda user_id y membership_id sin FK que garantice que coinciden | FK compuesta con business_memberships(business_id,id,user_id) |
| ID-02 | Transferencia repite identidades y membresías sin FK compuesta de coincidencia | FK compuestas saliente/entrante tenant-safe |
| ID-03 | Sesión vincula device_id sin demostrar propietario | FK compuesta (user_id,device_id) |
| ID-04 | Actores membership de varias tablas no tienen FK completas consistentes entre diccionarios | Unificar todas las FK actoras tenant-safe |
| ID-05 | Revocar membresía y crear otra contradice UNIQUE comercio+usuario | Una membresía estable por usuario/tenant; reactivación explícita auditada o rediseño formal de períodos |
| ID-06 | El modo de alcance depende parcialmente de validación API | Constraint trigger/procedimiento transaccional y pruebas de concurrencia |
| ID-07 | Identidad externa no tiene vínculo durable definido | Elegir proveedor y estrategia single/multi-provider antes de DDL |
| ID-08 | Eventos de recuperación usan actor_type/actor_id polimórfico | Referencias actoras tipadas o catálogo de principales de plataforma |
| ID-09 | Notificaciones de recuperación carecen de idempotencia declarada | UNIQUE de operación por caso/evento/canal/destinatario |
| ID-10 | Transferencias no declaran idempotencia propia ni validación temporal integral | Clave idempotente y CHECK/transiciones auditadas |
| ID-11 | Invitación no demuestra por FK la correspondencia entre usuario aceptante y email | Validación transaccional contra email verificado; no confiar en email enviado por cliente |
| ID-12 | Algunas FK actoras/relaciones están descritas solo en un diccionario y no en el core | Sincronizar diccionario core, gobierno, matriz relacional e inventario RLS |

## 14. Pendientes bloqueantes y decisiones de arquitectura

1. Seleccionar proveedor de identidad y decidir vínculo único o múltiple de identidades externas.
2. Definir ventana exacta de autenticación reciente, expiraciones de invitaciones/transferencias, límites de intentos y retención de IP/agente/evidencias.
3. Cerrar la regla de reingreso de una persona revocada: se propone reactivar la misma membresía con flujo explícito y sin restaurar roles/alcances.
4. Resolver si las restricciones de alcance se implementan con constraint triggers diferibles o procedimientos transaccionales protegidos.
5. Definir principales de plataforma para eventos de recuperación sin referencias polimórficas.
6. Cerrar DDL, RLS SQL, índices, permisos reales y pruebas automatizadas de aislamiento, concurrencia y recuperación.

## 15. Conclusión

La arquitectura de identidad y gobierno es coherente, pero requiere estas correcciones antes de considerarse físicamente cerrada. Los riesgos principales no son de nomenclatura: son asociaciones que podrían aceptar identidades no coincidentes, contradicciones de ciclo de vida, autorizaciones dependientes solo de API y ausencia de una estrategia durable para vincular identidades externas.

Esta revisión es documental. No se creó DDL, migración, tabla PostgreSQL, autenticación, API ni código de aplicación. No se ejecutaron pruebas SQL. No se modificó Natural Claus.


## 15. Cierre documental del catálogo y delegación de permisos — 18 de diciembre de 2026

Se centralizó el catálogo de códigos en [CATALOGO_ATOMICO_PERMISOS.md](CATALOGO_ATOMICO_PERMISOS.md). Se cierran estas reglas de gobierno:

1. En v1 no existen grants permanentes directos a membresías; los permisos comerciales se derivan de roles vigentes y su proyección `role_permissions`.
2. Se admiten roles personalizados por comercio, sin códigos de plataforma ni capacidades fuera de la autoridad de delegación del actor.
3. Una membresía con varios roles recibe la unión de permisos; el alcance de sucursal de la membresía es una restricción independiente.
4. Propietario sigue derivándose de titularidad y no es asignable como rol. El sistema vincula un rol reservado `titular_operativo` a la membresía titular para materializar sus permisos comerciales; el rol no es personalizable ni asignable manualmente.
5. La delegación de permisos requiere autoridad explícita; permisos especiales exigen facultad adicional y marca de delegabilidad. No hay autoelevación.
6. Las excepciones son autorizaciones de operación única, con motivo, actor/autorizador, caducidad e idempotencia; no crean grants permanentes.

No se agregan entidades. La ejecución de estos controles, el mapeo de códigos a catálogo global, DDL, RLS y pruebas siguen pendientes.


## 16. Conciliación física de la clasificación de permisos — 18 de diciembre de 2026

Se contrastó la matriz técnica de clasificación con el modelo vigente:

- `permissions` es catálogo global con PK `id` y UNIQUE `code`.
- `role_permissions` es una proyección tenant-scoped con PK compuesta `(business_id, role_id, permission_id)`.
- `membership_roles` vincula membresías y roles del mismo comercio.
- `role_permission_events` conserva los cambios append-only.

La clasificación de `is_special`, `is_delegable`, ámbito y segregación es metadato del catálogo global; no concede permisos por sí misma. La asociación tenant debe bloquear permisos `platform` y permisos no delegables. La única excepción de sistema documentada es la composición controlada de `titular_operativo` para capacidades comerciales del titular. La autoridad de gobierno del Propietario permanece derivada de titularidad y no se materializa insertando `security.*` en roles comerciales.

No se agregan entidades. Se incorpora el detalle de restricciones al diccionario físico de gobierno. Permanecen pendientes: cotejar si los metadatos ya tienen columnas, definir tipos/checks/índices exactos, definir el mecanismo de protección del rol reservado, escribir DDL y RLS, y ejecutar pruebas PostgreSQL.


## 12. Conciliación de columnas y separación plataforma/tenant

La revisión columna por columna queda cerrada documentalmente en [CONCILIACION_FISICA_CATALOGO_PERMISOS.md](CONCILIACION_FISICA_CATALOGO_PERMISOS.md). El catálogo existente ya define `description`, `is_active`, `created_at` e `is_sensitive`; se conserva `is_sensitive` como dimensión distinta de `is_special`. Se agregan los metadatos `catalog_scope`, `is_special`, `is_delegable`, `scope_type`, `segregation_policy` y `updated_at`.

Se elige un único catálogo global con separación explícita por `catalog_scope`. Una FK compuesta desde `role_permissions`, junto con el discriminador hijo restringido a `tenant`, bloquea estructuralmente permisos `platform`. El rol reservado se identifica con `system_role_key='titular_operativo'` y solo puede asignarse/componerse mediante origen de sistema vinculado al período de titularidad vigente.

No se agregan entidades. Quedan pendientes el registro versionado de políticas de segregación, los permisos parametrizados de informes, la matriz definitiva de constraints/triggers/grants/RLS y las pruebas PostgreSQL. Esta revisión no contiene DDL ejecutable.


## 17. Gobierno de políticas y comercios unipersonales

El tratamiento unipersonal se define en [MATRIZ_DISPARADORES_APROBACIONES_POR_OPERACION.md](MATRIZ_DISPARADORES_APROBACIONES_POR_OPERACION.md). El titular único puede publicar cambios de política que solo endurezcan los controles si el servidor verifica el diff contra la política vigente y el mínimo de plataforma, exige autenticación reciente, motivo y auditoría. No puede autoaprobar elevaciones propias, excepciones comerciales ni operaciones que exijan un segundo actor.

Si una operación protegida requiere segundo actor y no existe otra membresía humana elegible, permanece pendiente/bloqueada; no se crea un aprobador ficticio ni se usa personal de plataforma como aprobador comercial ordinario. La autoridad de titularidad continúa derivándose de `business_ownership_periods`; este mecanismo no convierte al Propietario en rol asignable ni concede grants permanentes.
