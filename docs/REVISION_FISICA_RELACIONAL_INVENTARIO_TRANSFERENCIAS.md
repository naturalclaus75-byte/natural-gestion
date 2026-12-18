# Revisión física relacional — inventario y transferencias entre sucursales

**Fecha:** 18 de diciembre de 2026.  
**Estado:** revisión documental de cierre relacional del cuarto dominio; no es DDL ni prueba PostgreSQL.  
**Fuentes:** diccionario físico de inventario/movimientos, compras/proveedores, ventas/cobros, catálogo/costos, matriz maestra, inventario RLS y matriz relacional.

## 1. Dictamen

El diccionario define correctamente `inventory_movements` como libro autoritativo append-only, `inventory_balances` como proyección, transferencias en etapas y tránsito separado. La revisión identifica un problema estructural prioritario: `inventory_movements.source_domain/source_id/source_line_id` es una referencia polimórfica que no tiene FK real. La validación solo en backend no satisface el principio de integridad referencial establecido para el proyecto.

También se detectan FK inversas redundantes desde detalles de ajuste/conteo/transferencia/recepción hacia movimientos, mientras el movimiento ya pretende referenciar el documento fuente. Se adopta una dirección canónica: **el movimiento de inventario referencia al detalle de origen; el detalle no guarda movement_id**. El movimiento es el ledger autoritativo y el vínculo se consulta desde ese lado.

## 2. Claves candidatas requeridas

| Tabla | Clave candidata |
|---|---|
| `branches` | `(business_id,id)` |
| `products` | `(business_id,id)` |
| `inventory_balances` | PK `(business_id,branch_id,product_id)` |
| `inventory_movements` | `(business_id,branch_id,product_id,id)` y UNIQUE secuencial por producto/sucursal |
| `inventory_adjustments` | `(business_id,branch_id,id)` |
| `inventory_adjustment_items` | `(business_id,adjustment_id,id,product_id)` |
| `stock_counts` | `(business_id,branch_id,id)` |
| `stock_count_items` | `(business_id,stock_count_id,id,product_id)` |
| `stock_transfers` | `(business_id,id,origin_branch_id,destination_branch_id)` |
| `stock_transfer_items` | `(business_id,transfer_id,id,product_id)` |
| `stock_transfer_dispatches` | `(business_id,transfer_id,id)` |
| `stock_transfer_dispatch_items` | `(business_id,dispatch_id,id,transfer_item_id)` |
| `stock_transfer_receipts` | `(business_id,transfer_id,id)` |
| `stock_transfer_receipt_items` | `(business_id,receipt_id,id,transfer_item_id)` |
| `stock_transfer_discrepancies` | `(business_id,transfer_id,id,transfer_item_id)` |
| `stock_reservations` | `(business_id,branch_id,id)` |
| `stock_reservation_items` | `(business_id,reservation_id,id,product_id)` |

Para FK del ledger a cada detalle fuente, las tablas hijas deben ofrecer clave candidata tenant-safe. La sucursal efectiva se valida con columna redundante en el detalle o constraint trigger que compruebe la sucursal derivada de su cabecera.

## 3. Sustitución de referencia polimórfica en inventory_movements

Eliminar `source_domain`, `source_id` y `source_line_id`. Sustituir por columnas FK tipadas, nullable, con CHECK de exclusividad por `movement_type`:

- `purchase_receipt_item_id`: recepción de compra aceptada.
- `sale_item_id`: salida por venta confirmada.
- `sale_return_receipt_id`: ingreso de devolución de cliente físicamente recibido y aceptado.
- `purchase_return_item_id`: salida física devuelta a proveedor.
- `inventory_adjustment_item_id`: ajuste de inventario aprobado.
- `stock_transfer_dispatch_item_id`: salida en despacho de transferencia.
- `stock_transfer_receipt_item_id`: ingreso en recepción de transferencia.
- `production_consumption_id`: consumo de producción.
- `production_output_id`: salida de producción.
- `reversal_of_movement_id`: referencia al movimiento compensado; no se combina con otra fuente salvo regla de reversión expresamente tipada.

Cada fuente interna usa FK compuesta con `business_id`; la sucursal y producto del movimiento deben coincidir con el detalle origen. Para los detalles que no contienen branch_id/product_id, agregar columnas redundantes de integridad o un constraint trigger diferible que resuelva la cabecera y compruebe la igualdad. No confiar solo en el adaptador backend.

