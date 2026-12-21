# Matriz de políticas RLS — NaturalGestion

**Estado:** especificación de seguridad previa al DDL. No hay políticas PostgreSQL implementadas ni pruebas ejecutadas en una base real.

## 1. Objetivo y límites

Esta matriz traduce el modelo multiempresa y multisucursal a criterios de aislamiento de filas. Su objetivo primario es impedir que una identidad autenticada acceda a filas de otro comercio, incluso ante errores de filtros en la API.

RLS no reemplaza:
- autenticación de la identidad;
- validación de membresía activa y titularidad;
- autorización por permiso/acción;
- alcance de sucursal;
- estado de suscripción y reglas de negocio;
- validación transaccional, idempotencia y concurrencia.

La API debe aplicar todos esos controles antes de ejecutar operaciones. La matriz usa los ámbitos ya definidos en `MATRIZ_ENTIDADES_POSTGRESQL.md`; los nombres son entidades propuestas, no certifican que existan tablas físicas.

## 2. Clases de ámbito

| Código | Ámbito | Regla de aislamiento |
|---|---|---|
| G | Global/plataforma | No tiene `business_id`. Acceso únicamente a datos globales estrictamente necesarios. |
| T | Comercio | Toda fila contiene `business_id` obligatorio y queda limitada al tenant activo autorizado. |
| B | Sucursal | Contiene `business_id` y `branch_id`; RLS asegura tenant y la API valida además alcance de sucursal. |
| H | Histórico/ledger | Es T o B según el origen; lectura acotada y escritura de anexado controlada. Sin edición/borrado ordinarios. |
| X | Integración/operación técnica | Conserva tenant, actor/dispositivo y correlación; acceso restringido por propósito y servicio. |

Una entidad marcada T/B debe resolver explícitamente en el diccionario físico si cada fila puede ser común al comercio o si requiere sucursal. No se admite inferir el ámbito a partir de datos del cliente.

## 3. Contexto confiable de ejecución

1. La API autentica la identidad y resuelve la membresía, comercio, permisos y alcance desde información autoritativa del servidor.
2. El cliente no puede elegir libremente el tenant, la membresía, el usuario efectivo, el rol ni el alcance.
3. Cada operación de base de datos se ejecuta dentro de una transacción. La API establece un sobre autenticado en una variable local (`SET LOCAL` o mecanismo equivalente); la GUC transporta datos, pero no autentica su contenido.
4. Antes de que las policies confíen en el contexto, una función verificadora dentro de PostgreSQL valida el MAC/firma y deriva tenant, actor y sucursal exclusivamente del sobre autenticado. No se admiten claims independientes no firmados.
5. El contexto autenticado contiene como mínimo identidad/principal y comercio autorizado. Cuando la operación dependa de sucursal, contiene el conjunto de sucursales autorizado o la sucursal validada.
6. La función verificadora rechaza token ausente, mal formado, expirado, revocado, con audiencia/versión incorrecta o no vinculado a la conexión/transacción actual. NULL, error o campo ausente nunca se convierten en acceso irrestricto.
7. El pool debe iniciar cada transacción con contexto limpio. Al confirmar o revertir, no puede quedar contexto de tenant, usuario o sucursal disponible para la siguiente solicitud.
8. La cuenta de runtime no será superusuario, propietaria de tablas protegidas ni tendrá `BYPASSRLS`. Las migraciones utilizarán una identidad separada, fuera del runtime.
9. El contexto autenticado no sustituye la autorización de negocio: la API debe verificar membresía activa y permisos antes de emitirlo. No se expondrá al cliente una conexión SQL.
10. Las políticas se habilitarán y forzarán en todas las tablas tenant-scoped, incluidas tablas auxiliares, historiales, tablas de integración y auditoría.
11. Las funciones `SECURITY DEFINER` se evitarán. Si una necesidad demostrada obliga a utilizarlas, deberán tener propietario controlado, `search_path` fijo, privilegios mínimos, validación explícita de tenant y pruebas de escape de contexto.

## 4. Matriz de entidades y políticas

La siguiente matriz establece el comportamiento esperado. La política concreta debe expresarse con políticas separadas para SELECT, INSERT, UPDATE y DELETE; no se debe asumir que permitir lectura habilita escritura.

| Entidades del modelo | Ámbito | SELECT | INSERT | UPDATE | DELETE |
|---|---|---|---|---|---|
| `businesses` | T raíz | Solo comercio del contexto y membresía vigente | Alta mediante flujo de onboarding autorizado | Solo administración autorizada; cambios de titularidad por flujo específico | No borrar físicamente un comercio con historial; baja lógica/ciclo de vida |
| `branches` | B | Solo sucursales del tenant; API limita las visibles por membresía | Solo administración con permiso | Solo administración; no cambiar tenant ni identidad de fila | No borrar si hay operaciones; desactivar |
| `users` | G | El usuario consulta su identidad; datos mínimos de otros usuarios solo por flujos autorizados | Alta/actualización mediante proveedor de identidad o flujo controlado | No permitir que una membresía edite identidad global de otra persona | No borrar desde operación comercial |
| `business_memberships` | T | Usuario puede consultar su propia membresía; administradores autorizados pueden consultar las del tenant | Invitación/aceptación validada por servidor | Cambios de estado/rol bajo permisos; proteger titular y último administrador | No borrado físico; revocación conservando historial |
| `roles`, `role_permissions`, `membership_roles` | T | Solo dentro del tenant; lectura según permiso de administración | Administración autorizada | Administración autorizada; no elevar privilegios por autoasignación | Retirar asignaciones/roles sin destruir trazabilidad necesaria |
| `permissions` | G | Catálogo global de solo lectura para runtime | Solo migración/plataforma | Solo migración/plataforma | Solo migración/plataforma |
| `membership_branch_scopes`, `membership_branches` | T/B | Según membresía propia o permiso de administración | Administración autorizada; sucursales del mismo tenant | Administración autorizada | Solo modificar alcance mediante operación autorizada y auditada |
| `business_settings`, `branch_settings` | T/B | Tenant; sucursal según alcance | Permiso de configuración | Permiso de configuración; no permitir alterar tenant/branch | Solo parámetros eliminables expresamente; preferir desactivar/versionar |
| Catálogo: `categories`, `products`, `product_presentations`, `unit_conversions` | T | Tenant | Permiso de catálogo | Permiso de catálogo; claves de tenant inmutables | Baja lógica; no borrar si existen referencias |
| `units_of_measure` | T | Catálogo global o tenant según variante física | Catálogo global por migración; variante tenant por permiso | Según propietario del catálogo | No borrar si está referenciado |
| `product_branch_settings`, `product_branch_cost_state` | B | Tenant y alcance de sucursal | API valida sucursal y permiso operativo | API valida sucursal y permiso; proyecciones solo por operación controlada | No borrar historia; desactivar configuración |
| `costing_policies`, `price_lists`, `product_prices` | T/B | Tenant; precios excepcionales visibles solo en alcance autorizado | Permiso de configuración comercial | Permiso específico y vigencia; conservar snapshots | No borrar versiones aplicadas; cerrar vigencia |
| `costing_policy_history`, `product_cost_events`, `price_history` | H/T/B | Tenant y sucursal según origen | Solo proceso de negocio autorizado | Prohibido para runtime ordinario | Prohibido para runtime ordinario |
| `inventory_balances` | B | Tenant y sucursal autorizada | Solo procedimientos transaccionales de inventario | Solo procedimientos transaccionales; no edición manual directa | Prohibido |
| `inventory_movements`, reservas y eventos de reservas | H/B | Tenant y sucursal autorizada | Solo flujo de inventario/pedido autorizado | Eventos históricos inmutables; estado proyectado solo mediante flujo | Prohibido en históricos |
| Transferencias, despachos, recepciones, diferencias, eventos de resolución y cargos | B/H | Tenant; API valida origen/destino y alcance de ambas sucursales | Flujo autorizado; despachos sobre origen, recepciones sobre destino y resolución según ambos alcances | Cabeceras mutables solo en estados previos; detecciones y `stock_transfer_discrepancy_events` append-only | Prohibido para movimientos y eventos confirmados |
| `suppliers`, `clients` | T | Ficha compartida dentro del tenant; permisos de datos sensibles | Permiso de agenda | Permiso de agenda; registrar cambios sensibles | Baja lógica; no borrar si hay historia |
| Compras, renglones, recepciones y devoluciones a proveedor | B/H | Tenant y sucursal autorizada | Flujo de compras/recepción | Solo estados y correcciones autorizados | No borrar documentos confirmados ni recepciones |
| Ventas, renglones, devoluciones y entregas convertidas en venta | B/H | Tenant y sucursal autorizada; consolidado requiere alcance completo | Flujo de venta validado por API | Solo transiciones permitidas; conservar snapshots | Prohibido para ventas confirmadas; anulación compensatoria |
| `receivables`, `payables` | T/B | Tenant; alcance por sucursal de origen y permiso financiero | Derivado de documento confirmado | No editar saldo derivado; cambios mediante aplicaciones | Prohibido si existe historia |
| Pagos/cobros, componentes y aplicaciones | B/H/T | Tenant; sucursal receptora/origen según entidad | Flujo financiero autorizado e idempotente | Aplicaciones solo por procedimiento transaccional y compensación | Prohibido para operaciones confirmadas |
| `customer_credit_ledger`, `supplier_credit_ledger` | H/T | Tenant y permiso financiero | Solo anexado por operación autorizada | Prohibido | Prohibido |
| Gastos, pagos y distribuciones | T/B/H | Tenant; sucursal o consolidado según permiso | Flujo financiero autorizado | Cambios auditados antes de confirmar; historia por anexado | No borrar movimientos confirmados |
| Cajas, sesiones, movimientos, arqueos y transferencias internas | B/H | Tenant y sucursal autorizada | Flujo de caja; sesión y sucursal validadas | Solo transición autorizada; movimientos confirmados inmutables | Prohibido para movimientos confirmados |
| Medios de pago y cuentas de fondos | T/B | Tenant; sucursal para habilitación | Administración financiera | Administración financiera | Desactivar si tiene referencias |
| Liquidaciones, ítems y ajustes | T/B/H | Tenant y alcance financiero | Proceso de conciliación autorizado | Ajustes mediante evento separado; no reescribir liquidación cerrada | Prohibido tras confirmar |
| Club: programa, membresías, recompensas y promociones | T | Tenant; datos compartidos entre sucursales | Permiso de configuración/gestión Club | Permiso específico | Desactivar/versionar; no borrar si referenciado |
| Lotes, ledger, consumos y canjes Club | H/T/B | Tenant; sucursal de origen cuando corresponda | Solo flujo transaccional de puntos/canje | Ledger y consumos confirmados inmutables | Prohibido |
| Catálogo público y medios asociados | T | Tenant; datos públicos solo mediante proyección pública deliberada | Administración del catálogo | Administración; medios mediante storage privado | Despublicar; borrar objeto solo según retención y referencias |
| Pedidos web, eventos, propuestas, entregas y cargos | T/B/H | Tenant; sucursal de cumplimiento y permisos | API valida pedido, comercio y sucursal | Solo transiciones explícitas; eventos históricos append-only | No borrar pedidos aceptados ni entregas confirmadas |
| Recetas, combos y sus componentes | T | Tenant | Permiso de catálogo/producción | Versionar cambios para no reescribir historia | Desactivar; no borrar si hay operaciones |
| Órdenes, consumos y salidas de producción | B/H | Tenant y sucursal autorizada | Flujo de producción atómico | Solo transiciones permitidas | Prohibido para producción confirmada |
| `subscription_plans` | G plataforma | Campos publicables mínimos | Solo plataforma/migración | Solo plataforma/migración con nueva versión | Solo plataforma/migración |
| Suscripciones y períodos SaaS | G/H plataforma asociada a tenant | Servicio/proyección: solo datos del propio comercio y permiso contractual | Solo servicio de plataforma | Solo servicio de plataforma; eventos de transición append-only | No borrar historial contractual ni documentos sujetos a conservación |
| Facturas, pagos y aplicaciones SaaS | G/H plataforma | Propio comercio mediante API y permiso de facturación | Servicio de pagos/conciliación; webhook verificado e idempotente | Compensaciones/ajustes controlados; no editar pagos confirmados | Según retención legal/contable de plataforma |
| Avisos y grants SaaS | G/X plataforma | Estado propio por API; grants no consultables como tabla | Servicio confiable | Revocación/actualización solo servicio | Retención técnica/contractual; sin secretos |
| Grupos de notificación | T/H | Tenant y permiso de administración de grupos | API autorizada; FK tenant-safe | Cambios auditados; revocación de membresía | Conservar historial de asignación |
| Grupos de notificación | T/H | Tenant y permiso específico de administración; grupos no conceden permisos | API autorizada; FK compuestas a grupo y membresías del mismo tenant | Alta/revocación auditada; conservar historial | Conservar asignaciones históricas referenciadas |
| Entregas de notificaciones | X/T | Destinatario y tenant autorizados | Servicio confiable con tenant/origen validado; avisos SaaS se materializan en el tenant destinatario | Worker idempotente actualiza resultado por canal | No borrar evidencia de entregas relevantes |
| Importaciones y filas de importación | X/T | Tenant y usuario autorizado; payloads minimizados | API/worker asociado al tenant y usuario iniciador | Estado de proceso por worker autorizado; conservar resultados | Purga solo al vencer retención y sin referencias legales/auditables |
| `stored_files`, medios y adjuntos | T | Metadatos tenant; objeto solo con autorización y vínculo vigente | API valida tenant, tipo, tamaño, propietario y entidad asociada | Metadatos/versiones por flujo autorizado | Eliminar objeto solo tras política de retención y verificación de referencias |
| Informes, ejecuciones y exportaciones | X/T | Tenant; API aplica permiso y alcance exacto de sucursales | Generador de informes con contexto del solicitante | Estado de proceso por worker; parámetros/resultados históricos no se reescriben | Artefactos temporales al vencer retención; auditoría de generación permanece |
| Notificaciones, preferencias y entregas | X/T | Tenant y destinatario autorizado; preferencias propias salvo administración | Servicio de notificaciones con tenant y destinatarios validados | Estado de entrega/reintentos por worker; preferencias por usuario | No borrar eventos relevantes; purga según retención sin perder auditoría |
| Dispositivos, cursores, operaciones y conflictos de sincronización | X/T | Tenant, usuario y dispositivo vinculados; sucursal autorizada | API valida dispositivo activo, usuario, tenant, secuencia e idempotencia | Worker/API controla estados y resolución; no aceptar payload como autoridad | Revocar dispositivo; conservar evidencia de conflictos según retención |
| `audit_events` | H/T + G/H plataforma | Eventos tenant: permiso de auditoría y alcance; eventos plataforma: roles de auditoría/seguridad de plataforma separados | Servicio confiable correspondiente a cada ámbito | Prohibido | Prohibido; conservación indefinida según decisión vigente y obligaciones legales |
| `security_alerts` | X/T | Tenant y alcance/sucursal; permiso de consulta/atención | Servicio de detección o API autorizada | Transiciones por servicio/API con permiso; atención explícita | Conservar historial; no borrar alertas relevantes |
| `security_alert_events` | H/T | Tenant y alcance heredados de alerta | Servicio confiable de alertas | Prohibido | Prohibido; historial append-only |
| `security_alert_policies` | T | Tenant; propietario/administrador con permiso | API de administración autorizada | Nueva versión mediante flujo controlado | No borrar versiones referenciadas |
| `security_alert_policy_versions`, etapas y asignaciones | H/T | Tenant; administración restringida | Servicio/API publica versión inmutable | Prohibido tras publicación | Conservar versiones aplicadas a alertas/ejecuciones |
| `security_alert_escalation_runs` y destinatarios | H/T | Tenant y propósito de worker/usuario autorizado | Worker con contexto confiable y política validada | Prohibido para usuarios; nuevas ejecuciones idempotentes | Conservar evidencia de ejecuciones y entregas |
| `security_alert_configuration_incidents` | X/T | Solo propietario/administradores autorizados | Worker de evaluación idempotente | Resolución controlada y auditada | Conservar historial de apertura/resolución |
| `security_alert_preventions` y eventos | X/T + H/T | Tenant; administradores responsables y alcance | Worker de evaluación; API autorizada para configuración | Resolución/reapertura por worker idempotente | Conservar episodios y trazabilidad |
| Backups y restauraciones | Operación privilegiada separada | Nunca disponibles a runtime comercial; acceso infra excepcional y auditado | Servicio de respaldo/restauración separado | Procedimiento privilegiado, doble control según política operativa | No exponer borrado desde API comercial; retención definida |

