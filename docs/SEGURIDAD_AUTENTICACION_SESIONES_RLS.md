# Seguridad de autenticación, sesiones y aislamiento RLS — NaturalGestion

**Estado:** especificación técnica preliminar. No es código ejecutable ni DDL.

## 1. Modelo de confianza

- El proveedor de identidad autentica a la persona. La API valida sesión/token, emisor, audiencia, firma, expiración y estado.
- La identidad global se vincula a membresías independientes por comercio.
- La API resuelve el comercio y sucursal desde una membresía activa; nunca confía en identificadores enviados por el cliente sin validarlos.
- La autorización combina identidad autenticada, membresía activa, permiso atómico, alcance de sucursal, estado de suscripción y reglas del dominio.
- PostgreSQL RLS es una segunda barrera de aislamiento. No sustituye autorización de negocio ni validaciones transaccionales.
- Web y Android no reciben credenciales privilegiadas de base de datos. Toda operación pasa por la API.

## 2. Autenticación y ciclo de sesión

El proveedor definitivo queda pendiente. La integración deberá admitir autenticación moderna con tokens de acceso de vida breve, renovación controlada y MFA para acciones sensibles cuando esté disponible.

La aplicación deberá validar tokens en servidor; rechazar tokens vencidos, mal firmados o con emisor/audiencia incorrectos; limitar duración e inactividad de sesiones; rotar credenciales de renovación y detectar reutilización; proteger secretos locales mediante almacenamiento seguro del sistema operativo; y no incluir tokens, contraseñas ni secretos en logs, telemetría, URL o errores.

Se exigirá autenticación reciente y segundo factor cuando esté disponible para cambios de correo/factores, transferencia de titularidad, recuperación excepcional y otras operaciones críticas.

La expiración del token no equivale a la revocación de una membresía. La API comprobará el estado vigente de membresía y permisos en cada operación sensible aunque el token siga válido.

## 3. Sesiones y dispositivos

Se mantendrá un registro de sesiones y dispositivos con identificadores opacos, identidad, plataforma, fecha de inicio, última actividad, estado y fechas de revocación. Se evitará recolectar huellas de dispositivo innecesarias.

El usuario podrá consultar sus sesiones activas, cerrar una sesión y cerrar las demás. Una medida de seguridad podrá revocar sesiones y credenciales de sincronización. La revocación se aplicará en servidor y se propagará a los dispositivos al recuperar conexión.

Los inicios desde dispositivo nuevo, cambios de credenciales/factores, revocación global y actividad anómala generarán notificaciones a canales verificados. Un fallo de notificación no revierte una medida confirmada; se registra y reintenta por canal.

## 4. Contexto de tenant

Para cada solicitud comercial, la API construye un contexto autenticado que contiene identidad, membresía activa, comercio, sucursal cuando corresponda, permisos efectivos, versión/estado de autorización, identificador de solicitud y dispositivo e instante de servidor.

El cliente no puede elegir libremente business_id, membresía, rol, permiso ni alcance. La API resuelve esos datos desde la identidad autenticada y valida cada referencia de entidad contra el mismo comercio y sucursal.

Los trabajos en segundo plano reciben contexto explícito y acotado, con identidad de servicio, comercio objetivo, propósito, correlación y permisos mínimos. No se permite contexto global implícito ni reutilizar contexto de una solicitud anterior.

## 5. Contexto seguro de PostgreSQL RLS

La estrategia propuesta es esquema compartido con business_id en toda tabla comercial y claves foráneas compuestas para impedir relaciones cruzadas.

