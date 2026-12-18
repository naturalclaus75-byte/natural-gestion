# Diccionario físico — núcleo de identidad, comercios y autorización

**Estado:** especificación física preliminar para revisión; no es migración SQL ni implementación.
**Alcance de esta entrega:** `users`, `businesses`, `branches`, `business_memberships`, `roles`, `permissions`, `role_permissions`, `membership_roles`, `membership_branch_scopes` y `membership_branches`.
**Regla de diseño:** UUID como identificador técnico; PostgreSQL compartido; `business_id` explícito en tablas tenant; claves foráneas compuestas para impedir relaciones entre comercios.

Este documento convierte el modelo lógico existente en un diccionario de columnas, restricciones y relaciones. Los nombres y tipos son una propuesta coherente con las decisiones actuales y deberán convertirse en migraciones versionadas y probarse antes de producción.

## 1. Convenciones físicas

- Identificadores: `UUID`, generados por el servidor con generador criptográficamente seguro.
- Instantes: `TIMESTAMPTZ`, almacenados en UTC. La zona horaria comercial se conserva como identificador IANA, por ejemplo `America/Argentina/Buenos_Aires`.
- Texto: `TEXT` con validaciones de longitud y formato en API y restricciones SQL cuando sean invariantes.
- Estados: `TEXT` con `CHECK` o tablas de catálogo versionadas. Evitar ENUM PostgreSQL para estados que deban evolucionar con migraciones simples.
- Fechas de vigencia: intervalos semiabiertos `[valid_from, valid_to)`; `valid_to IS NULL` significa vigente.
- Borrado: no se elimina físicamente identidad, comercio, sucursal ni membresías que tengan historia. Se desactiva, suspende o revoca.
- Timestamps `created_at` y `updated_at` se generan en servidor. No se aceptan del cliente.
- No se almacenan contraseñas, secretos de proveedor, tokens de sesión ni tokens de invitación en claro.

## 2. Tabla `users` — identidad global

**Ámbito:** G. Una persona puede pertenecer a varios comercios.

| Columna | Tipo | Nulo | Regla |
|---|---|---:|---|
| `id` | UUID | No | PK |
| `email_normalized` | TEXT | No | Único global; normalización canónica en backend y validación de formato |
| `email_display` | TEXT | Sí | Forma de presentación; no se usa para autenticación ni unicidad |
| `display_name` | TEXT | No | No vacío; longitud máxima definida por API |
| `status` | TEXT | No | `active`, `pending_verification`, `disabled`, `deleted` |
| `email_verified_at` | TIMESTAMPTZ | Sí | Solo proveedor/flujo de verificación confiable |
| `created_at` | TIMESTAMPTZ | No | Default servidor |
| `updated_at` | TIMESTAMPTZ | No | Actualización servidor |
| `disabled_at` | TIMESTAMPTZ | Sí | Coherente con estado |

Restricciones:
- `PRIMARY KEY (id)`.
- `UNIQUE (email_normalized)`.
- `CHECK (status IN (...))`.
- Email normalizado se calcula en backend con una única regla documentada; no aplicar reglas específicas de proveedor como eliminar puntos o sufijos.
- Los cambios de email requieren verificación del nuevo correo y auditoría. El identificador interno `id` nunca cambia.
- El perfil global no incluye datos comerciales ni permisos. Ver el perfil de una persona no habilita ver sus membresías ajenas.

**Autenticación externa pendiente:** no se guarda contraseña. La vinculación entre esta identidad y el proveedor (issuer + subject), el flujo de vinculación de múltiples proveedores y la política de cambio de proveedor se deben especificar con la selección del proveedor. No se debe asumir que el email por sí solo prueba que dos identidades externas son la misma persona.

## 3. Tabla `businesses` — comercio / tenant

**Ámbito:** T raíz. Es el propietario lógico de catálogo, sucursales, datos comerciales y suscripción.

| Columna | Tipo | Nulo | Regla |
|---|---|---:|---|
| `id` | UUID | No | PK |
| `legal_name` | TEXT | Sí | Razón social, si corresponde |
| `trade_name` | TEXT | No | Nombre comercial visible |
| `tax_id` | TEXT | Sí | Identificación fiscal normalizada; unicidad por jurisdicción si se define |
| `status` | TEXT | No | `active`, `closed` — ciclo de vida administrativo del registro, no estado de suscripción |
| `timezone` | TEXT | No | Zona IANA válida; no usar offset fijo |
| `default_currency` | CHAR(3) | No | Código ISO 4217; ARS predeterminado según configuración inicial |
| `locale` | TEXT | No | Locale de presentación |
| `created_at` | TIMESTAMPTZ | No | Servidor |
| `updated_at` | TIMESTAMPTZ | No | Servidor |
| `deleted_at` | TIMESTAMPTZ | Sí | Solo baja lógica bajo política de ciclo de vida |

