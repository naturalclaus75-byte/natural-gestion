# Auditoría de cobertura de columnas — inventario, conteos, reservas y transferencias

**Fecha:** 18 de diciembre de 2026  
**Lote:** saldos, movimientos, ajustes, conteos, reservas y transferencias entre sucursales.  
**Estado:** cotejo documental de 19 entidades contra matriz maestra, diccionarios de dominio e inventario RLS. No es DDL ejecutable ni prueba PostgreSQL.

## 1. Alcance documental

Se cotejaron:
- `DICCIONARIO_FISICO_INVENTARIO_MOVIMIENTOS.md`
- `DICCIONARIO_FISICO_PEDIDOS_RESERVAS_CATALOGO_ENTREGAS_PRODUCCION.md` (reservas y sus vínculos con pedidos)
- `MATRIZ_ENTIDADES_POSTGRESQL.md`
- `MATRIZ_RELACIONES_CLAVES_FORANEAS_RESTRICCIONES.md`
- `INVENTARIO_FISICO_Y_PERFILES_RLS.md`
- `COTEJO_FISICO_CAMPOS_APROBACION_POR_DOMINIO.md`
- `MATRIZ_DISPARADORES_APROBACIONES_POR_OPERACION.md`

Cobertura nominal del dominio: **19/19 entidades** presentes en la matriz maestra y el inventario RLS. De ellas, 14 tienen definición física directa en el diccionario de inventario; las 3 entidades de reservas están detalladas en el diccionario de pedidos/reservas; y las 2 entidades de cargos/asignaciones de transferencia aparecen en matriz y relaciones, pero todavía no tienen diccionario columna por columna en este lote. Por eso el 19/19 acredita presencia nominal, no cobertura física completa de las 19 entidades ni cierre de restricciones ejecutables o pruebas PostgreSQL.

El inventario global de la matriz maestra y el inventario RLS queda en **202 entidades** tras incorporar `stock_transfer_discrepancy_events`; el lote revisado representa 19 de esas entidades.

## 2. Hallazgos y correcciones aplicadas

### INV-COL-01 — Proyección de saldos sin FK explícita al último movimiento
- **Entidad/columna:** `inventory_balances.last_movement_id`.
- **Hallazgo:** se describía como FK compuesta, pero no se había formalizado la clave candidata equivalente en `inventory_movements`.
- **Corrección:** clave candidata UNIQUE `(business_id,branch_id,product_id,id)` y FK compuesta desde el saldo con tenant, sucursal y producto.

### INV-COL-02 — Fuente de movimientos de ajustes sin sucursal en el renglón
- **Entidades/columnas:** `inventory_adjustment_items.adjustment_id/product_id`, relación desde `inventory_movements.inventory_adjustment_item_id`.
- **Hallazgo:** la sucursal se heredaba solo a través de la cabecera, pero la referencia tipada del ledger requiere demostrar tenant, sucursal y producto exactos.
- **Corrección:** se incorpora `branch_id` snapshot en el detalle, FK compuesta a la cabecera y clave candidata UNIQUE `(business_id,branch_id,id,product_id)`.

### INV-COL-03 — Evidencia de aprobación incompleta
- **Entidades:** `inventory_adjustments` y `stock_transfers`.
- **Hallazgo:** el cotejo transversal exigía `approved_at` y los cinco campos de evidencia de política/hash/vencimiento/consumo cuando la operación active aprobación.
- **Corrección:** `inventory_adjustments` agrega `approved_at` y los cinco campos comunes. `stock_transfers` conserva solicitante, aprobador, fecha y despachador y agrega los cinco campos comunes. La aprobación de conciliación de conteo sigue anclada al ajuste generado, sin duplicarse en `stock_counts`.

