# Diccionario físico — compras, proveedores y recepciones

**Estado:** especificación física preliminar; no es DDL ejecutable ni implementación.
**Dependencias:** `MODELO_DE_DATOS.md`, `MATRIZ_ENTIDADES_POSTGRESQL.md`, `INVENTARIO_FISICO_Y_PERFILES_RLS.md`, `DICCIONARIO_FISICO_INVENTARIO_MOVIMIENTOS.md`, `DICCIONARIO_FISICO_CATALOGO_PRECIOS_COSTOS.md`, diccionarios de identidad/tenant y seguridad.
**Alcance:** proveedores, documentos de compra, renglones, recepciones parciales, diferencias, devoluciones físicas a proveedor, obligaciones, pagos mixtos, aplicaciones, anticipos/créditos de proveedor y costos de adquisición.
**Fuera de alcance:** implementación fiscal/ARCA, emisión de comprobantes fiscales, conciliación bancaria automática, compras offline, pagos offline y definición completa del dominio de gastos/caja.

## 1. Principios y separación de procesos

1. La compra, la recepción física y el pago son procesos relacionados, pero independientes.
2. Confirmar un documento de compra no incrementa stock. El stock aumenta exclusivamente por recepciones físicas confirmadas y cantidades aceptadas.
3. La obligación con el proveedor nace de un documento de compra confirmado que tenga efecto financiero. Un pedido u otro documento sin efecto financiero no crea deuda por sí solo.
4. Una compra puede recibirse en varias entregas parciales, pagarse en varios pagos y cancelarse en distintos momentos. Los saldos de recepción y financieros se calculan de forma independiente.
5. La cuenta corriente del proveedor es única por comercio y proveedor, compartida por todas las sucursales. Cada obligación conserva la sucursal de origen; cada pago conserva la sucursal pagadora.
6. Los pagos admiten varios medios en una misma operación. La suma de sus componentes debe coincidir con el total del pago.
7. Un pago puede aplicarse a una o más obligaciones del mismo proveedor. Si el pago supera lo aplicado a deuda, el remanente se registra como crédito del comercio frente al proveedor, utilizable en futuras compras o liquidaciones conforme al acuerdo registrado.
8. Las recepciones, movimientos de inventario, eventos de costo y regularizaciones que correspondan se confirman en una única transacción lógica.
9. La devolución física al proveedor y su efecto financiero son independientes: despachar mercadería no equivale automáticamente a recibir una nota de crédito ni un reintegro.
10. Los documentos y eventos confirmados son inmutables. Los errores se corrigen mediante reversiones y movimientos compensatorios vinculados.
11. No se inventan impuestos, tipos de comprobantes fiscales ni reglas tributarias. Los documentos de compra son registros internos del comercio; la aplicación no emite comprobantes fiscales en v1.
12. El servidor es autoridad para autorizaciones, secuencias, importes derivados, idempotencia, concurrencia y fecha/hora de confirmación.

## 2. Convenciones

- UUID como identificador; `TIMESTAMPTZ` UTC para instantes; claves y secuencias controladas por servidor.
- Cantidades en unidad base del producto: `NUMERIC(24,9)`. El documento conserva además unidad/presentación de origen y factor de conversión snapshot.
- Costos y precios unitarios: `NUMERIC(20,6)`; importes: `NUMERIC(24,6)` o precisión equivalente acordada con el diccionario monetario.
- Todos los importes llevan moneda funcional del comercio; v1 opera con una moneda funcional por comercio.
- Entidades T llevan `business_id`; entidades B llevan `business_id,branch_id`; entidades H conservan origen y referencias. Las FK entre entidades tenant-scoped son compuestas.
- El catálogo de estados, tipos de documento, motivos y resoluciones es controlado por backend y versionado; no se aceptan códigos arbitrarios del cliente.
- Las cantidades recibidas, pendientes, devueltas, deuda, crédito disponible y saldos financieros son derivables de documentos/eventos confirmados o proyecciones reconciliables; no son campos editables directamente.
- Las tablas H confirmadas son append-only. Las tablas B operativas permiten edición solo antes de confirmar.
- Las fechas de negocio declaradas se conservan separadas de las fechas de confirmación del servidor.

### 2.1 Claves candidatas y relaciones compuestas

Claves UNIQUE adicionales necesarias para las FK de cadena:
- `purchases`: `(business_id,branch_id,id)`, `(business_id,supplier_id,id)` y `(business_id,branch_id,supplier_id,id)`.
- `purchase_items`: `(business_id,purchase_id,id,product_id)`.
- `purchase_receipts`: `(business_id,purchase_id,id)` y `(business_id,branch_id,id)`. La primera respalda la pertenencia de los detalles a la compra; la segunda permite probar que una diferencia usa la misma sucursal receptora.
- `purchase_receipt_items`: `(business_id,receipt_id,id)` y `(business_id,purchase_id,id,purchase_item_id,product_id)`. La primera respalda la referencia directa desde diferencias.
- `purchase_receipt_discrepancies`: `(business_id,branch_id,id)`, para que los eventos validen comercio, sucursal y diferencia.
- `purchase_returns`: `(business_id,branch_id,id,purchase_id,supplier_id)`, `(business_id,purchase_id,id)` y `(business_id,supplier_id,id)`.
- `purchase_return_items`: `(business_id,return_id,id)` y `(business_id,return_id,id,purchase_receipt_item_id,purchase_item_id,product_id)`. La primera permite demostrar que un detalle de devolución pertenece a la devolución referenciada por el ledger de crédito.
- `payables`: `(business_id,origin_branch_id,id,supplier_id,currency_code)`.
- `supplier_payments`: `(business_id,branch_id,id)`, `(business_id,branch_id,id,supplier_id,currency_code)`. La primera clave soporta la FK de los componentes; la segunda verifica proveedor y moneda.
- `supplier_payment_components`: `(business_id,branch_id,id)` y `(business_id,branch_id,supplier_payment_id,id)`. 
- `supplier_payment_reversals`: `(business_id,branch_id,id,supplier_id,currency_code)`, `(business_id,branch_id,id,original_supplier_payment_id,supplier_id,currency_code)` y `(business_id,id)`.
- `supplier_payment_reversal_components`: `(business_id,branch_id,id)` y `(business_id,supplier_payment_reversal_id,original_supplier_payment_component_id,id)`.
- `supplier_credit_ledger`: `(business_id,supplier_id,id,currency_code)`.
- `payable_applications`: `(business_id,supplier_id,id)`.

Las FK de compra/proveedor, devolución/compra/proveedor, payable/compra/proveedor y aplicación/fuente/obligación deben incluir las columnas de titular correspondientes; no basta con FK independientes a cada entidad.

## 3. Proveedor — `suppliers`

**Ámbito:** T. Agenda única por comercio, compartida por sucursales.

| Columna | Tipo | Nulo | Regla |
|---|---|---:|---|
| `id` | UUID | No | PK |
| `business_id` | UUID | No | Tenant |
| `name` | TEXT | No | Razón social/nombre visible |
| `name_normalized` | TEXT | No | Normalizado por servidor para búsqueda |
| `tax_identifier` | TEXT | Sí | Identificación tributaria informada; no implica validación fiscal |
| `tax_identifier_normalized` | TEXT | Sí | Normalización segura para unicidad |
| `contact_name` | TEXT | Sí | Contacto |
| `phone` | TEXT | Sí | Teléfono |
| `email` | TEXT | Sí | Correo |
| `address` | TEXT | Sí | Domicilio |
| `notes` | TEXT | Sí | Observaciones |
| `default_payment_terms_days` | INTEGER | Sí | Plazo sugerido, no vencimiento calculado por cliente |
| `active` | BOOLEAN | No | Default true |
| `created_at` | TIMESTAMPTZ | No | Servidor |
| `updated_at` | TIMESTAMPTZ | No | Servidor |
| `deleted_at` | TIMESTAMPTZ | Sí | Baja lógica |

Restricciones:
- PK `id`; UNIQUE `(business_id,id)`.
- Índice de búsqueda por `(business_id,name_normalized)`.
- Índice único parcial por `(business_id,tax_identifier_normalized)` cuando el identificador esté informado y la política del comercio exija unicidad.
- FK y relaciones siempre tenant-safe.
- La agenda es compartida entre sucursales; una sucursal no mantiene una copia independiente del mismo proveedor.
- La baja lógica no elimina compras, pagos, devoluciones ni estados de cuenta históricos.
- No se presupone que un proveedor esté habilitado solo para una sucursal. Si se agrega restricción operativa por sucursal, se modelará como relación explícita en un alcance posterior, no como texto libre.

## 4. Documento de compra — `purchases`

**Ámbito:** B. Documento de adquisición asociado a proveedor y sucursal de referencia.

| Columna | Tipo | Nulo | Regla |
|---|---|---:|---|
| `id` | UUID | No | PK |
| `business_id` | UUID | No | Tenant |
| `branch_id` | UUID | No | Sucursal a la que se asigna la compra |
| `supplier_id` | UUID | No | Proveedor |
| `purchase_number` | BIGINT | No | Número interno por sucursal |
| `document_kind` | TEXT | No | Código controlado de documento/origen |
| `supplier_document_type` | TEXT | Sí | Tipo informado del documento del proveedor |
| `supplier_document_number` | TEXT | Sí | Número informado; no se presume formato fiscal |
| `document_date` | DATE | No | Fecha del documento |
| `recorded_at` | TIMESTAMPTZ | No | Alta en sistema |
| `currency_code` | CHAR(3) | No | Moneda funcional del comercio |
| `exchange_rate_snapshot` | NUMERIC(20,8) | Sí | Solo si el registro externo se expresa en otra moneda; v1 no habilita multimoneda funcional |
| `financial_effect` | BOOLEAN | No | Si el documento confirmado genera obligación |
| `status` | TEXT | No | `draft`, `confirmed`, `cancelled` |
| `subtotal_amount` | NUMERIC(24,6) | No | Calculado por servidor |
| `discount_amount` | NUMERIC(24,6) | No | Descuentos documentados |
| `tax_amount` | NUMERIC(24,6) | No | Impuestos informativos/configurables, sin cálculo fiscal no definido |
| `other_charges_amount` | NUMERIC(24,6) | No | Otros cargos documentados |
| `total_amount` | NUMERIC(24,6) | No | Total calculado por servidor |
| `due_date` | DATE | Sí | Vencimiento de la obligación si corresponde |
| `notes` | TEXT | Sí | Observaciones |
| `created_by_membership_id` | UUID | No | Autor |
| `confirmed_by_membership_id` | UUID | Sí | Ejecutor/confirmador, no aprobador |
| `confirmed_at` | TIMESTAMPTZ | Sí | Hora de servidor |
| `cancelled_by_membership_id` | UUID | Sí | Actor de cancelación |
| `cancelled_at` | TIMESTAMPTZ | Sí | Hora de servidor |
| `cancellation_reason` | TEXT | Sí | Motivo |
| `idempotency_key` | TEXT | No | Idempotencia de confirmación |
| `correlation_id` | UUID | No | Correlación |

Restricciones:
- PK `id`; UNIQUE `(business_id,id)`; UNIQUE `(business_id,branch_id,purchase_number)`; UNIQUE `(business_id,idempotency_key)`.
- FK compuestas a sucursal, proveedor y membresías.
- Unicidad del documento externo por proveedor cuando tipo y número estén informados, mediante índice único parcial y normalización definida por backend; no se fuerza si el documento no trae numeración.
- CHECK de estados, importes no negativos y coherencia de timestamps.
- `financial_effect=false` significa que el documento no genera una obligación. No se puede convertir en documento financiero después de confirmar sin una operación autorizada y auditada.
- Al confirmar un documento con efecto financiero, se crea una obligación `payables` por su total y moneda, en la misma transacción. Un documento de pedido/remito sin efecto financiero no crea deuda.
- Confirmar la compra no genera movimiento de stock ni evento de costo. Solo una recepción confirmada puede hacerlo.
- Solo borradores pueden editarse. Confirmar y cancelar requieren permisos; una compra confirmada no se borra.
- La cancelación de una compra con recepciones o pagos/aplicaciones confirmados no es una baja simple: exige resolver primero los efectos físicos y financieros mediante operaciones compensatorias. No se permite cancelar si quedan efectos sin resolver.
- Los totales se calculan en servidor con las reglas comunes de precisión, descuentos e impuestos configurables; no se aceptan importes totales enviados como autoridad por el cliente.
- El documento conserva snapshots de moneda, términos y datos del proveedor necesarios para explicar la operación histórica.

## 5. Renglones de compra — `purchase_items`

**Ámbito:** B. Detalle editable hasta confirmar la compra.

