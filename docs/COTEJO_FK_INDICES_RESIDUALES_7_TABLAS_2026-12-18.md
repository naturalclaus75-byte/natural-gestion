# Cotejo residual de FK e índices — siete tablas físicas

**Fecha:** 18/12/2026  
**Estado:** auditoría documental parcial, pre-DDL. Este documento separa tuplas explícitas, relaciones solo descritas y cierres pendientes. No acredita constraints ni índices desplegados.

## 1. Alcance y criterio

Se cotejan estas siete tablas: `products`, `purchase_receipts`, `purchase_receipt_items`, `purchase_returns`, `purchase_return_items`, `inventory_movements` y `product_cost_events`.

Fuentes contrastadas:
- `DICCIONARIO_FISICO_CATALOGO_PRECIOS_COSTOS.md`, §§6 y 17.
- `DICCIONARIO_FISICO_COMPRAS_PROVEEDORES_RECEPCIONES.md`, §§6, 7, 10, 11 y 24.
- `DICCIONARIO_FISICO_INVENTARIO_MOVIMIENTOS.md`, §4.
- `MATRIZ_RELACIONES_CLAVES_FORANEAS_RESTRICCIONES.md`, especialmente §§3.11, 13 y 14, y el cierre de compras.
- `MANIFIESTO_FK_INDICES_CADENA_RECEPCIONES_DEVOLUCIONES_INVENTARIO_COSTOS_2026-12-18.md`.
- `MATRIZ_INDICES_SOPORTE_FK_COMPRAS_INVENTARIO_COSTOS_FONDOS_2026-12-18.md`.
- `MANIFIESTO_COLUMNAS_CONSTRAINTS_7_TABLAS_RLS_2026-12-18.md`.

**Reglas de lectura:**
- “Tupla explícita” significa que las columnas hija y padre están documentadas en ese orden.
- “Relación descrita” no equivale a una FK construible: faltan columnas, clave candidata, orden o referencia canónica.
- “Índice requerido” es una derivación para el futuro DDL; no demuestra que el índice exista.
- Para relaciones históricas/confirmadas se aplica como regla documental general `ON DELETE RESTRICT`, baja lógica y sin `ON UPDATE CASCADE`. La acción exacta de cada constraint debe quedar fijada en DDL; no se presume que una política general ya sea cláusula explícita en cada diccionario.
- PostgreSQL no crea automáticamente índices en las columnas hijas de una FK.

## 2. Inventario por tabla

### 2.1 `products`

| Relación | Estado de la tupla | Índice hijo requerido | Pendiente |
|---|---|---|---|
| Categoría del mismo comercio | Relación compuesta documentada; las columnas son `(business_id, category_id)` → `categories(business_id,id)` según el contrato tenant-safe | B-tree no único con ese orden; opcionalmente parcial si la FK es nullable | Verificar clave candidata padre exacta y definición final de categoría |
| Unidad base del mismo comercio | Relación compuesta documentada; `(business_id, base_unit_id)` → `units_of_measure(business_id,id)` | B-tree no único con ese orden | Confirmar la variante física tenant de `units_of_measure` y su UNIQUE padre |
| Archivo de imagen | **Bloqueada**: se propone `(business_id,image_file_id)` → `stored_files(business_id,id)` | No crear hasta cerrar relación | Falta formalizar UNIQUE padre y propietario/propósito tipado del archivo |

Claves propias publicadas: PK `(id)`, UNIQUE `(business_id,id)`. Los índices parciales de SKU y código de barras no son índices de soporte de estas FK.

### 2.2 `purchase_receipts`

