# Cierre documental de la cadena recepción/devolución → inventario → costos

**Fecha:** 18/12/2026  
**Estado:** decisión de diseño documental propuesta para revisión cruzada; no es DDL ejecutable ni implementación.  
**Alcance:** recepciones de compra y devoluciones físicas a proveedor, sus movimientos de inventario y eventos de costo.  
**Dependencias:** diccionarios físicos de compras, inventario y catálogo/costos; matriz FK; matriz de índices; contrato de integridad agregada.

## 1. Resultado de la inspección

Se cotejaron las versiones vigentes de los tres diccionarios y las matrices relacionadas. Los ledgers ya tienen fuentes tipadas:

- `inventory_movements.purchase_receipt_item_id` para `purchase_receipt`.
- `inventory_movements.purchase_return_item_id` para `supplier_return_dispatch`.
- `product_cost_events.purchase_receipt_item_id` para `purchase_receipt`.
- `product_cost_events.purchase_return_item_id` para `supplier_return`.
- `product_cost_events.inventory_movement_id` referencia el movimiento físico por comercio/sucursal/producto.
- Los detalles fuente no guardan FK inversa a movimientos ni eventos.

Por lo tanto, no se agrega un enlace inverso en `purchase_receipt_items` ni en `purchase_return_items`; se conserva la dirección documento/detalle → ledger como referencia tipada desde el ledger al detalle. Esto evita una dependencia circular de inserción.

La brecha real no es la ausencia de identificadores tipados. Es que los detalles fuente obtienen la sucursal desde su cabecera, y las FK actuales de fuente no demuestran por sí solas la igualdad completa de sucursal, producto, unidad base y cantidad entre el detalle, el movimiento y el evento de costo. La igualdad de cantidad tampoco se resuelve con una FK ordinaria porque el movimiento almacena una variación firmada y el detalle una cantidad positiva.

## 2. Decisión de integridad

Se adopta una solución híbrida, sin duplicar datos de ledger en los documentos:

1. **FK declarativas tenant-safe a la fuente tipada.** Cada movimiento y cada evento de costo conserva su FK al detalle concreto de recepción o devolución. Para que la FK sea construible, los detalles fuente deben declarar una clave candidata `UNIQUE (business_id,id)` además de sus claves de pertenencia actuales. La FK nunca será polimórfica.
2. **FK declarativa del evento de costo al movimiento.** Se conserva `(business_id,branch_id,product_id,inventory_movement_id)` → `inventory_movements(business_id,branch_id,product_id,id)`. El movimiento no referencia al evento.
3. **Constraint trigger diferible hasta COMMIT** para las igualdades que dependen de cabeceras o de transformaciones de signo/cantidad. Debe validar la fila final de los tres participantes en la misma transacción y rechazar cualquier ausencia o divergencia.
4. **Índices hijos** para cada FK real, con columnas y orden exactos; los índices UNIQUE parciales por fuente impiden el doble efecto de un detalle.
5. **Atomicidad:** recepción/devolución, movimiento, evento de costo, saldo/proyección y consumo de idempotencia confirman o revierten juntos.

No se agrega `movement_id` ni `cost_event_id` a los detalles fuente. No se agrega `source_type/source_id` polimórfico. No se introduce una FK desde el movimiento al evento.

## 3. Reglas por fuente

### 3.1 Recepción de compra aceptada

Para `purchase_receipt_items` con cantidad aceptada positiva:

- Debe existir exactamente un `inventory_movements` de tipo `purchase_receipt`, con `purchase_receipt_item_id` igual al detalle.
- Debe existir exactamente un `product_cost_events` de tipo `purchase_receipt`, con `purchase_receipt_item_id` igual al mismo detalle y `inventory_movement_id` igual al movimiento anterior.
- El detalle y el movimiento deben coincidir en `business_id`, `branch_id`, `product_id` y `base_unit_id`. La sucursal se resuelve desde `purchase_receipts.branch_id`; el producto y unidad desde el detalle y su cadena al renglón de compra/producto. El evento de costo no tiene columna de unidad: esta se deriva de `products.base_unit_id`.
- `inventory_movements.quantity_delta_base` debe ser positivo y exactamente igual a `purchase_receipt_items.quantity_accepted_base`.
- `product_cost_events.quantity_delta` debe ser positivo e igual a la cantidad aceptada y a `inventory_movements.quantity_delta_base`.
- El costo unitario del evento se toma del snapshot de costo base de la recepción, no de un costo recalculado desde la proyección. La valuación/proyección resultante aplica la política vigente del comercio.
- Si la cantidad aceptada es cero, no se crean movimiento ni evento de costo por ese detalle.