| Columna | Tipo | Nulo | Regla |
|---|---|---:|---|
| `id` | UUID | No | PK |
| `business_id` | UUID | No | Tenant |
| `purchase_id` | UUID | No | Cabecera |
| `product_id` | UUID | No | Producto del catálogo |
| `presentation_id` | UUID | Sí | Presentación comercial comprada |
| `base_unit_id` | UUID | No | Unidad base del producto |
| `document_unit_label` | TEXT | No | Snapshot de unidad declarada |
| `quantity_ordered` | NUMERIC(24,9) | No | Cantidad en unidad de documento |
| `conversion_factor_snapshot` | NUMERIC(24,9) | No | Unidades base por unidad de documento |
| `quantity_ordered_base` | NUMERIC(24,9) | No | Cantidad base calculada por servidor |
| `unit_cost_document` | NUMERIC(20,6) | No | Costo unitario en unidad de documento |
| `unit_cost_base_snapshot` | NUMERIC(20,6) | No | Costo convertido a unidad base |
| `discount_amount` | NUMERIC(24,6) | No | Descuento asignado a renglón |
| `tax_code` | TEXT | Sí | Código tributario/configurable informado |
| `tax_amount` | NUMERIC(24,6) | No | Importe informado/calculado por regla configurada |
| `line_total` | NUMERIC(24,6) | No | Total calculado por servidor |
| `created_at` | TIMESTAMPTZ | No | Servidor |

Restricciones:
- PK `id`; UNIQUE `(business_id,id)`.
- FK compuestas a compra, producto, presentación y unidad.
- FK compuesta que garantiza que `presentation_id` pertenece al `product_id` de la misma línea. Si no hay presentación, se registra unidad base.
- CHECK cantidades y factor mayores que cero; importes no negativos.
- `quantity_ordered_base = quantity_ordered * conversion_factor_snapshot`, calculado y validado por servidor.
- El factor y costo base son snapshots. Cambios posteriores de presentación o unidad no alteran la compra.
- Las cantidades recibidas, aceptadas, rechazadas, devueltas y pendientes se derivan de recepciones, resoluciones y devoluciones confirmadas; no se duplican como campos editables en la línea.
- La cantidad pendiente de recepción es `quantity_ordered_base - quantity_received_base - quantity_closed_unreceived_base`. El cierre de saldo no recibido se registra mediante evento explícito de cierre de línea/compra; no se infiere por el paso del tiempo.
- Una recepción acumulada no puede superar la cantidad ordenada, salvo ampliación previa autorizada del renglón antes de recibir el excedente. No se aceptan sobrantes silenciosos.
- Una línea confirmada no se modifica; cambios de cantidad/costo requieren documento correctivo o nueva compra según estado y política.

## 6. Recepciones físicas — `purchase_receipts`

**Ámbito:** B/H. Cada compra admite múltiples recepciones parciales.

| Columna | Tipo | Nulo | Regla |
|---|---|---:|---|
| `id` | UUID | No | PK |
| `business_id` | UUID | No | Tenant |
| `branch_id` | UUID | No | Sucursal donde se recibe físicamente |
| `purchase_id` | UUID | No | Compra origen |
| `receipt_number` | BIGINT | No | Número por sucursal |
| `status` | TEXT | No | `draft`, `confirmed`, `cancelled` |
| `received_at` | TIMESTAMPTZ | No | Hora de recepción declarada/validada |
| `recorded_at` | TIMESTAMPTZ | No | Hora de servidor |
| `supplier_delivery_reference` | TEXT | Sí | Remito/referencia de entrega |
| `received_by_membership_id` | UUID | No | Responsable |
| `confirmed_by_membership_id` | UUID | Sí | Confirmador |
| `confirmed_at` | TIMESTAMPTZ | Sí | Servidor |
| `approved_by_membership_id` | UUID | Sí | Aprobador previo cuando la política lo exige |
| `approved_at` | TIMESTAMPTZ | Sí | Instante server-side de aprobación previa |
| `approval_policy_version_id` | UUID | Sí | Versión publicada de política aplicada |
| `approval_policy_rule_id` | UUID | Sí | Regla exacta de la versión |
| `approval_payload_hash` | CHAR(64) | Sí | SHA-256 hexadecimal minúsculo del payload canónico |
| `approval_expires_at` | TIMESTAMPTZ | Sí | Vencimiento server-side, si la regla lo define |
| `approval_consumed_at` | TIMESTAMPTZ | Sí | Consumo atómico con la confirmación |
| `notes` | TEXT | Sí | Observaciones |
| `idempotency_key` | TEXT | No | Idempotencia de confirmación |
| `correlation_id` | UUID | No | Correlación |

Restricciones:
- PK `id`; UNIQUE `(business_id,id)`; UNIQUE `(business_id,branch_id,id)`; UNIQUE `(business_id,branch_id,receipt_number)`; UNIQUE `(business_id,idempotency_key)`. La clave compuesta permite demostrar la misma sucursal receptora sin prohibir sucursales alternativas autorizadas respecto de la compra.
- FK tenant-safe a sucursal, compra y membresías.
- La sucursal receptora debe ser la asignada a la compra o una sucursal alternativa autorizada. Si cambia, se registra explícitamente y el backend valida el permiso de recepción en esa sucursal.
- La recepción puede contener uno o varios renglones de la compra; admite entregas parciales en documentos separados.
- Solo una recepción borrador puede editarse o cancelarse. Confirmada es inmutable.
- Confirmar requiere permiso de recepción y autorización de sucursal. La confirmación conserva todos los detalles y snapshots aceptados. Solo para productos con tracks_stock=true inserta movimientos de inventario y eventos de costo y actualiza sus proyecciones; para tracks_stock=false no genera esos ledgers ni proyecciones. Todo se confirma en una única transacción.
- Recepción confirmada no crea ni modifica la obligación financiera de la compra. La obligación proviene del documento de compra con efecto financiero.
- Una recepción no puede confirmarse si contiene renglones ajenos a la compra, productos no coincidentes, cantidades inválidas o excedentes no autorizados.

## 7. Detalle de recepción — `purchase_receipt_items`

**Ámbito:** B/H. Snapshot de lo efectivamente presentado y aceptado.

| Columna | Tipo | Nulo | Regla |
|---|---|---:|---|
| `id` | UUID | No | PK |
| `business_id` | UUID | No | Tenant |
| `receipt_id` | UUID | No | Recepción |
| `purchase_id` | UUID | No | Compra redundante para FK compuesta; coincide con recepción y renglón |
| `purchase_item_id` | UUID | No | Renglón de compra |
| `product_id` | UUID | No | Producto snapshot |
| `base_unit_id` | UUID | No | Unidad base |
| `document_unit_label` | TEXT | No | Unidad de recepción |
| `conversion_factor_snapshot` | NUMERIC(24,9) | No | Factor a unidad base |
| `quantity_presented` | NUMERIC(24,9) | No | Cantidad físicamente presentada |
| `quantity_accepted_base` | NUMERIC(24,9) | No | Cantidad aceptada para inventario |
| `quantity_rejected_base` | NUMERIC(24,9) | No | Cantidad rechazada/no aceptada |
| `unit_cost_base_snapshot` | NUMERIC(20,6) | No | Costo de adquisición por unidad base |
| `created_at` | TIMESTAMPTZ | No | Servidor |

Restricciones:
- FK `(business_id,purchase_id,receipt_id)` a `purchase_receipts(business_id,purchase_id,id)` y `(business_id,purchase_id,purchase_item_id,product_id)` a renglón de compra; requieren claves candidatas equivalentes en padres.
- FK tenant-safe a producto y unidad. `product_cost_events` referencia este detalle mediante `purchase_receipt_item_id`, y `inventory_movements` mediante su propia FK tipada; el detalle no guarda FK inversa a ninguno de los dos ledgers. La compra redundante hace declarativa la coincidencia recepción/renglón/producto.
- CHECK cantidades no negativas, factor mayor que cero y `quantity_accepted_base + quantity_rejected_base = quantity_presented * conversion_factor_snapshot` luego de conversión/precisión del servidor.
- La cantidad aceptada de productos tracks_stock=true genera movimiento positivo y evento de costo; lo rechazado no ingresa al stock disponible. Para tracks_stock=false se conserva el detalle aceptado y el costo snapshot, sin movimiento, evento ni proyección de inventario.
- La recepción puede aceptar parcialmente una entrega. Si la cantidad rechazada se acepta posteriormente, se registra un evento/recepción correctiva separado; no se modifica el detalle confirmado.
- El costo snapshot deriva del renglón/documento y de los cargos capitalizables aprobados. No se permite alterar el costo en el cliente.
- UNIQUE de origen para impedir que un renglón de recepción genere más de un movimiento aceptado por efecto. Una recepción con líneas múltiples puede tener un movimiento por línea.

## 8. Diferencias de recepción — `purchase_receipt_discrepancies`

**Ámbito:** H/B. Registro de faltantes, sobrantes, daños, rechazo y otras diferencias verificadas.

Campos:
- `id UUID PK`, `business_id UUID NOT NULL`, `branch_id UUID NOT NULL`.
- `receipt_id UUID NOT NULL`, `receipt_item_id UUID NOT NULL`. El renglón de compra y el producto se obtienen del detalle; no se duplican en la diferencia.
- `discrepancy_type TEXT NOT NULL`: código controlado (shortage, excess, damaged, rejected, quality_issue u otro aprobado).
- `quantity_base NUMERIC(24,9) NOT NULL`, `reason_code TEXT NOT NULL`, `description TEXT NULL`.
- `detected_by_membership_id UUID NOT NULL`, `detected_at TIMESTAMPTZ NOT NULL`.
- `initial_status TEXT NOT NULL`: estado inicial `open`; el estado actual se deriva de los eventos de resolución.
- `idempotency_key TEXT NOT NULL`, `created_at TIMESTAMPTZ NOT NULL`.

Restricciones y reglas:
- FK `(business_id,branch_id,receipt_id)` a `purchase_receipts(business_id,branch_id,id)` para imponer igualdad de sucursal; FK `(business_id,receipt_id,receipt_item_id)` a `purchase_receipt_items(business_id,receipt_id,id)`; y FK `(business_id,detected_by_membership_id)` a `business_memberships(business_id,id)`. El renglón/producto se deriva del detalle.
- CHECK cantidad positiva; `initial_status` debe ser `open`; los códigos y transiciones posteriores pertenecen a los eventos de resolución.
- Una diferencia abierta no modifica stock ni deuda por sí sola.
- La fila base queda inmutable al confirmar la recepción; las transiciones posteriores se registran en `purchase_receipt_discrepancy_events`. El estado actual es una proyección derivada, no un campo editable.
- Un faltante reduce la cantidad esperada pendiente solo mediante cierre explícito del saldo no entregado o modificación autorizada de la compra.
- Un sobrante exige ampliación autorizada del renglón antes de aceptarse; de lo contrario queda rechazado y no entra al inventario.
- Mercadería dañada/rechazada no incrementa stock disponible. Si se acepta posteriormente, se registra un evento de aceptación separado y auditado.
- Una diferencia puede dar lugar a reposición, devolución física, nota de crédito o cierre sin compensación; el evento físico y el financiero se registran por separado.
- El cierre de una diferencia exige resolución, actor, fecha y evidencia/referencia suficiente.


### 8.1 Eventos de resolución — `purchase_receipt_discrepancy_events`

**Ámbito:** H/B. Historial append-only de cambios de estado y resolución de una diferencia.

Campos:
- `id UUID PK`, `business_id UUID NOT NULL`, `branch_id UUID NOT NULL`, `discrepancy_id UUID NOT NULL`.
- `event_type TEXT NOT NULL`: `accepted`, `supplier_credit_expected`, `replacement_expected`, `returned`, `closed_without_credit`, `cancelled`, `reopened_by_reversal`.
- `approved_at TIMESTAMPTZ NULL`: fecha de aprobación previa, distinta de `occurred_at` y `recorded_at`.
- `resolution_code TEXT NULL`, `notes TEXT NULL`, `evidence_reference TEXT NULL`.
- `actor_membership_id UUID NOT NULL`, `approved_by_membership_id UUID NULL`.
- `approval_policy_version_id UUID NULL`, `approval_policy_rule_id UUID NULL`, `approval_payload_hash CHAR(64) NULL`, `approval_expires_at TIMESTAMPTZ NULL`, `approval_consumed_at TIMESTAMPTZ NULL`.
- `occurred_at TIMESTAMPTZ NOT NULL`, `recorded_at TIMESTAMPTZ NOT NULL`.
- `idempotency_key TEXT NOT NULL`, `reversal_of_event_id UUID NULL`, `correlation_id UUID NOT NULL`.

