# Diccionario físico — gobierno de identidad, titularidad, invitaciones y sesiones

**Estado:** especificación física propuesta para revisión; no es DDL ejecutable ni implementación.
**Dependencias:** `DICCIONARIO_FISICO_CORE_IDENTIDAD_TENANCY.md`, `IDENTIDAD_TITULARIDAD_Y_RECUPERACION.md`, `SEGURIDAD_AUTENTICACION_SESIONES_RLS.md` y `MATRIZ_ROLES_PERMISOS.md`.
**Objetivo:** cerrar las entidades auxiliares que gobiernan titularidad, invitaciones, recuperación, sesiones y trazabilidad de autorizaciones.

## 1. Convenciones y decisiones estructurales

- UUID para identificadores; `TIMESTAMPTZ` para instantes UTC; marcas temporales generadas por servidor.
- Las entidades comerciales auxiliares incluyen `business_id` y FK compuestas hacia el tenant. Las entidades globales de identidad/seguridad no reciben un `business_id` artificial.
- Estados como `TEXT` con `CHECK`; no usar ENUM mientras la evolución de estados requiera migraciones frecuentes.
- No almacenar contraseñas, tokens de acceso/renovación en claro, tokens de invitación en claro, códigos MFA ni secretos de proveedor.
- Los eventos confirmados de gobierno y seguridad son append-only. Los estados operativos pueden tener una proyección mutable, pero cada transición relevante debe dejar evento auditable.
- El backend fija el tenant y el actor desde identidad autenticada. Un identificador enviado por el cliente nunca constituye autoridad.
- Las operaciones de titularidad, invitación, recuperación, roles y sesiones son online. Android offline no puede iniciarlas ni aprobarlas.

## 2. Titularidad e historial — `business_ownership_periods`

**Ámbito:** T/H. Representa períodos históricos de titularidad; no es un rol ordinario.

| Columna | Tipo | Nulo | Regla |
|---|---|---:|---|
| `id` | UUID | No | PK |
| `business_id` | UUID | No | Tenant |
| `owner_user_id` | UUID | No | Identidad titular |
| `owner_membership_id` | UUID | No | Membresía de esa identidad en el comercio |
| `valid_from` | TIMESTAMPTZ | No | Inicio efectivo, servidor |
| `valid_to` | TIMESTAMPTZ | Sí | Fin exclusivo; NULL si vigente |
| `opened_by_user_id` | UUID | No | Actor que inició/confirmó el período |
| `closed_by_user_id` | UUID | Sí | Actor que cerró el período |
| `transfer_request_id` | UUID | Sí | Solicitud que originó el cambio, si aplica |
| `created_at` | TIMESTAMPTZ | No | Servidor |

Restricciones e invariantes:
- PK `(id)`; UNIQUE `(business_id,id)`.
- FK compuesta `(business_id,owner_membership_id,owner_user_id)` a `business_memberships(business_id,id,user_id)`, además de FK global de `owner_user_id` a `users(id)` si se conserva explícitamente como referencia directa. La FK triple es la que demuestra que la identidad titular coincide con la identidad de la membresía; dos FK independientes no sustituyen esa garantía.
- FK a la solicitud de transferencia se incorpora después de crear ambas tablas, o se agrega como restricción diferida en migración.
- CHECK `valid_to IS NULL OR valid_to > valid_from`.
- Índice único parcial `UNIQUE(business_id) WHERE valid_to IS NULL`: como máximo un titular vigente.
- Índice por `(business_id,valid_from DESC)` para historial.
- El titular debe corresponder al usuario de la membresía, que debe estar activa al abrir el período.
- No se elimina ni modifica un período cerrado. La transferencia cierra el período anterior y abre el nuevo dentro de una única transacción serializada por comercio.
- La protección de “siempre un titular” se garantiza además en el servicio transaccional de onboarding/transferencia: el índice parcial evita dos titulares, pero por sí solo no impide un intervalo vacío.
- El titular no se inserta en `membership_roles`; la autoridad de propietario se deriva de este registro vigente. La UI puede presentar el rótulo “Propietario”.

## 3. Invitaciones — `business_invitations`

**Ámbito:** T/X. La invitación es una solicitud pendiente, no una membresía activa ni un permiso.

