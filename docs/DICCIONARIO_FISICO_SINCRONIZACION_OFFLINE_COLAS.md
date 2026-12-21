# Diccionario físico preliminar — sincronización, dispositivos y operación offline

**Estado:** especificación física preliminar; no es DDL ni implementación.  
**Alcance:** las cuatro entidades ya incluidas en el inventario de 193: `business_device_registrations`, `device_sync_cursors`, `sync_operations` y `sync_conflicts`. No se agregan entidades.

## 1. Principios e invariantes

1. El servidor es autoridad de identidad, membresía, permisos, sucursal, estado SaaS, inventario, caja y aceptación de operaciones.
2. Android conserva una outbox durable; una operación local es una intención/comando, no un hecho comercial confirmado.
3. Toda operación tiene UUID de origen, clave idempotente, dispositivo registrado, secuencia local por dispositivo/tenant, versión de esquema y hash del payload canónico.
4. La idempotencia es por tenant + dispositivo + clave. Misma clave y mismo hash devuelve la respuesta persistida; misma clave y distinto hash produce conflicto de protocolo, nunca una segunda ejecución.
5. El orden local preserva dependencias del mismo dispositivo; no existe orden global confiable entre dispositivos. La concurrencia entre sucursales/dispositivos se resuelve en el dominio con bloqueos, constraints y transacciones.
6. El cursor del servidor es opaco y solo avanza después de persistir la página/eventos confirmados. El cliente no puede elegir ni adelantar el cursor.
7. Rechazo, revisión o conflicto no elimina el comando ni sus pruebas. La cola conserva payload original y respuesta; correcciones crean un comando nuevo enlazado.
8. La cola local debe sobrevivir cierres, reinicios, pérdida de conectividad y reintentos. La UI no marcará sincronizado antes de recibir confirmación durable del servidor.
9. La sincronización no modifica retroactivamente snapshots de precio aceptados en ventas offline.
10. La ventana offline máxima es 72 horas desde la última confirmación válida del servidor; no se extiende con reloj local.

## 2. Convenciones comunes

- Todos los IDs son UUID; timestamps persistidos en UTC con precisión definida por plataforma.
- Importes/cantidades usan tipos decimales exactos, no float/double.
- Los campos `business_id` y `device_registration_id` son obligatorios en el plano tenant; `branch_id` es obligatorio para comandos comerciales que operan en sucursal.
- Claves foráneas tenant-safe: `(business_id, device_registration_id)`; las relaciones a usuario/membresía validan correspondencia usuario↔membresía↔comercio.
- Los campos de identidad, tenant, sucursal, actor, permiso y estado SaaS enviados por el cliente son contexto declarativo y se vuelven a resolver/validar en servidor. Nunca son autoridad.
- Payloads se validan por allowlist de comando, versión, tamaño máximo, esquema y referencias tipadas. No aceptar SQL, nombres de tabla/columna, rutas arbitrarias ni IDs de otro tenant.
- Retención de payloads y respuestas: política pendiente; preservar claves idempotentes al menos durante toda la vida útil del efecto comercial y la ventana de reintento/recuperación, sin borrar referencias auditables.

## 3. business_device_registrations

Vincula un dispositivo global registrado a un comercio y a una identidad/membresía autorizada. El registro global de dispositivo sigue en `registered_devices`; esta entidad representa su habilitación dentro del tenant.

| Columna | Tipo propuesto | Nulo | Regla |
|---|---|---:|---|
| id | UUID | No | PK |
| business_id | UUID | No | Tenant |
| device_id | UUID | No | FK a registered_devices |
| user_id | UUID | No | Identidad global |
| membership_id | UUID | No | Membresía del mismo usuario/tenant |
| status | TEXT | No | pending, active, suspended, revoked |
| branch_scope_mode | TEXT | No | all_branches o selected_branches |
| registered_at | TIMESTAMPTZ | No | Tiempo servidor |
| last_seen_at | TIMESTAMPTZ | Sí | Último contacto autenticado |
| revoked_at | TIMESTAMPTZ | Sí | Revocación server-side |
| revoked_by_membership_id | UUID | Sí | Actor autorizante tenant-safe |
| revocation_reason | TEXT | Sí | Motivo |
| credential_version | BIGINT | No | Versión de credenciales/grants |
| created_at / updated_at | TIMESTAMPTZ | No | Auditoría |

