# Diccionario físico — inventario y movimientos de stock

**Estado:** especificación física preliminar para revisión; no es DDL ejecutable ni implementación.
**Dependencias:** `MODELO_DE_DATOS.md`, `MATRIZ_ENTIDADES_POSTGRESQL.md`, `INVENTARIO_FISICO_Y_PERFILES_RLS.md`, `DICCIONARIO_FISICO_CATALOGO_PRECIOS_COSTOS.md`, `DICCIONARIO_FISICO_CORE_IDENTIDAD_TENANCY.md` y `DICCIONARIO_FISICO_GOBIERNO_IDENTIDAD_SESIONES.md`.
**Alcance:** saldos por producto/sucursal, libro inmutable de movimientos, ajustes, inventarios físicos, transferencias entre sucursales, mercadería en tránsito, diferencias, reservas y conciliación con costos.
**Fuera de alcance:** el detalle físico completo de compras, ventas, devoluciones, producción y reservas se cerrará en sus diccionarios de dominio. Este documento define los contratos que esos dominios deben cumplir al afectar inventario.

## 1. Principios y fuente de verdad

1. El stock se controla por comercio, sucursal y producto. El catálogo y las presentaciones son compartidos por comercio.
2. La cantidad de inventario se expresa siempre en la unidad base del producto. Una presentación comercial se convierte mediante el factor vigente/snapshot de esa operación.
3. `inventory_movements` es el libro histórico autoritativo de variaciones confirmadas de stock. Es append-only: no se actualiza ni elimina un movimiento confirmado.
4. `inventory_balances` es una proyección actual por producto/sucursal, reconstruible desde el libro y conciliable. No reemplaza ni duplica la historia.
5. La cantidad reservada proviene de reservas activas confirmadas. El saldo proyectado puede mantener el total reservado para lectura eficiente, pero ese valor debe poder reconstruirse desde las reservas y sus eventos.
6. La cantidad disponible se deriva: `on_hand_quantity - reserved_quantity`. No se almacena como una segunda verdad independiente.
7. La mercadería despachada en una transferencia deja el stock físico de origen y queda en tránsito. Solo la cantidad efectivamente recibida ingresa al stock físico de destino.
8. El tránsito se deriva de despachos menos recepciones y diferencias resueltas. No se suma al stock disponible de ninguna sucursal.
9. Cada operación de negocio que afecta stock y costo confirma ambos efectos en una única transacción lógica. Un movimiento de inventario no reemplaza un evento de costo ni viceversa.
10. El servidor es autoridad final para secuencia, autorización, hora de confirmación, idempotencia, concurrencia y saldo. El cliente no puede imponer saldos ni secuencias.
11. Los movimientos confirmados se corrigen mediante movimientos compensatorios vinculados al original. Nunca se reescribe el pasado.
12. Los datos históricos conservan la sucursal, producto, unidad base, cantidad, factor de conversión y snapshots necesarios para explicar el efecto aunque cambie el catálogo.

## 2. Convenciones

- UUID como identificador; `TIMESTAMPTZ` UTC para instantes; valores temporales y secuencias generados/controlados por servidor.
- Todas las entidades tenant-scoped llevan `business_id`; relaciones dentro del comercio usan FK compuestas.
- Las entidades con `branch_id` usan FK compuesta a `branches(business_id,id)`. RLS de tenant no sustituye la validación de alcance de sucursal.
- Cantidades: `NUMERIC(24,9)` en unidad base, sin redondear conversiones intermedias. La precisión comercial visible puede ser menor según unidad/presentación.
- Importes y valuaciones: tipos NUMERIC coherentes con el diccionario de costos y la moneda funcional.
- Los tipos de movimiento son códigos controlados por backend/dominio y versionados. No se aceptan códigos arbitrarios enviados por el cliente.
- Los estados de documentos operativos pueden cambiar antes de confirmar; los efectos de inventario solo nacen al confirmar el evento de dominio correspondiente.
- Las tablas históricas H no admiten UPDATE/DELETE desde runtime, incluidos administradores comerciales.

## 3. Saldos por sucursal — `inventory_balances`

**Ámbito:** B. Proyección actual reconciliable. Una fila por producto y sucursal; cantidades en unidad base.

| Columna | Tipo | Nulo | Regla |
|---|---|---:|---|
| `business_id` | UUID | No | Tenant |
| `branch_id` | UUID | No | Sucursal |
| `product_id` | UUID | No | Producto |
| `on_hand_quantity` | NUMERIC(24,9) | No | Stock físico neto; puede ser negativo si la política lo permite |
| `reserved_quantity` | NUMERIC(24,9) | No | Total de reservas activas no consumidas ni liberadas |
| `movement_sequence` | BIGINT | No | Última secuencia de inventario aplicada a esta combinación |
| `last_movement_id` | UUID | Sí | Último movimiento aplicado; FK compuesta por comercio/sucursal/producto |
| `last_reconciled_at` | TIMESTAMPTZ | Sí | Última conciliación completa |
| `updated_at` | TIMESTAMPTZ | No | Servidor |

Restricciones y reglas:
- PK `(business_id,branch_id,product_id)`.
- FK tenant-safe a sucursal y producto.
- FK compuesta `(business_id,branch_id,product_id,last_movement_id)` a `inventory_movements(business_id,branch_id,product_id,id)` cuando `last_movement_id` no sea NULL. La tabla de movimientos debe declarar esa clave candidata.
- CHECK `reserved_quantity >= 0`. El stock físico puede ser negativo cuando la política comercial lo permite.
- La disponibilidad se calcula como `on_hand_quantity - reserved_quantity`; no se persiste como campo editable.
- La reserva nunca puede exceder la cantidad permitida por la política de reserva y el saldo disponible en el instante de confirmación. Se valida bajo bloqueo transaccional.
- Un producto con `tracks_stock=false` no genera movimientos ordinarios ni reservas de inventario.
- La fila puede crearse al primer movimiento confirmado o por inicialización controlada con saldo cero. No se crea una fila por cada producto sin uso.
- `movement_sequence` es monotónica por comercio/sucursal/producto y no se reutiliza. La secuencia se asigna en servidor bajo bloqueo de la fila de saldo.
- La proyección se actualiza en la misma transacción que inserta el movimiento. Un fallo revierte ambos efectos.
- La reconstrucción usa movimientos confirmados y, para `reserved_quantity`, el ledger/proyección de reservas. Nunca se reconstruye el stock físico sumando reservas.
- La diferencia entre proyección y suma de movimientos es un incidente de integridad: se registra, alerta y corrige mediante reconstrucción controlada, sin editar movimientos históricos.

## 4. Libro de movimientos — `inventory_movements`

**Ámbito:** H/B. Libro append-only de cada variación confirmada de stock físico.

| Columna | Tipo | Nulo | Regla |
|---|---|---:|---|
| `id` | UUID | No | PK |
| `business_id` | UUID | No | Tenant |
| `branch_id` | UUID | No | Sucursal afectada |
| `product_id` | UUID | No | Producto |
| `movement_sequence` | BIGINT | No | Secuencia por comercio/sucursal/producto |
| `movement_type` | TEXT | No | Código de evento de dominio controlado |
| `quantity_delta_base` | NUMERIC(24,9) | No | Variación firmada en unidad base |
| `quantity_before` | NUMERIC(24,9) | No | Snapshot del saldo físico previo |
| `quantity_after` | NUMERIC(24,9) | No | Snapshot del saldo físico posterior |
| `base_unit_id` | UUID | No | Unidad base snapshot/referenciada |
| `purchase_receipt_item_id` | UUID | Sí | Detalle de recepción de compra aceptada |
| `sale_item_id` | UUID | Sí | Renglón de venta confirmada |
| `sale_reversal_item_id` | UUID | Sí | Detalle de cancelación integral de venta; movimiento positivo compensatorio |
| `sale_return_receipt_id` | UUID | Sí | Recepción física usable de devolución de cliente |
| `purchase_return_item_id` | UUID | Sí | Detalle de devolución física a proveedor |
| `inventory_adjustment_item_id` | UUID | Sí | Detalle de ajuste autorizado |
| `stock_transfer_dispatch_item_id` | UUID | Sí | Detalle de despacho entre sucursales |
| `stock_transfer_receipt_item_id` | UUID | Sí | Detalle de recepción entre sucursales |
| `production_consumption_id` | UUID | Sí | Consumo de producción |
| `production_output_id` | UUID | Sí | Salida de producción |
| `idempotency_key` | TEXT | No | Clave única de operación confirmable |
| `correlation_id` | UUID | No | Correlación entre efectos de una operación |
| `reversal_of_movement_id` | UUID | Sí | Movimiento original compensado |
| `occurred_at` | TIMESTAMPTZ | No | Instante de negocio declarado/snapshot validado |
| `recorded_at` | TIMESTAMPTZ | No | Instante de confirmación del servidor |
| `created_by_membership_id` | UUID | Sí | Actor humano, si corresponde |
| `device_registration_id` | UUID | Sí | Dispositivo autorizado que originó la solicitud |
| `reason_code` | TEXT | Sí | Motivo controlado cuando aplique |
| `notes` | TEXT | Sí | Observación no sensible |