## 5. Reglas transversales de política

### 5.1 SELECT

- Toda consulta tenant-scoped debe exigir coincidencia exacta entre `business_id` de la fila y tenant del contexto confiable.
- Una fila B debe además pertenecer a una sucursal del mismo tenant. La API debe comprobar que el actor tiene alcance sobre esa sucursal.
- Para consultas consolidadas, la API calcula el conjunto permitido de sucursales y lo aplica explícitamente; no basta con que el usuario pertenezca al tenant.
- Una tabla global no debe recibir un filtro ficticio por tenant. Su lectura se limita a los campos y filas necesarios para el propósito global.
- Las búsquedas por UUID, código, barcode o identificador externo no pueden omitir las mismas reglas.

### 5.2 INSERT

- `WITH CHECK` debe exigir que el tenant insertado coincida con el contexto autorizado.
- En tablas B, comprobar que `branch_id` pertenece al mismo `business_id`; reforzar con FK compuesta `(business_id, branch_id)`.
- La API asigna tenant, actor y sucursal desde contexto validado. No acepta estos valores como autoridad desde el cuerpo enviado por el cliente.
- La inserción de filas históricas se limita a servicios/operaciones que producen el evento correspondiente.
- Las relaciones entre filas deben usar FK compuestas que incluyan tenant; una FK simple por UUID no evita referencias cruzadas.

### 5.3 UPDATE

- `USING` limita la fila existente al tenant/contexto autorizado.
- `WITH CHECK` vuelve a validar la fila resultante. No se permite cambiar `business_id`, ni mover una fila a otra sucursal por un UPDATE ordinario.
- Cambios de sucursal, cuando el modelo los permita, se implementan como operación de negocio explícita, autorizada y auditada; no como modificación genérica de FK.
- Los estados derivados y proyecciones se actualizan solo mediante flujos transaccionales controlados.
- Para entidades append-only, no se concede UPDATE al rol de runtime comercial.

### 5.4 DELETE

- Denegar DELETE por defecto en tablas tenant-scoped.
- Ledgers, documentos confirmados, movimientos, recepciones, aplicaciones, canjes y auditoría no admiten borrado ordinario.
- Correcciones financieras/operativas se representan mediante reversión o movimiento compensatorio enlazado al original.
- La baja lógica no debe borrar ni hacer invisibles los registros históricos necesarios para auditoría.
- La eliminación física excepcional se limita a datos temporales o personales sujetos a política aprobada, retención y obligaciones legales; debe ejecutarse por proceso separado y auditado.

## 6. Tablas globales y datos compartidos

- `users`, `permissions`, `subscription_plans` y catálogos globales no llevan `business_id` si su alcance es realmente global. Los registros de plano de control SaaS pueden llevar `business_id` como referencia contractual, pero no se convierten por ello en tablas tenant-owned ni admiten acceso directo del cliente.
- La identidad global no otorga acceso a ningún comercio: cada acceso comercial requiere membresía independiente y vigente.
- `units_of_measure` debe resolverse físicamente como catálogo global inmutable o catálogo propio del tenant; no mezclar ambos alcances en una misma política ambigua.
- Las membresías son tenant-scoped aunque apunten a una identidad global.
- Los clientes, proveedores, productos y reglas comunes son compartidos entre sucursales dentro de un comercio, no entre comercios.
- El alcance compartido entre sucursales no autoriza automáticamente a todo usuario a consultar/operar en todas ellas.

## 7. Archivos, informes, vistas y notificaciones

### Archivos y almacenamiento de objetos

- El registro de metadatos incluye tenant propietario y, cuando aplique, sucursal y entidad propietaria.
- El object key debe estar namespaced por tenant, pero la ruta no es una autorización: validar siempre el registro y los permisos.
- Los contenedores/buckets serán privados. Las URLs firmadas serán de vida breve y se emitirán después de validar membresía, permisos, alcance y relación del objeto.
- No permitir que el cliente indique una ruta arbitraria o reutilice una URL firmada para otro objeto.
- La eliminación de objetos debe comprobar referencias, retención, auditoría y consistencia con la base de datos.

### Informes, vistas y exportaciones

- Las vistas normales deben preservar el contexto del usuario invocante y no ejecutar con privilegios que evadan RLS.
- La API aplica permisos y sucursales permitidas antes de agregar datos; un informe consolidado no significa acceso irrestricto a todas las sucursales.
- Las vistas materializadas no deben contener datos mezclados de tenants accesibles sin segmentación segura. Preferir materialización por tenant o agregados segregados; el refresco corre con rol técnico controlado.
- Cada ejecución/exportación conserva tenant, actor/membresía, versión de informe, período, filtros normalizados, corte server-side, sucursales incluidas, formato y correlación.
- `report_runs`, `report_exports` y `account_statement_exports` deben tener FK tenant-safe. La API aplica permiso por informe, permiso consolidado, columnas sensibles y alcance exacto antes de agregar datos.
- Los workers recuperan tenant y actor desde un trabajo confiable; no aceptan identificadores o sucursales del payload como autoridad y no omiten RLS.
- La descarga vuelve a validar membresía, permisos y alcance vigentes; el UUID o URL no es autorización. Los objetos son privados y los enlaces temporales, si existen, son breves y revocables.
- La auditoría de consulta, generación y descarga registra parámetros y alcance sin duplicar innecesariamente datos sensibles ni secretos.
- No se permiten SQL arbitrario, vistas materializadas cross-tenant ni resultados paginados con cortes incompatibles.

### Notificaciones y procesos automáticos

- Cada notificación conserva tenant y destinatarios autorizados; las preferencias de usuario no permiten leer las de otros usuarios salvo permiso administrativo.
- Los workers procesan un tenant por contexto transaccional explícito. No reutilizan contexto entre trabajos.
- Los reintentos son idempotentes y no cambian tenant/destinatarios del evento original.
- La entrega externa no debe incluir información sensible innecesaria. El proveedor recibe únicamente los datos requeridos para el envío.

## 8. Procesos privilegiados, backups y soporte

- Runtime API, workers, informes, notificaciones y sincronización no pueden omitir RLS.
- Los workers deben recibir un identificador de trabajo validado, recuperar el tenant desde un registro confiable y establecer contexto local antes de consultar/modificar datos.
- No crear un rol técnico compartido con acceso irrestricto a todos los tenants para tareas rutinarias.
- Las migraciones usan una credencial separada y no disponible en producción de runtime.
- Backups y restauraciones son operaciones de infraestructura separadas. El runtime comercial no puede leer copias, restaurar tenants ni ejecutar SQL privilegiado.
- La restauración selectiva por tenant requiere autorización, aislamiento, validación de consistencia, registro de punto temporal y auditoría. Debe preservar los demás comercios.
- Soporte no obtiene acceso comercial permanente por pertenecer al operador SaaS. Cualquier acceso excepcional debe tener motivo, alcance, vencimiento, autorización y auditoría.

## 9. Pruebas de seguridad obligatorias

Las pruebas deben ejecutarse con el mismo rol de runtime que usará la API, sin privilegios de propietario ni bypass. Deben cubrir como mínimo:

1. Dos comercios A y B con datos equivalentes: una sesión de A no lee filas de B, aunque conozca UUID, SKU, código o identificador.
2. INSERT con `business_id` de B desde contexto A es rechazado por `WITH CHECK`.
3. UPDATE de fila A intentando cambiar su tenant a B o su sucursal a una sucursal ajena es rechazado.
4. DELETE de movimientos, ledger, documentos confirmados y auditoría es rechazado.
5. Usuario con acceso solo a sucursal A no puede leer, insertar ni modificar operaciones de sucursal B, incluso dentro del mismo tenant.
6. Un informe consolidado incluye exactamente las sucursales autorizadas y no otras.
7. Una membresía revocada o suspendida no conserva acceso por sesión, caché o contexto anterior.
8. Cambio de usuario/tenant en una conexión reutilizada no hereda contexto de la transacción anterior.
9. Contexto ausente, vacío, alterado o mal formado falla cerrado; nunca habilita acceso global.
10. Tablas auxiliares, hijos, historial, tablas de importación, sincronización, archivos y notificaciones no filtran datos por consultas directas.
11. Una FK compuesta rechaza asociar una fila de otro tenant, aunque el UUID referenciado exista.
12. Funciones, triggers y `SECURITY DEFINER` no permiten saltar políticas ni reutilizar contexto ajeno.
13. Jobs concurrentes de tenants distintos no mezclan contexto, resultados, cachés ni claves de idempotencia.
14. URLs firmadas y rutas de almacenamiento no permiten descargar objetos de otro tenant ni de otra entidad no autorizada.
15. Vistas, materializaciones, exportaciones y reportes respetan tenant, sucursales y permisos en generación y descarga.
16. Suscripciones suspendidas/canceladas no habilitan escrituras comerciales por acceso directo a tabla o endpoint alternativo.
17. Los eventos de auditoría no se modifican ni eliminan mediante runtime; los intentos denegados relevantes quedan trazados.
18. Restaurar un tenant no modifica filas, archivos ni permisos de otros comercios.

Cada prueba debe registrar rol utilizado, contexto, operación, resultado esperado/real y evidencia. Deben existir pruebas positivas para evitar que el aislamiento bloquee operaciones legítimas.

## 10. Decisiones que deben cerrarse en el diccionario físico

Antes de escribir DDL se debe completar, para cada tabla real:
- ámbito exacto G/T/B/H/X y presencia obligatoria de `business_id` y `branch_id`;
- política concreta por operación SELECT/INSERT/UPDATE/DELETE;
- rol PostgreSQL que la ejecuta y si requiere procedimiento controlado;
- relación padre y FK compuesta tenant-safe;
- clasificación append-only, mutable, proyección o temporal;
- tratamiento de filas globales y datos personales;
- alcance de sucursal en lectura y escritura;
- retención, baja lógica y eliminación excepcional;
- cobertura de tests RLS y de autorización de API.

También quedan pendientes el proveedor de identidad, la implementación del backend/pool, la estrategia de storage, la infraestructura de backups y el diseño físico definitivo.

## 11. Criterio de aceptación

La especificación se considerará lista para pasar a DDL cuando todas las entidades del diccionario físico tengan ámbito, políticas por operación, rol de ejecución, integridad referencial y pruebas asignadas. La seguridad solo podrá considerarse implementada después de crear las políticas/migraciones, configurar los roles reales y ejecutar satisfactoriamente las pruebas con el rol de runtime.

## 12. Documentos relacionados

- [Modelo de datos inicial](MODELO_DE_DATOS.md)
- [Matriz maestra de entidades PostgreSQL](MATRIZ_ENTIDADES_POSTGRESQL.md)
- [Seguridad de autenticación, sesiones y aislamiento RLS](SEGURIDAD_AUTENTICACION_SESIONES_RLS.md)
- [Identidad, titularidad y recuperación](IDENTIDAD_TITULARIDAD_Y_RECUPERACION.md)
- [Matriz de roles y permisos](MATRIZ_ROLES_PERMISOS.md)
- [Roadmap](ROADMAP.md)


## 13. Suscripciones SaaS, facturación y continuidad

- El catálogo global de planes se administra exclusivamente por servicio/rol de plataforma; el tenant solo recibe los campos publicables necesarios.
- El estado contractual autoritativo reside en plano de control de plataforma. La proyección visible al tenant se filtra por su `business_id` y permiso de consulta; nunca admite UPDATE directo desde el tenant.
- Facturas, pagos y aplicaciones SaaS pertenecen a plataforma, con referencia contractual al tenant. SELECT se limita al propio comercio y permiso específico de facturación; escrituras solo por servicios de pago/conciliación. No se mezclan con tablas financieras tenant.
- Eventos de suscripción son append-only. Los cambios se producen por servicios autorizados y se conservan estado anterior/nuevo, actor/servicio, hora server-side e idempotencia.
- Avisos y entregas son entidades técnicas; envío/entrega no constituye pago, cancelación ni reactivación.
- La entidad `subscription_access_grants` registra grants offline y se emite/revoca solo por servicio confiable, vinculada a tenant/dispositivo, con vigencia máxima de 72 horas desde la última confirmación server-side. El cliente no puede extenderlos ni cambiar el estado contractual.
- `subscription_retention_jobs` y `subscription_retention_events` quedan fuera del runtime comercial ordinario; los eventos son append-only y toda exportación, bloqueo, anonimización o baja se audita.
- Cada escritura, worker, sincronización y exportación valida server-side el estado de suscripción. Tras siete días corridos de gracia por impago, se bloquean nuevas escrituras; lectura/exportación permanecen según permisos. La cancelación mantiene operación hasta el fin del período abonado y luego solo lectura/exportación durante 90 días.
- Retención, eliminación, backups y restauraciones quedan fuera del runtime comercial ordinario. Los procesos privilegiados se aíslan, autorizan y auditan; restaurar un tenant no puede modificar otros ni reactivar una suscripción o permisos revocados.
- El soporte a datos comerciales requiere concesión just-in-time temporal y auditada; la administración de facturación SaaS no concede acceso a datos de negocio.

Casos mínimos de prueba: aislamiento de facturas/pagos entre tenants; rechazo de escrituras en suspensión/cancelación por API directa; grants expirados y reloj manipulado; idempotencia de webhooks; exportación con alcance correcto; restauración tenant-level sin alterar otros; y reconciliación del estado contractual tras restaurar. Especificación relacionada: [DICCIONARIO_FISICO_SUSCRIPCIONES_FACTURACION_SAAS_CONTINUIDAD.md](DICCIONARIO_FISICO_SUSCRIPCIONES_FACTURACION_SAAS_CONTINUIDAD.md). No son políticas SQL ejecutables.


## 14. Cierre RLS para identidad, titularidad y recuperación

La revisión [REVISION_FISICA_RELACIONAL_IDENTIDAD_TENANCY_GOBIERNO.md](REVISION_FISICA_RELACIONAL_IDENTIDAD_TENANCY_GOBIERNO.md) precisa las reglas que deben convertirse en políticas y pruebas:

- users, permissions, auth_sessions y registered_devices son globales; no reciben business_id ficticio ni políticas tenant genéricas. El usuario consulta su propia identidad, sesiones y dispositivos; los servicios de seguridad revocan según privilegio separado.
- business_memberships, roles, asignaciones, alcances, invitaciones y registros de dispositivos por comercio se filtran por tenant exacto y autorización vigente. La API valida permiso y sucursal además de RLS.
- business_ownership_periods y ownership_transfer_requests son tenant-scoped; escritura solo por servicio transaccional de dominio. No se concede titularidad mediante rol ordinario.
- business_recovery_cases y auxiliares son G/X de plataforma: no son accesibles a roles comerciales ni por RLS tenant. Acceso solo a servicio/revisores asignados y cada lectura se audita.
- Las FK compuestas deben impedir que actor, membresía, usuario, dispositivo o sucursal pertenezcan a titulares distintos.
- Reingreso de membresía es transición explícita auditada; no se restauran roles/alcances revocados.

No hay políticas SQL ejecutables ni pruebas PostgreSQL implementadas.


## 14. Cierre RLS y control transaccional de suscripciones

La revisión [REVISION_FISICA_RELACIONAL_SUSCRIPCIONES_FACTURACION_CONTINUIDAD.md](REVISION_FISICA_RELACIONAL_SUSCRIPCIONES_FACTURACION_CONTINUIDAD.md) precisa la frontera de acceso y los casos de prueba:

- `subscriptions`, `subscription_periods`, `subscription_invoices`, `subscription_payments`, `subscription_payment_applications`, `subscription_adjustments` y `subscription_events` permanecen G/H de plataforma. No reciben RLS tenant genérica ni SELECT directo del runtime comercial. La API devuelve una proyección del propio comercio y exige permiso específico.
- `subscription_plans` es catálogo G; el runtime solo recibe campos publicables. Cambios y versiones se administran desde plataforma.
- `subscription_notices`, `subscription_access_grants` y jobs de retención/backup son G/X; solo workers/servicios segregados. Las notificaciones materializadas y entregas X/T sí se filtran por RLS tenant y permisos del destinatario.
- La administración contractual no concede acceso a datos comerciales. El soporte requiere autorización temporal just-in-time, alcance y auditoría por lectura/acción.
- El plano de control conserva la verdad contractual. Restaurar un tenant no puede reactivar suscripción, permisos, membresías, dispositivos ni grants revocados.
- Suspensión y cancelación se aplican a cada endpoint, worker, sincronización y exportación; no basta con ocultar botones ni confiar en caché cliente.
- La evidencia offline no puede depender solo del reloj local, firma del grant o secuencia. Si no se demuestra que la operación precede a la suspensión efectiva, queda en revisión.
- Las pruebas deben cubrir aislamiento entre tenants, rechazo de escritura por rutas directas, duplicación de pagos/aplicaciones/webhooks, expiración de grants, retención con hold legal y restauración sin rollback del plano de control.

