# Revisión física relacional — pedidos, reservas, catálogo online, entregas, combos y producción

**Fecha:** 17 de diciembre de 2026.  
**Estado:** revisión documental de cierre físico previo al DDL; requiere validación técnica y cierre de pendientes.  
**Base auditada:** matriz maestra e inventario RLS de 193 entidades, matriz relacional, modelo de datos, reglas operativas y diccionarios físicos vigentes de catálogo, inventario y ventas.  
**Alcance:** publicación del catálogo, pedidos web, propuestas parciales, reservas, entregas, conversión a ventas, cargos de envío, recetas, producción, combos, RLS y coexistencia con ventas offline.  
**No es:** DDL ejecutable, migración, backend, API, worker, catálogo web implementado ni prueba PostgreSQL.

## 1. Dictamen ejecutivo

La matriz maestra ya contiene las entidades necesarias para el alcance revisado: `catalog_settings`, `catalog_products`, `catalog_product_media`, `web_orders`, `web_order_items`, `web_order_events`, `order_partial_proposals`, `order_deliveries`, `order_delivery_items`, `delivery_sales`, `order_shipping_charges`, `order_shipping_allocations`, `stock_reservations`, `stock_reservation_items`, `stock_reservation_events`, `recipes`, `recipe_items`, `production_orders`, `production_consumptions`, `production_outputs`, `combos` y `combo_items`.

**No se agrega ninguna entidad. El inventario permanece en 193 entidades.** La revisión precisa claves candidatas, referencias compuestas, restricciones declarativas y transaccionales, límites de autorización y pruebas necesarias antes del DDL.

Se detecta una carencia documental concreta: los módulos de pedidos, catálogo, entregas y producción están descritos funcionalmente y enumerados en la matriz maestra, pero no cuentan con un diccionario físico de dominio equivalente a los de inventario, ventas y catálogo/precios. Este documento cierra el contrato relacional mínimo y deja explícito qué columnas y constraints deben concretarse en el futuro diccionario físico, sin fingir que ya existen.

## 2. Reglas globales aplicables

1. Toda relación entre filas del mismo comercio debe incluir `business_id` en la FK, incluso si el identificador UUID es globalmente único.
2. Toda relación operativa de sucursal debe validar conjuntamente `business_id` y `branch_id`. Una sucursal asignada a un pedido, entrega o producción debe pertenecer al mismo comercio.
3. Una FK válida no concede autorización: cada operación exige membresía activa, permiso atómico, alcance de sucursal, estado SaaS y transición válida.
4. Las referencias a actor humano deben identificar una membresía del mismo comercio; los procesos automáticos deben registrarse como actor de sistema tipado, no mediante una membresía ficticia.
5. Se prohíben referencias polimórficas sin integridad física para fuentes de reservas, actores, documentos, ventas y movimientos. Usar FK tipadas y CHECK de exclusión.
6. Los snapshots comerciales e históricos no se actualizan por cambios posteriores del catálogo, cliente, precio, receta, combo o tarifa.
7. Los documentos confirmados y eventos históricos son append-only. Las correcciones se realizan por eventos compensatorios vinculados.
8. Las operaciones que alteran conjuntamente pedido, reserva, inventario, venta y cargo financiero se ejecutan en transacciones indivisibles, con bloqueo determinista e idempotencia.
9. Las cantidades se expresan en unidad base normalizada con precisión NUMERIC; las conversiones y factores aplicados se conservan como snapshot.
10. Ningún dato enviado por un navegador, cliente o dispositivo determina por sí solo tenant, sucursal, actor, precio final, saldo, disponibilidad, estado o autorización.

## 3. Catálogo online y publicación explícita

### 3.1 `catalog_settings`

- Una fila por comercio: PK o UNIQUE `business_id`; FK a `businesses`.
- Activación/desactivación, identidad pública, modalidades habilitadas y parámetros comerciales pertenecen al comercio.
- Desactivar el catálogo impide nuevas consultas públicas y nuevos pedidos; no elimina publicaciones históricas ni pedidos existentes.
- La desactivación no cancela ni modifica pedidos abiertos. Su tratamiento debe continuar en el panel interno.
- La configuración pública se expone mediante una proyección/servicio público limitado; no se habilita lectura anónima general de tablas tenant.

