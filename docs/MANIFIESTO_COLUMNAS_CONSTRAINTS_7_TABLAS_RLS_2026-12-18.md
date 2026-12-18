# Manifiesto de columnas, claves y brechas RLS — siete tablas

**Fecha:** 18/12/2026  
**Estado:** consolidación documental parcial, pre-DDL. No es DDL, no prueba objetos desplegados ni habilita M06.  
**Criterio:** transcribir únicamente columnas, tipos, nulabilidad y reglas expresamente publicadas. “Confirmado” significa confirmado en documentación, no implementado en PostgreSQL.

## 1. Resultado ejecutivo

Se consolidó el inventario de columnas publicado para las siete tablas de la cadena. Las tablas tienen campos descritos, pero el nivel de cierre varía:

- Las cinco FK de la cadena ledger/fuente/movimiento y sus cinco índices hijos están enumerados en un manifiesto específico.
- Las FK de pertenencia de recepciones y devoluciones tienen varias tuplas exactas en el diccionario, pero el inventario de constraints/índices completo de las siete tablas no está unificado.
- Los perfiles RLS identifican el alcance funcional y los permisos generales, pero no contienen predicados SQL completos `USING`/`WITH CHECK` por tabla/rol ni el conjunto final de grants/ACL.
- Los CHECK/XOR de fuentes de `inventory_movements` y `product_cost_events` están definidos conceptualmente, pero el contrato exige enumerar todas las columnas fuente del esquema completo; no se debe reducirlo a las dos fuentes de compra.
- La fórmula monetaria de `value_delta` y la valuación de devolución inventariable permanecen fuera de cierre.

**Dictamen:** hay base documental suficiente para consolidar las definiciones ya explícitas, pero todavía no para emitir una fixture que se presente como réplica física completa. Se identifican a continuación los campos y cierres exactos que deben completarse.

## 2. Convenciones de estado

- **Confirmado documentalmente:** campo/tupla/regla está escrito explícitamente en el diccionario o manifiesto canónico.
- **Incompleto:** existe una definición, pero falta algún atributo necesario para materializarla (por ejemplo, ON DELETE, índice hijo, CHECK exhaustivo o FK exacta).
- **Pendiente:** la documentación declara que falta decisión, fuente normativa o validación.
- **No aplica:** la propiedad no corresponde a esa tabla, según el contrato vigente.

Ninguno de estos estados significa que el objeto exista en una base PostgreSQL.

## 3. Inventario de columnas por tabla

### 3.1 `products` — catálogo de productos

**Fuente:** `DICCIONARIO_FISICO_CATALOGO_PRECIOS_COSTOS.md`, §6 (líneas 125–159).

| Columna | Tipo | Nulabilidad documental | Estado |
|---|---|---:|---|
| `id` | UUID | NOT NULL | Confirmado |
| `business_id` | UUID | NOT NULL | Confirmado |
| `category_id` | UUID | NULL | Confirmado |
| `base_unit_id` | UUID | NOT NULL | Confirmado |
| `sku` | TEXT | NULL | Confirmado |
| `sku_normalized` | TEXT | NULL | Confirmado |
| `barcode` | TEXT | NULL | Confirmado |
| `barcode_normalized` | TEXT | NULL | Confirmado |
| `name` | TEXT | NOT NULL | Confirmado |
| `description` | TEXT | NULL | Confirmado |
| `tracks_stock` | BOOLEAN | NOT NULL | Confirmado |
| `is_combo` | BOOLEAN | NOT NULL | Confirmado |
| `active` | BOOLEAN | NOT NULL | Confirmado |
| `image_file_id` | UUID | NULL | Incompleto: FK condicionada al diccionario de archivos |
| `created_at` | TIMESTAMPTZ | NOT NULL | Confirmado |
| `updated_at` | TIMESTAMPTZ | NOT NULL | Confirmado |
| `deleted_at` | TIMESTAMPTZ | NULL | Confirmado |

