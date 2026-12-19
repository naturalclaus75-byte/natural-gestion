# Decisiones de contrato físico — apertura y consumo de reservas

**Fecha:** 19 de diciembre de 2026.  
**Estado:** propuesta de cierre documental para revisión previa al DDL. No modifica la base de datos.

## 1. Apertura: encaje con el ajuste existente

### 1.1 Hechos cotejados

`inventory_adjustments` ya tiene cabecera con `reason_code` obligatorio, estados `draft/confirmed/cancelled`, aprobador/confirmador, idempotencia y evidencia de política. Cada `inventory_adjustment_item` tiene `system_quantity_snapshot`, `system_quantity_at_confirmation`, `counted_quantity` y `quantity_delta_base`, con ecuación `counted_quantity - system_quantity_at_confirmation`. Un detalle confirmado con diferencia no nula genera exactamente un movimiento `adjustment`.

El modelo no tiene columna `adjustment_type` ni tabla de apertura. La matriz CHECK/XOR de movimientos admite únicamente `adjustment` con fuente `inventory_adjustment_item_id`; no admite `opening_balance` como movement_type sin ampliar formalmente el catálogo.

### 1.2 Decisión recomendada

No agregar un nuevo `movement_type` ni tabla paralela. Representar apertura como un `reason_code` reservado y controlado, por ejemplo `opening_balance`, dentro de `inventory_adjustments`, sujeto a las siguientes reglas especiales de servicio y constraints:

- El código es reservado para el flujo de inicialización/migración autorizado; no seleccionable por un ajuste operativo común.
- Para cada detalle de apertura, `system_quantity_snapshot = 0`, `system_quantity_at_confirmation = 0`, `counted_quantity = opening_quantity_base > 0`, `quantity_delta_base = opening_quantity_base`.
- `inventory_movements` conserva `movement_type='adjustment'`, FK tipada `inventory_adjustment_item_id`, delta positivo y snapshots `quantity_before=0`, `quantity_after=opening_quantity_base`.
- La proyección se inicializa en cero antes de confirmar o se crea de forma transaccional idempotente. La primera secuencia de esa cadena se asigna al movimiento de apertura.
- Unicidad de una sola apertura por `business_id,branch_id,product_id` para el ciclo de vida del producto en esa sucursal. El borrador duplicado puede existir si no está confirmado; la unicidad se aplica al detalle/documento confirmado y debe ser protegida también bajo concurrencia.
- Apertura de cantidad cero: no crea detalle cuantitativo ni movimiento; la inicialización de la proyección en cero se hace por alta de producto/sucursal, no por una apertura ficticia.
- Apertura negativa: prohibida en el flujo ordinario. Cualquier saldo negativo legado requiere procedimiento separado de migración, aprobación y evidencia.
- Un ajuste operativo posterior no puede usar el reason_code reservado. La modificación de `reason_code` queda bloqueada al confirmar.
- La apertura no establece costo histórico por inferencia; la valuación de inicio continúa separada y bloqueada por la auditoría monetaria.

### 1.3 Corte e importación

El baseline debe representar el estado exacto al corte T. No se importan movimientos previos que ya estén incluidos en ese saldo. Si se importa historia completa, el saldo debe reconstruirse desde esa historia y no sumar otra apertura. Si la historia comienza en T, la apertura es el primer movimiento aplicado y todos los movimientos posteriores quedan ordenados después por `movement_sequence`.

La secuencia no tiene que ser numéricamente contigua. Se exige primera ancla inequívoca, monotonía y no reutilización. La migración debe ser idempotente por lote/documento de importación y conservar manifiesto, origen, hash de archivo, actor/servicio y corte. La clave de unicidad de apertura debe impedir una segunda ancla incluso si cambia la clave idempotente.

### 1.4 Limitación que permanece

El modelo de ajuste actual presupone un conteo físico y usa `counted_quantity`; es razonable para apertura si se documenta que ese campo significa cantidad física de arranque en este subtipo. Sin embargo, la clave única de apertura, el manifiesto de migración y la política para productos ya operativos sin apertura formal todavía deben reflejarse en constraints/servicio y probarse antes de DDL. La recomendación no autoriza un cambio directo de proyección.

## 2. Consumo de reserva: vínculo tipado

### 2.1 Hechos cotejados

`stock_reservation_items` referencia un renglón `web_order_item_id`. `order_delivery_items` referencia el mismo renglón del pedido y conserva `quantity_delivered_base`. `delivery_sales` enlaza cada entrega confirmada con una venta, y el diccionario exige que la venta contenga exactamente los productos y cantidades de la entrega. Una entrega parcial puede originar una venta independiente.

Por tanto, la referencia primaria más precisa para consumir una reserva web es el detalle `order_delivery_item_id`, no la cabecera de venta: el detalle permite validar producto, pedido, sucursal y cantidad consumida. La venta se obtiene por la relación única `delivery_sales`.

