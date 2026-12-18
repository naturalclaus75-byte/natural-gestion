# Manifiesto físico de FK e índices — recepciones/devoluciones, inventario y costos

**Fecha:** 18/12/2026  
**Estado:** especificación documental pre-DDL; no acredita constraints ni índices creados.  
**Base:** diccionarios físicos vigentes de compras/recepciones, inventario y catálogo/costos; cierre de cadena del mismo día.

## 1. Dictamen y corrección de modelo

Se fijan las tuplas exactas para las cuatro referencias tipadas a detalles fuente y la referencia del evento de costo al movimiento. Se mantiene la dirección ledger → documento fuente y evento de costo → movimiento.

**Corrección importante sobre unidad:** product_cost_events no declara una columna base_unit_id. No se inventa esa columna ni una FK inexistente. La unidad del evento de costo es implícitamente la unidad base del producto (products.base_unit_id). El trigger compara:
- purchase_receipt_items.base_unit_id o purchase_return_items.base_unit_id;
- products.base_unit_id del mismo comercio/producto;
- inventory_movements.base_unit_id.

La coincidencia de unidad del evento se demuestra por su product_id y la relación tenant-safe con products; no por una columna duplicada en product_cost_events.

## 2. Claves candidatas padre requeridas

| Tabla padre | Clave candidata exacta | Situación documental |
|---|---|---|
| purchase_receipt_items | UNIQUE (business_id,id) | Agregar; no sustituye las claves actuales de pertenencia a recepción/compra. |
| purchase_return_items | UNIQUE (business_id,id) | Agregar; no sustituye UNIQUE (business_id,return_id,id) ni las claves de cadena de origen. |
| inventory_movements | UNIQUE (business_id,branch_id,product_id,id) | Ya declarada; es destino de la FK compuesta del evento de costo. |
| products | UNIQUE (business_id,id) | Ya declarada; soporta la referencia tenant-safe del producto. |

No se elimina ninguna clave candidata existente. Las claves (business_id,receipt_id,id,purchase_item_id) y (business_id,purchase_id,id,purchase_item_id,product_id) de recepción, y (business_id,return_id,id) / (business_id,return_id,id,purchase_receipt_item_id,purchase_item_id,product_id) de devolución siguen cumpliendo sus usos actuales.

## 3. FK exactas — columnas hija → columnas padre

Todas las FK listadas usan ON DELETE RESTRICT; los ledgers y documentos confirmados son inmutables y no se borran en cascada. Las invariantes que recorren cabeceras y comparan cantidades se implementan con constraint trigger DEFERRABLE INITIALLY DEFERRED.

| ID lógico | Tabla hija y columnas, en orden | Tabla padre y columnas, en orden | Nullability / condición |
|---|---|---|---|
| FK-IM-PR | inventory_movements(business_id,purchase_receipt_item_id) | purchase_receipt_items(business_id,id) | purchase_receipt_item_id NULLABLE; obligatorio si movement_type='purchase_receipt'. |
| FK-IM-RT | inventory_movements(business_id,purchase_return_item_id) | purchase_return_items(business_id,id) | purchase_return_item_id NULLABLE; obligatorio si movement_type='supplier_return_dispatch'. |
| FK-PCE-PR | product_cost_events(business_id,purchase_receipt_item_id) | purchase_receipt_items(business_id,id) | purchase_receipt_item_id NULLABLE; obligatorio si event_type='purchase_receipt'. |
| FK-PCE-RT | product_cost_events(business_id,purchase_return_item_id) | purchase_return_items(business_id,id) | purchase_return_item_id NULLABLE; obligatorio si event_type='supplier_return'. |
| FK-PCE-IM | product_cost_events(business_id,branch_id,product_id,inventory_movement_id) | inventory_movements(business_id,branch_id,product_id,id) | inventory_movement_id NULLABLE; obligatorio para todo evento de costo que represente un impacto físico de inventario. |