Restricciones:
- PK `id`; UNIQUE `(business_id,id)`.
- UNIQUE `(business_id,idempotency_key)` para impedir duplicación de efectos por reintentos.
- UNIQUE `(business_id,branch_id,product_id,movement_sequence)`.
- UNIQUE `(business_id,branch_id,product_id,id)` como clave candidata para referencias de saldo y compensación.
- FK compuestas a sucursal, producto, unidad base y membresía. La relación de dispositivo debe validar usuario/membresía/tenant según el esquema de dispositivos.
- FK tipada `(business_id,branch_id,sale_reversal_item_id,product_id)` al detalle de reversión, con clave candidata equivalente en `sale_reversal_items`; el detalle debe pertenecer al mismo producto/sucursal y venta original.
- FK autorreferente `(business_id,branch_id,product_id,reversal_of_movement_id)` a movimiento del mismo producto y sucursal.
- CHECK `quantity_delta_base <> 0`; `quantity_after = quantity_before + quantity_delta_base` dentro de la precisión almacenada.
- La secuencia y snapshots antes/después los calcula el servidor dentro de la transacción; nunca se aceptan como autoridad desde Android/Web.
- No se admite referencia polimórfica `source_domain/source_id/source_line_id`. Cada fuente usa FK tipada tenant-safe y CHECK por `movement_type`; la sucursal y producto del movimiento deben coincidir con los del detalle fuente mediante FK compuesta o constraint trigger diferible.
- Índices UNIQUE parciales por cada FK tipada impiden que un mismo detalle fuente genere dos movimientos. La granularidad por etapa se define explícitamente para transferencias parciales.
- Los detalles fuente no almacenan una FK inversa `movement_id`; el ledger de inventario referencia el detalle. Los movimientos de origen y su compensación quedan vinculados. Una compensación no elimina ni cambia el original.
- No UPDATE/DELETE desde runtime. El servicio de dominio inserta el movimiento y actualiza el saldo en la misma transacción.
- El snapshot de cantidad antes/después permite auditoría rápida; la verdad histórica sigue siendo la secuencia de movimientos.

### 4.1 Tipos y signos de movimientos

El catálogo de códigos se mantiene en backend con versión y validación por dominio. Como mínimo, se contemplan efectos asociados a:

- Recepción de compra: incremento por cantidad físicamente recibida y aceptada.
- Salida por venta/entrega: decremento por cantidad efectivamente vendida/entregada.
- Devolución de cliente: incremento únicamente al confirmar recepción física de la mercadería en la sucursal receptora y en condición inventariable.
- Devolución a proveedor: decremento al confirmar la salida física.
- Ajuste positivo/negativo: diferencia de inventario autorizada y confirmada.
- Despacho de transferencia: decremento en sucursal origen.
- Recepción de transferencia: incremento en sucursal destino por cantidad efectivamente recibida.
- Reversión/compensación: efecto opuesto vinculado al movimiento que se corrige.
- Consumo/salida y entrada de producción: según el documento de producción y su confirmación.

No se genera movimiento por presupuesto, pedido pendiente, compra no recibida, venta no confirmada, reserva, consulta, conteo aún no conciliado ni mercadería meramente despachada hacia otra sucursal como si ya hubiera sido recibida.

### 4.2 Mapeo de fuente tipada y exclusividad

| movement_type | FK fuente obligatoria | Signo esperado |
|---|---|---|
| `purchase_receipt` | `purchase_receipt_item_id` | positivo |
| `sale_issue` | `sale_item_id` | negativo |
| `customer_return_receipt` | `sale_return_receipt_id` | positivo |
| `supplier_return_dispatch` | `purchase_return_item_id` | negativo |
| `adjustment` | `inventory_adjustment_item_id` | positivo o negativo |
| `transfer_out` | `stock_transfer_dispatch_item_id` | negativo |
| `transfer_in` | `stock_transfer_receipt_item_id` | positivo |
| `production_consumption` | `production_consumption_id` | negativo |
| `production_output` | `production_output_id` | positivo |
| `reversal` | `reversal_of_movement_id` | compensatorio genérico solo para compensaciones que no tengan una fuente de dominio más específica |
| `sale_reversal` | `sale_reversal_item_id` + `reversal_of_movement_id` | positivo; compensa el `sale_issue` original |

CHECK exige exactamente la FK correspondiente al tipo; `sale_reversal` requiere simultáneamente el detalle tipado y el movimiento original compensado. Un movimiento manual futuro requiere entidad fuente tipada o un tipo explícito sin fuente con autorización/motivo; nunca se usa un UUID genérico. UNIQUE parcial por cada FK fuente impide doble efecto. La sucursal y el producto del movimiento deben coincidir con el detalle fuente mediante FK compuesta o constraint trigger diferible.

## 5. Ajustes de inventario

El ajuste es una operación de dominio con borrador editable y confirmación autorizada. No se permite editar directamente `inventory_balances`.

### 5.1 Cabecera — `inventory_adjustments`

**Ámbito:** B antes de confirmar; su confirmación produce eventos H/B.

| Columna | Tipo | Nulo | Regla |
|---|---|---:|---|
| `id` | UUID | No | PK |
| `business_id` | UUID | No | Tenant |
| `branch_id` | UUID | No | Sucursal |
| `adjustment_number` | BIGINT | No | Numeración interna por sucursal |
| `status` | TEXT | No | `draft`, `confirmed`, `cancelled` |
| `reason_code` | TEXT | No | Motivo controlado |
| `reason_detail` | TEXT | Sí | Explicación |
| `created_by_membership_id` | UUID | No | Creador |
| `approved_by_membership_id` | UUID | Sí | Aprobador requerido según permisos/política |
| `confirmed_by_membership_id` | UUID | Sí | Actor que confirma/ejecuta; no sustituye al aprobador |
| `created_at` | TIMESTAMPTZ | No | Servidor |
| `approved_at` | TIMESTAMPTZ | Sí | Instante server-side de aprobación previa |
| `confirmed_at` | TIMESTAMPTZ | Sí | Servidor |
| `approval_policy_version_id` | UUID | Sí | Versión de política evaluada |
| `approval_policy_rule_id` | UUID | Sí | Regla concreta evaluada |
| `approval_payload_hash` | CHAR(64) | Sí | SHA-256 hexadecimal minúsculo del payload canónico aprobado |
| `approval_expires_at` | TIMESTAMPTZ | Sí | Vencimiento server-side, si la regla lo define |
| `approval_consumed_at` | TIMESTAMPTZ | Sí | Consumo atómico con confirmación |
| `idempotency_key` | TEXT | No | Idempotencia de confirmación |
| `correlation_id` | UUID | No | Correlación |

Restricciones:
- PK `id`; UNIQUE `(business_id,id)` y `(business_id,id,branch_id)`; UNIQUE `(business_id,branch_id,adjustment_number)`; UNIQUE `(business_id,idempotency_key)`. La clave con sucursal soporta FK exacta desde sus renglones.
- FK compuestas a sucursal y membresías.
- CHECK de estados y coherencia de timestamps/aprobadores; cuando no se requiere aprobación, los cinco campos comunes quedan NULL; cuando se requiere, versión/regla/hash/aprobador/approved_at son obligatorios y el consumo ocurre al confirmar.
- FK tenant-safe a `business_segregation_policy_versions` y FK compuesta de regla a `business_segregation_policy_rules`, verificando que la regla pertenezca a la versión.
- Solo borradores pueden modificarse o cancelarse. Confirmado es inmutable.
- La confirmación exige permiso específico de ajuste; la aprobación separada se exige cuando la matriz de permisos o el umbral configurado lo requiera. El creador no puede aprobar su propio ajuste cuando se requiera doble control.
- Cada renglón confirmado genera exactamente un movimiento de inventario y, cuando corresponda, un evento de costo en la misma transacción.
- El ajuste no permite seleccionar libremente un costo arbitrario para modificar valuación: se aplica la política de costo vigente y se registra snapshot/razón.

### 5.2 Detalle — `inventory_adjustment_items`

| Columna | Tipo | Nulo | Regla |
|---|---|---:|---|
| `id` | UUID | No | PK |
| `business_id` | UUID | No | Tenant |
| `adjustment_id` | UUID | No | Cabecera |
| `branch_id` | UUID | No | Sucursal snapshot, igual a la sucursal de la cabecera |
| `product_id` | UUID | No | Producto |
| `base_unit_id` | UUID | No | Unidad base |
| `system_quantity_snapshot` | NUMERIC(24,9) | No | Saldo físico observado al preparar el ajuste |
| `system_quantity_at_confirmation` | NUMERIC(24,9) | No | Saldo físico revalidado bajo bloqueo al confirmar |
| `counted_quantity` | NUMERIC(24,9) | No | Cantidad física declarada |
| `quantity_delta_base` | NUMERIC(24,9) | No | Diferencia calculada contra saldo revalidado |
| `cost_snapshot` | NUMERIC(20,6) | Sí | Costo aplicado al efecto |
| `created_at` | TIMESTAMPTZ | No | Servidor |

Restricciones:
- FK compuesta `(business_id,adjustment_id,branch_id)` a cabecera, además de FK tenant-safe a producto y unidad.
- UNIQUE `(business_id,adjustment_id,product_id)` y UNIQUE `(business_id,branch_id,id,product_id)` para que el movimiento de inventario y el evento de costo puedan referenciar el renglón con tenant/sucursal/producto exactos.
- El movimiento generado referencia este detalle mediante `inventory_adjustment_item_id`; no se almacena FK inversa en el detalle.
- CHECK cantidades válidas; `quantity_delta_base = counted_quantity - system_quantity_at_confirmation` calculado/validado por servidor. El snapshot inicial se conserva para explicar cambios ocurridos durante la preparación.
- No permitir detalle de producto `tracks_stock=false`.
- El saldo se vuelve a validar al confirmar bajo bloqueo. Si cambió desde el snapshot, la operación debe recalcular diferencia o pedir revisión explícita; nunca aplicar silenciosamente una diferencia obsoleta.
- La diferencia cero no genera movimiento.

## 6. Inventarios físicos y conteos

El conteo físico registra observaciones; no altera stock hasta una conciliación confirmada. Debe permitir conteos completos o parciales, por categoría, ubicación o selección de productos, sin asumir que lo no contado equivale a cero.

### 6.1 Sesión — `stock_counts`

**Ámbito:** B. Cabecera mutable hasta cierre/conciliación.