**Claves y constraints**
- PK `(id)`; UNIQUE `(business_id,id)`; UNIQUE `(business_id,device_id)`.
- FK compuestas a dispositivo global, comercio, membresía y usuario; FK o trigger valida que membership.user_id = user_id y membership.business_id = business_id.
- CHECK status y branch_scope_mode; estado active exige membresía vigente.
- Revocación es terminal para esa registración; reactivación controlada crea una nueva versión o registro histórico según política de sesiones, nunca borra el evento de revocación.
- Índices por `(business_id,status)`, `(business_id,user_id,status)` y `(device_id)`.

## 4. device_sync_cursors

Mantiene posiciones independientes para descargar cambios del servidor y para confirmar recepción/aplicación del cliente. Un cursor no representa autorización ni reemplaza el control de versiones por dominio.

| Columna | Tipo propuesto | Nulo | Regla |
|---|---|---:|---|
| id | UUID | No | PK |
| business_id | UUID | No | Tenant |
| device_registration_id | UUID | No | Dispositivo habilitado |
| stream_key | TEXT | No | Allowlist: catálogo, clientes, precios, stock y configuración permitida |
| cursor_token | TEXT | Sí | Token opaco emitido por servidor |
| last_server_sequence | BIGINT | No | Monótona por stream/tenant |
| last_client_ack_sequence | BIGINT | No | Última secuencia confirmada por cliente |
| schema_version | INTEGER | No | Versión de contrato |
| snapshot_version | TEXT | Sí | Versión del snapshot base |
| last_pulled_at | TIMESTAMPTZ | Sí | Servidor |
| last_acked_at | TIMESTAMPTZ | Sí | Servidor |
| created_at / updated_at | TIMESTAMPTZ | No | Auditoría |

**Claves y constraints**
- PK `(id)`; UNIQUE `(business_id,id)`; UNIQUE `(business_id,device_registration_id,stream_key)`.
- FK compuesta a `business_device_registrations(business_id,id)`.
- CHECK secuencias >= 0; ACK no puede exceder la secuencia efectivamente entregada al dispositivo.
- Cursor opaco, no editable por el cliente; el backend persiste avance en la misma transacción que registra el lote servido.
- Índice por dispositivo/stream y por fecha de actualización.
- El servidor debe poder reconstruir un snapshot completo si el cursor expiró o no es compatible; no intentar continuar desde un token inválido.

## 5. sync_operations

Registro server-side del comando recibido, su identidad idempotente, validación, resultado y vínculo a efectos de dominio. El payload es inmutable una vez recibido.

| Columna | Tipo propuesto | Nulo | Regla |
|---|---|---:|---|
| id | UUID | No | PK server-side |
| business_id | UUID | No | Tenant resuelto en servidor |
| device_registration_id | UUID | No | Dispositivo autenticado |
| client_operation_id | UUID | No | UUID generado localmente |
| idempotency_key | TEXT | No | Clave única estable por comando |
| local_sequence | BIGINT | No | Secuencia monotónica por dispositivo |
| command_type | TEXT | No | Allowlist versionada |
| command_version | INTEGER | No | Versión de esquema/comando |
| payload | JSONB | No | Payload canónico validado y limitado |
| payload_hash | TEXT | No | Hash criptográfico del payload canónico |
| client_created_at | TIMESTAMPTZ | Sí | Dato declarativo, no autoritativo |
| server_received_at | TIMESTAMPTZ | No | Tiempo servidor |
| actor_user_id | UUID | No | Identidad validada |
| membership_id | UUID | No | Membresía validada |
| branch_id | UUID | Sí | Obligatoria según comando |
| status | TEXT | No | received, processing, accepted, rejected, review, conflict |
| attempt_count | INTEGER | No | Reintentos técnicos |
| result | JSONB | Sí | Respuesta estable y minimizada |
| result_hash | TEXT | Sí | Hash de respuesta persistida |
| domain_resource_type | TEXT | Sí | Tipo allowlist para diagnóstico |
| domain_resource_id | UUID | Sí | ID del recurso, validado por servicio |
| last_error_code | TEXT | Sí | Código estable sin secretos |
| processed_at | TIMESTAMPTZ | Sí | Tiempo servidor |
| created_at / updated_at | TIMESTAMPTZ | No | Auditoría |

**Claves y constraints**
- PK `(id)`; UNIQUE `(business_id,id)`.
- UNIQUE `(business_id,device_registration_id,idempotency_key)`.
- UNIQUE `(business_id,device_registration_id,client_operation_id)`.
- UNIQUE `(business_id,device_registration_id,local_sequence)`.
- FK compuestas a dispositivo registrado, membresía y sucursal del mismo tenant.
- CHECK secuencia > 0, attempt_count >= 0, command_version > 0 y estados válidos.
- Payload, hash, actor, dispositivo, secuencia y clave idempotente inmutables. Transiciones de estado limitadas; respuesta final inmutable.
- No usar FK polimórfica libre para efectos. Las referencias a ventas/cobros se validan por servicios de dominio y se registran con tipo allowlist; si se requiere integridad relacional fuerte, se incorpora FK tipada al módulo sin ciclos.
- Índices para estado/recepción, dispositivo/secuencia, sucursal/fecha y trabajos pendientes.
- Repetición idempotente consulta primero el registro existente; el dominio no se ejecuta dos veces. Dos solicitudes concurrentes con misma clave se serializan por UNIQUE y bloqueo.