### 3.2 `catalog_products` y `catalog_product_media`

- `catalog_products`: FK compuesta a producto del mismo comercio; UNIQUE `(business_id,product_id)`. La presencia de esta fila representa publicación explícita; no se publica automáticamente todo el maestro.
- Debe distinguir producto habilitado internamente, publicación, visibilidad y disponibilidad para pedidos. La baja/despublicación no borra pedidos históricos.
- `catalog_product_media`: FK compuesta a publicación y a `stored_files` del mismo tenant. El archivo debe tener propietario tipado compatible con la publicación; no basta almacenar un object key ni confiar en la ruta.
- Orden editorial único por publicación cuando corresponda; metadatos y medios se consultan solo a través del catálogo público autorizado.
- El acceso público nunca debe permitir enumerar archivos privados, obtener URLs permanentes ni consultar costos, stock interno, clientes u otros datos del tenant.

## 4. Pedidos web

### 4.1 `web_orders`

- PK `id`; UNIQUE `(business_id,id)`; UNIQUE `(business_id,idempotency_key)` para la recepción/creación del pedido.
- FK tenant-safe opcional a `clients`; si el pedido es de invitado, conservar contacto y dirección como snapshot minimizado, sin inventar una ficha de cliente.
- Modalidad controlada: retiro o envío. La sucursal puede ser inicialmente NULL cuando aún no se asignó el cumplimiento; para retiro debe quedar identificada antes de aceptar; para envío debe quedar asignada antes de reservar o crear una entrega.
- Si existe `branch_id`, FK compuesta a `branches`; el cambio de sucursal posterior a la aceptación requiere una transición explícita y auditada, antes de generar efectos, o un flujo de reasignación que preserve el historial.
- Dirección, contacto, instrucciones y condiciones de entrega son snapshots del pedido; no se reconstruyen desde la ficha actual del cliente.
- El pedido no es venta, no genera cobro ni movimiento de stock por el mero envío o aceptación.
- Estados permitidos según flujo acordado: recibido, en revisión, aceptado, rechazado, preparando, listo para retirar, en camino, entregado y cancelado. Las transiciones dependen de modalidad y estado previo; CHECK de estado no sustituye validación transaccional de transición.
- Rechazo/cancelación conserva motivo, actor/origen y fecha. No se borra físicamente un pedido recibido.

### 4.2 `web_order_items`

- FK compuesta a pedido y a producto/presentación/unidad del mismo tenant.
- UNIQUE `(business_id,web_order_id,line_number)`; no se permite duplicar el número de renglón.
- Snapshot obligatorio: nombre/código, presentación, unidad, factor de conversión, cantidad solicitada, precio unitario, descuentos/importes mostrados y moneda; conservar cantidades originales y normalizadas.
- Cantidad positiva; precio e importes no negativos salvo regla comercial expresamente aprobada.
- La suma de cantidades atendidas, canceladas y pendientes debe reconciliar con la cantidad aceptada/acordada. No se debe sobrescribir la cantidad originalmente solicitada.
- Los renglones no se eliminan después de enviar el pedido; correcciones mediante eventos/propuestas con historial.

### 4.3 `web_order_events`

- FK compuesta al pedido; UNIQUE por comercio e idempotency key del evento.
- Historial append-only con estado anterior/nuevo, actor, origen, instante servidor, motivo y correlación.
- Actor humano: FK a membresía del mismo tenant. Actor automático: referencia tipada al proceso/servicio; CHECK garantiza exactamente una modalidad de actor.
- El estado proyectado de la cabecera y el evento se actualizan/insertan en la misma transacción.
- La transición debe comparar estado esperado/versionado de la cabecera para evitar que dos operadores confirmen o cancelen simultáneamente.
- Respuestas del cliente a una propuesta deben conservar origen verificable y correlación con la propuesta; no simular un usuario interno.

### 4.4 `order_partial_proposals`

