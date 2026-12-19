# Matriz de estados de reservas y orden global de bloqueos

**Fecha:** 19 de diciembre de 2026.  
**Estado:** propuesta de cierre de dominio y concurrencia; pre-DDL. No modifica PostgreSQL ni acredita implementación.

## 1. Alcance y hechos físicos

Se cotejaron los diccionarios de pedidos/reservas/entregas e inventario. Los estados físicos actuales de `stock_reservations.status` son `active`, `partially_consumed`, `consumed`, `released` y `expired`. No existe estado `cancelled` en la cabecera de reserva. La reserva tiene un pedido, sucursal, vencimiento y detalles por renglón; cada detalle conserva cantidades reservada, consumida y liberada. Los eventos son append-only.

La entrega tiene estados `draft`, `prepared`, `dispatched`, `delivered`, `cancelled`. Una entrega confirmada es inmutable y la venta puente se crea después de la confirmación probatoria. Una entrega parcial puede crear su propia venta.

La reserva no mueve stock físico. El consumo acompaña a la conversión de entrega en venta, con salida física y proyecciones en una transacción. Liberación y expiración solo liberan reservado.

## 2. Vocabulario cuantitativo único

Para cada detalle i:

- (R_i): cantidad reservada original, estrictamente positiva.
- (C_i): suma neta de eventos `consumed` y compensaciones de consumo.
- (L_i): suma neta de eventos `released` y `expired`, incluyendo compensaciones de esos eventos.
- (Q_i = R_i - C_i - L_i): remanente reservado.
- Invariantes: (R_i>0), (C_i\ge0), (L_i\ge0), (Q_i\ge0), y (C_i+L_i\le R_i).

El evento cuantitativo expresa delta firmado del saldo reservado:
- `created`: delta positivo.
- `consumed`, `released`, `expired`: delta negativo.
- `renewed`: sin delta, solo evento de cabecera.
- `compensated`: delta inverso del evento cuantitativo referenciado, sin superar su efecto neto no compensado.

Para los acumuladores de detalle se recomienda derivar (C_i) y (L_i) por tipo de evento, no inferirlos del signo únicamente. Compensar un consumo reduce el neto consumido de la reserva, pero no revierte automáticamente entrega, venta ni movimiento físico. La operación de negocio debe coordinar la reversión correspondiente; si hubo retorno físico, usar devolución tipada.

## 3. Tabla de transición de cabecera

La cabecera describe el estado agregado de todos los detalles. El estado no es una orden independiente ni puede cambiarse sin eventos. El servicio calcula el estado resultante bajo lock.

| Estado actual | Comando/condición | Condición cuantitativa | Estado siguiente | Efecto |
|---|---|---|---|---|
| inexistente | crear reserva | todos los detalles (R_i>0), disponible neto suficiente y pedido aceptado | active | crear detalles/eventos; aumentar reservado |
| active | consumir parcial | consumo positivo ≤ Q_i; queda remanente en algún detalle | partially_consumed | delta reservado negativo; salida física coordinada |
| active | consumir todo | todos los Q_i quedan en cero y todo R fue consumido | consumed | salida física coordinada |
| active | liberar todo | todos los Q_i quedan en cero por liberación explícita | released | baja reservado; sin salida física |
| active | expirar todo | todos los Q_i quedan en cero por vencimiento | expired | worker libera remanentes; sin salida física |
| partially_consumed | consumir parcial | queda remanente en algún detalle | partially_consumed | igual |
| partially_consumed | consumir remanente total | todo R queda consumido, sin liberación neta | consumed | igual |
| partially_consumed | liberar remanente | todos Q_i=0; existe consumo y liberación | released | cierre mixto explícito; conserva C y L |
| partially_consumed | expirar remanente | todos Q_i=0; existe consumo y expiración | expired | cierre por vencimiento; conserva C y L |
| active / partially_consumed | liberar o expirar parte | existe Q_j>0 en otro detalle | active si C_total=0; partially_consumed si C_total>0 | reserva sigue vigente para remanentes |
| active / partially_consumed | renovar | reserva no terminal y no vencida al momento de confirmación; evidencia cliente | mismo estado | solo cambia expires_at y registra renewed |
| consumed / released / expired | cualquier comando que aumente R o renueve | terminal | rechazo | no reabrir ni reutilizar cabecera |
| cualquier estado | reintento misma idempotency key/payload | efecto ya persistido | mismo estado | devolver resultado previo |
| cualquier estado | misma clave con payload distinto | colisión | sin cambio | conflicto |

### 3.1 Regla de cierre mixto

El enum actual no contiene `partially_released` ni `partially_expired`. Por ello, una reserva solo puede quedar terminal cuando todos sus remanentes son cero.