| Relación | Tupla hija → padre | Índice hijo requerido | Estado |
|---|---|---|---|
| Compra | `(business_id,purchase_id)` → `purchases(business_id,id)` | B-tree `(business_id,purchase_id)` | Tupla explícita |
| Sucursal receptora | `(business_id,branch_id)` → `branches(business_id,id)` | B-tree `(business_id,branch_id)` | Tupla explícita |
| Responsable receptor | `(business_id,received_by_membership_id)` → `business_memberships(business_id,id)` | B-tree `(business_id,received_by_membership_id)` | Tupla explícita |
| Confirmador | `(business_id,confirmed_by_membership_id)` → `business_memberships(business_id,id)` | B-tree; considerar parcial por no NULL | Tupla explícita; FK nullable |
| Aprobador | `(business_id,approved_by_membership_id)` → `business_memberships(business_id,id)` | B-tree; considerar parcial por no NULL | Tupla explícita; FK nullable |
| Versión/regla de aprobación | No cerrada | No derivar todavía | Falta diccionario canónico de políticas y claves candidatas tenant-safe |

Claves padre publicadas: UNIQUE `(business_id,id)`, `(business_id,branch_id,id)`, `(business_id,branch_id,receipt_number)`, `(business_id,idempotency_key)`. La recepción en sucursal alternativa autorizada respecto de la compra se valida en servicio; no debe agregarse una FK que fuerce igualdad con la sucursal de la compra.

### 2.3 `purchase_receipt_items`

| Relación | Tupla hija → padre | Índice hijo requerido | Estado |
|---|---|---|---|
| Cabecera de recepción | `(business_id,purchase_id,receipt_id)` → `purchase_receipts(business_id,purchase_id,id)` | B-tree con ese orden | Tupla explícita |
| Renglón de compra y producto | `(business_id,purchase_id,purchase_item_id,product_id)` → `purchase_items(business_id,purchase_id,id,product_id)` | B-tree con ese orden | Tupla explícita; requiere clave candidata padre exacta |
| Producto | `(business_id,product_id)` → `products(business_id,id)` | B-tree con ese orden | Tupla explícita |
| Unidad base | `(business_id,base_unit_id)` → `units_of_measure(business_id,id)` | B-tree con ese orden | Tupla explícita |

Claves candidatas documentadas/requeridas: `(business_id,receipt_id,id)`, `(business_id,purchase_id,id,purchase_item_id,product_id)` y UNIQUE `(business_id,id)` para ledgers fuente. La existencia de índices hijos no está acreditada. No duplicar un índice si uno existente cubre exactamente la FK y todas las filas aplicables.

### 2.4 `purchase_returns`

| Relación | Tupla hija → padre | Índice hijo requerido | Estado |
|---|---|---|---|
| Sucursal de despacho | `(business_id,branch_id)` → `branches(business_id,id)` | B-tree `(business_id,branch_id)` | Tupla explícita |
| Compra y proveedor coincidentes | `(business_id,supplier_id,purchase_id)` → `purchases(business_id,supplier_id,id)` | B-tree con ese orden | Tupla explícita; requiere UNIQUE padre |
| Creador | `(business_id,created_by_membership_id)` → `business_memberships(business_id,id)` | B-tree con ese orden | Tupla explícita |
| Ejecutor del despacho | `(business_id,dispatched_by_membership_id)` → `business_memberships(business_id,id)` | B-tree; parcial por no NULL | Tupla explícita; nullable |
| Aprobador | `(business_id,approved_by_membership_id)` → `business_memberships(business_id,id)` | B-tree; parcial por no NULL | Tupla explícita; nullable |
| Versión/regla de aprobación | No cerrada | No derivar todavía | Falta clave canónica de política |

Claves candidatas publicadas: UNIQUE `(business_id,id)`, `(business_id,branch_id,return_number)`, `(business_id,idempotency_key)`. La sucursal de despacho no se infiere de la sucursal de compra; el servicio valida stock y alcance.

### 2.5 `purchase_return_items`