- Cada propuesta se vincula al pedido y a los renglones originales del mismo pedido mediante FK compuestas.
- Debe poder reconstruirse un conjunto de propuesta, su versión, vencimiento, cantidades ofrecidas por renglón y respuesta expresa del cliente.
- Una fila por renglón propuesto puede compartir un identificador de propuesta/grupo; la unicidad debe impedir duplicar el mismo renglón dentro de una misma propuesta.
- Cantidad ofrecida > 0 y no superior a la solicitada; la aceptación no puede exceder la oferta ni duplicar cantidades ya comprometidas por otras propuestas aceptadas.
- Propuesta y respuesta son históricas: una nueva oferta no sobrescribe la anterior. Aceptación/rechazo del cliente registra fecha, canal/origen y evidencia disponible.
- No crear una entrega ni una venta hasta que exista aceptación expresa de la propuesta aplicable.

## 5. Reservas de stock vinculadas a pedidos

### 5.1 `stock_reservations`, `stock_reservation_items`, `stock_reservation_events`

- La reserva es opcional y solo se crea por decisión explícita del comercio al aceptar el pedido; no nace al recibir el carrito.
- Para reservas originadas en pedidos, usar FK tipada a `web_orders`; no una pareja polimórfica `source_type/source_id`. Si se conserva también reserva por venta, debe tener FK tipada separada y CHECK que permita exactamente un origen.
- Cabecera: UNIQUE `(business_id,id)`, idempotencia por comercio y FK a pedido/sucursal/membresía confirmadora.
- Detalle: FK compuesta a reserva, pedido/renglón, producto y sucursal; UNIQUE que impida repetir el mismo renglón dentro de la reserva. Cantidades reservadas positivas en unidad base.
- Reserva parcial permitida. La cantidad reservada no supera la cantidad pendiente aceptada del renglón ni la disponibilidad calculada al confirmar.
- La disponibilidad es `on_hand_quantity - reserved_quantity`; no confundir reserva con movimiento físico ni con stock en tránsito.
- La reserva tiene vencimiento predeterminado de 48 horas, configurable por comercio y uniforme entre sucursales. Renovación exige confirmación del cliente y registra actor, instante servidor, vencimiento anterior/nuevo y evidencia.
- Los eventos de reserva son append-only e idempotentes: creada, incrementada/reducida si se autoriza, renovada, consumida, liberada, expirada o compensada.
- La expiración es ejecutada por servidor con claim/lease e idempotencia. No cambia por sí sola el estado del pedido ni lo cancela.
- Consumo, liberación y expiración actualizan la proyección de reserva y su evento en la misma transacción. No permitir doble consumo, doble liberación ni saldo reservado negativo.
- Bloquear las filas de saldo producto/sucursal en orden determinista; comprobar nuevamente disponibilidad y cantidades del pedido bajo bloqueo. Las restricciones agregadas requieren servicio transaccional/constraint trigger, no un CHECK aislado.

### 5.2 Integración con inventario y ventas

- Reservar no crea `inventory_movements` ni `product_cost_events`.
- Al convertir una entrega en venta, consumir la reserva correspondiente y registrar la salida de inventario exactamente una vez en una misma transacción lógica.
- Al consumir una reserva, disminuir simultáneamente stock físico por la venta y stock reservado por el consumo; no descontar dos veces la disponibilidad.
- Si se cancela o expira el remanente, liberar la reserva sin movimiento físico.
- Sin reserva previa, la entrega/venta aplica la política de disponibilidad y stock negativo del comercio.
- Las reservas activas reducen la disponibilidad que se ofrece a ventas ordinarias, incluidas ventas offline al sincronizar. La política de stock negativo se evalúa contra el saldo disponible neto de reservas, no contra stock físico bruto.
- Las ventas offline no crean, renuevan ni consumen reservas. El servidor revalida stock y reservas vigentes al sincronizar según la política aprobada; si el bloqueo está activo y no alcanza el disponible, la operación queda en revisión/rechazada sin efectos parciales.

## 6. Entregas parciales y conversión a ventas

### 6.1 `order_deliveries` y `order_delivery_items`