- Habilitar y forzar RLS en todas las tablas con datos de tenant, incluidas auxiliares y auditoría; evaluar vistas y vistas materializadas.
- Crear políticas explícitas de lectura, inserción, actualización y borrado. El borrado físico estará prohibido para libros y registros históricos inmutables.
- Usar USING para limitar filas visibles/modificables y WITH CHECK para validar filas nuevas o resultantes de actualizaciones.
- Derivar el tenant autorizado exclusivamente de un sobre de contexto autenticado y verificado dentro de PostgreSQL. Las GUC pueden transportar el sobre, pero sus claims no son confiables hasta validar MAC/firma.
- La primera candidata B1 es HMAC-SHA-256 con `pgcrypto`; el secreto de verificación queda inaccesible al rol runtime y solo lo lee el propietario NOLOGIN de una función verificadora mínima. B1 sigue sujeta a prototipo y revisión.
- Vincular el sobre a la conexión y transacción vigentes mediante valores obtenidos del propio servidor, para impedir replay entre conexiones/transacciones.
- Establecer el sobre con alcance local a la transacción después de autenticar y autorizar. Cada solicitud corre en una transacción limpia; al finalizar, la conexión vuelve al pool sin contexto residual.
- La cuenta de conexión de la API no será superusuario, no tendrá BYPASSRLS y no será propietaria de las tablas protegidas. Las migraciones usarán identidad separada, no disponible en runtime.
- Las funciones SECURITY DEFINER, si fueran imprescindibles, tendrán propietario controlado, search_path fijo, validación de tenant y pruebas específicas. Preferir funciones invoker.
- No construir políticas mediante concatenación SQL con valores del cliente. Usar parámetros y funciones seguras.
- Informes, exportaciones, procesos batch y archivos deben conservar el contexto de tenant.

Una GUC personalizada no es una credencial criptográfica y puede ser modificada por SQL arbitrario bajo el rol runtime. La seguridad cross-tenant requiere validar dentro de PostgreSQL el sobre autenticado; el rol runtime no puede leer la clave ni fabricar un MAC válido. La alternativa HMAC B1 y sus límites están documentados en `PLAN_PROTOTIPO_CONTEXTO_RLS_FIRMADO_VS_ROLES_TENANT.md` y `CONTRATO_VERIFICADOR_CONTEXTO_HMAC_RLS_PRE_DDL.md`; no se declara implementada.

La matriz detallada por entidad y por operación (SELECT/INSERT/UPDATE/DELETE), incluidos archivos, informes, workers, notificaciones, auditoría y backups, se mantiene en [MATRIZ_POLITICAS_RLS.md](MATRIZ_POLITICAS_RLS.md). Ese documento complementa estas reglas generales y no implica políticas implementadas.

El inventario entidad por entidad y sus perfiles CRUD iniciales se encuentra en [INVENTARIO_FISICO_Y_PERFILES_RLS.md](INVENTARIO_FISICO_Y_PERFILES_RLS.md). Allí se identifican las entidades propuestas y sus perfiles iniciales, incluidas las nuevas estructuras de titularidad, invitaciones, recuperación, sesiones, dispositivos e historial de autorizaciones. El diccionario físico complementario se encuentra en [DICCIONARIO_FISICO_GOBIERNO_IDENTIDAD_SESIONES.md](DICCIONARIO_FISICO_GOBIERNO_IDENTIDAD_SESIONES.md). Los nombres siguen siendo propuestas de diseño hasta aprobar DDL y migraciones.

La definición de columnas, claves, estados, transacciones y RLS de las entidades de titularidad, invitaciones, transferencias, recuperación, sesiones y dispositivos se desarrolla en [DICCIONARIO_FISICO_GOBIERNO_IDENTIDAD_SESIONES.md](DICCIONARIO_FISICO_GOBIERNO_IDENTIDAD_SESIONES.md). Ese documento también define los controles para historial de roles y alcance.

## 6. Sucursal y permisos de negocio

RLS por business_id impide cruces entre comercios, pero no reemplaza el alcance por sucursal. La API verificará que la membresía tenga alcance all_branches o incluya la sucursal solicitada. Para operaciones consolidadas, validará todas las sucursales incluidas.

Las tablas con branch_id garantizarán mediante FK compuestas que la sucursal pertenece al mismo business_id. Tablas comunes sin sucursal también permanecen aisladas por comercio.

El permiso atómico se evalúa en backend. La caché de permisos, si se adopta, deberá invalidarse de forma segura ante cambios y revocaciones; para acciones críticas se consultará estado autoritativo.

## 7. Acceso global y soporte

Las identidades globales y el catálogo técnico de permisos requieren políticas específicas que no abran acceso a datos comerciales. El soporte tendrá roles internos separados de los roles de comercio, con acceso mínimo, temporal, justificado y auditable.

Soporte no podrá asumir la identidad de un usuario, leer información comercial por defecto, conceder permisos de comercio ni transferir titularidad. Cualquier acceso excepcional a datos requerirá expediente, aprobación independiente, alcance acotado, duración limitada y registro de cada lectura.