| Columna | Tipo | Nulo | Regla |
|---|---|---:|---|
| `id` | UUID | No | PK |
| `business_id` | UUID | No | Tenant |
| `recipient_email_normalized` | TEXT | No | Email normalizado con la misma regla global |
| `invited_user_id` | UUID | Sí | Se completa si la identidad ya existe y coincide |
| `token_hash` | BYTEA | No | Hash criptográfico del token aleatorio; nunca token claro |
| `proposed_scope_mode` | TEXT | No | `all_branches` o `selected_branches` |
| `status` | TEXT | No | `pending`, `accepted`, `revoked`, `expired`, `superseded` |
| `invited_by_membership_id` | UUID | No | Membresía invitante |
| `expires_at` | TIMESTAMPTZ | No | Vencimiento |
| `accepted_at` | TIMESTAMPTZ | Sí | Aceptación autenticada |
| `accepted_by_user_id` | UUID | Sí | Identidad aceptante |
| `revoked_at` | TIMESTAMPTZ | Sí | Revocación |
| `revoked_by_membership_id` | UUID | Sí | Actor revocante |
| `idempotency_key` | TEXT | No | Clave única por comercio para creación/reintento |
| `created_at` | TIMESTAMPTZ | No | Servidor |
| `updated_at` | TIMESTAMPTZ | No | Servidor |

Restricciones e invariantes:
- PK `id`; UNIQUE `(business_id,id)`; UNIQUE `(token_hash)`; UNIQUE `(business_id,idempotency_key)`.
- FK compuesta a membresía invitante; FK opcional a `users`.
- CHECK de estados y coherencia de fechas; índice parcial para invitaciones pendientes por comercio/email.
- El hash se calcula en servidor con un algoritmo criptográfico adecuado y token de alta entropía; el token claro solo se entrega una vez al destinatario por canal seguro y nunca se registra.
- Aceptación: autenticación válida + control verificado del email destinatario + token vigente no usado + autoridad vigente del invitante + aprobación de los roles/alcances propuestos.
- El servidor consume la invitación y crea/activa membresía, alcance y asignaciones autorizadas dentro de una transacción idempotente. La repetición devuelve el resultado previo sin duplicar membresías ni permisos.
- Los roles propuestos se guardan como filas hijas, no como JSON no validado. Se define `business_invitation_roles` y `business_invitation_branches` abajo.
- Revocar o reemplazar una invitación invalida inmediatamente su token. Una invitación expirada no puede aceptarse.
- No se permite que el cliente elija permisos fuera de la propuesta aprobada por el invitante.

### 3.1 Roles propuestos — `business_invitation_roles`

| Columna | Tipo | Nulo | Regla |
|---|---|---:|---|
| `business_id` | UUID | No | Tenant |
| `invitation_id` | UUID | No | Invitación |
| `role_id` | UUID | No | Rol del mismo tenant |
| `created_at` | TIMESTAMPTZ | No | Servidor |

PK `(business_id,invitation_id,role_id)`; FK compuesta a invitación y rol. No se admite el rol Propietario.

### 3.2 Sucursales propuestas — `business_invitation_branches`

| Columna | Tipo | Nulo | Regla |
|---|---|---:|---|
| `business_id` | UUID | No | Tenant |
| `invitation_id` | UUID | No | Invitación |
| `branch_id` | UUID | No | Sucursal del mismo tenant |
| `created_at` | TIMESTAMPTZ | No | Servidor |

PK `(business_id,invitation_id,branch_id)`; FK compuestas a invitación y sucursal. Si la invitación propone `all_branches`, no se cargan sucursales individuales. El modo propuesto se conserva en una columna `proposed_scope_mode` de `business_invitations` (`all_branches` o `selected_branches`).

## 4. Transferencia de titularidad — `ownership_transfer_requests`

**Ámbito:** T/H. La solicitud coordina la aceptación; la titularidad efectiva solo cambia al confirmar transaccionalmente.

| Columna | Tipo | Nulo | Regla |
|---|---|---:|---|
| `id` | UUID | No | PK |
| `business_id` | UUID | No | Tenant |
| `current_owner_user_id` | UUID | No | Titular saliente |
| `current_owner_membership_id` | UUID | No | Membresía titular saliente |
| `incoming_owner_user_id` | UUID | No | Identidad entrante |
| `incoming_owner_membership_id` | UUID | Sí | Membresía entrante; se crea/valida antes de confirmar |
| `status` | TEXT | No | `pending_acceptance`, `accepted`, `completed`, `cancelled`, `expired`, `rejected` |
| `initiated_at` | TIMESTAMPTZ | No | Servidor |
| `current_owner_reauthenticated_at` | TIMESTAMPTZ | No | Autenticación reciente verificada |
| `accepted_at` | TIMESTAMPTZ | Sí | Aceptación expresa entrante |
| `incoming_owner_reauthenticated_at` | TIMESTAMPTZ | Sí | Autenticación reciente entrante |
| `expires_at` | TIMESTAMPTZ | No | Caducidad configurable |
| `completed_at` | TIMESTAMPTZ | Sí | Confirmación atómica |
| `cancelled_at` | TIMESTAMPTZ | Sí | Cancelación |
| `reason` | TEXT | Sí | Motivo declarado |
| `created_at` | TIMESTAMPTZ | No | Servidor |
| `updated_at` | TIMESTAMPTZ | No | Servidor |