### 2.2 Decisión recomendada

Extender `stock_reservation_events` con referencias tipadas explícitas:

- `order_delivery_item_id UUID NULL`: obligatorio para `consumed`; referencia tenant-safe a `order_delivery_items`.
- `compensates_event_id UUID NULL`: obligatorio para `compensated`; referencia a un evento anterior de la misma reserva/detalle.
- `event_sequence BIGINT NOT NULL`: secuencia monotónica, no reutilizable por `stock_reservation_id`, única por (business_id, stock_reservation_id, event_sequence).

No agregar `sale_id` al evento: se deriva de `order_delivery_items.order_delivery_id` → `delivery_sales` → venta. Así no se duplican relaciones ni se permite una venta divergente de la entrega.

Para `consumed`, el servicio/constraint diferible valida:
- evento y reserva pertenecen al mismo comercio/sucursal;
- `order_delivery_item_id` pertenece a una entrega del mismo `web_order_id` de la reserva;
- el renglón de entrega referencia el mismo `web_order_item_id` y `product_id` del detalle reservado;
- cantidad consumida del evento es positiva y no excede remanente reservado;
- acumulado consumido por entrega/detalle no excede `quantity_delivered_base`;
- el evento se confirma atómicamente con venta/puente, movimiento físico, evento de costo y proyecciones que correspondan.

Una entrega sin reserva se mantiene en el flujo de disponibilidad general y no crea un evento `consumed` ficticio.

### 2.3 Semántica y cardinalidad de eventos

`quantity_delta_base` representa el cambio firmado de saldo reservado y no cantidad física:

| event_type | reservation_item_id | quantity_delta_base | Referencia adicional |
|---|---|---:|---|
| created | obligatorio | positivo | ninguna |
| renewed | NULL si renovación cabecera | NULL | vencimiento anterior/nuevo |
| consumed | obligatorio | negativo | order_delivery_item_id |
| released | obligatorio | negativo | motivo/actor |
| expired | obligatorio | negativo | actor servicio/worker |
| compensated | obligatorio | signo inverso del evento compensado | compensates_event_id |

El evento conserva la cantidad absoluta afectada? No: para evitar duplicar semántica, el valor firmado de `quantity_delta_base` es la única cantidad del efecto. Su signo se invierte en compensación. No se permite evento cuantitativo de cantidad cero. Renovación no cambia saldo y no genera delta cuantitativo.

Una expiración parcial se registra por cada detalle afectado, liberando exactamente su remanente. El evento de expiración por detalle conserva el vencimiento/causa en la reserva y su auditoría; la cabecera pasa a `expired` solo cuando todos los remanentes están en cero por expiración. Si una reserva queda con algunos detalles consumidos y otros liberados/expirados, el estado de cabecera se deriva de todos los detalles, con prioridad terminal: `consumed` cuando todo remanente es cero y todo se consumió; `released` cuando todo remanente es cero por liberación explícita; `expired` cuando el vencimiento extinguió todo remanente pendiente; `partially_consumed` si hay consumo y aún existe remanente activo; `active` si no hay consumo y existe remanente activo. Se necesita una tabla de decisión final para combinaciones mixtas antes de constraint/trigger.

### 2.4 Secuencia y compensación

La secuencia se asigna dentro de la transacción al bloquear la cabecera de reserva; los eventos multi-detalle se insertan en orden determinista de `reservation_item_id`. No se ordena por timestamp. La misma clave idempotente + mismo payload devuelve el evento/resultado persistido; misma clave con hash distinto es conflicto.

`compensates_event_id` debe ser FK compuesta tenant/reserva/detalle y apuntar a un evento cuantitativo compensable. La suma de compensaciones no puede exceder el delta original aún no compensado. Compensar un consumo no debe crear ni borrar por sí mismo un movimiento físico: si la mercadería vuelve físicamente, se usa el flujo de devolución de cliente; si se corrige una operación no entregada, se usa la reversión de venta correspondiente. El ledger de reservas solo corrige la asignación de reservado.

### 2.5 Operaciones transaccionales y locks

- Crear reserva: bloquear pedido/renglones y balances por clave ordenada; validar disponible neto; insertar cabecera, detalles, eventos `created` y proyección reservada en una transacción.
- Consumir: bloquear reserva y detalles, luego entrega/detalles y balances siguiendo un orden global único; validar remanente y cantidad entregada; insertar evento de consumo y confirmar venta/movimiento/costo/proyecciones atómicamente.
- Liberar/cancelar: bloquear reserva y detalles; liberar solo remanentes; evento por detalle y actualización de proyección en la misma transacción.
- Expirar: worker claim/lease; al ejecutar vuelve a bloquear y revalidar estado/vencimiento server-side; un único efecto idempotente por detalle.
- Renovar: evento de cabecera, delta NULL; evidencia de confirmación del cliente y nuevo vencimiento. No revivir reservas expiradas/terminales.
- Compensar: solo mediante comando autorizado, evento nuevo y referencia explícita; nunca UPDATE/DELETE de evento original.