Claves y reglas:
- PK `(id)`; UNIQUE candidata `(business_id,id)`: confirmado documentalmente.
- FK compuestas a categoría y unidad de medida del mismo comercio: relación definida; falta consolidar en este manifiesto las tuplas padre/hija y sus índices hijos exactos.
- `image_file_id`: pendiente de clave candidata `stored_files(business_id,id)` y relación tipada de propietario; no generar esta FK hasta completar diccionario de archivos.
- Índices UNIQUE parciales por `(business_id,sku_normalized)` y `(business_id,barcode_normalized)`, cuando no sean NULL y el producto no esté eliminado; predicados documentados funcionalmente, falta transcribir expresión SQL canónica.
- CHECK nombre no vacío y coherencia original/normalizado: regla documentada; expresión SQL exacta pendiente.
- `tracks_stock=false` impide movimientos ordinarios. Cambios de `tracks_stock` o `base_unit_id` con historia bloqueados salvo migración/conversión explícita.

### 3.2 `purchase_receipts` — cabecera de recepción

**Fuente:** `DICCIONARIO_FISICO_COMPRAS_PROVEEDORES_RECEPCIONES.md`, §6 (líneas 172–209).

| Columna | Tipo | Nulabilidad documental | Estado |
|---|---|---:|---|
| `id` | UUID | NOT NULL | Confirmado |
| `business_id` | UUID | NOT NULL | Confirmado |
| `branch_id` | UUID | NOT NULL | Confirmado |
| `purchase_id` | UUID | NOT NULL | Confirmado |
| `receipt_number` | BIGINT | NOT NULL | Confirmado |
| `status` | TEXT | NOT NULL | Confirmado |
| `received_at` | TIMESTAMPTZ | NOT NULL | Confirmado |
| `recorded_at` | TIMESTAMPTZ | NOT NULL | Confirmado |
| `supplier_delivery_reference` | TEXT | NULL | Confirmado |
| `received_by_membership_id` | UUID | NOT NULL | Confirmado |
| `confirmed_by_membership_id` | UUID | NULL | Confirmado |
| `confirmed_at` | TIMESTAMPTZ | NULL | Confirmado |
| `approved_by_membership_id` | UUID | NULL | Confirmado |
| `approved_at` | TIMESTAMPTZ | NULL | Confirmado |
| `approval_policy_version_id` | UUID | NULL | Incompleto: FK/relación exacta no enumerada aquí |
| `approval_policy_rule_id` | UUID | NULL | Incompleto: FK/relación exacta no enumerada aquí |
| `approval_payload_hash` | CHAR(64) | NULL | Confirmado |
| `approval_expires_at` | TIMESTAMPTZ | NULL | Confirmado |
| `approval_consumed_at` | TIMESTAMPTZ | NULL | Confirmado |
| `notes` | TEXT | NULL | Confirmado |
| `idempotency_key` | TEXT | NOT NULL | Confirmado |
| `correlation_id` | UUID | NOT NULL | Confirmado |

Claves y relaciones:
- PK `(id)`; UNIQUE `(business_id,id)`, `(business_id,branch_id,id)`, `(business_id,branch_id,receipt_number)`, `(business_id,idempotency_key)`: confirmadas documentalmente.
- FK exactas documentadas: `(business_id,purchase_id) → purchases(business_id,id)`; `(business_id,branch_id) → branches(business_id,id)`; `(business_id,received_by_membership_id)`, `(business_id,confirmed_by_membership_id)`, `(business_id,approved_by_membership_id) → business_memberships(business_id,id)`. Las dos últimas son nullable según estado.
- La sucursal receptora puede diferir de la sucursal de compra si está autorizada. La FK solo acredita pertenencia al tenant; el permiso sobre la sucursal receptora se valida en servicio.
- Índice hijo `(business_id,purchase_id)`: un índice operativo existente se menciona como potencial cobertura; verificar columnas/prefijo exactos en catálogo antes de aceptarlo. Índice para la FK `(business_id,branch_id)` y demás FK: no queda acreditado como completo.
- CHECK de estado y coherencia temporal de confirmación/aprobación: reglas de dominio descritas; expresiones SQL exactas pendientes.

### 3.3 `purchase_receipt_items` — detalle de recepción

**Fuente:** diccionario de compras, §7 (líneas 211–239); manifiesto FK/índices, §2–§6.