### INV-COL-04 — Transferencias con doble sucursal sin claves candidatas suficientes
- **Entidades/columnas:** `stock_transfers.origin_branch_id`, `destination_branch_id`; despachos y recepciones.
- **Hallazgo:** el modelo describía ambas sucursales, pero no formalizaba claves candidatas para que cada despacho pruebe origen y cada recepción pruebe destino.
- **Corrección:** se precisan FK separadas a ambas sucursales, claves candidatas de la cabecera, sucursal snapshot en cabeceras de despacho/recepción y tenant/transferencia/sucursal/producto/unidad en detalles. Los detalles exponen claves candidatas para movimientos y eventos de costo.

### INV-COL-05 — Registro de discrepancia mezclaba hecho inmutable con resolución mutable
- **Entidad/columnas:** `stock_transfer_discrepancies.resolution_status`, `resolved_at`, `resolved_by_membership_id`, `resolution_code`.
- **Hallazgo:** la entidad se declaraba append-only, pero incluía campos que necesariamente cambiarían al resolver una diferencia.
- **Corrección:** se retiraron los campos mutables de resolución de la detección original. Se agregó `stock_transfer_discrepancy_events`, ledger append-only de resolución, reapertura y compensación, con secuencia, idempotencia, actor y referencias tipadas a recepción tardía, ajuste autorizado o transferencia inversa. El estado actual se deriva de eventos.

### INV-COL-06 — Unicidad de reservas por producto era incorrecta
- **Entidad:** `stock_reservation_items`.
- **Hallazgo:** el resumen de matriz usaba reserva+producto, pero un pedido puede tener varias líneas del mismo producto.
- **Corrección:** se alinea la matriz a UNIQUE `(business_id,stock_reservation_id,web_order_item_id)`, consistente con el diccionario físico de reservas.

### INV-COL-07 — Alcance RLS de transferencias ambiguo
- **Hallazgo:** una transferencia no pertenece a una sola sucursal; opera entre origen y destino.
- **Corrección:** el inventario RLS especifica permisos/alcance por extremo: despacho sobre origen, recepción sobre destino y resolución de discrepancias según la sucursal y acción involucradas. No se usa una única `branch_id` ficticia en la cabecera.

## 3. Cobertura por entidad

| Entidad | Fuente física | Cotejo de columnas y claves | Perfil RLS | Dictamen |
|---|---|---|---|---|
| `inventory_balances` | Diccionario inventario §3 | PK tenant/sucursal/producto; FK al último movimiento agregada | B | Parcial: reconciliación y pruebas |
| `inventory_movements` | §4 | Ledger append-only, idempotencia, secuencia, fuentes tipadas y clave candidata compuesta | H/B | Parcial: constraints diferibles y FKs de documentos externos |
| `inventory_adjustments` | §5.1 | Actores, idempotencia, aprobación y evidencia común | B/H | Parcial: catálogo de motivos y umbrales |
| `inventory_adjustment_items` | §5.2 | Cantidades snapshot, sucursal, producto, unidad y clave candidata para fuente del ledger | B/H | Parcial: validación de suma y efecto costo |
| `stock_counts` | §6.1 | Corte, secuencia, freeze, actores, estados e idempotencia | B | Parcial: política operativa de congelamiento |
| `stock_count_items` | §6.2 | Conteo/recuento/aceptación, unidad y secuencia al corte | B/H | Parcial: criterios de recuento y triggers de conciliación |
| `stock_reservations` | Diccionario pedidos/reservas §4.1 | Pedido, sucursal, expiración, actor, idempotencia y concurrencia | B | Parcial: máximo de duración configurable |
| `stock_reservation_items` | §4.2 | Clave por renglón de pedido; cantidades reservada/consumida/liberada | B | Parcial: conciliación agregada |
| `stock_reservation_events` | §4.3 | Eventos append-only, actor XOR, idempotencia y vencimientos | H/B | Parcial: workers y pruebas de recuperación |
| `stock_transfers` | Diccionario inventario §7.1 | Origen/destino, actores, aprobación, idempotencia y claves candidatas duales | B, doble sucursal | Parcial: catálogos y reglas comerciales |
| `stock_transfer_items` | §7.2 | Producto/unidad/cantidades/costo snapshot y clave candidata | B | Parcial: límites agregados por renglón |
| `stock_transfer_dispatches` | §7.3 | Transferencia y sucursal origen; secuencia/idempotencia | H/B origen | Parcial: constraints de acumulación |
| `stock_transfer_dispatch_items` | §7.3 | Sucursal/producto/unidad; clave candidata para ledger | H/B origen | Parcial: conciliación con costo |
| `stock_transfer_receipts` | §7.4 | Transferencia y sucursal destino; parciales/idempotencia | H/B destino | Parcial: tratamiento de cantidades dañadas |
| `stock_transfer_receipt_items` | §7.4 | Sucursal/producto/unidad y detalle de condición | H/B destino | Parcial: separar explícitamente cantidad recibida físicamente y aceptada si el negocio requiere granularidad por condición |
| `stock_transfer_discrepancies` | §7.5 | Hecho de detección inmutable, cantidad y fuente | H/B | Parcial: catálogo final de tipos |
| `stock_transfer_discrepancy_events` | §7.6 (nuevo) | Ledger de resolución, reversión, reapertura, secuencia, idempotencia y fuente tipada | H/B | Parcial: catálogo final de resoluciones y pruebas de suma |
| `stock_transfer_charges` | Matriz y relación §3.3 | Gasto separado de mercadería | B | Parcial: reglas de capitalización |
| `stock_transfer_charge_allocations` | Matriz y relación §3.3 | Prorrateo por importe/cantidad/peso | H/B | Parcial: suma y reversión de asignaciones |