Restricciones:
- `PRIMARY KEY (id)`.
- `CHECK` de estado y formato de moneda.
- El tenant se crea mediante onboarding transaccional; la primera sucursal, la membresía del titular y su titularidad deben quedar creadas en el mismo flujo lógico, sin dejar un comercio huérfano.
- `businesses.status` representa exclusivamente el ciclo de vida administrativo del comercio (`active` o `closed`); no duplica los estados de suscripción (`active`, `grace_period`, `suspended_nonpayment`, `cancel_at_period_end`, etc.).
- El acceso comercial efectivo se deriva de la suscripción autoritativa en el plano de control SaaS. No se permite modificar `businesses.status` para eludir una suspensión o cancelación.
- La suspensión por impago y la cancelación contractual no cambian `businesses.status`, no eliminan filas ni membresías. `closed` solo se usa al completar el procedimiento definitivo de baja y retención, con sus obligaciones legales resueltas.
- El CUIT no se fuerza como único global sin definir jurisdicción, sucursales/razones sociales y reglas legales.

## 4. Tabla `branches` — sucursales

**Ámbito:** B. La sucursal pertenece a un solo comercio; no es un tenant independiente.

| Columna | Tipo | Nulo | Regla |
|---|---|---:|---|
| `id` | UUID | No | PK |
| `business_id` | UUID | No | Tenant propietario |
| `code` | TEXT | No | Código único dentro del comercio |
| `name` | TEXT | No | Nombre no vacío |
| `address` | TEXT | Sí | Domicilio |
| `phone` | TEXT | Sí | Contacto |
| `email` | TEXT | Sí | Contacto |
| `timezone` | TEXT | Sí | Si es NULL, hereda zona horaria del comercio |
| `is_main` | BOOLEAN | No | Default false |
| `status` | TEXT | No | `active`, `inactive` |
| `created_at` | TIMESTAMPTZ | No | Servidor |
| `updated_at` | TIMESTAMPTZ | No | Servidor |
| `deleted_at` | TIMESTAMPTZ | Sí | Baja lógica |

Restricciones:
- `PRIMARY KEY (id)`.
- `UNIQUE (business_id, id)` para ser destino de FK compuestas.
- `UNIQUE (business_id, code)`.
- Como máximo una sucursal principal activa por comercio: índice único parcial sobre `business_id` donde `is_main AND status='active' AND deleted_at IS NULL`.
- `FOREIGN KEY (business_id) REFERENCES businesses(id)`.
- Una sucursal con movimientos no se elimina físicamente. La baja no invalida consultas históricas.
- Cada comercio debe tener al menos una sucursal activa antes de habilitar operaciones comerciales. Esta condición se asegura en el servicio transaccional de onboarding/activación; no se intenta resolver con un CHECK entre tablas.

## 5. Tabla `business_memberships` — pertenencia de usuario a comercio

**Ámbito:** T. Es la única relación que habilita a una identidad a participar en un comercio.

| Columna | Tipo | Nulo | Regla |
|---|---|---:|---|
| `id` | UUID | No | PK |
| `business_id` | UUID | No | Tenant |
| `user_id` | UUID | No | Identidad global |
| `status` | TEXT | No | `invited`, `active`, `suspended`, `revoked` |
| `invited_at` | TIMESTAMPTZ | Sí | Invitación |
| `joined_at` | TIMESTAMPTZ | Sí | Aceptación autenticada |
| `suspended_at` | TIMESTAMPTZ | Sí | Suspensión |
| `revoked_at` | TIMESTAMPTZ | Sí | Revocación |
| `created_at` | TIMESTAMPTZ | No | Servidor |
| `updated_at` | TIMESTAMPTZ | No | Servidor |