Restricciones y reglas:
- FK tenant-safe a sucursal, diferencia y membresías; FK autorreferente tenant-safe para reversión.
- UNIQUE `(business_id,idempotency_key)`.
- Transiciones permitidas validadas por backend; una diferencia cerrada no vuelve a abierta salvo evento compensatorio autorizado.
- La resolución no produce por sí misma movimiento de inventario ni crédito financiero: esos efectos requieren recepción/aceptación, devolución física o reconocimiento financiero específico.
- UPDATE/DELETE denegados después de insertar; una corrección genera un evento compensatorio.

## 9. Cierre de cantidades pendientes de compra

No se permite que la cantidad pendiente desaparezca por una actualización manual de `purchase_items`.

Se incorpora `purchase_item_closures` como registro append-only de cierre de saldo no recibido:

- `id UUID PK`, `business_id UUID NOT NULL`, `purchase_id UUID NOT NULL`, `purchase_item_id UUID NOT NULL`.
- `quantity_closed_base NUMERIC(24,9) NOT NULL`, `reason_code TEXT NOT NULL`, `reason TEXT NULL`.
- `closed_by_membership_id UUID NOT NULL`, `approved_by_membership_id UUID NULL`, `approved_at TIMESTAMPTZ NULL`, `closed_at TIMESTAMPTZ NOT NULL`.
- `approval_policy_version_id UUID NULL`, `approval_policy_rule_id UUID NULL`, `approval_payload_hash CHAR(64) NULL`, `approval_expires_at TIMESTAMPTZ NULL`, `approval_consumed_at TIMESTAMPTZ NULL`.
- `idempotency_key TEXT NOT NULL`, `created_at TIMESTAMPTZ NOT NULL`.
- FK tenant-safe a compra, renglón y membresías; CHECK cantidad positiva.
- La suma recibida más la suma cerrada no puede superar cantidad ordenada. La validación se hace bajo bloqueo del renglón.
- Cerrar saldo pendiente no genera stock, costo ni obligación adicional. Solo deja de esperarse esa cantidad.
- Requiere permiso específico y motivo. Aprobación independiente según matriz/umbral de autorización.
- Un cierre confirmado no se borra; se revierte con evento compensatorio si se autoriza reabrir el saldo.

## 10. Devoluciones físicas a proveedor — `purchase_returns`

**Ámbito:** B/H. Documento de salida física relacionado con compra y recepción original.

| Columna | Tipo | Nulo | Regla |
|---|---|---:|---|
| `id` | UUID | No | PK |
| `business_id` | UUID | No | Tenant |
| `branch_id` | UUID | No | Sucursal que entrega |
| `supplier_id` | UUID | No | Proveedor |
| `purchase_id` | UUID | No | Compra origen |
| `return_number` | BIGINT | No | Número por sucursal |
| `status` | TEXT | No | `draft`, `dispatched`, `cancelled` |
| `reason_code` | TEXT | No | Motivo controlado |
| `reason` | TEXT | Sí | Descripción |
| `supplier_reference` | TEXT | Sí | Autorización/referencia del proveedor |
| `created_by_membership_id` | UUID | No | Creador |
| `dispatched_by_membership_id` | UUID | Sí | Ejecutor del despacho, no aprobador |
| `approved_by_membership_id` | UUID | Sí | Aprobador previo cuando la política lo exige |
| `approved_at` | TIMESTAMPTZ | Sí | Instante server-side de aprobación previa |
| `approval_policy_version_id` | UUID | Sí | Versión publicada de política aplicada |
| `approval_policy_rule_id` | UUID | Sí | Regla exacta de la versión |
| `approval_payload_hash` | CHAR(64) | Sí | SHA-256 hexadecimal minúsculo del payload canónico |
| `approval_expires_at` | TIMESTAMPTZ | Sí | Vencimiento server-side, si la regla lo define |
| `approval_consumed_at` | TIMESTAMPTZ | Sí | Consumo atómico con el despacho |
| `created_at` | TIMESTAMPTZ | No | Servidor |
| `dispatched_at` | TIMESTAMPTZ | Sí | Servidor |
| `idempotency_key` | TEXT | No | Idempotencia de despacho |
| `correlation_id` | UUID | No | Correlación |

Restricciones:
- PK `id`; UNIQUE `(business_id,id)`; UNIQUE `(business_id,branch_id,return_number)`; UNIQUE `(business_id,idempotency_key)`.
- FK a sucursal y membresías; FK `(business_id,supplier_id,purchase_id)` a `purchases(business_id,supplier_id,id)` asegura que proveedor y compra coinciden.
- Solo borradores pueden editarse/cancelarse. Despachada es inmutable.
- La devolución puede ser parcial o total y puede requerir varios documentos de devolución para una compra.
- El despacho físico genera decremento de inventario y evento de costo en la misma transacción. La salida requiere existencia física disponible y respeta reservas activas; no se permite despachar mercadería que ya no está en la sucursal.
- La devolución no crea automáticamente un crédito financiero. La nota de crédito, reintegro o reconocimiento del proveedor se registra como movimiento financiero separado.
- Si la mercadería aún no fue aceptada físicamente en inventario, no se genera salida de stock; se resuelve como rechazo de recepción o diferencia, no como devolución de existencias.

## 11. Detalle de devolución — `purchase_return_items`

Campos:
- `id UUID PK`, `business_id UUID NOT NULL`, `return_id UUID NOT NULL`, `purchase_id UUID NOT NULL`.
- `purchase_receipt_item_id UUID NOT NULL`, `purchase_item_id UUID NOT NULL`, `product_id UUID NOT NULL`, `base_unit_id UUID NOT NULL`.
- `purchase_id` es redundante para garantizar con FK compuestas que devolución, compra y detalle de recepción pertenecen a la misma cadena.
- `quantity_returned_base NUMERIC(24,9) NOT NULL`, `unit_cost_origin_snapshot NUMERIC(20,6) NOT NULL`.
- `created_at TIMESTAMPTZ NOT NULL`. `product_cost_events` y `inventory_movements` referencian este detalle mediante sus respectivas FK tipadas; el detalle no guarda FK inversa a los ledgers.

Restricciones y reglas:
- FK `(business_id,purchase_id,return_id)` a `purchase_returns(business_id,purchase_id,id)`; FK `(business_id,purchase_id,purchase_receipt_item_id,purchase_item_id,product_id)` a `purchase_receipt_items(business_id,purchase_id,id,purchase_item_id,product_id)`; FK a producto y unidad. UNIQUE `(business_id,return_id,id)` soporta además la FK desde `supplier_credit_ledger` que comprueba que el detalle pertenece a la devolución indicada. La FK tipada de movimiento/evento conserva su dirección desde el ledger; la coincidencia de sucursal/producto derivada de la cabecera requiere la solución FK redundante o constraint trigger diferible definida en la auditoría de segundo nivel. La devolución debe corresponder al mismo proveedor de la compra; la sucursal de despacho se valida por stock disponible.
- CHECK `quantity_returned_base > 0`.
- La cantidad acumulada devuelta desde un detalle de recepción no puede superar su cantidad aceptada menos devoluciones anteriores confirmadas.
- La cantidad también debe estar disponible físicamente en la sucursal, descontando reservas. Se bloquea la fila de saldo antes de confirmar.
- El costo de origen se conserva para trazabilidad. El evento de costo aplica el método vigente y la regla de valuación de devoluciones aprobada; no reescribe el evento de recepción ni ventas históricas.
- Cada detalle despachado genera exactamente un movimiento negativo y el evento de costo que corresponda. Un reintento no duplica la salida.

## 12. Obligaciones a proveedores — `payables`

**Ámbito:** B/T. Cada obligación conserva la sucursal de origen, pero se consulta dentro de una cuenta corriente consolidada por proveedor/comercio.

| Columna | Tipo | Nulo | Regla |
|---|---|---:|---|
| `id` | UUID | No | PK |
| `business_id` | UUID | No | Tenant |
| `origin_branch_id` | UUID | No | Sucursal de la compra/documento |
| `supplier_id` | UUID | No | Proveedor |
| `purchase_id` | UUID | No | Documento origen |
| `currency_code` | CHAR(3) | No | Moneda |
| `original_amount` | NUMERIC(24,6) | No | Importe original de obligación |
| `due_date` | DATE | Sí | Vencimiento |
| `status` | TEXT | No | `open`, `settled`, `cancelled`, `reversed` |
| `created_at` | TIMESTAMPTZ | No | Servidor |
| `created_by_membership_id` | UUID | No | Actor |
| `source_document_snapshot` | JSONB | No | Snapshot mínimo del documento origen, sin secretos |
| `idempotency_key` | TEXT | No | Idempotencia de generación |

Restricciones:
- PK `id`; UNIQUE `(business_id,id)`; UNIQUE `(business_id,purchase_id)` para una obligación primaria por compra; UNIQUE `(business_id,idempotency_key)`.
- FK compuesta `(business_id,origin_branch_id,supplier_id,purchase_id)` a `purchases(business_id,branch_id,supplier_id,id)`, además de membresía. La obligación se crea solo al confirmar compra con `financial_effect=true`; no se crea por pedido/remito sin efecto financiero.
- El importe original es inmutable. Saldo pendiente = importe original menos aplicaciones confirmadas más reversiones/ajustes compensatorios aplicables.
- `status` es proyección derivada y reconciliable, no fuente del saldo. Un estado `settled` exige saldo cero; `cancelled/reversed` exige compensación completa y trazable.
- La cuenta corriente no se separa por sucursal: todas las obligaciones del mismo proveedor y comercio se agregan, conservando `origin_branch_id` para informes y permisos.
- La aplicación de pagos de otra sucursal es permitida cuando el usuario tiene permisos sobre la sucursal pagadora y acceso autorizado a la cuenta corriente consolidada.
- No se modifica ni elimina una obligación confirmada. Correcciones por notas de crédito, anulaciones o reversos con eventos financieros explícitos.

## 13. Pagos a proveedores — `supplier_payments`

**Ámbito:** B/H. Pago independiente de la compra y de la obligación.

| Columna | Tipo | Nulo | Regla |
|---|---|---:|---|
| `id` | UUID | No | PK |
| `business_id` | UUID | No | Tenant |
| `branch_id` | UUID | No | Sucursal pagadora |
| `supplier_id` | UUID | No | Proveedor |
| `payment_number` | BIGINT | No | Numeración por sucursal |
| `payment_date` | TIMESTAMPTZ | No | Fecha/hora declarada |
| `recorded_at` | TIMESTAMPTZ | No | Servidor |
| `currency_code` | CHAR(3) | No | Moneda funcional |
| `total_amount` | NUMERIC(24,6) | No | Total calculado por servidor |
| `status` | TEXT | No | `draft`, `confirmed`, `cancelled`, `reversed` |
| `reference` | TEXT | Sí | Referencia externa |
| `notes` | TEXT | Sí | Observaciones |
| `created_by_membership_id` | UUID | No | Creador |
| `confirmed_by_membership_id` | UUID | Sí | Ejecutor/confirmador, no aprobador |
| `approved_by_membership_id` | UUID | Sí | Aprobador previo cuando la política lo exige |
| `approved_at` | TIMESTAMPTZ | Sí | Instante server-side de aprobación previa |
| `approval_policy_version_id` | UUID | Sí | Versión publicada de política aplicada |
| `approval_policy_rule_id` | UUID | Sí | Regla exacta de la versión |
| `approval_payload_hash` | CHAR(64) | Sí | SHA-256 hexadecimal minúsculo del payload canónico |
| `approval_expires_at` | TIMESTAMPTZ | Sí | Vencimiento server-side, si la regla lo define |
| `approval_consumed_at` | TIMESTAMPTZ | Sí | Consumo atómico con la confirmación |
| `confirmed_at` | TIMESTAMPTZ | Sí | Servidor |
| `idempotency_key` | TEXT | No | Idempotencia |
| `correlation_id` | UUID | No | Correlación |

Restricciones:
- PK `id`; UNIQUE `(business_id,id)`; UNIQUE `(business_id,branch_id,id)` para la FK de componentes; UNIQUE `(business_id,branch_id,payment_number)`; UNIQUE `(business_id,idempotency_key)`.
- FK compuestas a sucursal, proveedor y membresías.
- Solo pagos confirmados producen salida de fondos y pueden aplicarse a obligaciones.
- Un pago puede aplicarse a una o más obligaciones del mismo proveedor y comercio, incluso originadas en sucursales distintas.
- La suma de componentes de pago debe coincidir exactamente con `total_amount`.
- El pago puede quedar parcialmente aplicado; el remanente se registra como crédito del comercio en `supplier_credit_ledger` dentro de la misma transacción de confirmación.
- El pago puede existir sin obligación previa como anticipo, generando crédito disponible a favor del comercio.
- Un pago confirmado no se edita ni elimina. La anulación requiere reversión autorizada, con movimientos compensatorios de caja/fondos y reversión de aplicaciones/créditos.
- El pago se registra en la sucursal y caja/cuenta de fondos desde donde se efectúa. No modifica la caja de la sucursal de origen de la deuda.
- Pagos a proveedores, anticipos y aplicaciones de créditos son exclusivamente online en v1.