| Relación | Tupla hija → padre | Índice hijo requerido | Estado |
|---|---|---|---|
| Cabecera de devolución | `(business_id,purchase_id,return_id)` → `purchase_returns(business_id,purchase_id,id)` | B-tree con ese orden | Tupla explícita |
| Detalle de recepción/renglón/producto original | `(business_id,purchase_id,purchase_receipt_item_id,purchase_item_id,product_id)` → `purchase_receipt_items(business_id,purchase_id,id,purchase_item_id,product_id)` | B-tree con ese orden | Tupla explícita |
| Producto | `(business_id,product_id)` → `products(business_id,id)` | B-tree con ese orden | Tupla explícita |
| Unidad base | `(business_id,base_unit_id)` → `units_of_measure(business_id,id)` | B-tree con ese orden | Tupla explícita |

Claves candidatas documentadas: UNIQUE `(business_id,return_id,id)`, UNIQUE `(business_id,id)` y la clave extendida de origen `(business_id,return_id,id,purchase_receipt_item_id,purchase_item_id,product_id)`. El índice hijo de cada FK aún debe cotejarse. La coincidencia de sucursal de la devolución con la sucursal del movimiento no la prueba esta cadena: se resuelve con trigger diferible/validación transaccional bajo locks.

### 2.6 `inventory_movements`

Relaciones tipadas conocidas por columnas:

- Fuentes: `purchase_receipt_item_id`, `sale_item_id`, `sale_reversal_item_id`, `sale_return_receipt_id`, `purchase_return_item_id`, `inventory_adjustment_item_id`, `stock_transfer_dispatch_item_id`, `stock_transfer_receipt_item_id`, `production_consumption_id`, `production_output_id`.
- Contexto: sucursal, producto, unidad base, membresía creadora y dispositivo de registro.
- Reversión: `reversal_of_movement_id`.

Tuplas exactas ya cerradas:

| Relación | Tupla hija → padre | Índice hijo |
|---|---|---|
| Recepción de compra | `(business_id,purchase_receipt_item_id)` → `purchase_receipt_items(business_id,id)` | UNIQUE parcial `(business_id,purchase_receipt_item_id) WHERE purchase_receipt_item_id IS NOT NULL` |
| Devolución a proveedor | `(business_id,purchase_return_item_id)` → `purchase_return_items(business_id,id)` | UNIQUE parcial `(business_id,purchase_return_item_id) WHERE purchase_return_item_id IS NOT NULL` |
| Reverso del movimiento | `(business_id,branch_id,product_id,reversal_of_movement_id)` → `inventory_movements(business_id,branch_id,product_id,id)` | B-tree con las cuatro columnas; parcial por no NULL si se define como tal |

Relaciones descritas pero **no aptas aún para DDL**: sucursal `(business_id,branch_id)`; producto `(business_id,product_id)`; unidad `(business_id,base_unit_id)`; membresía `(business_id,created_by_membership_id)`; dispositivo `device_registration_id`; y las fuentes de venta, devolución de cliente, ajuste, transferencias y producción. Para cada una faltan cotejar en su diccionario padre la clave candidata exacta, la tupla completa (en especial las que deben conservar branch/product/unit) y el índice hijo final. El vínculo del dispositivo debe demostrar coherencia entre registro tenant, usuario/membresía y dispositivo global; no se acepta una FK simple por UUID sin esa cadena. **Excepción ya documentada:** `sale_reversal_item_id` usa FK tipada `(business_id,branch_id,sale_reversal_item_id,product_id)` hacia `sale_reversal_items(business_id,branch_id,id,product_id)`; el índice hijo de soporte y su cotejo de catálogo todavía deben verificarse.

Claves candidatas de movimientos publicadas: UNIQUE `(business_id,id)`, `(business_id,idempotency_key)`, `(business_id,branch_id,product_id,movement_sequence)` y `(business_id,branch_id,product_id,id)`. La FK de reversión no debe convertir la compensación en una modificación del movimiento original. No se impone unicidad simple sobre `reversal_of_movement_id` si se permiten compensaciones parciales.

### 2.7 `product_cost_events`

