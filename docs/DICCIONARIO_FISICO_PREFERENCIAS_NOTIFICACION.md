# Diccionario físico preliminar — preferencias de notificación

**Estado:** especificación física preliminar; no es DDL ni implementación.  
**Entidad:** `notification_preferences`.  
**Ámbito:** T (tenant).  
**Fuentes cotejadas:** `MATRIZ_ENTIDADES_POSTGRESQL.md`, `MATRIZ_RELACIONES_CLAVES_FORANEAS_RESTRICCIONES.md`, `MATRIZ_POLITICAS_RLS.md`, `INVENTARIO_FISICO_Y_PERFILES_RLS.md`, `RELEVAMIENTO_IMPORTACIONES_INFORMES_CATALOGO_BACKUPS.md`, `MODELO_DE_DATOS.md` y contrato común de outbox/orquestación.

## 1. Propósito y límites

La tabla expresa la preferencia de un usuario respecto de un canal y tipo de evento dentro de un comercio. Su clave conceptual vigente en la matriz es:

`(business_id, user_id, channel, event_type)`

La preferencia no concede permisos, no crea membresías, no amplía el alcance de sucursales, no determina quién puede consultar un recurso y no sustituye la autorización de negocio. Tampoco representa un intento de entrega ni el estado de un proveedor externo.

Separación de responsabilidades:

- `notification_preferences`: elección del usuario para recibir categorías de notificación por canales habilitados.
- `notifications`: notificación lógica, evento de origen y destinatario lógico.
- `notification_deliveries`: intentos/resultado por canal, con idempotencia y reintentos controlados.
- `notification_groups`: agrupación de destinatarios autorizados; no son roles ni conceden permisos.
- `notification_group_memberships`: historial de asignaciones de membresías a grupos.
- `subscription_notices`: intención/planificación de avisos SaaS en el plano de plataforma; su materialización tenant-scoped pasa por el servicio confiable y las tablas comunes de notificación.

No se agrega una segunda cola, tabla de entregas, tabla de suscripciones a eventos ni ledger de preferencias.

## 2. Contrato lógico conocido

| Elemento | Definición respaldada |
|---|---|
| Ámbito | T, propiedad del comercio. |
| PK/UNIQUE | `(business_id,user_id,channel,event_type)`. |
| Comercio | `business_id` obligatorio; delimita tenant. |
| Usuario | `user_id` obligatorio; usuario global cuya identidad debe validarse. |
| Canal | `channel`; catálogo cerrado y habilitación por plataforma pendientes. |
| Tipo de evento | `event_type`; catálogo cerrado y versionado pendiente. |
| Operaciones | SELECT/INSERT/UPDATE dentro del tenant activo y con permiso; DELETE físico denegado salvo purga/retención separada. |
| Efecto | La preferencia se consulta al decidir destinatarios/canales, sin anular obligaciones legales, avisos críticos ni controles de seguridad. |

La clave primaria indicada procede de la matriz maestra. No se presume que las columnas tengan ya tipos PostgreSQL, collation, longitud, defaults o FK aprobadas.

## 3. Campos y semántica candidata

| Campo lógico | Requisito |
|---|---|
| `business_id` | Obligatorio; tenant propietario. |
| `user_id` | Obligatorio; usuario al que corresponde la preferencia. Debe existir una relación verificable entre el usuario y una membresía del comercio, vigente o histórica según política de conservación. |
| `channel` | Obligatorio; código normalizado de canal admitido por plataforma. No aceptar valores libres del cliente. |
| `event_type` | Obligatorio; código tipado de evento admitido por plataforma. No aceptar valores arbitrarios. |
| `is_enabled` | Campo booleano candidato para expresar opt-in/opt-out de la combinación. La matriz no confirma todavía nombre, default ni semántica final; requiere aprobación. |
| `created_at`, `updated_at` | Timestamps server-side candidatos para auditoría técnica. No se aceptan timestamps enviados por el cliente. |
| `updated_by_user_id` | Actor opcional candidato si el cambio puede realizarlo un administrador autorizado en nombre del usuario; la matriz no define aún esta capacidad. |

Los campos `is_enabled`, timestamps y actor son propuesta de diseño, no columnas aprobadas. No agregar `branch_id` por defecto: la clave vigente es tenant/user/channel/event_type y el modelo actual no documenta preferencias independientes por sucursal. Si se necesitara alcance por sucursal, debe aprobarse como cambio funcional y relacional explícito.

## 4. Relaciones e integridad pendientes