| Columna | Tipo | Nulo | Regla |
|---|---|---:|---|
| `id` | UUID | No | PK |
| `business_id` | UUID | No | Tenant |
| `branch_id` | UUID | No | Sucursal |
| `count_number` | BIGINT | No | Número por sucursal |
| `count_type` | TEXT | No | `full`, `partial`, `cycle` |
| `status` | TEXT | No | `draft`, `in_progress`, `submitted`, `reconciled`, `cancelled` |
| `cutoff_at` | TIMESTAMPTZ | No | Corte lógico/temporal de referencia |
| `snapshot_sequence` | BIGINT | Sí | Referencia de corte; la secuencia puede ser por producto y se conserva también en detalle |
| `freeze_movements` | BOOLEAN | No | Si se congela operativamente el producto/sucursal durante el conteo |
| `scope_definition` | JSONB | No | Criterio reproducible de alcance, no fuente de cantidades |
| `created_by_membership_id` | UUID | No | Creador |
| `submitted_by_membership_id` | UUID | Sí | Responsable de presentación |
| `reconciled_by_membership_id` | UUID | Sí | Usuario que confirma conciliación |
| `created_at` | TIMESTAMPTZ | No | Servidor |
| `submitted_at` | TIMESTAMPTZ | Sí | Servidor |
| `reconciled_at` | TIMESTAMPTZ | Sí | Servidor |
| `idempotency_key` | TEXT | No | Idempotencia de conciliación |

Restricciones:
- PK `id`; UNIQUE tenant/ID; UNIQUE por comercio/sucursal/número e idempotency key.
- FK compuestas a sucursal y membresías.
- CHECK de estados y coherencia de fechas.
- Solo una sesión activa incompatible puede congelar el mismo alcance/sucursal; la API serializa la apertura.
- Si `freeze_movements=true`, el backend impide movimientos sobre el alcance congelado hasta liberar el conteo o establece una cola controlada. No se depende de la interfaz para bloquear.
- Si no se congelan movimientos, el conteo debe reconciliar contra un corte consistente: movimientos posteriores al corte se consideran al calcular saldo esperado a la hora de confirmación o el conteo se somete a revisión. El método elegido debe quedar fijado en la sesión.
- Conteos cancelados o abandonados no cambian inventario.

### 6.2 Alcance y renglones — `stock_count_items`

| Columna | Tipo | Nulo | Regla |
|---|---|---:|---|
| `id` | UUID | No | PK |
| `business_id` | UUID | No | Tenant |
| `stock_count_id` | UUID | No | Sesión |
| `product_id` | UUID | No | Producto |
| `base_unit_id` | UUID | No | Unidad base snapshot |
| `system_quantity_at_cutoff` | NUMERIC(24,9) | No | Saldo esperado al corte |
| `movement_sequence_at_cutoff` | BIGINT | No | Última secuencia de inventario incluida en el saldo al corte |
| `counted_quantity` | NUMERIC(24,9) | Sí | Primer conteo presentado |
| `recount_quantity` | NUMERIC(24,9) | Sí | Recuento independiente opcional |
| `accepted_quantity` | NUMERIC(24,9) | Sí | Cantidad final aceptada para conciliación |
| `counted_by_membership_id` | UUID | Sí | Responsable del conteo |
| `recounted_by_membership_id` | UUID | Sí | Responsable del recuento |
| `difference_quantity` | NUMERIC(24,9) | Sí | Diferencia entre cantidad aceptada y saldo teórico reconciliado |
| `line_status` | TEXT | No | `pending`, `counted`, `recount_required`, `accepted`, `adjusted`, `excluded` |
| `counted_at` | TIMESTAMPTZ | Sí | Servidor |
| `created_at` | TIMESTAMPTZ | No | Servidor |

Restricciones:
- UNIQUE `(business_id,stock_count_id,product_id)`.
- FK tenant-safe a sesión, producto, unidad y membresías. El movimiento de ajuste generado al conciliar referencia el detalle/ajuste correspondiente; el conteo no guarda FK inversa al movimiento.
- El detalle solo contiene productos incluidos en el alcance. Ausencia de renglón significa no contado, nunca stock cero.
- La secuencia por producto/sucursal identifica exactamente qué movimientos forman el saldo al corte. El corte no se identifica únicamente con timestamp.
- La cantidad contada no puede ser negativa salvo que el proceso de conteo permita documentar explícitamente un saldo negativo de sistema; la existencia física observada no puede ser menor que cero.
- Si recuento difiere del primer conteo, queda conservado y se aplica la regla de aprobación/recuento configurada. La cantidad finalmente aceptada se registra en `accepted_quantity`; no se sobrescriben los conteos originales.
- `difference_quantity` se calcula como `accepted_quantity - system_quantity_at_cutoff`, ajustando el saldo teórico por los movimientos posteriores al corte cuando el modo de conteo no congeló movimientos. No se usa un valor de pantalla desactualizado.
- La conciliación genera ajustes/movimientos compensatorios únicamente para renglones aceptados con diferencia distinta de cero.

### 6.3 Conciliación y cierre

- Presentar un conteo no altera stock.
- La conciliación requiere permiso específico y, cuando corresponda, aprobación independiente según umbral/segregación de funciones.
- El servidor vuelve a validar el corte, bloquea las filas de saldo afectadas en orden determinista y calcula diferencias.
- La transacción crea el ajuste, sus detalles, los movimientos y eventos de costo requeridos, actualiza proyecciones y marca la sesión conciliada.
- Todo se confirma o revierte; no puede quedar una parte del conteo aplicada.
- Si no puede demostrarse una base temporal consistente por movimientos concurrentes, la conciliación queda en revisión y no afecta saldos.
- Una sesión conciliada es inmutable. Correcciones posteriores requieren nuevo ajuste con referencia al conteo original.

## 7. Transferencias entre sucursales

Una transferencia es un documento entre dos sucursales del mismo comercio. El despacho reduce stock en origen; la recepción incrementa stock en destino. El tránsito es un estado cuantitativo separado, no stock de sucursal.

### 7.1 Cabecera — `stock_transfers`

**Ámbito:** B. Documento operativo.

| Columna | Tipo | Nulo | Regla |
|---|---|---:|---|
| `id` | UUID | No | PK |
| `business_id` | UUID | No | Tenant |
| `transfer_number` | BIGINT | No | Numeración interna del comercio |
| `origin_branch_id` | UUID | No | Sucursal origen |
| `destination_branch_id` | UUID | No | Sucursal destino |
| `status` | TEXT | No | `draft`, `approved`, `in_transit`, `partially_received`, `received`, `discrepancy_review`, `closed`, `cancelled` |
| `requested_by_membership_id` | UUID | No | Solicitante |
| `approved_by_membership_id` | UUID | Sí | Aprobador previo; distinto del ejecutor cuando la política exige separación |
| `dispatched_by_membership_id` | UUID | Sí | Responsable de despacho |
| `created_at` | TIMESTAMPTZ | No | Servidor |
| `approved_at` | TIMESTAMPTZ | Sí | Servidor |
| `approval_policy_version_id` | UUID | Sí | Versión de política evaluada |
| `approval_policy_rule_id` | UUID | Sí | Regla concreta evaluada |
| `approval_payload_hash` | CHAR(64) | Sí | SHA-256 hexadecimal minúsculo del payload canónico aprobado |
| `approval_expires_at` | TIMESTAMPTZ | Sí | Vencimiento server-side, si la regla lo define |
| `approval_consumed_at` | TIMESTAMPTZ | Sí | Consumo atómico con despacho |
| `dispatched_at` | TIMESTAMPTZ | Sí | Servidor |
| `closed_at` | TIMESTAMPTZ | Sí | Servidor |
| `reason` | TEXT | Sí | Motivo |
| `idempotency_key` | TEXT | No | Idempotencia de creación/confirmación según comando |
| `correlation_id` | UUID | No | Correlación |

Restricciones:
- PK `id`; UNIQUE `(business_id,id)`; UNIQUE `(business_id,transfer_number)`; UNIQUE `(business_id,id,origin_branch_id)`, `(business_id,id,destination_branch_id)` y `(business_id,id,origin_branch_id,destination_branch_id)`; unicidad idempotente por comando.
- FK compuestas `(business_id,origin_branch_id)` y `(business_id,destination_branch_id)` a `branches(business_id,id)`, además de las FK tenant-safe a membresías.
- UNIQUE `(business_id,id,origin_branch_id,destination_branch_id)` como clave candidata para documentos hijos; UNIQUE `(business_id,id,origin_branch_id)` y `(business_id,id,destination_branch_id)` para validar por separado despachos y recepciones.
- CHECK origen distinto de destino.
- Ambos branch_id deben pertenecer al mismo business_id. El actor debe tener permisos y alcance para cada sucursal según la acción.
- La transferencia no se despacha ni recibe offline en la primera versión; requiere conexión y validación server-side.
- Solo el borrador puede editar renglones libremente. Aprobación, despacho, recepción y cierre son transiciones controladas y auditadas.
- La cancelación solo es posible antes del despacho. Después del despacho, cualquier corrección se resuelve mediante recepción, diferencia y/o movimiento compensatorio; no se cancela el tránsito borrando efectos.

### 7.2 Renglones — `stock_transfer_items`

| Columna | Tipo | Nulo | Regla |
|---|---|---:|---|
| `id` | UUID | No | PK |
| `business_id` | UUID | No | Tenant |
| `transfer_id` | UUID | No | Cabecera |
| `product_id` | UUID | No | Producto |
| `base_unit_id` | UUID | No | Unidad base |
| `requested_quantity` | NUMERIC(24,9) | No | Cantidad solicitada |
| `approved_quantity` | NUMERIC(24,9) | No | Cantidad aprobada |
| `dispatched_quantity` | NUMERIC(24,9) | No | Total despachado acumulado |
| `received_quantity` | NUMERIC(24,9) | No | Total recibido acumulado |
| `resolved_difference_quantity` | NUMERIC(24,9) | No | Cantidad resuelta como faltante/daño/pérdida |
| `origin_unit_cost_snapshot` | NUMERIC(20,6) | Sí | Costo contable de origen al despacho |
| `currency_code` | CHAR(3) | No | Moneda funcional |
| `created_at` | TIMESTAMPTZ | No | Servidor |

Restricciones:
- UNIQUE `(business_id,transfer_id,product_id)` para una línea agregada por producto.
- UNIQUE `(business_id,transfer_id,id,product_id,base_unit_id)` como clave candidata para los detalles de despacho/recepción.
- FK `(business_id,transfer_id)` a cabecera, `(business_id,product_id)` a producto y `(business_id,base_unit_id)` a unidad base. La sucursal origen/destino se hereda de la cabecera y se valida en los documentos de despacho/recepción; no se presenta una FK de cuatro columnas contra una cabecera que no contiene producto ni unidad.
- CHECK cantidades no negativas y `dispatched_quantity <= approved_quantity`.
- `received_quantity + resolved_difference_quantity <= dispatched_quantity`; lo restante es tránsito pendiente.
- El costo unitario snapshot se fija en el primer despacho y no se cambia en recepciones parciales.
- La cantidad despachada no puede superar stock disponible si la política de stock lo bloquea; si permite stock negativo, se aplica la política de salida negativa y su costeo.
- Un producto sin control de stock no se incluye en transferencia.