Las cuatro FK fuente directas garantizan comercio y detalle fuente. No garantizan por sí solas sucursal, producto, unidad ni cantidad. La FK-PCE-IM garantiza que el evento y el movimiento compartan comercio/sucursal/producto, pero tampoco compara con la fuente ni la cantidad. Esas invariantes se cubren en §6.

### 3.1 CHECK/XOR asociados

- inventory_movements: CHECK por movement_type exige exactamente la referencia fuente correspondiente; para purchase_receipt exige purchase_receipt_item_id NOT NULL, purchase_return_item_id NULL y todas las demás fuentes incompatibles NULL. Para supplier_return_dispatch aplica la regla inversa. Se mantiene la exclusividad ya definida para el resto de tipos.
- product_cost_events: CHECK por event_type exige fuente tipada exclusiva. Para purchase_receipt exige solo purchase_receipt_item_id entre las fuentes de compra/devolución; para supplier_return exige solo purchase_return_item_id. La presencia de inventory_movement_id se exige en eventos que afectan stock.
- No usar source_type/source_id ni otra referencia polimórfica.
- Las reglas CHECK deben enumerar todas las columnas fuente del esquema completo; no basta un XOR limitado a estas dos fuentes.

## 4. Índices hijos exactos

Los índices siguientes se derivan de las tuplas anteriores. El orden de columnas coincide con el orden de cada FK.

| Tabla hija | Índice requerido | Predicado | Garantía |
|---|---|---|---|
| inventory_movements | UNIQUE (business_id,purchase_receipt_item_id) | purchase_receipt_item_id IS NOT NULL | Soporta FK-IM-PR y prohíbe más de un movimiento de recepción por detalle. |
| inventory_movements | UNIQUE (business_id,purchase_return_item_id) | purchase_return_item_id IS NOT NULL | Soporta FK-IM-RT y prohíbe más de un movimiento de devolución por detalle. |
| product_cost_events | UNIQUE (business_id,purchase_receipt_item_id) | purchase_receipt_item_id IS NOT NULL | Soporta FK-PCE-PR y prohíbe más de un evento de costo por detalle de recepción. |
| product_cost_events | UNIQUE (business_id,purchase_return_item_id) | purchase_return_item_id IS NOT NULL | Soporta FK-PCE-RT y prohíbe más de un evento de costo por detalle de devolución. |
| product_cost_events | INDEX (business_id,branch_id,product_id,inventory_movement_id) | inventory_movement_id IS NOT NULL | Soporta FK-PCE-IM sin imponer una cardinalidad global no declarada entre movimientos y eventos de costo. |

Los cuatro índices UNIQUE parciales por fuente tipada sirven simultáneamente como índices hijos y barrera contra doble efecto, porque el predicado incluye todas las filas con una referencia fuente no NULL y las columnas comienzan por la tupla exacta de la FK. El índice de FK-PCE-IM es no único: la documentación física no ha establecido una cardinalidad global uno-a-uno para todos los tipos de eventos de costo, y no se debe imponerla por inferencia. Para recepciones/devoluciones, la correspondencia uno-a-uno queda asegurada por las UNIQUE parciales de fuente y el trigger diferible que compara fuente y movimiento.

No se crea un índice único sobre cantidad, signo, unidad ni snapshots. No se agrega un índice hijo adicional duplicado con las mismas columnas/predicado. Los índices de consulta por fecha, secuencia o estado son independientes y no forman parte de este manifiesto.

## 5. Índices/constraints padre — verificación obligatoria

Antes de ejecutar DDL, verificar en los diccionarios y catálogo PostgreSQL que existan o se creen exactamente:
- purchase_receipt_items UNIQUE (business_id,id);
- purchase_return_items UNIQUE (business_id,id);
- inventory_movements UNIQUE (business_id,branch_id,product_id,id);
- products UNIQUE (business_id,id).

Una PK global PRIMARY KEY(id) no sustituye por sí sola una clave candidata compuesta (business_id,id) para una FK que incluye business_id. Tampoco una UNIQUE más larga o con orden diferente sustituye la tupla exacta.