Restricciones e invariantes:
- PK `id`; UNIQUE `(business_id,id)`; FK compuestas a membresías saliente/entrante y FK a identidades globales.
- CHECK que impide que usuario saliente y entrante sean el mismo.
- Una sola solicitud abierta por comercio mediante índice único parcial para estados `pending_acceptance` y `accepted`.
- La solicitud requiere titular vigente iniciador, autenticación reciente del saliente, aceptación autenticada del entrante y autenticación reciente del entrante.
- La finalización bloquea la fila de `businesses` y el período vigente; comprueba que no cambió el titular desde el inicio; cierra período anterior, abre nuevo período y registra auditoría en una transacción.
- No hay estado persistente en el que ambos titulares estén vigentes ni una transacción confirmada sin titular.
- El titular anterior pierde autoridad derivada de titularidad al confirmar. Conserva solo roles ordinarios que el nuevo titular le asigne mediante un paso autorizado y separado.
- Cancelación, rechazo y expiración no alteran titularidad.
- No se ejecuta offline ni por soporte ordinario.

## 5. Recuperación excepcional — `business_recovery_cases`

**Ámbito:** G/X de plataforma, con referencia al comercio afectado. No es visible por RLS comercial ordinaria.

| Columna | Tipo | Nulo | Regla |
|---|---|---:|---|
| `id` | UUID | No | PK |
| `business_id` | UUID | No | Comercio afectado |
| `requester_user_id` | UUID | No | Identidad solicitante, si existe |
| `claimed_email_normalized` | TEXT | Sí | Email declarado, no prueba de identidad |
| `case_type` | TEXT | No | `identity_access`, `ownership` |
| `status` | TEXT | No | `submitted`, `evidence_required`, `under_review`, `approved`, `rejected`, `appealed`, `closed` |
| `reason` | TEXT | No | Motivo inicial |
| `assigned_reviewer_id` | UUID | Sí | Revisor interno autorizado |
| `second_reviewer_id` | UUID | Sí | Revisión independiente cuando corresponda |
| `submitted_at` | TIMESTAMPTZ | No | Servidor |
| `decided_at` | TIMESTAMPTZ | Sí | Decisión |
| `closed_at` | TIMESTAMPTZ | Sí | Cierre |
| `created_at` | TIMESTAMPTZ | No | Servidor |
| `updated_at` | TIMESTAMPTZ | No | Servidor |

- PK `id`; FK a `businesses` y a identidades globales según corresponda.
- El expediente no concede acceso al tenant, no activa membresías ni cambia titularidad por sí solo.
- Evidencias se guardan en almacenamiento privado de plataforma mediante referencias opacas y metadatos mínimos, no como URLs públicas ni blobs abiertos al comercio.
- `business_recovery_case_evidence`: `id UUID PK`, `case_id UUID`, `storage_object_id UUID`, `evidence_type TEXT`, `uploaded_by_user_id UUID NULL`, `uploaded_at TIMESTAMPTZ`, `integrity_hash BYTEA`, `status TEXT`. Acceso restringido a revisores del expediente; nunca a todos los administradores del comercio.
- `business_recovery_case_events`: `id UUID PK`, `case_id UUID`, `actor_type TEXT`, `actor_id UUID NULL`, `event_type TEXT`, `from_status TEXT NULL`, `to_status TEXT NULL`, `reason TEXT NULL`, `created_at TIMESTAMPTZ`. Append-only.
- `business_recovery_case_notifications`: `id UUID PK`, `case_id UUID`, `channel TEXT`, `recipient_reference TEXT`, `event_type TEXT`, `status TEXT`, `attempt_count INTEGER`, `last_attempt_at TIMESTAMPTZ NULL`, `delivered_at TIMESTAMPTZ NULL`. No guardar contenido sensible innecesario.
- Decisión de cambio de titularidad requiere revisor independiente, evidencia suficiente, notificación y un procedimiento de ejecución separado que crea una transferencia/acto de titularidad auditado. Soporte no puede adjudicarla informalmente ni asumir sesión del usuario.
- Separar al solicitante, operador de soporte y revisor/decisor; no autoaprobación. Registrar apelación como nuevo evento y conservar decisión previa.

## 6. Sesiones — `auth_sessions`

**Ámbito:** G/X. Registro de sesiones de aplicación asociadas a una identidad global; el proveedor externo sigue siendo autoridad de autenticación.