| Columna | Tipo | Nulabilidad documental | Estado |
|---|---|---:|---|
| `id` | UUID | NOT NULL | Confirmado |
| `business_id` | UUID | NOT NULL | Confirmado |
| `receipt_id` | UUID | NOT NULL | Confirmado |
| `purchase_id` | UUID | NOT NULL | Confirmado |
| `purchase_item_id` | UUID | NOT NULL | Confirmado |
| `product_id` | UUID | NOT NULL | Confirmado |
| `base_unit_id` | UUID | NOT NULL | Confirmado |
| `document_unit_label` | TEXT | NOT NULL | Confirmado |
| `conversion_factor_snapshot` | NUMERIC(24,9) | NOT NULL | Confirmado |
| `quantity_presented` | NUMERIC(24,9) | NOT NULL | Confirmado |
| `quantity_accepted_base` | NUMERIC(24,9) | NOT NULL | Confirmado |
| `quantity_rejected_base` | NUMERIC(24,9) | NOT NULL | Confirmado |
| `unit_cost_base_snapshot` | NUMERIC(20,6) | NOT NULL | Confirmado |
| `created_at` | TIMESTAMPTZ | NOT NULL | Confirmado |

Claves y relaciones:
- Claves candidatas: `(business_id,receipt_id,id)`; `(business_id,purchase_id,id,purchase_item_id,product_id)`; se requiere además UNIQUE `(business_id,id)) para FK directas de ledgers. Confirmadas documentalmente como objetivo.
- FK exactas: `(business_id,purchase_id,receipt_id) → purchase_receipts(business_id,purchase_id,id)`; `(business_id,purchase_id,purchase_item_id,product_id) → purchase_items(business_id,purchase_id,id,product_id)`; `(business_id,product_id)` a producto y `(business_id,base_unit_id)` a unidad de medida.
- Índices hijos para las dos FK largas: requeridos en la matriz, con orden exacto; existencia/DDL no acreditados. También falta cotejar índices hijos para producto y unidad.
- CHECK cantidades no negativas, factor mayor que cero y ecuación de presentada = aceptada + rechazada con precisión de servidor; expresión SQL exacta pendiente.
- Los productos no inventariables conservan snapshot, sin movimiento/evento/proyección. Cantidad aceptada cero no genera ledgers.

### 3.4 `purchase_returns` — cabecera de devolución a proveedor

**Fuente:** diccionario de compras, §10 (líneas 304–341); FK explícitas §24.5.

| Columna | Tipo | Nulabilidad documental | Estado |
|---|---|---:|---|
| `id` | UUID | NOT NULL | Confirmado |
| `business_id` | UUID | NOT NULL | Confirmado |
| `branch_id` | UUID | NOT NULL | Confirmado |
| `supplier_id` | UUID | NOT NULL | Confirmado |
| `purchase_id` | UUID | NOT NULL | Confirmado |
| `return_number` | BIGINT | NOT NULL | Confirmado |
| `status` | TEXT | NOT NULL | Confirmado |
| `reason_code` | TEXT | NOT NULL | Confirmado |
| `reason` | TEXT | NULL | Confirmado |
| `supplier_reference` | TEXT | NULL | Confirmado |
| `created_by_membership_id` | UUID | NOT NULL | Confirmado |
| `dispatched_by_membership_id` | UUID | NULL | Confirmado |
| `approved_by_membership_id` | UUID | NULL | Confirmado |
| `approved_at` | TIMESTAMPTZ | NULL | Confirmado |
| `approval_policy_version_id` | UUID | NULL | Incompleto: FK/relación exacta no enumerada aquí |
| `approval_policy_rule_id` | UUID | NULL | Incompleto: FK/relación exacta no enumerada aquí |
| `approval_payload_hash` | CHAR(64) | NULL | Confirmado |
| `approval_expires_at` | TIMESTAMPTZ | NULL | Confirmado |
| `approval_consumed_at` | TIMESTAMPTZ | NULL | Confirmado |
| `created_at` | TIMESTAMPTZ | NOT NULL | Confirmado |
| `dispatched_at` | TIMESTAMPTZ | NULL | Confirmado |
| `idempotency_key` | TEXT | NOT NULL | Confirmado |
| `correlation_id` | UUID | NOT NULL | Confirmado |

Claves y relaciones:
- PK `(id)`; UNIQUE `(business_id,id)`, `(business_id,branch_id,return_number)`, `(business_id,idempotency_key)`: confirmadas documentalmente.
- FK exactas: `(business_id,branch_id) → branches(business_id,id)`; `(business_id,supplier_id,purchase_id) → purchases(business_id,supplier_id,id)`; `(business_id,created_by_membership_id)`, `(business_id,dispatched_by_membership_id)`, `(business_id,approved_by_membership_id) → business_memberships(business_id,id)`.
- CHECK/guarda de estado: solo `draft`, `dispatched`, `cancelled`; cancelación solo desde draft; dispatched irreversible y requiere `dispatched_at` y `dispatched_by_membership_id`. La aprobación es condicional según política, no un estado.
- Índices hijos de todas las FK y de idempotencia/numeración: cierre exhaustivo pendiente.
- La devolución no genera automáticamente crédito financiero. Productos `tracks_stock=false` no admiten devolución física en v1.

### 3.5 `purchase_return_items` — detalle de devolución

**Fuente:** diccionario de compras, §11 (líneas 343–358); FK explícitas §24.5; manifiesto FK/índices.

| Columna | Tipo | Nulabilidad documental | Estado |
|---|---|---:|---|
| `id` | UUID | NOT NULL | Confirmado |
| `business_id` | UUID | NOT NULL | Confirmado |
| `return_id` | UUID | NOT NULL | Confirmado |
| `purchase_id` | UUID | NOT NULL | Confirmado |
| `purchase_receipt_item_id` | UUID | NOT NULL | Confirmado |
| `purchase_item_id` | UUID | NOT NULL | Confirmado |
| `product_id` | UUID | NOT NULL | Confirmado |
| `base_unit_id` | UUID | NOT NULL | Confirmado |
| `quantity_returned_base` | NUMERIC(24,9) | NOT NULL | Confirmado |
| `unit_cost_origin_snapshot` | NUMERIC(20,6) | NOT NULL | Confirmado |
| `created_at` | TIMESTAMPTZ | NOT NULL | Confirmado |

Claves y relaciones:
- Claves candidatas: UNIQUE `(business_id,return_id,id)` y UNIQUE `(business_id,id)); la primera acredita pertenencia a la devolución y la segunda soporta FK de ledgers. La clave de origen extendida `(business_id,return_id,id,purchase_receipt_item_id,purchase_item_id,product_id)` también se documenta.
- FK exactas: `(business_id,purchase_id,return_id) → purchase_returns(business_id,purchase_id,id)`; `(business_id,purchase_id,purchase_receipt_item_id,purchase_item_id,product_id) → purchase_receipt_items(business_id,purchase_id,id,purchase_item_id,product_id)`; FK tenant-safe a producto y unidad.
- Índices hijos de ambas FK compuestas y de producto/unidad: requeridos, pero la existencia/cobertura final no está acreditada.
- CHECK `quantity_returned_base > 0`; acumulado no puede superar cantidad aceptada menos devoluciones anteriores; además exige existencia física disponible descontando reservas bajo lock.
- El costo de origen es snapshot trazable; la valuación del evento de costo sigue pendiente de política monetaria.