Restricciones:
- `PRIMARY KEY (id)`.
- `UNIQUE (business_id, id)`, `UNIQUE (business_id, user_id)` y `UNIQUE (business_id, id, user_id)` para permitir FK compuestas que garanticen la identidad asociada a una membresía.
- `FOREIGN KEY (business_id) REFERENCES businesses(id)`.
- `FOREIGN KEY (user_id) REFERENCES users(id)`.
- `CHECK` de estado y coherencia de marcas temporales.
- Una membresía revocada no se reactiva silenciosamente. Se conserva una sola fila por (business_id,user_id); un reingreso requiere transición explícita auditada de esa misma fila, nueva verificación y revisión desde cero de roles y alcance. No se crea una segunda membresía porque contradice UNIQUE (business_id,user_id).
- La recuperación de la cuenta global no reactiva membresías ni restaura roles.
- La membresía del titular no puede revocarse mientras conserve la titularidad. Se protege también la última membresía administrativa operativa.

## 6. Tabla `roles` — roles propios del comercio

**Ámbito:** T. Los roles son configuraciones de permisos dentro de un comercio.

| Columna | Tipo | Nulo | Regla |
|---|---|---:|---|
| `id` | UUID | No | PK |
| `business_id` | UUID | No | Tenant |
| `code` | TEXT | No | Código estable dentro del comercio |
| `name` | TEXT | No | Nombre visible |
| `description` | TEXT | Sí | Descripción |
| `is_system_template` | BOOLEAN | No | Indica plantilla base provisionada para el comercio |
| `is_active` | BOOLEAN | No | Default true |
| `created_at` | TIMESTAMPTZ | No | Servidor |
| `updated_at` | TIMESTAMPTZ | No | Servidor |

Restricciones:
- `PRIMARY KEY (id)`.
- `UNIQUE (business_id, id)`, `UNIQUE (business_id, code)`.
- `FOREIGN KEY (business_id) REFERENCES businesses(id)`.
- Los roles plantilla iniciales se provisionan por comercio; no se interpretan como permisos implícitos.
- El rol Propietario no se concede como rol ordinario. La autoridad de titular deriva del registro de titularidad vigente. La UI puede mostrar “Propietario”, pero el backend calcula sus facultades desde la titularidad y no permite duplicarla mediante `membership_roles`.
- No se puede desactivar un rol asignado sin reasignar o resolver primero las membresías afectadas mediante operación autorizada y auditada.

## 7. Tabla `permissions` — catálogo global de permisos

**Ámbito:** G. Catálogo controlado por la plataforma, no por cada comercio.

| Columna | Tipo | Nulo | Regla |
|---|---|---:|---|
| `id` | UUID | No | PK |
| `code` | TEXT | No | Código estable y único, por ejemplo `sales.create` |
| `domain` | TEXT | No | Dominio funcional |
| `action` | TEXT | No | Acción atómica |
| `description` | TEXT | No | Descripción funcional |
| `is_sensitive` | BOOLEAN | No | Requiere controles reforzados si aplica |
| `is_active` | BOOLEAN | No | Desactivación/versionado, no borrado |
| `created_at` | TIMESTAMPTZ | No | Servidor |

Restricciones:
- `PRIMARY KEY (id)`.
- `UNIQUE (code)`.
- El código es inmutable una vez utilizado; cambios semánticos requieren nuevo código o migración controlada.
- Ningún administrador de comercio puede crear códigos globales ni ampliar por sí mismo el catálogo de capacidades.
- El catálogo no contiene datos de clientes, ventas ni configuración de un tenant.

## 8. Tabla `role_permissions` — permisos incluidos en un rol

**Ámbito:** T. Vincula un rol tenant con un permiso global.

| Columna | Tipo | Nulo | Regla |
|---|---|---:|---|
| `business_id` | UUID | No | Tenant redundante para FK y RLS |
| `role_id` | UUID | No | Rol del mismo tenant |
| `permission_id` | UUID | No | Permiso global |
| `granted_at` | TIMESTAMPTZ | No | Servidor |
| `granted_by_membership_id` | UUID | Sí | Membresía que autorizó el cambio |

Restricciones:
- `PRIMARY KEY (business_id, role_id, permission_id)`.
- `FOREIGN KEY (business_id, role_id) REFERENCES roles(business_id, id)`.
- `FOREIGN KEY (permission_id) REFERENCES permissions(id)`.
- La asignación debe comprobar permiso administrativo específico y autoridad del actor; no se permite autoelevar permisos.
- Cambios quedan auditados con valores anterior/nuevo y actor, sin almacenar secretos.