## 3. Consultas y pruebas derivadas

Al aprobar el contrato, QR-05 podrá reconstruir el saldo por detalle acumulando `quantity_delta_base` por `event_sequence`; las referencias de compensación se validan como eventos inversos sin superar efecto original. Se debe comparar la suma por producto/sucursal con `inventory_balances.reserved_quantity` al mismo snapshot.

Pruebas adicionales obligatorias:
- Dos eventos concurrentes en una misma reserva obtienen secuencias distintas y ordenadas.
- Una misma reserva con dos líneas del mismo producto mantiene dos secuencias/eventos independientes por detalle.
- Consumo apunta a entrega del mismo pedido, producto y sucursal; FK/trigger rechaza mismatch.
- La suma de consumos no excede cantidad entregada ni reservada.
- Evento `consumed` no existe si la entrega/venta/movimiento revierte.
- Una entrega sin reserva no crea consumo de reserva.
- Compensación de consumo no simula retorno físico; devolución física sigue su flujo.
- Compensación duplicada o excesiva se rechaza.
- Expiración por varios detalles produce un evento por detalle y no libera dos veces.
- Estado de cabecera coincide con todos los remanentes y tipos de cierre.

## 4. Bloqueos antes de DDL

1. Aprobar formalmente `reason_code='opening_balance'` como subtipo reservado de ajuste y definir la clave única de apertura.
2. Definir el procedimiento de migración histórica y manifiesto del corte.
3. Confirmar las columnas/FK de evento `event_sequence`, `order_delivery_item_id` y `compensates_event_id`.
4. Cerrar la tabla completa de derivación de `stock_reservations.status` para estados mixtos y parciales.
5. Resolver la secuencia de locks conjunta entre reservas, entrega, venta e inventario con una única orden global.
6. Cotejar RLS, grants, índices hijos y triggers diferibles de las nuevas referencias.

Hasta entonces no generar migración SQL ni declarar M06 habilitado.
## 5. Seguimiento — estados agregados y locks (19/12/2026)

La tabla de transición completa y la jerarquía de bloqueos se desarrollan en [MATRIZ_ESTADOS_RESERVAS_Y_ORDEN_GLOBAL_LOCKS_2026-12-19.md](MATRIZ_ESTADOS_RESERVAS_Y_ORDEN_GLOBAL_LOCKS_2026-12-19.md).

La propuesta mantiene los cinco estados físicos actuales y deriva el estado de cabecera desde remanentes/eventos de todos los detalles. Se establece `active` cuando hay remanente sin consumo neto, `partially_consumed` cuando hay consumo y remanente, y estados terminales solo cuando todo remanente es cero. El cierre mixto `released/expired` y la precedencia de `expired` quedan sujetos a aprobación.

Se alinea el orden inicial ya documentado para conversión de entrega: pedido/renglones → entrega/detalles → reserva/detalles → venta/puente y documentos asociados → productos → balances → costos. El suborden de ventas/cobros/caja/Club todavía debe cotejarse antes de certificarlo como jerarquía global.

## 6. Seguimiento — cotejo transversal de ventas, cobros, caja, Club y outbox (19/12/2026)

El cotejo se documenta en [AUDITORIA_ORDEN_LOCKS_VENTAS_COBROS_CAJA_CLUB_OUTBOX_2026-12-19.md](AUDITORIA_ORDEN_LOCKS_VENTAS_COBROS_CAJA_CLUB_OUTBOX_2026-12-19.md).

Se confirma que la conversión de entrega debe coordinar venta, puente, consumo de reserva, inventario/costo y efectos iniciales en una unidad atómica o recuperable. El Club aporta el suborden fuente comercial → membresía → ledger/lotes FEFO; las aplicaciones de cobros bloquean pago y obligaciones; caja exige sesión válida y efecto único por componente. Ninguno de los diccionarios publica todavía un orden global compatible entre cliente/crédito, venta, inventario, caja/fondos, Club y outbox.

**No se aprueba aún la jerarquía global de locks.** Permanecen pendientes la precedencia del lock cliente/crédito frente a `sales`, el lock de sesión/caja/fondos frente al componente, la posición global de Club y el contrato transversal de outbox. No se ha demostrado un ciclo SQL real porque no se dispone de procedimientos ejecutables; sí se identifican riesgos de inversión que impiden certificar el orden.

La recomendación es una única operación de conversión que registre evidencia probatoria `delivered`, venta, `delivery_sales`, consumo de reserva e inventario/costo. Si se separa, deberá existir un estado intermedio no consumible y recuperación durable. No permitir I/O externo con locks de dominio abiertos.

No se genera DDL ni se habilita M06 hasta cerrar estas decisiones y ejecutar pruebas PostgreSQL concurrentes.