## 6. Constraint trigger diferible — comparaciones exactas

El trigger diferible debe validar el estado final al COMMIT. Debe ser disparado por cambios relevantes en detalles fuente, cabeceras, productos, movimientos y eventos de costo. Para impedir que una modificación posterior de cabecera/producto deje inconsistente el ledger, los documentos confirmados y los datos maestros usados como base deben ser inmutables o toda modificación debe activar la misma validación.

### 6.1 Recepción confirmada

Para purchase_receipt_items.quantity_accepted_base > 0 y producto inventariable:
1. Resolver purchase_receipts.branch_id mediante purchase_receipt_items(business_id,receipt_id).
2. Exigir un solo inventory_movements con movement_type='purchase_receipt' y FK purchase_receipt_item_id al detalle.
3. Exigir un solo product_cost_events con event_type='purchase_receipt', misma FK fuente y inventory_movement_id igual al movimiento.
4. Comparar business_id, sucursal resuelta, product_id y unidad base entre cabecera/detalle, products y movimiento.
5. Exigir inventory_movements.quantity_delta_base = purchase_receipt_items.quantity_accepted_base > 0.
6. Exigir product_cost_events.quantity_delta igual a la misma cantidad positiva.
7. Si la cantidad aceptada es cero o el producto no controla stock, no crear movimiento ni evento físico; la regla de costos para productos no inventariables debe quedar expresamente separada y no generar una FK de movimiento ficticia.

La sucursal de recepción puede ser distinta de la sucursal de compra si la recepción alternativa fue autorizada. Movimiento y evento deben usar la sucursal de recepción.

### 6.2 Devolución despachada

Para purchase_return_items.quantity_returned_base > 0 de una devolución efectivamente despachada:
1. Resolver purchase_returns.branch_id mediante purchase_return_items(business_id,purchase_id,return_id) según la FK de pertenencia documentada.
2. Exigir un solo inventory_movements con movement_type='supplier_return_dispatch' y FK purchase_return_item_id al detalle.
3. Exigir un solo product_cost_events con event_type='supplier_return', misma FK fuente y inventory_movement_id igual al movimiento.
4. Comparar comercio, sucursal resuelta, producto y unidad base entre cabecera/detalle, producto y movimiento.
5. Exigir inventory_movements.quantity_delta_base = -purchase_return_items.quantity_returned_base.
6. Exigir product_cost_events.quantity_delta igual a esa misma cantidad negativa.
7. No generar movimiento/evento por borrador, cancelación sin despacho o detalle no despachado. La nota de crédito y el crédito de proveedor son hechos financieros separados.

### 6.3 Unidad del evento de costo

product_cost_events no tiene base_unit_id. El trigger no debe intentar leer una columna inexistente. Comprobar que:
- el product_id del evento coincide con el del movimiento y detalle;
- el producto referenciado pertenece al mismo business_id;
- products.base_unit_id = source_item.base_unit_id = inventory_movements.base_unit_id.

Así se demuestra que la cantidad del evento se interpreta en la unidad base canónica del producto sin duplicar una unidad en el ledger de costos.

### 6.4 Existencia coordinada y concurrencia

Las FK y los índices únicos solo garantizan que las referencias presentes sean válidas y no duplicadas; no garantizan que cada detalle positivo tenga obligatoriamente sus dos ledgers. El trigger diferible debe rechazar al COMMIT:
- detalle positivo confirmado sin movimiento;
- detalle positivo que requiere costo sin evento;
- movimiento sin evento de costo correlacionado para estas dos fuentes;
- evento de costo sin movimiento correlacionado;
- fuentes, sucursales, productos, unidades, cantidades o signos divergentes.

El servicio de dominio bloquea determinísticamente el detalle fuente y el saldo de producto/sucursal antes de crear efectos. El trigger vuelve a leer el estado final bajo la misma transacción. Las claves de idempotencia y los índices UNIQUE impiden duplicaciones por reintento/concurrencia.

## 7. Reversión