| Columna | Tipo | Nulo | Regla |
|---|---|---:|---|
| `id` | UUID | No | PK interno |
| `user_id` | UUID | No | Identidad global |
| `provider_issuer` | TEXT | No | Emisor esperado |
| `provider_subject` | TEXT | No | Sujeto autenticado, sin asumir email como identificador |
| `provider_session_reference` | TEXT | Sí | Referencia opaca si el proveedor la ofrece |
| `refresh_token_hash` | BYTEA | Sí | Solo si la arquitectura exige persistir token de renovación propio |
| `status` | TEXT | No | `active`, `revoked`, `expired`, `compromised` |
| `created_at` | TIMESTAMPTZ | No | Servidor |
| `last_seen_at` | TIMESTAMPTZ | No | Servidor |
| `expires_at` | TIMESTAMPTZ | No | Vencimiento absoluto |
| `revoked_at` | TIMESTAMPTZ | Sí | Revocación |
| `revocation_reason` | TEXT | Sí | Motivo controlado |
| `device_id` | UUID | Sí | Dispositivo registrado |
| `mfa_level` | TEXT | Sí | Nivel/resultado verificado, nunca secreto MFA |
| `last_ip_hash` | BYTEA | Sí | Solo si se justifica; preferir minimización/retención |
| `user_agent_summary` | TEXT | Sí | Resumen minimizado, no fingerprint |

Restricciones e invariantes:
- PK `id`; FK a `users` y opcional a `registered_devices`.
- Índices por `(user_id,status,last_seen_at)`, `expires_at` y `device_id`.
- No persistir access tokens ni refresh tokens en claro. Si se usa rotación administrada íntegramente por proveedor, no duplicar tokens: guardar solo referencia de sesión y estado mínimo.
- Si el backend emite credencial de renovación propia, almacenar hash no reversible, rotar en cada uso y detectar reutilización; invalidar familia de tokens ante reuse.
- Una sesión revocada/expirada/comprometida no se reactiva. Nuevo login crea sesión nueva.
- La API valida sesión, emisor, audiencia, expiración, estado de usuario, membresía, permisos y suscripción en cada operación sensible.
- IP y agente de usuario se minimizan y tienen retención limitada por política; no usar huella invasiva de dispositivo.

## 7. Dispositivos — `registered_devices`

**Ámbito:** G/X. El dispositivo pertenece a una identidad global, no a un comercio concreto; el alcance comercial deriva de las membresías del usuario.

| Columna | Tipo | Nulo | Regla |
|---|---|---:|---|
| `id` | UUID | No | PK opaco generado por servidor |
| `user_id` | UUID | No | Identidad propietaria |
| `device_public_id` | UUID | No | Identificador aleatorio de instalación, no ID de hardware |
| `platform` | TEXT | No | `android`, `web`, otros admitidos |
| `display_name` | TEXT | Sí | Nombre editable por usuario |
| `app_version` | TEXT | Sí | Versión reportada |
| `public_key` | BYTEA | Sí | Clave pública solo si se adopta vinculación criptográfica |
| `status` | TEXT | No | `active`, `revoked`, `retired` |
| `registered_at` | TIMESTAMPTZ | No | Servidor |
| `last_seen_at` | TIMESTAMPTZ | Sí | Servidor |
| `revoked_at` | TIMESTAMPTZ | Sí | Revocación |
| `revoked_by_user_id` | UUID | Sí | Usuario o proceso de seguridad |

Restricciones:
- PK `id`; UNIQUE `(user_id,device_public_id)` y UNIQUE `(user_id,id)`; FK a `users`.
- No confiar en IMEI, serial, MAC ni identificadores persistentes de hardware. El ID es aleatorio por instalación y puede cambiar al reinstalar.
- Una reinstalación crea un nuevo registro; revocar un dispositivo invalida sus sesiones y credenciales de sincronización asociadas.
- Una clave pública, si se adopta, permite probar posesión de clave privada almacenada en Keystore; no se guarda clave privada en servidor.
- La revocación se valida en servidor y se aplica a la próxima operación/sincronización; no borrar la cola offline pendiente.

### 7.1 Vinculación del dispositivo con un comercio — `business_device_registrations`

**Ámbito:** X/T. Separa la identidad global del dispositivo de su autorización para sincronizar datos de un comercio.

| Columna | Tipo | Nulo | Regla |
|---|---|---:|---|
| `id` | UUID | No | PK |
| `business_id` | UUID | No | Tenant |
| `device_id` | UUID | No | Dispositivo global |
| `user_id` | UUID | No | Usuario propietario del dispositivo |
| `membership_id` | UUID | No | Membresía del usuario en el tenant |
| `status` | TEXT | No | `active`, `revoked`, `suspended` |
| `registered_at` | TIMESTAMPTZ | No | Servidor |
| `last_seen_at` | TIMESTAMPTZ | Sí | Servidor |
| `revoked_at` | TIMESTAMPTZ | Sí | Revocación tenant |
| `revoked_by_membership_id` | UUID | Sí | Actor revocante |