## 9. Tabla `membership_roles` — roles asignados a membresía

**Ámbito:** T.

| Columna | Tipo | Nulo | Regla |
|---|---|---:|---|
| `id` | UUID | No | PK propia de la asignación |
| `business_id` | UUID | No | Tenant |
| `membership_id` | UUID | No | Membresía del tenant |
| `role_id` | UUID | No | Rol del mismo tenant |
| `assigned_at` | TIMESTAMPTZ | No | Servidor |
| `assigned_by_membership_id` | UUID | Sí | Actor administrativo |
| `revoked_at` | TIMESTAMPTZ | Sí | Revocación lógica del vínculo |
| `revoked_by_membership_id` | UUID | Sí | Actor revocante |
| `reason` | TEXT | Sí | Motivo del cambio |

Restricciones:
- PK `id`; UNIQUE `(business_id,id)`; índice único parcial `(business_id,membership_id,role_id) WHERE revoked_at IS NULL`. Permite revocar y volver a asignar el mismo rol conservando cada período histórico.
- FK compuestas a `business_memberships(business_id,id)` y `roles(business_id,id)`.
- Un rol solo es efectivo si el vínculo está vigente, la membresía está activa y el rol está activo.
- La concesión o revocación requiere permiso administrativo, validación de alcance y auditoría.
- La revocación completa `revoked_at` y `revoked_by_membership_id`; no se elimina la fila.
- No admite el rol Propietario como asignación ordinaria.

## 10. Tabla `membership_branch_scopes` — modo de alcance

**Ámbito:** T. Define si la membresía alcanza todas las sucursales o una selección.

| Columna | Tipo | Nulo | Regla |
|---|---|---:|---|
| `business_id` | UUID | No | Tenant |
| `membership_id` | UUID | No | Membresía |
| `scope_mode` | TEXT | No | `all_branches` o `selected_branches` |
| `updated_at` | TIMESTAMPTZ | No | Servidor |
| `updated_by_membership_id` | UUID | Sí | Actor que modificó alcance |

Restricciones:
- `PRIMARY KEY (business_id, membership_id)`.
- FK compuesta a `business_memberships(business_id,id)`.
- `CHECK (scope_mode IN ('all_branches','selected_branches'))`.
- Cada membresía tiene exactamente un modo vigente. El alta de membresía debe crear el registro en la misma transacción.
- Cambiar el modo requiere permiso de administración de usuarios y auditoría. La transición de all a selected debe cargar sucursales antes de confirmar para evitar una ventana de acceso excesivo; de selected a all requiere autorización explícita.

## 11. Tabla `membership_branches` — sucursales seleccionadas

**Ámbito:** B. Solo contiene filas cuando `scope_mode='selected_branches'`.

| Columna | Tipo | Nulo | Regla |
|---|---|---:|---|
| `business_id` | UUID | No | Tenant |
| `membership_id` | UUID | No | Membresía |
| `branch_id` | UUID | No | Sucursal del mismo tenant |
| `assigned_at` | TIMESTAMPTZ | No | Servidor |
| `assigned_by_membership_id` | UUID | Sí | Actor administrativo |

Restricciones:
- `PRIMARY KEY (business_id, membership_id, branch_id)`.
- FK compuesta a `business_memberships(business_id,id)`.
- FK compuesta a `branches(business_id,id)`.
- La API/servicio de dominio verifica que el modo sea `selected_branches`; un trigger diferible o procedimiento transaccional podrá reforzar esta invariante si se confirma como necesario.
- No se admiten sucursales inactivas para nuevas operaciones, aunque se conservan las relaciones históricas necesarias para auditoría.

## 12. Relaciones y orden de creación

Orden lógico de onboarding:
1. Crear `users` o resolver la identidad global ya autenticada.
2. Crear `businesses`.
3. Crear la primera `branches` activa y principal.
4. Crear `business_memberships` activa del titular.
5. Crear el alcance `membership_branch_scopes` en `all_branches`.
6. Provisionar roles plantilla del comercio y sus `role_permissions`.
7. Registrar titularidad vigente en la entidad de titularidad que se aprobará en la siguiente fase.
8. Confirmar el onboarding como una operación lógica atómica; ante fallo no debe quedar un comercio operativo sin titular ni sucursal principal.