No se implementaron políticas SQL ni se ejecutaron pruebas PostgreSQL.

## 15. Cierre RLS para auditoría, alertas, grupos y notificaciones

La revisión [`REVISION_FISICA_RELACIONAL_AUDITORIA_SEGURIDAD_ALERTAS_NOTIFICACIONES.md`](`REVISION_FISICA_RELACIONAL_AUDITORIA_SEGURIDAD_ALERTAS_NOTIFICACIONES.md`) establece:

- `audit_events` H/T: SELECT por permiso/alcance; INSERT solo por servicio confiable; UPDATE/DELETE denegados. G/H plataforma: acceso segregado, sin tenant ficticio.
- `security_alerts` y sus historiales: tenant exacto; lectura, revisión y atención con permisos separados; eventos históricos append-only.
- Políticas, versiones, etapas y asignaciones: administración restringida; versiones publicadas inmutables; FK compuestas tenant-safe.
- Grupos/membresías: administración específica; nunca conceden permisos ni sucursales.
- Notificaciones/entregas: RLS por tenant y destinatario; preferencias propias; consulta de entrega limitada a su relación autorizada.
- Workers: tenant, actor, política y destinatarios recuperados de registros confiables; no confiar en payloads.
- Proveedores externos: sin acceso a tablas ni privilegios de base de datos.

La autorización de sucursal y permisos atómicos se valida además en API. Deben probarse SELECT/INSERT/UPDATE/DELETE con rol runtime real, sin BYPASSRLS ni propiedad. No hay políticas SQL ejecutables ni pruebas PostgreSQL implementadas.

## 16. Cierre RLS de archivos, informes y exportaciones

La revisión [REVISION_FISICA_RELACIONAL_ARCHIVOS_INFORMES_EXPORTACIONES.md](REVISION_FISICA_RELACIONAL_ARCHIVOS_INFORMES_EXPORTACIONES.md) establece controles diferenciados:

- `stored_files`: metadatos por tenant y vínculo propietario/propósito; el binario requiere autorización del servicio sobre objeto, tenant, sucursal y vigencia. No conceder acceso general a todos los adjuntos por conocer su UUID.
- `report_runs`: tenant exacto; actor solicitante o permiso administrativo específico; inserción por API; transiciones de estado por worker confiable.
- `report_exports`: tenant exacto y FK a run/archivo del mismo comercio; descarga revalida permiso de exportación, columnas sensibles, sucursales y suscripción.
- `account_statement_exports`: tenant/cliente, permiso sensible de cuenta corriente y alcance; FK compuesta al artefacto de la misma ejecución.
- Workers sin BYPASSRLS; contexto por transacción, tenant/actor recuperados desde fila confiable, claim/lease e idempotencia.
- Impresión de navegador usa los mismos permisos que exportación. URL/object key no es autorización; URL firmada tiene TTL residual explícito o se usa proxy.
- La purga valida referencias, holds y retención. Backup/restauración verifica manifiesto/hash de metadata y objetos.

RLS filtra tenant y actor; la API además valida sucursal, informe, columnas, impresión y descarga. No se han implementado políticas SQL ni pruebas PostgreSQL/storage.


## 8. Catálogo público, pedidos, reservas, entregas y producción

La revisión [REVISION_FISICA_RELACIONAL_PEDIDOS_RESERVAS_CATALOGO_ENTREGAS_PRODUCCION.md](REVISION_FISICA_RELACIONAL_PEDIDOS_RESERVAS_CATALOGO_ENTREGAS_PRODUCCION.md) establece:

- El catálogo público no recibe permisos de lectura directa sobre tablas tenant. Una API/proyección pública devuelve únicamente publicaciones explícitas, precio/disponibilidad contextualizados y datos editoriales autorizados. El acceso anónimo no consulta costos, inventario interno, clientes, archivos privados ni pedidos ajenos.
- El endpoint de recepción de pedidos valida y limita solicitudes, genera identificadores no enumerables e idempotencia y deriva el tenant desde la configuración/ruta pública confiable. El identificador del pedido no autoriza su consulta desde el panel.
- `web_orders` sin `branch_id` final conserva RLS por tenant y solo es visible a usuarios con permiso de bandeja general; NULL no significa todas las sucursales. Al asignarse, la API aplica alcance de la sucursal.
- `web_order_events`, propuestas, reservas, entregas y conversiones son mutaciones de servicio con transiciones explícitas, actor/origen tipado, idempotencia y auditoría. El cliente externo solo puede responder a la propuesta concreta mediante token/flujo limitado y vigente.
- Reservas, entregas, producción y sus hijos respetan tenant y sucursal. La API valida ambas sucursales cuando exista origen/destino; la RLS no se limita a confiar en el UUID enviado.
- `delivery_sales` valida misma sucursal y tenant entre entrega y venta; una entrega no puede convertirse dos veces.
- La producción exige permiso específico y alcance de sucursal; el worker de expiración de reservas usa tenant recuperado de una fila de trabajo confiable, claim/lease y contexto RLS local a transacción.
- Ventas offline se sincronizan contra disponibilidad neta de reservas activas. No se permite consumir una reserva de pedido desde la cola offline.

No se habilita acceso anónimo directo a tablas internas. Los predicados SQL, el servicio público, la rate limit, la gestión de abuso y las pruebas con roles anónimo/runtime siguen pendientes. Esta matriz no acredita RLS implementado.


## Políticas específicas — catálogo público, pedidos y producción

- **Catálogo público:** no existe política SELECT anónima sobre tablas tenant. La consulta pública pasa por una API/proyección allowlist que devuelve solo publicaciones activas, datos comerciales públicos y disponibilidad resumida. No acepta libremente tenant/sucursal ni omite RLS sin revisión.
- **Pedidos web:** la recepción pública se limita a crear pedidos con estado inicial permitido y clave idempotente; no puede leer pedidos ajenos, cambiar estado interno, elegir actor, forzar precio, reservar stock ni generar venta/cobro.
- **Datos de contacto:** lectura de teléfono, email, domicilio e instrucciones exige permiso sensible separado y alcance de sucursal; exportar también requiere autorización diferenciada y auditoría.
- **Reservas:** escritura de proyección solo por servicio transaccional que bloquee saldos y valide disponibilidad; eventos H append-only; ningún rol público puede leer o mutar reservas.
- **Entregas y ventas:** conversión por servicio con validación de pedido, sucursal, renglones, reservas, permisos de venta y estado SaaS. FK compuestas y RLS se prueban de manera independiente.
- **Producción:** órdenes y detalles limitados a sucursal autorizada; confirmación inserta consumos/salidas/movimientos/costos en transacción; históricos sin UPDATE/DELETE runtime.
- **Workers:** ejecución acotada a tenant/sucursal del trabajo reclamado, lease vigente e idempotencia; sin BYPASSRLS ni contexto heredado.
- **Combos:** no exponer composición interna si la publicación no lo habilita; cada versión utiliza un solo modo de stock, components o finished_product.


## Políticas RLS específicas — sincronización y dispositivos

- `business_device_registrations`: aislamiento por business_id; el usuario solo ve registros vinculados a su identidad/membresía. Operaciones de alta, cambio de sucursal y revocación pasan por API; la revocación invalida grants y credenciales asociadas.
- `device_sync_cursors`: no lectura/escritura directa desde SQL del cliente. Servicio de sincronización establece contexto de tenant/dispositivo autenticado y solo permite streams allowlist. Cursor y secuencia se validan en backend.
- `sync_operations`: el endpoint inserta bajo tenant/dispositivo resueltos desde sesión y registro confiable. Payload no puede seleccionar tenant/actor/sucursal; lectura del resultado se limita al dispositivo y permisos correspondientes. Payload/hash/clave/secuencia son inmutables.
- `sync_conflicts`: lectura por permiso y sucursal; resolución por permiso atómico, con actor y decisión auditados. Ningún usuario puede modificar diagnóstico original ni borrar conflicto.
- Los workers recuperan tenant, dispositivo, actor y alcance desde registros confiables, reclaman trabajo con lease y operan en transacciones con RLS. No BYPASSRLS ni contexto heredado.
- Las políticas RLS SQL y pruebas negativas con rol runtime siguen pendientes.


### Reversión de canjes del Club
La reversión de canje usa las entidades Club existentes y conserva tenant/sucursal. Requiere permiso específico de reversión y escritura solo mediante función transaccional autorizada; no se concede UPDATE/DELETE a canjes confirmados, eventos, ledger, lotes ni consumos. La lectura de historial respeta alcance de sucursal y permiso consolidado. El efecto compensatorio solo puede restaurar puntos al lote original vigente; los vencidos no vuelven al saldo. La recepción física de recompensas requiere autorización sobre sucursal receptora. Los predicados SQL y pruebas con roles runtime quedan pendientes.


## Catálogo canónico de permisos

Los códigos de autorización de todos los módulos se centralizan en [CATALOGO_ATOMICO_PERMISOS.md](CATALOGO_ATOMICO_PERMISOS.md). Esta matriz define predicados y perfiles de acceso; no crea códigos alternativos. Los permisos se evalúan en la API/servicio de dominio y RLS aplica aislamiento tenant/sucursal. Los permisos `platform.*` no se conceden a membresías comerciales.

## 17. Políticas RLS específicas — Club de Beneficios (cierre documental 18-12-2026)

### 17.1 Predicados de lectura

- Todas las filas Club quedan limitadas al `business_id` establecido por contexto autenticado y autorizado en la transacción. Contexto ausente, inválido o de otro tenant falla cerrado.
- Tablas T (`loyalty_programs`, `loyalty_memberships`, `loyalty_rewards`) requieren además permiso atómico de lectura/administración según la operación.
- Tablas H/T (`loyalty_program_events`, `loyalty_membership_events`, `loyalty_point_ledger`, `loyalty_point_lots`, `loyalty_lot_consumptions`) exigen permiso Club y alcance de sucursal asociado al movimiento. Un asiento sin sucursal se considera de ámbito comercio y no se expone a usuario de sucursal como si fuera de su sucursal.
- Tablas B/H (`loyalty_redemptions`, `loyalty_redemption_events`) requieren tenant, sucursal y permiso de consulta/operación. La sucursal del evento de entrega/reversión debe ser validada, además de la sucursal original del canje.
- `loyalty_point_expiration_runs` es X/T: no se expone a roles comerciales ordinarios. Worker acotado al tenant reclamado y permiso técnico específico; sin BYPASSRLS.
- Consulta consolidada exige `club.read_consolidated`; no se infiere de poder consultar saldo ni de pertenecer a cualquier sucursal del comercio.

- La ficha, saldo e historial dentro del alcance de sucursal requieren `club.read`. La consulta consolidada requiere además `club.read_consolidated` y se limita a las sucursales autorizadas.
- La exportación del historial requiere `club.history.export` además de la lectura Club aplicable, autorización de columnas/datos sensibles y alcance; imprimir o descargar un archivo no se deriva de este permiso.
- Los eventos técnicos/administrativos del Club requieren `club.audit.read`; este permiso no habilita lectura de datos comerciales subyacentes ni escritura operativa.

### 17.2 Predicados de escritura y mutabilidad

- Membresías: INSERT/UPDATE solo para transición de estado/identificador con `club.membership.manage`, tenant exacto y validación de unicidad telefónica; eventos se insertan en la misma transacción. No DELETE.
- Programa y recompensas: INSERT/UPDATE con `club.program.manage` o `club.rewards.manage`; cambios relevantes generan evento append-only. No DELETE físico.
- Ledger, lotes y consumos: ningún INSERT/UPDATE/DELETE directo del rol runtime. Solo servicio/procedimiento de dominio con permisos mínimos, transacción, tenant, membresía y sucursal comprobados. Hechos append-only.
- Canjes y eventos: el runtime no altera hechos confirmados. Comandos de creación/confirmación/entrega/cancelación se validan por `club.redeem` o `club.redeem.cancel`, sucursal, estado de membresía/programa/recompensa y stock cuando corresponda. Cada transición inserta evento; UPDATE de cabecera solo para proyección de estado controlada por servicio, nunca para reescribir historia.
- Runs de expiración: solo worker con claim/lease vigente puede cambiar cursor/heartbeat/estado. Los débitos se insertan por el mismo flujo transaccional que valida lote y vencimiento.
- Una membresía suspendida o inactiva no puede generar nuevos puntos ni canjear. Conserva saldo/historial; lectura sigue sometida a permiso y sucursal. Los vencimientos por lote continúan normalmente.

### 17.3 Pruebas negativas/positivas específicas

1. Socio/ledger/lote/evento de comercio B invisible desde contexto A aunque se conozcan UUID y teléfono.
2. Usuario de sucursal A no lee ni canjea movimientos de sucursal B; permiso consolidado habilita exactamente las sucursales autorizadas.
3. Un movimiento de ámbito comercio sin sucursal no se convierte en acceso global ni se expone por NULL.
4. INSERT directo runtime en ledger/lote/consumo/evento confirmado falla; UPDATE/DELETE de históricos falla.
5. Canje con membresía suspendida/inactiva, programa inactivo o recompensa fuera de vigencia falla sin débito ni consumo parcial.
6. Suspender membresía conserva puntos y permite lectura interna autorizada, pero bloquea acumulación y canje.
7. Reintento con misma clave/hash devuelve resultado original; misma clave con contenido distinto es conflicto.
8. Evento de reversión no supera entrega cancelable/recuperada ni consumo original; lote vencido no se reactiva.
9. Worker de expiración no opera en otro tenant ni duplica débitos tras recuperar lease.
10. Las operaciones concurrentes de canje, devolución y expiración no exceden disponibilidad ni producen doble efecto.

### 17.4 Contratos transaccionales complementarios

La especificación detallada de locks, orden global, comandos, permisos, idempotencia, rollback y pruebas está en [CONTRATO_TRANSACCIONAL_RLS_CLUB_BENEFICIOS.md](CONTRATO_TRANSACCIONAL_RLS_CLUB_BENEFICIOS.md). Se aplican estas precisiones:

- RLS filtra tenant y sucursal; no calcula saldo ni reemplaza validaciones de deuda, disponibilidad FEFO, vencimiento efectivo, límites acumulados o elegibilidad.
- La lectura de saldo compartido se entrega mediante consulta de dominio autorizada; no concede historial consolidado ni movimientos de otras sucursales.
- Los ledgers, lotes, consumos y eventos confirmados no admiten DML directo del runtime. Escrituras únicamente por flujos de dominio autorizados y atómicos.
- Las operaciones concurrentes de venta/acreditación, canje, devolución, reversión y expiración comparten orden de locks y revalidan cantidades después de bloquear.
- La clave idempotente, el asiento, sus lotes/consumos y el resultado del comando se confirman en una única transacción. Timeout post-commit se recupera con la misma clave.

Estos son predicados y casos de prueba de especificación. No existen políticas SQL, grants ni pruebas PostgreSQL implementadas todavía.


## 18. Aplicación de plantillas iniciales de permisos

La distribución de permisos ordinarios para Administrador, Encargado, Vendedor/cajero, Operador de stock y Consulta está documentada en [MATRIZ_PERMISOS_INICIALES_PLANTILLAS.md](MATRIZ_PERMISOS_INICIALES_PLANTILLAS.md). RLS debe combinar el permiso atómico exigido por la operación con tenant, sucursal, membresía vigente, estado SaaS y predicados de dominio. La pertenencia a una plantilla no reemplaza esos predicados. Los permisos especiales y de plataforma no se infieren por plantilla. La matriz es documental; los predicados SQL, grants y pruebas runtime siguen pendientes.


## 19. Flags y ámbito del catálogo de permisos

La clasificación propuesta por código está en [MATRIZ_TECNICA_CLASIFICACION_PERMISOS.md](MATRIZ_TECNICA_CLASIFICACION_PERMISOS.md). Los predicados RLS deben aplicar el ámbito `tenant`, `branch`, `self`, `contextual` o `platform` además del permiso y los predicados de dominio. `self` requiere propiedad derivada del sujeto autenticado; `contextual` resuelve el alcance del recurso sin comodines; `platform` nunca se evalúa desde una membresía tenant. Los flags documentales todavía deben conciliarse con el diccionario físico y materializarse en SQL/grants y pruebas runtime.

