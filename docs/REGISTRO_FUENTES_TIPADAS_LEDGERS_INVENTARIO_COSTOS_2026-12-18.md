# Registro de fuentes tipadas de los ledgers de inventario y costos

**Fecha:** 18/12/2026  
**Estado:** cotejo físico por dominio, pre-DDL. No es migración ni acredita constraints desplegadas.

## 1. Objetivo y alcance

Este registro contrasta las columnas fuente de:

- `inventory_movements`, libro append-only de variaciones físicas.
- `product_cost_events`, libro append-only de impactos de valuación.

con los diccionarios físicos de ventas/devoluciones, inventario/transferencias, compras/devoluciones a proveedor, producción, costos/stock negativo y sincronización/dispositivos.

Se distingue entre:
- **Cerrado documentalmente:** la fuente declara una clave candidata compatible con la tupla del ledger.
- **Parcial:** la entidad fuente y el sentido de relación están identificados, pero falta una clave candidata exacta, una columna redundante o una regla de igualdad entre dominios.
- **No cerrado:** no se puede escribir una FK física completa sin una decisión adicional.

No se deduce una FK solo por igualdad de nombres o por existencia de UUID. Una FK no demuestra por sí sola coincidencia de sucursal/producto/unidad si esas columnas no forman parte de la clave referenciada.

## 2. Contrato común de las dos tablas ledger

Ambas tablas conservan `business_id`, `branch_id` y `product_id`; movimientos conserva además `base_unit_id`. Las claves candidatas declaradas para los ledgers son:

- `inventory_movements UNIQUE (business_id,branch_id,product_id,id)`.
- `product_cost_events UNIQUE (business_id,branch_id,product_id,id)`.