Relaciones:
- `businesses 1:N branches`.
- `users 1:N business_memberships`.
- `businesses 1:N business_memberships`.
- `businesses 1:N roles`.
- `roles N:M permissions` mediante `role_permissions`.
- `business_memberships N:M roles` mediante `membership_roles`.
- `business_memberships 1:1 membership_branch_scopes`.
- `membership_branch_scopes 1:N membership_branches` cuando el modo sea selected.

## 13. RLS y privilegios por tabla

| Tabla | Ámbito | Lectura | Escritura |
|---|---|---|---|
| `users` | G | Solo identidad propia y campos globales mínimos; no listar usuarios globales | API de identidad/proveedor; no edición de estado por endpoints comerciales |
| `permissions` | G | Catálogo activo necesario para autorización/UI | Solo migración/servicio plataforma |
| `businesses` | T raíz | Membresía activa del tenant | Onboarding y API con permiso; tenant no modificable |
| `branches` | B | Tenant y alcance de sucursal; excepciones de administración explícitas | Permiso de sucursales; FK tenant-safe; sin DELETE físico |
| `business_memberships` | T | Propia membresía y consulta administrativa autorizada dentro del tenant | Invitación/aceptación y administración autorizada; proteger titular y último administrador |
| `roles` | T | Miembros autorizados según permiso de administración/consulta | Administración de roles; nunca editar catálogo global |
| `role_permissions` | T | Administración de permisos/roles | Permiso específico; evitar autoelevación |
| `membership_roles` | T | Propia asignación y consulta administrativa autorizada | Asignación/revocación administrativa auditada |
| `membership_branch_scopes` | T | Propio alcance y consulta administrativa autorizada | Cambio administrativo atómico, fail-closed |
| `membership_branches` | B | Propio alcance y administración autorizada | Solo sucursales del mismo tenant; validar modo seleccionado |

Reglas transversales:
- `business_id` de contexto se establece por backend confiable, local a transacción. El cliente no lo elige como autoridad.
- Para tablas T, RLS exige `business_id = tenant_context` y membresía activa. Para B, además de tenant se valida alcance de sucursal en API; solo se añade predicado RLS de sucursal si el contexto de sucursal es confiable y correcto para consultas consolidadas.
- `users` y `permissions` son globales: no se les agrega artificialmente `business_id` ni se les aplica una política tenant genérica.
- Las escrituras usan `WITH CHECK` para impedir cambio de tenant, asociación cruzada o creación fuera del ámbito.
- Las tablas de membresía/roles necesitan funciones de autorización cuidadosamente acotadas para evitar recursión RLS. No habilitar bypass general ni confiar en un GUC fijable por el usuario final.
- Runtime no es owner, no tiene `BYPASSRLS` ni `SUPERUSER`. RLS se habilita y fuerza en tablas tenant-scoped.
- Ninguna UI puede conceder permisos por ocultar/mostrar controles; la API y PostgreSQL deben validar cada operación.

## 14. Entidades de soporte y diccionarios complementarios

Las estructuras auxiliares ya cuentan con una especificación física separada en [DICCIONARIO_FISICO_GOBIERNO_IDENTIDAD_SESIONES.md](DICCIONARIO_FISICO_GOBIERNO_IDENTIDAD_SESIONES.md). Ese documento desarrolla columnas, restricciones, relaciones, RLS, transacciones y pruebas para los siguientes grupos, sin simular que estén implementados:

- **Titularidad e historial:** registro de titular único activo por comercio, con vigencias, actor, evidencia y transferencia transaccional.
- **Invitaciones:** comercio, email destinatario, roles y sucursales propuestos, invitante, hash de token de un uso, vencimiento, aceptación y revocación.
- **Transferencias de titularidad:** solicitud, aceptación del titular entrante, autenticación reciente, estado, expiración y evento de cierre/apertura sin intervalo sin titular.
- **Recuperación excepcional:** expediente, solicitante, evidencias referenciadas, revisor independiente, decisiones, notificaciones y auditoría; soporte no recibe acceso comercial.
- **Sesiones y dispositivos:** sesiones revocables, credenciales de renovación gestionadas con el proveedor y dispositivos registrados/revocables. No persistir tokens en claro.

## 15. Pendientes de cierre antes del DDL