### 7.3 Despachos — `stock_transfer_dispatches` y `stock_transfer_dispatch_items`

**Cabecera `stock_transfer_dispatches` — ámbito H/B:**
- `id UUID PK`, `business_id UUID NOT NULL`, `transfer_id UUID NOT NULL`, `dispatch_number INTEGER NOT NULL`.
- `origin_branch_id UUID NOT NULL` (sucursal origen snapshot, debe coincidir con la cabecera de transferencia).
- `dispatched_at TIMESTAMPTZ NOT NULL`, `dispatched_by_membership_id UUID NOT NULL`.
- `idempotency_key TEXT NOT NULL`, `correlation_id UUID NOT NULL`, `created_at TIMESTAMPTZ NOT NULL`.
- UNIQUE tenant/ID, UNIQUE `(business_id,transfer_id,dispatch_number)`, UNIQUE `(business_id,idempotency_key)`.
- FK compuesta `(business_id,transfer_id,origin_branch_id)` a `stock_transfers(business_id,id,origin_branch_id)` y FK a membresía.
- UNIQUE `(business_id,transfer_id,id)` y `(business_id,id,transfer_id,origin_branch_id)` para enlazar detalles y mantener sucursal de origen.
- Un despacho confirmado es inmutable.

**Detalle `stock_transfer_dispatch_items` — ámbito H/B:**
- `id UUID PK`, `business_id UUID NOT NULL`, `dispatch_id UUID NOT NULL`, `transfer_id UUID NOT NULL`, `transfer_item_id UUID NOT NULL`.
- `branch_id UUID NOT NULL` (sucursal origen), `product_id UUID NOT NULL`, `base_unit_id UUID NOT NULL`.
- `quantity_dispatched NUMERIC(24,9) NOT NULL`.
- `origin_unit_cost_snapshot NUMERIC(20,6) NULL`. `product_cost_events` y `inventory_movements` referencian este detalle mediante sus FK tipadas; el detalle no guarda FK inversas.
- `created_at TIMESTAMPTZ NOT NULL`.
- FK compuestas a despacho `(business_id,dispatch_id,transfer_id,branch_id)` y renglón `(business_id,transfer_id,transfer_item_id,product_id,base_unit_id)`; FK a unidad. UNIQUE `(business_id,dispatch_id,id,transfer_item_id)`, `(business_id,transfer_id,id,transfer_item_id)` y `(business_id,branch_id,product_id,id)` para que las FK de detalle y los ledgers puedan referenciar el origen tipado sin ambigüedad.
- CHECK cantidad positiva.
- El movimiento de inventario origen es negativo; el tránsito aumenta por la misma cantidad. El evento de costo conserva el valor contable de origen.
- El detalle y el movimiento se insertan atómicamente; no se despacha parcialmente un renglón sin registrar exactamente la cantidad efectiva.

### 7.4 Recepciones parciales — `stock_transfer_receipts` y `stock_transfer_receipt_items`

**Cabecera `stock_transfer_receipts` — ámbito H/B:**
- `id UUID PK`, `business_id UUID NOT NULL`, `transfer_id UUID NOT NULL`, `receipt_number INTEGER NOT NULL`.
- `destination_branch_id UUID NOT NULL` (sucursal destino snapshot, debe coincidir con la cabecera de transferencia).
- `received_at TIMESTAMPTZ NOT NULL`, `received_by_membership_id UUID NOT NULL`.
- `idempotency_key TEXT NOT NULL`, `correlation_id UUID NOT NULL`, `created_at TIMESTAMPTZ NOT NULL`.
- UNIQUE tenant/ID, UNIQUE `(business_id,transfer_id,receipt_number)`, UNIQUE `(business_id,idempotency_key)`.
- FK compuesta `(business_id,transfer_id,destination_branch_id)` a `stock_transfers(business_id,id,destination_branch_id)` y FK a membresía.
- UNIQUE `(business_id,transfer_id,id)` y `(business_id,id,transfer_id,destination_branch_id)` para enlazar detalles y mantener sucursal de destino.
- Cada recepción confirmada es inmutable; una transferencia admite varias recepciones parciales.

**Detalle `stock_transfer_receipt_items` — ámbito H/B:**
- `id UUID PK`, `business_id UUID NOT NULL`, `receipt_id UUID NOT NULL`, `transfer_id UUID NOT NULL`, `transfer_item_id UUID NOT NULL`.
- `branch_id UUID NOT NULL` (sucursal destino), `product_id UUID NOT NULL`, `base_unit_id UUID NOT NULL`.
- `quantity_received NUMERIC(24,9) NOT NULL`.
- `condition_code TEXT NOT NULL` (por ejemplo, aceptada o dañada; catálogo controlado).
- `created_at TIMESTAMPTZ NOT NULL`. `product_cost_events` y `inventory_movements` referencian este detalle mediante sus FK tipadas; el detalle no guarda FK inversas.
- FK compuestas a recepción `(business_id,receipt_id,transfer_id,branch_id)` y renglón `(business_id,transfer_id,transfer_item_id,product_id,base_unit_id)`; FK a unidad. UNIQUE `(business_id,receipt_id,id,transfer_item_id)`, `(business_id,transfer_id,id,transfer_item_id)` y `(business_id,branch_id,product_id,id)` para que las FK de detalle y los ledgers puedan referenciar el origen tipado sin ambigüedad.
- CHECK cantidad positiva.
- Solo la cantidad aceptada como inventariable genera incremento de stock destino. Mercadería dañada/no aceptada no se incorpora como disponible; se documenta como diferencia y sigue el proceso de resolución.
- La suma acumulada recibida por renglón no supera la cantidad despachada.
- El ingreso destino conserva el costo unitario contable snapshot del origen, no el promedio anterior del destino. El evento de costo de destino y movimiento de inventario se confirman juntos.

### 7.5 Diferencias — `stock_transfer_discrepancies`

**Ámbito:** H/B. Registro inmutable de faltantes, daños, pérdidas u otras diferencias detectadas en despacho/recepción.

Campos:
- `id UUID PK`, `business_id UUID NOT NULL`, `transfer_id UUID NOT NULL`, `transfer_item_id UUID NOT NULL`, `product_id UUID NOT NULL`.
- `stock_transfer_dispatch_item_id UUID NULL`, `stock_transfer_receipt_item_id UUID NULL`.
- `discrepancy_type TEXT NOT NULL`: código controlado (faltante, daño, pérdida u otro aprobado).
- `quantity NUMERIC(24,9) NOT NULL`, `base_unit_id UUID NOT NULL`.
- `detected_at TIMESTAMPTZ NOT NULL`, `detected_by_membership_id UUID NOT NULL`, `reason TEXT NOT NULL`.
- `idempotency_key TEXT NOT NULL`, `created_at TIMESTAMPTZ NOT NULL`.

La discrepancia es el hecho inmutable de detección. Su estado actual se deriva de eventos; no se modifican sus datos originales para registrar resolución.

Restricciones y reglas:
- UNIQUE `(business_id,id)`, `(business_id,transfer_id,id)`, `(business_id,transfer_id,id,transfer_item_id)` y `(business_id,transfer_id,id,transfer_item_id,product_id)`; FK a transferencia y renglón `(business_id,transfer_id,transfer_item_id,product_id,base_unit_id)`, y FK a despacho/recepción `(business_id,transfer_id,stock_transfer_dispatch_item_id,transfer_item_id)` / `(business_id,transfer_id,stock_transfer_receipt_item_id,transfer_item_id)` cuando se informen.
- CHECK cantidad positiva y tipo de diferencia controlado; al menos una de `stock_transfer_dispatch_item_id` o `stock_transfer_receipt_item_id` debe existir. Si ambas se informan, sus FK compuestas deben demostrar que pertenecen a la misma transferencia y al mismo renglón.
- La suma de cantidades de diferencias abiertas/resueltas no puede contabilizar dos veces una misma cantidad despachada; validar bajo bloqueo del renglón de transferencia.
- La discrepancia no tiene columnas mutables de resolución: cada transición se inserta en `stock_transfer_discrepancy_events`.
- Una diferencia no se resuelve simplemente reduciendo el tránsito de manera manual. La resolución debe producir una transición auditada: recepción posterior, reconocimiento de pérdida/daño, devolución a origen u otra acción expresamente soportada.
- Solo al confirmar una resolución se reduce la cantidad pendiente en tránsito. La resolución contable genera el evento de costo/merma correspondiente según política aprobada.
- Una diferencia detectada no debe contarse simultáneamente como recibida y como faltante.
- Las discrepancias son append-only; las transiciones y resoluciones se conservan en el ledger de eventos siguiente, sin UPDATE/DELETE del hecho original.

### 7.6 Eventos de resolución de diferencias — `stock_transfer_discrepancy_events`

**Ámbito:** H/B. Ledger append-only de transiciones y resoluciones de una discrepancia.