1. `business_id` debe enlazar al comercio con clave candidata tenant-safe.
2. `user_id` referencia identidad global `users`; el acceso efectivo debe comprobar que el usuario tiene o tuvo relación válida con el comercio mediante `business_memberships`. No inventar una FK compuesta contra `business_memberships` sin resolver la cardinalidad: puede haber varias membresías históricas del mismo usuario en un tenant.
3. Si se decide almacenar `membership_id`, debe aclararse si la preferencia sobrevive a la revocación y reingreso del usuario. La PK actual usa `user_id`, no `membership_id`; no introducirlo silenciosamente.
4. UNIQUE/PK compuesta debe impedir dos preferencias para el mismo comercio, usuario, canal y tipo de evento.
5. Catálogos de canales y eventos deben validar valores admitidos; no hay evidencia suficiente para aprobar tablas de catálogo adicionales. Podrían ser códigos versionados de plataforma, pero el mecanismo físico queda pendiente.
6. No hay FK directa de preferencias a `notifications` ni a `notification_deliveries`: la preferencia es configuración consultada al resolver el destinatario/canal, no una entrega concreta.
7. La eliminación/revocación de membresía no debe borrar automáticamente la preferencia sin una política explícita de retención y privacidad.

## 5. Evaluación en el flujo de notificación

Flujo lógico recomendado, sujeto al contrato de eventos ya vigente:

1. Un evento de dominio válido produce una intención de notificación mediante el mecanismo común, sin enviar mensajes dentro de la transacción comercial.
2. El servicio resuelve el destinatario a partir del evento y las reglas de destinatarios autorizados.
3. Verifica tenant, usuario, membresía vigente cuando corresponda, grupo y permisos de acceso al recurso.
4. Consulta la preferencia exacta por tenant, usuario, canal y tipo de evento.
5. Aplica las reglas de obligatoriedad, criticidad y canal permitidas por plataforma.
6. Si el canal está permitido, registra/usa `notifications` y `notification_deliveries`; cada intento es idempotente y queda sujeto a reintentos del worker.
7. Antes de ejecutar el envío, vuelve a comprobar condiciones que puedan haber cambiado: membresía, autorización, canal habilitado, preferencia y vigencia del destino.
8. Registra el resultado de entrega en el mecanismo común; una preferencia no se modifica por un fallo de proveedor.

La preferencia no puede convertir un evento no autorizado en notificable ni filtrar datos que el destinatario no puede consultar. El mensaje debe contener el mínimo de información y dirigir a una pantalla/API que vuelva a autorizar el acceso.

## 6. Reglas que requieren decisión de producto/plataforma

No se consideran definidas por la mera existencia de la tabla:

- Si ausencia de fila significa habilitado por defecto o deshabilitado por defecto.
- Si las preferencias se inicializan con filas para todos los pares canal/evento o se almacenan solo las excepciones.
- Catálogo de canales: por ejemplo, notificación dentro de la app, correo, push o mensajería externa; disponibilidad real y consentimiento por canal.
- Catálogo de `event_type`, agrupación de eventos y versionado.
- Categorías obligatorias/no silenciables: seguridad, autenticación, cambios de permisos, facturación/estado contractual, incidentes de cuenta y avisos legalmente requeridos. No asumir que toda notificación SaaS es obligatoria ni que toda notificación comercial puede silenciarse.
- Si el usuario puede configurar preferencias por sí mismo, si un administrador puede modificarlas y qué evidencia/aviso requiere la modificación administrativa.
- Si preferencias personales se mantienen entre comercios o son estrictamente independientes por tenant (la PK vigente indica independencia por comercio).
- Si un usuario que deja un comercio puede consultar, exportar o eliminar sus preferencias y bajo qué retención.
- Cómo tratar canales no verificados, destinos inválidos, rebotes, bajas externas y revocaciones de consentimiento.
- Si la preferencia se evalúa al crear la notificación, al resolver el destinatario o inmediatamente antes de cada intento; recomendación: registrar una decisión auditable al resolver y revalidar antes del envío, sin reescribir intentos pasados.
- Zona horaria/ventanas de silencio y límites de frecuencia; no están en el contrato actual y no deben añadirse por inferencia.

## 7. Seguridad y RLS

- RLS tenant-scoped: el usuario solo consulta/modifica preferencias de su comercio activo y con identidad validada.
- El usuario puede gestionar sus propias preferencias si el catálogo de permisos lo habilita; el permiso de administración no debe derivarse de la mera pertenencia al grupo.
- Un administrador solo puede modificar preferencias ajenas mediante permiso explícito y política auditada; no se asume que el permiso genérico de notificaciones lo autorice.
- El servicio de notificaciones puede leer preferencias dentro del tenant y actualizar únicamente mediante operaciones confiables; no obtiene permiso para modificar roles, membresías o datos comerciales.
- Los workers no confían en `business_id`, `user_id`, `channel` ni `event_type` recibidos en un payload no verificado.
- El envío a un canal externo requiere destino verificado, consentimiento y reglas del proveedor aplicables. Tokens/secretos de proveedores nunca se almacenan en preferencias.
- Cambios de preferencias deben quedar auditados con actor, tenant, clave afectada y valores antes/después mínimos. No registrar direcciones, teléfonos ni contenido del mensaje si no es necesario.
- La baja de un canal externo o una revocación de consentimiento debe prevalecer sobre una preferencia habilitada.
- RLS no sustituye la autorización del destinatario sobre el recurso mencionado en la notificación.