### 3.6 `inventory_movements` — ledger de inventario

**Fuente:** `DICCIONARIO_FISICO_INVENTARIO_MOVIMIENTOS.md`, §4 (líneas 64–149).

Columnas enumeradas:
`id UUID NOT NULL PK`; `business_id UUID NOT NULL`; `branch_id UUID NOT NULL`; `product_id UUID NOT NULL`; `movement_sequence BIGINT NOT NULL`; `movement_type TEXT NOT NULL`; `quantity_delta_base NUMERIC(24,9) NOT NULL`; `quantity_before NUMERIC(24,9) NOT NULL`; `quantity_after NUMERIC(24,9) NOT NULL`; `base_unit_id UUID NOT NULL`; `purchase_receipt_item_id UUID NULL`; `sale_item_id UUID NULL`; `sale_reversal_item_id UUID NULL`; `sale_return_receipt_id UUID NULL`; `purchase_return_item_id UUID NULL`; `inventory_adjustment_item_id UUID NULL`; `stock_transfer_dispatch_item_id UUID NULL`; `stock_transfer_receipt_item_id UUID NULL`; `production_consumption_id UUID NULL`; `production_output_id UUID NULL`; `idempotency_key TEXT NOT NULL`; `correlation_id UUID NOT NULL`; `reversal_of_movement_id UUID NULL`; `occurred_at TIMESTAMPTZ NOT NULL`; `recorded_at TIMESTAMPTZ NOT NULL`; `created_by_membership_id UUID NULL`; `device_registration_id UUID NULL`; `reason_code TEXT NULL`; `notes TEXT NULL`.