## 8. Android offline y revocaciones

Android conservará solo los datos necesarios para el trabajo offline aprobado. Los datos locales se protegen con almacenamiento cifrado respaldado por mecanismos seguros del dispositivo.

El dispositivo puede operar dentro de las 72 horas desde la última confirmación válida de suscripción ya definida. Ese plazo no extiende la autorización ni permite acciones administrativas offline. Al sincronizar, el servidor valida identidad/dispositivo, membresía, permisos, sucursal, suscripción y reglas temporales de cada operación.

Una revocación se aplica en servidor desde su confirmación. Al reconectar, se bloquean nuevas operaciones y las pendientes se preservan para validación individual, sin aceptarlas automáticamente ni borrar la cola.

## 9. Pruebas obligatorias

Antes de producción deberán automatizarse estas pruebas:
1. Usuario de comercio A no puede leer, insertar, modificar ni borrar datos de B.
2. Manipular business_id o branch_id no permite cruzar tenant o sucursal.
3. Conexiones reutilizadas del pool no conservan el contexto de otra solicitud.
4. RLS sigue activo para runtime y no puede ser omitido por esa cuenta.
5. FK compuestas impiden asociar entidades de otro comercio.
6. Membresía revocada o permiso retirado bloquea operaciones aunque el token no haya vencido.
7. Un usuario con sucursal limitada no accede a otras sucursales mediante informes/exportaciones.
8. Consultas, funciones, jobs, archivos y notificaciones mantienen aislamiento.
9. Revocación de sesión/dispositivo y rotación/reutilización de tokens se comportan correctamente.
10. Reintentos y operaciones offline no duplican efectos ni eluden autorización.
11. Soporte no puede autoelevarse ni acceder fuera del expediente autorizado.
12. Intentos denegados y accesos sensibles generan auditoría sin exponer secretos.

Las pruebas incluirán casos negativos, concurrencia, expiración, revocación, fallos de red y regresión por migración.

## 10. Pendientes antes de DDL e implementación

- Elegir proveedor de identidad, protocolo, MFA y estrategia de revocación.
- Definir duración de tokens, sesiones, inactividad, rotación y retención.
- Seleccionar backend/API y estrategia de pool/conexiones.
- Diseñar funciones seguras para obtener contexto y permisos en PostgreSQL.
- Completar permisos atómicos y roles internos de soporte.
- Resolver políticas RLS tabla por tabla, incluyendo identidad, auditoría, archivos y tareas.
- Definir cifrado en tránsito/en reposo, gestión y rotación de claves, secretos y monitoreo.
- Definir protección de base local Android y borrado remoto cuando sea posible.
- Crear matriz de pruebas automatizadas y revisión independiente.

**Estado real:** controles especificados para el diseño. No hay proveedor elegido, autenticación, sesiones, API, RLS ni controles de seguridad implementados.


## 9. Estado de suscripción y grants de operación offline

La autorización server-side combina identidad, membresía, permiso, alcance de sucursal y estado contractual SaaS. La plataforma emite confirmaciones/grants de suscripción para dispositivos Android con vigencia máxima de 72 horas desde la última confirmación válida del servidor. El dispositivo no puede renovar ni extender ese plazo mediante reloj local o cambios de estado locales.

Al superar la ventana sin conexión, se bloquean nuevas operaciones offline, preservando datos y cola pendiente. Al sincronizar se revalidan identidad, dispositivo, membresía, permisos, sucursal, caja, estado contractual y evidencia temporal de cada operación. Una suspensión efectiva se determina por servidor; las operaciones offline anteriores se evalúan con evidencia verificable y las posteriores o dudosas quedan en revisión, sin aceptación automática ni descarte.

Tras siete días corridos de gracia por impago, se bloquean nuevas escrituras comerciales y se mantiene lectura/exportación autorizada. La cancelación conserva operación normal hasta fin del período abonado; luego solo lectura/exportación durante 90 días, sujeta a obligaciones legales. Restaurar una copia no reactiva una suscripción ni permisos revocados: el estado contractual se reconcilia desde el plano de control de plataforma.