CHECK por tipo:
- compra aceptada → exactamente `purchase_receipt_item_id`.
- venta → exactamente `sale_item_id`.
- devolución cliente → exactamente `sale_return_receipt_id`.
- devolución proveedor → exactamente `purchase_return_item_id`.
- ajuste/conteo conciliado → exactamente `inventory_adjustment_item_id`.
- despacho → exactamente `stock_transfer_dispatch_item_id`.
- recepción → exactamente `stock_transfer_receipt_item_id`.
- producción → exactamente una de consumo/salida según el signo/tipo.
- reversión → `reversal_of_movement_id` y tipo de compensación controlado.
- cualquier tipo manual futuro requiere una entidad/registro tipado de origen o una categoría de movimiento sin fuente documental que exija autorización y motivo; no se agrega un UUID polimórfico libre.

Índice UNIQUE parcial por cada FK fuente impide que el mismo detalle genere dos movimientos. Para operaciones con múltiples efectos legítimos por línea, definir explícitamente una clave de etapa/efecto; no relajar la unicidad sin documentar la granularidad.

## 4. Eliminar referencias inversas a movimientos

Eliminar las siguientes columnas en documentos fuente; la relación se consulta desde `inventory_movements`:
- `inventory_adjustment_items.movement_id`.
- `stock_count_items.movement_id`.
- `stock_transfer_dispatch_items.inventory_movement_id`.
- `stock_transfer_receipt_items.inventory_movement_id`.
- `purchase_receipt_items.accepted_movement_id`.
- `purchase_return_items.inventory_movement_id`.

Las referencias a eventos de costo se mantienen separadas hasta revisar el diccionario de costos. La confirmación exige el par movimiento/costo cuando la política lo requiera; la correlación y el outbox transaccional garantizan atomicidad. No se debe inferir que la FK al evento de costo sustituye la FK al movimiento.

## 5. Saldos y movimientos

- `inventory_balances` PK `(business_id,branch_id,product_id)`; FK a sucursal y producto del mismo comercio.
- `last_movement_id`, si se conserva, debe referenciar `(business_id,branch_id,product_id,id)` para evitar que la proyección apunte al movimiento de otro producto/sucursal.
- `inventory_movements` UNIQUE `(business_id,branch_id,product_id,movement_sequence)`; FK a sucursal, producto, unidad base y membresía.
- `reversal_of_movement_id` debe referenciar movimiento del mismo comercio, sucursal y producto. No se permite revertir dos veces la misma cantidad/importe del movimiento original.
- CHECK `quantity_delta_base <> 0`; `quantity_after=quantity_before+quantity_delta_base`; secuencia estricta por producto/sucursal.
- `quantity_before/after` son snapshots calculados por servidor; proyección y ledger se actualizan en la misma transacción.
- `source_domain/source_id` no debe conservarse como columna paralela una vez que las FK tipadas sean obligatorias.

## 6. Ajustes y conteos

- `inventory_adjustment_items(business_id,adjustment_id)` → cabecera; producto/unidad deben pertenecer al mismo comercio y producto.
- UNIQUE una línea por producto/ajuste, salvo regla de lotes aprobada.
- El ajuste no referencia movimiento desde el detalle; el movimiento referencia el detalle.
- `stock_count_items` pertenece a conteo y producto; la secuencia de corte es por producto/sucursal, no un único snapshot global ambiguo.
- El detalle de conteo no referencia el movimiento generado; el movimiento referencia el ajuste que resulte de la conciliación.
- Conteo no altera stock hasta conciliación; suma y diferencias se calculan contra un corte consistente y locks de saldo.
- Para conteo sin congelamiento, todos los movimientos posteriores al corte se incorporan de manera determinista; si no puede reconstruirse, queda en revisión.
- Un conteo parcial no interpreta productos ausentes como cero.

## 7. Transferencias entre sucursales

### 7.1 Cabecera

`stock_transfers` tiene `origin_branch_id` y `destination_branch_id`. Ambas FK deben incluir `business_id`; CHECK impide que sean iguales. El permiso exige alcance de ambas sucursales.

### 7.2 Renglones

`stock_transfer_items` referencia transferencia, producto y unidad del mismo comercio. Los acumulados `dispatched_quantity`, `received_quantity` y `resolved_difference_quantity` son proyecciones protegidas, reconciliables desde los detalles y eventos; no son valores editables.