| Columna | Tipo | Nulo | Regla |
|---|---|---:|---|
| `id` | UUID | No | PK |
| `business_id` | UUID | No | Tenant |
| `transfer_id` | UUID | No | Transferencia |
| `discrepancy_id` | UUID | No | Hecho detectado |
| `transfer_item_id` | UUID | No | Renglón de transferencia afectado |
| `branch_id` | UUID | No | Sucursal donde se aplica la resolución |
| `product_id` | UUID | No | Producto del renglón afectado |
| `base_unit_id` | UUID | No | Unidad base del renglón |
| `event_sequence` | BIGINT | No | Secuencia por discrepancia |
| `reversal_of_event_id` | UUID | Sí | Evento de resolución original compensado |
| `event_type` | TEXT | No | `resolution_confirmed`, `resolution_reversed`, `reopened` |
| `resolution_code` | TEXT | No | Catálogo controlado de resolución |
| `quantity_resolved` | NUMERIC(24,9) | Sí | Cantidad afectada; obligatoria y positiva para confirmar/revertir, NULL para reapertura |
| `stock_transfer_receipt_item_id` | UUID | Sí | Recepción tardía que resuelve cantidad por ingreso físico |
| `inventory_adjustment_item_id` | UUID | Sí | Ajuste autorizado que reconoce merma/pérdida cuando corresponda |
| `stock_transfer_dispatch_item_id` | UUID | Sí | Despacho de una transferencia inversa para devolución física a origen |
| `actor_membership_id` | UUID | No | Actor que registra/autoriza la transición según permiso |
| `occurred_at` | TIMESTAMPTZ | No | Fecha de negocio validada |
| `recorded_at` | TIMESTAMPTZ | No | Fecha server-side |
| `idempotency_key` | TEXT | No | Idempotencia por comando |
| `correlation_id` | UUID | No | Correlación del efecto |
| `notes` | TEXT | Sí | Observación no sensible |

Restricciones:
- UNIQUE `(business_id,id)`, `(business_id,discrepancy_id,event_sequence)`, `(business_id,discrepancy_id,id)` y `(business_id,idempotency_key)`. La clave `(business_id,discrepancy_id,id)` soporta la FK autorreferente de compensación.
- FK compuestas a discrepancia `(business_id,transfer_id,discrepancy_id,transfer_item_id,product_id)`, renglón `(business_id,transfer_id,transfer_item_id,product_id,base_unit_id)`, sucursal y actor/membresía.
- FK compuesta a recepción `(business_id,branch_id,product_id,stock_transfer_receipt_item_id)`, ajuste `(business_id,branch_id,product_id,inventory_adjustment_item_id)` o despacho `(business_id,branch_id,product_id,stock_transfer_dispatch_item_id)` según la fuente; cada una se activa solo para el tipo de resolución correspondiente.
- CHECK por tipo: `resolution_confirmed` requiere `quantity_resolved > 0`, exactamente una fuente tipada compatible con `resolution_code` (`late_receipt`, `recognized_loss` o `return_to_origin`) y `reversal_of_event_id IS NULL`; `resolution_reversed` requiere `quantity_resolved > 0`, `reversal_of_event_id` no NULL y las tres fuentes tipadas NULL; `reopened` requiere `quantity_resolved`, `reversal_of_event_id` y las tres fuentes tipadas NULL, y no genera efecto físico/contable. FK autorreferente `(business_id,discrepancy_id,reversal_of_event_id)` a `(business_id,discrepancy_id,id)`; un trigger/procedimiento valida que el evento revertido sea una resolución confirmada de la misma discrepancia y que no haya sido revertida antes.
- La suma neta de eventos confirmados no supera la cantidad detectada ni la cantidad despachada pendiente del renglón. Se valida con lock de discrepancia y renglón.
- Una resolución confirmada actualiza la proyección de estado de la discrepancia y el tránsito en la misma transacción que sus efectos físicos/contables. No edita la fila de detección.
- No UPDATE/DELETE desde runtime; correcciones mediante evento compensatorio.

## 7.7 Conciliación de cantidades en tránsito

Por cada renglón de transferencia:

`dispatched_quantity = received_quantity + resolved_difference_quantity + in_transit_quantity`

Donde `in_transit_quantity` es derivado y no editable. Nunca puede ser negativa.

- Despacho: reduce stock origen y aumenta tránsito en la misma transacción.
- Recepción aceptada: reduce tránsito e incrementa stock destino.
- Recepción parcial: solo descuenta del tránsito la cantidad recibida.
- Diferencia abierta: permanece en tránsito hasta resolución; no ingresa al stock destino.
- Resolución confirmada: reduce tránsito y genera la consecuencia física/contable documentada.
- Cierre: exige tránsito cero y que todas las diferencias estén resueltas. No se permite cerrar con cantidades sin explicar.

Los gastos de transferencia/flete y sus asignaciones permanecen en `stock_transfer_charges` y `stock_transfer_charge_allocations`, ya inventariadas en la matriz. No se incorporan automáticamente al costo de mercadería: solo cuando una decisión explícita de capitalización lo autorice y se conserve el criterio de prorrateo.

## 8. Reservas y disponibilidad

Las entidades `stock_reservations`, `stock_reservation_items` y `stock_reservation_events` ya están incluidas en la matriz maestra. Su diccionario físico detallado se cerrará junto con pedidos y ventas; mientras tanto rigen estas invariantes:

- La reserva no es movimiento físico y no modifica `on_hand_quantity`.
- La reserva activa incrementa `reserved_quantity` y reduce disponibilidad derivada.
- La cantidad reservada se vincula a pedido, sucursal, producto y unidad base.
- La suma de reservas activas no puede superar la política de disponibilidad, validada con bloqueo de saldo.
- Renovación, consumo, liberación y expiración generan eventos idempotentes; los eventos históricos no se editan.
- Al convertir un pedido a venta/entrega, la reserva se consume y el movimiento de salida se genera una sola vez en la misma operación lógica. La cantidad no se descuenta dos veces.
- Cancelación/expiración libera reserva, no genera movimiento físico.
- Una reserva vencida no se libera por el mero paso del reloj del dispositivo: un proceso de servidor confirma la expiración con hora de servidor.
- Stock negativo y reserva son conceptos distintos. No se crea reserva negativa ni se usa una reserva para ocultar un faltante.

## 9. Integración con costos

El diccionario `DICCIONARIO_FISICO_CATALOGO_PRECIOS_COSTOS.md` define `product_branch_cost_state`, `product_cost_events`, capas de costo provisional por stock negativo y sus regularizaciones. Este documento establece sus contratos de integración:

1. Cada movimiento que afecte valuación debe tener un evento de costo asociado cuando corresponda. Los dos comparten tenant, sucursal, producto, origen, renglón e idempotencia/correlación.
2. No todo movimiento genera necesariamente un impacto de costo; el servicio de dominio define la excepción y la documenta. Una reserva no genera evento de costo.
3. Las recepciones de compra de productos tracks_stock=true generan movimiento positivo y evento `purchase_receipt`; productos tracks_stock=false conservan el detalle/costo snapshot sin ledgers de inventario/valuación. Ventas generan movimiento negativo y evento `sale_issue`; transferencia genera `transfer_out` en origen y `transfer_in` en destino; ajustes usan `adjustment`; compensaciones usan `reversal` o evento de ajuste específico según el dominio.
4. Una transferencia conserva el costo contable de origen. El evento destino usa ese snapshot; no recalcula el costo al promedio previo de destino.
5. Si una salida produce stock negativo bajo promedio ponderado, se conserva el último promedio válido y se crea la capa provisional vinculada al movimiento. Una recepción posterior regulariza las capas FIFO sin reescribir ventas ni movimientos.
6. Las devoluciones físicas de proveedor solo se admiten en v1 para productos tracks_stock=true; al estado dispatched generan movimiento negativo y evento de costo, y deben referenciar el documento original. Para tracks_stock=false no se crea salida ficticia; el tratamiento comercial/financiero se registra por su dominio separado.
7. Actualizar saldo físico, proyección de costo, eventos de costo y registros de regularización necesarios es una transacción indivisible. No se admite éxito parcial.
8. El orden de bloqueo debe ser determinista (por tenant, sucursal y producto) para evitar deadlocks entre operaciones de varios productos.

## 10. Stock negativo, mínimos y política de bloqueo

- Por defecto, el comercio permite stock negativo con advertencia.
- El comercio puede configurar el bloqueo de nuevas salidas cuando no exista disponibilidad suficiente.
- El stock mínimo configurado en `product_branch_settings` es una advertencia de reposición; no bloquea una venta por sí mismo.
- La política de stock insuficiente y su eventual excepción autorizada se valida en backend al confirmar la venta/entrega, no solo al preparar el carrito.
- Si la política permite negativo, el movimiento se confirma y el saldo físico puede quedar bajo cero; se registra advertencia y se aplica costeo provisional cuando corresponda.
- Si la política bloquea negativo, el backend serializa las salidas concurrentes y rechaza la operación completa si el saldo disponible resulta insuficiente. No crea venta confirmada, movimiento, cobro ni efectos parciales.
- Una autorización excepcional para operar bajo bloqueo requiere permiso específico, justificación, actor y auditoría; no cambia la política general.
- Los avisos de mínimo/stock insuficiente no sustituyen las reglas de autorización ni el control transaccional.

## 11. Concurrencia, secuencias e idempotencia

- Todas las mutaciones de saldo se ejecutan en el servidor dentro de transacciones.
- Bloquear las filas de `inventory_balances` afectadas en orden determinista antes de calcular `quantity_before`, `quantity_after` y secuencia.
- Si la fila no existe, crearla con inserción protegida por PK/UNIQUE y reintentar la transacción ante conflicto.
- Una clave de idempotencia identifica un comando/efecto estable. Reintentar devuelve el resultado previo, no genera otro movimiento.
- Las secuencias son por producto/sucursal, estrictamente crecientes y asignadas bajo bloqueo. No usar timestamps como orden único.
- Un documento con múltiples productos confirma todos sus efectos en una transacción; ante una falla, se revierte todo.
- Para transferencias se bloquean de forma determinista los saldos origen de todos los productos; para recepciones, los saldos destino. La cabecera y renglones también se bloquean durante acumulación de parciales.
- Las cantidades recibidas, despachadas, reservadas y resueltas se calculan desde detalles confirmados/proyecciones reconciliables; no confiar en totales suministrados por cliente.
- Las restricciones UNIQUE y CHECK complementan, pero no reemplazan, las validaciones transaccionales.
- Un conflicto de concurrencia debe producir reintento seguro o respuesta explícita de revisión; nunca aceptar cantidades duplicadas ni descartar silenciosamente la operación.

## 12. Offline y sincronización