Fuentes tipadas documentadas: `purchase_receipt_item_id`, `sale_item_id`, `sale_reversal_item_id`, `sale_return_receipt_id`, `purchase_return_item_id`, `inventory_adjustment_item_id`, `stock_transfer_dispatch_item_id`, `stock_transfer_receipt_item_id`, `negative_stock_cost_regularization_item_id` y `costing_policy_history_id`. Además: producto, sucursal, membresía creadora, movimiento físico y reversión de evento.

Tuplas exactas ya cerradas:

| Relación | Tupla hija → padre | Índice hijo |
|---|---|---|
| Recepción de compra | `(business_id,purchase_receipt_item_id)` → `purchase_receipt_items(business_id,id)` | UNIQUE parcial `(business_id,purchase_receipt_item_id) WHERE purchase_receipt_item_id IS NOT NULL` |
| Devolución a proveedor | `(business_id,purchase_return_item_id)` → `purchase_return_items(business_id,id)` | UNIQUE parcial `(business_id,purchase_return_item_id) WHERE purchase_return_item_id IS NOT NULL` |
| Movimiento correlacionado | `(business_id,branch_id,product_id,inventory_movement_id)` → `inventory_movements(business_id,branch_id,product_id,id)` | INDEX no único `(business_id,branch_id,product_id,inventory_movement_id) WHERE inventory_movement_id IS NOT NULL` |
| Reversión del evento | `(business_id,branch_id,product_id,reversal_of_event_id)` → `product_cost_events(business_id,branch_id,product_id,id)` | B-tree con las cuatro columnas; no imponer UNIQUE simple sin resolver compensaciones parciales |

Relaciones descritas pero **no aptas aún para DDL**: sucursal, producto, membresía creadora y fuentes de venta, devolución de cliente, ajuste, transferencia, regularización de stock negativo y transición de política. La FK a `sale_reversal_items` está descrita como tenant/sucursal/producto-safe y la autorreferencia al evento original tiene tupla compuesta identificable; falta verificar las claves candidatas y el orden exacto en el diccionario padre, más los índices hijos. Para las demás fuentes faltan tuplas padre/hija exactas y claves candidatas. La relación a movimiento sí está cerrada y es unidireccional; no se agrega FK inversa desde `inventory_movements`.

**Unidad:** `product_cost_events` no tiene `base_unit_id`. No agregarla. Para eventos físicos, comparar `products.base_unit_id = source_item.base_unit_id = inventory_movements.base_unit_id` mediante la validación diferible especificada.

Claves candidatas publicadas: UNIQUE `(business_id,id)`, `(business_id,idempotency_key)`, `(business_id,branch_id,product_id,sequence_number)` y `(business_id,branch_id,product_id,id)`.

## 3. Índices hijos: consolidación y reglas

1. Los cinco índices del manifiesto de cadena quedan identificados: cuatro UNIQUE parciales por detalle de recepción/devolución y uno no único para `product_cost_events.inventory_movement_id`.
2. Para cada FK restante, crear o reutilizar un índice cuyo prefijo de columnas siga el orden exacto de la FK. La unicidad solo se agrega si la cardinalidad de dominio está expresamente definida.
3. Para FK nullable, un índice parcial `WHERE columna_fk IS NOT NULL` puede reducir tamaño; el predicado debe cubrir todas las filas que la FK deba proteger. No usar un predicado que excluya filas válidas.
4. Los índices UNIQUE operativos de idempotencia, secuencia o numeración no sustituyen un índice de soporte cuando no comienzan por la tupla FK exacta.
5. No duplicar índices equivalentes. El cotejo final requiere catálogo PostgreSQL (`pg_constraint`, `pg_index`, `pg_class`, `pg_attribute`) y verificación de validez/indisponibilidad, además de `EXPLAIN` sobre consultas representativas.
6. Los índices parciales de fuente de inventario/costo no deben extenderse a unicidad de reversos cuando el dominio admite compensaciones parciales.