Invariante por renglón:
`dispatched = received + resolved_difference + in_transit`.
No permitir negativos ni que despacho supere aprobado.

### 7.3 Despachos

Cada `stock_transfer_dispatches` pertenece a una transferencia. Cada detalle de despacho debe demostrar que:
- el despacho pertenece a esa transferencia;
- el renglón pertenece a la misma transferencia;
- producto/unidad coinciden;
- sucursal del movimiento es `origin_branch_id`.

El detalle no almacena `inventory_movement_id`; `inventory_movements.stock_transfer_dispatch_item_id` referencia el detalle. Despacho, movimiento negativo y evento de costo origen son atómicos.

### 7.4 Recepciones parciales

Cada `stock_transfer_receipts` pertenece a una transferencia. Cada detalle demuestra que el renglón pertenece a la misma transferencia y que la sucursal del movimiento es `destination_branch_id`. El detalle no almacena `inventory_movement_id`; el movimiento referencia `stock_transfer_receipt_item_id`.

La cantidad recibida aceptada reduce tránsito e incrementa destino en la misma transacción; dañada/no aceptada queda en diferencia y no entra al stock disponible. El costo destino conserva snapshot de origen.

### 7.5 Diferencias

`stock_transfer_discrepancies` debe referenciar transferencia y renglón exactos; si identifica despacho/recepción, cada detalle debe pertenecer a esa transferencia/renglón. CHECK exige al menos un detalle de despacho o recepción, y no permite que ambos sean de transferencias distintas. Las diferencias confirmadas son append-only y solo se resuelven mediante evento compensatorio.

## 8. Reservas

El modelo de reservas se completa junto con pedidos/ventas, pero las FK deben asegurar:
- reserva a comercio/sucursal;
- reserva a pedido y cliente cuando corresponda;
- detalle a producto del mismo comercio;
- una reserva activa no excede disponibilidad al confirmarse;
- consumo de reserva y movimiento de venta son una sola transición lógica; no duplican salida;
- eventos de liberación/expiración son idempotentes y server-side;
- la proyección reserved_quantity se reconstruye desde reservas/eventos, no desde stock físico.

## 9. Integración de costos

Cada movimiento que requiere valuación tiene un evento de costo tipado al mismo origen, comercio, sucursal y producto. Se debe cerrar en el diccionario de costos la misma sustitución de fuentes polimórficas por FK tipadas y eliminar referencias inversas duplicadas si las hubiera.

Transferencia mantiene costo de origen; venta no se repricia; devolución física requiere evento de costo correspondiente; stock negativo conserva último promedio válido y regulariza capas FIFO sin reescribir movimientos históricos.

## 10. Casos de aceptación

1. Movimiento de tenant A no referencia producto/sucursal/documento de tenant B.
2. Movimiento de producto X no puede apuntar a detalle fuente de producto Y.
3. Movimiento de sucursal A no puede apuntar a detalle fuente cuya cabecera sea de sucursal B.
4. Un detalle de compra no genera dos movimientos positivos.
5. Un renglón de venta no genera dos salidas.
6. Una devolución de cliente solo genera ingreso tras recepción física usable.
7. Una devolución a proveedor solo genera salida al despachar físicamente.
8. Ajuste y conteo no modifican stock hasta confirmación.
9. Movimiento de transferencia despachada no incrementa destino.
10. Recepción parcial incrementa destino una sola vez y por cantidad aceptada.
11. Detalle de despacho/recepción de otra transferencia: rechazo.
12. Diferencia de transferencia no reduce tránsito hasta resolución.
13. Reversión del movimiento de otro producto/sucursal: rechazo.
14. Dos movimientos concurrentes no reutilizan secuencia ni sobrescriben quantity_before/after.
15. Reconstrucción de inventory_balances coincide con ledger.
16. Operaciones offline no autorizadas no se confirman al sincronizar.

## 11. Pendientes antes del DDL

1. Confirmar el catálogo de fuentes tipadas de inventario y sus tablas exactas de origen.
2. Aprobar eliminación de las FK inversas movement_id/inventory_movement_id.
3. Definir si se agregan branch_id/purchase_id/transfer_id redundantes a detalles o se usan constraint triggers diferibles.
4. Completar la tipificación de fuentes en `product_cost_events` y sus claves candidatas.
5. Cerrar reservas junto con pedidos/ventas.
6. Definir entidad/eventos de resolución de diferencias y granularidad de efectos por etapa.
7. Completar RLS, constraints agregadas y pruebas de concurrencia/recuperación.