- `consumed`: todos los R se consumieron netamente; no hay liberación/expiración neta.
- `released`: todo remanente se cerró por liberación explícita; puede coexistir consumo previo parcial.
- `expired`: el vencimiento extinguió al menos un remanente y todos los detalles quedaron sin remanente; tiene precedencia terminal sobre `released` si el cierre final mezcla expiración y liberación.
- `active`: ningún consumo neto y existe remanente activo.
- `partially_consumed`: existe consumo neto y existe remanente activo.

Si una reserva tiene algunos detalles totalmente liberados/expirados y otros con remanente, la cabecera sigue `active` o `partially_consumed`; los detalles cerrados no vuelven a reservarse. El remanente puede consumirse/liberarse/expirarse solo en los detalles aún abiertos.

La precedencia `expired` sobre `released` en cierre mixto es una propuesta que debe aprobarse porque el estado de cabecera es una etiqueta agregada y no preserva por sí sola todos los motivos. La historia exacta queda en eventos.

### 3.2 Renovación y vencimiento

- Renovar requiere confirmación verificable del cliente, evento append-only, vencimiento anterior/nuevo y nuevo vencimiento futuro calculado en servidor.
- No se renueva una reserva terminal ni una ya vencida al momento de adquirir el lock, aunque el worker aún no la haya procesado.
- Renovación y expiración se serializan por lock de cabecera. Si el worker obtiene el lock y confirma expiración primero, la renovación falla. Si la renovación válida obtiene lock antes del vencimiento, actualiza expiración y el worker posterior revalida y no expira.
- La expiración libera Q_i exacto por cada detalle abierto, generando un evento por detalle. No crea un único delta agregado ambiguo.
- Expirar no cancela el pedido ni crea entrega/venta.

## 4. Reglas de entrega y consumo

1. Un evento `consumed` requiere `order_delivery_item_id`, mismo tenant/sucursal/pedido/renglón/producto que el detalle reservado.
2. Solo se consume una entrega que alcanzó el estado probatorio `delivered`; el borrador/preparación/despacho no consumen reserva.
3. La suma neta consumida para cada detalle de reserva no supera su R ni la suma de cantidades entregadas confirmadas para el renglón correspondiente.
4. Cada entrega tiene como máximo una venta por UNIQUE `delivery_sales`; su venta debe contener exactamente las líneas/cantidades entregadas.
5. Conversión de entrega: evento de consumo, venta, renglones, puente `delivery_sales`, movimientos físicos, eventos de costo y proyecciones se confirman en una sola transacción lógica. Si falla un efecto, se revierte todo.
6. Una entrega sin reserva no crea evento de consumo; se valida contra disponibilidad neta y política de stock.
7. Cancelar una entrega antes de confirmación no consume reserva. La cancelación de pedido libera remanentes bajo la misma máquina de estados.
8. Una entrega confirmada es inmutable; corregirla exige reversión/compensación tipada y no editar eventos originales.

**Punto de coherencia que requiere validación:** el diccionario actual permite estados `dispatched` y `delivered`, y exige `delivery_sales` después de la confirmación probatoria. La decisión de consumir exactamente al marcar `delivered` y crear la venta en la misma transacción debe armonizarse con cualquier flujo donde `delivered` se registre separado de la conversión. No se debe consumir antes del estado probatorio.

## 5. Orden global de locks propuesto

### 5.1 Principio

Todas las operaciones que toquen más de un dominio deben adquirir locks en el mismo orden, por clave estable, dentro de una única transacción. No bloquear balances primero en un flujo y reserva primero en otro si ambos pueden cruzarse. Reintentar un deadlock solo es seguro si el comando completo es idempotente y la transacción se reejecuta desde el inicio.

### 5.2 Jerarquía de clases

Orden propuesto para flujos de pedido/entrega/reserva:

1. **Idempotencia/comando:** reclamar o verificar la clave tenant-scoped; no mantener locks externos mientras se espera un recurso remoto.
2. **Pedido y renglones:** `web_orders`, luego `web_order_items` ordenados por ID. Serializa aceptación, cancelación y cantidades pendientes.
3. **Entrega:** `order_deliveries`, luego `order_delivery_items` ordenados por ID. Serializa confirmación y cantidades entregadas.
4. **Reserva:** `stock_reservations`, luego `stock_reservation_items` ordenados por ID. Serializa secuencia de eventos, consumo/liberación/renovación y vencimiento.
5. **Venta y renglones/puente:** cabecera `sales`, detalles `sale_items`, `delivery_sales` y documentos financieros en el orden que defina el diccionario maestro de ventas/caja. Este suborden aún debe cotejarse con el lock order de ventas y cobros.
6. **Productos:** filas `products` por `(business_id,product_id)` para congelar `tracks_stock` y `base_unit_id`, siguiendo la regla física vigente.
7. **Inventario:** `inventory_balances` por `(business_id,branch_id,product_id)` ascendente.
8. **Costos:** `product_branch_cost_state` por la misma clave ascendente; luego eventos/capas de costo y proyecciones monetarias según el orden aprobado de costos.
9. **Efectos posteriores:** outbox, Club, caja y auditoría mediante efectos transaccionales idempotentes; si alguna de estas tablas necesita lock de dominio previo, su posición debe incorporarse a la matriz global y nunca improvisarse en un servicio.