La matriz RLS actual clasifica `notification_preferences` como T: SELECT/INSERT/UPDATE dentro del tenant activo con permiso; DELETE físico denegado salvo retención/purga separada. Esta ficha no amplía esa política.

## 8. Pruebas de aceptación

| ID | Prueba | Resultado esperado |
|---|---|---|
| NP-01 | Usuario de otro tenant intenta consultar/modificar preferencia | RLS y API deniegan acceso. |
| NP-02 | Misma combinación tenant/usuario/canal/evento duplicada | PK/UNIQUE rechaza duplicado. |
| NP-03 | Canal o event_type no catalogado | Rechazo de validación; no se guarda valor arbitrario. |
| NP-04 | Usuario sin membresía válida intenta gestionar preferencia del tenant | Denegación según política de acceso vigente. |
| NP-05 | Preferencia deshabilitada para canal opcional | No se crea intento de entrega en ese canal. |
| NP-06 | Evento obligatorio/seguridad con preferencia deshabilitada | Se aplica la política de obligatoriedad aprobada; no se silencia por una preferencia ordinaria. |
| NP-07 | Canal/destino revocado externamente | No se envía aunque la preferencia figure habilitada. |
| NP-08 | Reintento del worker | No duplica notificación lógica ni intento confirmado; idempotencia de entrega preservada. |
| NP-09 | Usuario pierde membresía después de encolar | El worker revalida y no expone datos al usuario revocado. |
| NP-10 | Administrador modifica preferencia ajena sin permiso especial | Denegación y auditoría de intento cuando corresponda. |
| NP-11 | Baja/cambio de preferencia concurrente con entrega | Punto de evaluación y resultado quedan auditables; no se reescriben intentos históricos. |
| NP-12 | Borrado ordinario de preferencia | Denegado; se usa desactivación o purga autorizada según política. |
| NP-13 | Grupo de notificación contiene membresía revocada | El miembro no recibe mensaje aunque el grupo conserve historial. |
| NP-14 | Notificación incluye datos de recurso no autorizado | No se entrega contenido sensible; acceso posterior vuelve a validar permisos. |
| NP-15 | Preferencia de un comercio se consulta desde otro | No hay lectura cruzada aunque user_id coincida. |
| NP-16 | Evento SaaS originado en plano de plataforma | Se materializa mediante servicio confiable en el tenant destinatario; no expone tablas G/X ni elude reglas de canal/consentimiento. |

## 9. Dictamen

Queda documentado el propósito, la clave tenant/user/channel/event_type, la separación de responsabilidades y la política RLS conceptual ya existente. No se agrega entidad ni se cambia el conteo de 202.

La ficha es **parcial/preliminar** porque aún faltan el contrato de valores/default, catálogos de canales y eventos, semántica de notificaciones obligatorias, reglas de consentimiento, administración de preferencias, relación exacta con membresías, tipos/constraints/FK y pruebas con PostgreSQL real.

No se genera DDL, no se modifica PostgreSQL, no se habilitan proveedores de mensajería ni se certifica la implementación. M06 continúa bloqueado.


## 10. Precedencia del contrato común de notificaciones — 21/12/2026

La evaluación de preferencias se integra con el contrato global de publicación recuperable. `notification_preferences` es configuración consultada al resolver destinatario/canal; no es cola ni entrega. La notificación lógica se persiste en `notifications` dentro de la transacción de origen y el despacho/reintento por canal corresponde a `notification_deliveries`. No se agrega outbox genérica en v1.

Antes de cada despacho se revalidan membresía, autorización sobre el recurso, canal habilitado, preferencia aplicable, consentimiento/destino verificado y vigencia. El resultado de un intento no reescribe preferencias ni historial. Las reglas sobre defaults, obligatoriedad/no silenciables, catálogos, consentimiento y ventanas de silencio siguen siendo pendientes de producto/plataforma y no se presumen resueltas por esta alineación. No se modifica la PK propuesta ni se agrega FK a membresía; la cardinalidad histórica/reingreso continúa requiriendo definición física.

Ver [CONTRATO_GLOBAL_ORDEN_LOCKS_PUBLICACION_EVENTOS_2026-12-21.md](CONTRATO_GLOBAL_ORDEN_LOCKS_PUBLICACION_EVENTOS_2026-12-21.md) y [AUDITORIA_CONCILIACION_LOCKS_DOMINIOS_RESTANTES_NOTIFICACIONES_2026-12-21.md](AUDITORIA_CONCILIACION_LOCKS_DOMINIOS_RESTANTES_NOTIFICACIONES_2026-12-21.md). M06-B27 permanece abierto. No hay DDL ni pruebas PostgreSQL ejecutadas.