## 6. sync_conflicts

Incidencia de conciliación vinculada a una operación recibida y al recurso de dominio afectado. Una operación puede originar más de una incidencia, pero cada causa concreta se deduplica.

| Columna | Tipo propuesto | Nulo | Regla |
|---|---|---:|---|
| id | UUID | No | PK |
| business_id | UUID | No | Tenant |
| sync_operation_id | UUID | No | Operación origen |
| conflict_key | TEXT | No | Dedupe por operación/tipo/recurso |
| resource_type | TEXT | No | Allowlist |
| resource_id | UUID | Sí | Recurso validado |
| conflict_code | TEXT | No | Código estable |
| severity | TEXT | No | info, warning, blocking |
| details | JSONB | No | Diagnóstico minimizado, sin secretos |
| status | TEXT | No | open, in_review, resolved, rejected |
| resolution_code | TEXT | Sí | Decisión explícita |
| resolution_payload | JSONB | Sí | Datos de resolución validados |
| resolved_by_membership_id | UUID | Sí | Actor autorizado |
| created_at / resolved_at | TIMESTAMPTZ | No/Sí | Tiempo servidor |

**Claves y constraints**
- PK `(id)`; UNIQUE `(business_id,id)`; UNIQUE `(business_id,sync_operation_id,conflict_key)`.
- FK compuesta a `sync_operations(business_id,id)`; FK actor a membresía tenant-safe.
- CHECK estados/severidad; estado resolved exige resolution_code, actor y resolved_at.
- Historial de resolución se conserva en audit_events; no borrar ni sobrescribir el diagnóstico original.
- Índices por tenant/estado/fecha, operación y recurso.

## 7. Protocolo de sincronización

### 7.1 Descarga (pull)
1. Autenticar sesión y dispositivo; comprobar registro activo, membresía, permisos, suscripción, sucursales y grant offline.
2. Validar stream permitido y versión de esquema.
3. Servir snapshot inicial o delta con token opaco, secuencia de servidor y tamaño de página limitado.
4. El dispositivo aplica el lote en una transacción local y confirma ACK; si falla la aplicación, no avanza el cursor local.
5. El servidor registra el ACK y solo avanza el cursor confirmado. Páginas repetidas son inocuas.
6. Cambios de permisos, precios, configuración, revocaciones y suscripción deben tener prioridad de invalidación/revalidación. El catálogo cacheado no concede permiso para operar.

### 7.2 Envío (push)
1. El dispositivo toma un lote ordenado por dependencias; nunca envía un comando dependiente antes de su predecesor.
2. Cada comando incluye ID, idempotency key, secuencia, tipo/versión, payload, hash y metadatos temporales locales.
3. El backend valida tamaño, esquema, identidad, dispositivo, membresía, sucursal, permiso, estado SaaS, ventana offline y reglas del dominio.
4. Registra/recupera idempotencia antes de ejecutar. Comando aceptado y efectos comerciales se confirman en una única transacción de dominio, junto con resultado persistido.
5. Comandos independientes pueden procesarse en paralelo; comandos dependientes conservan orden. No garantizar orden global entre dispositivos.
6. Devuelve por comando un resultado estable: accepted, rejected, review o conflict, con código y referencia. No devolver secretos ni detalles de otro tenant.
7. La app solo marca sincronizado al persistir localmente la respuesta final. Un timeout deja estado pendiente de consulta/reintento con la misma clave.

### 7.3 Dependencias y lotes
- Cada comando puede declarar dependencias por IDs de operaciones previas del mismo dispositivo. Backend verifica que existan y estén aceptadas o que el contrato permita su encadenamiento atómico.
- Si falla una operación raíz, las dependientes quedan bloqueadas/revisión; no se ejecutan parcialmente.
- Un lote no es una transacción gigante: cada agregado comercial se confirma atómicamente. Respuesta parcial por comando.
- La secuencia local detecta huecos/reordenamientos, pero no reemplaza idempotencia ni se interpreta como tiempo absoluto.
- Reenvío de una secuencia ya recibida con mismo ID/hash devuelve resultado; mismo número con contenido distinto es conflicto de protocolo y alerta técnica.

