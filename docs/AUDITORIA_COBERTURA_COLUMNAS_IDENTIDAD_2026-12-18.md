# Auditoría de cobertura de columnas — identidad, tenancy y autorización

**Fecha:** 18 de diciembre de 2026  
**Lote:** núcleo de identidad y gobierno de acceso.  
**Estado:** cotejo documental parcial por entidad y columna; no es DDL ejecutable ni prueba PostgreSQL.

## 1. Alcance efectivamente revisado

Se cotejaron las definiciones físicas y sus referencias en:
- `DICCIONARIO_FISICO_CORE_IDENTIDAD_TENANCY.md`
- `DICCIONARIO_FISICO_GOBIERNO_IDENTIDAD_SESIONES.md`
- `MATRIZ_ENTIDADES_POSTGRESQL.md`
- `MATRIZ_RELACIONES_CLAVES_FORANEAS_RESTRICCIONES.md`
- `INVENTARIO_FISICO_Y_PERFILES_RLS.md`
- `REVISION_FISICA_RELACIONAL_IDENTIDAD_TENANCY_GOBIERNO.md`
- `CONCILIACION_FISICA_CATALOGO_PERMISOS.md)

El lote abarca las diez tablas del diccionario core y las entidades auxiliares de gobierno referenciadas. Se revisaron nombres de columnas, tipos/nulabilidad declarados, claves, relaciones, índices mencionados, invariantes, mutabilidad y perfiles RLS. No se considera completada la validación de DDL, porque aún no existe esquema ejecutable.

## 2. Hallazgos y correcciones aplicadas

### ID-COL-01 — Moneda funcional duplicada en ubicación contradictoria
- **Fuente:** diccionario core §3 y matriz maestra §2.
- **Hallazgo:** `businesses.default_currency` aparecía como columna, mientras que la matriz vigente sitúa `functional_currency_code` en `business_settings`.
- **Decisión documental existente:** la moneda funcional se reubicó en `business_settings`.
- **Corrección:** se retiró `default_currency` de la definición física de `businesses`.
- **Pendiente residual:** falta un diccionario físico completo de `business_settings` que precise tipo/valor, unicidad de la clave, obligatoriedad de la fila de moneda funcional, validación contra `currency_definitions` y política de cambio/versionado. No se inventa ahora una estructura para el almacén de configuración.

### ID-COL-02 — Clave primaria de alcance de sucursales inconsistente
- **Fuente:** matriz maestra §2 y diccionario core §10.
- **Hallazgo:** la matriz declaraba PK `(membership_id)`, pero el diccionario físico define PK `(business_id,membership_id)` y la relación es tenant-scoped.
- **Corrección:** la matriz maestra ahora refleja PK `(business_id,membership_id)`.

### ID-COL-03 — Catálogo de permisos descrito como solo plataforma
- **Fuente:** matriz maestra §2 y conciliación física del catálogo.
- **Hallazgo:** la matriz llamaba a `permissions` “catálogo de permisos de plataforma”, aunque la decisión aprobada es un catálogo global único que contiene códigos tenant y platform separados por `catalog_scope`.
- **Corrección:** se actualizó la descripción maestra para reflejar el discriminador y el vínculo a la conciliación.

### ID-COL-04 — Titularidad no demostraba coincidencia usuario/membresía
- **Fuente:** diccionario de gobierno §2 y revisión relacional §4.1.
- **Hallazgo:** dos FK independientes a membresía y usuario no garantizan que `owner_user_id` sea el usuario de `owner_membership_id`.
- **Corrección:** se documentó la FK compuesta `(business_id,owner_membership_id,owner_user_id)` hacia `business_memberships(business_id,id,user_id)` como garantía relacional obligatoria.

### ID-COL-05 — Orden de onboarding desactualizado
- **Fuente:** diccionario core §12 y diccionario de gobierno.
- **Hallazgo:** el paso de titularidad decía que la entidad se aprobaría en una fase futura, aunque `business_ownership_periods` ya está especificada.
- **Corrección:** el onboarding ahora refiere al período inicial vigente y a la FK compuesta tenant-safe.

## 3. Matriz de cobertura por entidad

| Entidad | Columnas y tipos | Claves/FK/índices | Mutabilidad/RLS | Resultado |
|---|---|---|---|---|
| `users` | Definidas en diccionario core | PK y UNIQUE email | Perfil G descrito | Parcial: vínculo durable issuer/subject pendiente |
| `businesses` | Definidas; se retiró moneda duplicada | PK; onboarding transaccional | Perfil T raíz descrito | Parcial: configuración de moneda vive en diccionario faltante |
| `branches` | Definidas | PK, UNIQUE tenant+id/código, índice parcial principal | Perfil B descrito | Parcial: garantizar existencia de una principal por transacción |
| `business_memberships` | Definidas | PK, UNIQUE tenant+id, tenant+user, tenant+id+user | Perfil T descrito | Parcial: reingreso y protección de último administrador requieren transacción |
| `roles` | Base definida; `system_role_key` se agrega en conciliación | UNIQUE tenant+id/código; falta integrar índice parcial reservado en definición base | Perfil T descrito | Parcial: integrar campo y protección en tabla principal |
| `permissions` | Base definida; seis metadatos adicionales especificados en conciliación | UNIQUE code; UNIQUE(id,catalog_scope); CHECKs de scope | Perfil G descrito | Parcial: integrar adiciones en la tabla principal y cerrar catálogo de segregation_policy |
| `role_permissions` | Base definida; `permission_catalog_scope` especificado; origen de concesión descrito sin nombre/tipo final | PK compuesta; FK compuesta al catálogo; origen requiere CHECK | Perfil T descrito | Parcial: falta formalizar columna de origen y FK/índices exactos |
| `membership_roles` | Columnas base definidas; origen de asignación reservado sin definición física final | PK id, UNIQUE tenant+id, índice parcial vigente y FK tenant-safe | Perfil T/H descrito | Parcial: falta nombre/tipo/CHECK del origen de asignación |
| `membership_branch_scopes` | Columnas base definidas | PK compuesta tenant+membership | Perfil T descrito | Parcial: invariante all/selected depende de operación transaccional/trigger aún no elegido |
| `membership_branches` | Columnas base definidas | PK y FK compuestas | Perfil B descrito | Parcial: requiere garantizar consistencia con modo de alcance y filas no vacías |
| `business_ownership_periods` | Columnas definidas | Se documentó FK triple a membresía+usuario; índice parcial titular vigente | H/T, períodos cerrados inmutables | Parcial: exclusión temporal/serialización para evitar solapamiento y garantizar continuidad |
| `business_invitations` | Columnas definidas | UNIQUE token_hash e idempotencia; FK tenant | T/X; aceptación por endpoint | Parcial: CHECK temporal/estado y coherencia aceptante-email se validan transaccionalmente |
| `business_invitation_roles` | Columnas definidas | PK/FK compuestas | T; no Propietario | Parcial: modo de alcance y revalidación al aceptar |
| `business_invitation_branches` | Columnas definidas | PK/FK compuestas | B; solo selected | Parcial: invariante agregada all/selected |
| `ownership_transfer_requests` | Columnas definidas | UNIQUE solicitud abierta; FK saliente/entrante | T/H; transacción serializada | Parcial: idempotencia y FK actoras compuestas deben terminar de integrarse |
| `business_recovery_cases` | Campos base definidos | FK a comercio/identidades por completar con esquema de principales | G/X plataforma | Parcial: actores/revisores y separación de RLS plataforma |
| `business_recovery_case_evidence` | Campos base definidos | FK al caso y storage privado pendiente de clave tipada final | G/X plataforma | Parcial: FK a objeto y controles de integridad |
| `business_recovery_case_events` | Campos base definidos | Actor `actor_type/actor_id` polimórfico sin integridad | Append-only | Abierto: reemplazar actor polimórfico por referencias tipadas |
| `business_recovery_case_notifications` | Campos base definidos | Idempotencia no declarada | X/plataforma | Abierto: UNIQUE caso/evento/canal/destinatario |
| `auth_sessions` | Columnas definidas | FK user y dispositivo compuesto prevista; índices por usuario/estado/expiración | G/X, revocable | Parcial: estrategia de identidad externa y refresh token depende del proveedor |
| `registered_devices` | Columnas definidas | UNIQUE user+device_public_id y user+id | G/X, revocable | Parcial: validar integración de revocación con sesiones y registros tenant |
| `business_device_registrations` | Columnas definidas | FK compuestas usuario/dispositivo y tenant/membresía/usuario | X/T | Parcial: integrar todas las FK actoras y pruebas de revocación |
| `role_permission_events` | Columnas definidas | FK tenant-safe descrita; falta detalle exacto de clave idempotente | H/T append-only | Parcial |
| `membership_scope_events` | Columnas definidas | FK a membresía/sucursal/actor descritas; idempotencia no detallada | H/T append-only | Parcial |

## 4. Brechas transversales de este lote

1. **Proveedor de identidad:** no existe vínculo durable modelado para issuer+subject. Es bloqueante de arquitectura; no usar email como identidad externa.
2. **Configuración del comercio:** `business_settings` y `branch_settings` están en la matriz pero carecen de diccionario físico completo. En particular, `functional_currency_code` debe tener una representación inequívoca y validación contra el catálogo de monedas.
3. **Metadatos de permisos:** la conciliación define los campos, pero aún deben integrarse como columnas en la tabla principal del core, junto con checks, claves e índices.
4. **Origen de concesiones del sistema:** la documentación exige diferenciar delegación comercial de proyección del sistema en `role_permissions`, y administración tenant de asignación del sistema en `membership_roles`; falta fijar nombres/tipos/CHECK/índices finales de esos campos.
5. **Actores de plataforma:** `business_recovery_case_events.actor_type/actor_id` es polimórfico. Debe reemplazarse por referencias tipadas o un principal de plataforma con FK.
6. **Notificaciones de recuperación:** falta clave de idempotencia por expediente, evento, canal y destinatario lógico.
7. **Alcance de sucursal:** las combinaciones all_branches/selected_branches y la exigencia de al menos una sucursal seleccionada deben garantizarse por mecanismo transaccional/constraint trigger, no solo por API.
8. **Transferencias:** agregar idempotencia de inicio/finalización y cerrar FK actoras exactas.
9. **Temporalidad:** índices únicos parciales no garantizan continuidad del titular ni ausencia de solapamiento histórico; definir exclusión temporal o serialización probada.
10. **RLS ejecutable:** el inventario describe perfiles, no predicados SQL ni grants ejecutados. Sigue abierto para todas las entidades.

## 5. Próximas acciones del lote

- Integrar en las tablas principales los metadatos de permisos y la clave reservada del rol.
- Completar el diccionario físico de configuración del comercio/sucursal.
- Resolver referencias actoras tipadas de recuperación y sus índices idempotentes.
- Cerrar la estrategia de identidad externa y su tabla/clave durable, una vez seleccionado proveedor.
- Convertir los perfiles G/T/B/H/X en predicados y grants SQL; probar con rol runtime.
- Cerrar invariantes de alcance, titularidad y transferencias con mecanismos concretos y pruebas concurrentes.

## 6. Límites y cobertura

Este lote revisa el dominio de identidad y gobierno. No declara auditadas columna por columna las otras familias ni las 201 entidades completas. Las definiciones documentales no demuestran existencia de tablas, índices, triggers, políticas RLS o servicios en PostgreSQL. No se generó SQL ni se implementó backend.