### 3.2 Devolución física a proveedor despachada

Para `purchase_return_items` con cantidad despachada positiva:

- Debe existir exactamente un `inventory_movements` de tipo `supplier_return_dispatch`, con `purchase_return_item_id` igual al detalle.
- Debe existir exactamente un `product_cost_events` de tipo `supplier_return`, con `purchase_return_item_id` igual al mismo detalle y `inventory_movement_id` igual al movimiento.
- El detalle y el movimiento deben coincidir en comercio, sucursal de despacho, producto y unidad base. La sucursal se resuelve desde `purchase_returns.branch_id`; producto/unidad/cantidad/costo snapshot se resuelven desde `purchase_return_items` y su detalle de recepción fuente. La unidad del evento de costo se deriva de `products.base_unit_id`; el evento no tiene una columna `base_unit_id`.
- `inventory_movements.quantity_delta_base` debe ser negativo y su valor absoluto exactamente igual a `purchase_return_items.quantity_returned_base`.
- `product_cost_events.quantity_delta` debe representar la misma salida física con signo negativo y coincidir exactamente con `inventory_movements.quantity_delta_base`.
- El evento conserva el costo snapshot de origen definido por la política de valuación de devoluciones; no se recalcula usando el costo actual del producto.
- Una devolución en borrador o cancelada, o una devolución sin despacho físico confirmado, no genera movimiento ni evento.
- Si el producto aún no fue aceptado en inventario, no existe salida: se resuelve como rechazo/diferencia de recepción.

La devolución financiera (nota de crédito, crédito del proveedor o reintegro) sigue siendo independiente del despacho físico y no se genera desde este movimiento/evento.

## 4. Trigger diferible: contrato de validación

El constraint trigger debe ejecutarse al COMMIT para los cambios relevantes en `purchase_receipt_items`, `purchase_return_items`, `purchase_receipts`, `purchase_returns`, `inventory_movements` y `product_cost_events`. Su lógica debe ser idempotente y validar el estado final, no depender del orden de INSERT dentro de la transacción.

Por cada fuente afectada, comprobar:

1. El documento fuente está confirmado/despachado según corresponda y el detalle pertenece a esa cabecera.
2. La sucursal del ledger es la sucursal de la cabecera fuente. En recepción, se permite sucursal alternativa respecto de la compra si fue autorizada; no se exige igualdad entre sucursal de compra y sucursal receptora.
3. Comercio y producto coinciden entre detalle, movimiento y evento. La unidad base se valida comparando el detalle, `products.base_unit_id` y el movimiento; `product_cost_events` no contiene `base_unit_id`.
4. Signo y magnitud del movimiento corresponden a la cantidad normalizada del detalle.
5. Cantidad, signo y movimiento correlacionado del evento de costo coinciden con el movimiento físico.
6. Existe un único movimiento por detalle fuente y un único evento de costo por detalle fuente para estos tipos de evento. No debe existir movimiento sin evento ni evento sin movimiento cuando la fuente requiere efecto físico/costo.
7. El evento referencia el movimiento de esa misma fuente, no otro movimiento del mismo producto/sucursal.
8. No hay efectos para detalles no inventariables, rechazados, con cantidad aceptada/devuelta cero o documentos no confirmados.
9. Se conserva la idempotencia de la operación y la correlación de los tres registros.

Los índices únicos parciales de fuente deben cubrir la clave de negocio y el detalle fuente; se validará que sus predicados no excluyan filas que la FK debe proteger. La garantía de existencia de ambos ledgers para cada detalle positivo requiere constraint trigger diferible o procedimiento de dominio que imponga la misma condición al COMMIT; una FK aislada solo garantiza que una fila hija existente apunte a un padre, no que el padre tenga obligatoriamente una hija.