- `order_deliveries`: FK compuesta al pedido, sucursal y membresía responsable; una entrega pertenece a un único comercio y una sucursal de cumplimiento.
- La sucursal de entrega debe coincidir con la sucursal de reserva consumida y con la sucursal de la venta resultante. Cualquier excepción requiere reasignación previa, explícita y auditada.
- Idempotencia por comercio y clave de comando; número/ordinal único por pedido.
- `order_delivery_items`: FK compuesta a entrega y renglón del pedido; UNIQUE por entrega+renglón.
- La cantidad entregada es positiva, en unidad base, no supera la cantidad aceptada pendiente ni la reservada disponible para esa entrega.
- La suma de entregas confirmadas por renglón no supera cantidad aceptada; la suma de entregado + cancelado no supera aceptado. Control agregado bajo bloqueo del pedido/renglón.
- La confirmación de entrega y sus detalles son inmutables. Corrección por reversión/compensación.
- El pedido pasa a entregado solo cuando no quedan cantidades pendientes, o cuando el remanente se canceló explícitamente; no basta con que exista una entrega.

### 6.2 `delivery_sales`

- Relación explícita entre entrega y venta, tenant-safe y sucursal-safe.
- UNIQUE `(business_id,delivery_id)`: una entrega origina como máximo una venta; una venta no puede vincularse accidentalmente a entregas de otros pedidos/comercios.
- FK compuesta a `order_deliveries` y `sales` validando `business_id` y `branch_id`; la venta debe contener solo los renglones/cantidades de esa entrega.
- Insertar relación, venta, efectos de inventario/costo, consumo de reserva y efectos financieros iniciales en la transacción definida para conversión; no dejar una venta huérfana o una entrega convertida parcialmente.
- Reintentar conversión devuelve la venta existente y sus efectos, sin crear otra venta, cobro, movimiento ni puntos.
- La venta mantiene sus snapshots propios y referencia al pedido/entrega; el pedido no sustituye al documento de venta.
- Cada entrega parcial puede producir una venta independiente; el cobro puede ser total o parcial según el modelo general de cobros.

## 7. Cargos y distribución del envío

### 7.1 `order_shipping_charges`

- FK compuesta a pedido y, cuando corresponda, entrega; snapshot de modalidad, zona, tarifa, mínimo, moneda y regla/version aplicada.
- No mezclar el costo de envío con el subtotal de productos ni duplicarlo automáticamente en cada venta parcial.
- La tarifa se fija en el momento definido por el flujo comercial y se conserva aunque cambie la configuración.
- Si existe un cargo por pedido, su unicidad debe impedir cargos base duplicados; cargos adicionales requieren tipo/ordinal explícito e idempotencia.

### 7.2 `order_shipping_allocations`

- FK compuestas a cargo, entrega y venta asociada, con coincidencia de tenant y sucursal.
- Una asignación no puede superar el saldo no asignado del cargo; sumatoria bajo bloqueo transaccional.
- UNIQUE por cargo+entrega y cargo+venta según el modelo elegido; reintentos no duplican asignación.
- La suma de asignaciones más remanente no asignado debe reconciliar exactamente con el cargo, respetando la precisión/moneda y el redondeo definido.
- El criterio de distribución entre entregas parciales aún requiere decisión funcional: no asumir reparto proporcional, cargo completo en primera entrega ni cobro repetido. Este punto bloquea el cierre final de los constraints de asignación.

## 8. Recetas y producción

### 8.1 `recipes` y `recipe_items`

- Receta versionada dentro del comercio. Puede representarse cada versión como una fila de `recipes` con clave lógica estable y número de versión; UNIQUE `(business_id,recipe_code,version_number)`.
- Las versiones publicadas son inmutables. Una modificación crea una nueva versión, no actualiza componentes usados por órdenes históricas.
- `recipe_items`: FK compuesta a receta versión, producto/ingrediente y unidad de medida; cantidades positivas y factor de conversión snapshot.
- La receta define producto resultante, rendimiento esperado y unidad base; la versión aplicada se conserva en cada orden.
- Impedir ciclos de recetas (producto resultante usado directa o indirectamente como ingrediente) mediante validación transaccional/servicio y prueba de grafo; un CHECK no alcanza.

### 8.2 `production_orders`

- FK compuesta a sucursal, receta/version exacta, producto resultante y membresías creadora/confirmadora.
- UNIQUE por comercio e idempotency key de la orden/ejecución.
- Toda orden pertenece a una sola sucursal. Los componentes y el producto elaborado deben tener configuración válida en esa misma sucursal.
- Snapshot de receta, versión, rendimiento, cantidades objetivo, método de costeo y costos unitarios usados.
- Estados y transiciones controlados; borrador puede editarse con control de versión. Orden confirmada es histórica y no se reescribe.
- Producción parcial debe poder registrar ejecuciones/batches diferenciados dentro de la orden sin duplicar consumos ni salidas; cada batch tiene ordinal o clave idempotente estable.