## 4. Acciones referenciales

- Política documental por defecto: `ON DELETE RESTRICT` para maestros con historia, documentos confirmados, snapshots y ledgers; bajas lógicas en lugar de cascadas destructivas.
- No usar `ON UPDATE CASCADE` para IDs, tenant o sucursal de hechos confirmados.
- Para borradores/staging, cualquier `CASCADE` debe aprobarse por entidad y ciclo de retención; no se generaliza.
- Las cinco FK del manifiesto de cadena especifican explícitamente `ON DELETE RESTRICT`. Para las demás, la acción debe escribirse en el DDL y verificarse con `pg_constraint.confdeltype/confupdtype`; no se presume implementada.

## 5. Bloqueantes que permanecen

1. Cerrar claves candidatas y tuplas compuestas de branch/product/unit/membership para las dos tablas ledger.
2. Cerrar cadena de `device_registration_id` a través de `business_device_registrations`, `registered_devices` y membresía/usuario.
3. Cerrar la FK de imagen de producto a `stored_files`, incluyendo propietario tipado.
4. Cerrar las FK de `approval_policy_version_id` y `approval_policy_rule_id` en recepciones/devoluciones.
5. Cerrar todas las fuentes de `inventory_movements` y `product_cost_events` con claves candidatas exactas, incluida la coherencia tenant/sucursal/producto y, cuando corresponda, unidad.
6. Cerrar FK autorreferentes y de reversión sin impedir compensaciones parciales.
7. Derivar y cotejar los índices hijos restantes desde las tuplas finales; no afirmar que los índices ya existen.
8. Completar CHECK/XOR exhaustivos por `movement_type` y `event_type`, incluyendo todas las fuentes y combinaciones de reversión.
9. Escribir las acciones ON DELETE/UPDATE constraint por constraint.
10. Cotejar defaults, constraints nombradas, grants/ACL y predicados RLS SQL antes de generar fixture fiel.

## 6. Dictamen

El registro mejora la trazabilidad de las relaciones: identifica las tuplas explícitas y convierte las relaciones abreviadas en pendientes concretos por tabla. **No cierra el inventario total de FK ni el manifiesto final de índices** porque varias fuentes tipadas y dependencias de dispositivos/políticas/archivos carecen aún de tuplas padre-hija completas en los diccionarios.

No se generó DDL, migración, función ni trigger. No se consultó ni modificó una base PostgreSQL. No se ejecutó el harness. M06 permanece bloqueado hasta completar el contrato físico, predicados RLS/ACL y pruebas reproducibles.


## Actualización de fuentes tipadas — 18/12/2026

El análisis de relaciones fuente de los dos ledgers se amplió en [REGISTRO_FUENTES_TIPADAS_LEDGERS_INVENTARIO_COSTOS_2026-12-18.md](REGISTRO_FUENTES_TIPADAS_LEDGERS_INVENTARIO_COSTOS_2026-12-18.md). Ese registro tiene mayor detalle por `movement_type` y `event_type`, incorpora las claves candidatas compuestas de ajustes y transferencias, precisa la relación con dispositivos y separa las brechas de ventas, devoluciones de clientes, producción, regularización de stock negativo y políticas de costo. Debe leerse junto con este cotejo; no convierte las relaciones parciales en FK desplegadas.


## Actualización de brechas de fuentes tipadas — 18/12/2026

Los diccionarios maestros ahora fijan las claves candidatas y tuplas que estaban parciales para venta, devolución de cliente, producción, regularización de stock negativo y política de costos. El detalle está en [REGISTRO_FUENTES_TIPADAS_LEDGERS_INVENTARIO_COSTOS_2026-12-18.md](REGISTRO_FUENTES_TIPADAS_LEDGERS_INVENTARIO_COSTOS_2026-12-18.md) §9 y en las secciones nuevas de los diccionarios de ventas, producción, inventario y costos.