## 12. Conclusión

La integridad del inventario requiere abandonar las referencias polimórficas libres y adoptar FK tipadas desde el ledger hacia sus detalles fuente. La eliminación de FK inversas simplifica el modelo y evita duplicar la relación. Transferencias, ajustes, conteos, compras, ventas y devoluciones quedan vinculados por tenant, producto y sucursal con validaciones declarativas o triggers explícitos.

Esta revisión es documental. No se creó DDL, migración, tabla PostgreSQL, API ni código de aplicación. No se modificó Natural Claus.


## Reconciliación documental posterior — 18 de diciembre de 2026

Al contrastar esta revisión con el diccionario físico vigente en `main`, se constata que el hallazgo inicial sobre `inventory_movements.source_domain/source_id/source_line_id` quedó resuelto documentalmente: el diccionario actual no define esas columnas y establece FK tipadas por fuente, CHECK según `movement_type`, unicidad parcial por detalle de origen y referencia unidireccional desde el movimiento hacia el detalle. Por tanto, el hallazgo de referencia polimórfica se considera **resuelto en la especificación del diccionario**, no en PostgreSQL.

También se mantiene la eliminación de FK inversas `movement_id/inventory_movement_id` en detalles fuente. Continúan pendientes la aprobación del catálogo completo de fuentes, las tuplas FK definitivas, las restricciones diferibles/trigger necesarias, la granularidad de efectos por etapa y las pruebas de concurrencia/RLS. Esta nota actualiza el estado documental sin borrar el registro histórico del hallazgo.

## 13. Reconciliación con el diccionario físico vigente — lote 3, 18 de diciembre de 2026

Esta sección posterior prevalece sobre cualquier requisito de las secciones anteriores que contradiga el diccionario físico actualizado y la auditoría de cobertura del lote.

1. **Fuentes de movimientos:** la referencia polimórfica `source_domain/source_id/source_line_id` quedó sustituida por columnas FK tipadas y CHECK por `movement_type` en `DICCIONARIO_FISICO_INVENTARIO_MOVIMIENTOS.md`. Se conserva la dirección única: el movimiento referencia el detalle fuente; los detalles no guardan FK inversa al movimiento.
2. **Saldos:** `inventory_balances.last_movement_id` referencia la clave candidata `inventory_movements(business_id,branch_id,product_id,id)`.
3. **Ajustes:** `inventory_adjustments` declara clave candidata tenant/id/sucursal; `inventory_adjustment_items` conserva `branch_id` snapshot y clave candidata tenant/sucursal/id/producto. La aprobación usa la evidencia común versionada.
4. **Transferencias:** la cabecera mantiene claves candidatas para origen y destino; despachos y recepciones conservan la sucursal efectiva. Sus detalles contienen transferencia, renglón, producto, unidad y sucursal para las FK exactas hacia movimientos y eventos de costo. Se admiten claves candidatas adicionales para enlazar detalle y ledger, sin reemplazar las claves compuestas de tenant.
5. **Diferencias:** `stock_transfer_discrepancies` es el hecho inmutable de detección. La resolución ya no actualiza ese hecho: se registra en la nueva entidad `stock_transfer_discrepancy_events`, append-only, con secuencia, idempotencia, actor, compensación y fuentes tipadas. Su estado actual es una proyección derivada.
6. **Reservas:** la unicidad vigente de `stock_reservation_items` es `(business_id,stock_reservation_id,web_order_item_id)`, no reserva+producto, porque un pedido puede contener varias líneas del mismo producto.
7. **RLS:** el acceso a transferencias valida cada extremo. Despacho exige alcance de origen; recepción, de destino; la resolución valida el alcance de la sucursal/efecto correspondiente. Los eventos de discrepancia son inmutables.

La auditoría [AUDITORIA_COBERTURA_COLUMNAS_INVENTARIO_TRANSFERENCIAS_2026-12-18.md](AUDITORIA_COBERTURA_COLUMNAS_INVENTARIO_TRANSFERENCIAS_2026-12-18.md) contiene el cotejo entidad por entidad y las brechas que permanecen abiertas. Esta reconciliación no genera DDL ni afirma que las FK, triggers, políticas RLS o pruebas estén implementados.