En la primera versión Android offline:
- Se permite consultar productos, clientes, precios y stock sincronizados, mostrando fecha/hora de última sincronización y advertencia de antigüedad.
- Se permite registrar ventas y cobros offline dentro de las reglas ya definidas. El movimiento de inventario definitivo se confirma en servidor al sincronizar, sujeto a autorización y política vigente. El dispositivo conserva snapshot de stock observado y política/versiones usadas.
- No se permite crear/confirmar offline compras, recepciones, transferencias, ajustes, inventarios físicos ni canjes del Club.
- Una venta offline con bloqueo de stock se revalida server-side al sincronizar. Si el stock vigente no alcanza, queda en conflicto/revisión y no se confirma parcialmente ni se generan efectos financieros/inventario.
- Si se permite stock negativo, la venta puede procesarse conforme a esa regla, manteniendo snapshot offline y auditoría.
- El orden de sincronización respeta dependencias de la cola y claves idempotentes; no se confía en la hora local para resolver autorización ni vencimientos.
- La cola conserva operaciones pendientes y evidencia mínima si se revoca usuario/dispositivo o se suspende suscripción; el servidor decide su aceptación/rechazo conforme a reglas temporales ya acordadas.
- Las consultas offline no alteran stock. Una lectura desactualizada nunca se presenta como saldo confirmado en tiempo real.

## 13. Auditoría, RLS y privilegios

- Entidades B solo son visibles para membresías activas con permiso y alcance a la sucursal. Una transferencia exige autorización tanto sobre origen como sobre destino según la acción.
- Entidades H/B se leen con permiso de consulta de movimientos/inventario y alcance de la sucursal; escrituras solo mediante servicio de dominio autorizado.
- RLS habilitado y forzado en todas las tablas tenant-scoped; `USING` y `WITH CHECK`; FK compuestas impiden cruces entre tenant.
- El backend valida branch_id y alcance de membresía. No confiar en que RLS tenant por sí sola limite sucursales.
- Runtime no puede actualizar/eliminar movimientos, recepciones, despachos, diferencias confirmadas ni eventos de conteo conciliado.
- Las tablas operativas mutables admiten cambios solo en estados previos a confirmación y con permisos específicos.
- Toda creación, aprobación, despacho, recepción, ajuste, conteo, conciliación, diferencia y reversión registra actor, fecha de servidor, motivo, correlación, dispositivo cuando aplique y resultado.
- Las consultas/exportaciones sensibles de historial de inventario se auditan conforme a la política común.
- No registrar secretos ni payloads innecesarios en eventos.

## 14. Índices y restricciones de rendimiento

Índices mínimos a materializar en el DDL:
- `inventory_balances(business_id,branch_id,product_id)` como PK/índice de acceso.
- `inventory_movements(business_id,branch_id,product_id,movement_sequence)` para historial ordenado.
- Índices UNIQUE parciales por cada FK tipada de origen en `inventory_movements`, además de tenant/sucursal/producto/secuencia.
La FK tipada a `purchase_receipt_items` o `purchase_return_items` no puede declarar por sí sola coincidencia de sucursal/producto con las columnas actuales de esos detalles. Antes del DDL se debe elegir FK a la fuente más constraint trigger diferible que resuelva sucursal/producto desde su cabecera, o incorporar redundancia controlada y claves candidatas exactas. No describir como FK compuesta completa una relación que solo valida tenant/id.
- La matriz inicial de índices por tabla hija y FK está en `MATRIZ_INDICES_SOPORTE_FK_COMPRAS_INVENTARIO_COSTOS_FONDOS_2026-12-18.md`. Sigue pendiente cotejar cada tupla completa y cerrar el manifiesto físico con EXPLAIN antes del DDL.
- `inventory_movements(business_id,recorded_at)` y por sucursal/fecha para informes.
- `inventory_adjustments(business_id,branch_id,status,created_at)`.
- `stock_counts(business_id,branch_id,status,created_at)` y detalles por sesión/producto.
- Transferencias por tenant/estado/fecha, origen/fecha y destino/fecha.
- Despachos/recepciones por transferencia y secuencia.
- Diferencias abiertas por tenant/transferencia/estado.
- Reservas activas por tenant/sucursal/producto/estado/vencimiento.
- Índices parciales para estados abiertos/activos cuando reduzcan el conjunto consultado.
- Índices y FK deben respetar el orden de columnas tenant-safe usado en las restricciones únicas referenciadas.

## 15. Pruebas de aceptación obligatorias

1. Un movimiento de comercio A no puede referenciar producto, sucursal, usuario o documento de comercio B.
2. Una membresía sin alcance a sucursal no puede consultar ni modificar su inventario.
3. Un saldo reconstruido desde movimientos coincide con `inventory_balances`.
4. La disponibilidad equivale a stock físico menos reservas activas; las reservas no cambian stock físico.
5. Dos ventas concurrentes con bloqueo de stock no pueden consumir más disponibilidad que la permitida.
6. Dos reintentos con la misma idempotency key generan un solo movimiento y un solo efecto de costo.
7. Un movimiento confirmado no puede modificarse ni eliminarse con runtime ni administrador comercial.
8. Un ajuste exige motivo, permiso y aprobación cuando corresponda; confirmarlo genera un solo movimiento.
9. Un conteo presentado no cambia stock; conciliarlo aplica solo diferencias aceptadas, atómicamente.
10. Productos no incluidos en conteo parcial no se consideran cantidad cero.
11. Movimientos concurrentes durante conteo congelado son rechazados/encolados según política; sin congelamiento, la conciliación respeta el corte consistente.
12. El despacho reduce origen y crea tránsito; no incrementa destino.
13. Recepciones parciales incrementan destino solo por cantidad aceptada y reducen tránsito por igual cantidad.
14. Una recepción duplicada no vuelve a incrementar stock.
15. El tránsito nunca se muestra como disponible en origen ni destino.
16. La suma recibida más diferencia resuelta nunca supera lo despachado; cierre exige tránsito cero.
17. Una diferencia abierta no se descuenta de tránsito hasta su resolución confirmada.
18. El costo transferido conserva snapshot de origen, aun si destino tiene promedio distinto.
19. Una salida a stock negativo conserva el último promedio válido y genera capa provisional; recepción regulariza sin reescribir la salida.
20. Stock mínimo genera advertencia y no bloqueo; la política explícita de stock insuficiente sí puede bloquear.
21. Una operación offline no autorizada (compra, ajuste, transferencia, recepción o conteo) no puede confirmarse por sincronización.
22. La revocación de membresía/dispositivo y la suspensión de suscripción se revalidan en servidor; las colas locales no se descartan.
23. Una reversión crea efecto compensatorio vinculado y conserva ambos movimientos.
24. Informes por sucursal y consolidados respetan alcance y no duplican tránsito como stock.

## 16. Pendientes antes del DDL definitivo

- Cerrar el diccionario físico completo de reservas junto con pedidos/ventas y sus transiciones de consumo/liberación.
- Cerrar en compras y ventas los contratos de recepción, entrega, devoluciones y sus FK concretas a movimientos.
- Definir umbrales y reglas de aprobación separada para ajustes y diferencias de conteo; el permiso específico y la auditoría son obligatorios.
- Definir catálogo final de motivos de ajuste, condiciones de recepción y tipos de diferencia.
- Definir política de congelamiento de movimientos durante inventarios físicos y tratamiento operativo de sucursales grandes.
- Definir granularidad de numeración de transferencias, ajustes y conteos (se propone por sucursal para ajustes/conteos y por comercio para transferencias).
- Definir retención/particionado del libro de movimientos y estrategia de reconstrucción para grandes volúmenes.
- Convertir las reglas en DDL, triggers/servicios transaccionales, predicados RLS y pruebas automatizadas.
- Verificar que todos los adaptadores de dominio enlacen movimiento y evento de costo en la misma transacción.

**Estado real:** diseño físico preliminar. No existen tablas, movimientos, ajustes, conteos, transferencias, saldos ni políticas RLS implementados en NaturalGestion.


**Contrato físico de ventas y devoluciones:** [DICCIONARIO_FISICO_VENTAS_CLIENTES_COBROS.md](DICCIONARIO_FISICO_VENTAS_CLIENTES_COBROS.md) define los documentos/renglones de venta, las devoluciones y el evento de recepción física. Este diccionario de inventario conserva la autoridad del ledger de stock y sus saldos; la venta o devolución no escribe saldos por fuera del contrato de movimientos.


## Contrato complementario de reservas vinculadas a pedidos

El detalle físico de las entidades stock_reservations, stock_reservation_items y stock_reservation_events se desarrolla en [DICCIONARIO_FISICO_PEDIDOS_RESERVAS_CATALOGO_ENTREGAS_PRODUCCION.md](DICCIONARIO_FISICO_PEDIDOS_RESERVAS_CATALOGO_ENTREGAS_PRODUCCION.md). Para evitar contradicciones entre diccionarios, prevalecen estas precisiones:

- La reserva de pedido se vincula mediante FK tipada a web_orders; cada detalle se vincula al web_order_item_id concreto, además de producto/sucursal. No usar referencia polimórfica libre.
- La unicidad del detalle es (business_id,stock_reservation_id,web_order_item_id), no (reservation_id,product_id): un pedido puede contener dos líneas del mismo producto.
- El saldo reservado de inventory_balances es una proyección reconciliable; se actualiza en la misma transacción que el evento de reserva. Disponible = stock físico menos reservas activas.
- Reservar, renovar, liberar o expirar no genera movimiento físico ni evento de costo. Consumir reserva con venta se coordina atómicamente con salida de inventario.
- Si en el futuro se habilita reserva por otro origen (por ejemplo venta), deberá agregarse una FK tipada separada y CHECK XOR; no se habilita source_type/source_id polimórfico.


## 13. Disparadores de aprobación y vínculo de dominio

Los ajustes, conciliaciones de conteo, transferencias, cambios sensibles de costo y producción se rigen por [MATRIZ_DISPARADORES_APROBACIONES_POR_OPERACION.md](MATRIZ_DISPARADORES_APROBACIONES_POR_OPERACION.md). Se evalúan cantidad absoluta en unidad base e impacto económico con costo snapshot; si la regla define ambos umbrales, alcanzar cualquiera activa aprobación. Los conteos mantienen observaciones y recuentos originales; la aprobación no convierte una diferencia temporalmente inconsistente en un ajuste válido.