### 8.3 `production_consumptions` y `production_outputs`

- Cada consumo referencia orden, renglón de receta/version, producto ingrediente, unidad, cantidad efectivamente consumida y movimiento de inventario fuente.
- Cada salida referencia orden, producto terminado, cantidad producida y movimiento de inventario fuente.
- FK compuestas validan tenant, sucursal, orden, producto y movimiento; el movimiento debe apuntar al detalle correspondiente mediante su FK tipada `production_consumption_id` o `production_output_id`.
- Evitar FK circular: el ledger `inventory_movements` referencia el detalle de consumo/salida; el detalle puede referenciar el movimiento solo si la FK/constraint no crea inserción imposible. Preferir inserción coordinada diferible o referencia unidireccional más UNIQUE en el movimiento.
- Consumo negativo y salida positiva; ambas se confirman junto con sus eventos de costo en una transacción atómica.
- Registrar mermas/desperdicios como cantidades y motivos dentro del contrato de consumo/salida, diferenciándolos del rendimiento vendible; no ocultarlos en una diferencia de stock sin fuente.
- Los costos de salida se calculan con la política vigente del comercio y los snapshots de costo de ingredientes. No se cambia retroactivamente el costo de una orden confirmada.
- Una reversión debe compensar todos los consumos, salidas y costos relacionados sin borrar la orden original.

## 9. Combos comerciales

- `combos` versionado por comercio; UNIQUE `(business_id,combo_code,version_number)`; versiones aplicadas a ventas inmutables.
- `combo_items` FK compuesta a combo/version y producto/presentación del mismo tenant; cantidades positivas, unidad y factor snapshot.
- La venta conserva snapshot de nombre, precio propio del combo, versión y composición vigente al momento de confirmación.
- La matriz actual no resuelve por completo si el combo descuenta inventario como producto terminado independiente o descompone sus componentes al vender. **Pendiente funcional bloqueante:** definir el modelo de stock del combo y su relación con recetas/producción antes del DDL de venta e inventario.
- No permitir que un combo cambie su composición histórica al editar la versión actual. Validar que no existan referencias circulares entre combos si se admite incluir combos como componentes.

## 10. RLS, acceso público y permisos

- Tablas tenant-scoped aplican RLS forzado y contexto de tenant confiable. Tablas B/H heredan además alcance de sucursal.
- Los pedidos recién recibidos pueden carecer de sucursal final: se mantienen tenant-scoped hasta asignación. No conceden visibilidad a todas las sucursales por tener `branch_id NULL`.
- El endpoint público de catálogo/pedidos usa servicio/proyección de superficie mínima, limitación de tasa y validación de datos. No se habilita SELECT/INSERT anónimo directo sobre tablas internas.
- El envío público del pedido debe producir un registro tenant-scoped con identificador opaco no enumerable y protección antiabuso; el identificador público no sustituye autenticación/autorización de panel.
- Los medios privados requieren autorización del objeto propietario y URL firmada corta o proxy; el object key nunca es autorización.
- Consulta/gestión de pedidos, asignación de sucursal, aceptación/rechazo, propuestas parciales, reservas, preparación, entrega, conversión a venta, administración de tarifas, recetas, producción y combos requieren permisos diferenciados y alcance por sucursal.
- Los procesos de expiración de reservas y otras tareas programadas usan workers con claim/lease, contexto tenant recuperado de trabajo confiable, autorización de servicio acotada e idempotencia; nunca BYPASSRLS global.
- Grupos de notificación, links públicos y códigos de pedido no conceden permisos ni acceso a datos financieros.

## 11. Integración con sincronización offline