Las filas originales de movimientos y eventos son append-only. Una compensación no reutiliza la FK de la fuente original para producir un segundo movimiento/evento; usa su documento correctivo tipado y referencia al original mediante las columnas de reversión previstas. Las compensaciones parciales se controlan por acumulado bajo locks. No declarar UNIQUE simple sobre reversal_of_movement_id ni reversal_of_event_id si se permiten varias compensaciones parciales.

## 8. Pruebas de aceptación específicas del manifiesto

1. Crear cada FK con las claves padre exactas y comprobar que una tupla de tenant cruzado falla.
2. Confirmar que una recepción alternativa autorizada genera movimiento/evento en la sucursal receptora.
3. Rechazar movimiento o evento en sucursal distinta de la recepción.
4. Rechazar producto distinto, unidad base distinta o producto con unidad base incompatible.
5. Rechazar cantidad o signo distinto para recepción y devolución.
6. Rechazar detalle positivo sin movimiento, sin evento o con evento apuntando a otro movimiento.
7. Rechazar movimiento sin evento correlacionado y evento sin movimiento para estos tipos.
8. Rechazar doble movimiento o doble evento por el mismo detalle fuente.
9. Rechazar devolución no despachada con salida física.
10. Verificar que borrado de detalle/documento referenciado se restrinja y no cascade.
11. Verificar rollback total si falla el trigger o una proyección.
12. Verificar reintento idempotente y concurrencia sobre la misma fuente.
13. Verificar planes de búsqueda de FK y consultas de ledger con EXPLAIN (ANALYZE, BUFFERS) sobre volumen representativo.
14. Verificar RLS separadamente: las FK garantizan integridad referencial, no autorización de acceso.

## 9. Estado de salida

Las tuplas y los índices anteriores quedan especificados documentalmente. Antes de DDL se debe revisar el catálogo PostgreSQL vacío/real, confirmar que no haya constraints con nombres o columnas incompatibles, implementar el trigger, y ejecutar las pruebas. No se generó SQL de migración ni se declara que exista backend.

**M06 permanece bloqueado** hasta completar DDL, pruebas, RLS, concurrencia, rollback e inspección de planes.


## 10. Diseño diferible y concurrencia — 18/12/2026

La especificación operativa del trigger, la cobertura de eventos por tabla, la resolución OLD/NEW, la política de inmutabilidad, los locks previos, la prevención de carreras y las pruebas se desarrolla en [DISENO_CONSTRAINT_TRIGGER_DIFERIBLE_CADENA_RECEPCIONES_DEVOLUCIONES_INVENTARIO_COSTOS_2026-12-18.md](DISENO_CONSTRAINT_TRIGGER_DIFERIBLE_CADENA_RECEPCIONES_DEVOLUCIONES_INVENTARIO_COSTOS_2026-12-18.md).

El trigger diferido valida el estado final pero no reemplaza la serialización. Los servicios deben bloquear cabeceras, detalles, saldos y proyecciones en orden determinístico antes de mutar; runtime no recibe DML directo sobre ledgers. El trigger se complementa con guardas inmediatas, FK, CHECK e índices UNIQUE parciales. Las pruebas concurrentes deben usar dos sesiones PostgreSQL reales.

Esta addenda no modifica las cinco FK ni los cinco índices definidos en este manifiesto. No se generó DDL, función ni trigger; M06 permanece bloqueado.


## Cierre de elegibilidad y concurrencia — 18/12/2026

El diseño detallado del constraint trigger quedó complementado con tres decisiones cotejadas contra los diccionarios: products.tracks_stock=false conserva recepción/snapshot pero no genera ledgers ni proyecciones de valuación de inventario; purchase_returns usa exclusivamente draft/dispatched/cancelled y dispatched es la transición física final; y las proyecciones se bloquean por sus PK exactas (business_id,branch_id,product_id), con products bloqueado antes. Para devoluciones también se bloquea el detalle de recepción original que limita la cantidad elegible. La política monetaria de valuación de devoluciones sigue pendiente de forma independiente. No se generó DDL ni se desbloquea M06.