## 14. Componentes de pago — `supplier_payment_components`

**Ámbito:** B/H. Detalle de medios utilizados en cada pago a proveedor.

Campos:
- `id UUID PK`, `business_id UUID NOT NULL`, `branch_id UUID NOT NULL`, `supplier_payment_id UUID NOT NULL`.
- `payment_method_id UUID NOT NULL`, `fund_account_id UUID NULL`, `cash_session_id UUID NULL`. No se almacenan `cash_movement_id` ni `fund_movement_id`: los ledgers de caja/fondos apuntan al componente como fuente.
- `amount NUMERIC(24,6) NOT NULL`, `currency_code CHAR(3) NOT NULL`.
- `external_reference TEXT NULL`, `component_sequence INTEGER NOT NULL`, `created_at TIMESTAMPTZ NOT NULL`.

Restricciones y reglas:
- FK compuesta `(business_id,branch_id,supplier_payment_id)` a pago, respaldada por UNIQUE `(business_id,branch_id,id)` en `supplier_payments`; `(business_id,branch_id,payment_method_id)` a `branch_payment_methods`; a cuenta de fondos y sesión por comercio/sucursal. La sesión valida la sucursal pagadora.
- La moneda del componente debe coincidir con la del pago. Como el componente no replica proveedor y la FK actual no incluye moneda, esta igualdad requiere constraint trigger diferible o validación transaccional equivalente al COMMIT; no se presenta como garantizada por la FK.
- UNIQUE `(business_id,supplier_payment_id,component_sequence)`.
- CHECK `amount > 0`; moneda igual a la del pago.
- El medio debe estar habilitado para la sucursal pagadora en `branch_payment_methods`.
- Efectivo exige `cash_session_id` de la sucursal pagadora y `fund_account_id` NULL. Medio bancario/electrónico exige `fund_account_id` válido y `cash_session_id` NULL. Un medio pendiente puede no producir movimiento confirmado inmediato, pero debe quedar en estado pendiente explícito. La transacción impide que un componente produzca ambos efectos.
- Los medios con liquidación diferida conservan el estado pendiente y se concilian según el módulo de caja/fondos; no se consideran acreditados por el mero pago.
- La suma de componentes es igual al total del pago, validada bajo transacción al confirmar.
- Los componentes confirmados son inmutables y se corrigen con reversión del pago completo o evento compensatorio aprobado.
- Se mantiene separado de `payment_components` del flujo de cobros de clientes para evitar una relación polimórfica sin FK concreta.


**Dirección canónica de caja/fondos:** `cash_movements` y `fund_movements` referencian `supplier_payment_components` mediante FK fuente; el componente no almacena una FK inversa al movimiento. La unicidad por componente y la transacción impiden duplicación entre ambos ledgers.

## 15. Aplicaciones a obligaciones — `payable_applications`

**Ámbito:** H/T. Libro append-only de aplicaciones financieras a la cuenta corriente consolidada.

Campos:
- `id UUID PK`, `business_id UUID NOT NULL`, `supplier_id UUID NOT NULL`.
- `payable_id UUID NOT NULL`, `application_source_type TEXT NOT NULL` como discriminador controlado.
- `supplier_payment_id UUID NULL`, `supplier_credit_entry_id UUID NULL`: fuentes tipadas; exactamente una debe estar informada.
- `source_branch_id UUID NULL`, `payable_origin_branch_id UUID NOT NULL`.
- `amount NUMERIC(24,6) NOT NULL`, `currency_code CHAR(3) NOT NULL`.
- `applied_at TIMESTAMPTZ NOT NULL`, `applied_by_membership_id UUID NOT NULL`, `application_kind TEXT NOT NULL` (`apply`/`reverse`), `supplier_payment_reversal_id UUID NULL`.
- `idempotency_key TEXT NOT NULL`, `reversal_of_application_id UUID NULL`, `correlation_id UUID NOT NULL`, `created_at TIMESTAMPTZ NOT NULL`.

Restricciones y reglas:
- FK compuestas a proveedor, obligación, sucursales y membresía. FK tipada a pago o asiento de crédito del mismo proveedor y moneda. Para `application_kind='apply'`, CHECK exige exactamente una fuente (`supplier_payment_id` o `supplier_credit_entry_id`) y coherencia con `application_source_type`; `supplier_payment_reversal_id` debe ser NULL. Para `application_kind='reverse'`, exige `reversal_of_application_id` y `supplier_payment_reversal_id`, conserva proveedor/obligación/moneda y referencia la fuente original por la fila revertida; no se informa una segunda fuente positiva.
- FK autorreferente por `(business_id,supplier_id,reversal_of_application_id)`; FK compuesta a `supplier_payment_reversals` por comercio/sucursal/proveedor/moneda. No se permite revertir una reversión ni superar acumulativamente el importe original.
- UNIQUE `(business_id,idempotency_key)`; la granularidad de aplicación fuente/obligación se protege además con índice único que impida repetir el mismo efecto.
- CHECK `amount > 0`.
- El proveedor y la moneda deben coincidir entre obligación y fuente. No se permite aplicar crédito de otro proveedor ni otra moneda.
- Las FK de fuente y obligación incluyen `business_id`, `supplier_id` y `currency_code`; las referencias a pagos incluyen además `source_branch_id`, y la obligación conserva `payable_origin_branch_id`.
- La suma de aplicaciones confirmadas no puede superar el saldo pendiente de la obligación.
- La suma de aplicaciones originadas en un pago no puede superar el total de ese pago.
- La aplicación de crédito no puede superar el saldo disponible del crédito.
- La operación bloquea obligación y fuente en orden determinista; actualiza proyecciones dentro de la misma transacción.
- Las aplicaciones parciales usan claves idempotentes propias y se limitan por saldo acumulado; no se duplica una aplicación con distinto origen lógico.
- El origen puede estar en sucursal A y la obligación en sucursal B. El permiso debe autorizar la operación consolidada y conservar ambas sucursales para auditoría.
- Una aplicación confirmada no se edita ni elimina. Se revierte con una nueva aplicación compensatoria vinculada.

## 16. Ledger de créditos de proveedor — `supplier_credit_ledger`

**Ámbito:** H/T. Ledger inmutable del crédito que el comercio tiene frente al proveedor.

Campos:
- `id UUID PK`, `business_id UUID NOT NULL`, `supplier_id UUID NOT NULL`.
- `origin_branch_id UUID NULL`, `related_branch_id UUID NULL`.
- `entry_type TEXT NOT NULL`: `advance_created`, `payment_excess_created`, `credit_note_received`, `return_credit_confirmed`, `payment_reversal_credit_issued`, `refund_received`, `reversal`, `adjustment`. La aplicación a obligaciones se registra exclusivamente en `payable_applications`, no como un segundo asiento `credit_applied`.
- `amount_delta NUMERIC(24,6) NOT NULL`, `currency_code CHAR(3) NOT NULL`.
- `source_supplier_payment_id UUID NULL`, `source_supplier_payment_reversal_id UUID NULL`, `source_supplier_payment_reversal_component_id UUID NULL`, `source_purchase_return_id UUID NULL`, `source_purchase_return_item_id UUID NULL`, `external_document_reference TEXT NULL`. Las fuentes internas son FK tipadas; la referencia externa identifica un documento del proveedor fuera del sistema.
- `idempotency_key TEXT NOT NULL`, `occurred_at TIMESTAMPTZ NOT NULL`, `recorded_at TIMESTAMPTZ NOT NULL`.
- `created_by_membership_id UUID NULL`, `reason TEXT NULL`, `reversal_of_entry_id UUID NULL`, `correlation_id UUID NOT NULL`.

Restricciones y reglas:
- FK compuestas a proveedor, sucursales y membresía; FK autorreferente por `(business_id,supplier_id,currency_code,reversal_of_entry_id)`; FK tipada a `supplier_payment_reversals` por `(business_id,origin_branch_id,source_supplier_payment_reversal_id,supplier_id,currency_code)` y FK tipada al detalle `supplier_payment_reversal_components` por `(business_id,origin_branch_id,source_supplier_payment_reversal_component_id,source_supplier_payment_reversal_id,supplier_id,currency_code)`. Cuando se informa el detalle, la cabecera debe ser la misma reversión del componente. FK tipada a pago por `(business_id,origin_branch_id,source_supplier_payment_id,supplier_id,currency_code)` y a devolución por `(business_id,supplier_id,source_purchase_return_id)`. Si hay `source_purchase_return_item_id`, debe pertenecer a esa devolución.
- FK tipadas a `supplier_payments` y `purchase_returns` cuando corresponda. Si se informa `source_purchase_return_item_id`, FK `(business_id,source_purchase_return_id,source_purchase_return_item_id)` a `purchase_return_items(business_id,return_id,id)` garantiza que el detalle pertenece a la devolución indicada. CHECK por `entry_type` define la combinación permitida de fuentes; no se admite una referencia interna `source_type/source_id` polimórfica.
- CHECK importe distinto de cero; signo permitido según tipo de evento. `payment_reversal_credit_issued` es positivo y exige fuente `supplier_payment_reversal_id` + `source_supplier_payment_reversal_component_id`, sin `reversal_of_entry_id`; crea crédito del comercio utilizable en compras futuras. UNIQUE parcial por `(business_id,source_supplier_payment_reversal_component_id,entry_type)` impide duplicar el crédito de cada componente. El detalle y la cabecera deben ser la misma reversión y coincidir en sucursal, proveedor y moneda. `reversal` es negativo y exige `reversal_of_entry_id` al crédito original, con fuente de reversión; no crea crédito nuevo. Creación/reconocimiento aumenta el saldo; el reintegro efectivo en dinero lo reduce; la aplicación a una obligación se registra exclusivamente en `payable_applications`.
- Créditos disponibles se derivan de suma de entradas positivas menos aplicaciones y reintegros confirmados; la proyección puede optimizar lectura, pero debe reconciliarse.
- Anticipos y excedentes de pago crean crédito a favor del comercio. El crédito puede aplicarse a compras futuras del mismo proveedor/comercio, incluso en otra sucursal. Cuando el proveedor devuelve un pago como saldo a favor para futuras compras, se registra `payment_reversal_credit_issued` positivo, vinculado al detalle de reversión; no se registra entrada de caja/fondos por ese importe.
- Notas de crédito y reconocimientos de devolución crean crédito solo cuando el proveedor los confirma/documenta; la devolución física sola no lo crea.
- Un reintegro recibido en dinero reduce el crédito disponible y se vincula a su movimiento de fondos. Si el proveedor reconoce el importe como crédito para futuras compras, el saldo aumenta mediante `payment_reversal_credit_issued` y no hay movimiento de fondos. Si el pago fue rechazado/no liquidado, se cierra el movimiento de salida pendiente como `reversed`, sin simular un ingreso ni crear crédito. Una misma porción no puede generar simultáneamente crédito de cuenta y entrada de caja/fondos. El movimiento de fondos referencia el asiento del ledger como fuente cuando corresponda; el ledger no guarda FK inversa al movimiento. No se permite que el saldo de crédito quede negativo por una aplicación o reintegro.
- La aplicación del crédito se registra una sola vez en `payable_applications`, que referencia el asiento fuente. El saldo disponible se deriva de créditos reconocidos menos aplicaciones, reintegros y reversiones válidas; no se duplica con un evento `credit_applied` en este ledger.
- Cada movimiento es append-only. Correcciones mediante evento compensatorio.

## 17. Costos de adquisición — `acquisition_cost_allocations`

**Ámbito:** H/B. Asignación de flete y otros costos directamente atribuibles a una recepción, sin duplicar gastos.

Las invariantes agregadas, locks, conciliación de pagos/reversiones y pruebas requeridas están desarrolladas en [CONTRATOS_INTEGRIDAD_AGREGADA_COMPRAS_PAGOS_COSTOS.md](CONTRATOS_INTEGRIDAD_AGREGADA_COMPRAS_PAGOS_COSTOS.md).