Restricciones:
- PK `id`; UNIQUE `(business_id,id)`; UNIQUE `(business_id,device_id)`.
- FK compuesta `(user_id,device_id)` a `registered_devices(user_id,id)`. FK compuesta `(business_id,membership_id,user_id)` a `business_memberships(business_id,id,user_id)`. La combinación impide vincular dispositivo o membresía de otra identidad.
- El usuario debe ser propietario del dispositivo global y coincidir con el usuario de la membresía. La membresía debe estar activa al registrar y usar el dispositivo.
- Revocar el vínculo tenant no revoca automáticamente el dispositivo global en otros comercios. Revocar el dispositivo global invalida todos sus vínculos y sesiones asociadas.
- La API valida el vínculo en cada sincronización y operación sensible. Los cursores y operaciones pendientes se relacionan con este registro tenant-scoped.
- RLS T/X: el usuario accede a sus vínculos dentro del tenant; workers solo con contexto tenant y dispositivo validado. No permite cruzar comercios.

## 8. Historial de asignaciones de roles y permisos

### 8.1 Revisión de `membership_roles`

Se reemplaza la PK compuesta propuesta inicialmente por una identidad de asignación:

| Columna | Tipo | Nulo | Regla |
|---|---|---:|---|
| `id` | UUID | No | PK |
| `business_id` | UUID | No | Tenant |
| `membership_id` | UUID | No | Membresía |
| `role_id` | UUID | No | Rol del mismo tenant |
| `assigned_at` | TIMESTAMPTZ | No | Servidor |
| `assigned_by_membership_id` | UUID | Sí | Actor asignador |
| `revoked_at` | TIMESTAMPTZ | Sí | Fin de vigencia |
| `revoked_by_membership_id` | UUID | Sí | Actor revocante |
| `reason` | TEXT | Sí | Motivo |

- PK `id`; UNIQUE `(business_id,id)`; FK compuestas a membresía, rol y membresías actoras.
- CHECK `revoked_at IS NULL OR revoked_at >= assigned_at`.
- Índice único parcial `(business_id,membership_id,role_id) WHERE revoked_at IS NULL`: una asignación vigente por combinación; permite revocar y volver a asignar conservando filas históricas.
- El rol Propietario está prohibido en esta tabla; se deriva de `business_ownership_periods`.
- La fila asignada no se borra; revocación es transición auditada. Las asignaciones vencidas no conceden permisos.

### 8.2 Historial de cambios de permisos — `role_permission_events`

| Columna | Tipo | Nulo | Regla |
|---|---|---:|---|
| `id` | UUID | No | PK |
| `business_id` | UUID | No | Tenant |
| `role_id` | UUID | No | Rol |
| `permission_id` | UUID | No | Permiso global |
| `event_type` | TEXT | No | `granted`, `revoked` |
| `actor_membership_id` | UUID | Sí | Actor |
| `reason` | TEXT | Sí | Motivo |
| `created_at` | TIMESTAMPTZ | No | Servidor |

Append-only, FK tenant-safe. `role_permissions` sigue siendo la proyección vigente; cada INSERT/DELETE lógico genera evento en la misma transacción. No se permite DELETE físico de eventos.

### 8.2.1 Semántica de concesión y rol reservado de titular

- En v1, los permisos comerciales se derivan exclusivamente de `role_permissions` a través de asignaciones vigentes en `membership_roles`. No hay grants permanentes directos a `business_memberships`.
- Una membresía con varios roles efectivos obtiene la unión de sus permisos. El alcance de sucursal de la membresía se aplica como restricción independiente; los roles no amplían ese alcance.
- Se admite la creación de roles personalizados tenant-scoped, sujetos a autoridad de delegación y sin permisos `platform.*`.
- Se reserva un rol de sistema `titular_operativo`, distinto de Propietario y no editable/asignable manualmente. Se vincula solo a la membresía del titular vigente y contiene el conjunto comercial inicial del titular. El vínculo se actualiza atómicamente al transferir titularidad.
- El Propietario no es un rol en `membership_roles`; sigue derivándose de `business_ownership_periods`. El rol `titular_operativo` materializa permisos comerciales sin alterar esa regla.
- El actor que modifica `role_permissions` debe estar autorizado a delegar cada permiso contenido. Los permisos especiales requieren autoridad de delegación especial y marca de delegabilidad.
- Toda modificación de permisos y asignación de roles genera su evento append-only dentro de la misma transacción. No se permite autoelevación.