## 5. Reversión y compensación

- Los movimientos y eventos originales son append-only.
- Una corrección de recepción/devolución no edita ni elimina el movimiento o evento original.
- La compensación agrega un movimiento y evento de costo compensatorios, ambos vinculados a sus originales y a un documento/evento correctivo tipado cuando exista.
- La compensación debe conservar comercio, sucursal, producto y unidad; el acumulado compensado no puede superar la cantidad/valor original.
- No se reutiliza la FK de origen para fingir que el detalle original generó un segundo movimiento. El contrato de reversión debe distinguir la fuente correctiva y el movimiento original.
- Las reversiones parciales se permiten solo con detalle de compensación tipado y control agregado bajo locks; no se impone UNIQUE simple sobre `reversal_of_movement_id` cuando se admite más de una compensación parcial.

## 6. Claves e índices que deben incorporarse al manifiesto

Claves candidatas padre:

- `purchase_receipt_items UNIQUE (business_id,id)`, además de `UNIQUE (business_id,receipt_id,id)` y las claves actuales de cadena compra/renglón/producto.
- `purchase_return_items UNIQUE (business_id,id)`, además de `UNIQUE (business_id,return_id,id)` y las claves actuales de cadena devolución/recepción/renglón/producto.
- Se mantienen `inventory_movements UNIQUE (business_id,branch_id,product_id,id)` y `product_cost_events UNIQUE (business_id,branch_id,product_id,id)`.

Índices hijos mínimos a cotejar contra las FK finales:

- `inventory_movements(business_id,purchase_receipt_item_id)` WHERE `purchase_receipt_item_id IS NOT NULL`.
- `inventory_movements(business_id,purchase_return_item_id)` WHERE `purchase_return_item_id IS NOT NULL`.
- `product_cost_events(business_id,purchase_receipt_item_id)` WHERE `purchase_receipt_item_id IS NOT NULL`.
- `product_cost_events(business_id,purchase_return_item_id)` WHERE `purchase_return_item_id IS NOT NULL`.
- `product_cost_events(business_id,branch_id,product_id,inventory_movement_id)` WHERE `inventory_movement_id IS NOT NULL`.
- Los índices UNIQUE parciales que impiden doble fuente se cotejan por separado de los índices no únicos que soportan FK. Si la FK incluye columnas adicionales, el índice debe incluirlas en el mismo orden.

No se considera cerrado el manifiesto de índices hasta cotejar cada FK exacta, nullability, predicado y clave padre y validar planes con `EXPLAIN (ANALYZE, BUFFERS)`.

## 7. Pruebas PostgreSQL bloqueantes

1. Recepción autorizada en sucursal alternativa: movimiento/evento en esa sucursal; operación válida.
2. Movimiento de recepción en sucursal distinta de la cabecera: rechazo al COMMIT.
3. Producto o unidad diferente entre detalle y movimiento: rechazo.
4. Cantidad o signo distinto del detalle aceptado: rechazo.
5. Evento de costo con fuente o movimiento distinto, sucursal/producto/cantidad divergente: rechazo; la unidad se comprueba entre detalle, producto y movimiento.
6. Detalle aceptado positivo sin movimiento o sin evento de costo: rechazo al COMMIT.
7. Detalle rechazado/cero con movimiento o evento: rechazo.
8. Devolución despachada en sucursal distinta de su cabecera: rechazo.
9. Devolución con producto/unidad/cantidad/signo divergente: rechazo.
10. Devolución de cantidad superior a la aceptada elegible o al saldo físico disponible: rechazo bajo locks.
11. Devolución en borrador/cancelada que genere salida: rechazo.
12. Doble movimiento o doble evento para un mismo detalle: rechazo por UNIQUE/idempotencia.
13. Cruce de comercio en cualquiera de las FK: rechazo.
14. Fallo al insertar evento de costo: rollback de documento, movimiento y proyecciones.
15. Reintento idéntico: devuelve resultado persistido sin duplicar efectos; misma clave con payload diferente: conflicto.
16. Reversión parcial acumulada superior al original: rechazo; historia original intacta.
17. Confirmación concurrente de recepciones/devoluciones sobre el mismo saldo: serialización y acumulados dentro de límites.
18. RLS impide lectura/escritura fuera del tenant y alcance de sucursal.