**Transferencias y discrepancias:** `stock_transfers` no tiene una sucursal única. Cada acción debe comprobar el alcance de `origin_branch_id` y/o `destination_branch_id`; el despacho se autoriza sobre origen, la recepción sobre destino y la conciliación de diferencias valida el alcance requerido por la fuente tipada. `stock_transfer_discrepancies` conserva el hecho de detección sin UPDATE/DELETE; `stock_transfer_discrepancy_events` es un ledger H/B append-only escrito únicamente por servicio transaccional.

## 20. Compras, proveedores, obligaciones, pagos y reversiones

La especificación física del dominio está en `DICCIONARIO_FISICO_COMPRAS_PROVEEDORES_RECEPCIONES.md`; el cotejo de cobertura está en `AUDITORIA_COBERTURA_COMPRAS_PROVEEDORES_RECEPCIONES_PAGOS_2026-12-18.md`. Para aplicar RLS y autorización de dominio se establecen estos límites:

- `suppliers`: T, agenda compartida del comercio. SELECT/INSERT/UPDATE según permiso de proveedores; la baja es lógica y no oculta historia financiera.
- `purchases`, `purchase_items`, `purchase_receipts`, `purchase_receipt_items`, diferencias, eventos de resolución, cierres y devoluciones: B/H. Cada lectura y mutación valida tenant, sucursal concreta y permiso de la acción. Una recepción alternativa requiere alcance sobre la sucursal receptora; una devolución requiere alcance sobre la sucursal que despacha.
- `payables`: conserva `origin_branch_id`; la consulta consolidada por proveedor/comercio requiere permiso financiero consolidado. La sucursal de origen no se reemplaza por la sucursal pagadora.
- `supplier_payments`, componentes y reversiones: autorización sobre la sucursal pagadora original. Una reversión no se autoriza por el permiso de pago ordinario; requiere el permiso específico de reversión y su aprobación separada cuando la política la exija.
- `payable_applications`: la aplicación entre sucursales exige simultáneamente permiso sobre la sucursal pagadora, acceso a la obligación de origen y permiso consolidado explícito. La fuente, la obligación, proveedor y moneda deben coincidir.
- `supplier_credit_ledger`: H/T, cuenta corriente consolidada por comercio/proveedor; lectura y aplicación requieren permiso financiero. No se concede UPDATE/DELETE directo al runtime.
- `acquisition_cost_allocations`: H/B; solo servicio transaccional de costos autorizado puede insertar asignaciones o reversos, con acceso a la recepción y al gasto fuente.
- Todas las entidades confirmadas/ledger son append-only. La corrección se realiza por eventos o asientos compensatorios tipados; las cabeceras operativas solo admiten cambios antes de confirmar.
- Los expedientes que requieren aprobación conservan solicitante, aprobador, fecha, versión/regla/hash/vencimiento/consumo. El ejecutor/confirmador no sustituye al aprobador. La aprobación se valida y consume atómicamente con el efecto.

RLS filtra tenant y, cuando corresponde, sucursal. La API/servicio transaccional sigue siendo responsable de comprobar saldos, acumulados, moneda, coincidencia de proveedor, idempotencia, locks y permisos consolidados. Este apartado es especificación: no existen aún políticas SQL, grants ni pruebas PostgreSQL desplegadas.


## 18. Política RLS técnica para validación diferida de integridad

Se agrega un perfil técnico excepcional y no interactivo para el constraint trigger de recepciones/devoluciones. El rol lógico `ng_integrity_validator` podrá consultar todas las sucursales **del tenant confiable de la transacción** en las siete tablas de la cadena, porque debe detectar historia que el usuario runtime no tiene permiso de leer por su alcance de sucursal.

La política especial se dirige solo a ese rol y solo para SELECT. No se amplía la política ni los grants del runtime; sus consultas directas siguen filtradas por sucursal. El rol validador será NOLOGIN, sin BYPASSRLS, no propietario de tablas y sin DML. La función SECURITY DEFINER que lo usa será de solo lectura, con search_path cerrado y sin acceso directo desde API/RPC.

La política debe verificar el contexto tenant local confiable y la igualdad de business_id con OLD/NEW. No basta añadir una política sin evaluar la composición con políticas permisivas y restrictivas existentes. RLS queda habilitado y forzado. La excepción no autoriza lectura cross-tenant ni acceso comercial consolidado.

El detalle de roles, privilegios, algoritmo, ACL y pruebas está en [contrato de seguridad de la función constraint trigger](CONTRATO_SEGURIDAD_FUNCION_TRIGGER_INTEGRIDAD_RECEPCIONES_DEVOLUCIONES_2026-12-18.md). Es una especificación documental; no existen roles, políticas SQL ni funciones implementadas.

## 19. Harness de pruebas y frontera de confianza GUC

Se incorpora `tests/postgresql/rls_integrity_harness/`, fixture sintética y aislada que prueba:
- runtime con tenant/sucursal limitados;
- visibilidad transversal del rol técnico dentro de un mismo tenant;
- política restrictiva tenant-only combinada con políticas permisivas;
- RLS/FORCE RLS, ausencia de DML del validador y ausencia de EXECUTE directo del runtime;
- trigger diferido que rechaza cambio estructural ante historia de otra sucursal;
- limpieza de contexto al terminar la transacción.

La fixture contiene una demostración explícita: una GUC personalizada puede ser cambiada por un rol con SQL arbitrario. Por ello, el contexto GUC solo es confiable si la conexión SQL queda bajo control exclusivo de la API autenticada y no se expone SQL al cliente. No resiste por sí mismo a un runtime comprometido/inyección SQL. Si ese escenario está dentro del modelo de amenaza, la estrategia de contexto debe rediseñarse antes del DDL.

Los scripts son sintéticos, no reproducen el esquema físico completo, no fueron ejecutados y no habilitan M06. Instrucciones: `tests/postgresql/rls_integrity_harness/README.md`.


## 15. Cierre de seguridad del plano de control SaaS

El detalle de perfiles, privilegios SQL, proyecciones y pruebas negativas se desarrolla en [CIERRE_SEGURIDAD_PLANO_CONTROL_SAAS_PRE_DDL.md](CIERRE_SEGURIDAD_PLANO_CONTROL_SAAS_PRE_DDL.md). Se fijan estas aclaraciones:

- Las filas G/H de plataforma asociadas a `business_id` siguen siendo propiedad de plataforma; esa columna identifica el contrato, no autoriza SELECT/INSERT/UPDATE/DELETE directo desde el tenant.
- El runtime comercial no recibe GRANT directo sobre tablas G/H o G/X. El comercio consulta proyecciones/API que derivan tenant de identidad autenticada y validan membresía, permiso específico y estado contractual.
- H expresa historial/inmutabilidad, no transforma datos de plataforma en ledger tenant ni habilita una política H/T genérica.
- Los servicios de suscripciones, facturación, webhooks, conciliación, soporte JIT, auditoría e infraestructura deben tener privilegios separados y mínimos. Los perfiles documentados son lógicos; los roles PostgreSQL reales aún no existen/están verificados.
- GRANT/REVOKE, ownership, RLS/FORCE RLS, vistas/funciones, SECURITY DEFINER, credenciales de runtime/migración y pruebas negativas deben cerrarse antes del DDL.
- La restauración tenant-level siempre reconcilia contra el estado autoritativo independiente del plano de control.

No hay políticas SQL, grants ni pruebas PostgreSQL ejecutadas. M06 permanece bloqueado.


## 6. Auditoría de cobertura individual — 20/12/2026

La comparación exacta con las 202 entidades de la matriz maestra identifica 13 filas individualizadas y 189 entidades todavía cubiertas por reglas generales/de familia. La lista exacta de las 189 y el análisis de brecha por SELECT/INSERT/UPDATE/DELETE están en [AUDITORIA_COBERTURA_RLS_202_ENTIDADES_2026-12-20.md](AUDITORIA_COBERTURA_RLS_202_ENTIDADES_2026-12-20.md).

Esta cifra no significa que las 13 políticas estén completas ni que las 189 carezcan de toda regla conceptual: describe el nivel de individualización documental. Para cada entidad deben quedar explícitos principal, operación, `USING`, `WITH CHECK`, grants, alcance T/B/H/X/G, campos inmutables, retención y pruebas positivas/negativas. No se deben copiar predicados genéricos a entidades G/H/G/X ni suponer que una política tenant autoriza una operación de negocio.

No se generó SQL, no se habilitó RLS en PostgreSQL y no se ejecutaron pruebas. M06 permanece bloqueado.


## 7. Matriz RLS individual por entidad — identidad, tenancy y recuperación — 20/12/2026

Se desglosan veinte entidades adicionales a nivel de operación. Los predicados SQL concretos, nombres de roles PostgreSQL y grants siguen pendientes de implementación; esta tabla define la intención de autorización, no SQL ejecutable.

| Entidad | Ámbito | SELECT | INSERT | UPDATE | DELETE |
|---|---|---|---|---|---|
| `roles` | T | Solo membresías del tenant con permiso de consultar roles; no exposición de roles de otro comercio. | Alta por administración de roles autorizada; business_id derivado del contexto. | Edición por permiso específico; no cambiar business_id ni código reservado; toda modificación auditada. | Baja lógica/desactivación; DELETE físico denegado si hay asignaciones o historia. |
| `role_permissions` | T | Administradores con permiso de roles/permisos; lectura de la configuración efectiva del tenant. | Servicio/API de administración; rol y permiso deben pertenecer a ámbitos compatibles; impedir autoelevación. | Cambios por operación transaccional que actualiza proyección y agrega role_permission_events; no modificar tenant/rol. | Revocación lógica mediante servicio y evento; DELETE físico ordinario denegado. |
| `membership_roles` | T/H | Titular de membresía o administrador con permiso; solo asignaciones del mismo tenant. | Servicio de asignación de roles; validar membresía y rol del mismo comercio y autoridad del actor. | Revocar/renovar por transición auditada; no autoasignar Propietario ni restaurar permisos antiguos. | DELETE físico denegado; conservar historial y revocación. |
| `membership_branch_scopes` | T | La propia membresía y administración autorizada; scope del mismo tenant. | Servicio de alcance; modo all_branches/selected_branches y membresía coherentes. | Transición atómica con membership_branches; USING + WITH CHECK; no dejar modo/selección incoherente. | DELETE físico denegado; cambio de modo mediante operación explícita. |
| `membership_branches` | B | La propia membresía o administración; solo sucursales del tenant y seleccionadas. | Servicio de alcance; FK compuesta a membresía y sucursal del mismo tenant. | Solo cambio autorizado de alcance; revalidar branch_id en WITH CHECK. | Retiro lógico/registro de evento; DELETE físico no ordinario. |
| `business_ownership_periods` | T/H | Titular vigente y administración con permiso de titularidad; tenant exacto. | Solo onboarding/transferencia transaccional; actor y membresía validados. | UPDATE denegado para períodos cerrados; cierre/apertura mediante servicio bajo lock de businesses. | DELETE denegado; historia append-only. |
| `business_invitations` | T/X | Invitante/admin autorizado; destinatario solo por endpoint de canje autenticado, nunca SELECT público por token. | Servicio de invitaciones; tenant/actor/token hash derivados y validados en servidor. | Solo transiciones emitida/aceptada/revocada/expirada por servicio; no editar token ni ampliar autoridad. | DELETE físico denegado; revocar/expirar y conservar evidencia. |
| `business_invitation_roles` | T | Servicio de invitaciones y administración autorizada; solo roles del tenant. | Creación dentro de invitación; no asignar Propietario; FK compuesta tenant-safe. | Cambiar solo mientras invitación no consumida, por servicio autorizado. | Sin DELETE directo; revocar/reemplazar invitación mediante flujo auditado. |
| `business_invitation_branches` | B | Servicio de invitaciones y administración autorizada; solo sucursales del tenant. | Crear solo para selected_branches y sucursales del mismo comercio. | Modificar solo antes del consumo; validar modo y pertenencia en WITH CHECK. | Sin DELETE directo; revocar/reemplazar invitación mediante flujo auditado. |
| `ownership_transfer_requests` | T/H | Titular saliente/entrante autenticados y servicio autorizado; no lectura general del tenant. | Solo titular actual; solicitud idempotente y una abierta por comercio. | Transiciones de aceptación/rechazo/cancelación/expiración por servicio; comparación con titular vigente. | DELETE denegado; conservar solicitudes y eventos. |
| `business_recovery_cases` | G/X | Solo revisores de plataforma asignados y servicio de recuperación; fuera de RLS comercial. | Servicio de plataforma segregado tras validación de identidad/solicitud. | Workflow solo por servicio/revisor autorizado; segregación de solicitante, operador y decisor. | DELETE denegado; retención/hold bajo proceso de plataforma. |
| `business_recovery_case_evidence` | G/X | Revisor asignado; objeto privado descargable solo mediante servicio y permiso del expediente. | Servicio de carga privada; validar expediente, hash, tipo, tamaño y malware. | Metadatos/estado por servicio; no sustituir evidencia ni cambiar propietario sin flujo auditado. | Purga excepcional por proceso de retención/legal hold; no endpoint comercial. |
| `business_recovery_case_events` | G/H | Revisores asignados y auditoría de plataforma; lecturas auditadas. | Servicio de recuperación, append-only e idempotente. | UPDATE denegado; append-only. | DELETE denegado. |
| `business_recovery_case_notifications` | G/X | Servicio de plataforma y revisor autorizado con minimización de destinatario/estado. | Servicio de notificaciones de recuperación; idempotencia caso/evento/canal/destinatario. | Worker actualiza estado/reintentos monotónicos; no alterar destinatario/contenido aprobado. | DELETE denegado salvo purga técnica/legal autorizada. |
| `auth_sessions` | G/X | Usuario propietario de la sesión; seguridad de plataforma para revisión/revocación autorizada. | Servicio de identidad tras autenticación válida; usuario y dispositivo deben corresponder. | Revocación/rotación por usuario o servicio de seguridad; no reactivar sesión revocada/expirada. | DELETE ordinario denegado; revocar y retener metadatos mínimos. |
| `registered_devices` | G/X | Usuario propietario; seguridad autorizada para investigar/revocar; no lectura cruzada. | Servicio de identidad registra dispositivo opaco ligado a users; no IDs de hardware. | Usuario revoca sus dispositivos y servicio de seguridad aplica revocación global; no cambiar owner. | DELETE denegado; revocación e historial, invalidar sesiones asociadas. |
| `role_permission_events` | H/T | Miembros con permiso de auditoría/administración dentro del tenant. | Misma transacción que el cambio de role_permissions; actor membership validado. | UPDATE denegado; append-only. | DELETE denegado. |
| `membership_scope_events` | H/T | Miembros con permiso de auditoría/administración dentro del tenant. | Misma transacción que el cambio de scope; actor y branch validados. | UPDATE denegado; append-only. | DELETE denegado. |
| `business_settings` | T | Miembros del tenant con permiso de configuración; datos del comercio exacto. | Onboarding o permiso de configuración; business_id del contexto confiable. | Permiso de configuración; WITH CHECK impide cambiar tenant; cambios auditados/versionados. | DELETE físico denegado; retirar/versionar claves conforme política. |
| `branch_settings` | B | Miembros con alcance de la sucursal y permiso de configuración. | Permiso de configuración; branch pertenece al mismo tenant. | WITH CHECK valida business_id/branch_id y permiso; solo parámetros sobrescribibles por sucursal. | DELETE denegado o baja lógica autorizada; preservar referencias e historia. |

### 7.1 Invariantes de identidad

1. Las tablas G/X de recuperación, sesiones y dispositivos no reciben una política tenant genérica; sus principales son de plataforma/identidad y sus lecturas son propias o asignadas.
2. La autorización tenant de membresías, roles, alcances e invitaciones se valida en servicio confiable y con FK compuestas; la pertenencia a un comercio no equivale a permiso administrativo.
3. Titularidad, eventos de roles y eventos de alcance son históricos; las correcciones se anexan y no se editan/borran.
4. El rol Propietario deriva de titularidad vigente y no puede asignarse mediante membership_roles o invitaciones.
5. El modo all_branches/selected_branches y sus filas de membership_branches se cambian en una sola transacción; RLS no sustituye el invariante agregado.
6. Expedientes de recuperación separan solicitante, revisor, operador y decisor; una decisión no reactiva membresías ni sesiones.
7. Las acciones de revocación de sesiones/dispositivos invalidan acceso en servidor; la evidencia offline pendiente no se elimina.

**Estado:** veinte filas RLS individualizadas para el dominio de identidad. No se generaron policies SQL ni grants, ni se ejecutó PostgreSQL.


## 8. Matriz RLS individual — catálogo, precios y costos — 20/12/2026