- En Android v1, pedidos del catálogo, aceptación de propuestas, reservas, entregas, producción y publicación del catálogo son operaciones online; no se incorporan a la cola offline aprobada.
- Las ventas y cobros offline mantienen su alcance actual y no crean ni consumen reservas de pedidos.
- Al sincronizar una venta offline, el servidor revalida membresía, permiso, sucursal, suscripción, política de stock y disponibilidad neta de reservas activas, con bloqueo de saldo.
- Si el comercio permite stock negativo, se aplica la política aprobada y se conserva el snapshot offline. Si lo bloquea, no se confirma parcialmente una venta que invada stock reservado.
- La respuesta de sincronización debe identificar operación original, resultado, motivo, versión de política y efectos confirmados; reintentos devuelven el mismo resultado idempotente.
- Los cambios de permisos, desactivación de sucursal y suspensión SaaS se validan con las reglas temporales ya aprobadas; no se confía en el reloj local.
- No hay sincronización offline de pedidos web porque su creación y confirmación ocurren online en el servidor.

## 12. Hallazgos y acciones de cierre

| ID | Hallazgo | Acción previa al DDL | Prioridad |
|---|---|---|---|
| PED-01 | No existe diccionario físico específico del dominio | Crear diccionario físico con columnas, tipos, PK, FK, UNIQUE, CHECK e índices | Alta |
| PED-02 | `web_orders` admite ámbito inicial sin sucursal, pero el inventario no define cómo RLS evita acceso amplio | Formalizar fila tenant-scoped con sucursal nullable y reglas de asignación/visibilidad | Alta |
| PED-03 | Actor humano/sistema y respuesta externa no están completamente tipados | Definir FK/columnas separadas y CHECK de exclusión | Alta |
| PED-04 | `order_partial_proposals` no precisa la granularidad de propuesta y sus renglones | Definir grupo/versionado y unicidad por renglón, respuesta y aceptación | Alta |
| PED-05 | Fuentes de reservas pueden quedar polimórficas | FK tipadas a pedido/venta y CHECK exactamente una fuente | Crítica |
| PED-06 | Reserva/entrega/venta requiere control agregado concurrente | Bloqueo determinista, constraints/trigger y transacción única | Crítica |
| PED-07 | Cardinalidad y compatibilidad sucursal entre entrega y venta no están cerradas | FK compuesta tenant+sucursal y UNIQUE por entrega | Crítica |
| PED-08 | Asignación del cargo de envío entre entregas parciales está pendiente | Aprobar algoritmo de asignación y redondeo | Alta |
| PED-09 | Versionado de receta/combos no tiene claves candidatas explícitas | Versiones inmutables con clave lógica y número único | Alta |
| PED-10 | El ciclo de referencias entre detalles de producción y ledger puede crear inserción circular | Elegir relación unidireccional o FK diferible probada | Crítica |
| PED-11 | El tratamiento de stock de combos no está decidido | Definir SKU/stock terminado versus descomposición de componentes | Crítica |
| PED-12 | Acceso público al catálogo debe separarse de RLS interna | Proyección/servicio público mínimo, rate limit y pruebas anónimas | Crítica |
| PED-13 | Ventas offline deben respetar reservas online | Revalidar disponibilidad neta bajo bloqueo en sincronización | Crítica |
| PED-14 | Expiración/renovación de reservas necesita worker confiable | Claim/lease, reloj servidor, idempotencia y auditoría | Alta |
| PED-15 | Desactivar catálogo no debe borrar ni cancelar pedidos abiertos | Regla de ciclo de vida y prueba de continuidad | Media |
| PED-16 | Sumas de entregas, reservas, propuestas y asignaciones son agregadas | Constraint triggers/serialización y pruebas concurrentes | Crítica |

## 13. Casos de aceptación mínimos