Los detalles de entidades, grants, estados y pruebas se encuentran en [DICCIONARIO_FISICO_SUSCRIPCIONES_FACTURACION_SAAS_CONTINUIDAD.md](DICCIONARIO_FISICO_SUSCRIPCIONES_FACTURACION_SAAS_CONTINUIDAD.md). Esta ampliación no implementa autenticación, grants ni políticas RLS.

## 10. Auditoría, alertas y notificaciones: controles de seguridad

La revisión [`REVISION_FISICA_RELACIONAL_AUDITORIA_SEGURIDAD_ALERTAS_NOTIFICACIONES.md`](`REVISION_FISICA_RELACIONAL_AUDITORIA_SEGURIDAD_ALERTAS_NOTIFICACIONES.md`) complementa este documento. La auditoría de lecturas sensibles se instrumenta en backend e incluye accesos permitidos y denegados relevantes, sin valores sensibles. Los actores de servicio deben estar registrados y limitados por propósito; el cliente no puede fijar tenant, actor, sucursal ni destinatarios.

Los eventos tenant y plataforma tienen ámbitos separados. Los permisos de auditoría no abren el dato consultado. Los grupos son listas de distribución, no roles. La atención de alerta crítica es una acción independiente y explícita. Workers y adaptadores de correo/WhatsApp no reciben credenciales privilegiadas ni acceso directo a tablas; procesan trabajos idempotentes con contexto recuperado desde registros confiables.

La implementación de FK, RLS, outbox/claim, proveedores, claves y pruebas sigue pendiente. No se afirma que exista un motor operativo.


## 11. Dispositivos registrados y protocolo offline

La habilitación de un dispositivo dentro de cada comercio, los cursores de sincronización, las operaciones idempotentes y los conflictos se detallan en [DICCIONARIO_FISICO_SINCRONIZACION_OFFLINE_COLAS.md](DICCIONARIO_FISICO_SINCRONIZACION_OFFLINE_COLAS.md). La identidad global del dispositivo no equivale a una autorización tenant: `business_device_registrations` valida la asociación con usuario, membresía, comercio y alcance de sucursales.

La revocación server-side invalida el registro y las credenciales/grants asociados. La cola pendiente se conserva para evaluación individual; no se acepta automáticamente ni se elimina. El cliente no puede establecer tenant, membresía, actor, sucursal ni cursor autoritativo. Las cuatro entidades de sincronización siguen siendo propuestas documentales hasta DDL, RLS ejecutable y pruebas.


## 12. Excepción técnica acotada para el constraint trigger de recepciones/devoluciones

La regla general sigue siendo preferir funciones `SECURITY INVOKER` y evitar funciones privilegiadas. Se documenta una excepción específica, no extensible automáticamente a otras funciones: el validador diferido de la cadena de recepciones/devoluciones podrá usar `SECURITY DEFINER` de solo lectura para verificar historia de todas las sucursales del tenant, sin ampliar la lectura del rol runtime.

La excepción requiere un propietario técnico `NOLOGIN`, no superusuario, sin `BYPASSRLS`, no propietario de tablas protegidas, sin membresía heredable desde runtime y con solo `SELECT` sobre las siete tablas del algoritmo. RLS permanece habilitado y forzado; una política SELECT dirigida a ese rol permite únicamente el tenant confiable de la transacción y todas sus sucursales. El rol runtime conserva su filtro de sucursal.

La función queda cerrada con `search_path` seguro, referencias schema-qualified, sin SQL dinámico ni parámetros de tenant, sin DML ni efectos secundarios, sin ejecución como API/RPC y con ACL restringida. El contexto de tenant se establece localmente por la API autenticada; se rechazan contexto ausente o discrepante. La política debe probarse considerando la combinación OR de políticas permisivas y AND de restrictivas.

Esta excepción solo se confirma tras pruebas PostgreSQL reales de aislamiento tenant, lectura transversal interna, denegación de DML, invocación, contexto y search_path. No crea roles ni políticas ahora. Ver [contrato específico de seguridad](CONTRATO_SEGURIDAD_FUNCION_TRIGGER_INTEGRIDAD_RECEPCIONES_DEVOLUCIONES_2026-12-18.md).

## 13. Límite del contexto GUC y pruebas reproducibles