Campos:
- `id UUID PK`, `business_id UUID NOT NULL`, `branch_id UUID NOT NULL`.
- `purchase_receipt_id UUID NOT NULL`, `purchase_receipt_item_id UUID NULL`.
- `expense_id UUID NULL`, `supplier_id UUID NULL`.
- `cost_type TEXT NOT NULL`, `allocation_method TEXT NOT NULL`.
- `source_amount NUMERIC(24,6) NOT NULL`, `allocated_amount NUMERIC(24,6) NOT NULL`, `currency_code CHAR(3) NOT NULL`.
- `allocation_basis_snapshot JSONB NOT NULL`, `idempotency_key TEXT NOT NULL`.
- `created_by_membership_id UUID NOT NULL`, `created_at TIMESTAMPTZ NOT NULL`, `reversal_of_allocation_id UUID NULL`.

Restricciones y reglas:
- FK compuestas a recepción, renglón de recepción, gasto, proveedor y membresía; si se informa `purchase_receipt_item_id`, debe pertenecer a `purchase_receipt_id`.
- UNIQUE `(business_id,idempotency_key)`; FK autorreferente tenant-safe para reversión.
- `expense_id` identifica el gasto fuente cuando existe un gasto interno registrado. Un mismo gasto puede distribuirse en varias filas de asignación para distintas recepciones o renglones; lo prohibido es superar en conjunto su importe capitalizable neto o repetir el mismo efecto idempotente. No se declara UNIQUE simple sobre `expense_id`, porque impediría el prorrateo legítimo. UNIQUE `(business_id,idempotency_key)` y FK autorreferente tenant-safe para reversión.
- `allocation_method` limitado a criterios aprobados, por ejemplo importe, cantidad o peso; la base usada se conserva en snapshot.
- CHECK `source_amount > 0` y `allocated_amount > 0`; moneda idéntica entre gasto, recepción y asignación, sin conversión implícita. La suma neta de asignaciones confirmadas por gasto fuente, descontando reversiones válidas, no supera el importe que la política aprobada declaró capitalizable. `source_amount` es snapshot repetido de la fuente y no se suma por fila. El límite es agregado y exige bloqueo de la fuente más validación transaccional/constraint trigger diferible.
- Solo se capitaliza cuando una política explícita del comercio lo autoriza. Por defecto, flete y otros gastos permanecen como gasto y no modifican costo de inventario.
- La asignación confirmada se distribuye a renglones/recepciones y se refleja en los eventos de costo relacionados, sin cambiar el documento de compra original.
- Las asignaciones son append-only; correcciones mediante reversión.
- La política contable exacta de qué gastos pueden capitalizarse, en qué momento y con qué método queda pendiente de aprobación; no se asume por el nombre del gasto. Si la fuente no es un gasto interno (`expense_id` NULL), falta definir una referencia externa tipada antes de admitir capitalización; no se acepta una FK polimórfica libre.

## 18. Integración física con inventario y costos

### 18.1 Recepción confirmada

En una sola transacción:
1. Bloquear compra y renglones afectados.
2. Para productos tracks_stock=true, bloquear inventory_balances y product_branch_cost_state por (business_id,branch_id,product_id), en ese orden y con claves ordenadas; bloquear antes la fila products para verificar base_unit_id y tracks_stock.
3. Revalidar estado de compra, sucursal, producto, factor de unidad, cantidad pendiente, autorizaciones y clave idempotente.
4. Insertar recepción y detalles confirmados.
5. Por cada cantidad aceptada de un producto tracks_stock=true, insertar movimiento positivo en `inventory_movements` con origen `purchase_receipt` y renglón de recepción. Para tracks_stock=false no insertar movimiento.
6. Para ese mismo producto inventariable, insertar evento `product_cost_events.event_type='purchase_receipt'` con mismo origen, producto, sucursal, cantidad, costo snapshot e idempotencia correlacionada. Para tracks_stock=false no insertar evento de valuación de inventario.
7. Aplicar la política de costo única del comercio (`last_cost` o `weighted_average`) a product_branch_cost_state de esa sucursal, solo para tracks_stock=true.
8. Procesar regularizaciones de capas de stock negativo en el orden FIFO definido por el diccionario de costos.
9. Actualizar proyecciones de inventario/costo para productos inventariables y confirmar la recepción. En productos no inventariables se confirma el detalle/snapshot sin crear esas proyecciones.
10. Confirmar todo junto. Si falla cualquier paso, no se confirma ningún efecto.

### 18.2 Pago y aplicación

En una sola transacción:
1. Bloquear proveedor, pago, obligaciones y créditos afectados en orden determinista.
2. Validar sucursal pagadora, medios habilitados, sesión/cuenta de fondos, moneda, permisos e idempotencia.
3. Insertar pago y componentes.
4. Insertar aplicaciones a obligaciones dentro de los saldos pendientes.
5. Si el pago supera lo aplicado, insertar crédito por excedente en `supplier_credit_ledger`.
6. Generar movimientos de caja/fondos por cada componente, con referencia única al pago.
7. Actualizar proyecciones reconciliables de deuda/crédito y confirmar todo junto.

### 18.3 Devolución física y reconocimiento financiero

- Despacho físico de productos tracks_stock=true: movimiento negativo de inventario y evento de costo correspondiente, sin crear crédito financiero automáticamente. En v1 no se admite devolución física de productos tracks_stock=false.
- Nota de crédito/reconocimiento del proveedor: entrada positiva en ledger de crédito, vinculada a la devolución y al documento del proveedor.
- Reintegro de dinero: movimiento financiero/fondos y reducción del crédito disponible; no se confunde con una nueva compra ni con un pago saliente.
- Si se compensa con una obligación existente, se aplica el crédito mediante `payable_applications`; la deuda se reduce solo una vez.

## 19. Estados derivados y conciliación

Los siguientes saldos no deben almacenarse como campos editables:

- **Pendiente de recepción por renglón:** cantidad ordenada menos cantidades aceptadas/recibidas y cierres autorizados del saldo no recibido.
- **Cantidad devuelta:** suma de detalles de devoluciones físicas despachadas.
- **Pendiente de proveedor:** obligaciones originales menos aplicaciones confirmadas y ajustes/reversiones aplicables.
- **Crédito disponible del proveedor:** anticipos, excedentes y notas de crédito reconocidas menos aplicaciones, reintegros y reversiones.
- **Pendiente de pago por compra:** saldo de la obligación asociada, no cantidad pendiente de recibir.
- **Pendiente de recepción por compra:** cantidades físicas pendientes, no saldo financiero.
- **Costo vigente:** proyección de `product_branch_cost_state`, reconstruible desde eventos de costo; no se calcula leyendo el último precio de factura directamente.

Conciliaciones obligatorias:
- Total de componentes de pago = total del pago.
- Aplicaciones de pago + crédito creado por excedente = total del pago, descontadas reversiones.
- Aplicaciones a obligación no superan su saldo.
- Aplicaciones de crédito no superan crédito disponible.
- Cantidad aceptada acumulada no supera cantidad ordenada autorizada.
- Cantidad devuelta no supera cantidad recibida aceptada y físicamente disponible.
- Cada cantidad aceptada tiene un movimiento de stock y evento de costo cuando corresponde.
- Ninguna compra confirmada genera stock sin recepción.
- Una nota de crédito no incrementa stock; una devolución física no crea crédito sin reconocimiento del proveedor.
- Las proyecciones de cuentas corrientes se concilian contra obligaciones, aplicaciones y ledger.

## 20. Concurrencia, idempotencia y secuencias

- Confirmaciones se ejecutan exclusivamente en servidor con transacciones.
- Bloquear compra/renglones y saldos afectados en orden determinista.
- Usar claves idempotentes distintas por comando de negocio (confirmar compra, confirmar recepción, despachar devolución, confirmar pago, aplicar crédito, registrar nota de crédito).
- Un reintento devuelve el resultado original y no duplica obligación, stock, costo, pago, aplicación, crédito ni movimiento de caja.
- Numeración interna por sucursal se asigna bajo bloqueo/sequence segura; no usar número de fila ni timestamp como secuencia.
- Las recepciones parciales bloquean el renglón de compra al verificar el acumulado recibido para impedir que dos sucursales/dispositivos reciban simultáneamente más de lo autorizado.
- Pagos y aplicaciones bloquean fuentes y obligaciones para impedir doble aplicación o sobregiro concurrente.
- En operaciones multi-producto, el bloqueo de inventario/costo sigue orden determinista por producto/sucursal.
- Las restricciones UNIQUE, CHECK y FK complementan las validaciones transaccionales; no las sustituyen.
- Los errores de concurrencia generan reintento seguro o revisión explícita; nunca se descartan silenciosamente.

**Contrato físico de caja y fondos:** [DICCIONARIO_FISICO_CAJAS_FONDOS_ARQUEOS.md](DICCIONARIO_FISICO_CAJAS_FONDOS_ARQUEOS.md) define sesiones, cajas, ledger de efectivo/fondos y liquidaciones. Cada componente de pago a proveedor genera un único efecto en caja o cuenta de fondos; la aplicación a la obligación no genera otra salida.

## 21. Offline, caja y sincronización

- Compras, recepciones, devoluciones a proveedores, pagos a proveedores, anticipos y aplicaciones de créditos son online-only en v1.
- La aplicación puede consultar datos sincronizados de proveedores, compras y saldos, pero debe indicar antigüedad y no presentar una proyección offline como saldo confirmado.
- No se permite encolar localmente una recepción o pago para confirmación posterior: ambos requieren validación de stock, cuenta corriente, permisos, caja/fondos y vigencia de datos en servidor.
- Los movimientos de fondos de un pago se registran en la sucursal pagadora y la caja/sesión correspondiente cuando el medio lo requiere.
- La confirmación de un pago en efectivo requiere sesión de caja válida y abierta conforme al módulo de caja. Medios externos se vinculan a la cuenta de fondos correspondiente.
- La revocación de membresía/dispositivo y la suspensión de suscripción se validan en servidor antes de aceptar cualquier operación.
- La cola offline de ventas/cobros no debe generar pagos a proveedores ni afectar la cuenta corriente del proveedor.

## 22. Seguridad, permisos y RLS

- `suppliers` es T: toda membresía autorizada del comercio puede acceder según permiso de proveedores.
- `purchases`, renglones y recepciones son B: acceso por sucursal y permiso específico.
- Pagos exigen permiso de pago a proveedores en la sucursal pagadora, y permiso de consulta/aplicación a cuenta corriente consolidada cuando se afecten obligaciones de otra sucursal.
- La cuenta corriente es consolidada por proveedor/comercio, pero los permisos de sucursal siguen vigentes. Un permiso consolidado explícito autoriza consultar/aplicar a obligaciones de otras sucursales.
- Devoluciones requieren permisos de devolución y alcance sobre la sucursal que despacha.
- Confirmar compra, recepción, pago, devolución, aplicación de crédito, reconocimiento de nota de crédito y reversión son permisos diferenciados.
- RLS habilitado y forzado en todas las tablas tenant-scoped; `USING` y `WITH CHECK`; FK compuestas tenant-safe.
- RLS tenant no reemplaza la validación de sucursal, del proveedor, ni la autorización de operaciones consolidadas.
- Runtime no puede UPDATE/DELETE de recepciones, movimientos de inventario/costo, pagos, aplicaciones ni ledger confirmados.
- Toda operación registra actor, sucursal, fecha de servidor, motivo, correlación, idempotencia y resultado.
- Acceso a estados de cuenta, informes y exportaciones de proveedores se audita conforme a la política común.

## 23. Índices y restricciones de rendimiento

Índices mínimos para DDL:
- `suppliers(business_id,name_normalized)`; índice único parcial por identificador tributario normalizado.
- `purchases(business_id,branch_id,status,document_date)`.
- Índices únicos parciales para documento de proveedor por comercio/proveedor/tipo/número cuando se informe.
- `purchase_items(business_id,purchase_id,product_id)`.
- `purchase_receipts(business_id,purchase_id,recorded_at)`; UNIQUE por sucursal/número e idempotencia.
- `purchase_receipt_items(business_id,purchase_item_id)`.
- `purchase_receipt_discrepancies(business_id,branch_id,detected_at)`.
- `purchase_receipt_discrepancy_events(business_id,branch_id,discrepancy_id,recorded_at)` y `(business_id,branch_id,event_type,recorded_at)`. El estado vigente se deriva de eventos: no se indexa una columna `resolution_status` inexistente ni se declara un índice parcial sobre un estado no almacenado.
- `purchase_item_closures(business_id,purchase_item_id,closed_at)`.
- `purchase_returns(business_id,branch_id,supplier_id,dispatched_at)`; índice parcial para borradores.
- `purchase_return_items(business_id,purchase_receipt_item_id)`.
- `payables(business_id,supplier_id,due_date,status)` y `payables(business_id,origin_branch_id)`.
- `supplier_payments(business_id,supplier_id,payment_date)` y `supplier_payments(business_id,branch_id,payment_date)`.
- `supplier_payment_components(business_id,supplier_payment_id)`.
- `payable_applications(business_id,supplier_id,payable_id,applied_at)`; índice por fuente para impedir doble aplicación.
- `supplier_credit_ledger(business_id,supplier_id,recorded_at)`; índice por origen e idempotencia.
- `acquisition_cost_allocations(business_id,purchase_receipt_id)`; índice por fuente (`expense_id`) y por renglón de recepción. La idempotencia evita repetir una asignación; el límite agregado por fuente se valida transaccionalmente, no mediante UNIQUE simple sobre `expense_id`.
- Todas las FK deben tener índices de soporte según patrón PostgreSQL y orden tenant-safe.