La aprobación se vincula a `inventory_adjustments`, conciliación de `stock_counts`, `stock_transfers` o evento de costo tipado. Debe conservar versión/regla, hash de productos/cantidades/sucursales/costos, solicitante, aprobador, vigencia y consumo. No se usa un UUID polimórfico como única relación.


## 14. Cotejo de campos de aprobación

`inventory_adjustments` incorpora `approved_at` y los cinco campos comunes de evidencia de política/hash/vencimiento/consumo. `stock_transfers` conserva solicitante, aprobador, fecha de aprobación y despachador, y agrega los cinco campos comunes. La aprobación de conciliación de conteo se ancla al `inventory_adjustments` generado, no se duplica en `stock_counts`. Ver [COTEJO_FISICO_CAMPOS_APROBACION_POR_DOMINIO.md](COTEJO_FISICO_CAMPOS_APROBACION_POR_DOMINIO.md).


### 4.3 Integración con cancelación integral de venta

La cancelación confirmada no usa el tipo genérico `reversal` sin anclaje. Cada `sale_reversal_items` que tenga `tracks_stock_snapshot=true` origina exactamente un `inventory_movements` con `movement_type='sale_reversal'`, FK fuente `sale_reversal_item_id` y `reversal_of_movement_id` al movimiento `sale_issue` de la venta original. El movimiento positivo solo se admite con evidencia autoritativa de custodia/recepción física apta para stock. Cantidad, producto, unidad, sucursal y snapshot de origen deben coincidir. Índice UNIQUE parcial por detalle y FK compuesta al original impiden doble restitución o cruce tenant/sucursal/producto. Los renglones no inventariables forman parte del expediente económico pero no generan movimiento.


### 4.4 Claves candidatas para FK de compensación de venta

Además de `(business_id,id)`, `inventory_movements` debe declarar UNIQUE `(business_id,branch_id,product_id,id)` para soportar la FK autorreferente y las referencias de reversión con tenant/sucursal/producto. `sale_reversal_items` declara UNIQUE `(business_id,branch_id,id,product_id)`. La FK del movimiento compensatorio `(business_id,branch_id,sale_reversal_item_id,product_id)` referencia ese detalle; `reversal_of_movement_id` referencia `(business_id,branch_id,product_id,id)` del movimiento `sale_issue` original. El servicio valida que el movimiento original pertenezca al `original_sale_item_id` guardado en el detalle y que la cantidad acumulada compensada no supere su salida. UNIQUE parcial por `sale_reversal_item_id` impide una segunda restitución.



## 17. Integración tipada de recepciones y devoluciones de proveedor — 18/12/2026

La decisión vigente está detallada en [CIERRE_CADENA_RECEPCIONES_DEVOLUCIONES_INVENTARIO_COSTOS_2026-12-18.md](CIERRE_CADENA_RECEPCIONES_DEVOLUCIONES_INVENTARIO_COSTOS_2026-12-18.md) y prevalece sobre la nota de §14 que dejaba abierta la elección de mecanismo.

- purchase_receipt_item_id y purchase_return_item_id siguen siendo las FK fuente tipadas de inventory_movements; no se agrega movement_id al documento fuente ni referencia polimórfica.
- Se requieren claves candidatas UNIQUE (business_id,id) en ambos detalles fuente para FK tenant-safe directas, sin retirar sus claves de pertenencia a cabecera.
- Un constraint trigger diferible resuelve sucursal desde purchase_receipts/purchase_returns y compara tenant, sucursal, producto, unidad base, signo y magnitud con el detalle. La magnitud de la devolución se compara con quantity_returned_base; la recepción con quantity_accepted_base.
- La cantidad se valida por trigger, no se incorpora a una UNIQUE artificial ni se intenta expresar con FK sobre una cantidad firmada.
- Un detalle de recepción aceptado o devolución despachada requiere exactamente un movimiento y su evento de costo correlacionado al COMMIT. Los índices parciales impiden duplicar cada fuente.
- Se conserva la atomicidad con saldos y proyecciones. Los movimientos siguen append-only; toda corrección es compensatoria.

Este contrato no constituye DDL ni implementación. Las pruebas PostgreSQL, el manifiesto definitivo de índices y RLS siguen pendientes.



## 18. Tuplas fuente e índices parciales exactos — 18/12/2026

Consultar [MANIFIESTO_FK_INDICES_CADENA_RECEPCIONES_DEVOLUCIONES_INVENTARIO_COSTOS_2026-12-18.md](MANIFIESTO_FK_INDICES_CADENA_RECEPCIONES_DEVOLUCIONES_INVENTARIO_COSTOS_2026-12-18.md). Las FK son:

- (business_id,purchase_receipt_item_id) → purchase_receipt_items(business_id,id), NULLABLE y obligatoria para movement_type purchase_receipt.
- (business_id,purchase_return_item_id) → purchase_return_items(business_id,id), NULLABLE y obligatoria para movement_type supplier_return_dispatch.

Índices hijos UNIQUE parciales: (business_id,purchase_receipt_item_id) WHERE purchase_receipt_item_id IS NOT NULL; y (business_id,purchase_return_item_id) WHERE purchase_return_item_id IS NOT NULL. Ambos evitan doble movimiento por detalle y cubren la tupla FK en su orden exacto.

El movimiento conserva base_unit_id. El trigger contrasta esa unidad con la del detalle fuente y products.base_unit_id, además de sucursal de cabecera, producto, signo y cantidad. No se agrega referencia inversa desde el detalle.

## 19. Cierre de elegibilidad y claves de proyección para recepciones/devoluciones — 18/12/2026

Para esta cadena, solo products.tracks_stock=true participa en movimientos de inventario. Una recepción positiva de producto no inventariable conserva el detalle y costo snapshot, pero no crea movimiento, evento de costo ni fila/actualización de inventory_balances o product_branch_cost_state. En v1 tampoco se despacha devolución física de productos tracks_stock=false. Cambiar tracks_stock o base_unit_id con historia queda bloqueado salvo migración explícita.

Las claves exactas de lock son las PK de ambas proyecciones: inventory_balances (business_id,branch_id,product_id) y product_branch_cost_state (business_id,branch_id,product_id). Se bloquean en ese orden y con las claves ordenadas; la fila products se bloquea antes para congelar unidad y tracks_stock. Si una proyección aún no tiene fila, se inicializa idempotentemente y se relee/bloquea en una sentencia posterior. El diseño detallado y las pruebas T26–T32 constan en DISENO_CONSTRAINT_TRIGGER_DIFERIBLE_CADENA_RECEPCIONES_DEVOLUCIONES_INVENTARIO_COSTOS_2026-12-18.md.


## 20. Tuplas exactas para ventas, devoluciones de clientes y producción — 18/12/2026

Esta sección concreta las fuentes que estaban descritas solo como referencias tipadas. Prevalece sobre la nota general de §4.2 en lo referido a estas fuentes.

### 20.1 Renglón de venta

La fuente `sale_items` declara UNIQUE `(business_id,branch_id,product_id,id)` en el diccionario de ventas. FK de movimiento: `(business_id,branch_id,product_id,sale_item_id)` → `sale_items(business_id,branch_id,product_id,id)`. Índice hijo UNIQUE parcial con la misma tupla, predicado `sale_item_id IS NOT NULL`. El CHECK de tipo exige `sale_item_id` para `sale_issue`; el efecto es negativo y corresponde a la cantidad base vendida. No se permite un segundo movimiento de salida para el mismo renglón.

### 20.2 Recepción física de devolución de cliente

`sale_return_receipts` declara UNIQUE `(business_id,id)`; FK de movimiento `(business_id,sale_return_receipt_id)` → `sale_return_receipts(business_id,id)`. Índice hijo UNIQUE parcial `(business_id,sale_return_receipt_id) WHERE sale_return_receipt_id IS NOT NULL`.

Como la recepción no contiene producto ni unidad, un constraint trigger diferible resuelve `sale_return_receipt_id` → `sale_return_item_id` → `original_sale_item_id` → `sale_items.product_id`, y valida sucursal receptora, `accepted_into_stock`, condición apta, cantidad positiva igual a `quantity_received_base`, producto vigente y unidad base. Solo una recepción aceptada origina un `customer_return_receipt` positivo. El evento de costo debe usar la misma recepción; no hay FK inversa.

### 20.3 Producción

Las fuentes `production_consumptions` y `production_outputs` declaran UNIQUE `(business_id,branch_id,product_id,id)`. Las FK son:

- `(business_id,branch_id,product_id,production_consumption_id)` → `production_consumptions(business_id,branch_id,product_id,id)`.
- `(business_id,branch_id,product_id,production_output_id)` → `production_outputs(business_id,branch_id,product_id,id)`.

Cada fuente tiene índice hijo UNIQUE parcial con su tupla exacta y predicado de columna fuente no NULL. Consumo exige signo negativo; salida exige signo positivo solo por cantidad usable. Un trigger/servicio diferible coteja orden, sucursal, ingrediente/producto, unidad base y cantidad; movimiento y evento de costo comparten fuente. No se crea FK inversa en los detalles.

### 20.4 Acciones referenciales

Las FK a `sale_items`, `sale_return_receipts`, `production_consumptions` y `production_outputs` usan `ON DELETE RESTRICT ON UPDATE RESTRICT`. Los detalles y documentos confirmados son históricos; las correcciones se representan con compensaciones tipadas.


## 21. Matriz exhaustiva CHECK/XOR de `inventory_movements` — 18/12/2026

Esta sección reemplaza cualquier formulación abreviada anterior de §4.2. El conjunto de fuentes tipadas de la tabla queda cerrado: `purchase_receipt_item_id`, `sale_item_id`, `sale_reversal_item_id`, `sale_return_receipt_id`, `purchase_return_item_id`, `inventory_adjustment_item_id`, `stock_transfer_dispatch_item_id`, `stock_transfer_receipt_item_id`, `production_consumption_id`, `production_output_id` y `reversal_of_movement_id`. No hay fuente genérica ni movimiento manual sin entidad tipada.

### 21.1 Tabla de verdad por `movement_type`