Esta jerarquía respeta el orden ya documentado para confirmar entrega/venta (pedido/renglones → entrega → reservas → saldos). Es una propuesta para armonizar, no un orden final certificado: el diccionario general de ventas/cobros y las operaciones de caja/Club deben cotejarse antes de adoptarla como regla transversal. En particular, no se deben mantener locks de filas de inventario mientras se espera una llamada de red, confirmación de cliente o worker externo.

### 5.3 Reglas de adquisición

- Multi-pedido, multi-reserva, multi-entrega o multi-producto: ordenar todas las claves por tenant, sucursal y UUID dentro de cada clase antes de bloquear.
- No alternar entre clases. Nunca desde inventario volver a bloquear pedido/reserva.
- Worker de expiración bloquea cabecera y detalles siguiendo la jerarquía; luego los balances ordenados. Claim/lease identifica candidatos, pero no sustituye revalidación bajo lock.
- Operaciones de venta directa que no tienen pedido/reserva comienzan por su cabecera de venta y siguen el suborden global de ventas; antes de bloquear inventario deben haber adquirido todos los recursos de venta que puedan ser necesarios.
- Operaciones que cruzan venta y reserva deben usar el mismo camino orquestador y la misma jerarquía; no invocar un servicio de inventario que adquiera locks adicionales de clases anteriores.
- Para fila de proyección inexistente, inserción idempotente por PK/UNIQUE; ante conflicto, reintentar/leer en una sentencia nueva y bloquear. No asumir que un INSERT conflictivo deja la fila bloqueada.
- READ COMMITTED: después de esperar lock, releer estado y cantidades en una nueva sentencia antes de validar. La aplicación de eventos y proyecciones se realiza dentro de la misma transacción.
- Toda transacción respeta timeout acotado, rollback completo y reintento limitado para SQLSTATE de deadlock/serialization. No reintentar errores de dominio.

## 6. Pruebas de concurrencia y transición

| ID | Sesiones | Carrera | Resultado obligatorio |
|---|---|---|---|
| ST-01 | 2 | consumir la misma reserva/detalle | una sola cantidad consumida; segunda ve remanente actualizado o idempotencia |
| ST-02 | 2 | consumir vs liberar mismo remanente | una transición gana; sin saldo negativo ni doble efecto |
| ST-03 | 2 | consumir vs expirar | una transición serializada; no se consume después de expiración confirmada |
| ST-04 | 2 | renovar vs expirar | resultado según orden de lock y reloj servidor; nunca reactivar terminal |
| ST-05 | 2 | cancelar pedido vs confirmar entrega | no cancelar cantidad ya entregada; remanente liberado una vez |
| ST-06 | 2 | dos reservas sobre última disponibilidad | solo una confirma |
| ST-07 | 2 | conversión entrega/venta duplicada | UNIQUE e idempotencia devuelven misma venta/efectos |
| ST-08 | 2 | dos eventos distintos en misma reserva | event_sequence única y estrictamente creciente |
| ST-09 | 2 | compensación duplicada | una compensación efectiva; no superar efecto original |
| ST-10 | 2 | worker lease expira mientras otro retoma | worker antiguo no aplica efecto sin revalidar/reclamar |
| ST-11 | 2 | pedido multi-producto en orden opuesto | sin deadlock por orden determinista de claves |
| ST-12 | 2 | venta directa y consumo de reserva sobre mismos productos | jerarquía común; no ciclo de locks |
| ST-13 | 2 | fallo tras evento y antes de proyección | rollback elimina todos los efectos de esa transacción |
| ST-14 | 2 | estado mixto entre detalles | cabecera derivada según tabla; cada remanente permanece correcto |

## 7. Decisiones todavía no aprobables sin cotejo adicional

1. Precedencia terminal `expired` frente a `released` en cierre mixto.
2. Momento exacto de consumo en relación con `delivered` y conversión a venta.
3. Suborden de locks de venta, cobros, caja, Club y outbox según diccionarios correspondientes.
4. Si las reservas se permiten exclusivamente para pedidos web o también para venta directa; el esquema actual tipa `web_order_id NOT NULL`, por lo que esta propuesta asume solo pedidos web.
5. Tratamiento de un pedido con reserva y cambio autorizado de sucursal: requiere liberar/cerrar reserva original y crear otra, no mutar branch_id de la reserva histórica.