Se desglosan diecinueve entidades adicionales. La política respeta el catálogo global, el alcance por sucursal, la inmutabilidad de precios publicados y ledgers de costos. Los predicados SQL y grants concretos siguen pendientes.

| Entidad | Ámbito | SELECT | INSERT | UPDATE | DELETE |
|---|---|---|---|---|---|
| `unit_definitions` | G | Catálogo global mínimo de solo lectura para runtime; sin contexto tenant. | Solo plataforma/migración, tras validar catálogo y procedencia. | Solo plataforma/migración con versionado y auditoría; no alterar significado histórico. | Denegado a runtime; desactivar/versionar, no borrar si está referenciado. |
| `unit_conversions` | T | Tenant exacto; permiso de catálogo y lectura de unidades compatibles. | Permiso de catálogo; unidades origen/destino del mismo comercio y dimensión compatible. | Permiso de catálogo; factor positivo y cambios auditados; no alterar snapshots históricos. | DELETE físico denegado si hay referencias; desactivar o versionar. |
| `categories` | T | Tenant exacto; permiso de catálogo. | Permiso de catálogo; parent opcional debe ser del mismo tenant. | Permiso de catálogo; validar parent del mismo tenant y ausencia de ciclos. | Baja lógica; no borrar si productos/historia referencian. |
| `products` | T | Tenant exacto; permiso de catálogo y columnas sensibles según permiso. | Permiso de catálogo; business_id asignado por servidor; categoría/unidad base del mismo tenant. | Permiso de catálogo; no alterar claves tenant ni snapshots/precios/costos históricos. | Baja lógica; DELETE físico denegado si hay operaciones o referencias. |
| `product_branch_settings` | B | Solo sucursales autorizadas; tenant y branch coinciden. | Permiso de configuración de producto por sucursal; branch pertenece al tenant. | Permiso específico; WITH CHECK conserva tenant/branch y valida producto del mismo comercio. | Desactivar o baja lógica; DELETE físico denegado si hay historia. |
| `product_presentations` | T | Tenant exacto; permiso de catálogo. | Permiso de catálogo; producto y unidades/conversiones del mismo tenant. | Permiso de catálogo; cambios no reescriben renglones/snapshots ya confirmados. | Baja lógica; no borrar si ventas/compras/precios la referencian. |
| `price_lists` | T | Tenant exacto; permiso de consulta de precios. | Permiso de administración de precios; lista pertenece al comercio. | Permiso específico; vigencias y estados validados; cambios auditados. | Desactivar/cerrar vigencia; DELETE físico denegado si hay versiones. |
| `price_list_versions` | H/T | Tenant y permiso de historial/precios; versiones publicadas legibles según alcance. | Servicio de publicación con permiso especial; versión completa y anterior se cierran atómicamente. | UPDATE denegado después de publicar; borrador solo mediante flujo controlado antes de publicación. | DELETE denegado para versiones publicadas o referenciadas. |
| `product_prices` | T | Tenant exacto; versión/producto/presentación del mismo comercio. | Servicio de publicación o edición de borrador; validar moneda funcional y pertenencia. | Solo borrador no publicado; precio publicado inmutable. | No borrar precio publicado; limpiar borrador solo por proceso autorizado. |
| `branch_product_prices` | B | Solo sucursal autorizada; excepción visible dentro del tenant. | Permiso específico de precios por sucursal; producto/lista/sucursal del mismo tenant. | Solo excepción vigente/draft por servicio autorizado; no reescribir historia de precio. | Cerrar vigencia/desactivar; no borrar excepción aplicada o histórica. |
| `price_history` | H/T | Tenant; permiso de historial de precios. | Solo transacción de cambio/publicación de precio, append-only. | Denegado. | Denegado. |
| `branch_price_history` | H/B | Tenant y sucursal autorizada; permiso de historial de precios. | Solo transacción de cambio de excepción por sucursal; append-only. | Denegado. | Denegado. |
| `costing_policies` | T | Tenant exacto; permiso de configuración de costos. | Permiso especial de política de costos; una política vigente por comercio. | Cambio versionado/auditado; método común a todas las sucursales; no retroactivo. | DELETE físico denegado; cerrar vigencia/versionar. |
| `costing_policy_history` | H/T | Tenant; consulta de costos/historial según permiso y alcance. | Solo servicio transaccional al cambiar política; append-only. | Denegado. | Denegado. |
| `product_branch_cost_state` | B | Solo sucursales autorizadas y permiso de consulta de costos. | Solo servicio de costeo/proyección, no escritura directa del usuario. | Solo servicio de costeo bajo lock de producto+sucursal; no edición manual. | Denegado; reconstrucción/proyección controlada. |
| `product_cost_events` | H/B | Tenant/sucursal autorizada y permiso específico de costos. | Solo operación de dominio de compra/venta/recepción/reversión/costeo validada; append-only e idempotente. | Denegado; corrección compensatoria. | Denegado. |
| `negative_stock_cost_layers` | H/B | Tenant/sucursal autorizada y permiso de costos; datos históricos de capa. | Solo servicio de costeo al generar capa provisional; append-only. | Denegado; remanente se deriva de regularizaciones. | Denegado. |
| `negative_stock_cost_regularizations` | H/B | Tenant/sucursal autorizada y permiso de costos/historial. | Solo servicio de costeo al confirmar recepción/regularización; idempotente. | Denegado tras confirmar; corregir por compensación. | Denegado. |
| `negative_stock_cost_regularization_items` | H/B | Tenant/sucursal autorizada y permiso de costos. | Solo servicio de costeo; valida misma capa/producto/sucursal y límite acumulado. | Denegado; detalle append-only. | Denegado. |

### 8.1 Invariantes del dominio

1. `unit_definitions` es G: no lleva tenant ni política RLS comercial; escritura solo plataforma/migración.
2. Las entidades T/B verifican tenant y, para B, sucursal autorizada y perteneciente al mismo comercio.
3. Publicar una versión de precios es operación transaccional; los precios/versiones publicados y sus historiales son inmutables.
4. La política de costos es común al comercio y a todas sus sucursales; no habilitar un método distinto por sucursal.
5. Los eventos/capas/regularizaciones de costos son históricos append-only; la proyección de costo se modifica solo por servicio de dominio.
6. RLS no concede permiso de consultar costos/márgenes ni reemplaza la autorización por sucursal.

**Estado:** diecinueve filas RLS individualizadas para catálogo, precios y costos. No se generaron policies SQL ni grants, ni se ejecutó PostgreSQL.


## 9. Matriz RLS individual — inventario, reservas y transferencias — 20/12/2026

Se desglosan dieciocho entidades adicionales de inventario y transferencias. Las operaciones B se limitan a sucursales autorizadas; los hechos H son append-only y las transferencias exigen alcance explícito sobre origen y destino.

| Entidad | Ámbito | SELECT | INSERT | UPDATE | DELETE |
|---|---|---|---|---|---|
| `inventory_movements` | H/B | Tenant y sucursal autorizada; permiso de inventario/historial. | Solo operación transaccional de inventario/venta/compra/transferencia validada; fuente tipada e idempotente. | Denegado para movimientos confirmados; corrección por compensación. | Denegado. |
| `inventory_adjustments` | B/H | Borradores y expedientes solo en sucursal autorizada; permiso de ajustes. | Crear borrador con sucursal/actor del contexto; confirmar requiere permiso, motivo y aprobación cuando corresponda. | Borrador editable antes de confirmar; confirmado inmutable y efecto por servicio transaccional. | No borrar confirmado; cancelar borrador mediante transición auditada. |
| `inventory_adjustment_items` | B/H | Mismo tenant/sucursal y alcance del ajuste. | Solo servicio del ajuste; producto/unidad del mismo tenant, diferencia calculada y stock revalidado. | Borrador editable; al confirmar, inmutable; no editar movimiento resultante. | No borrar detalle confirmado; borrador solo por cancelación del expediente. |
| `stock_counts` | B | Solo sucursal autorizada; permiso de conteo. | Crear sesión de conteo con sucursal seleccionada desde contexto. | Cambiar estado/fechas solo antes de conciliar; cierre/conciliación por servicio autorizado. | Cancelar solo antes de conciliar; sin DELETE físico. |
| `stock_count_items` | B/H | Solo conteo de sucursal autorizada; datos de renglón según permiso. | Añadir conteo a sesión válida; producto/unidad de la misma sucursal/tenant. | Recuento solo durante sesión abierta; al conciliar, historial protegido e inmutable. | No borrar después de conciliar; antes, retiro controlado y auditado. |
| `stock_reservations` | B | Tenant y sucursal autorizada; permiso de pedido/stock. | Crear reserva para sucursal válida y origen comercial permitido. | Cambiar estado/caducidad mediante flujo autorizado; revalidar disponibilidad y origen. | Liberación/cancelación lógica; DELETE físico denegado. |
| `stock_reservation_items` | B | Tenant y sucursal autorizada; acceso heredado de reserva. | Solo por operación de reserva; producto, sucursal y renglón de origen coherentes. | Ajuste solo mientras reserva editable y bajo lock; no superar cantidad autorizada. | Eliminar solo por liberación controlada antes de confirmar; conservar eventos. |
| `stock_reservation_events` | H/B | Tenant/sucursal de la reserva; permiso de historial. | Servicio de reservas, append-only e idempotente. | Denegado. | Denegado. |
| `stock_transfers` | B, doble sucursal | Tenant; sucursal autorizada de origen/destino y permiso de transferencia. | Crear solicitud con ambas sucursales del mismo tenant y distintas. | Cabecera editable solo en estados previos; despacho/recepción no se reescriben. | Cancelar antes del despacho mediante transición; no DELETE físico. |
| `stock_transfer_items` | B | Acceso a transferencia dentro del alcance de origen/destino. | Solo en borrador; producto y unidad del mismo tenant. | Solo borrador; al despachar, inmutable. | No borrar renglones de transferencia despachada; cancelación controlada antes. |
| `stock_transfer_dispatches` | H/B origen | Permiso y alcance sobre sucursal origen. | Servicio de despacho; movimiento/costo de origen y secuencia idempotente atómicos. | Denegado tras confirmar. | Denegado. |
| `stock_transfer_dispatch_items` | H/B origen | Permiso y alcance sobre origen; datos del detalle despachado. | Servicio de despacho; referencia a renglón y movimiento/costo coherentes. | Denegado. | Denegado. |
| `stock_transfer_receipts` | H/B destino | Tenant y sucursal destino autorizada. | Servicio de recepción parcial en destino; no superar cantidades despachadas. | Denegado tras confirmar; diferencias se anexan como eventos separados. | Denegado. |
| `stock_transfer_receipt_items` | H/B destino | Tenant y sucursal destino autorizada; vínculo al despacho original. | Servicio de recepción; FK/validación prueba misma transferencia, renglón, producto y destino. | Denegado tras confirmar. | Denegado. |
| `stock_transfer_discrepancies` | H/B | Permiso de transferencias/diferencias y alcance de la transferencia (origen/destino). | Servicio de detección; hecho original inmutable, referencia a transferencia/renglón/despacho/recepción. | Denegado; resolución no modifica el hecho detectado. | Denegado. |
| `stock_transfer_discrepancy_events` | H/B | Permiso de diferencias y alcance de sucursales requeridas por la resolución. | Servicio transaccional de resolución; actor y fuente tipados; idempotente. | Denegado; append-only. | Denegado. |
| `stock_transfer_charges` | B | Tenant/sucursal autorizada y permiso de gastos de transferencia. | Permiso de transferencia/gasto; gasto asociado a transferencia válida. | Editable solo antes de confirmar; gasto confirmado se corrige por compensación. | Baja lógica antes de confirmar; no borrar confirmado. |
| `stock_transfer_charge_allocations` | H/B | Tenant/sucursal autorizada; permiso de costo/transferencia. | Servicio transaccional de prorrateo; suma de asignaciones concilia con cargo. | Denegado tras confirmar; corregir mediante nueva asignación compensatoria. | Denegado tras confirmar. |

### 9.1 Invariantes del dominio

1. Las tablas B exigen tenant y sucursal autorizada; no basta pertenecer al comercio.
2. Una transferencia requiere autorización para origen y destino según la operación; despacho opera en origen y recepción en destino.
3. Confirmar ajuste/conteo/transferencia publica movimientos y costos en una operación transaccional; no se editan ledgers confirmados.
4. Las reservas se liberan mediante estado/evento y no mediante borrado físico que pierda trazabilidad.
5. Las diferencias detectadas son hechos inmutables; sus resoluciones se anexan como eventos separados.
6. La API debe revalidar locks, cantidades acumuladas, producto, unidad, sucursal y estado; RLS por sí sola no protege invariantes agregados.

**Estado:** dieciocho filas RLS individualizadas para inventario, reservas y transferencias. No se generaron policies SQL ni grants, ni se ejecutó PostgreSQL.


## 10. Matriz RLS individual — cajas, fondos y conciliación — 20/12/2026

Se individualizan veinte entidades de caja, arqueos, transferencias internas, fondos y conciliación. Las operaciones con dos extremos requieren autorización sobre ambos; los ledgers y componentes confirmados son append-only.

| Entidad | Ámbito | SELECT | INSERT | UPDATE | DELETE |
|---|---|---|---|---|---|
| `cash_registers` | B | Solo sucursal autorizada y permiso de caja. | Administración de cajas; sucursal derivada/validada en servidor. | Permiso de administración; no mover caja entre sucursales por UPDATE. | Desactivar; DELETE físico denegado si tiene sesiones/movimientos. |
| `cash_sessions` | B/H | Sucursal autorizada; permiso de apertura/cierre/consulta de caja. | Apertura online por caja; una sesión abierta exclusiva; servicio valida actor/caja. | Transiciones de estado por servicio; cierre pendiente bloquea otra apertura; no editar sesión cerrada. | DELETE denegado; cierre/cancelación por estado. |
| `cash_session_events` | H/T | Tenant y sucursal del evento; permiso de auditoría/caja. | Servicio de dominio en la misma transacción de transición; append-only. | Denegado. | Denegado. |
| `cash_session_closures` | B/H | Sucursal autorizada y permiso de cierre/consulta. | Servicio de cierre idempotente; snapshot de caja/sesión conciliado. | Denegado tras confirmar; resultado corregido por evento/ajuste separado. | Denegado. |
| `cash_movements` | B/H | Sucursal autorizada y permiso financiero/caja. | Solo operación financiera/caja validada; fuente tipada e idempotencia. | Denegado tras confirmar; compensación mediante movimiento inverso. | Denegado. |
| `cash_counts` | B/H | Sucursal autorizada; permiso de arqueo/revisión. | Crear arqueo para sesión/caja de la misma sucursal. | Borrador editable; enviado/cerrado inmutable; ajustes por entidad separada. | Cancelar borrador por flujo autorizado; no borrar enviado/cerrado. |
| `cash_count_items` | B/H | Misma sucursal/sesión del arqueo; permiso de arqueo. | Añadir detalle a arqueo abierto; caja/sesión/sucursal coherentes. | Editable solo en borrador; cierre congela snapshot. | No borrar detalle de arqueo enviado/cerrado; corrección por flujo. |
| `cash_count_adjustments` | B/H | Sucursal autorizada; permiso específico de revisión/aprobación de diferencias. | Solicitud con motivo y evidencia; publicación de movimiento solo por servicio. | Aprobación/estado por transición auditada; movimiento generado una sola vez. | DELETE denegado tras solicitar; cancelar por flujo antes de publicar. |
| `internal_cash_transfers` | B/H | Permiso y alcance sobre sucursales/cajas origen y destino. | Despacho/recepción separados; ambas sucursales del mismo tenant; permiso sobre ambos extremos. | Transiciones por servicio; no editar transferencia despachada/recibida. | Cancelar antes de despacho; luego compensación, no DELETE. |
| `internal_cash_transfer_events` | H/T | Tenant y alcance de origen/destino; permiso de auditoría financiera. | Servicio transaccional de transferencia; append-only. | Denegado. | Denegado. |
| `payment_methods` | T | Tenant exacto; permiso de configuración financiera. | Permiso de administración de medios de pago. | Permiso específico; cambios auditados y no alteran snapshots históricos. | Desactivar si tiene referencias; DELETE físico denegado. |
| `branch_payment_methods` | B | Solo sucursal autorizada; configuración de medios del tenant. | Permiso de configuración; método y sucursal del mismo comercio. | Permiso específico; habilitación por sucursal sin cambiar tenant/branch. | Desactivar; no borrar si hay componentes de pago. |
| `fund_accounts` | T/B | Según account_scope: business requiere permiso consolidado; branch requiere sucursal autorizada. | Crear con alcance explícito; branch_id obligatorio solo para alcance branch y coherente con tenant. | Cambios de estado/configuración autorizados; no cambiar alcance con movimientos existentes. | Desactivar/cerrar; DELETE denegado si tiene ledger. |
| `fund_movements` | B/H o T/H | Hereda alcance de fund_account_id; cuenta business exige permiso consolidado, cuenta branch exige sucursal autorizada. | Solo operación de dominio autorizada; cuenta y moneda validadas; append-only. | Denegado; reversión compensatoria. | Denegado. |
| `fund_transfers` | T/B | Permiso y alcance sobre ambas cuentas origen/destino; mismo tenant y moneda. | Servicio de transferencia; comprobar scope de ambas cuentas y autorización de cada extremo. | Transiciones por servicio; una vez despachada/confirmada, inmutable. | Cancelar antes de ejecutar; luego compensación. |
| `cash_fund_transfers` | B/H | Permiso sobre caja y cuenta de fondos origen/destino; alcance de sucursal y cuenta. | Despacho y confirmación separados; FK tenant-safe a caja/cuenta. | Transiciones por servicio; no editar hechos confirmados. | Cancelar antes de despacho; después, reversión compensatoria. |
| `settlements` | T/B | Cuenta de operador y alcance business/branch explícito; permiso de conciliación. | Proceso de conciliación autorizado; origen/cuenta y ámbito validados. | Borrador editable; conciliación cerrada no se reescribe; ajustes separados. | Cancelar borrador; DELETE denegado tras conciliar. |
| `settlement_items` | T/B | Hereda cuenta/conciliación y alcance; permiso financiero. | Proceso de conciliación; componentes incluidos no duplicados. | Solo borrador; cerrado inmutable. | No borrar detalle conciliado. |
| `settlement_adjustments` | H/T | Tenant y sucursal/alcance financiero del ajuste. | Operación de dominio validada; append-only e idempotente. | Denegado; corregir con ajuste compensatorio. | Denegado. |
| `expense_payment_components` | B/H | Sucursal pagadora autorizada y permiso de pago de gastos. | Servicio de pago; medios habilitados por sucursal y suma igual al pago. | Denegado tras confirmar; componentes inmutables. | Denegado tras confirmar. |