1. Seleccionar proveedor de identidad y cerrar issuer/subject, vinculación y recuperación de múltiples proveedores.
2. Revisar que los eventos append-only de roles, permisos y alcance permitan reconstruir cambios y atribuirlos a actores; las estructuras base ya están especificadas en el diccionario complementario.
3. Aprobar el mecanismo que garantiza una sucursal principal y un titular vigentes, incluidos onboarding y transferencia concurrentes.
4. Revisar la correspondencia entre el diccionario complementario y las políticas RLS específicas antes de generar DDL.
5. Cerrar predicados SQL de RLS, funciones de contexto y permisos SQL reales.
6. Crear migraciones y pruebas automatizadas con el rol runtime real.

**Criterio de aceptación:** no se aprueba el núcleo hasta probar onboarding completo, una persona en varios comercios, dos comercios con datos aislados, sucursal seleccionada, revocación de membresía, cambio de roles, protección del titular, última administración, transferencia concurrente y reutilización de conexiones del pool.

## 16. Documentos relacionados

- [Modelo de datos inicial](MODELO_DE_DATOS.md)
- [Matriz maestra de entidades PostgreSQL](MATRIZ_ENTIDADES_POSTGRESQL.md)
- [Identidad, titularidad y recuperación](IDENTIDAD_TITULARIDAD_Y_RECUPERACION.md)
- [Matriz de roles y permisos](MATRIZ_ROLES_PERMISOS.md)
- [Diccionario físico de gobierno de identidad y sesiones](DICCIONARIO_FISICO_GOBIERNO_IDENTIDAD_SESIONES.md)
- [Seguridad, autenticación, sesiones y RLS](SEGURIDAD_AUTENTICACION_SESIONES_RLS.md)
- [Inventario físico y perfiles RLS](INVENTARIO_FISICO_Y_PERFILES_RLS.md)
- [Roadmap](ROADMAP.md)


## 17. Cierre de integridad con gobierno de identidad

La revisión física complementaria [REVISION_FISICA_RELACIONAL_IDENTIDAD_TENANCY_GOBIERNO.md](REVISION_FISICA_RELACIONAL_IDENTIDAD_TENANCY_GOBIERNO.md) establece los siguientes requisitos adicionales antes del DDL:

- Toda referencia actora membership debe usar FK compuesta por business_id y membership_id; cuando también se almacena user_id, la FK debe incluirlo para garantizar coincidencia.
- business_ownership_periods debe demostrar que owner_user_id corresponde a owner_membership_id mediante FK compuesta a business_memberships(business_id,id,user_id).
- auth_sessions debe referenciar registered_devices mediante (user_id,device_id), no por device_id aislado.
- Los campos de actor de role_permissions, membership_roles, membership_branch_scopes y membership_branches deben quedar tenant-safe y alineados con el diccionario de gobierno.
- El modo de alcance y sus filas de sucursal deben validarse como una única transición transaccional: all_branches sin filas hijas; selected_branches con al menos una sucursal válida.
- La unicidad (business_id,user_id) define una membresía estable por persona/comercio. El reingreso es explícito, auditado y no restaura asignaciones revocadas.
- El proveedor de identidad y la vinculación durable issuer+subject siguen pendientes; no se vinculan cuentas por coincidencia de email.

Esta sección complementa el diccionario; no es SQL ni implementación.


## 15. Conciliación del catálogo global y rol reservado

La definición columna por columna de permisos se concilia en [CONCILIACION_FISICA_CATALOGO_PERMISOS.md](CONCILIACION_FISICA_CATALOGO_PERMISOS.md). La tabla existente ya contiene `description`, `is_active`, `created_at` e `is_sensitive`; no deben duplicarse ni confundirse. `is_sensitive` permanece independiente de `is_special`.

Se agregan documentalmente a `permissions`: `catalog_scope`, `is_special`, `is_delegable`, `scope_type`, `segregation_policy` y `updated_at`. Se conserva un único catálogo global. `role_permissions` incorpora `permission_catalog_scope='tenant'` y FK compuesta hacia `permissions(id,catalog_scope)`, de modo que no pueda asociar códigos del plano de plataforma.

Para distinguir el rol reservado del titular de las plantillas ordinarias, `roles` incorpora `system_role_key` (NULL o `titular_operativo`), con unicidad parcial por comercio. `membership_roles` y `role_permissions` incorporan origen controlado de asignación/concesión para distinguir administración tenant de proyección de sistema. Triggers/servicios deben impedir toda asignación, edición o composición manual del rol reservado y verificar titularidad vigente.

Estas son decisiones de especificación; todavía no hay DDL ni triggers ejecutables.