Reglas:
1. Cada fuente de efecto físico/costo debe ser tipada; no se admite `source_type/source_id/source_line_id` polimórfico.
2. La FK tenant-safe directa debe incluir `business_id`.
3. Para un efecto que debe coincidir en sucursal y producto, la FK debe incluir también `branch_id,product_id`, o un constraint trigger diferible/servicio transaccional debe verificar esas igualdades bajo locks.
4. Para fuentes con unidad física, verificar `source.base_unit_id = inventory_movements.base_unit_id) y la unidad del producto. No agregar `base_unit_id` a `product_cost_events`; se deriva de `products.base_unit_id` y de la fuente/movimiento.
5. Los índices parciales UNIQUE por fuente solo corresponden cuando el contrato del dominio fija un único efecto ledger por detalle fuente. Para eventos de política y otras relaciones de cardinalidad múltiple, no imponer unicidad simple.
6. Los detalles fuente no almacenan una FK inversa a movimientos ni eventos de costo. La dirección de la referencia evita ciclos de inserción.
7. Un movimiento y su evento de costo, cuando ambos aplican, se confirman atómicamente. La FK del evento de costo apunta al movimiento; no se crea FK inversa desde movimientos.

## 3. `inventory_movements`: fuente por tipo

La tabla siguiente registra la mejor tupla derivable de los documentos actuales y la brecha exacta que falta cerrar.

| Tipo | Columna fuente | Fuente física | Tupla candidata para el ledger | Estado / condición |
|---|---|---|---|---|
| `purchase_receipt` | `purchase_receipt_item_id` | `purchase_receipt_items` | `(business_id,purchase_receipt_item_id)` → `(business_id,id)` | Cerrado en el manifiesto de cadena. UNIQUE parcial por fuente. La sucursal/producto/unidad se validan con la cadena recepción/detalle/producto y el trigger diferible ya diseñado. |
| `sale_issue` | `sale_item_id` | `sale_items` | Propuesta mínima `(business_id,sale_item_id)` → `(business_id,id)` | Parcial. El diccionario de ventas declara UNIQUE `(business_id,sale_id,line_number)`, pero no declara UNIQUE `(business_id,id)` ni una clave candidata que incluya sucursal/producto. Formalizar UNIQUE fuente tenant-safe y validar venta, sucursal, producto, unidad y cantidad; alternativamente declarar una clave compuesta y redundar sus columnas en el ledger. |
| `sale_reversal` | `sale_reversal_item_id` + `reversal_of_movement_id` | `sale_reversal_items` + `inventory_movements` original | `(business_id,branch_id,sale_reversal_item_id,product_id)` → `sale_reversal_items(business_id,branch_id,id,product_id)`; y autorreferencia `(business_id,branch_id,product_id,reversal_of_movement_id)` → movimiento original | Cerrado documentalmente. El detalle debe pertenecer al mismo producto/sucursal y a la venta original; el movimiento original debe ser el `sale_issue` correspondiente. UNIQUE parcial por detalle de reversión. |
| `customer_return_receipt` | `sale_return_receipt_id` | `sale_return_receipts` | Propuesta mínima `(business_id,sale_return_receipt_id)` → `(business_id,id)` | Parcial. El diccionario identifica la recepción física y su detalle de devolución, pero no publica una clave candidata completa ni `product_id` en la recepción. Formalizar UNIQUE tenant-safe y validar sucursal/producto/unidad/cantidad contra `sale_return_items` y la devolución; la sucursal receptora puede diferir de la venta original. |
| `supplier_return_dispatch` | `purchase_return_item_id` | `purchase_return_items` | `(business_id,purchase_return_item_id)` → `(business_id,id)` | Cerrado para la FK fuente en manifiesto de cadena. La sucursal/producto/unidad se validan por la cadena de devolución y detalle, incluyendo despacho físico. UNIQUE parcial por fuente. |
| `adjustment` | `inventory_adjustment_item_id` | `inventory_adjustment_items` | `(business_id,branch_id,inventory_adjustment_item_id,product_id)` → `(business_id,branch_id,id,product_id)` | Cerrado documentalmente: el detalle declara UNIQUE `(business_id,branch_id,id,product_id)`. La unidad base también debe coincidir; está en el detalle y en el ledger, pero no integra esa clave, por lo que requiere trigger/servicio o una clave candidata ampliada. UNIQUE parcial por fuente. |
| `transfer_out` | `stock_transfer_dispatch_item_id` | `stock_transfer_dispatch_items` | `(business_id,branch_id,product_id,stock_transfer_dispatch_item_id)` → `(business_id,branch_id,product_id,id)` | Cerrado documentalmente: el detalle declara UNIQUE `(business_id,branch_id,product_id,id)`. La fuente valida sucursal origen; UNIQUE parcial por detalle de despacho. |
| `transfer_in` | `stock_transfer_receipt_item_id` | `stock_transfer_receipt_items` | `(business_id,branch_id,product_id,stock_transfer_receipt_item_id)` → `(business_id,branch_id,product_id,id)` | Cerrado documentalmente: el detalle declara UNIQUE `(business_id,branch_id,product_id,id)`. La fuente valida sucursal destino; UNIQUE parcial por detalle de recepción. |
| `production_consumption` | `production_consumption_id` | `production_consumptions` | Candidata requerida: `(business_id,branch_id,product_id,production_consumption_id)` → `(business_id,branch_id,product_id,id)` | Parcial. El detalle tiene business/branch/product, pero solo declara UNIQUE `(business_id,production_order_id,recipe_item_id)`. Agregar/confirmar UNIQUE compuesto para el ledger y demostrar que orden, receta y unidad corresponden a la sucursal. UNIQUE parcial por detalle si se mantiene un movimiento por consumo. |
| `production_output` | `production_output_id` | `production_outputs` | Candidata requerida: `(business_id,branch_id,product_id,production_output_id)` → `(business_id,branch_id,product_id,id)` | Parcial. El detalle contiene business/branch/product; UNIQUE `(business_id,production_order_id,product_id)` es condicional al único producto de salida por orden y no sustituye la clave compuesta del ledger. Formalizar UNIQUE compuesto. UNIQUE parcial por detalle. |
| `reversal` | `reversal_of_movement_id` | `inventory_movements` | `(business_id,branch_id,product_id,reversal_of_movement_id)` → `(business_id,branch_id,product_id,id)` | Cerrado documentalmente. La compensación es append-only y debe validar que el tipo original sea compensable y que el acumulado de reversos no supere el original. No imponer UNIQUE simple al original si se permiten compensaciones parciales. |

### 3.1 Contexto de sucursal, producto, unidad y actor

- Sucursal: `(business_id,branch_id)` → `branches(business_id,id)`.
- Producto: `(business_id,product_id)` → `products(business_id,id)`.
- Unidad: `(business_id,base_unit_id)` → `units_of_measure(business_id,id)`.
- Actor: `(business_id,created_by_membership_id)` → `business_memberships(business_id,id)`, nullable cuando el evento sea de sistema.
- Dispositivo: `(business_id,device_registration_id)` → `business_device_registrations(business_id,id)`, nullable. El diccionario de dispositivos declara UNIQUE `(business_id,id)`; la registración global mantiene además el vínculo con `registered_devices`, usuario y membresía. Si se informa dispositivo, el servicio debe verificar que está activo y que su membresía/usuario coinciden con el contexto autenticado. No reemplazar la FK por una referencia UUID global sin tenant.
- Actor y dispositivo son relaciones independientes: la FK de membresía no prueba que sea la membresía titular de la registración del dispositivo. La igualdad se valida en el servicio o constraint trigger cuando el comando exige esa correspondencia.

Los índices hijos deben cubrir las tuplas en el orden exacto. Para las FK nullable puede utilizarse índice parcial `WHERE columna IS NOT NULL`, siempre que cubra todas las filas sujetas a la FK.

## 4. `product_cost_events`: fuente por tipo

| event_type | Columna fuente | Fuente física | Tupla candidata / validación | Estado |
|---|---|---|---|---|
| `purchase_receipt` | `purchase_receipt_item_id` | `purchase_receipt_items` | `(business_id,purchase_receipt_item_id)` → `(business_id,id)` | Cerrado para FK fuente en manifiesto de cadena; sucursal/producto/cantidad/unidad por cadena y trigger diferible. UNIQUE parcial por fuente. |
| `sale_issue` | `sale_item_id` | `sale_items` | `(business_id,sale_item_id)` → `(business_id,id)` | Parcial. Falta clave candidata tenant-safe y validación compuesta de sucursal/producto/unidad/cantidad. |
| `negative_stock_provisional` | `sale_item_id` | `sale_items` | Misma fuente tenant-safe de `sale_issue` | Parcial. Definir si puede coexistir con otro evento para el mismo renglón; no imponer UNIQUE global por `sale_item_id` hasta cerrar la cardinalidad por efecto. |
| `adjustment` | `inventory_adjustment_item_id` | `inventory_adjustment_items` | `(business_id,branch_id,inventory_adjustment_item_id,product_id)` → `(business_id,branch_id,id,product_id)` | Cerrado para tenant/sucursal/producto; unidad base requiere comparación adicional. UNIQUE parcial por fuente/efecto. |
| `transfer_out` | `stock_transfer_dispatch_item_id` | `stock_transfer_dispatch_items` | `(business_id,branch_id,product_id,stock_transfer_dispatch_item_id)` → `(business_id,branch_id,product_id,id)` | Cerrado documentalmente. UNIQUE parcial por detalle. |
| `transfer_in` | `stock_transfer_receipt_item_id` | `stock_transfer_receipt_items` | `(business_id,branch_id,product_id,stock_transfer_receipt_item_id)` → `(business_id,branch_id,product_id,id)` | Cerrado documentalmente. UNIQUE parcial por detalle. |
| `customer_return` | `sale_return_receipt_id` | `sale_return_receipts` | Propuesta mínima `(business_id,sale_return_receipt_id)` → `(business_id,id)` | Parcial. Falta clave candidata publicada y validación de sucursal/producto/unidad/cantidad contra la devolución física y su renglón. |
| `supplier_return` | `purchase_return_item_id` | `purchase_return_items` | `(business_id,purchase_return_item_id)` → `(business_id,id)` | Cerrado para FK fuente; sucursal/producto/unidad por cadena y trigger diferible. UNIQUE parcial por fuente. |
| `negative_stock_regularization` | `negative_stock_cost_regularization_item_id` | `negative_stock_cost_regularization_items` | Propuesta mínima `(business_id,negative_stock_cost_regularization_item_id)` → `(business_id,id)` | Parcial. El detalle declara business/regularization/layer/quantity, pero no branch/product. La cabecera sí declara business/branch/product y XOR de recepción fuente. Debe agregarse una clave redundante compatible o validar mediante trigger que detalle→cabecera→recepción y capa conservan tenant/sucursal/producto. |
| `policy_transition` | `costing_policy_history_id` | `costing_policy_history` | Propuesta mínima `(business_id,costing_policy_history_id)` → `(business_id,id)` | Parcial. La entidad de historial es tenant-scoped; no representa por sí sola una sucursal/producto. Definir si la transición genera un evento por producto/sucursal y validar la elegibilidad/alcance en servicio. No crear FK compuesta falsa que atribuya sucursal al historial. |
| `reversal` | `reversal_of_event_id` | `product_cost_events` | `(business_id,branch_id,product_id,reversal_of_event_id)` → `(business_id,branch_id,product_id,id)` | Cerrado documentalmente. El evento original debe ser compatible con el tipo de reversión y los acumulados no superar el original. No imponer UNIQUE simple si hay compensaciones parciales. |
| Reversión de venta | `sale_reversal_item_id` + `reversal_of_event_id` | `sale_reversal_items` + evento original | `(business_id,branch_id,sale_reversal_item_id,product_id)` → `sale_reversal_items(business_id,branch_id,id,product_id)`; autorreferencia compuesta al evento original | Cerrado documentalmente en §17.1–17.2 del diccionario de costos y matriz §13.1. El evento original debe ser el `sale_issue` de la misma venta/renglón; el movimiento compensatorio positivo debe coincidir. UNIQUE parcial por `sale_reversal_item_id`. |

### 4.1 Movimiento correlacionado

Cuando el evento de costo afecta físicamente stock:

`(business_id,branch_id,product_id,inventory_movement_id)` → `inventory_movements(business_id,branch_id,product_id,id)`.

El índice hijo documentado es no único y parcial por `inventory_movement_id IS NOT NULL`. No se cambia a UNIQUE sin cerrar si el dominio permite más de un evento de valuación asociado a un movimiento (por ejemplo, desgloses o ajustes de valor). El movimiento y el evento de costo deben coincidir también en la fuente tipada; la igualdad no se prueba con dos FK independientes inconexas.

### 4.2 Unidad base y costo

- `product_cost_events` no incorpora `base_unit_id`; se deriva de `products.base_unit_id` y del detalle fuente.
- Para eventos físicos: unidad del producto = unidad del detalle = unidad del movimiento. Comparación exacta bajo validación diferible/servicio.
- Para eventos no físicos (`policy_transition` o ajuste puramente valuatorio), la fuente tipada y el motivo deben estar presentes; `inventory_movement_id` puede ser NULL conforme a la política del evento.
- `value_delta` no se deriva por presunción de `quantity_delta × unit_cost`; su fórmula sigue pendiente por tipo de evento y política contable.

## 5. Matriz resumida de cierre

| Dominio fuente | Inventario | Costos | Bloqueo principal |
|---|---|---|---|
| Recepción de compra | Cerrado en cadena | Cerrado en cadena | Trigger diferible valida sucursal/producto/unidad/cantidad |
| Renglón de venta | Parcial | Parcial | Clave candidata tenant-safe y coincidencia de sucursal/producto/unidad |
| Reversión integral de venta | Cerrado | Cerrado | Validar que apunte al hecho original correcto y límites acumulados |
| Recepción física de devolución cliente | Parcial | Parcial | Clave candidata, producto derivado y sucursal receptora |
| Devolución física a proveedor | Cerrado en cadena | Cerrado en cadena | Validación diferible de la cadena |
| Ajuste inventario | Cerrado para tenant/sucursal/producto | Cerrado para tenant/sucursal/producto | Igualdad de unidad base |
| Despacho de transferencia | Cerrado | Cerrado | Clave candidata compuesta ya declarada |
| Recepción de transferencia | Cerrado | Cerrado | Clave candidata compuesta ya declarada |
| Consumo producción | Parcial | Parcial | Agregar clave candidata ledger compuesta |
| Salida producción | Parcial | Parcial | Agregar clave candidata ledger compuesta |
| Regularización stock negativo | No aplica a movimientos | Parcial | Detalle no lleva branch/product; validación por cabecera/capa |
| Transición de política de costo | No aplica a movimientos | Parcial | Alcance por producto/sucursal no expresado en fuente |
| Dispositivo/actor | Parcial de contexto | Parcial de contexto | FK tenant-safe y correspondencia usuario/membresía/dispositivo |

## 6. Índices hijos a materializar o cotejar

1. Mantener los índices UNIQUE parciales ya documentados para fuentes de recepción y devolución a proveedor en ambos ledgers.
2. Crear/cotejar UNIQUE parcial por `sale_reversal_item_id` en ambos ledgers; la granularidad de reversión integral por renglón es uno a uno.
3. Para ajustes y transferencias, índices parciales con las tuplas compuestas exactas; UNIQUE si el contrato fija un efecto por detalle fuente.
4. Para `sale_item_id`, `sale_return_receipt_id`, producción y regularización, no crear índices UNIQUE definitivos hasta que la clave candidata y la cardinalidad del efecto estén formalizadas.
5. Para `costing_policy_history_id`, usar índice de consulta por tenant/producto/sucursal/política según patrón real; no un UNIQUE simple por historial si una transición afecta muchos productos.
6. La FK autorreferente de reversos necesita índice hijo por tenant/sucursal/producto/ID referenciado; permitir múltiples compensaciones cuando la política admita reversión parcial.
7. El índice no único de `product_cost_events.inventory_movement_id` permanece no único hasta que se cierre formalmente la cardinalidad.
8. El cierre físico final requiere cotejo de `pg_constraint`, `pg_index`, `pg_class`, `pg_attribute`, predicados, validez e índices duplicados. La documentación no demuestra su existencia.

## 7. Decisiones que deben incorporarse a los diccionarios maestros

1. Declarar claves candidatas tenant-safe explícitas para `sale_items` y `sale_return_receipts`, o formalizar las validaciones diferibles con sus columnas exactas.
2. Completar la clave candidata compuesta de `production_consumptions` y `production_outputs` para que los ledgers prueben tenant/sucursal/producto.
3. Completar la ruta de `negative_stock_cost_regularization_items` a cabecera, capa y recepción fuente con tenant/sucursal/producto consistentes.
4. Precisar cardinalidad de eventos `sale_issue` y `negative_stock_provisional` por renglón de venta para definir índices UNIQUE parciales.
5. Precisar el alcance de `costing_policy_history` y su relación con cada evento de costo por producto/sucursal.
6. Confirmar el vínculo de dispositivo/actor en movimientos creados por operaciones offline, sin permitir que un UUID de dispositivo sustituya la identidad autenticada.
7. Cerrar índices hijos y CHECK/XOR exhaustivos por cada `movement_type` y `event_type`, incluyendo fuentes de reversión y fuentes no físicas.
8. Para cada FK, fijar explícitamente `ON DELETE` y `ON UPDATE`; regla documental por defecto: RESTRICT para historia y maestros referenciados, sin cascada destructiva.

## 8. Dictamen

El registro reduce las relaciones pendientes a brechas concretas por dominio. Quedan relaciones que pueden describirse con tuplas compuestas y otras que todavía necesitan claves candidatas o validaciones transaccionales. No se presenta como cerrado aquello que el diccionario fuente no demuestra.

No se generó DDL, migración, función ni trigger. No se consultó ni modificó una base PostgreSQL. No se ejecutó el harness. M06 continúa bloqueado hasta cerrar las claves candidatas faltantes, los índices hijos, CHECK/XOR, RLS/ACL y las pruebas reproducibles.


## 9. Resolución documental de claves candidatas y cardinalidades — 18/12/2026

Esta sección actualiza y reemplaza los estados parciales de §§4–7 luego de incorporar las tuplas exactas a los diccionarios maestros.

| Fuente | FK de `inventory_movements` | FK de `product_cost_events` | Cardinalidad/índice hijo |
|---|---|---|---|
| Renglón venta | `(business_id,branch_id,product_id,sale_item_id)` → `sale_items(business_id,branch_id,product_id,id)` | misma tupla con `sale_item_id` | Movimiento: UNIQUE parcial por tupla. Costos: UNIQUE parcial separado por `event_type='sale_issue'` y `'negative_stock_provisional'`; ambos pueden coexistir para el mismo renglón, uno por tipo. |
| Recepción devolución cliente | `(business_id,sale_return_receipt_id)` → `sale_return_receipts(business_id,id)` | misma tupla con `sale_return_receipt_id` | UNIQUE parcial por tupla en ambos ledgers; solo una recepción aceptada/utilizable genera cada efecto. Trigger diferible deriva producto por el renglón original y valida sucursal, condición, cantidad y unidad. |
| Consumo producción | `(business_id,branch_id,product_id,production_consumption_id)` → `production_consumptions(business_id,branch_id,product_id,id)` | misma tupla con `production_consumption_id` | UNIQUE parcial por tupla en ambos ledgers; un movimiento y un evento por detalle. |
| Salida producción | `(business_id,branch_id,product_id,production_output_id)` → `production_outputs(business_id,branch_id,product_id,id)` | misma tupla con `production_output_id` | UNIQUE parcial por tupla en ambos ledgers; un movimiento y un evento por detalle. |
| Regularización stock negativo | No aplica | `(business_id,negative_stock_cost_regularization_item_id)` → `negative_stock_cost_regularization_items(business_id,id)` | UNIQUE parcial en eventos. Trigger diferible resuelve detalle → cabecera → capa/recepción y valida tenant/sucursal/producto/cantidad. |
| Transición política | No aplica | `(business_id,costing_policy_history_id)` → `costing_policy_history(business_id,id)` | Índice no único `(business_id,costing_policy_history_id,branch_id,product_id)`; una transición de comercio puede afectar múltiples productos/sucursales. Servicio/trigger valida el alcance. |

### 9.1 Claves candidatas nuevas en fuentes

- `sale_items`: UNIQUE `(business_id,branch_id,product_id,id)`; se conservan las claves existentes por venta/renglón.
- `sale_return_receipts`: UNIQUE `(business_id,id)`. No se agregan columnas de producto/unidad; se resuelven por la cadena del detalle original.
- `production_consumptions` y `production_outputs`: cada una UNIQUE `(business_id,branch_id,product_id,id)`,  además de sus UNIQUE funcionales actuales.
- `negative_stock_cost_regularization_items`: UNIQUE `(business_id,id)`,  manteniendo la clave de pertenencia a regularización/capa.
- `costing_policy_history`: UNIQUE `(business_id,id)`.

### 9.2 Eventos e integridad

`product_cost_events` incorpora `production_consumption_id UUID NULL` y `production_output_id UUID NULL`, y los tipos `production_consumption` y `production_output`. Los CHECK por tipo deben exigir exclusivamente su fuente respectiva y `inventory_movement_id` correlacionado. Consumo es negativo; producción usable es positiva. El evento de política puede carecer de movimiento físico.

Las FK históricas se especifican `ON DELETE RESTRICT ON UPDATE RESTRICT`. No se crea FK inversa desde fuente a ledger ni se agregan columnas `branch_id/product_id` a detalles de regularización o recepción de devolución cuando pueden derivarse con integridad diferible.

## 10. Estado actualizado

Quedan cerradas documentalmente las claves candidatas y tuplas de venta, recepción de devolución cliente, producción, regularización y política descritas en §9. Esto no significa que estén creadas en PostgreSQL. Siguen pendientes el inventario completo de FK de sucursal/producto/unidad/membresía/dispositivo, índices de soporte de todas las demás relaciones, expresiones SQL ejecutables de CHECK/XOR, defaults/acciones por constraint, RLS/ACL y pruebas ejecutadas. M06 permanece bloqueado.

### 9.3 Índice de soporte completo para la FK de `sale_item_id` en costos

Además de los dos índices UNIQUE parciales por `event_type`, `product_cost_events` requiere un índice B-tree no único `(business_id,branch_id,product_id,sale_item_id) WHERE sale_item_id IS NOT NULL`. La FK cubre ambos tipos de evento y el índice de soporte debe cubrir todas las filas no nulas; los índices parciales por tipo solo imponen la cardinalidad de cada efecto y no sustituyen ese índice general.


## 11. Cierre del catálogo y XOR de fuentes de ambos ledgers — 18/12/2026

Los diccionarios maestros incorporan ahora matrices exhaustivas de tipos y fuentes:

- `inventory_movements`: once `movement_type`, con fuente exclusiva por tipo, salvo `sale_reversal`, que exige simultáneamente `sale_reversal_item_id` y `reversal_of_movement_id`. El tipo `reversal` genérico exige solo el movimiento original y no puede sustituir la cancelación tipada de venta.
- `product_cost_events`: trece `event_type`, incluyendo `production_consumption` y `production_output`; cada tipo exige su fuente exclusiva, con la excepción controlada de `reversal`, que siempre exige `reversal_of_event_id` y exige además `sale_reversal_item_id) solo para cancelación integral de venta.
- `inventory_movement_id) se trata como correlación física, no como fuente del XOR. Se especifica presencia obligatoria para eventos físicos, ausencia para política y regularización de stock negativo, y condicional para ajuste/reversión valuatorios.
- Se fija que regularización de stock negativo es un evento de valuación sin segundo movimiento físico; la recepción conserva su propio movimiento/evento.
- Se fija que `negative_stock_provisional` corresponde solo a la fracción de venta que excede el stock disponible y puede coexistir con `sale_issue` para el mismo renglón.

### 11.1 Pendientes cuantitativos y de validación

No se inventa fórmula global de `value_delta`, fórmula de devolución inventariable ni regla de redondeo de diferencias. La cuantía de `negative_stock_provisional` se limita a la porción no cubierta y la regularización no crea cantidad física, pero la ecuación monetaria y la liquidación de capas requieren cierre contable. También deben verificarse los CHECK de signo/ceros de ajustes y reversos parciales, la correlación exacta de movimiento-evento y el comportamiento de todos los índices en PostgreSQL.

### 12. Partición cuantitativa de la venta y propuesta monetaria inicial — 18/12/2026

La auditoría cuantitativa posterior precisa que el movimiento físico de venta conserva la cantidad total `Q_s`, mientras los eventos de costo particionan la cantidad valuada: `sale_issue = -C` para la parte cubierta y `negative_stock_provisional = -P` para la parte descubierta, con `C + P = Q_s`. Si una parte es cero, no se crea el evento correspondiente. Cuando ambos existen, comparten el mismo `inventory_movement_id`; no son movimientos independientes. Esta precisión sustituye cualquier lectura anterior que atribuyera toda la cantidad vendida a `sale_issue` y agregara nuevamente `P` al evento provisional.

Se registra además una propuesta de ecuaciones candidatas para `purchase_receipt`, `sale_issue`, `negative_stock_provisional` y `negative_stock_regularization`, con el signo de regularización opuesto a la diferencia `q × (c_receipt - c_provisional)` para ajustar el valor provisional negativo. La propuesta no se considera decisión contable aprobada: siguen pendientes moneda snapshot, semántica formal de `value_delta`, redondeo, costo unitario congelado en venta y pruebas de reconstrucción/concurrencia.

La matriz de fuentes/XOR queda cerrada en documentación; no equivale a constraints creados ni a pruebas ejecutadas. M06 permanece bloqueado.