### Tuplas cerradas documentalmente en esta actualización

- `inventory_movements.sale_item_id` → `sale_items` por `(business_id,branch_id,product_id,id)); UNIQUE parcial hijo por la misma tupla.
- `inventory_movements.sale_return_receipt_id` → `sale_return_receipts` por `(business_id,id)); UNIQUE parcial hijo y trigger diferible para derivar producto/unidad y validar sucursal receptora/cantidad/condición.
- Fuentes `production_consumption_id` y `production_output_id` en ambos ledgers por `(business_id,branch_id,product_id,id)), UNIQUE parcial hijo por cada detalle.
- `product_cost_events.negative_stock_cost_regularization_item_id` → detalle por `(business_id,id)), UNIQUE parcial hijo y trigger diferible por la ruta cabecera/capa/recepción.
- `product_cost_events.costing_policy_history_id` → historial por `(business_id,id)), índice hijo no único por tenant/historial/sucursal/producto y validación del alcance efectivo.

La cardinalidad de eventos de venta se separa por tipo: `sale_issue` y `negative_stock_provisional` pueden coexistir para el mismo `sale_item_id`, pero no duplicarse dentro de su propio tipo. Las FK históricas usan `ON DELETE RESTRICT ON UPDATE RESTRICT`.

### Bloqueantes que permanecen

1. Cerrar todas las FK e índices hijos de sucursal, producto, unidad, membresía y dispositivo en ambos ledgers y tablas maestras.
2. Cerrar la FK de imagen de producto a `stored_files`, incluyendo propietario tipado.
3. Cerrar las FK de `approval_policy_version_id` y `approval_policy_rule_id` en recepciones/devoluciones.
4. Completar CHECK/XOR exhaustivos por cada `movement_type` y `event_type`, incluyendo nuevas fuentes de producción y combinaciones de reversión.
5. Cotejar índices hijos restantes, acciones referenciales constraint por constraint, defaults, constraints nombradas, grants/ACL y predicados RLS SQL.
6. Resolver dependencias monetarias pendientes y ejecutar fixture fiel/pruebas PostgreSQL.

Esta actualización cierra las brechas de fuentes enumeradas en el registro anterior, no el manifiesto físico total de las siete tablas. No se generó DDL ni se ejecutó PostgreSQL; M06 permanece bloqueado.


## Actualización: matrices exhaustivas de fuentes y CHECK/XOR — 18/12/2026

Los diccionarios maestros incorporan matrices completas para los once tipos de `inventory_movements` y los trece tipos de `product_cost_events`. Para cada tipo se declara su fuente obligatoria y el resto de las columnas fuente NULL; se detallan las dos excepciones controladas: `sale_reversal` en inventario y `reversal` de costo por cancelación integral de venta. `inventory_movement_id) queda fuera del XOR de fuentes y se regula como correlación física.

Se documenta que la regularización de stock negativo no genera un segundo movimiento físico y que el evento provisional representa solo la fracción de la venta no cubierta por stock. Se separan los pendientes cuantitativos: fórmula de `value_delta`, valuación de devolución inventariable, redondeo, ajustes puramente valuatorios y límites de compensaciones parciales.

Referencias: [Diccionario físico de inventario](DICCIONARIO_FISICO_INVENTARIO_MOVIMIENTOS.md) §21; [Diccionario físico de costos](DICCIONARIO_FISICO_CATALOGO_PRECIOS_COSTOS.md) §23; [Registro de fuentes tipadas](REGISTRO_FUENTES_TIPADAS_LEDGERS_INVENTARIO_COSTOS_2026-12-18.md) §11.

Esto cierra la tabla de verdad documental de fuentes y exclusividad; no cierra todavía todas las expresiones SQL ejecutables, defaults, acciones referenciales restantes, índices físicos efectivos, RLS/ACL ni pruebas PostgreSQL. M06 permanece bloqueado.