### 23.1 Cotejo de índices del lado hijo

La matriz desglosada por tabla hija, relación FK, tupla mínima, predicado parcial y reutilización de índices existentes está en [MATRIZ_INDICES_SOPORTE_FK_COMPRAS_INVENTARIO_COSTOS_FONDOS_2026-12-18.md](MATRIZ_INDICES_SOPORTE_FK_COMPRAS_INVENTARIO_COSTOS_FONDOS_2026-12-18.md). Las tuplas señaladas para cotejo deben confirmarse contra la FK completa antes de generar DDL; no son una autorización para inventar columnas.

La auditoría de segundo nivel detectó que la lista anterior mezcla índices de consulta con una regla general de soporte FK. Antes del DDL se debe materializar un inventario por FK, sin asumir que PostgreSQL crea índices en la tabla hija. Como mínimo, revisar índices compuestos compatibles con las tuplas reales de: `purchase_receipt_items` hacia recepción y renglón de compra; diferencias/eventos hacia recepción/detalle; `purchase_return_items` hacia devolución y detalle recibido; `supplier_payment_components` hacia pago, medio, cuenta de fondos y sesión; `payable_applications` hacia obligación, pago, crédito y reversión; `supplier_credit_ledger` hacia proveedor, pago, devolución, detalle de devolución y reversión; y `acquisition_cost_allocations` hacia recepción, renglón, gasto y reversión. Los índices UNIQUE parciales por fuente deben cotejarse con su predicado y con la FK que pretenden soportar. Ver `AUDITORIA_CLAVES_CANDIDATAS_FK_E_INDICES_COMPRAS_2026-12-18.md`.

## 24. Pruebas de aceptación obligatorias

1. Un documento de compra de comercio A no puede referenciar proveedor, sucursal, producto o membresía de comercio B.
2. Confirmar una compra no incrementa inventario ni genera evento de costo.
3. Confirmar compra con efecto financiero genera exactamente una obligación; un documento sin efecto financiero no crea deuda.
4. Una compra puede estar totalmente pagada y parcialmente recibida sin confundir ambos saldos.
5. Una compra puede estar totalmente recibida y mantener deuda pendiente.
6. Dos recepciones concurrentes no pueden aceptar en conjunto más cantidad que la ordenada/autorizada.
7. La recepción parcial actualiza stock solo por cantidad aceptada; la rechazada no ingresa al stock disponible.
8. Una recepción duplicada por reintento no duplica movimiento, costo ni regularización de stock negativo.
9. La recepción, movimiento de inventario y evento de costo se confirman atómicamente.
10. Una diferencia abierta no altera stock ni deuda hasta su resolución.
11. Un sobrante no se acepta sin ampliación autorizada de cantidad.
12. Cerrar cantidad pendiente requiere permiso y motivo y no genera stock ni deuda.
13. Una devolución no supera la cantidad aceptada menos devoluciones previas y exige existencia física disponible.
14. Despachar una devolución reduce inventario, pero no crea crédito financiero automáticamente.
15. Una nota de crédito reconocida crea crédito del proveedor sin volver a incrementar stock.
16. Un pago mixto conserva sus componentes y la suma coincide exactamente con el total.
17. Un pago puede aplicarse a varias obligaciones del mismo proveedor y comercio.
18. Un pago originado en sucursal A puede cancelar deuda originada en B solo con autorización consolidada.
19. El excedente de pago se registra como crédito del comercio; no se pierde ni se devuelve automáticamente.
20. La suma aplicada a obligaciones no supera pago disponible ni saldo pendiente.
21. Una aplicación de crédito no puede sobregirar el ledger ni utilizar crédito de otro proveedor.
22. Una reversión de pago compensa caja/fondos, aplicaciones y crédito sin borrar el pago original.
23. Los gastos de adquisición no se capitalizan salvo política explícita; no se duplica el gasto.
24. Un mismo gasto/flete no se capitaliza dos veces.
25. Los pagos y recepciones offline no se aceptan por sincronización.
26. Las políticas RLS impiden acceso a otra sucursal sin alcance, incluso dentro del mismo tenant.
27. Las proyecciones de deuda y crédito se reconstruyen desde obligaciones, aplicaciones y ledger.
28. La auditoría identifica quién creó, confirmó, recibió, pagó, devolvió, aplicó, revirtió o reconoció una diferencia.

## 25. Pendientes antes del DDL definitivo

- Cerrar el catálogo de tipos de documento de compra y determinar cuáles tienen efecto financiero.
- Definir si se incorporará explícitamente el flujo de pedidos de compra separado del documento de compra confirmado; no se asume que toda compra nace como pedido.
- Aprobar reglas y umbrales de autorización para excedentes, diferencias, cierres de pendientes, pagos, devoluciones y reversos.
- Definir catálogo final de motivos y resolución de diferencias de recepción.
- Cerrar tratamiento de productos dañados/rechazados que permanecen físicamente en la sucursal; si se requiere cuarentena/stock no vendible, será un subdominio de inventario explícito.
- Aprobar fórmula contable de valuación de devoluciones a proveedor para último costo y promedio ponderado, conservando costo de origen y sin reescribir historia.
- Definir políticas de gastos capitalizables, momento de capitalización y prorrateo.
- Revisar la correspondencia final de `supplier_payment_components` con los ledgers de caja/fondos y las FK concretas de cada medio.
- Completar DDL, FK concretas, predicados RLS, servicios transaccionales y pruebas automatizadas.
- Cerrar las relaciones entre devoluciones a proveedores, notas de crédito, gastos y conciliación de fondos.

**Estado real:** diseño físico preliminar. No existen tablas, compras, recepciones, pagos, devoluciones ni servicios de proveedores implementados en NaturalGestion.


## 26. Cotejo de campos de aprobación

La extensión de `purchase_receipt_discrepancy_events`, `purchase_item_closures`, `purchase_returns` y `supplier_payments` se rige por [COTEJO_FISICO_CAMPOS_APROBACION_POR_DOMINIO.md](COTEJO_FISICO_CAMPOS_APROBACION_POR_DOMINIO.md). Se reutilizan los actores existentes como solicitantes y aprobadores donde su semántica coincide; `dispatched_by_membership_id` y `confirmed_by_membership_id` son ejecutores, no aprobadores. Incorporar fecha de aprobación cuando falte y la referencia a versión/regla/hash/vencimiento/consumo. La reversión de pago a proveedor ya tiene cabecera y detalle tipados; el cotejo de esta etapa formaliza sus FK hacia aplicaciones, crédito y caja/fondos.


## 27. Reversión tipada de pagos a proveedores

Se incorporan `supplier_payment_reversals` (B/H) como expediente de reversión total/parcial y `supplier_payment_reversal_components` (B/H) como detalle de importes devueltos por componente original. El pago confirmado y sus componentes permanecen inmutables. El diseño completo de columnas, claves, aprobación, conciliación de aplicaciones/créditos, caja/fondos, RLS, índices y pruebas está en [CONTRATOS_TIPADOS_REVERSOS_VENTA_Y_PAGO_PROVEEDOR.md](CONTRATOS_TIPADOS_REVERSOS_VENTA_Y_PAGO_PROVEEDOR.md).

Reglas obligatorias:
- La reversión puede ser parcial, pero el acumulado confirmado nunca supera el total original ni el importe disponible de cada componente.
- Cada aplicación a obligaciones se compensa mediante nueva fila en `payable_applications` vinculada a la reversión. Anticipos/excedentes se compensan mediante asiento `reversal` en `supplier_credit_ledger`; no se modifica el pago ni se duplica la aplicación.
- El reintegro efectivo genera movimiento entrante en caja/fondos vinculado al componente de reversión. La solicitud por sí sola no acredita dinero ni crea crédito.
- No se confunde con nota de crédito comercial ni devolución física al proveedor. Estas conservan sus procesos y documentos.
- Requiere permiso específico distinto del pago ordinario, aprobación previa cuando corresponda, actores separados, hash canónico, consumo único e idempotencia. Operación online-only.

La especificación es documental; no hay tablas, columnas ni servicios desplegados.


## 28. Relaciones físicas de reversión de pagos a proveedores

### 28.1 Aplicaciones compensatorias

`payable_applications` conserva `amount > 0` y agrega `application_kind` (`apply`/`reverse`) más `supplier_payment_reversal_id`. Una fila `reverse` referencia mediante `reversal_of_application_id` la aplicación original, y mediante `supplier_payment_reversal_id` el expediente que la compensa. No informa una segunda fuente de pago/crédito; proveedor, obligación, moneda y sucursales deben coincidir con el original. El saldo neto se calcula aplicando el signo del tipo; las filas originales no se editan. La reversión acumulada no puede superar el importe original menos compensaciones previas.

### 28.2 Crédito del proveedor

`supplier_credit_ledger` agrega `source_supplier_payment_reversal_id` como FK tipada. Para revertir crédito excedente/anticipo creado por el pago, se inserta `entry_type='reversal'`, con importe compensatorio y `reversal_of_entry_id` al asiento positivo original. Ambos asientos deben coincidir en comercio, proveedor y moneda. Si el pago se había aplicado a obligaciones, se compensa la aplicación mediante `payable_applications`; no se crea un segundo asiento de crédito por la misma porción. La conciliación del expediente exige que aplicaciones compensadas + crédito revertido + parte no aplicada equivalgan exactamente al importe revertido.

### 28.3 Componentes y ledgers de fondos

`supplier_payment_reversal_components` referencia un componente original de `supplier_payment_components` del mismo pago, proveedor, moneda y sucursal pagadora. El importe acumulado revertido por componente no supera su saldo original no revertido. `cash_movements` o `fund_movements` referencian este detalle mediante `supplier_payment_reversal_component_id` y registran entrada solo cuando el reintegro se acredita realmente. El componente no guarda FK inversa; caja y fondos son mutuamente excluyentes por fuente. Si el proveedor reconoce un crédito contable sin reintegrar dinero, se refleja en `supplier_credit_ledger`, no en el ledger de fondos.

Las FK compuestas, índices de soporte, CHECK de exclusividad, RLS y locks de concurrencia se detallan en `CONTRATOS_TIPADOS_REVERSOS_VENTA_Y_PAGO_PROVEEDOR.md`. El cierre sigue siendo documental; no hay DDL ni servicios implementados.


## 29. Expediente y detalle de reversión de pagos

### 29.1 `supplier_payment_reversals` — B/H

Campos: `id UUID PK`, `business_id UUID NOT NULL`, `branch_id UUID NOT NULL`, `supplier_id UUID NOT NULL`, `original_supplier_payment_id UUID NOT NULL`, `reversal_number BIGINT NOT NULL`, `status TEXT NOT NULL`, `reason_code TEXT NOT NULL`, `reason TEXT NOT NULL`, `evidence_file_id UUID NULL`, `amount NUMERIC(24,6) NOT NULL`, `currency_code CHAR(3) NOT NULL`, `reversal_date DATE NOT NULL`, `recorded_at TIMESTAMPTZ NOT NULL`, `requested_by_membership_id UUID NOT NULL`, `approved_by_membership_id UUID NULL`, `approved_at TIMESTAMPTZ NULL`, `executed_by_membership_id UUID NULL`, `executed_at TIMESTAMPTZ NULL`, campos comunes de aprobación (`approval_policy_version_id`, `approval_policy_rule_id`, `approval_payload_hash`, `approval_expires_at`, `approval_consumed_at`), `idempotency_key TEXT NOT NULL`, `correlation_id UUID NOT NULL`, `created_at TIMESTAMPTZ NOT NULL`, `confirmed_at TIMESTAMPTZ NULL`.