En la tabla, “NULL” significa que todas las demás columnas de fuente enumeradas arriba deben ser NULL. La columna indicada es la única fuente, salvo `sale_reversal`, que exige exactamente el par indicado.

| `movement_type` | Fuente(s) obligatoria(s) | Signo |
|---|---|---|
| `purchase_receipt` | `purchase_receipt_item_id` | positivo |
| `sale_issue` | `sale_item_id` | negativo |
| `customer_return_receipt` | `sale_return_receipt_id` | positivo |
| `supplier_return_dispatch` | `purchase_return_item_id` | negativo |
| `adjustment` | `inventory_adjustment_item_id` | positivo o negativo, nunca cero |
| `transfer_out` | `stock_transfer_dispatch_item_id` | negativo |
| `transfer_in` | `stock_transfer_receipt_item_id` | positivo |
| `production_consumption` | `production_consumption_id` | negativo |
| `production_output` | `production_output_id` | positivo |
| `reversal` | `reversal_of_movement_id` | signo opuesto al movimiento original |
| `sale_reversal` | `sale_reversal_item_id` y `reversal_of_movement_id` | positivo |

El dominio de `movement_type` es exactamente ese conjunto. Cualquier valor no listado se rechaza. Para cada tipo se exige la fuente indicada y se exige NULL en todas las fuentes restantes; por tanto, no basta con comprobar que la fuente requerida no sea NULL: se prohíben fuentes incompatibles simultáneas.

### 21.2 Expresión lógica del CHECK

El CHECK de exclusividad se implementa como disyunción de ramas exhaustivas, una por tipo, con igualdad de nulidad de todas las columnas fuente. La rama `sale_reversal` exige las dos columnas y las otras nueve NULL; la rama `reversal` exige solo `reversal_of_movement_id`. No se acepta `sale_reversal_item_id` dentro de `reversal`.

El CHECK de signo exige `quantity_delta_base > 0` para recepción de compra, devolución de cliente, transferencia de entrada, salida de producción, reversión de venta y `sale_reversal`; exige `quantity_delta_base < 0` para venta, devolución a proveedor, despacho de transferencia y consumo de producción; para `adjustment` exige `quantity_delta_base <> 0`; para `reversal` el trigger diferible compara signo y magnitud acumulada contra el movimiento original. Todo tipo exige `quantity_delta_base <> 0`.

La igualdad `quantity_after = quantity_before + quantity_delta_base` se comprueba exactamente en NUMERIC(24,9), junto con la secuencia y saldo bloqueado de la sucursal/producto.

### 21.3 Cardinalidad, correlación y restricciones que complementan el CHECK

- Cada fuente tipada física produce como máximo un movimiento de su tipo: índice UNIQUE parcial por la tupla FK exacta y predicado de fuente no NULL. Para las fuentes con FK compuesta, el índice hijo conserva exactamente el orden de la FK.
- `sale_reversal` tiene UNIQUE parcial por `sale_reversal_item_id`; su `reversal_of_movement_id` debe apuntar a `sale_issue` de la venta/renglón original. La suma de compensaciones no puede superar la cantidad originalmente salida.
- `reversal` genérico solo compensa un movimiento del mismo tenant/sucursal/producto, con tipo distinto de `sale_issue` cuando exista el flujo específico `sale_reversal`; el servicio/trigger impide doble compensación y limita la suma compensada al efecto original. No se impone UNIQUE simple sobre `reversal_of_movement_id` porque el dominio admite compensaciones parciales.
- Recepción/devolución de compra, devolución de cliente y fuentes de producción completan la coincidencia de sucursal/producto/unidad/cantidad por FK compuesta o trigger diferible según sus diccionarios maestros.
- Un movimiento de producto `tracks_stock=false` está prohibido. El trigger valida elegibilidad al confirmar.
- FK a fuente y movimiento original: `ON DELETE RESTRICT ON UPDATE RESTRICT`.

El catálogo de tipos y el XOR de fuentes quedan cerrados documentalmente. Las validaciones de compensación acumulada, elegibilidad, snapshots y correlación son reglas transaccionales/trigger, no pueden reducirse al CHECK de nulidad.

Esta definición no es DDL ejecutado. Los nombres de constraints, índices físicos efectivos, acciones de FK restantes, RLS/ACL y pruebas PostgreSQL siguen pendientes.

## 10. Auditoría cuantitativa complementaria — 18/12/2026

La revisión de invariantes de ajustes, transferencias y reversiones se consolida en [AUDITORIA_CUANTITATIVA_AJUSTES_TRANSFERENCIAS_REVERSOS_2026-12-18.md](AUDITORIA_CUANTITATIVA_AJUSTES_TRANSFERENCIAS_REVERSOS_2026-12-18.md).

Se explicita como relación de control por renglón de transferencia: cantidad despachada = cantidad aceptada recibida + diferencias resueltas + cantidad en tránsito. La recepción parcial solo incrementa el stock de destino por la cantidad aceptada; las diferencias abiertas permanecen en tránsito y el tránsito no integra disponibilidad de sucursal. En ajustes, la diferencia se calcula contra el saldo revalidado bajo lock, no contra el snapshot inicial de preparación. Las compensaciones físicas se registran como nuevos movimientos opuestos vinculados al original.

Estas precisiones son invariantes documentales de cantidad. No cierran la valuación monetaria de ajustes/diferencias, la regularización de capas negativas mediante transferencias ni el redondeo de reversos parciales. No son DDL ni implementación.


## 22. Auditoría de conciliación integral de ledgers — 19/12/2026

La auditoría [AUDITORIA_CONCILIACION_INTEGRAL_LEDGERS_INVENTARIO_COSTOS_2026-12-19.md](AUDITORIA_CONCILIACION_INTEGRAL_LEDGERS_INVENTARIO_COSTOS_2026-12-19.md) establece la cadena de reconstrucción fuente → movimiento → evento de costo → proyección.

- El saldo físico se reconstruye por comercio/sucursal/producto, ordenado por movement_sequence; cada quantity_after debe ser quantity_before + quantity_delta_base y encadenar con el movimiento anterior.
- inventory_balances.on_hand_quantity debe coincidir con el saldo final al mismo corte; movement_sequence y last_movement_id deben señalar el último movimiento aplicado.
- No está identificado un evento tipado de apertura/baseline para anclar saldos iniciales. Se debe aprobar antes de certificar reconstrucción histórica desde cero.
- reserved_quantity se concilia con el ledger de reservas activas, separado del stock físico; el contrato completo de reservas todavía requiere cotejo.
- Las secuencias son crecientes/no reutilizables, no necesariamente contiguas; sus saltos no prueban pérdida de datos por sí solos.

No se genera DDL ni se declara implementado el proceso de conciliación. M06 permanece bloqueado.
## 16. Addendum de auditoría — apertura y saldo inicial (19/12/2026)

La auditoría específica de apertura recomienda reutilizar el flujo tipado existente `inventory_adjustments` / `inventory_adjustment_items`, sujeto a una extensión explícita de subtipo/motivo `opening_balance`. No se habilita una fuente polimórfica ni un saldo escrito directamente en `inventory_balances`.

Contrato que debe incorporarse antes del DDL:

- Una apertura confirmada genera exactamente un `inventory_movements` con fuente tipada `inventory_adjustment_item_id`; el documento conserva el subtipo inequívoco de apertura.
- Para la primera ancla de una cadena nueva: `quantity_before = 0`, `quantity_delta_base = quantity_after = opening_quantity_base`, en unidad base y NUMERIC(24,9). Una apertura de cantidad cero inicializa la proyección sin movimiento.
- Unicidad de apertura por comercio/sucursal/producto y versión de baseline. La segunda apertura se rechaza; correcciones posteriores son ajustes o compensaciones auditadas.
- Registrar corte, origen/evidencia, actor, autorización, idempotency key, unidad base y cantidad. Documento, movimiento y proyección se confirman en una sola transacción.
- En migración, el baseline debe representar un corte inequívoco. No se importa historia anterior y se suma de nuevo si ya está incluida en el saldo de apertura. Si se importa ledger histórico completo, no duplicar el baseline.
- La apertura ordinaria negativa queda prohibida; una excepción de legado requiere expediente y aprobación de migración separados. Productos `tracks_stock=false` no generan apertura ni movimiento.
- Una apertura no define por sí sola el costo inicial; la valuación monetaria continúa bajo las decisiones pendientes del diccionario de costos.

La recomendación es documental y condicionada: falta resolver el subtipo físico, la unicidad parcial, la convivencia con secuencias ya existentes y el procedimiento de importación histórica. No es DDL aprobado.
## 23. Precisión del contrato de apertura — 19/12/2026

El cotejo de §5 confirma que el esquema conceptual de `inventory_adjustments` no tiene `adjustment_type`; sí tiene `reason_code` obligatorio y tipado/controlado. Por ello, la recomendación se precisa: apertura mediante `reason_code='opening_balance'` reservado, manteniendo `movement_type='adjustment'` y la FK tipada `inventory_adjustment_item_id`. No se agrega una fuente ni un tipo físico nuevo al ledger.

Para cada apertura positiva:
- `system_quantity_snapshot=0` y `system_quantity_at_confirmation=0`;
- `counted_quantity=opening_quantity_base>0`;
- `quantity_delta_base=counted_quantity-system_quantity_at_confirmation`;
- movimiento con `quantity_before=0`, delta positivo y `quantity_after=opening_quantity_base`.

El servicio debe impedir que un ajuste ordinario use el código reservado, fijar el motivo al confirmar y garantizar una única apertura confirmada por comercio/sucursal/producto, independientemente de la clave idempotente. La apertura cero inicializa proyección sin movimiento; no se admite movimiento de delta cero. La apertura negativa ordinaria se rechaza.

El baseline de migración debe fijar corte inequívoco y evitar importar dos veces cantidades ya incluidas. La secuencia es creciente/no reutilizable, no necesariamente contigua. La apertura no establece costo monetario inicial por inferencia.

**Pendiente de aprobación pre-DDL:** clave única física/índice parcial, tratamiento de productos con historia operativa anterior sin apertura, manifiesto/hash de migración y pruebas concurrentes. Esta precisión no constituye DDL ejecutado.