## 8. Estado

La máquina de estados y la jerarquía son propuestas explícitas que permiten revisión y pruebas; no se consideran aprobadas ni implementadas hasta cotejar ventas/cobros/caja/Club y aprobar las decisiones de §7. No se generó DDL ni SQL productivo, no se modificó PostgreSQL, no se ejecutaron pruebas/harness y M06 permanece bloqueado.

## 6. Cotejo transversal con ventas, cobros, caja, Club y outbox (19/12/2026)

La auditoría [AUDITORIA_ORDEN_LOCKS_VENTAS_COBROS_CAJA_CLUB_OUTBOX_2026-12-19.md](AUDITORIA_ORDEN_LOCKS_VENTAS_COBROS_CAJA_CLUB_OUTBOX_2026-12-19.md) confirma los subcontratos siguientes:

- Venta/entrega requiere efectos atómicos o recuperables e idempotentes; la conversión de entrega conserva pedido → entrega → reserva → venta/puente → inventario/costos.
- Venta nominativa y crédito se serializan por cliente/comercio; las aplicaciones bloquean pago y obligaciones destino en orden estable.
- Caja requiere sesión válida al contabilizar; un componente produce como máximo un efecto en caja o fondos, no ambos.
- Club ordena fuente comercial → membresía → ledger/lotes; canjes y expiraciones bloquean lotes FEFO.
- Outbox aparece como alternativa en flujos puntuales, pero no existe todavía un contrato transversal cotejado de estados, lease, deduplicación, orden y recuperación.

**Resultado:** la jerarquía de la §5 sigue siendo propuesta parcial, no orden global certificado. No se demostró un ciclo SQL real sin procedimientos ejecutables, pero existen brechas de precedencia entre cliente/crédito, venta, inventario, caja/fondos y Club. La secuencia 4–6 y la posición de Club requieren cierre explícito. No se deben mantener locks de dominio durante I/O externo.

### 6.1 Entrega probatoria y conversión

La recomendación es que una sola operación transaccional registre evidencia probatoria `delivered`, venta/renglones, `delivery_sales`, consumo de reserva, inventario/costo y efectos iniciales correspondientes. Si se separan entrega y conversión, hace falta un estado intermedio explícito no consumible; no dejar `delivered` con efectos pendientes sin reconciliación durable.

### 6.2 Pendientes globales agregados

1. Precedencia del lock cliente/crédito respecto de `sales`.
2. Precedencia de caja/sesión/cuenta de fondos respecto del componente de pago.
3. Decidir qué efectos permanecen en la transacción PostgreSQL y cuáles usan outbox.
4. Aprobar contrato físico transversal de outbox.
5. Cerrar orden transversal e incorporar la misma secuencia en diccionarios de ventas, caja, Club y reservas.

Se agregan pruebas LK-T01..LK-T12 para crédito concurrente, venta directa/entrega, aplicaciones cruzadas, cierre de caja, exclusión caja/fondos, Club, devoluciones, expiración, rollback, timeout/idempotencia y recuperación de workers.

**M06 continúa bloqueado.** No se generó DDL, no se modificó PostgreSQL y no se ejecutó harness.

## 7. Contrato outbox y frontera de atomicidad (19/12/2026)

Se incorpora [CONTRATO_OUTBOX_TRANSACCIONAL_Y_ORQUESTACION_COMERCIAL_2026-12-19.md](CONTRATO_OUTBOX_TRANSACCIONAL_Y_ORQUESTACION_COMERCIAL_2026-12-19.md).

Regla documental: venta, obligación, aplicaciones iniciales, inventario/costo, caja/fondos cuando correspondan, Club y conversión de entrega/reserva permanecen en la transacción de dominio cuando los contratos actuales los declaran atómicos. El outbox se inserta en ese mismo commit y publica después para notificaciones, integraciones y proyecciones externas; no sustituye atomicidad entre ledgers PostgreSQL.

Se define contrato lógico de evento versionado, idempotencia/hash, claim/lease, reintentos, dead-letter, consumidor idempotente y pruebas OB-01..OB-12. Se define una jerarquía candidata de clases A–H, pero **no se declara orden total C–G certificado**. La posición exacta de crédito, pagos, caja/fondos, inventario/costos y Club exige revisar procedimientos/locks SQL reales y probar carreras.

La recomendación de conversión de entrega sigue siendo una transacción única: evidencia `delivered`, venta, puente, consumo, inventario/costos y efectos internos requeridos. No usar outbox para dejar incompletos esos ledgers internos.

**Estado:** especificación documental; sin DDL, sin tabla outbox creada, sin cambios en PostgreSQL ni pruebas ejecutadas. M06 continúa bloqueado.