1. Un pedido de un comercio no puede referenciar cliente, producto, presentación, archivo o sucursal de otro comercio.
2. Un pedido recibido sin sucursal final solo es visible en la bandeja tenant autorizada; no se interpreta como acceso a todas las sucursales.
3. Un pedido de retiro no puede aceptarse sin sucursal; un pedido de envío no puede reservar ni entregarse sin sucursal de cumplimiento asignada.
4. Cambiar nombre, precio, presentación o contacto después del envío no altera snapshots del pedido.
5. Desactivar el catálogo impide pedidos nuevos, pero conserva y permite gestionar pedidos anteriores.
6. Dos operadores no pueden aceptar/rechazar/cancelar concurrentemente el mismo estado de pedido.
7. Dos propuestas parciales no pueden comprometer acumuladamente más cantidad que la aceptada por el cliente.
8. Un pedido recibido no crea reserva ni movimiento de stock.
9. Una reserva confirmada no supera disponibilidad neta bajo concurrencia de ventas y otras reservas.
10. Una reserva expirada libera solo su remanente y no cancela el pedido.
11. Renovar requiere confirmación del cliente; un reintento no extiende dos veces el vencimiento.
12. La liberación/consumo/expiración repetida no altera dos veces el saldo reservado.
13. Una entrega no supera cantidad aceptada pendiente y la suma de entregas no supera el total aceptado.
14. Una entrega no puede vincularse a venta de otra sucursal o comercio.
15. Reintentar conversión de una entrega devuelve la venta previa, sin duplicar stock, costo, cobro ni puntos.
16. Una venta parcial solo contiene cantidades efectivamente entregadas en esa entrega.
17. El cargo de envío no se duplica al crear varias ventas parciales.
18. Un pedido cancelado/rechazado conserva snapshots, motivo e historial.
19. Una receta aplicada conserva versión y composición aunque se publique una versión nueva.
20. Una producción de una sucursal no consume ingredientes de otra sucursal.
21. Consumos, salidas, costos y movimientos de una producción se confirman todos o ninguno.
22. Un reintento de producción no duplica consumos ni producto terminado.
23. Una reversión de producción compensa consumos, salidas y costos sin borrar el original.
24. Un combo vendido conserva precio y composición de su versión; no cambia al editar el catálogo.
25. No se permite confirmar el DDL de combos hasta resolver su tratamiento de stock.
26. Un usuario anónimo no puede consultar tablas tenant ni archivos privados por UUID/object key.
27. Un usuario de otro tenant no puede enumerar pedidos ni consultar sus snapshots.
28. Un usuario sin permiso o sin alcance de sucursal no puede aceptar, reservar, preparar, entregar ni producir.
29. Una venta offline sincronizada no consume cantidades reservadas para pedidos; si el stock negativo está bloqueado, respeta el disponible neto.
30. Un worker de expiración no puede modificar reservas de otro tenant ni liberar dos veces.
31. Un proceso público repetido con la misma clave no crea pedidos duplicados.
32. Toda transición sensible conserva actor/origen, timestamp servidor, correlación e idempotencia.

## 14. Pendientes que permanecen abiertos

- Diccionario físico completo de pedidos/catálogo/entregas/producción con columnas y constraints definitivas.
- Algoritmo de distribución del cargo de envío entre entregas parciales.
- Política de stock de combos (producto terminado o descomposición de componentes).
- Detalle de identidad/verificación del cliente externo y retención de datos de contacto.
- Catálogo de estados/transiciones excepcionales y permisos atómicos finales.
- Algoritmo de costos de producción y tratamiento de mermas/rendimientos.
- Proveedor/arquitectura del endpoint público, protección antiabuso y entrega de medios.
- DDL, triggers, RLS SQL, índices definitivos, workers y pruebas PostgreSQL concurrentes.

**Resultado:** la revisión documental cierra criterios relacionales mínimos y registra 16 hallazgos y 32 casos de aceptación. No agrega entidades a las 193 existentes y no genera SQL ni funcionalidad ejecutable.

## Cierre documental posterior — diccionario físico

El diccionario físico preliminar se incorporó en [DICCIONARIO_FISICO_PEDIDOS_RESERVAS_CATALOGO_ENTREGAS_PRODUCCION.md](DICCIONARIO_FISICO_PEDIDOS_RESERVAS_CATALOGO_ENTREGAS_PRODUCCION.md). Desarrolla las 22 entidades existentes sin altas. Para cerrar dos huecos funcionales del contrato se adoptan como defaults documentales: (a) prorrateo proporcional del cargo de envío por subtotal neto de mercadería entregada, con ajuste de redondeo en la última entrega; (b) stock de combos por componentes, con modo alternativo de producto terminado para combos previamente elaborados. Estos defaults requieren validación en pruebas de aceptación y no deben interpretarse como implementación. Los pendientes técnicos (DDL, constraints diferibles, RLS ejecutable, workers y pruebas PostgreSQL) continúan abiertos.