Claves: UNIQUE `(business_id,id)`, `(business_id,branch_id,id)`, `(business_id,branch_id,id,supplier_id,currency_code)`, `(business_id,idempotency_key)` y `(business_id,branch_id,reversal_number)`. FK compuesta al pago original por comercio/sucursal/proveedor/moneda y a membresías del mismo comercio. La sucursal de reversión es la pagadora original en v1. `amount > 0`; la suma confirmada no supera el total del pago. Solicitud/aprobación/ejecución se separan; la aprobación se consume una sola vez. El documento original es inmutable.

### 29.2 `supplier_payment_reversal_components` — B/H

Campos: `id UUID PK`, `business_id UUID NOT NULL`, `branch_id UUID NOT NULL`, `supplier_payment_reversal_id UUID NOT NULL`, `original_supplier_payment_id UUID NOT NULL`, `original_supplier_payment_component_id UUID NOT NULL`, `supplier_id UUID NOT NULL`, `amount NUMERIC(24,6) NOT NULL`, `currency_code CHAR(3) NOT NULL`, `settlement_type TEXT NOT NULL` (`cash_refund` / `supplier_account_credit` / `payment_not_settled`), `returned_fund_account_id UUID NULL`, `returned_cash_session_id UUID NULL`, `idempotency_key TEXT NOT NULL`, `correlation_id UUID NOT NULL`, `created_at TIMESTAMPTZ NOT NULL`.

Claves: UNIQUE `(business_id,branch_id,id)`, `(business_id,idempotency_key)` y `(business_id,supplier_payment_reversal_id,original_supplier_payment_component_id,settlement_type)`; clave candidata `(business_id,branch_id,id,supplier_payment_reversal_id,supplier_id,currency_code)` para el ledger. FK compuestas a la reversión y al componente original; ambos deben coincidir en pago original, proveedor, moneda y sucursal. `amount > 0`; el acumulado de todas las filas de reversión por componente original no supera su importe original. `settlement_type='cash_refund'` exige exactamente uno entre `returned_fund_account_id` y `returned_cash_session_id`, y crea entrada en el ledger de fondos/caja solo al recibir efectivamente el dinero. `settlement_type='supplier_account_credit'` exige ambos campos NULL y crea un asiento positivo `payment_reversal_credit_issued` para futuras compras. `settlement_type='payment_not_settled'` exige ambos campos NULL, evidencia verificable de rechazo/no liquidación y un componente electrónico cuyo movimiento de salida no esté confirmado; el movimiento pendiente se cierra como `reversed`, sin entrada de fondos ni crédito de proveedor. CHECK valida la nulabilidad de los destinos según `settlement_type`; la exclusión entre el crédito del ledger y los movimientos de caja/fondos, que cruza tablas, se garantiza bajo bloqueo del componente en el servicio transaccional y mediante trigger diferible o validación equivalente. No se presume recepción por registrar la solicitud.

### 29.3 Integridad con aplicaciones y crédito

Las aplicaciones compensatorias se registran en `payable_applications` con `application_kind='reverse'`, `reversal_of_application_id` y `supplier_payment_reversal_id`; `amount` es positivo y el signo se deriva del tipo. El crédito excedente/anticipo original se compensa en `supplier_credit_ledger` con `entry_type='reversal'`, `source_supplier_payment_reversal_id` y `reversal_of_entry_id` al asiento original. Si el proveedor conserva el importe como crédito para compras futuras, se registra además el nuevo asiento positivo `payment_reversal_credit_issued`, ligado al componente y a la misma reversión; este nuevo crédito no es una segunda aplicación ni un reintegro en efectivo. Si el importe vuelve en dinero, se registra solo el movimiento entrante de caja/fondos. La conciliación separa la compensación de aplicaciones/créditos originales de la disposición del reintegro (dinero o crédito de proveedor); ninguna porción puede recibir ambos destinos.


## 30. Reglas físicas comunes de aprobación para compras y proveedores

La evidencia se almacena en el expediente tipado que produce el efecto, nunca en una tabla universal ni únicamente en `audit_events`. Se aplican las cinco columnas comunes `approval_policy_version_id UUID NULL`, `approval_policy_rule_id UUID NULL`, `approval_payload_hash CHAR(64) NULL`, `approval_expires_at TIMESTAMPTZ NULL` y `approval_consumed_at TIMESTAMPTZ NULL`, más actor y fecha de aprobación donde se indica:

| Entidad | Solicitante | Aprobador y fecha | Momento de consumo |
|---|---|---|---|
| `purchase_receipt_discrepancy_events` | `actor_membership_id` | `approved_by_membership_id`, `approved_at` | Al confirmar la resolución que requiera aprobación |
| `purchase_item_closures` | `closed_by_membership_id` | `approved_by_membership_id`, `approved_at` | Al cerrar el saldo pendiente |
| `purchase_returns` | `created_by_membership_id` | `approved_by_membership_id`, `approved_at` | Al despachar la devolución |
| `supplier_payments` | `created_by_membership_id` | `approved_by_membership_id`, `approved_at` | Al confirmar el pago |
| `supplier_payment_reversals` | `requested_by_membership_id` | `approved_by_membership_id`, `approved_at` | Al confirmar la reversión |

`dispatched_by_membership_id`, `confirmed_by_membership_id`, `executed_by_membership_id` y sus timestamps siguen identificando ejecución; nunca sustituyen al aprobador ni a `approved_at`. Si no se requiere aprobación, todos los campos de evidencia y aprobación permanecen NULL. Si se requiere, la versión, regla, hash, aprobador y fecha deben estar presentes; el vencimiento solo se informa cuando la regla lo establece. La aprobación se revalida contra el hash canónico y se consume una sola vez en la misma transacción que el efecto.

Las FK a versiones/reglas deben ser tenant-safe y garantizar que la regla pertenece a la versión. Las FK de solicitante/aprobador/ejecutor apuntan a membresías del mismo comercio. Los umbrales no se fijan aquí: siguen pendientes de aprobación comercial y no se deben inferir.

## 24. Cierre explícito de FK — compra, renglones, recepción, diferencias y devoluciones

Esta sección enumera las relaciones cuya estructura puede derivarse de los campos publicados en §§3–11. Especifica las columnas hijas y la tupla padre; no declara que las constraints existan físicamente. Las claves candidatas padre deben estar declaradas como PK/UNIQUE con el mismo orden de columnas. Cuando el diccionario no publica la clave padre exacta de un catálogo/actor, se deja como requisito de cierre y no se inventa.

### 24.1 Compra y renglones

| Hija | Columnas hijas | Padre y columnas referenciadas | Nulabilidad / condición |
|---|---|---|---|
| `purchases` | `(business_id,branch_id)` | `branches(business_id,id)` | NOT NULL; sucursal de referencia. |
| `purchases` | `(business_id,supplier_id)` | `suppliers(business_id,id)` | NOT NULL. |
| `purchases` | `(business_id,created_by_membership_id)` | `business_memberships(business_id,id)` | NOT NULL. |
| `purchases` | `(business_id,confirmed_by_membership_id)` | `business_memberships(business_id,id)` | NULL hasta confirmar. |
| `purchases` | `(business_id,cancelled_by_membership_id)` | `business_memberships(business_id,id)` | NULL salvo cancelación. |
| `purchase_items` | `(business_id,purchase_id)` | `purchases(business_id,id)` | NOT NULL; además se conserva la FK de cadena que valida tenant y producto: `(business_id,purchase_id,id,product_id)` → `purchase_items(business_id,purchase_id,id,product_id)` para referencias desde recepción. |
| `purchase_items` | `(business_id,product_id)` | catálogo de productos del mismo comercio | NOT NULL; la tupla exacta del catálogo debe coincidir con su diccionario físico. |
| `purchase_items` | `(business_id,product_id,presentation_id)` | `product_presentations(business_id,product_id,id)` | NULL cuando no se informa presentación; respaldada por UNIQUE `(business_id,product_id,id)`. CHECK exige coherencia entre presentación, producto y unidad base. |
| `purchase_items` | `(business_id,base_unit_id)` | catálogo de unidades del mismo comercio | NOT NULL; verificar la clave candidata exacta en el diccionario de unidades. |

La FK de cada renglón a la compra demuestra pertenencia y tenant. La FK de producto y la relación producto-presentación demuestran que los snapshots de presentación/unidad corresponden al producto; no sustituyen los CHECK de conversión y cantidades.

### 24.2 Recepción y detalle

| Hija | Columnas hijas | Padre y columnas referenciadas | Nulabilidad / condición |
|---|---|---|---|
| `purchase_receipts` | `(business_id,purchase_id)` | `purchases(business_id,id)` | NOT NULL. |
| `purchase_receipts` | `(business_id,branch_id)` | `branches(business_id,id)` | NOT NULL; la autorización para recibir en sucursal alternativa es regla de servicio, no se deduce de la FK. |
| `purchase_receipts` | `(business_id,received_by_membership_id)` | `business_memberships(business_id,id)` | NOT NULL. |
| `purchase_receipts` | `(business_id,confirmed_by_membership_id)` | `business_memberships(business_id,id)` | NULL hasta confirmar. |
| `purchase_receipts` | `(business_id,approved_by_membership_id)` | `business_memberships(business_id,id)` | NULL cuando no se exige aprobación. |
| `purchase_receipt_items` | `(business_id,purchase_id,receipt_id)` | `purchase_receipts(business_id,purchase_id,id)` | NOT NULL; acredita que la recepción pertenece a la compra redundante. |
| `purchase_receipt_items` | `(business_id,purchase_id,purchase_item_id,product_id)` | `purchase_items(business_id,purchase_id,id,product_id)` | NOT NULL; acredita renglón y producto de la misma compra. |
| `purchase_receipt_items` | `(business_id,product_id)` | catálogo de productos del mismo comercio | NOT NULL; redundante para integridad del catálogo si se mantiene la FK de cadena. |
| `purchase_receipt_items` | `(business_id,base_unit_id)` | catálogo de unidades del mismo comercio | NOT NULL. |

La clave candidata de `purchase_receipts` debe ser exactamente `UNIQUE(business_id,purchase_id,id)`; la de `purchase_items`, exactamente `UNIQUE(business_id,purchase_id,id,product_id)`. No basta una UNIQUE con distinto orden ni una clave que omita una columna de la FK.

**Sucursal receptora:** la FK `(business_id,branch_id)` valida que la sucursal exista en el comercio, pero no demuestra que sea la sucursal de la compra ni que el operador esté autorizado. La política permite sucursal alternativa autorizada. Esa decisión se valida al confirmar la recepción, con permiso y alcance vigentes; no se fuerza igualdad entre `purchase_receipts.branch_id` y `purchases.branch_id`.

### 24.3 Diferencias y eventos de resolución

| Hija | Columnas hijas | Padre y columnas referenciadas | Nulabilidad / condición |
|---|---|---|---|
| `purchase_receipt_discrepancies` | `(business_id,branch_id,receipt_id)` | `purchase_receipts(business_id,branch_id,id)` | NOT NULL; impone que la sucursal de la diferencia sea la sucursal receptora. |
| `purchase_receipt_discrepancies` | `(business_id,receipt_id,receipt_item_id)` | `purchase_receipt_items(business_id,receipt_id,id)` | NOT NULL; requiere clave candidata exacta del detalle. |
| `purchase_receipt_discrepancies` | `(business_id,detected_by_membership_id)` | `business_memberships(business_id,id)` | NOT NULL. |
| `purchase_receipt_discrepancy_events` | `(business_id,branch_id,discrepancy_id)` | `purchase_receipt_discrepancies(business_id,branch_id,id)` | NOT NULL; respaldada por UNIQUE candidata padre; impide eventos en sucursal distinta. |
| `purchase_receipt_discrepancy_events` | `(business_id,actor_membership_id)` | `business_memberships(business_id,id)` | NOT NULL. |
| `purchase_receipt_discrepancy_events` | `(business_id,approved_by_membership_id)` | `business_memberships(business_id,id)` | NULL si no hubo aprobación previa. |
| `purchase_receipt_discrepancy_events` | `(business_id,branch_id,reversal_of_event_id)` | `purchase_receipt_discrepancy_events(business_id,branch_id,id)` | NULL salvo reversión; autorreferencia tenant/sucursal. |

**Corrección de precisión:** la diferencia no almacena `purchase_item_id`; el renglón y el producto se derivan del detalle recibido. La FK `(business_id,branch_id,receipt_id)` a `purchase_receipts(business_id,branch_id,id)` fuerza igualdad de sucursal sin impedir que la recepción use una sucursal alternativa autorizada respecto de la compra. La FK del evento `(business_id,branch_id,discrepancy_id)` a `purchase_receipt_discrepancies(business_id,branch_id,id)` conserva esa misma sucursal. Así, la cadena recepción → diferencia → evento queda validada por FK, sin trigger para esta igualdad.

### 24.4 Cierres de renglón