### 8.3 Historial de alcance — `membership_scope_events`

| Columna | Tipo | Nulo | Regla |
|---|---|---:|---|
| `id` | UUID | No | PK |
| `business_id` | UUID | No | Tenant |
| `membership_id` | UUID | No | Membresía |
| `event_type` | TEXT | No | `mode_changed`, `branch_added`, `branch_removed` |
| `scope_mode_before` | TEXT | Sí | Estado anterior |
| `scope_mode_after` | TEXT | Sí | Estado nuevo |
| `branch_id` | UUID | Sí | Sucursal afectada |
| `actor_membership_id` | UUID | Sí | Actor |
| `reason` | TEXT | Sí | Motivo |
| `created_at` | TIMESTAMPTZ | No | Servidor |

Append-only. Cambios de modo y filas de sucursal se modifican en una transacción; cada cambio genera evento. La transición a `selected_branches` debe insertar las sucursales antes de confirmar el nuevo modo.

## 9. Eventos de seguridad y auditoría

Los cambios descritos generan eventos en el subsistema de auditoría común del proyecto. Los eventos de titularidad, invitaciones, recuperación, sesiones, dispositivos y permisos deben incluir: actor, comercio cuando corresponda, entidad/ID, acción, resultado, timestamp servidor, correlación, motivo y fuente. No incluir tokens, contraseñas, códigos MFA, claves privadas ni documentos de evidencia completos.

Los eventos críticos incluyen creación/aceptación/revocación de invitación, transferencia iniciada/aceptada/completada/cancelada, apertura/decisión de recuperación, asignación/revocación de roles, cambio de alcance, inicio/revocación de sesión y alta/revocación de dispositivo. Las lecturas de expedientes y evidencias se auditan.

## 10. RLS, acceso y privilegios

| Entidad | Ámbito | Política base |
|---|---|---|
| `business_ownership_periods` | T/H | Solo tenant con membresía activa y permiso de consulta de titularidad; escritura solo flujo transaccional privilegiado |
| `business_invitations` y tablas hijas | T/X | Invitante/admin autorizado; destinatario solo mediante endpoint de aceptación con token y email verificado, no SELECT público |
| `ownership_transfer_requests` | T/H | Titular actual y entrante autenticados para su solicitud; lectura administrativa limitada; transición solo servicio de dominio |
| `business_recovery_cases` y auxiliares | G/X | Fuera de RLS comercial; acceso solo servicio de plataforma/revisores asignados, con auditoría de cada lectura |
| `auth_sessions` | G/X | Usuario solo sus propias sesiones; API/seguridad puede revocar; no acceso desde tenant ajeno |
| `registered_devices` | G/X | Usuario solo sus dispositivos; seguridad puede revocar; sin fingerprint de hardware |
| `role_permission_events`, `membership_scope_events` | H/T | Lectura con permiso de auditoría/administración; inserción solo por transacción de dominio; UPDATE/DELETE denegados |
| `membership_roles` | T/H | Tenant + permiso de administración; revocación lógica; sin borrado físico |

Reglas obligatorias:
- Tablas T/H con `business_id`: RLS habilitado y forzado, `USING` y `WITH CHECK`; FK compuestas tenant-safe.
- El contexto tenant se establece por backend confiable y local a transacción. Sin contexto válido, cero filas y rechazo de escrituras.
- Runtime no tiene `SUPERUSER`, `BYPASSRLS` ni propiedad de tablas. Migraciones y procesos de plataforma usan credenciales separadas.
- No usar bypass RLS general para recuperación. El servicio de recuperación opera sobre un esquema/rol de plataforma separado, con funciones acotadas, expediente y auditoría.
- RLS no sustituye permiso atómico ni alcance de sucursal. Toda mutación se valida también en API.
- El token de invitación no habilita consulta SQL directa; se canjea por un endpoint que valida todos los requisitos y crea membresía dentro de una transacción.
- Los datos de sesión/dispositivo no se exponen a administradores de comercios salvo información mínima expresamente necesaria para la gestión de seguridad del propio usuario.

## 11. Transacciones críticas y concurrencia