La regla de contexto local por transacción evita que tenant/actor/sucursal sobrevivan a la devolución de una conexión al pool. No obstante, una GUC personalizada es modificable por cualquier rol que pueda emitir SQL arbitrario; no es una credencial autenticada. El aislamiento basado en GUC presupone que únicamente la API autenticada controla la conexión SQL, establece el contexto después de autorizar y no expone SQL al cliente ni permite inyección SQL.

El harness `tests/postgresql/rls_integrity_harness/` incluye una prueba positiva de alcance, una prueba de rechazo diferido entre sucursales y una demostración deliberada de suplantación de GUC. Esta última debe interpretarse como advertencia del límite de confianza, no como éxito de aislamiento. Si se requiere resistencia a runtime comprometido o SQL arbitrario, el diseño GUC no es suficiente: resolver contexto firmado/validado criptográficamente o roles/credenciales por tenant antes del DDL.

Los scripts no fueron ejecutados y la fixture no representa el esquema físico completo. No se declara seguridad implementada.


## 10. Límite de confianza del contexto PostgreSQL

La especificación anterior describe GUC transaccionales, pero no debe interpretarse como autenticación criptográfica. SET LOCAL limpia el contexto al cerrar la transacción; no impide que SQL arbitrario bajo el mismo rol runtime cambie una GUC personalizada. La decisión de resistencia a SQL arbitrario está adoptada y la GUC simple queda descartada como única barrera.

La candidata inicial de prototipo es B1 (HMAC-SHA-256 con `pgcrypto`), vinculada a la conexión y transacción vigentes, con clave inaccesible al rol runtime y función verificadora mínima. B1 no está aprobada como implementación. Se comparará con B2 si hay una extensión asimétrica aceptable y con C. Ver `DECISION_ARQUITECTURA_CONTEXTO_RLS_AUTENTICADO.md` y `PLAN_PROTOTIPO_CONTEXTO_RLS_FIRMADO_VS_ROLES_TENANT.md`. M06 continúa bloqueado.


## 11. Decisión adoptada: contexto RLS resistente a SQL arbitrario

Se adopta como requisito que el aislamiento PostgreSQL resista SQL arbitrario/inyección bajo la credencial común de runtime, siempre que el proceso/host API no esté comprometido. La GUC simple no puede ser la única barrera. Se prototipará primero contexto firmado validado por PostgreSQL y se comparará con roles/credenciales por tenant. La clave no puede quedar legible ni utilizable por SQL runtime ordinario; la verificación debe ser fail-closed y con ACL/privilegios mínimos. La decisión no define todavía algoritmo, biblioteca, custodia/rotación de claves ni proveedor, y no equivale a implementación aprobada. M06 permanece bloqueado hasta superar pruebas reales.


## 12. Candidata técnica B1 y límites criptográficos

La primera candidata concreta es HMAC-SHA-256 mediante `pgcrypto.hmac`, sujeto a disponibilidad en el proveedor y a revisión. La clave compartida se mantiene en la API y en un almacén privado de DB; el rol runtime no puede leerla. Solo una función verificadora de privilegio mínimo puede acceder a ella y devuelve claims tipados, nunca el secreto ni una firma.

La API vincula el payload a `pg_backend_pid()` y al identificador de transacción obtenido dentro de la misma transacción. El verificador compara esos claims con los valores actuales de PostgreSQL para rechazar replay en otra conexión o transacción. El TTL, formato exacto, rotación, parser y compatibilidad de versión se definirán y probarán antes de implementar.

`pgcrypto` ofrece HMAC, pero su implementación PGP no soporta firma digital asimétrica. No se afirmará que valida JWT/JWS asimétrico. Una extensión externa solo se considerará tras revisar mantenimiento, código, compatibilidad, disponibilidad del proveedor y privilegios. No se adopta `pgsodium` como dependencia por defecto, dado que Supabase desaconseja nuevos usos y prevé deprecarla.

La alternativa B1 confía en la administración/host de PostgreSQL respecto de la copia de la clave y exige una comparación MAC constant-time mantenida y soportada. Si cualquiera de esos supuestos no se cumple, deberá descartarse B1 y evaluar B2 asimétrica o C. No se selecciona todavía proveedor ni custodia definitiva. Ver el plan de prototipo y el contrato del verificador para flujo, amenazas y pruebas. 