### 10.1 Invariantes del dominio

1. No se abre una nueva sesión de caja mientras exista un cierre pendiente para esa caja.
2. Los movimientos confirmados de caja/fondos no se editan ni borran; correcciones por compensación tipada.
3. Los arqueos y conciliaciones tienen borrador y estado terminal diferenciados; el detalle se congela al enviar/conciliar.
4. Transferencias entre sucursales/cuentas requieren autorización sobre origen y destino, no solo sobre la fila cabecera.
5. El alcance business de una cuenta de fondos exige permiso consolidado; el alcance branch exige sucursal autorizada.
6. La suma de componentes, moneda, estado y origen se validan en la transacción; RLS no protege invariantes agregados.

**Estado:** veinte filas RLS individualizadas para cajas, fondos y conciliación. No se generaron policies SQL ni grants, ni se ejecutó PostgreSQL.


## 11. Matriz RLS individual — Club de Beneficios — 20/12/2026

Se individualizan las once entidades del Club. El programa es común al comercio; puntos, lotes y consumos son históricos append-only; los canjes son online en v1 y las expiraciones las ejecuta un worker autorizado.

| Entidad | Ámbito | SELECT | INSERT | UPDATE | DELETE |
|---|---|---|---|---|---|
| `loyalty_programs` | T | Tenant exacto; permiso de configuración Club; reglas comunes a todas las sucursales. | Permiso de configuración Club; un programa por comercio. | Cambios versionados y auditados; vigencias sin solapamiento; no alterar snapshots de lotes. | DELETE físico denegado; desactivar sin borrar socios, lotes ni ledger. |
| `loyalty_program_events` | H/T | Tenant y permiso de auditoría/Club. | Servicio de configuración en la misma transacción; append-only. | Denegado. | Denegado. |
| `loyalty_memberships` | T | Tenant y permiso Club; ficha del socio ligada a cliente del mismo comercio. | Permiso de alta/activación; un socio por cliente/comercio; identificación normalizada única entre activos. | Activar/suspender/baja lógica con permiso y auditoría; no reescribir puntos ni cliente. | DELETE físico denegado; baja lógica. |
| `loyalty_membership_events` | H/T | Tenant y permiso Club/auditoría; alcance según socio. | Servicio transaccional de transición de membresía; append-only. | Denegado. | Denegado. |
| `loyalty_point_lots` | H/T | Tenant y permiso de Club/saldo; socio autorizado; lotes no consultables fuera del comercio. | Solo acreditación validada; FK a membresía/cliente y asiento de crédito del mismo socio. | Denegado; vencimiento y cantidad original son snapshots inmutables. | Denegado. |
| `loyalty_point_ledger` | H/T | Tenant, socio y sucursal de origen cuando exista; permiso Club/saldo/movimientos. | Solo operación transaccional de venta, devolución, canje, expiración o ajuste autorizado; idempotente. | Denegado; corregir con asiento compensatorio tipado. | Denegado. |
| `loyalty_lot_consumptions` | H/T | Tenant, socio y lote; permiso de movimientos Club. | Servicio de canje/reversión/expiración; FEFO y límites validados bajo lock. | Denegado; consumos/recuperaciones/restauraciones append-only. | Denegado. |
| `loyalty_rewards` | T | Tenant; permiso de consulta de recompensas/Club. | Permiso de administración de recompensas; código único por comercio. | Permiso específico; vigencia y estado auditados; no alterar canjes históricos. | Desactivar; DELETE físico denegado si hay canjes/referencias. |
| `loyalty_redemptions` | B/H | Sucursal autorizada; permiso de canje y acceso al socio; no canjes offline en v1. | Solo online y permiso de canje; membresía activa, recompensa válida, puntos disponibles e idempotencia. | Borrador/solicitud editable solo antes de confirmar; confirmada inmutable; reversión por flujo compensatorio. | Cancelar solo antes de confirmar; no borrar canje confirmado. |
| `loyalty_redemption_events` | H/B | Tenant y sucursal autorizada; permiso Club/auditoría. | Servicio de transición/reversión de canje; append-only e idempotente. | Denegado. | Denegado. |
| `loyalty_point_expiration_runs` | X/T | Worker autorizado; lectura de estado a operadores técnicos/auditoría con permiso acotado. | Worker de plataforma/tenant con claim/lease, ventana e idempotencia; no cliente. | Solo avance de cursor/estado por worker autorizado; no reabrir ejecución terminal ni cambiar ventana arbitrariamente. | DELETE denegado; conservar checkpoint/resultado según retención. |

### 11.1 Invariantes del Club

1. Programa y reglas son del comercio y compartidos por sucursales; no hay configuración divergente por sucursal.
2. La membresía requiere cliente del mismo tenant y estado activo para acreditar/canjear; el teléfono normalizado identifica, pero no sustituye el ID interno del cliente.
3. El ledger es la fuente autoritativa; lotes y consumos explican disponibilidad FEFO y no son saldos editables.
4. Los puntos no son dinero ni crédito comercial. La reversión de venta/canje se registra por asiento compensatorio; no borrar el original.
5. Las acreditaciones que compensan saldo negativo no crean lotes por la porción aplicada a deuda.
6. Canjes offline no se permiten en v1; los puntos de ventas offline se acreditan solo tras aceptación del servidor.
7. Las expiraciones son idempotentes y reanudables; no confiar en reloj local.

**Estado:** once filas RLS individualizadas para Club de Beneficios. No se generaron policies SQL ni grants, ni se ejecutó PostgreSQL.


## 12. Matriz RLS individual — catálogo público, pedidos, entregas y producción — 20/12/2026

Se individualizan diecinueve entidades de catálogo público, pedidos, entregas, recetas, combos y producción. La consulta pública se realiza mediante proyección deliberada; no concede acceso directo a tablas tenant. Las entregas y los efectos de producción confirmados son históricos.

| Entidad | Ámbito | SELECT | INSERT | UPDATE | DELETE |
|---|---|---|---|---|---|
| `catalog_settings` | T | Tenant exacto; permiso de configuración del catálogo público. | Permiso de administración del catálogo; business_id desde contexto confiable. | Cambios auditados; WITH CHECK impide cambiar tenant. | DELETE físico denegado; desactivar configuración. |
| `catalog_products` | T | Tenant exacto; para público solo proyección deliberada de productos publicados, nunca tabla tenant directa. | Servicio/API de publicación; producto del mismo tenant y estado publicable. | Permiso de catálogo; publicar/despublicar por transición auditada; no modificar snapshot de pedido. | Despublicar; DELETE físico denegado si pedidos o medios referencian. |
| `catalog_product_media` | T | Tenant y relación con publicación/producto; binario solo por servicio de archivos autorizado. | Servicio de catálogo; FK a stored_files del mismo tenant y ACL privada. | Cambios por flujo de publicación; validar propietario/archivo y estado. | Retirar vínculo; borrar objeto solo tras comprobar todas las referencias y retención. |
| `web_orders` | T/B | Solo comercio y sucursal autorizada; consulta pública no expone filas ni datos de otros pedidos. | Endpoint público/API confiable crea pedido con tenant resuelto desde catálogo/token; rate limit y validación server-side. | Transiciones explícitas; asignación de sucursal y aceptación por usuario autorizado; no reescribir pedido aceptado. | Cancelar antes de aceptación/según flujo; no DELETE físico de pedido aceptado. |
| `web_order_items` | T/B | Hereda tenant y alcance del pedido; snapshots de producto/precio mínimos. | Solo al crear/modificar borrador del pedido; FK compuesta al pedido y snapshots validados. | Editable solo mientras pedido editable; tras aceptar, inmutable. | No borrar detalle de pedido aceptado; cancelación mediante transición. |
| `web_order_events` | H/T | Tenant y sucursal/ámbito del pedido; permiso de consulta de historial. | Servicio de transición de pedido; append-only e idempotente. | Denegado. | Denegado. |
| `order_partial_proposals` | H/T | Tenant y pedido/renglón autorizado; destinatario del pedido por endpoint autenticado. | Servicio de propuesta parcial; referencia a pedido/renglón y versión; idempotencia. | Transición de respuesta por servicio; no reescribir propuesta ya aceptada/rechazada. | Conservar historial; cancelar por evento, no DELETE. |
| `order_deliveries` | B/H | Sucursal de cumplimiento autorizada; permiso de preparación/entrega. | Servicio de entrega con sucursal, responsable y pedido asignado validados. | Borrador/planificación editable; entrega confirmada append-only; corrección por reversión. | Cancelar antes de confirmar; no borrar entrega confirmada. |
| `order_delivery_items` | B/H | Hereda tenant/sucursal de entrega y alcance del actor. | Servicio de entrega; renglón de pedido del mismo tenant; cantidad acumulada ≤ aceptada. | Editable solo en borrador; confirmada inmutable. | No borrar detalle confirmado. |
| `delivery_sales` | H/B | Tenant y sucursal autorizada; vínculo a venta generada por entrega. | Servicio de conversión; idempotente; una conversión por pedido/entrega conforme regla. | Denegado tras confirmar; corrección por reversión de venta. | Denegado. |
| `order_shipping_charges` | T/B | Tenant; branch scope si cargo asignado a sucursal; permiso de gastos/envíos. | Servicio de pedido/envío; business_id obligatorio y branch_id coherente si aplica. | Editable solo antes de confirmar; importe y moneda validados. | Baja lógica antes de confirmar; no borrar cargo aplicado. |
| `order_shipping_allocations` | H/B | Tenant y alcance de sucursal del pedido/cargo; permiso financiero. | Servicio de prorrateo; append-only tras confirmar; suma concilia con cargo. | Denegado tras confirmar; compensar por nuevo asiento. | Denegado tras confirmar. |
| `recipes` | T | Tenant; permiso de catálogo/producción. | Permiso de catálogo/producción; producto/insumos del mismo tenant. | Cambios versionados; snapshots de producción/venta no se reescriben. | Desactivar; no borrar si hay órdenes/consumos. |
| `recipe_items` | T | Tenant; acceso a receta y componentes autorizados. | Solo receta en borrador; producto/unidad del mismo tenant. | Editable mientras receta no esté aplicada/publicada; luego versionar. | No borrar componente usado por producción histórica. |
| `production_orders` | B/H | Tenant y sucursal autorizada; permiso de producción. | Servicio de producción; sucursal y receta/versión válidas. | Borrador editable; iniciar/finalizar/cancelar por transición autorizada; confirmada inmutable. | Cancelar antes de consumo/output; no borrar producción confirmada. |
| `production_consumptions` | B/H | Tenant/sucursal autorizada y permiso de producción/costos. | Servicio de producción atómico; fuente tipada, producto/unidad/cantidad y stock validados. | Denegado tras confirmar; corrección compensatoria. | Denegado. |
| `production_outputs` | B/H | Tenant/sucursal autorizada y permiso de producción/inventario. | Servicio de producción atómico; producto/unidad/cantidad validados y movimiento/costo vinculados. | Denegado tras confirmar; corrección compensatoria. | Denegado. |
| `combos` | T | Tenant; permiso de catálogo. | Permiso de catálogo; composición de productos del mismo tenant. | Cambios versionados/snapshot al vender; validar componentes/vigencia. | Desactivar; no borrar si hay historial. |
| `combo_items` | T | Tenant y permiso de catálogo; solo componentes del combo. | Solo combo en borrador; FK tenant-safe a combo/producto y cantidades válidas. | Editable mientras combo no esté aplicado/publicado; luego versionar. | No borrar componente referenciado por snapshots/ventas. |

### 12.1 Invariantes del dominio

1. La publicación de catálogo no hace públicos archivos ni metadatos privados; el binario se sirve mediante servicio de archivos con autorización.
2. El endpoint público crea pedidos solo a partir de catálogo publicado y tenant resuelto por servidor; no ofrece SELECT general sobre web_orders.
3. Pedido, propuesta parcial, entrega y venta son estados/entidades diferentes; eventos append-only y conversiones idempotentes.
4. La sucursal de cumplimiento se valida por tenant y alcance; los renglones entregados no superan cantidades aceptadas.
5. Recetas, combos y sus componentes se versionan; producción histórica conserva snapshots.
6. Consumos/salidas de producción se generan atómicamente con inventario/costos; no se editan ni borran tras confirmar.

**Estado:** diecinueve filas RLS individualizadas para catálogo público, pedidos, entregas y producción. No se generaron policies SQL ni grants, ni se ejecutó PostgreSQL.


## 13. Matriz RLS individual — compras, ventas, recepciones y devoluciones — 20/12/2026

Se individualizan veintitrés entidades de proveedores/clientes, compras, recepciones, ventas, cobros iniciales, cumplimiento, devoluciones y reversiones. Los documentos confirmados y sus snapshots se conservan; las correcciones se realizan por reversión/compensación.