## 4. Brechas que permanecen abiertas

1. **Umbrales de aprobación:** no se inventan importes/cantidades. Se aplican los disparadores y políticas versionadas ya documentados; falta cerrar valores comerciales concretos donde todavía estén pendientes.
2. **Catálogos:** motivos de ajuste, condiciones de recepción, tipos de discrepancia y códigos de resolución necesitan catálogo cerrado y versionado.
3. **Conteos:** fijar la política operativa de congelamiento, colas y tratamiento de movimientos posteriores al corte; definir esquema/versionado de `scope_definition`.
4. **Transferencias:** formalizar con constraints diferibles o procedimientos transaccionales los acumulados despachado/recibido/resuelto y la ecuación de tránsito.
5. **Recepción dañada:** determinar si las líneas se dividen por condición o si se necesitan cantidades separadas físicamente recibidas/aceptadas/rechazadas.
6. **Reservas:** duración máxima y límites por comercio siguen parametrizables; los 48 h son el default documentado, no un máximo global.
7. **Costos:** demostrar atomicidad movimiento+evento de costo+proyección y cierre de moneda snapshot para capas/eventos.
8. **Integración:** completar FK concretas de recepción, venta, devolución y producción contra las fuentes tipadas de movimientos en sus respectivos diccionarios.
9. **Volumen:** definir particionado/retención, secuencias y reconstrucción de ledger con datos de volumen realista.
10. **RLS:** faltan predicados SQL, grants y pruebas bajo roles runtime; los perfiles documentales no equivalen a políticas activas.
11. **Pruebas:** concurrencia, idempotencia, doble recepción, tránsito, cortes de conteo, reintentos, reversos y restauración tenant-level siguen pendientes.

## 5. Límites y siguiente etapa

La cobertura nominal del lote es 19/19. No se declara terminado el cierre columna por columna de las 201 entidades ni se considera el dominio listo para DDL. Se corrigieron contradicciones documentales y se añadieron relaciones/entidades necesarias para representar los eventos de resolución sin mutar hechos históricos.

Siguiente lote recomendado: **compras, proveedores, recepciones, devoluciones a proveedor y su integración con inventario/costos**.

No se generó SQL, no se crearon tablas y no se implementó backend.