## 8. Política de conflictos por dominio

| Dominio | Regla |
|---|---|
| Venta offline | Conserva precio, descuentos y lista aceptados como snapshot. Revalida permisos, cliente, sucursal, caja, stock según política y suscripción. Nunca recalcula el precio con la lista actual. |
| Cobro offline | Se vincula a venta/obligación válida y medio de pago admitido; no se duplica por reintento. Si venta no aceptada, queda dependiente/revisión. |
| Stock | No aplicar saldos absolutos del dispositivo. Recalcular desde ledger y balances bajo bloqueo; política de stock negativo decide aceptación/revisión/rechazo. |
| Caja | Solo sesión abierta previamente confirmada online. Cierre offline conserva snapshot y queda pendiente; no habilita otra apertura hasta conciliar. |
| Cliente/producto maestros | Versionado optimista. Campos no conflictivos pueden mergearse por campo; cambios concurrentes incompatibles requieren revisión. |
| Precios | El snapshot usado por venta se conserva; la sincronización de la lista no altera ventas previas. |
| Compras/transferencias/ajustes/canjes Club | No se aceptan como comandos offline en primera versión; API rechaza comando fuera de allowlist. |
| Reservas de pedidos | Ventas Android offline no crean ni consumen reservas; disponibilidad se valida contra reservas activas al sincronizar. |
| Producción y entregas | Solo online en primera versión; comandos offline no permitidos hasta definir contrato específico. |

## 9. Tiempo, suspensión y autorización

- Última confirmación/grant válido del servidor fija inicio de ventana máxima de 72 horas. El cliente no puede renovar el grant.
- El reloj local y la secuencia no prueban por sí solos el instante real de creación. Registrar hora local, offset, última hora server observada, secuencia y tiempo de recepción server.
- Operación demostrablemente anterior a suspensión efectiva puede evaluarse; igual/posterior o evidencia dudosa queda en revisión o rechazo según política, sin efectos parciales.
- Membresía, usuario, dispositivo, sucursal o permiso revocado bloquea nuevas operaciones; pendientes se preservan y se evalúan individualmente.
- Rechazo o expiración de grant no borra outbox ni convierte el comando en aceptado.
- Al exceder 72 horas sin confirmación, bloquear nuevas operaciones offline y mantener consulta/recuperación de pendientes.

## 10. Seguridad y privacidad local

- Base local cifrada; claves en almacén seguro del sistema operativo. No guardar tokens de larga vida ni secretos de proveedor en payloads.
- Minimizar datos descargados por sucursal/permiso; datos sensibles con expiración y borrado controlado cuando corresponda.
- Protección contra restauración/clonado de backups locales: el dispositivo y sus credenciales se revocan/rotan; no confiar en una copia como dispositivo nuevo autorizado.
- Logs no incluyen payload sensible completo, tokens ni datos de pago; usar IDs de correlación.
- RLS protege tenant; API valida sucursal y permiso; worker obtiene contexto desde registros confiables, no del payload.
- Limitar tamaño, frecuencia, tasa, profundidad JSON y cantidad de operaciones por lote. Validar firmas/hash de integridad sin confundir integridad con autoridad temporal.

## 11. Observabilidad, retención y recuperación

Métricas mínimas: antigüedad de outbox, pendientes por dispositivo, latencia pull/push, tasa de reintentos, duplicados idempotentes, conflictos por código, rechazos por permiso/grant, cursores expirados, fallos por versión de esquema y duración de procesamiento.

Alertas: cola estancada, dispositivo con secuencia anómala, hash distinto bajo clave existente, alta tasa de conflictos, cursor inválido repetido y backlog por tenant.

La retención exacta de payloads, resultados, cursores, snapshots y conflictos queda pendiente de política legal/operativa. Las claves idempotentes y referencias a hechos comerciales no pueden purgarse mientras exista riesgo de reintento o necesidad de auditoría. El borrado de payload puede separarse de un tombstone/hash mínimo si la política lo permite.

## 12. Pruebas de aceptación mínimas