| Entidad | Ámbito | SELECT | INSERT | UPDATE | DELETE |
|---|---|---|---|---|---|
| `suppliers` | T | Tenant exacto; permiso de consulta de proveedores y datos sensibles. | Permiso de agenda de proveedores; business_id del contexto. | Permiso de edición; datos fiscales/contacto auditados; no cambiar tenant. | Baja lógica; DELETE físico denegado si hay compras/pagos/historia. |
| `purchases` | B | Solo sucursal autorizada y permiso de compras. | Crear compra con sucursal/proveedor del mismo tenant y actor autorizado. | Editable en borrador; confirmada solo transiciones previstas; no cambiar sucursal por UPDATE. | Cancelar antes de confirmar; documento confirmado se revierte, no se borra. |
| `purchase_items` | B | Hereda tenant/sucursal/compra; permiso de compras. | Solo en compra editable; producto/presentación/unidad del mismo tenant. | Solo borrador; al confirmar/recibir conserva snapshot. | No borrar renglones con recepción o historia; cancelar documento. |
| `purchase_receipts` | B/H | Sucursal receptora autorizada; permiso de recepción. | Servicio de recepción parcial; compra/proveedor/sucursal coherentes; cantidades validadas. | Borrador editable; recepción confirmada append-only; corrección por reversión/evento. | No borrar recepción confirmada. |
| `purchase_receipt_items` | B/H | Sucursal receptora y recepción/compra de origen; permiso de recepción. | Servicio de recepción; detalle presentado/aceptado/rechazado; solo aceptado genera stock/costo. | Editable antes de confirmar; confirmado inmutable. | No borrar detalle confirmado. |
| `purchase_receipt_discrepancies` | H/B | Tenant y sucursal de recepción; permiso de discrepancias. | Servicio de detección al confirmar; hecho inmutable, no altera stock/deuda por sí mismo. | Denegado. | Denegado. |
| `purchase_receipt_discrepancy_events` | H/B | Tenant/sucursal y permiso de resolver discrepancias. | Servicio de resolución; actor/motivo/fuente tipados; append-only. | Denegado. | Denegado. |
| `purchase_item_closures` | H/B | Tenant/sucursal de compra; permiso específico de cierre de pendientes. | Servicio autorizado con motivo; cierre de saldo no recibido no altera stock/deuda. | Denegado; append-only. | Denegado. |
| `purchase_returns` | B/H | Sucursal autorizada; permiso de devolución a proveedor. | Servicio/permiso de devolución; referencia a compra/recepción original. | Borrador editable; confirmada append-only; corrección compensatoria. | No borrar devolución confirmada. |
| `purchase_return_items` | B/H | Hereda devolución y sucursal; permiso de devolución. | Servicio; salida limitada a cantidad aceptada/disponible de recepción original. | Editable solo borrador; confirmado inmutable. | No borrar detalle confirmado. |
| `clients` | T | Tenant exacto; permiso de agenda y permiso específico para datos personales/contacto. | Permiso de alta de clientes; business_id desde contexto. | Permiso de edición; cambios de contacto/identidad auditados. | Baja lógica; DELETE físico denegado si hay ventas/cuenta corriente/Club. |
| `sales` | B/H | Sucursal autorizada; permiso de consulta de ventas; consolidado requiere permiso y alcance total. | Flujo de venta; sucursal, actor, cliente opcional y medios validados; idempotencia. | Solo estados permitidos antes de confirmar; venta confirmada inmutable, cancelar por reversión. | DELETE denegado para venta confirmada. |
| `sale_items` | B/H | Hereda venta/sucursal; snapshots según permiso de precios/costos. | Solo dentro de venta editable; producto/presentación/unidad y cantidades validadas. | Editable antes de confirmar; snapshots congelados al confirmar. | No borrar renglón confirmado; reversión compensatoria. |
| `sale_payment_components` | B/H | Sucursal autorizada; permiso de cobro y consulta financiera. | Solo transacción de cobro inicial; medio habilitado y caja/fondo del mismo alcance; puede existir sin cliente. | Denegado tras confirmar; reintegro referencia componente original. | Denegado. |
| `sale_fulfillment_events` | H/B | Sucursal y venta/renglón autorizados; permiso de entrega/evidencia. | Servicio de cumplimiento; actor/testigo membership y archivo privado verificados; idempotencia. | Denegado; eventos append-only. | Denegado. |
| `sale_returns` | B/H | Sucursal autorizada; permiso de devolución de venta. | Flujo de devolución vinculado a venta original y sucursal autorizada. | Borrador editable; confirmada inmutable; compensación por eventos. | No borrar devolución confirmada. |
| `sale_reversals` | B/H | Sucursal autorizada; permiso de anulación/reversión y, si aplica, aprobación especial. | Servicio de reversión; solo antes de entrega/retirada acreditada; motivo y autorización obligatorios. | Expediente borrador; ejecución confirmada append-only y atómica. | No borrar expediente confirmado; cancelar solo antes de ejecutar. |
| `sale_reversal_items` | B/H | Hereda expediente y venta original; permiso de reversión. | Servicio de reversión; todos los renglones originales y fuentes tipadas; sin omisiones. | Denegado al confirmar; detalle inmutable. | Denegado tras confirmar. |
| `sale_reversal_refund_components` | B/H | Sucursal y permiso financiero; solo actores autorizados al reintegro. | Servicio de reversión; exactamente una fuente tipada (cobro inicial o aplicación posterior), sin doble reintegro. | Denegado tras confirmar; importe no supera porción cobrada. | Denegado. |
| `sale_return_items` | B/H | Sucursal autorizada; vínculo a devolución/renglón original. | Servicio de devolución; cantidad física aceptada y referencia al renglón original. | Editable antes de confirmar; confirmado inmutable. | No borrar detalle confirmado. |
| `sale_item_tax_snapshots` | B/H | Tenant/sucursal y permiso de consulta de documento; no implica comprobante fiscal. | Servicio al confirmar venta; snapshot administrativo inmutable. | Denegado. | Denegado. |
| `sale_discount_allocations` | B/H | Tenant/sucursal; permiso de consulta de descuentos/venta. | Servicio al confirmar venta; asignación por renglón concilia con descuento general. | Denegado tras confirmar. | Denegado. |
| `sale_return_receipts` | B/H | Sucursal receptora autorizada; permiso de recepción de devoluciones. | Servicio de recepción física; solo cantidad aceptada/usada puede generar stock. | Denegado tras confirmar; corrección por evento/ajuste separado. | Denegado. |

### 13.1 Invariantes del dominio

1. Compras, recepciones, devoluciones, ventas, cobros iniciales y reversiones son hechos distintos; no se habilitan cascadas que borren historia.
2. Stock/costo solo se altera por recepción aceptada, salida/entrega o devolución/reversión confirmada mediante servicio transaccional.
3. La venta puede tener cliente nulo; el cobro inicial sigue siendo fuente tipada de caja/fondos.
4. Cumplimiento de venta se registra con evidencia privada verificable; entrega confirmada bloquea la reversión ordinaria definida por el contrato.
5. Reversiones deben abarcar todos los renglones originales y cada reintegro tiene una sola fuente (cobro inicial o aplicación posterior).
6. Los snapshots fiscales son administrativos y no constituyen comprobantes fiscales en v1.

**Estado:** veintitrés filas RLS individualizadas para compras, ventas, recepciones y devoluciones. No se generaron policies SQL ni grants, ni se ejecutó PostgreSQL.


## 14. Matriz RLS individual — crédito, cuentas corrientes, pagos y gastos — 20/12/2026

Se individualizan veinticuatro entidades de políticas de crédito, autorizaciones, promesas, cuentas por cobrar/pagar, cobros, pagos a proveedores, créditos y gastos. Los saldos se derivan de ledgers/aplicaciones y no se editan directamente.

| Entidad | Ámbito | SELECT | INSERT | UPDATE | DELETE |
|---|---|---|---|---|---|
| `business_credit_policies` | T | Tenant exacto; permiso de administración de políticas de crédito. | Permiso de administración de crédito; una política vigente por comercio. | Cambios versionados/auditados; no reescribir snapshots de ventas o deudas. | Cerrar vigencia/versionar; DELETE físico denegado. |
| `client_credit_settings` | T | Tenant y cliente; permiso de consulta de crédito/datos financieros. | Permiso de configuración de crédito por cliente; cliente del mismo comercio. | Permiso específico; override no modifica snapshots ni operaciones previas. | Retirar override por flujo autorizado; no borrar historia si fue aplicado. |
| `credit_policy_events` | H/T | Tenant; permiso de auditoría/crédito. | Servicio transaccional al cambiar política/override; append-only. | Denegado. | Denegado. |
| `credit_authorizations` | B/H | Sucursal de venta autorizada; permiso de consulta de autorizaciones especiales. | Solo usuario con permiso especial; motivo, venta/cliente y alcance validados; autorización puntual e idempotente. | Denegado tras emitir/usar; no ampliar ni reutilizar autorización. | Denegado; conservar evidencia de autorización. |
| `payment_promises` | T | Tenant y cliente; permiso de consultar promesas/deuda. | Permiso de crear promesa; una activa por cliente/comercio; fecha y alcance validados. | Modificación/cancelación con permiso especial y autorización individual; eventos y auditoría. | No DELETE físico; vencer/cancelar mediante transición. |
| `payment_promise_receivables` | H/T | Tenant/cliente y alcance de cada obligación vinculada; no exponer sucursales no autorizadas. | Servicio de asociación; promesa y obligación del mismo cliente/comercio. | No reescribir asociaciones tras confirmación; cambios mediante evento/operación autorizada. | No borrar asociaciones históricas. |
| `payment_promise_events` | H/T | Tenant y permiso de consulta de historial de promesas. | Servicio transaccional para cumplimiento/incumplimiento/modificación/cancelación; append-only. | Denegado. | Denegado. |
| `account_statement_exports` | H/T | Permiso específico de estado de cuenta y alcance exacto de sucursales del snapshot; columnas sensibles filtradas. | Generador autorizado; cliente, report_run, corte, filtros y sucursales congelados; idempotencia. | Snapshot inmutable; no cambiar filtros, cliente, corte ni archivo vinculado. | No borrar exportación histórica; artefacto expira por retención separada. |
| `receivables` | B/H | Tenant; sucursal de origen; consolidado por cliente solo con permiso y alcance explícito. | Derivado de venta/documento confirmado por servicio; cliente/venta/sucursal coherentes. | No editar saldo; cambios mediante aplicaciones/ajustes compensatorios. | DELETE denegado si existe historia. |
| `receivable_payments` | B/H | Sucursal receptora y permiso financiero; consolidado requiere permiso. | Servicio de cobro autorizado; online/offline según regla del dominio, caja/fondo y cliente validados. | Confirmado inmutable; corrección por reversión compensatoria. | Denegado tras confirmar. |
| `payment_components` | B/H | Sucursal y permiso de cobros; componente y medio del mismo tenant. | Servicio de cobro; múltiples componentes, suma exacta al pago y medio habilitado. | Denegado tras confirmar; cambios por reversión y nuevo pago. | Denegado. |
| `receivable_applications` | B/H | Permiso financiero y alcance de sucursales de origen y destino; aplicación cruzada requiere ambos. | Servicio transaccional; mismo cliente/comercio, crédito/pago disponible y obligación pendiente; idempotente. | Append-only; reversión por aplicación compensatoria tipada. | Denegado. |
| `customer_credit_ledger` | H/B | Permiso financiero/consolidado; movimientos conservan sucursal y origen; consulta consolidada autorizada. | Solo servicio de crédito/devolución/aplicación; append-only. | Denegado; saldo no editable. | Denegado. |
| `payables` | B | Sucursal de origen; cuenta proveedor consolidada solo con permiso explícito. | Derivado de compra/documento confirmado por servicio; proveedor/tenant/sucursal coherentes. | No editar saldo derivado; aplicaciones y ajustes separados. | DELETE denegado con historia. |
| `supplier_payments` | B/H | Sucursal pagadora autorizada; permiso de pago a proveedor. | Solo flujo online autorizado; proveedor/cuenta/caja/fondo/moneda validados; idempotente. | Confirmado inmutable; reversión por expediente compensatorio. | Denegado tras confirmar. |
| `supplier_payment_components` | B/H | Sucursal pagadora y permiso financiero; medios habilitados. | Servicio de pago; suma igual al pago y caja/fondo del mismo alcance. | Denegado tras confirmar. | Denegado. |
| `supplier_payment_reversals` | B/H | Sucursal pagadora y permiso especial de reversión. | Servicio autorizado; reversión total/parcial dentro de saldo no revertido; idempotente. | Append-only al confirmar; no reescribir pago original. | Denegado. |
| `supplier_payment_reversal_components` | B/H | Sucursal pagadora y permiso financiero; componente original correspondiente. | Servicio de reversión; detalle no supera componente disponible; reintegro solo al confirmarse efectivamente. | Denegado tras confirmar. | Denegado. |
| `payable_applications` | H/T | Tenant/sucursal autorizada y permiso de cuenta corriente proveedor. | Servicio transaccional; pago/crédito/reversión y obligación del mismo comercio/proveedor; límites disponibles. | Append-only; corrección por aplicación compensatoria. | Denegado. |
| `supplier_credit_ledger` | H/T | Permiso financiero y consulta consolidada por proveedor/comercio; sucursal de origen según permiso. | Solo servicio de pagos/devoluciones/aplicaciones; append-only. | Denegado; saldo no editable. | Denegado. |
| `expenses` | T/B | Si scope business: permiso consolidado; si branch: sucursal autorizada; no mezclar ámbitos. | Crear con tenant obligatorio y branch según alcance de fila; permiso de gastos. | Editar borrador; confirmado requiere corrección/ajuste auditado; WITH CHECK valida scope. | Baja lógica de borrador; no borrar gasto confirmado. |
| `expense_payments` | B/H | Sucursal pagadora autorizada y permiso de gastos/pagos. | Servicio de pago; caja/fondo y medios habilitados; idempotencia. | Confirmado inmutable; reversión compensatoria. | Denegado tras confirmar. |
| `expense_allocations` | H/T | Tenant y alcance de sucursal de los destinos; permiso de gastos/consolidación. | Servicio de distribución/prorrateo; append-only al confirmar; suma conciliada. | Denegado tras confirmar; ajuste por nueva asignación compensatoria. | Denegado. |
| `acquisition_cost_allocations` | H/B | Tenant/sucursal y permiso de costos; lectura de capitalización según rol. | Servicio autorizado solo bajo política de capitalización; fuente tipada; evita doble asignación. | Append-only tras confirmar; reversión compensatoria. | Denegado. |

### 14.1 Invariantes del dominio

1. Las autorizaciones por deuda vencida o exceso de crédito son puntuales, con permiso especial, motivo y evidencia; no se heredan ni se reutilizan.
2. Promesas de pago son compromisos de gestión, no movimientos financieros; modificaciones/cancelaciones requieren permisos y eventos separados.
3. Saldos de clientes/proveedores se derivan de obligaciones, pagos, aplicaciones, créditos y compensaciones; no se editan como campos libres.
4. Aplicaciones cruzadas entre sucursales requieren autorización sobre origen y destino y no duplican entradas/salidas de caja.
5. Pagos y componentes confirmados son inmutables; reversiones y reintegros son hechos compensatorios separados.
6. Gastos pueden tener alcance de comercio o sucursal por fila; RLS debe aplicar el alcance explícito, no asumir que toda fila T/B es igual.
7. Estados de cuenta y exportaciones de deuda son información sensible y requieren permiso específico, filtros y sucursales del snapshot.

**Estado:** veinticuatro filas RLS individualizadas para crédito, cuentas corrientes, pagos y gastos. No se generaron policies SQL ni grants, ni se ejecutó PostgreSQL.


## 15. Matriz RLS individual — SaaS, importaciones, archivos, informes, sincronización y seguridad — 20/12/2026

Se individualizan las treinta y cinco entidades restantes: plano de control SaaS, importaciones, archivos, informes, notificaciones, sincronización, alertas y catálogo global de monedas. Se separan las identidades de plataforma/worker de las del runtime tenant.