## 8. Estado y criterio de salida

Este documento resuelve la decisión de diseño: FK tipadas unidireccionales, FK de costo a movimiento y constraint trigger diferible para igualdad de sucursal/producto/unidad/cantidad y existencia coordinada de efectos. No declara que las FK, triggers o índices estén creados.

La decisión ya fue incorporada como addenda en los tres diccionarios, la matriz FK, la matriz de índices, el contrato de integridad agregada, la auditoría, el plan de migraciones, el roadmap y el README. El manifiesto exacto quedó documentado: cuatro índices UNIQUE parciales por fuente y un índice no único para la FK del evento al movimiento. Antes de desbloquear M06 aún se debe implementar el trigger diferible y generar fixtures para ejecutar las pruebas PostgreSQL. La política de valuación de devoluciones, los tipos de corrección y las fuentes tipadas de gastos capitalizables siguen siendo decisiones separadas y no quedan resueltas aquí.



## 10. Manifiesto exacto y aclaración de unidad — 18/12/2026

Las tuplas FK y los índices hijos con sus predicados exactos se consolidan en [MANIFIESTO_FK_INDICES_CADENA_RECEPCIONES_DEVOLUCIONES_INVENTARIO_COSTOS_2026-12-18.md](MANIFIESTO_FK_INDICES_CADENA_RECEPCIONES_DEVOLUCIONES_INVENTARIO_COSTOS_2026-12-18.md). Este manifiesto precisa las claves candidatas nuevas (business_id,id) para ambos detalles fuente y las cinco FK/índices hijos del vínculo.

Corrección: product_cost_events no tiene columna base_unit_id. La unidad de su quantity_delta se interpreta por products.base_unit_id; el trigger compara esa unidad con base_unit_id del detalle y del movimiento. No se agrega una columna redundante al ledger de costos. La sucursal/producto/cantidad/signo y la existencia coordinada se validan al COMMIT. Los índices únicos parciales impiden duplicaciones, pero no reemplazan el trigger que exige la existencia de los efectos.


## 9. Diseño detallado del constraint trigger — 18/12/2026

El detalle operativo se desarrolla en [DISENO_CONSTRAINT_TRIGGER_DIFERIBLE_CADENA_RECEPCIONES_DEVOLUCIONES_INVENTARIO_COSTOS_2026-12-18.md](DISENO_CONSTRAINT_TRIGGER_DIFERIBLE_CADENA_RECEPCIONES_DEVOLUCIONES_INVENTARIO_COSTOS_2026-12-18.md). Se especifican los eventos por tabla, el tratamiento de OLD/NEW y DELETE, la validación bilateral de fuentes y ledgers, la inmutabilidad de hechos confirmados, la protección de unidad/condición de stock y las compensaciones.

Se fija una defensa en dos capas: locks determinísticos adquiridos antes de escribir por servicios transaccionales y constraint trigger diferible que comprueba el estado final al COMMIT. El trigger no se considera suficiente para evitar carreras; runtime no debe tener DML directo en ledgers. Se incluyen 25 pruebas transaccionales/concurrentes y rollback.

Quedan pendientes la política de costo para productos no inventariables, el catálogo final de estados de devolución y las claves de lock de la proyección de costos. No se generó DDL ni se ejecutaron pruebas PostgreSQL; M06 continúa bloqueado.


## Cierre de elegibilidad y concurrencia — 18/12/2026

El diseño detallado del constraint trigger quedó complementado con tres decisiones cotejadas contra los diccionarios: products.tracks_stock=false conserva recepción/snapshot pero no genera ledgers ni proyecciones de valuación de inventario; purchase_returns usa exclusivamente draft/dispatched/cancelled y dispatched es la transición física final; y las proyecciones se bloquean por sus PK exactas (business_id,branch_id,product_id), con products bloqueado antes. Para devoluciones también se bloquea el detalle de recepción original que limita la cantidad elegible. La política monetaria de valuación de devoluciones sigue pendiente de forma independiente. No se generó DDL ni se desbloquea M06.