1. Repetir el mismo comando 10 veces: un solo efecto y misma respuesta.
2. Misma clave con payload diferente: conflicto, sin segundo efecto.
3. Dos dispositivos venden simultáneamente la última existencia: resultado según política de stock, sin saldo perdido.
4. Timeout después de commit y antes de respuesta: reintento devuelve resultado previo.
5. Cierre Android durante envío: outbox durable y recuperación sin duplicar.
6. Aplicación local de delta fallida: cursor no avanza.
7. Página pull repetida: no duplica filas locales.
8. Cursor expirado: snapshot completo y reconciliación sin borrar operaciones pendientes.
9. Hueco/reordenamiento de secuencia: detectado sin inferir tiempo absoluto.
10. Operación dependiente antes de raíz: bloqueada hasta resolución.
11. Clave idempotente de otro tenant/dispositivo: no colisiona ni expone resultado.
12. Tenant/branch/actor manipulados en payload: backend los rechaza o resuelve por contexto autenticado.
13. Membresía revocada con token vigente: comando bloqueado/revisión.
14. Dispositivo revocado: no puede enviar ni renovar cursor/grant.
15. Ventana offline vencida: no admite nuevas operaciones; preserva pendientes.
16. Suspensión efectiva durante desconexión: evalúa temporalidad; dudosas en revisión.
17. Precio actualizado mientras el dispositivo estaba offline: venta conserva snapshot aceptado.
18. Dos ventas offline compiten por stock: regla de stock aplicada transaccionalmente.
19. Venta offline con sesión de caja no confirmada: rechazo.
20. Cierre de caja offline: conserva arqueo y bloquea nueva apertura hasta conciliación.
21. Cobro dependiente de venta rechazada: no se aplica.
22. Operación fuera de allowlist offline: rechazo explícito.
23. Comando de otra versión no compatible: respuesta de actualización requerida, sin efecto.
24. Payload sobredimensionado/malformado: rechazo seguro y auditable.
25. Worker concurrente reclama el mismo lote: lease evita doble procesamiento.
26. Lease vencido tras caída: reanudación idempotente.
27. Deadlock/transacción abortada: reintento con misma clave y orden estable.
28. Restauración de backup local antiguo: no resucita dispositivo revocado ni duplica operaciones.
29. RLS impide leer operaciones/cursor/conflictos de otro tenant.
30. Error de servidor no terminal: mantiene estado retryable y no clasifica como rechazo comercial.
31. Respuesta terminal guardada antes del ACK: cliente recupera respuesta.
32. Cambio de permisos durante lote: cada comando valida estado autoritativo al procesar.
33. Conflicto resuelto por usuario: actor, motivo y decisión auditados; no muta evento original.
34. Borrado/retención de payload: mantiene tombstone/hash y protección contra reejecución.
35. Dos solicitudes concurrentes con misma clave: una ejecución, la otra recupera resultado.
36. Secuencia repetida con distinto UUID/hash: conflicto de protocolo.
37. Sucursal desactivada: operación no se aplica.
38. Grant expirado pero reloj local atrasado: servidor prevalece.
39. Datos sensibles cacheados: se respetan permisos, alcance y política de expiración.
40. Sincronización parcial del lote: cada comando reporta estado independiente y dependencias se respetan.

## 13. Pendientes antes de DDL

- Selección de librería de base local/cifrado y estrategia de migraciones SQLite.
- Definición exacta de payload por comando, límites y versiones soportadas.
- Algoritmo/canal de secuencias server-side y cursor de cambios.
- Retención legal y operacional de payloads, respuestas y tombstones.
- Evidencia temporal verificable más fuerte que reloj local/grant firmado.
- Parámetros de backoff, tamaño de lote, cuotas y SLA.
- Pruebas PostgreSQL/SQLite, instrumentación, métricas y pruebas de caos.
- Contratos de migración de esquema local y recuperación de versiones antiguas.

**No implementado:** no se generó DDL, código Android, API, workers, outbox real ni pruebas ejecutadas.


## 14. Alcance de idempotencia de ingreso y publicación de salida — 21/12/2026

sync_operations registra comandos entrantes desde dispositivos: identidad del comando, clave idempotente, hash, validación y respuesta terminal. No es una outbox de eventos salientes y no debe utilizarse como cola genérica de publicación.

Los efectos comerciales confirmados y el resultado del comando se guardan en la misma transacción de dominio. Cuando la operación debe generar una notificación, la fila notifications se inserta dentro de esa misma transacción; notification_deliveries conserva los intentos/estados por destinatario y canal y se procesa mediante worker recuperable con lease y reintentos idempotentes. Una falla de entrega no revierte el hecho comercial.

audit_events conserva auditoría append-only, no estado de entrega. subscription_notices conserva planificación de avisos SaaS y se materializa en el tenant por servicio confiable. No se incorpora outbox genérica en v1; las integraciones externas distintas de notificaciones quedan diferidas hasta definir proveedor/consumidor, garantías y retención, con revisión formal del inventario. El contrato global está en CONTRATO_GLOBAL_ORDEN_LOCKS_PUBLICACION_EVENTOS_2026-12-21.md.