| Entidad | Ámbito | SELECT | INSERT | UPDATE | DELETE |
|---|---|---|---|---|---|
| `receivable_adjustments` | H/T | Tenant/cliente y permiso de cuenta corriente; consolidado requiere permiso específico. | Servicio de reversión; cliente, obligación y reversión del mismo tenant; UNIQUE por reversión. | Denegado; asiento compensatorio append-only. | Denegado. |
| `subscriptions` | G/H plataforma (asociada a tenant) | Runtime tenant no consulta tabla directamente; API/proyección devuelve solo estado del propio comercio y campos permitidos. | Solo servicio de plataforma/onboarding/contrato; no runtime comercial. | Solo servicio de plataforma; transición atómica con subscription_events. | DELETE denegado; historia contractual conservada. |
| `subscription_periods` | G/H plataforma | Servicio/proyección de plataforma; tenant solo mediante API de su contrato. | Servicio de plataforma; contrato/plan/versionado y tenant coherentes; sin solapamiento. | Denegado para períodos emitidos; corrección mediante evento/ajuste autorizado. | DELETE denegado. |
| `subscription_invoices` | G/H plataforma | Propio comercio mediante API/proyección y permiso de facturación; plataforma por roles segregados. | Servicio de facturación; emisor/serie/número/período validados. | Factura emitida inmutable; corrección por documento compensatorio. | Según retención legal/contable; nunca endpoint tenant. |
| `subscription_payments` | G/H plataforma | Propio contrato por API/proyección; detalles de proveedor solo según permiso de facturación. | Servicio de pagos/webhook verificado o conciliación manual autorizada. | Pago confirmado inmutable; reversión/contracargo como evento compensatorio. | DELETE denegado; retención de plataforma. |
| `subscription_payment_applications` | G/H plataforma | Propio contrato por API/proyección; plataforma con permiso financiero. | Servicio de conciliación; pago/factura mismo tenant/moneda y límites bajo lock. | Append-only; reversión compensatoria. | DELETE denegado. |
| `subscription_events` | G/H plataforma | API/proyección del estado propio; plataforma/auditoría segregada. | Servicio de control; append-only, actor/principal tipado, secuencia/idempotencia. | Denegado. | Denegado. |
| `subscription_notices` | G/X plataforma | Solo servicio de plataforma; tenant no accede directamente, recibe notificación materializada. | Servicio de control; evento/tenant/tipo/destinatario/versión idempotentes. | Worker actualiza estado de materialización de forma monotónica; no reescribir contenido aprobado. | Retención de plataforma; DELETE ordinario denegado. |
| `subscription_access_grants` | G/X plataforma | No exponer grant completo al tenant ni a cliente Android como tabla; API entrega capacidad mínima firmada. | Servicio de plataforma; tenant/contrato/dispositivo vinculado y secuencia server-side. | Revocación/renovación solo por servicio; no extender localmente; máximo 72 h. | DELETE denegado; conservar secuencia y revocación. |
| `subscription_retention_jobs` | G/X plataforma | Workers/operadores de plataforma con propósito asignado; tenant no consulta job interno. | Worker/plataforma crea job con claim/lease y alcance validado. | Solo worker dueño de lease; heartbeat/estado/reintentos idempotentes. | DELETE denegado; retención y auditoría de jobs. |
| `subscription_retention_events` | G/H plataforma | Servicio de plataforma y auditoría; acceso tenant solo por proyección permitida. | Worker/servicio agrega evento append-only con corte, política, hold y resultado. | Denegado. | Denegado; hold legal prevalece. |
| `subscription_adjustments` | G/H plataforma (opcional) | Propio contrato vía API de facturación; plataforma con privilegio financiero. | Servicio autorizado solo si mecanismo de ajuste fue aprobado; referencia/documento/idempotencia. | Ajuste confirmado inmutable; nueva compensación, no reescritura. | DELETE denegado. |
| `subscription_backup_jobs` | G/X (opcional) | Solo identidades de infraestructura/plataforma; nunca runtime comercial. | Worker de backup/restore con job común correlacionado si existe; no duplicar motor. | Solo worker autorizado; ejecución/estado verificable; sin credenciales en filas. | DELETE denegado por API; purga técnica según retención. |
| `import_runs` | X/T | Tenant y usuario solicitante/administrador autorizado; metadatos mínimos del archivo y lote. | API/worker del tenant; actor, sucursal y archivo se resuelven en servidor; vista previa y confirmación explícita. | Worker actualiza estados permitidos; parámetros/mapeo confirmado no se reescriben. | Purga solo por retención aprobada y sin dependencias/hold; nunca endpoint ordinario. |
| `import_rows` | X/T | Tenant y acceso al lote; errores saneados sin datos de otros tenants. | Worker de importación; FK al run; clave idempotente por fila/efecto. | Solo worker durante procesamiento; resultado terminal inmutable. | Purga con lote bajo retención y auditoría; no borrar fila que documenta efecto confirmado. |
| `stored_files` | X/T | Metadatos por tenant y vínculo/propósito autorizado; objeto binario solo mediante servicio de archivos. | Servicio de archivos valida tenant, tamaño, MIME real, hash, propietario y análisis antimalware. | Metadatos/versiones por servicio; object key y tenant no editables por cliente. | Solo proceso de retención tras comprobar referencias, legal hold y dependencias; no DELETE directo. |
| `report_runs` | X/T | Tenant; actor solicitante o permiso administrativo; alcance de sucursales del snapshot. | Generador con contexto confiable; idempotencia, filtros, corte y sucursales congelados. | Worker actualiza estados permitidos; parámetros/snapshot inmutables. | Retención técnica autorizada; auditoría permanece. |
| `report_exports` | X/T | Tenant y permiso vigente de descarga; vínculo a report_run y stored_file del mismo tenant. | Worker de informes; hash/tamaño/archivo verificados antes de ready. | Estado de worker monotónico; artefacto y hash publicados inmutables. | Expirar/revocar por proceso; eliminar objeto solo tras revisar referencias/retención. |
| `notifications` | X/T | Tenant y destinatario inequívoco; solo el destinatario o administrador con permiso específico. | Servicio confiable resuelve evento, tenant y destinatario; idempotencia por origen/tipo/versión. | Estado lógico limitado por servicio; no cambiar destinatario/origen/contenido ya aprobado. | No borrar notificación relevante; purga técnica según retención. |
| `notification_preferences` | T | Propio usuario dentro del tenant; administración ajena solo con permiso explícito. | Usuario/servicio con identidad y relación válida con el tenant; clave tenant/user/channel/event_type. | Propio usuario o administrador autorizado; catálogo canal/evento validado. | DELETE físico denegado salvo retención/purga separada; preferir desactivar. |
| `notification_groups` | T | Tenant y permiso de administración de grupos; no son roles. | Permiso específico de grupos; código único por comercio. | Cambios auditados; no ampliar permisos ni sucursales; baja lógica. | No borrar si tiene asignaciones/historial; desactivar. |
| `notification_group_memberships` | T/H | Tenant y permiso de grupos; solo membresías del mismo comercio. | Servicio de grupos; grupo y business_membership del mismo tenant. | Agregar/revocar mediante evento/transición; revalidar miembro activo al resolver. | No DELETE físico; conservar historia de asignaciones/revocaciones. |
| `notification_deliveries` | X/T | Destinatario y tenant autorizados; no revelar receptores/canales de terceros. | Worker de notificaciones; FK a notification, canal/destino verificados, idempotencia y claim/lease. | Worker actualiza intento/resultado de forma monotónica; webhook firmado e idempotente. | No borrar evidencia relevante de entrega; retención técnica. |
| `business_device_registrations` | X/T | Usuario/membresía del tenant y dispositivo vinculado; alcance del registro. | API de enrolamiento; device global y membership/user deben corresponder al mismo tenant. | Revocar vínculo tenant sin revocar dispositivo global en otros comercios; cambios auditados. | DELETE físico denegado; revocar y conservar historial. |
| `device_sync_cursors` | X/T | Solo dispositivo/membresía registrados y servicio de sincronización; tenant exacto. | Servicio de sync; cursor monotónico por dispositivo/tenant y contrato. | Solo worker/API confiable avanza cursor bajo lock; cliente no retrocede ni salta secuencia. | DELETE denegado; reset mediante operación auditada. |
| `sync_operations` | X/T | Tenant, dispositivo y actor vinculados; payload minimizado y alcance permitido. | API valida dispositivo, membresía, tenant, firma/hash, secuencia e idempotencia. | Transición por worker; resultado terminal no retrocede; no editar payload aceptado. | No borrar operación aplicada/rechazada relevante; retención auditada. |
| `sync_conflicts` | X/T | Tenant/dispositivo/operación y permiso de resolución; datos sensibles mínimos. | Servicio de sincronización al detectar conflicto; referencia a operación y recurso tipado. | Resolución por servicio/usuario autorizado; preservar payload original y decisión. | No borrar conflicto resuelto; retención/anonimización separada. |
| `security_alert_policy_versions` | H/T | Tenant y permiso de administrar/consultar políticas; versión aplicada visible según permiso. | Servicio de publicación; secuencia única por política; conjunto de etapas/asignaciones consistente. | Inmutable después de publicada; corrección mediante nueva versión. | No borrar versión referenciada por alerta/ejecución. |
| `security_alert_escalation_stages` | H/T | Tenant y permiso de administración de política/versiones. | Servicio de publicación atómica de versión; orden único por versión. | Inmutable tras publicar; no cambiar etapa de ejecuciones históricas. | No borrar etapa referenciada. |
| `security_alert_recipient_assignments` | T | Tenant y permiso de administrar destinatarios; destino tipado y visible solo a responsables. | Servicio/API; exactamente un destino entre usuario/membresía, rol o grupo; CHECK XOR y FK compuestas. | Cambios auditados; ejecuciones existentes conservan snapshot de destinatario/procedencia. | Retirar/desactivar; no borrar asignación referenciada por ejecuciones. |
| `security_alert_escalation_runs` | X/T | Tenant y servicio/usuario con permiso de revisar escalamiento. | Worker con claim/lease; alerta, versión y etapa coherentes; ordinal/idempotencia. | Worker dueño del lease actualiza estado monotónico; no doble ejecución. | No borrar evidencia de ejecución. |
| `security_alert_escalation_recipients` | H/T | Tenant y permiso de revisión; snapshot de usuario/canal/procedencia. | Worker al resolver destinatarios; una entrega efectiva por usuario/canal conservando procedencias. | Append-only; cambios de grupos/membresías no reescriben snapshot. | Denegado. |
| `security_alert_preventions` | X/T | Tenant y permiso de consulta de alertas preventivas. | Worker/regla autorizada; episodio tenant-safe y política/versiones coherentes. | Transición de estado solo por servicio/operación auditada; recurrencia crea episodio nuevo. | No borrar; conservar historia. |
| `security_alert_prevention_events` | H/T | Tenant y permiso de auditoría/alertas preventivas. | Servicio de prevención; append-only, secuencia/idempotencia por episodio y actor tipado. | Denegado. | Denegado. |
| `currency_definitions` | G | Catálogo global de lectura mínima; sin contexto tenant. | Solo plataforma/migración desde catálogo autoritativo versionado. | Solo plataforma/migración con procedencia/vigencia; no cambiar significado histórico. | DELETE denegado si está referenciada; desactivar/versionar. |

### 15.1 Invariantes del dominio

1. Las tablas G/H/G/X de control SaaS, recuperación y catálogo global no reciben RLS tenant genérica ni tenant ficticio; el acceso se limita por servicios/roles de plataforma.
2. El estado contractual es independiente de la restauración del tenant; un backup restaurado no reactiva suscripción, membresía, dispositivo ni grant.
3. Las importaciones registran trazabilidad, no duplican entidades de negocio; confirmar efectos requiere idempotencia por lote/fila.
4. Los archivos son privados; metadatos no autorizan descarga y object key no es credencial. Purga comprueba todas las referencias y holds.
5. Informes/exportaciones fijan actor, filtros, corte y sucursales; descarga e impresión revalidan permiso vigente.
6. Notificación y entrega son entidades/ciclos separados; preferencias y grupos no conceden permisos ni amplían alcance.
7. La sincronización valida dispositivo, tenant, membresía, secuencia e idempotencia; el reloj del dispositivo no determina aceptación contractual.
8. Las versiones de políticas y destinatarios de alertas son snapshots; los workers usan claim/lease e identidad de servicio registrada.
9. `currency_definitions` es G, sin tenant; las monedas históricas no se reinterpretan desde configuración actual.

**Estado:** treinta y cinco filas RLS individualizadas para SaaS y operación técnica. No se generaron policies SQL ni grants, ni se ejecutó PostgreSQL.


## 21. Antecedente: límite de autenticidad de GUC (decisión posteriormente cerrada)

La GUC establecida con SET LOCAL evita persistencia entre transacciones, pero no autentica el valor frente a SQL arbitrario ejecutado como runtime. La fixture sintética 03_guc_spoof_boundary.sql demuestra este límite.

La pregunta de amenaza que aparecía en esta sección fue resuelta en la sección 22: el responsable adoptó como requisito resistir SQL arbitrario bajo runtime mientras la API permanezca no comprometida. Por ello, la GUC simple queda descartada como única barrera. La sección 21 se conserva como antecedente histórico; la decisión vigente y el plan de prototipo prevalecen.


## 22. Decisión vinculante sobre la confianza del contexto RLS

El responsable del producto adoptó el requisito de que el aislamiento PostgreSQL resista SQL arbitrario/inyección bajo la credencial común de runtime, mientras el proceso/host de API permanezca no comprometido. Por tanto:

- La GUC simple (`SET LOCAL` con claims modificables por runtime) queda descartada como única barrera cross-tenant.
- La primera candidata concreta será B1 (HMAC-SHA-256 con `pgcrypto`), vinculada a backend PID y transaction ID; se prototipará y comparará con B2 asimétrica solo si hay extensión aceptable y con principales/credenciales separados por tenant (C).
- No se autoriza inferir que un JWT estándar queda validado automáticamente en PostgreSQL ni implementar criptografía propia.
- La verificación debe fallar cerrada, proteger claves frente a SQL runtime ordinario y usar funciones/ACL de privilegio mínimo.
- B1 solo puede avanzar si se dispone de una comparación MAC constant-time, de longitud fija, mantenida y soportada; no se asume que igualdad bytea/SQL cumpla esa propiedad.
- La decisión no selecciona custodia de claves, proveedor, algoritmo definitivo ni implementación final.
- M06 continúa bloqueado hasta pruebas negativas reproducibles con roles reales y esquema físico representativo.

Documento rector: `DECISION_ARQUITECTURA_CONTEXTO_RLS_AUTENTICADO.md`. Contrato técnico pre-DDL: `CONTRATO_VERIFICADOR_CONTEXTO_HMAC_RLS_PRE_DDL.md`.


## 7. Requisito adicional de identidad de membresía y sucursal — 21/12/2026

La variante C1 (un login por tenant+sucursal) no representa usuarios diferentes de una misma sucursal. No debe considerarse suficiente para aplicar permisos de membresía en DB ante SQL arbitrario. Se incorpora como candidato C1b un principal fijo por `(business_id, membership_id, branch_id)`, mapeado desde `session_user` a un registro protegido. La API sigue autenticando y autorizando; PostgreSQL debe volver a comprobar tenant, membresía, permiso requerido y branch cuando el threat model exija resistencia a SQL arbitrario.

Reglas:
1. El principal no puede cambiar tenant, membership ni branch mediante GUC, parámetros, `SET ROLE` o `current_user`.
2. El mapeo principal→tenant/membresía/sucursal no es modificable por runtime.
3. Cada policy debe combinar tenant exacto, estado de membresía, permiso de la acción y scope branch.
4. Las entidades T son compartidas dentro del tenant, pero no quedan abiertas a toda membresía: requieren permiso de DB y grants/columnas acordes.
5. Las entidades B y los eventos H/B exigen coincidencia con la sucursal fija. Los históricos heredan el scope de la fuente.
6. Las entidades mixtas T/B y T/H/B requieren discriminador explícito e inmutable o separación de proyecciones/filas por alcance.
7. Los procesos de plataforma, backups, restauración, workers y soporte JIT usan identidades separadas, nunca el principal comercial.
8. Las operaciones entre sucursales deben coordinar extremos con principals acotados; no conceder un rol runtime global.
9. La revocación de membresía, rol, permiso o sucursal debe afectar sesiones abiertas dentro de un SLA definido; no depender de una caché indefinida.
10. El uso de funciones auxiliares privilegiadas queda sujeto a gate específico de SECURITY DEFINER, propietario, search_path, ACL, PUBLIC EXECUTE y pruebas de escape.

La matriz de diseño y el apéndice nominal de 202 entidades están en `MATRIZ_SCOPE_SUCURSAL_IDENTIDAD_MEMBRESIA_RLS_2026-12-21.md`.

### 7.1 Diferencias entre diccionario y matriz RLS

El crosswalk automatizado comparó las 202 filas del diccionario y las 202 filas de esta matriz. Se revisaron y conciliaron las 26 diferencias iniciales: **202/202 etiquetas coincidentes, cero diferencias restantes**. Las decisiones se documentan en la sección 13 de `MATRIZ_SCOPE_SUCURSAL_IDENTIDAD_MEMBRESIA_RLS_2026-12-21.md`. La coincidencia documental no sustituye validación de columnas, claves, grants ni pruebas PostgreSQL.

**Estado:** C1b es candidato documental, no aprobado. No se crearon principals, roles, grants ni policies; no se ejecutó PostgreSQL. M06 sigue bloqueado.


### 7.2 Autorización de acciones y columnas por membresía

La matriz de filas no es suficiente para representar todos los permisos comerciales. La alternativa C1b requiere que el principal identifique una membresía concreta y que las policies/grants apliquen el permiso canónico de la acción. RLS controla filas, no columnas; costos, márgenes, datos personales/contacto, fondos y auditoría necesitan grants por columna, vistas seguras o separación física. La API continúa autorizando cada operación, pero la DB debe impedir que SQL arbitrario bajo una membresía sin permiso lea o escriba directamente los objetos protegidos.

El mapa tabla/acción→permiso debe ser cerrado, versionado y conciliado con el catálogo de permisos. No hay comodines, elevación por prefijos ni herencia implícita de escritura desde lectura. Los permisos platform.* quedan fuera de roles tenant. Funciones auxiliares SECURITY DEFINER, si fueran necesarias, tienen gates de owner, search_path, ACL, EXECUTE de PUBLIC y pruebas de escape.

Pruebas adicionales P-A…P-L y especificación lógica: `ESPECIFICACION_AUTORIZACION_DB_C1B_MEMBRESIA_SUCURSAL_PRE_DDL_2026-12-21.md`. No se implementó este mecanismo ni se ejecutó PostgreSQL.