Claves y reglas:
- PK `(id)`; UNIQUE `(business_id,id)`; UNIQUE `(business_id,idempotency_key)`; UNIQUE `(business_id,branch_id,product_id,movement_sequence)`; UNIQUE `(business_id,branch_id,product_id,id)`: documentadas.
- FK compuestas a sucursal, producto, unidad y membresía; FK de dispositivo condicionada al modelo de dispositivos. Tuplas exactas de estas relaciones no están consolidadas aquí.
- FK de fuente de recepción: `(business_id,purchase_receipt_item_id) → purchase_receipt_items(business_id,id)`, nullable y obligatoria para `movement_type='purchase_receipt'`.
- FK de fuente de devolución: `(business_id,purchase_return_item_id) → purchase_return_items(business_id,id)`, nullable y obligatoria para `movement_type='supplier_return_dispatch'`.
- FK autorreferente: `(business_id,branch_id,product_id,reversal_of_movement_id) → inventory_movements(business_id,branch_id,product_id,id)`.
- CHECK `quantity_delta_base <> 0`; `quantity_after = quantity_before + quantity_delta_base); CHECK/XOR de todas las fuentes por `movement_type`. La enumeración completa de la expresión XOR ejecutable sigue pendiente.
- UNIQUE parciales exactas para las dos fuentes de compra: `(business_id,purchase_receipt_item_id) WHERE purchase_receipt_item_id IS NOT NULL`; `(business_id,purchase_return_item_id) WHERE purchase_return_item_id IS NOT NULL`.
- Los índices UNIQUE parciales para todas las otras fuentes tipadas y los índices de FK a sucursal/producto/unidad/membresía/dispositivo/reversión deben cotejarse con el esquema completo.
- Append-only; sin UPDATE/DELETE runtime.

### 3.7 `product_cost_events` — ledger de valuación

**Fuente:** `DICCIONARIO_FISICO_CATALOGO_PRECIOS_COSTOS.md`, §17 (líneas 405–428).

Columnas enumeradas:
`id UUID NOT NULL PK`; `business_id UUID NOT NULL`; `branch_id UUID NOT NULL`; `product_id UUID NOT NULL`; `event_type TEXT NOT NULL`; `quantity_delta NUMERIC(24,9) NOT NULL`; `unit_cost NUMERIC(20,6) NULL`; `value_delta NUMERIC(24,6) NOT NULL`; `purchase_receipt_item_id UUID NULL`; `sale_item_id UUID NULL`; `sale_reversal_item_id UUID NULL`; `sale_return_receipt_id UUID NULL`; `purchase_return_item_id UUID NULL`; `inventory_adjustment_item_id UUID NULL`; `stock_transfer_dispatch_item_id UUID NULL`; `stock_transfer_receipt_item_id UUID NULL`; `negative_stock_cost_regularization_item_id UUID NULL`; `costing_policy_history_id UUID NULL`; `inventory_movement_id UUID NULL`; `idempotency_key TEXT NOT NULL`; `sequence_number BIGINT NOT NULL`; `occurred_at TIMESTAMPTZ NOT NULL`; `recorded_at TIMESTAMPTZ NOT NULL`; `created_by_membership_id UUID NULL`; `reason TEXT NULL`; `reversal_of_event_id UUID NULL`.

Claves y reglas:
- UNIQUE `(business_id,id)`; UNIQUE `(business_id,idempotency_key)`; UNIQUE `(business_id,branch_id,product_id,sequence_number)`; UNIQUE `(business_id,branch_id,product_id,id)`: documentadas.
- FK compuestas a sucursal, producto y membresía; FK tipadas por `event_type`; FK al movimiento `(business_id,branch_id,product_id,inventory_movement_id) → inventory_movements(business_id,branch_id,product_id,id)`; FK autorreferente para reverso. Solo la FK al movimiento y las fuentes de recepción/devolución están cerradas con tuplas exactas en el manifiesto vigente.
- FK recepción: `(business_id,purchase_receipt_item_id) → purchase_receipt_items(business_id,id)`, nullable y obligatoria para `event_type='purchase_receipt'`.
- FK devolución: `(business_id,purchase_return_item_id) → purchase_return_items(business_id,id)`, nullable y obligatoria para `event_type='supplier_return'`.
- Índices UNIQUE parciales exactos por ambas fuentes de compra/devolución; índice no único `(business_id,branch_id,product_id,inventory_movement_id) WHERE inventory_movement_id IS NOT NULL`.
- CHECK/XOR exhaustivo por `event_type` pendiente de expresión ejecutable. `product_cost_events` NO tiene `base_unit_id`; la unidad se deriva de `products.base_unit_id` y se contrasta con detalle y movimiento.
- Append-only; sin UPDATE/DELETE runtime.
- `value_delta` es NOT NULL, pero su fórmula no está aprobada; no inferir `quantity_delta * unit_cost`. La valuación monetaria de devolución también sigue pendiente.

## 4. Matriz resumida de cierre físico

| Tabla | Columnas enumeradas | Claves padre/candidatas | FK completas | CHECK/XOR | Índices hijos | RLS SQL |
|---|---|---|---|---|---|---|
| products | Confirmado | Parcial; imagen bloqueada | Parcial | Regla sí, expresión no | Incompleto | Pendiente |
| purchase_receipts | Confirmado | Confirmado para cuatro UNIQUE | Parcial; membresías/compra/sucursal enumeradas | Parcial | Incompleto | Pendiente |
| purchase_receipt_items | Confirmado | Confirmado para claves de cadena y `(business_id,id)` requerido | Parcial; FK producto/unidad y cadena | Regla sí, expresión no | Incompleto | Pendiente |
| purchase_returns | Confirmado | Confirmado para UNIQUE declaradas | Parcial; compra/proveedor/sucursal/membresías | Parcial | Incompleto | Pendiente |
| purchase_return_items | Confirmado | Confirmado para claves de cadena y `(business_id,id)` requerido | Parcial; producto/unidad y cadena | Regla sí, expresión no | Incompleto | Pendiente |
| inventory_movements | Confirmado | Confirmado para claves enumeradas | Parcial; fuentes de compras y reversión exactas | XOR exhaustivo pendiente | Parcial; dos fuentes exactas, resto pendiente | Pendiente |
| product_cost_events | Confirmado | Confirmado para claves enumeradas | Parcial; dos fuentes y movimiento exactos | XOR exhaustivo pendiente | Parcial; cinco índices cadena exactos, resto pendiente | Pendiente |

## 5. RLS y privilegios: estado exacto

### 5.1 Runtime

Perfiles documentales vigentes:
- `products`: entidad T; SELECT/INSERT/UPDATE dentro del tenant activo con permiso; baja lógica, no DELETE físico ordinario.
- `purchase_receipts`, `purchase_receipt_items`, `purchase_returns`, `purchase_return_items`: B/H; lectura y mutación según sucursal concreta y permiso de operación; recepciones alternativas autorizadas; devoluciones por sucursal que despacha.
- `inventory_movements`: H/B; SELECT con permiso y sucursal autorizada; INSERT solo por operación transaccional; UPDATE/DELETE denegados.
- `product_cost_events`: H/B; SELECT con permiso y sucursal autorizada; INSERT por operación de dominio; UPDATE/DELETE denegados.

Estos perfiles son decisiones funcionales confirmadas, pero no predicados RLS SQL. Para cerrar cada política faltan expresiones completas `USING` y `WITH CHECK`, rol PostgreSQL destinatario, variables de contexto autorizadas, composición permisiva/restrictiva y grants efectivos.

### 5.2 Validador interno de integridad

El rol lógico `ng_integrity_validator` está definido documentalmente como NOLOGIN, sin BYPASSRLS, no propietario de tablas y con SELECT tenant-wide solo sobre las siete tablas. Su política debe verificar el tenant confiable de la transacción; no concede lectura cross-tenant ni DML. La función SECURITY DEFINER debe ser de solo lectura, search_path cerrado y sin ejecución directa desde API/RPC.

Pendiente: SQL de creación del rol, atributos, membresías, grants/REVOKEs, políticas exactas, propietario de función, ACL de EXECUTE, comportamiento de trigger bajo la versión PostgreSQL objetivo y prueba real de aislamiento.

### 5.3 Frontera GUC

El contexto GUC no es secreto ni frontera criptográfica. Se acepta solo bajo conexión exclusiva de API autenticada y ausencia de SQL arbitrario/inyección. Si el modelo de amenaza incluye runtime comprometido con SQL arbitrario, el diseño de contexto debe cambiar antes del DDL.

## 6. Brechas concretas que deben cerrarse antes de fixture

1. Consolidar todas las FK de las siete tablas, no solo las cinco FK de la cadena: sucursal, producto, unidad, membresía, dispositivo, política, reverso, categoría y cualquier fuente tipada.
2. Para cada FK registrar columnas hijas/padres en orden, nullability, ON DELETE/UPDATE, clave candidata padre exacta e índice hijo con prefijo compatible.
3. Enumerar cada CHECK completo, en particular XOR por todos los campos fuente de `inventory_movements` y `product_cost_events`; el manifiesto parcial no debe presentarse como exhaustivo.
4. Completar índices hijos para todas las FK y revisar índices parciales, predicados y duplicaciones.
5. Especificar defaults, generación, collation, nombres estables de constraints, triggers preexistentes y acciones de borrado. Los diccionarios no proporcionan un DDL canónico completo y uniforme para estos atributos.
6. Completar predicados RLS por tabla/rol y ACL de validador/función.
7. Cerrar la ecuación monetaria de `value_delta` y valuación de devolución antes de validar importes en trigger. La fixture puede aislar pruebas de integridad no monetaria solo si se documenta que no valida valuación.
8. Resolver las dependencias mínimas completas de las tablas padre y catálogos para una fixture reproducible.

## 7. Fuentes normativas cotejadas

- `DICCIONARIO_FISICO_CATALOGO_PRECIOS_COSTOS.md`: §6 productos; §17 eventos de costo; §17.3–17.5 integración de recepciones/devoluciones.
- `DICCIONARIO_FISICO_COMPRAS_PROVEEDORES_RECEPCIONES.md`: §6–7 recepción y detalle; §10–11 devolución y detalle; §24.2–24.7 FK e índices; §32–34 integración/locks.
- `DICCIONARIO_FISICO_INVENTARIO_MOVIMIENTOS.md`: §4 movimientos; §17–19 fuentes, índices y elegibilidad.
- `MANIFIESTO_FK_INDICES_CADENA_RECEPCIONES_DEVOLUCIONES_INVENTARIO_COSTOS_2026-12-18.md`: cinco FK y cinco índices de la cadena.
- `MATRIZ_POLITICAS_RLS.md`: §20 compras; §18 perfil técnico de validación diferida; §19 frontera GUC.
- `INVENTARIO_FISICO_Y_PERFILES_RLS.md`: §4 inventario entidad por entidad y perfiles de las siete tablas.
- `MATRIZ_INDICES_SOPORTE_FK_COMPRAS_INVENTARIO_COSTOS_FONDOS_2026-12-18.md`: índices hijos y brechas generales.

## 8. Estado y próximo paso

Este manifiesto consolida las columnas documentadas y separa lo que ya tiene tuplas exactas de lo que aún carece de cierre. No se ha creado fixture SQL, no se han aplicado migraciones y no se ejecutó PostgreSQL.

Siguiente tarea: completar un registro de FK/índices por tabla con todas las relaciones restantes y las expresiones CHECK/XOR completas, cotejando diccionarios maestros y dependencias. Después se redactará la matriz SQL RLS y el inventario ACL. Solo tras esa revisión se construirá la fixture completa en una base descartable autorizada.

**M06 permanece bloqueado.**