1. **Onboarding:** crear comercio, sucursal principal, membresía activa, alcance y período inicial de titularidad en una transacción lógica; no publicar el tenant hasta que todas las invariantes estén satisfechas.
2. **Aceptación de invitación:** bloquear invitación, validar token/estado/vencimiento/email/autoridad invitante; consumir token, crear o resolver membresía, alcance y roles propuestos; confirmar todo o nada.
3. **Transferencia:** bloquear fila de comercio y período vigente; comprobar estado/aceptaciones/autenticación; cerrar titular saliente y abrir entrante; completar solicitud y auditoría; todo en una transacción.
4. **Recuperación:** las decisiones no modifican titularidad directamente. Una aprobación habilita un procedimiento separado, con revisión independiente y notificación; la mutación se registra como acto de titularidad.
5. **Revocación de sesión/dispositivo:** revocar en servidor, invalidar credenciales relacionadas y registrar evento. La propagación a Android ocurre al reconectar.
6. **Roles y alcance:** bloquear membresía/rol durante modificación; insertar/revocar asignación y evento dentro de la misma transacción. Evitar autoelevación y proteger titular/último administrador.
7. Todas las operaciones sensibles usan clave de idempotencia cuando pueden reintentarse; un reintento no duplica efectos.

## 12. Índices y controles adicionales

- Índice parcial de titular vigente por comercio.
- Índices de invitaciones pendientes por comercio/email y vencimiento; token_hash único.
- Índice parcial de una transferencia abierta por comercio.
- Índices de sesiones activas por usuario y expiración; dispositivos activos por usuario.
- Índices por tenant/fecha en eventos históricos.
- Límites de intentos, rate limiting, detección de enumeración y respuestas públicas uniformes para tokens inválidos/expirados.
- Retención mínima de IP/agente; política explícita para expedientes y evidencias; acceso a evidencias con registro de lectura.
- Todas las FK entre entidades tenant incluyen `business_id` para impedir referencias cruzadas.

## 13. Pruebas de aceptación obligatorias

- No pueden existir dos períodos de titularidad vigentes para un comercio.
- Onboarding y transferencia no pueden confirmar comercio sin titular vigente.
- Transferencias concurrentes no producen doble titular ni período sin titular.
- Una transferencia requiere autenticación reciente y aceptación de la identidad entrante.
- Invitación expirada, revocada, usada, alterada o destinada a otro email no se acepta.
- Reintentar aceptación no crea membresías/roles duplicados.
- La recuperación de identidad no restaura membresías ni titularidad.
- Soporte no puede consultar datos comerciales ni adjudicar titularidad fuera del expediente autorizado.
- Un revisor no puede aprobar su propio expediente.
- Sesión revocada/expirada/comprometida y dispositivo revocado no autorizan nuevas operaciones.
- Reutilización de refresh token rotado invalida la familia correspondiente.
- Revocar y volver a asignar un rol conserva ambas filas históricas y solo la nueva queda vigente.
- Los eventos históricos no admiten UPDATE/DELETE desde runtime.
- RLS impide lectura/escritura cross-tenant y acceso a expedientes de recuperación desde roles comerciales.
- Pool de conexiones no conserva tenant, actor ni sucursal de otra transacción.

## 14. Pendientes operativos antes del DDL definitivo

- Elegir proveedor de identidad y definir protocolo, issuer/subject, MFA y revocación.
- Definir ventana exacta de autenticación reciente, expiraciones de invitaciones/transferencias y límites de intentos. Los valores se configuran en backend, no se aceptan desde cliente.
- Definir retención legal/operativa de expedientes, evidencias, IP y agente.
- Definir almacenamiento privado de evidencias, cifrado y política de acceso.
- Cerrar roles internos de soporte y separación de funciones.
- Resolver si el proveedor administra refresh tokens o si la API emite credenciales propias.
- Generar migraciones, políticas RLS SQL, pruebas automatizadas y revisión de seguridad antes de producción.

**Estado real:** diseño físico propuesto. No hay tablas, autenticación, invitaciones, sesiones, transferencias ni políticas RLS implementadas en NaturalGestion.


## 15. Cierre de revisión física relacional

La revisión [REVISION_FISICA_RELACIONAL_IDENTIDAD_TENANCY_GOBIERNO.md](REVISION_FISICA_RELACIONAL_IDENTIDAD_TENANCY_GOBIERNO.md) complementa este diccionario y prevalece para los puntos de integridad detallados. Antes del DDL deben incorporarse explícitamente:

- FK compuesta (business_id,owner_membership_id,owner_user_id) a business_memberships(business_id,id,user_id), y tuplas equivalentes para titular saliente/entrante en ownership_transfer_requests.
- FK compuesta (user_id,device_id) desde auth_sessions a registered_devices(user_id,id).
- FK tenant-safe para assigned_by_membership_id, revoked_by_membership_id, granted_by_membership_id, updated_by_membership_id y actor_membership_id en eventos, alcances, invitaciones y dispositivos comerciales.
- Correspondencia entre invited_user_id, accepted_by_user_id y recipient_email_normalized validada contra email verificado en la transacción de aceptación.
- Coherencia de alcance all_branches/selected_branches protegida transaccionalmente, no solo en API.
- Idempotencia explícita de notificaciones de recuperación y de inicio/finalización de transferencias.
- Reemplazo de actor_type + actor_id polimórfico en business_recovery_case_events por referencias actoras tipadas o principales de plataforma referenciables por FK.
- Definición de vínculo durable issuer+subject al seleccionar proveedor de identidad. auth_sessions no sustituye por sí sola un registro permanente de identidades externas.