| Hija | Columnas hijas | Padre y columnas referenciadas | Nulabilidad / condición |
|---|---|---|---|
| `purchase_item_closures` | `(business_id,purchase_id,purchase_item_id)` | `purchase_items(business_id,purchase_id,id)` | NOT NULL; requiere UNIQUE candidata padre `(business_id,purchase_id,id)`. |
| `purchase_item_closures` | `(business_id,closed_by_membership_id)` | `business_memberships(business_id,id)` | NOT NULL. |
| `purchase_item_closures` | `(business_id,approved_by_membership_id)` | `business_memberships(business_id,id)` | NULL si no requiere aprobación. |

El acumulado de cierres y recepciones es una invariante agregada protegida por bloqueo del renglón y validación transaccional; no se resuelve con una FK ni con un índice simple.

### 24.5 Devolución y detalle

| Hija | Columnas hijas | Padre y columnas referenciadas | Nulabilidad / condición |
|---|---|---|---|
| `purchase_returns` | `(business_id,branch_id)` | `branches(business_id,id)` | NOT NULL; sucursal que despacha. |
| `purchase_returns` | `(business_id,supplier_id,purchase_id)` | `purchases(business_id,supplier_id,id)` | NOT NULL; demuestra proveedor y compra coincidentes. |
| `purchase_returns` | `(business_id,created_by_membership_id)` | `business_memberships(business_id,id)` | NOT NULL. |
| `purchase_returns` | `(business_id,dispatched_by_membership_id)` | `business_memberships(business_id,id)` | NULL hasta despacho. |
| `purchase_returns` | `(business_id,approved_by_membership_id)` | `business_memberships(business_id,id)` | NULL cuando no se exige aprobación. |
| `purchase_return_items` | `(business_id,purchase_id,return_id)` | `purchase_returns(business_id,purchase_id,id)` | NOT NULL. |
| `purchase_return_items` | `(business_id,purchase_id,purchase_receipt_item_id,purchase_item_id,product_id)` | `purchase_receipt_items(business_id,purchase_id,id,purchase_item_id,product_id)` | NOT NULL; demuestra origen recibido, renglón y producto. |
| `purchase_return_items` | `(business_id,return_id,id)` | clave candidata de detalle de devolución | UNIQUE candidata padre; permite que el ledger de crédito pruebe pertenencia a la devolución. |
| `purchase_return_items` | `(business_id,product_id)` | catálogo de productos del mismo comercio | NOT NULL. |
| `purchase_return_items` | `(business_id,base_unit_id)` | catálogo de unidades del mismo comercio | NOT NULL. |

La FK de devolución a compra/proveedor no demuestra que la sucursal de despacho sea la sucursal del stock. Esa condición se valida contra el saldo físico de la sucursal y reservas, bajo bloqueo. La FK de detalle a recepción tampoco demuestra que el movimiento de inventario y el evento de costo tengan exactamente la misma sucursal: el ledger tipado debe enlazar el detalle y una constraint trigger diferible debe validar la sucursal de la cabecera y el producto/unidad/cantidad del detalle.

### 24.6 Índices hijos derivados y pendientes

Por cada FK anterior se requiere índice del lado hijo cuyo prefijo sea la tupla FK, en el mismo orden. En particular, el cierre final debe verificar al menos:

- `purchase_items(business_id,purchase_id)`;
- `purchase_receipts(business_id,purchase_id)` y `purchase_receipts(business_id,branch_id,id)`;
- `purchase_receipt_items(business_id,purchase_id,receipt_id)` y `purchase_receipt_items(business_id,purchase_id,purchase_item_id,product_id)`;
- `purchase_receipt_discrepancies(business_id,branch_id,receipt_id)` y `(business_id,receipt_id,receipt_item_id)`;
- `purchase_receipt_discrepancy_events(business_id,branch_id,discrepancy_id)`;
- `purchase_item_closures(business_id,purchase_id,purchase_item_id)`;
- `purchase_returns(business_id,supplier_id,purchase_id)`;
- `purchase_return_items(business_id,purchase_id,return_id)` y `purchase_return_items(business_id,purchase_id,purchase_receipt_item_id,purchase_item_id,product_id)`.

Los índices UNIQUE ya existentes pueden cubrir una FK únicamente cuando el prefijo y el predicado cubren todas las filas referenciables. Los índices operativos por estado/fecha no sustituyen estos índices. Los índices padre y las FK no crean automáticamente índices en la tabla hija.

### 24.7 Acciones de cierre restantes

1. Se establece UNIQUE `(business_id,branch_id,id)` en `purchase_receipts` y `purchase_receipt_discrepancies`.
2. La FK `(business_id,branch_id,receipt_id)` de diferencias a recepciones impone igualdad de sucursal; la FK `(business_id,branch_id,discrepancy_id)` de eventos conserva esa sucursal en toda la cadena.
3. Mantener la FK directa de diferencia al detalle `(business_id,receipt_id,receipt_item_id)`; eliminar `purchase_item_id` redundante y derivar renglón/producto desde el detalle.
4. Cerrar las claves candidatas de cadena restantes y derivar índices hijos definitivos con orden y predicado exactos.
5. Probar integridad, borrado, concurrencia y RLS antes de autorizar DDL.

Este cierre enumera las relaciones de la cadena principal y señala explícitamente las relaciones aún condicionadas. No convierte descripciones previas en constraints desplegadas ni autoriza generar migraciones.

## 31. Cotejo de claves candidatas con diccionarios maestros — 18/12/2026

El cotejo directo de los diccionarios maestros confirma que las siguientes claves padre existen documentalmente con estas tuplas exactas:

| Relación destino | Clave candidata declarada en el maestro | Resultado |
|---|---|---|
| branches | UNIQUE (business_id,id) | Confirmada en el diccionario core de identidad. |
| suppliers | UNIQUE (business_id,id) | Confirmada en §3 de este diccionario. |
| business_memberships | UNIQUE (business_id,id) | Confirmada en el diccionario core de identidad. |
| products | UNIQUE (business_id,id) | Confirmada en §6 del diccionario de catálogo. |
| units_of_measure | UNIQUE (business_id,id) | Confirmada en §4 del diccionario de catálogo. |
| product_presentations | UNIQUE (business_id,product_id,id) | Confirmada en §8 del diccionario de catálogo; garantiza pertenencia de la presentación al producto. |

**Corrección obligatoria de orden:** la FK de purchase_items a presentación debe escribirse como (business_id,product_id,presentation_id) → product_presentations(business_id,product_id,id). La tupla anterior (business_id,presentation_id,product_id) no coincide con el orden de la clave candidata y no es una FK válida contra esa UNIQUE. Si presentation_id es NULL, la FK compuesta se omite conforme al comportamiento MATCH SIMPLE; el CHECK de la fila debe mantener coherencia entre presentación, producto y unidad base.

Las FK tenant-safe de purchase_items a products y units_of_measure, y las referencias equivalentes de purchase_receipt_items y purchase_return_items, pueden usar (business_id,id) en sus respectivos padres. Las referencias de actores pueden usar (business_id,membership_id) → business_memberships(business_id,id).

**Diferencias de recepción:** se adopta como relación primaria (business_id,receipt_id,receipt_item_id) → purchase_receipt_items(business_id,receipt_id,id). No se requiere una FK paralela que repita purchase_item_id; el renglón de compra y el producto se derivan del detalle recibido. Si la columna purchase_item_id se conserva como snapshot redundante, su igualdad con el detalle se valida mediante constraint trigger diferible o servicio transaccional bajo bloqueo; no se declara FK a una clave padre inexistente.

**Pendientes que no quedan cerrados por este cotejo:**
- La coincidencia de branch_id de la diferencia con la sucursal de la recepción requiere clave extendida explícita o constraint trigger diferible; la FK independiente a branches solo demuestra pertenencia al tenant.
- purchase_receipt_discrepancy_events requiere UNIQUE padre (business_id,branch_id,id) en purchase_receipt_discrepancies, que debe agregarse a sus claves candidatas.
- purchase_receipt_items requiere conservar UNIQUE (business_id,receipt_id,id,purchase_item_id) solo si se decide mantener una FK compuesta que incluya el snapshot de renglón; la ruta primaria recomendada no la necesita.
- Las claves candidatas de purchases, purchase_items, purchase_receipts, purchase_receipt_items, purchase_returns y purchase_return_items enumeradas en §2.1 se mantienen sujetas a validación de coherencia con las FK finales de cadena.
- El índice del lado hijo se define por cada tupla FK final, con mismo orden y predicado; las claves padre confirmadas no crean índices hijos automáticamente.

Este cotejo cierra únicamente la existencia y orden de las claves candidatas de los seis maestros listados. No cierra las invariantes agregadas, las reglas de sucursal alternativa, las autorizaciones ni el DDL.



## 32. Integración definitiva de recepciones/devoluciones con inventario y costos — 18/12/2026

La decisión de diseño vigente se desarrolla en [CIERRE_CADENA_RECEPCIONES_DEVOLUCIONES_INVENTARIO_COSTOS_2026-12-18.md](CIERRE_CADENA_RECEPCIONES_DEVOLUCIONES_INVENTARIO_COSTOS_2026-12-18.md). Este apartado prevalece sobre las frases anteriores que dejaban abierta la elección entre FK/trigger o redundancia.

- Se mantienen las fuentes tipadas unidireccionales: movimientos y eventos de costo referencian el detalle de recepción o devolución; los detalles no guardan FK inversa a los ledgers.
- Agregar claves candidatas UNIQUE (business_id,id) a purchase_receipt_items y purchase_return_items, conservando las UNIQUE de pertenencia actuales.
- La igualdad de sucursal (resuelta desde la cabecera), producto, unidad base, signo y cantidad entre detalle, movimiento y evento se valida mediante constraint trigger diferible al COMMIT. La FK compuesta del evento al movimiento conserva tenant/sucursal/producto; el evento sigue apuntando al movimiento, nunca al revés.
- Por detalle positivo confirmado debe existir exactamente un movimiento y un evento de costo correlacionados; ausencia, duplicación o divergencia rechaza la transacción. Los detalles con cantidad cero/rechazada no generan efectos.
- La recepción en sucursal alternativa autorizada respecto de la compra sigue permitida; movimiento y evento deben usar la sucursal receptora.
- La devolución despachada genera salida física y evento de costo atómicos; su efecto financiero continúa separado.

La decisión es documental. No existen aún constraints, triggers ni índices desplegados; M06 continúa bloqueado.



## 33. Tuplas FK exactas hacia inventario/costos y soporte — 18/12/2026

El manifiesto exacto vigente es [MANIFIESTO_FK_INDICES_CADENA_RECEPCIONES_DEVOLUCIONES_INVENTARIO_COSTOS_2026-12-18.md](MANIFIESTO_FK_INDICES_CADENA_RECEPCIONES_DEVOLUCIONES_INVENTARIO_COSTOS_2026-12-18.md). Se ratifica que los detalles requieren claves candidatas adicionales UNIQUE (business_id,id), sin sustituir sus UNIQUE actuales de pertenencia:

- purchase_receipt_items(business_id,id).
- purchase_return_items(business_id,id).

Las FK fuente desde inventory_movements y product_cost_events usan exactamente (business_id,purchase_receipt_item_id) o (business_id,purchase_return_item_id), según tipo, hacia (business_id,id) del detalle correspondiente. Los índices UNIQUE parciales hijos y sus predicados se enumeran en el manifiesto. La igualdad de sucursal/producto/unidad/cantidad no se atribuye a estas FK: se valida con trigger diferible, resolviendo sucursal desde la cabecera.

## 34. Cierre de elegibilidad de stock, estado de devolución y locks — 18/12/2026

Se adopta el cierre del diseño diferible: products.tracks_stock=false permite registrar recepción y snapshot de costo, pero no genera inventory_movements, product_cost_events ni actualiza saldos/proyección de inventario/costo. En v1 no se admite devolución física a proveedor para esos productos porque no existe saldo controlado para validar despacho. Cantidad aceptada cero tampoco genera ledgers.

El catálogo de purchase_returns.status queda concretado como draft, dispatched y cancelled. dispatched es el estado físico final e irreversible; requiere dispatched_at y dispatched_by_membership_id. La aprobación previa se exige condicionalmente por la política, no como estado adicional. cancelled solo puede originarse desde draft. Los efectos despachados no se editan ni borran; se compensan mediante documentos correctivos.

Los detalles completos de las reglas, pruebas y claves de lock están en DISENO_CONSTRAINT_TRIGGER_DIFERIBLE_CADENA_RECEPCIONES_DEVOLUCIONES_INVENTARIO_COSTOS_2026-12-18.md. La valuación monetaria de la devolución sigue pendiente por separado.