**Regla de ciclo de vida:** se mantiene una sola fila business_memberships por comercio/usuario; el reingreso después de revocación requiere transición auditada y revisión desde cero de roles y alcance. No se crean filas duplicadas que contradigan UNIQUE (business_id,user_id).

**Estado:** especificación complementaria. No se implementaron tablas, autenticación, sesiones, invitaciones, recuperación ni RLS.


## 13. Metadatos globales y restricciones de `permissions`

El catálogo `permissions` es global (G), con `UNIQUE(code)`; `role_permissions` es tenant-scoped y referencia `permissions(id)`. La matriz [MATRIZ_TECNICA_CLASIFICACION_PERMISOS.md](MATRIZ_TECNICA_CLASIFICACION_PERMISOS.md) define la clasificación normativa de cada código.

Antes del DDL, la definición física de `permissions` debe incluir o referenciar los metadatos `is_special`, `is_delegable`, `scope_type` y `segregation_policy`, además de descripción/estado y timestamps según el patrón global. No se debe crear una segunda entidad de permisos por comercio.

Restricciones obligatorias:

- Solo migraciones/proceso de plataforma pueden crear, modificar o desactivar códigos del catálogo global.
- `role_permissions` solo puede vincular permisos activos habilitados para roles comerciales; `scope_type='platform'` debe quedar excluido por constraint/trigger y por el servicio.
- `is_delegable=false` bloquea concesión mediante roles tenant personalizados y ordinarios.
- La única excepción de sistema es la proyección controlada del conjunto comercial del titular en `titular_operativo`; no puede configurarse por usuario tenant ni incluir `platform.*` o permisos `security.*`.
- La autoridad del Propietario sobre gobierno de seguridad se deriva de `business_ownership_periods` y se valida por el servicio de seguridad, no por permisos comerciales insertados en `role_permissions`.
- La sucursal no se almacena como concesión del rol: se valida contra `membership_branch_scopes` y `membership_branches`.
- Los permisos `self` requieren predicado de propiedad del sujeto autenticado; los `contextual` resuelven recurso/código y permisos subyacentes del lado servidor.

No se agrega entidad. Los tipos exactos, constraints y FK deben conciliarse con el diccionario completo antes de escribir DDL.


## 14. Conciliación física del catálogo y del rol reservado

Se adopta como complemento normativo [CONCILIACION_FISICA_CATALOGO_PERMISOS.md](CONCILIACION_FISICA_CATALOGO_PERMISOS.md). La conciliación confirma que `permissions` ya contiene `description`, `is_active`, `created_at` e `is_sensitive`; este último no sustituye `is_special`.

La tabla global agrega `catalog_scope`, `is_special`, `is_delegable`, `scope_type`, `segregation_policy` y `updated_at`. `role_permissions` queda restringida al catálogo tenant mediante discriminador constante y FK compuesta. El rol `titular_operativo` se identifica mediante `roles.system_role_key` y los orígenes controlados de asignación y concesión; solo el servicio de sistema puede proyectarlo sobre la membresía titular vigente.

La definición versionada de políticas de segregación y el tratamiento físico de permisos parametrizados de informes siguen pendientes. No se agregan entidades en esta conciliación ni se genera DDL.


## 15. Políticas de segregación versionadas

El contrato funcional/físico se desarrolla en [REGISTRO_VERSIONADO_POLITICAS_SEGREGACION.md](REGISTRO_VERSIONADO_POLITICAS_SEGREGACION.md). Se separan catálogo global de clases de control, raíz de política del comercio, versiones inmutables y reglas por permiso/operación. El catálogo `permissions.segregation_policy` referencia una clase cerrada; la versión efectiva concreta disparadores, umbrales y aprobadores.

La política del comercio puede endurecer, pero no rebajar, el mínimo de plataforma. Las operaciones conservan la versión/hash evaluados y requieren aprobación previa, actor distinto y revalidación de autoridad al confirmar cuando corresponda. La auditoría se registra en `audit_events`; no se reutilizan las políticas de alertas.

La especificación no incorpora aún entidades al inventario físico aprobado ni genera DDL. Faltan umbrales iniciales, contrato de aprobación por dominio y resolución formal de comercios unipersonales.
