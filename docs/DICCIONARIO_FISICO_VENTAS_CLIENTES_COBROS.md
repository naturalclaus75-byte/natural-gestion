# Diccionario físico — ventas, clientes, cobros y cuentas corrientes

**Estado:** especificación física preliminar para revisión; no es DDL ejecutable ni implementación.
**Dependencias:** `MODELO_DE_DATOS.md`, `MATRIZ_ENTIDADES_POSTGRESQL.md`, `INVENTARIO_FISICO_Y_PERFILES_RLS.md`, `DICCIONARIO_FISICO_INVENTARIO_MOVIMIENTOS.md`, `DICCIONARIO_FISICO_CATALOGO_PRECIOS_COSTOS.md`, `DICCIONARIO_FISICO_COMPRAS_PROVEEDORES_RECEPCIONES.md`, diccionarios de identidad/tenant y seguridad.
**Alcance:** documentos de venta, renglones y snapshots, obligaciones de clientes, cobros y componentes, aplicaciones, créditos a favor, devoluciones, límites y vencimientos, promesas de pago, estado de cuenta y contratos con inventario, caja, Club y operación offline.
**Fuera de alcance:** comprobantes fiscales/ARCA, facturación electrónica, conciliación bancaria automatizada, liquidación completa de tarjetas/billeteras, integración concreta de WhatsApp, implementación del catálogo público y reglas físicas del Club de Beneficios.

## 1. Principios y separación de procesos

1. La venta, la obligación financiera, el cobro, la aplicación del cobro, el movimiento de inventario, el movimiento de caja y el movimiento de puntos son hechos relacionados, pero independientes.
2. La venta confirmada conserva el documento comercial y sus snapshots. Su confirmación genera los efectos de inventario y costo que correspondan en la misma transacción lógica; no implica que esté cobrada.
3. Toda venta nominativa confirmada origina una obligación/documento de cuenta corriente, incluso si se cancela íntegramente en el acto. Una venta mostrador sin cliente no crea una cuenta corriente nominativa. Los cobros y créditos reducen obligaciones mediante aplicaciones explícitas.
4. Un cobro es un hecho financiero independiente. Puede aplicarse a una o varias obligaciones del mismo cliente y comercio; una obligación puede recibir varios cobros parciales, incluso desde sucursales distintas.
5. Los importes no aplicados de un cobro solo se convierten en crédito a favor mediante un evento explícito. El crédito no es dinero en caja pendiente de contabilizar ni un saldo editable.
6. La cuenta corriente del cliente es única por comercio y cliente, compartida entre sucursales. Cada documento conserva la sucursal de origen; cada cobro, devolución y aplicación conserva sus sucursales de origen/ejecución.
7. Las devoluciones comerciales y su recepción física son procesos relacionados pero distintos. El inventario solo aumenta al confirmar recepción física; el crédito a favor se reconoce por el importe aprobado de la devolución, no por una salida de caja.
8. La exposición crediticia, la deuda vencida y las excepciones se evalúan sobre el conjunto de sucursales del comercio, con validación transaccional server-side.
9. Las entidades históricas y los asientos confirmados son append-only. Las correcciones se representan mediante anulaciones o eventos compensatorios vinculados al original.
10. El servidor es autoridad de permisos, hora de confirmación, secuencias, idempotencia, concurrencia, redondeos y saldos. El cliente no puede imponer estados ni saldos.
11. La primera versión solo genera documentos internos de gestión, no comprobantes fiscales.
12. La operación offline inicial permite registrar ventas y cobros asociados a ventas; anticipos, créditos, aplicaciones de créditos, devoluciones, promesas y excepciones de crédito requieren conexión y validación online.

## 2. Convenciones y reglas comunes

- UUID como identificador; `TIMESTAMPTZ` UTC para instantes. Fechas comerciales se interpretan en la zona horaria del comercio.
- Todas las entidades tenant-scoped llevan `business_id`; las relaciones entre entidades del mismo comercio usan FK compuestas `(business_id,id)`.
- Las entidades originadas o ejecutadas en una sucursal llevan `branch_id` y FK compuesta a `branches(business_id,id)`. La cuenta corriente es consolidada, pero RLS y permisos conservan el alcance de cada sucursal involucrada.
- Cantidades en unidad base con precisión compatible con catálogo e inventario; importes con `NUMERIC`, nunca `REAL` ni `DOUBLE PRECISION`.
- Se aplica la regla monetaria vigente del comercio y moneda funcional: ARS redondeo comercial al múltiplo de $0,50 más cercano, empate hacia arriba; cálculos intermedios conservan precisión suficiente.
- La moneda funcional del comercio se snapshottea en cada documento. V1 no admite operaciones multimoneda dentro del mismo comercio.
- Los snapshots de nombre/código/unidad/precio/costo/impuestos/descuentos no se actualizan al cambiar el catálogo o las políticas.
- Todas las operaciones confirmables tienen clave de idempotencia única por comercio y correlación de efectos.
- Las tablas H no admiten UPDATE/DELETE desde runtime. Las cabeceras editables solo pueden modificarse antes de confirmar, con control de versión y auditoría.
- Los servicios derivan tenant, usuario, membresía y sucursal del contexto autenticado; no confían en identificadores de autorización enviados por el cliente.

### 2.1 Claves candidatas y FK compuestas obligatorias

Las siguientes claves UNIQUE adicionales habilitan las FK compuestas de este dominio; no reemplazan la PK `id`:

- `sales`: `(business_id,branch_id,id)`, `(business_id,branch_id,client_id,id)` y `(business_id,client_id,id)` para referencias de crédito/Club que deben validar titular sin depender de la sucursal.
- `sale_items`: `(business_id,branch_id,sale_id,id)`, `(business_id,sale_id,id)` y `(business_id,branch_id,sale_id,id,product_id)` para validar producto y renglón en las FK fuente.

- `receivables`: `(business_id,branch_id,id,client_id)` y `(business_id,client_id,id)`.
- `receivable_payments`: `(business_id,branch_id,id,client_id)`.
- `payment_components`: `(business_id,branch_id,id)`.
- `sale_payment_components`: `(business_id,branch_id,id)`, `(business_id,branch_id,sale_id,id)` y `(business_id,branch_id,sale_id,component_sequence,id)`.
- `sale_fulfillment_events`: `(business_id,branch_id,id)`, `(business_id,branch_id,sale_id,sale_item_id,id)` y `(business_id,branch_id,sale_id,sale_item_id,event_sequence,id)`.
- `receivable_applications`: `(business_id,client_id,id)` y `(business_id,payment_branch_id,payment_id,sale_id,id)` para identificar la aplicación de un cobro posterior atribuible a la venta.
- `customer_credit_ledger`: `(business_id,client_id,id)`.
- `sale_returns`: `(business_id,branch_id,id)`, `(business_id,id,original_sale_id)` y `(business_id,client_id,id)` para créditos nominativos.
- `sale_reversals`: `(business_id,branch_id,id)`, `(business_id,branch_id,id,original_sale_id)`, `(business_id,branch_id,id,original_sale_id,client_id)` y `(business_id,client_id,id)`.
- `sale_reversal_items`: `(business_id,branch_id,id)`, `(business_id,sale_reversal_id,original_sale_item_id,id)` y `(business_id,branch_id,id,product_id)`.
- `sale_reversal_refund_components`: `(business_id,branch_id,id)` y `(business_id,sale_reversal_id,refund_sequence,id)`.
- `sale_return_items`: `(business_id,branch_id,id)` y `(business_id,sale_return_id,original_sale_id,id)`.
- `payment_promises`: `(business_id,client_id,id)`.
- `cash_sessions`: `(business_id,branch_id,cash_register_id,id)`, para validar caja/sesión como una única relación.

FK de compatibilidad obligatorias:
- Obligación → venta: `(business_id,branch_id,client_id,sale_id)` referencia `sales(business_id,branch_id,client_id,id)`.
- Componente → cobro: `(business_id,branch_id,payment_id)` referencia `receivable_payments(business_id,branch_id,id)`.
- Aplicación → cobro y obligación: cada FK incluye `business_id`, la sucursal correspondiente y `client_id`; ambas deben resolver al mismo cliente.
- Ledger de crédito → cliente, cobro, devolución, venta, obligación y asientos fuente: las FK incluyen `business_id,client_id`; ventas y devoluciones exponen claves candidatas `(business_id,client_id,id)` para estas referencias nominativas.
- Promesa → cliente y asociación promesa/obligación: las FK incluyen `business_id,client_id`.
- Detalle de devolución → cabecera, venta original y renglón original: las FK compuestas aseguran que el renglón pertenece a la venta de la cabecera.
- Snapshot de impuestos/descuentos → renglón de la misma venta y sucursal.

Cuando una FK involucre columnas nullable (por ejemplo, cliente de venta mostrador), no se confiará en el comportamiento por defecto de NULL para probar igualdad. La devolución debe validar que el cliente coincide exactamente con el original, incluso cuando ambos son NULL, mediante constraint trigger diferible o validación transaccional obligatoria.

## 3. Clientes — entidad existente `clients`

**Ámbito:** T. La ficha del cliente es compartida por todas las sucursales del comercio y ya está inventariada en la matriz principal; este documento no crea una segunda entidad de clientes.

Campos funcionales relevantes:
- Identificador interno y `business_id`.
- Nombre/razón social, identificadores comerciales si se habilitan, teléfonos, correo, dirección y observaciones.
- Estado activo/inactivo y marcas de creación/actualización/baja lógica.
- Datos de contacto normalizados para búsqueda y detección de duplicados, sin imponer unicidad global de teléfono/correo cuando varias personas puedan compartirlos.
- No guardar datos sensibles innecesarios ni duplicar credenciales, tokens o secretos en la ficha.

Reglas:
- La ficha no tiene `branch_id`; la sucursal se registra en cada operación.
- La desactivación impide nuevas operaciones que requieran un cliente activo, pero no elimina ventas, cobros, devoluciones ni saldos históricos.
- La fusión de duplicados, si se habilita, será operación administrativa auditada con redirección histórica; no se cambiarán los titulares de documentos financieros confirmados de manera silenciosa.
- Acceso a datos de contacto y exportación exige permisos diferenciados y auditoría de accesos sensibles.

## 4. Documento de venta — `sales`

**Ámbito:** B/H. Cabecera de documento comercial perteneciente a una sola sucursal.

Campos:
- `id UUID PK`, `business_id UUID NOT NULL`, `branch_id UUID NOT NULL`.
- `sale_number BIGINT NOT NULL`: identificador visible, secuenciado por servidor dentro del ámbito definido para la sucursal.
- `document_type TEXT NOT NULL`: tipo interno controlado; nunca se presenta como comprobante fiscal.
- `client_id UUID NULL`: cliente opcional; venta mostrador sin cliente permitido.
- `cash_register_id UUID NULL`, `cash_session_id UUID NULL`: caja/sesión si corresponde al flujo. Ambos son NULL juntos o NOT NULL juntos; si existen, identifican una sesión de esa caja, sucursal y comercio.
- `status TEXT NOT NULL`: estados de borrador y confirmación definidos por backend; una venta confirmada no vuelve a borrador.
- `currency_code TEXT NOT NULL`, `currency_scale SMALLINT NOT NULL`.
- `subtotal_amount NUMERIC(24,6) NOT NULL`, `line_discount_total NUMERIC(24,6) NOT NULL`, `general_discount_total NUMERIC(24,6) NOT NULL`, `tax_total NUMERIC(24,6) NOT NULL`, `total_amount NUMERIC(24,6) NOT NULL`.
- `price_list_id UUID NULL`, `price_list_version_id UUID NULL`: versión aplicada, cuando corresponda.
- `sold_at TIMESTAMPTZ NOT NULL`, `recorded_at TIMESTAMPTZ NULL`, `confirmed_at TIMESTAMPTZ NULL`.
- `created_by_membership_id UUID NOT NULL`, `confirmed_by_membership_id UUID NULL`.
- `idempotency_key TEXT NOT NULL`, `correlation_id UUID NOT NULL`, `row_version BIGINT NOT NULL`.
- `offline_origin BOOLEAN NOT NULL`, `device_registration_id UUID NULL`, `device_occurred_at TIMESTAMPTZ NULL`, `local_sequence BIGINT NULL`, `offline_policy_version TEXT NULL`, `stock_snapshot_at TIMESTAMPTZ NULL`.
- `notes TEXT NULL`, `created_at TIMESTAMPTZ NOT NULL`, `updated_at TIMESTAMPTZ NOT NULL`.

Restricciones y reglas:
- PK `id`; UNIQUE `(business_id,id)`; UNIQUE `(business_id,branch_id,sale_number)`; UNIQUE `(business_id,idempotency_key)`.
- FK tenant-safe a sucursal, cliente, caja/sesión y membresías; cliente, si existe, debe pertenecer al mismo comercio.
- FK compuesta a `cash_sessions(business_id,branch_id,cash_register_id,id)` asegura que caja y sesión corresponden a la misma sucursal/comercio. CHECK exige nulidad conjunta de caja/sesión; la sesión debe estar abierta/confirmada al momento del efecto financiero.
- CHECK importes no negativos donde corresponda; totales y consistencia de componentes se validan en servicio transaccional.
- `sale_number` lo asigna el servidor al confirmar; borradores no consumen numeración definitiva.
- La venta confirmada es inmutable en sus datos económicos. Una corrección requiere anulación/reversión autorizada o devolución vinculada.
- La venta pertenece a una sucursal; los cobros posteriores pueden originarse en otra sucursal autorizada del mismo comercio.
- La confirmación genera, en una única transacción lógica, documento, obligación, movimientos de inventario/costo para renglones con stock, aplicaciones de cobros iniciales, efectos de caja cuando corresponda y puntos del Club según las reglas vigentes.
- La venta sin cliente puede cobrarse normalmente; no genera cuenta corriente nominativa ni puede usar anticipos/créditos de cliente.
- Una venta a crédito o parcialmente financiada requiere cliente y evaluación de crédito. Una venta íntegramente de contado no queda bloqueada por deuda vencida previa.
- Los documentos internos deben identificarse claramente como no fiscales.

## 5. Renglones de venta — `sale_items`

**Ámbito:** B/H. Snapshot de cada producto o servicio vendido.

Campos:
- `id UUID PK`, `business_id UUID NOT NULL`, `branch_id UUID NOT NULL`, `sale_id UUID NOT NULL`.
- `line_number INTEGER NOT NULL`, `product_id UUID NOT NULL`, `presentation_id UUID NULL`.
- `item_name_snapshot TEXT NOT NULL`, `sku_snapshot TEXT NULL`, `barcode_snapshot TEXT NULL`.
- `base_unit_id UUID NULL`, `unit_name_snapshot TEXT NULL`, `unit_symbol_snapshot TEXT NULL`.
- `quantity NUMERIC(24,9) NOT NULL`, `quantity_base NUMERIC(24,9) NOT NULL`, `conversion_factor_snapshot NUMERIC(24,12) NULL`.
- `unit_price NUMERIC(24,8) NOT NULL`, `unit_cost_snapshot NUMERIC(24,8) NULL`, `price_list_version_id UUID NULL`.
- `gross_amount NUMERIC(24,6) NOT NULL`, `line_discount_amount NUMERIC(24,6) NOT NULL`, `general_discount_allocation NUMERIC(24,6) NOT NULL`, `taxable_base NUMERIC(24,6) NOT NULL`, `tax_amount NUMERIC(24,6) NOT NULL`, `line_total NUMERIC(24,6) NOT NULL`.
- `tracks_stock_snapshot BOOLEAN NOT NULL`, `created_at TIMESTAMPTZ NOT NULL`.

Restricciones y reglas:
- UNIQUE `(business_id,sale_id,line_number)`; FK compuestas a venta, producto, presentación y unidad.
- La presentación debe corresponder al producto y al comercio; el factor de conversión queda snapshotteado.
- `quantity > 0`, `quantity_base > 0`; importes y precios no negativos salvo documentos de ajuste expresamente tipificados.
- Un producto con `tracks_stock=false` no genera movimiento de stock. No se incorpora un catálogo de servicios/conceptos en este diccionario.
- No recalcular snapshots por cambios posteriores de precio, costo, presentación, impuestos o catálogo.
- Descuento general distribuido por mayores restos en unidades de redondeo de la moneda, con orden original de renglones para desempates. La suma de asignaciones debe coincidir exactamente con el descuento general de cabecera.
- Impuestos y bases son informativos/administrativos en v1; conservar categoría, tasa y condición aplicadas como snapshots cuando se utilicen.

## 6. Snapshots fiscales/administrativos y descuentos

Para soportar múltiples tasas/categorías por documento sin codificar reglas tributarias:
- `sale_item_tax_snapshots` — ámbito B/H: `id`, `business_id`, `branch_id`, `sale_id`, `sale_item_id`, `tax_category_code_snapshot`, `rate_snapshot`, `taxable_base`, `tax_amount`, `rule_version_snapshot`, `created_at`. FK compuestas a venta y renglón; importes conciliados con el renglón. No representa liquidación fiscal ni comprobante ARCA.
- `sale_discount_allocations` — ámbito B/H: `id`, `business_id`, `branch_id`, `sale_id`, `sale_item_id`, `discount_type`, `discount_amount`, `allocation_order`, `created_at`. Guarda asignación del descuento general por renglón y descuento de línea si se requiere auditoría desglosada.
- Las tablas son snapshots inmutables al confirmar. No duplicar la misma asignación simultáneamente en cabecera y renglón sin definir cuál es el campo derivado y cuál es el asiento auditable.

## 7. Obligación por venta — `receivables`

**Ámbito:** B/H. Una obligación por venta/documento, con sucursal de origen; la consulta consolidada se realiza por cliente/comercio.

Campos:
- `id UUID PK`, `business_id UUID NOT NULL`, `branch_id UUID NOT NULL`, `client_id UUID NOT NULL`, `sale_id UUID NOT NULL`.
- `original_amount NUMERIC(24,6) NOT NULL`, `currency_code TEXT NOT NULL`.
- `issue_date DATE NOT NULL`, `due_date DATE NOT NULL`.
- `credit_term_days_snapshot INTEGER NOT NULL`, `grace_days_snapshot INTEGER NOT NULL`, `timezone_snapshot TEXT NOT NULL`.
- `effective_term_source TEXT NOT NULL`: `business_default` o `client_override`.
- `overdue_from_date DATE NOT NULL`: primer día calendario en que la deuda se considera vencida y bloquea crédito, calculado como fecha de vencimiento + días corridos de gracia + 1.
- `status_projection TEXT NOT NULL`: estado derivado de saldo y vencimiento, no editable por usuario.
- `created_at TIMESTAMPTZ NOT NULL`, `confirmed_at TIMESTAMPTZ NOT NULL`.

Restricciones y reglas:
- UNIQUE `(business_id,id)`; UNIQUE `(business_id,sale_id)` cuando exista obligación.
- FK tenant-safe a sucursal, cliente y venta; cliente de la obligación debe coincidir con el cliente snapshot de la venta.
- Una venta financiada requiere cliente. Una venta pagada íntegramente al confirmar puede conservar obligación con saldo cero para mantener el ciclo documental uniforme.
- `original_amount` es el total exigible snapshot de la venta, no un saldo editable. El saldo pendiente se deriva de aplicaciones de cobros y créditos válidos y sus reversiones.
- El vencimiento y los días de plazo/gracia quedan fijados en la obligación; cambios posteriores de configuración no reescriben obligaciones existentes.
- El saldo vencido se determina con `overdue_from_date` y zona horaria snapshot. La deuda pasa a vencida al finalizar el último día de gracia; el bloqueo de nuevas ventas a crédito comienza desde el día calendario siguiente.
- La cuenta corriente es consolidada por `(business_id,client_id)`; el detalle conserva `branch_id` de origen.
- No se crea obligación nominativa para ventas sin cliente. Toda venta nominativa confirmada conserva una obligación por el total original, incluso si los cobros iniciales dejan saldo cero.

## 8. Cobros — `receivable_payments`

**Ámbito:** B/H. Hecho financiero independiente recibido en una sucursal.

Campos:
- `id UUID PK`, `business_id UUID NOT NULL`, `branch_id UUID NOT NULL`, `client_id UUID NOT NULL`.
- `payment_number BIGINT NOT NULL`, `amount NUMERIC(24,6) NOT NULL`, `currency_code TEXT NOT NULL`.
- `received_at TIMESTAMPTZ NOT NULL`, `recorded_at TIMESTAMPTZ NOT NULL`.
- `status TEXT NOT NULL`: `confirmed`, `reversed` como estado derivado/eventual; asiento original inmutable.
- `cash_register_id UUID NULL`, `cash_session_id UUID NULL`.
- `reference_text TEXT NULL`, `notes TEXT NULL`.
- `created_by_membership_id UUID NOT NULL`, `confirmed_by_membership_id UUID NULL`.
- `idempotency_key TEXT NOT NULL`, `correlation_id UUID NOT NULL`.
- `offline_origin BOOLEAN NOT NULL`, `device_registration_id UUID NULL`, `device_occurred_at TIMESTAMPTZ NULL`, `local_sequence BIGINT NULL`.
- `created_at TIMESTAMPTZ NOT NULL`.

Restricciones y reglas:
- UNIQUE `(business_id,id)`, `(business_id,idempotency_key)`, `(business_id,branch_id,payment_number)`.
- FK tenant-safe a cliente, sucursal, caja/sesión y membresía.
- CHECK `amount > 0`; moneda igual a la moneda funcional del comercio en v1.
- Un cobro puede aplicarse a varias obligaciones del mismo cliente/comercio; no se vincula exclusivamente a una venta.
- La sucursal del cobro es la sucursal receptora y no modifica la sucursal de origen de la obligación.
- Cobros offline solo pueden asociarse a ventas/cuentas conocidas y a una sesión de caja ya abierta/confirmada cuando el flujo lo requiera. La aceptación final y efectos financieros se procesan server-side.
- Un cobro confirmado no se edita ni elimina; su reversión requiere permiso, motivo y asiento compensatorio.

## 9. Componentes de cobro — `payment_components`

**Ámbito:** B/H. Distribución del importe de un cobro por medio de pago.

Campos:
- `id UUID PK`, `business_id UUID NOT NULL`, `branch_id UUID NOT NULL`, `payment_id UUID NOT NULL`.
- `payment_method_id UUID NOT NULL`, `method_name_snapshot TEXT NOT NULL`, `method_type_snapshot TEXT NOT NULL`.
- `amount NUMERIC(24,6) NOT NULL`, `external_reference TEXT NULL`.
- No almacena FK inversas a `cash_movements` ni `fund_movements`. El ledger correspondiente referencia este componente como fuente; el movimiento de fondos conserva la cuenta seleccionada.
- `created_at TIMESTAMPTZ NOT NULL`.

Restricciones y reglas:
- FK compuesta `(business_id,branch_id,payment_id)` a `receivable_payments(business_id,branch_id,id)`; FK a `branch_payment_methods` por comercio, sucursal y medio habilitado.
- CHECK `amount > 0`.
- La suma de componentes debe ser exactamente igual al total del cobro, validada dentro de la misma transacción.
- Cada componente conserva snapshot del medio y condiciones aplicadas aunque luego se deshabilite o modifique el catálogo.
- El medio determina si el componente produce movimiento de efectivo, movimiento de fondos/clearing o queda pendiente sin movimiento confirmado inmediato. Si produce efecto inmediato, se genera exactamente un movimiento fuente; no puede producir ambos.
- Si el medio no produce movimiento inmediato (p. ej. partida pendiente de liquidación), se conserva estado/partida pendiente según el contrato de caja; no se inventa acreditación bancaria.
- No se crean movimientos duplicados a nivel de cabecera y componente.
- Los medios deben estar habilitados para la sucursal receptora al confirmar, salvo excepción autorizada explícita.
- La tabla se reserva a cobros de clientes. Pagos a proveedores utilizan `supplier_payment_components`; no se reutiliza una tabla polimórfica. `cash_movements`/`fund_movements` guardan la referencia canónica al componente, con unicidad parcial por fuente. La exclusión entre ambos ledgers se verifica dentro de la misma transacción.

## 10. Aplicaciones de cobros — `receivable_applications`

**Ámbito:** B/H. Asignación total/parcial de un cobro a una obligación.

Campos:
- `id UUID PK`, `business_id UUID NOT NULL`.
- `payment_branch_id UUID NOT NULL`, `receivable_branch_id UUID NOT NULL`.
- `application_source_type TEXT NOT NULL` (`receivable_payment`/`sale_payment_component`), `payment_id UUID NULL`, `sale_payment_component_id UUID NULL`, `sale_id UUID NOT NULL`, `receivable_id UUID NOT NULL`, `client_id UUID NOT NULL`.
- `amount NUMERIC(24,6) NOT NULL`, `applied_at TIMESTAMPTZ NOT NULL`.
- `idempotency_key TEXT NOT NULL`, `correlation_id UUID NOT NULL`.
- `created_by_membership_id UUID NOT NULL`, `application_kind TEXT NOT NULL` (`apply`/`reverse`), `reversal_of_application_id UUID NULL`, `sale_reversal_id UUID NULL`, `created_at TIMESTAMPTZ NOT NULL`.

Restricciones y reglas:
- FK compuestas: `(business_id,payment_branch_id,payment_id,client_id)` al cobro posterior o `(business_id,payment_branch_id,sale_id,sale_payment_component_id)` al componente de cobro inicial, según `application_source_type`; `(business_id,receivable_branch_id,receivable_id,client_id)` a la obligación. CHECK/XOR exige exactamente la fuente correspondiente; ambas sucursales y la membresía se validan en el mismo comercio. Para `sale_payment_component`, la venta del componente debe ser la venta de la obligación.
- UNIQUE `(business_id,idempotency_key)`; FK autorreferente `(business_id,client_id,reversal_of_application_id)` a la aplicación original. La aplicación debe tener clave candidata `(business_id,client_id,id)`.
- CHECK `amount > 0`; `application_kind='apply'` exige `reversal_of_application_id` y `sale_reversal_id` NULL; `application_kind='reverse'` exige ambos vínculos al asiento original y al expediente de cancelación, conserva el mismo pago/obligación/cliente y se interpreta con signo opuesto al original. La cantidad siempre se almacena positiva; el signo económico deriva del tipo. No se permite revertir una reversión.
- La suma aplicada neta y las reversiones acumuladas no pueden superar el importe disponible del cobro ni el saldo pendiente de la obligación. Se validan bajo locks de ambos extremos.
- Un cobro puede aplicarse a varias obligaciones; una obligación puede recibir varios cobros y aplicaciones.
- La aplicación puede cruzar sucursales dentro del mismo comercio, siempre que el usuario tenga permiso y alcance sobre ambas sucursales involucradas o permiso consolidado específico.
- Las aplicaciones y actualizaciones de proyecciones se ejecutan en transacción con bloqueos/versiones para impedir doble aplicación y sobregiro.
- El importe no aplicado no se transforma automáticamente en crédito sin evento explícito en el ledger de cliente.

## 11. Ledger de anticipos y créditos de cliente — `customer_credit_ledger`

**Ámbito:** H/B con saldo consolidado T por cliente. Libro append-only de créditos y aplicaciones, con sucursal de origen/ejecución.

Campos:
- `id UUID PK`, `business_id UUID NOT NULL`, `client_id UUID NOT NULL`.
- `origin_branch_id UUID NULL`, `operation_branch_id UUID NULL`.
- `event_type TEXT NOT NULL`: `advance_created`, `payment_excess_credited`, `return_credit_issued`, `sale_cancellation_credit_issued`, `credit_applied`, `credit_application_reversed`, `credit_reversed`, `adjustment_authorized`.
- `amount_delta NUMERIC(24,6) NOT NULL`, `currency_code TEXT NOT NULL`.
- `source_payment_id UUID NULL`, `source_return_id UUID NULL`, `source_sale_id UUID NULL`, `source_sale_reversal_id UUID NULL`, `target_receivable_id UUID NULL`.
- `source_credit_entry_id UUID NULL`, `reversal_of_entry_id UUID NULL`.
- `occurred_at TIMESTAMPTZ NOT NULL`, `recorded_at TIMESTAMPTZ NOT NULL`.
- `created_by_membership_id UUID NULL`, `reason_code TEXT NULL`, `notes TEXT NULL`.
- `idempotency_key TEXT NOT NULL`, `correlation_id UUID NOT NULL`.

Restricciones y reglas:
- UNIQUE `(business_id,id)`, UNIQUE `(business_id,idempotency_key)`.
- FK compuestas a cliente, sucursales y membresía. Las referencias `source_payment_id`, `source_return_id`, `source_sale_id`, `source_sale_reversal_id`, `target_receivable_id`, `source_credit_entry_id` y `reversal_of_entry_id` incluyen `(business_id,client_id)` para impedir que un asiento cruce titular. La devolución y la venta origen deben coincidir además entre sí.
- Signo controlado por tipo de evento mediante CHECK; cada `event_type` admite una combinación definida de referencias de origen/destino. La coherencia entre devolución y venta original, y que `source_credit_entry_id` apunte a un crédito elegible, requiere constraint trigger/servicio transaccional. Reversiones son eventos opuestos enlazados al asiento original.
- Los créditos solo pertenecen al mismo cliente y comercio; no se transfieren, no se reembolsan en efectivo ni generan salida de caja.
- El crédito originado por una devolución se utiliza exclusivamente en compras futuras del mismo cliente/comercio.
- Un excedente de cobro se registra como crédito explícito después de aplicar el importe elegido a obligaciones; no debe quedar simultáneamente como importe disponible del pago y como crédito.
- La aplicación de crédito se limita al menor valor entre crédito disponible y saldo pendiente del documento. El remanente sigue disponible.
- No se permite sobregiro ni doble consumo. La aplicación y el ledger se confirman atómicamente con bloqueo/versionado de saldo.
- El saldo se deriva del ledger; cualquier proyección es reconciliable y no editable.
- No hay anticipos, créditos ni aplicaciones de crédito offline en v1.

## 12. Devoluciones de ventas — `sale_returns`

**Ámbito:** B/H. Documento de devolución parcial o total, vinculado a venta original.

Campos:
- `id UUID PK`, `business_id UUID NOT NULL`, `branch_id UUID NOT NULL`.
- `return_number BIGINT NOT NULL`, `original_sale_id UUID NOT NULL`, `client_id UUID NULL`.
- `status TEXT NOT NULL`: borrador, confirmada, anulada/revertida según transición controlada.
- `reason_code TEXT NOT NULL`, `reason_description TEXT NULL`.
- `recognized_credit_amount NUMERIC(24,6) NOT NULL`, `currency_code TEXT NOT NULL`.
- `received_at TIMESTAMPTZ NULL`, `confirmed_at TIMESTAMPTZ NULL`.
- `created_by_membership_id UUID NOT NULL`, `confirmed_by_membership_id UUID NULL`.
- `idempotency_key TEXT NOT NULL`, `correlation_id UUID NOT NULL`, `created_at TIMESTAMPTZ NOT NULL`.

Restricciones y reglas:
- UNIQUE `(business_id,id)`, `(business_id,idempotency_key)`, `(business_id,branch_id,return_number)`.
- FK tenant-safe a sucursal, venta y membresías. El `client_id` de la devolución debe coincidir exactamente con el de la venta, incluyendo NULL; implementar comparación NULL-safe mediante constraint trigger diferible/validación transaccional, porque una FK compuesta ordinaria no prueba igualdad cuando una de las columnas es NULL. Una venta sin cliente solo admite devolución sin crédito nominativo.
- La sucursal receptora puede ser distinta de la sucursal de venta; ambas quedan registradas.
- El importe reconocido se acredita íntegramente al cliente como crédito para futuras compras dentro del mismo comercio. No se devuelve dinero en efectivo ni por el medio original.
- La devolución comercial y la recepción física de mercadería son eventos separados. El crédito puede reconocerse según la devolución aprobada, mientras el ingreso de stock ocurre solo cuando la mercadería es recibida físicamente.
- Una devolución confirmada no se edita ni elimina; correcciones mediante reversión auditada e idempotente.

## 13. Detalle de devoluciones — `sale_return_items`

**Ámbito:** B/H. Detalle de cantidad e importe devueltos por renglón original.

Campos:
- `id UUID PK`, `business_id UUID NOT NULL`, `branch_id UUID NOT NULL`, `sale_return_id UUID NOT NULL`.
- `original_sale_id UUID NOT NULL`, `original_sale_item_id UUID NOT NULL`, `line_number INTEGER NOT NULL`.
- `quantity_returned NUMERIC(24,9) NOT NULL`, `quantity_base NUMERIC(24,9) NOT NULL`.
- `unit_price_snapshot NUMERIC(24,8) NOT NULL`, `discount_snapshot NUMERIC(24,6) NOT NULL`, `tax_snapshot NUMERIC(24,6) NOT NULL`.
- `recognized_credit_amount NUMERIC(24,6) NOT NULL`.
- `stock_disposition TEXT NOT NULL`: `expected_return`, `received_usable`, `received_damaged`, `not_returned_to_stock`.
- `created_at TIMESTAMPTZ NOT NULL`.

Restricciones y reglas:
- FK compuestas a la devolución y al renglón original; además, la venta indicada en el detalle debe coincidir con `original_sale_id` de la cabecera. No basta validar por separado que existen una devolución, una venta y un renglón.
- CHECK cantidades positivas e importes no negativos.
- La suma de cantidad devuelta confirmada, incluida la nueva operación, nunca puede superar cantidad vendida menos devoluciones previas netas de reversiones.
- La devolución puede ser parcial por documento y por renglón.
- La mercadería vuelve al stock solo al confirmar recepción física usable en sucursal receptora. Mercadería dañada o no retornada no incrementa stock.
- El movimiento de inventario y evento de costo se vinculan al renglón devuelto; no se modifica la venta ni el costo histórico original.
- El crédito se calcula con los snapshots del documento original y el importe reconocido aprobado; ajustes manuales requieren permiso, motivo y auditoría.
- La reversión de puntos del Club se vincula a venta/renglones y devolución; el diccionario físico del Club definirá lotes y compensaciones.

## 14. Recepción física de devoluciones de clientes

El registro de devolución no es prueba de que la mercadería volvió al local. Se requiere un evento de recepción física vinculado a cada renglón que retorna:
- `sale_return_receipts` — ámbito B/H: `id`, `business_id`, `branch_id`, `sale_return_id`, `sale_return_item_id`, `quantity_received_base`, `condition_code`, `accepted_into_stock`, `received_by_membership_id`, `received_at`, `idempotency_key`, `correlation_id`. El movimiento de inventario referencia la recepción mediante FK tipada; no se guarda un movement_id inverso.
- UNIQUE por comercio/clave idempotente; FK compuestas a devolución y al par `(sale_return_id,sale_return_item_id)` para demostrar que el detalle pertenece a esa devolución; FK a sucursal receptora.
- La cantidad acumulada recibida no puede superar la cantidad devuelta pendiente de recepción.
- Solo cantidad aceptada como utilizable genera movimiento positivo de inventario y evento de costo en la misma transacción. No reingresa stock si está dañada, vencida o descartada.
- Recepciones parciales se admiten. La sucursal de recepción puede diferir de la sucursal de venta.
- El ledger de crédito y el inventario no se duplican por reintentos; el crédito se reconoce según aprobación comercial, no por cada recepción física.

## 15. Políticas de crédito, vencimientos y mora

### 15.1 Política general — `business_credit_policies`

**Ámbito:** T. Una política vigente por comercio, con historial.

Campos:
- `id UUID PK`, `business_id UUID NOT NULL`.
- `credit_enabled BOOLEAN NOT NULL`.
- `default_credit_limit NUMERIC(24,6) NULL`, `default_term_days INTEGER NOT NULL`, `default_grace_days INTEGER NOT NULL`.
- `timezone_name TEXT NOT NULL`, `effective_from TIMESTAMPTZ NOT NULL`, `effective_to TIMESTAMPTZ NULL`.
- `created_by_membership_id UUID NOT NULL`, `created_at TIMESTAMPTZ NOT NULL`, `reason TEXT NULL`.

Restricciones y reglas:
- UNIQUE `(business_id,id)`; una sola política vigente por comercio mediante índice único parcial.
- CHECK días no negativos; límite nulo representa ausencia de límite cuantitativo configurado, no habilita crédito si `credit_enabled=false`.
- Los cambios crean nueva versión de política con vigencia; no reescriben snapshots de obligaciones existentes.
- La semántica exacta del límite nulo/default deberá aprobarse antes del DDL final si difiere de la política comercial ya acordada.

### 15.2 Excepciones por cliente — `client_credit_settings`

**Ámbito:** T. Configuración opcional particular; no pertenece a sucursal.

Campos:
- `id UUID PK`, `business_id UUID NOT NULL`, `client_id UUID NOT NULL`.
- `credit_enabled_override BOOLEAN NULL`, `credit_limit_override NUMERIC(24,6) NULL`.
- `term_days_override INTEGER NULL`, `grace_days_override INTEGER NULL`.
- `effective_from TIMESTAMPTZ NOT NULL`, `effective_to TIMESTAMPTZ NULL`.
- `created_by_membership_id UUID NOT NULL`, `created_at TIMESTAMPTZ NOT NULL`, `reason TEXT NULL`.

Restricciones y reglas:
- FK tenant-safe a cliente/membresía; una sola configuración vigente por cliente/comercio.
- NULL significa heredar el valor general; un valor particular reemplaza, no suma, el general.
- Modificar la configuración crea versión histórica. No cambia límites, vencimientos ni gracia snapshots de obligaciones anteriores.
- La política de crédito y la cuenta corriente son comunes a todas las sucursales.

### 15.3 Historial — `credit_policy_events`

**Ámbito:** H/T. Eventos append-only de alta, modificación y baja de políticas y overrides.

Campos: `id`, `business_id`, `client_id NULL`, `policy_id NULL`, `old_values_snapshot JSONB NULL`, `new_values_snapshot JSONB NOT NULL`, `effective_at`, `actor_membership_id`, `reason`, `idempotency_key`, `created_at`.

No guardar secretos ni datos de contacto completos en snapshots. Acceso sujeto a permiso de administración de crédito y auditoría.

## 16. Evaluación de crédito y autorizaciones puntuales

La confirmación de una venta financiada calcula la exposición consolidada del cliente en el comercio:
- Saldo pendiente de todas las obligaciones abiertas del cliente en todas las sucursales.
- Menos aplicaciones válidas de cobros y créditos ya contabilizadas.
- Más el nuevo importe que se pretende financiar.
- Los créditos no aplicados no reducen exposición hasta que se apliquen al documento.
- Las ventas de contado no quedan bloqueadas por deuda vencida ni requieren excepción de crédito.

### `credit_authorizations`

**Ámbito:** B/H. Autorización puntual, no modificadora de política.

Campos:
- `id UUID PK`, `business_id UUID NOT NULL`, `branch_id UUID NOT NULL`, `client_id UUID NOT NULL`, `sale_id UUID NOT NULL`.
- `authorization_type TEXT NOT NULL`: `limit_exception`, `overdue_debt_exception`, `combined_exception`.
- `credit_limit_snapshot NUMERIC(24,6) NULL`, `exposure_before NUMERIC(24,6) NOT NULL`, `financed_amount NUMERIC(24,6) NOT NULL`, `exposure_after NUMERIC(24,6) NOT NULL`.
- `overdue_balance_snapshot NUMERIC(24,6) NOT NULL`, `reason TEXT NOT NULL`.
- `authorized_by_membership_id UUID NOT NULL`, `authorized_at TIMESTAMPTZ NOT NULL`.
- `idempotency_key TEXT NOT NULL`, `created_at TIMESTAMPTZ NOT NULL`.

Restricciones y reglas:
- FK tenant-safe a cliente, venta, sucursal y membresía; venta debe ser del mismo cliente/comercio/sucursal.
- UNIQUE `(business_id,idempotency_key)`; una autorización se consume para una venta/confirmación concreta, no se reutiliza.
- La excepción exige permiso especial y motivo; no modifica el límite ni borra la deuda vencida.
- El usuario autorizador debe tener permiso vigente y no puede derivar la autorización del mero rol general. Se aplicará regla de actor/autorizador distinta cuando el control de permisos del flujo lo exija.
- La evaluación de deuda vencida, exposición, autorización y confirmación de venta se ejecuta atómicamente bajo bloqueo/serialización por cliente/comercio. Solicitudes concurrentes de distintas sucursales no pueden exceder el límite sin excepción.
- No se admiten autorizaciones offline ni aprobaciones implícitas.

## 17. Promesas de pago — `payment_promises`

**Ámbito:** T. Una promesa activa como máximo por cliente/comercio, aunque sus deudas asociadas pertenezcan a varias sucursales.

Campos:
- `id UUID PK`, `business_id UUID NOT NULL`, `client_id UUID NOT NULL`.
- `committed_amount NUMERIC(24,6) NOT NULL`, `currency_code TEXT NOT NULL`, `promised_date DATE NOT NULL`.
- `status TEXT NOT NULL`: `active`, `fulfilled`, `unfulfilled`, `cancelled`.
- `notes TEXT NULL`, `created_by_membership_id UUID NOT NULL`, `created_at TIMESTAMPTZ NOT NULL`.
- `row_version BIGINT NOT NULL`.

Restricciones y reglas:
- Índice único parcial `(business_id,client_id)` para `status='active'`.
- CHECK `committed_amount > 0`; moneda funcional del comercio.
- Solo se crea una promesa activa; cumplida, incumplida o cancelada es terminal a efectos de unicidad.
- La promesa no es pago, no reduce deuda, no cambia vencimientos, no altera mora ni genera movimiento de caja.
- Solo se evalúa cumplida cuando los pagos reales aplicados a documentos asociados cubren el 100% del importe comprometido.
- Si al finalizar el día prometido (zona horaria del comercio) queda importe sin cubrir, pasa a incumplida; la transición es server-side, idempotente y coordinada con pagos concurrentes.
- No genera alerta automática al incumplirse.

## 18. Asociación de promesas y pagos computables

### `payment_promise_receivables`

**Ámbito:** H/T con referencia a documentos B. Asociación sin efecto financiero.

Campos: `id`, `business_id`, `promise_id`, `client_id`, `receivable_id`, `created_at`, `created_by_membership_id`.

Restricciones:
- UNIQUE `(business_id,promise_id,receivable_id)`.
- FK compuestas que aseguran mismo comercio y cliente entre promesa y obligación.
- La asociación no reserva ni aplica importes, ni distribuye el compromiso entre documentos.
- Los pagos computables se derivan de aplicaciones reales de cobros a obligaciones asociadas. Cada porción aplicada se cuenta una sola vez; aplicaciones a obligaciones no asociadas no computan.
- La promesa conserva un importe comprometido único, sin asignación fija por documento.

### `payment_promise_events`

**Ámbito:** H/T. Historial append-only de creación, modificación, cancelación, cumplimiento e incumplimiento.

Campos: `id`, `business_id`, `promise_id`, `event_type`, `old_amount`, `new_amount`, `old_promised_date`, `new_promised_date`, `reason`, `actor_membership_id`, `occurred_at`, `idempotency_key`, `correlation_id`.

Reglas:
- Registrar valores anteriores/nuevos para cambios de importe o fecha.
- Modificar requiere permiso especial independiente; cancelar requiere permiso especial propio. Registrar también tiene permiso explícito.
- Cancelar una promesa activa requiere autorización de un usuario con permiso correspondiente; no requiere segunda aprobación.
- No se modifica una promesa terminal mediante edición ordinaria. Correcciones excepcionales son eventos compensatorios autorizados.
- El corte del día prometido usa fecha local y zona horaria del comercio, con tiempo de servidor.
- Los pagos reales asociados a varios documentos se computan una sola vez por la suma de sus aplicaciones válidas a documentos vinculados, sin doble cómputo.

## 19. Estado de cuenta y deuda vencida

No se mantiene un saldo de cuenta corriente editable. El estado se deriva de obligaciones, aplicaciones de cobros, ledger de créditos y reversiones.

El estado de cuenta debe soportar:
- Selección de fecha desde/hasta y alcance consolidado o por sucursal, según permiso.
- Saldo inicial anterior al período, movimientos cronológicos del período y saldo final a la fecha de corte.
- Ventas/obligaciones, cobros, aplicaciones, créditos, devoluciones y reversiones con fecha de contabilización, sucursal de origen/ejecución y referencias.
- Separación de saldos no vencidos y vencidos, fecha de vencimiento, gracia aplicada y días de atraso.
- Informe de deuda vencida con cliente, saldo vencido, días de atraso y sucursal de origen de cada documento, más total consolidado cuando esté autorizado.
- La fecha efectiva de mora es `overdue_from_date`; el cálculo utiliza zona horaria del comercio y tiempo de servidor.

### `account_statement_exports`

**Ámbito:** H/T. Registro de generación de impresión/PDF/Excel.

Campos: `id`, `business_id`, `client_id`, `requested_by_membership_id`, `scope_type`, `branch_ids_snapshot`, `date_from`, `date_to`, `opening_balance`, `closing_balance`, `currency_code`, `filters_snapshot JSONB`, `content_hash`, `file_id NULL`, `generated_at`.

Reglas:
- Cada exportación conserva filtros, rango, alcance, usuario, fecha/hora y referencia/hash del contenido emitido.
- La generación y descarga se auditan; exportar requiere permiso distinto de consultar.
- El documento exportado refleja exactamente el filtro aplicado y no modifica saldos.
- La consulta de información sensible y el acceso al historial de exportaciones quedan sujetos a auditoría.

## 20. Recordatorios de deuda y WhatsApp — contrato pendiente del dominio de notificaciones

Las reglas funcionales están aprobadas, pero las entidades técnicas de mensajería se definirán en el diccionario de notificaciones:
- Preparar primer recordatorio tres días corridos antes del vencimiento y segundo en la fecha de vencimiento, solo si el saldo continúa pendiente.
- No preparar un tercer aviso al finalizar el período de gracia.
- Cada mensaje requiere aprobación individual explícita previa, con revisión de destinatario/número, período, sucursales, saldo y contenido.
- La configuración general no aprueba envíos en lote ni habilita envíos automáticos.
- Conservar aprobación, contenido/version, usuario, fecha/hora, proveedor, idempotencia, reintentos y resultado de entrega.
- El envío de estado de cuenta por WhatsApp también requiere vista previa y aprobación individual.

## 21. Integración con inventario, costos, caja y Club

### Venta confirmada
- Por cada renglón inventariable se crea movimiento negativo de `inventory_movements` en unidad base, vinculado a `sales/sale_items`.
- Stock y costo se actualizan atómicamente conforme a la política del comercio. La venta conserva snapshot de costo y precio.
- Si el stock negativo está permitido, se confirma con advertencia y costo provisional conforme al diccionario de costos. Si el comercio configuró bloqueo, se revalida stock server-side y la operación no se confirma si no alcanza.
- El stock mínimo es advertencia, no bloqueo, salvo configuración explícita de bloqueo por insuficiencia.
- La confirmación de venta y la aplicación inicial de pagos/caja/Club se ejecutan en una única transacción lógica o con outbox transaccional que garantice resultado idempotente y recuperable.

### Cobro confirmado
- Genera componentes de pago y movimiento(s) de caja/fondos en la sucursal receptora, cuando corresponda.
- La aplicación reduce una o varias obligaciones; un cobro no se duplica por el número de documentos a los que se aplique.
- Un cobro no aplicado solo pasa a crédito mediante evento explícito y consistente del ledger.

### Devolución confirmada
- El crédito a favor se reconoce por el importe aprobado y queda ligado a venta/devolución originales.
- La recepción física usable genera movimiento positivo de inventario y evento de costo; no se recalcula la venta original.
- Si hubo puntos, el Club registra la reversión proporcional conforme a su diccionario, incluyendo deuda de puntos si ya fueron consumidos.

### Caja
- Los movimientos de efectivo y fondos, las sesiones, cierres, arqueos y liquidaciones se rigen por [DICCIONARIO_FISICO_CAJAS_FONDOS_ARQUEOS.md](DICCIONARIO_FISICO_CAJAS_FONDOS_ARQUEOS.md). Cada componente de cobro genera como máximo un efecto de caja/fondos; aplicar el cobro no genera un segundo movimiento.
- Cobros en sucursal registran medios y caja/sesión receptora, sin trasladar ni mezclar saldos de caja entre sucursales.
- La venta/cobro offline se vincula a sesión ya abierta y confirmada por servidor; el cierre offline queda pendiente de sincronización según las reglas de caja.
- Las aplicaciones de crédito no son cobros nuevos ni generan entrada de caja.

## 22. Concurrencia, idempotencia y secuencias

1. Venta confirmada: bloquear/versionar las filas de stock de todos los productos afectados en orden determinista, evaluar política de stock y crear movimientos/saldos/costo atómicamente.
2. Crédito cliente: serializar evaluación por `(business_id,client_id)` para evitar que ventas simultáneas en sucursales diferentes excedan límite o eludan deuda vencida.
3. Cobro y aplicaciones: bloquear saldo disponible del pago y obligaciones destino en orden estable; validar suma aplicada y evitar sobregiro.
4. Ledger de crédito: serializar por cliente/comercio y crédito origen; no aplicar más que el remanente disponible.
5. Devolución: bloquear renglón original y acumulado devuelto; impedir que dos devoluciones concurrentes excedan la cantidad vendida.
6. Promesas: serializar por cliente/comercio al crear, modificar, cancelar o transicionar estado; índice único parcial protege una promesa activa.
7. Numeración visible y secuencias locales no son autoridad del dispositivo. El servidor asigna número definitivo al confirmar.
8. Cada comando usa clave idempotente; reintentos devuelven el resultado previo y no duplican documento, cobro, aplicación, crédito, movimiento de stock, caja ni puntos.
9. Una operación con efectos parciales no se confirma: transacción completa o estado pendiente explícito con outbox y reconciliación idempotente.
10. Las reversiones identifican evento original y porción revertida; no se permite revertir dos veces la misma cantidad/importe.

## 23. Offline y sincronización

**Permitido en v1:**
- Consultar productos, clientes, precios, listas y stock sincronizados de sucursales autorizadas.
- Registrar ventas y cobros asociados a ventas, con snapshots económicos aceptados en el dispositivo.
- Operar sobre una sesión de caja previamente abierta y confirmada por servidor.

**Validación online obligatoria en v1:**
- Toda confirmación de venta financiada requiere evaluación de crédito autoritativa del servidor. El dispositivo puede conservar una intención offline, pero solo se acepta al sincronizar si no requiere excepción y todas las políticas siguen cumpliéndose; si requiere excepción de límite o mora, queda en conflicto/revisión y no se confirma automáticamente.
- Anticipos, excedentes de pago convertidos a crédito y aplicaciones de créditos.
- Devoluciones y recepción física de devoluciones.
- Promesas de pago, modificaciones y cancelaciones.
- Excepciones de crédito y cambios de política.
- Exportaciones/consultas consolidadas sensibles cuando no exista autorización local vigente.

Cada venta/cobro offline conserva dispositivo, usuario, membresía, sucursal, secuencia local, hora declarada del dispositivo, snapshot de precios/lista, stock observado y clave idempotente. El servidor valida autorización vigente, suscripción, sesión, inventario, medio de pago y reglas de negocio al sincronizar. Si la política de stock bloquea y el saldo actual no alcanza, se crea conflicto/revisión sin confirmar venta, inventario ni finanzas; la operación local no se descarta ni se aplica parcialmente. No se repricia una venta por cambios posteriores.

## 24. Seguridad, permisos y RLS

- `sales`, `sale_items`, `receivables`, `receivable_payments`, `payment_components`, `receivable_applications`, `sale_returns`, `sale_return_items` y `sale_return_receipts` requieren tenant y sucursal válidos.
- `clients`, políticas de crédito y promesas tienen alcance de comercio; no por ello todos los usuarios pueden ver el consolidado: la autorización de negocio exige permisos y sucursales explícitas.
- Para aplicaciones entre sucursales, el usuario debe tener permiso y alcance sobre la sucursal del cobro y la de la obligación, o permiso consolidado específico.
- El ledger de créditos es consolidado por cliente, pero cada movimiento conserva sucursal de origen/ejecución; lectura y escritura se autorizan por acción y ámbito.
- Permisos diferenciados: consultar clientes/contactos, consultar ventas, crear/confirmar/anular ventas, consultar cuenta corriente, registrar cobros, aplicar cobros, administrar créditos, consultar/exportar estado de cuenta, administrar límites, autorizar excepción de límite, autorizar excepción por mora, registrar/modificar/cancelar promesas y consultar historial.
- Modificar y cancelar promesas requieren permisos especiales distintos; registrar también requiere permiso explícito. Consulta de promesas sigue permiso de cuenta corriente.
- La autorización especial es puntual, vinculada a una venta y auditada; no altera política ni concede permiso permanente.
- RLS aplica aislamiento tenant y alcance por sucursal; las funciones de dominio validan ambos lados de relaciones cruzadas. No usar privilegios runtime que omitan RLS.
- UPDATE/DELETE de ledgers, aplicaciones confirmadas, cobros confirmados y documentos históricos se deniega; se permiten eventos compensatorios autorizados.
- Accesos sensibles y exportaciones se registran en auditoría, sin copiar innecesariamente datos personales completos a los logs.

## 25. Índices, unicidad y rendimiento

Índices mínimos:
- `sales(business_id,branch_id,sold_at DESC)`; `sales(business_id,client_id,sold_at DESC)` cuando client_id no sea NULL.
- UNIQUE `(business_id,idempotency_key)` en ventas, cobros, devoluciones, aplicaciones y operaciones idempotentes.
- `receivables(business_id,client_id,due_date)`; `receivables(business_id,branch_id,due_date)`.
- Índice parcial de obligaciones con saldo pendiente si se materializa proyección reconciliable; no indexar un saldo editable sin fuente.
- `receivable_payments(business_id,client_id,received_at DESC)`.
- `receivable_applications(business_id,payment_id)` y `(business_id,receivable_id)`.
- `customer_credit_ledger(business_id,client_id,recorded_at,id)`.
- `sale_returns(business_id,original_sale_id)`; `sale_return_items(business_id,original_sale_item_id)`.
- UNIQUE parcial `payment_promises(business_id,client_id)` para promesas activas.
- Índices de asociación de promesa por `(business_id,promise_id)` y `(business_id,receivable_id)`.
- `credit_authorizations(business_id,client_id,authorized_at DESC)`.
- Todos los índices deben respetar tenant, sucursal y selectividad; revisar planes con volúmenes realistas.

## 26. Pruebas de aceptación obligatorias

1. Venta de contado, venta con pago parcial y venta completamente a crédito; obligación y saldo derivado correctos.
2. Venta sin cliente permitida en mostrador; impedir financiar o usar crédito nominativo sin cliente.
3. Venta con varios renglones, descuentos por línea/general, impuestos informativos y snapshots inmutables.
4. Venta que descuenta stock y costo en una transacción; reintento idempotente no duplica movimientos.
5. Dos ventas concurrentes en sucursales diferentes para el mismo cliente: el límite consolidado no se excede sin autorización.
6. Deuda vencida en una sucursal bloquea nueva venta a crédito en otra; venta de contado sigue permitida.
7. Excepción puntual por límite, por mora y combinada; sin permiso no se confirma; autorización no modifica política.
8. Cobro parcial en otra sucursal; aplicación a varias obligaciones del mismo cliente; suma no supera pago ni deuda.
9. Cobro mixto con varios medios; suma de componentes igual al cobro y movimiento de caja en sucursal receptora.
10. Excedente de cobro convertido explícitamente en crédito; no duplicar monto como saldo no aplicado y crédito.
11. Aplicación parcial de crédito a compra; no superar importe pendiente y conservar remanente.
12. Intento de aplicar crédito a otro cliente/comercio o generar reintegro en efectivo: rechazo.
13. Devolución parcial y total; acumulado no supera venta; sucursal receptora distinta permitida.
14. Crédito por devolución no genera salida de caja; stock solo aumenta con recepción física usable.
15. Mercadería devuelta dañada/no apta no aumenta stock; costo e historial original no se reescriben.
16. Reversión de devolución/cobro/aplicación compensa sin borrar asientos ni duplicar crédito/stock.
17. Política general y override por cliente; cambio de política no altera snapshots de obligaciones anteriores.
18. Cálculo de vencimiento/gracia y bloqueo desde el día siguiente al último día de gracia, con zona horaria del comercio.
19. Informe de deuda vencida y estado de cuenta con saldo inicial, movimientos y saldo final; no duplicar cobros.
20. Exportación PDF/Excel conserva filtros, alcance, período y auditoría.
21. Una sola promesa activa por cliente; modificación/cancelación con permisos especiales separados.
22. Promesa asociada a varias obligaciones: pagos aplicados se computan una sola vez; pagos fuera de documentos asociados no cuentan.
23. Cumplimiento solo al 100%; al cierre del día previsto pasa a incumplida si resta importe; no crea pago ni alerta.
24. RLS impide acceso entre comercios y sucursales no autorizadas, incluso en aplicaciones cruzadas.
25. Operación offline preserva snapshots, idempotencia y cola; conflicto de stock bloqueado no aplica efectos parciales.
26. Venta/cobro offline no abre caja ni crea sesión nueva; requiere sesión previamente confirmada.
27. Cambios posteriores de catálogo, precios, impuestos, medios de pago y políticas no alteran snapshots históricos.

## 27. Pendientes antes del DDL definitivo

- [x] Semántica de ventas mostrador sin cliente y obligación de saldo cero: §33 establece que no se crea cliente ni cuenta corriente nominativa y que la venta debe quedar totalmente pagada al confirmar. Se conserva como regla cerrada; no reabrir.
- Confirmar códigos/estados definitivos de documentos, cobros, devoluciones y promesas.
- Cerrar la semántica operativa del límite nulo/general y del permiso para ventas que igualan exactamente el límite, conservando la regla aprobada de autorización cuando la operación alcanza o supera el límite.
- Definir tabla/proyección de saldos de obligaciones y créditos, su reconstrucción y conciliación con ledgers.
- Definir FK y adaptadores de outbox para inventario, costo, caja y Club; evitar referencias polimórficas sin validación server-side.
- Completar el diccionario de caja para correspondencia exacta de cobros/componentes y sesiones.
- Integrar y validar las FK concretas y el contrato transaccional de reversión proporcional de puntos por devolución, conforme a [DICCIONARIO_FISICO_CLUB_BENEFICIOS.md](DICCIONARIO_FISICO_CLUB_BENEFICIOS.md).
- Completar el diccionario físico de notificaciones y aprobaciones WhatsApp.
- Formalizar catálogo atómico de permisos y predicados RLS por tabla/operación.
- Validar índices, aislamiento, deadlocks, concurrencia y pruebas de carga con PostgreSQL.
- No generar DDL ni afirmar implementación hasta aprobar el diseño integral y sus dependencias.

---



**Integración con el Club de Beneficios:** los puntos y sus reversiones pertenecen al ledger específico del Club; el crédito monetario de una devolución permanece en `customer_credit_ledger`. El diseño físico de membresías, lotes, FEFO, canjes, expiraciones, saldo negativo e idempotencia se desarrolla en [DICCIONARIO_FISICO_CLUB_BENEFICIOS.md](DICCIONARIO_FISICO_CLUB_BENEFICIOS.md).

**Nota de alcance:** este archivo es una especificación física preliminar. No crea tablas, migraciones, API, lógica de negocio ni pantallas en NaturalGestion.


## 28. Contrato físico de reversión de devoluciones — 18 de diciembre de 2026

El contrato complementario [CONTRATO_FISICO_REVERSO_DEVOLUCIONES_VENTAS.md](CONTRATO_FISICO_REVERSO_DEVOLUCIONES_VENTAS.md) cierra el diseño documental de la reversión total/parcial de devoluciones confirmadas. La reversión de devoluciones reutiliza `sale_returns` y `sale_return_items` como documentos/renglones compensatorios; no agrega entidades propias. En el corte documental de esta sección el inventario era de 200 entidades; las incorporaciones posteriores de `sale_fulfillment_events` y otros anclajes tipados elevaron el total vigente a 201, conciliado con la matriz maestra y el inventario RLS. No se modifica el hecho original.

La devolución genera crédito para futuras compras; revertirla genera un asiento negativo `credit_reversed` en `customer_credit_ledger`, sin efectivo ni movimiento de caja. Solo se revierte crédito disponible; si fue aplicado, primero debe deshacerse la aplicación mediante el proceso permitido, o se rechaza la reversión. La recepción física se compensa únicamente si los bienes están físicamente disponibles en la sucursal receptora; inventario y costo se revierten con sus referencias autorreferentes existentes. El Club se compensa en su propio ledger, sin reactivar lotes vencidos ni duplicar puntos.

La reversión integral es atómica: si algún efecto requerido no puede compensarse, no se confirma ninguna parte. El contrato define campos a incorporar, claves, restricciones agregadas, locks y casos de aceptación. Es una especificación documental, no SQL ejecutable.


### 28.1 Incorporación formal al diccionario de ventas

Quedan adoptados como parte del contrato físico de las entidades existentes:

- `sale_returns.document_kind` (`customer_return` / `customer_return_reversal`), `reversal_of_sale_return_id`, motivo de reversión y actor/instante de autorización.
- `sale_return_items.reversal_of_sale_return_item_id`, obligatorio en cada renglón compensatorio.
- FK autorreferente tenant-safe de cabecera y FK compuesta del renglón compensatorio a la devolución/renglón original; validación NULL-safe de cliente y coincidencia de venta/moneda.
- Constraints agregadas y locks para que cantidades e importes netos revertidos nunca superen lo confirmado originalmente.
- `customer_credit_ledger.event_type = credit_reversed`, `reversal_of_entry_id` al crédito original y signo negativo; solo crédito disponible, sin salida de caja.

Los movimientos físicos y eventos de costo usan sus referencias autorreferentes ya definidas; el ledger del Club utiliza `reversal_of_ledger_entry_id` y sus fuentes tipadas. No se incorporan nuevas entidades. Los detalles de elegibilidad física, vencimientos, compensación y atomicidad se rigen por el contrato complementario enlazado en la sección 28.


## 30. Base elegible de puntos en el snapshot de devolución — integración Club

Se incorpora a `sale_return_items` el campo `eligible_base_reversed NUMERIC(24,6) NOT NULL DEFAULT 0`. Es el importe neto de descuentos y antes de impuestos que representa la porción del renglón original devuelta para el cálculo del Club. Se calcula exclusivamente con snapshots de `sale_items.taxable_base`, cantidades y descuentos originales. En devoluciones parciales se prorratea por cantidad; el último tramo que completa el renglón absorbe el residuo para que la suma de devoluciones alcance exactamente la base elegible original. En renglones excluidos del Club el valor es cero. CHECK no negativo y validación agregada para que las devoluciones netas no superen la base elegible original.

La regla de puntos y la reversión proporcional acumulada se definen en §21 del diccionario físico del Club. Este campo evita recalcular con catálogo/precios/reglas actuales y permite que múltiples devoluciones parciales reviertan exactamente el total original sin diferencias de redondeo.


## 31. Cotejo de campos de aprobación

La extensión física de `credit_authorizations`, `sale_returns`, aplicaciones y asientos compensatorios se rige por [COTEJO_FISICO_CAMPOS_APROBACION_POR_DOMINIO.md](COTEJO_FISICO_CAMPOS_APROBACION_POR_DOMINIO.md). Se reutilizan `sales.created_by_membership_id`, `credit_authorizations.authorized_by_membership_id/authorized_at`, y en devoluciones `created_by_membership_id` y `confirmed_by_membership_id` con semánticas separadas. La devolución requiere aprobador/fecha propios cuando el disparador se active, además de versión/regla/hash/vencimiento/consumo. La autorización de crédito se consume al confirmar venta en la misma transacción. La cancelación de venta confirmada tiene contrato tipado separado de la devolución; su detalle de renglones y componentes de reintegro se vincula a los ledgers por FK fuente concreta.


## 25. Cancelación/reversión integral de venta confirmada — contrato tipado

La cancelación económica/física de una venta confirmada no se modela como devolución de cliente. Se incorpora `sale_reversals` (B/H), expediente único de reversión total, y `receivable_adjustments` (H/T), asiento compensatorio de obligación. El detalle de columnas, claves, elegibilidad, hash, actores, efectos de inventario/costo, cobros, caja/fondos y Club está en [CONTRATOS_TIPADOS_REVERSOS_VENTA_Y_PAGO_PROVEEDOR.md](CONTRATOS_TIPADOS_REVERSOS_VENTA_Y_PAGO_PROVEEDOR.md).

Reglas obligatorias:
- Solo revierte integralmente una venta confirmada; la corrección parcial permanece en el flujo de devolución/ajuste correspondiente.
- No se usa si la mercadería fue entregada/retirada por el cliente, si existe devolución confirmada o si hay efectos irreversibles incompatibles. La elegibilidad exige evidencia autoritativa de que los productos siguen bajo custodia del comercio; no se admite una marca manual como prueba suficiente.
- La obligación original no se edita: se compensa mediante un único `receivable_adjustments` vinculado a la reversión. Las aplicaciones se compensan con filas append-only de `receivable_applications`; los cobros recibidos se reintegran por caja/fondos o se convierten en crédito explícito, nunca ambos por la misma porción.
- Los movimientos de stock/costo y los puntos del Club se compensan con ledgers existentes, vinculados tipadamente a `sale_reversals`; nunca se borran asientos originales.
- La confirmación es online, transaccional e idempotente. Requiere permiso específico distinto de devolución y evidencia de aprobación cuando la política lo dispare. Solicitante, aprobador y ejecutor se separan.

La especificación no es DDL ni implementación. La ausencia de evidencia de entrega/retirada confiable bloquea la reversión física; no se presume disponibilidad de stock.


## 32. Relaciones físicas de cancelación de venta con cobros y créditos

### 32.1 Detalles de reversión

`sale_reversal_items` contiene un detalle por cada renglón original de la venta, inventariable o no, para probar que la reversión cubre el documento completo. Claves candidatas y FK tenant/sucursal/venta/renglón/producto se establecen en §2.1. El detalle conserva cantidad/unidad/costo snapshot, el movimiento de salida y evento de costo originales; incluye `tracks_stock_snapshot` para no generar efectos de stock/costo en renglones no inventariables. Solo los renglones inventariables generan movimientos y eventos de costo compensatorios; los servicios/conceptos no inventariables no los generan.

`sale_reversal_refund_components` distribuye el importe a reintegrar entre cobros originales. Incluye `original_sale_id` y usa `branch_id` como sucursal de ejecución (igual a la sucursal de la venta en v1); para cobros posteriores incorpora `original_payment_branch_id`, `original_payment_id` y `original_application_id`. En v1 el reintegro se ejecuta en la sucursal de la venta cancelada. Solo se usa cuando la resolución de la cabecera es `refund_to_customer`; la suma debe coincidir con el importe efectivamente reintegrable y no superar el saldo atribuible no reintegrado de cada cobro. El ledger de caja/fondos referencia el detalle mediante `sale_reversal_refund_component_id`, sin FK inversa.

### 32.2 Aplicaciones compensatorias

`receivable_applications` incorpora `application_kind` (`apply`/`reverse`) y `sale_reversal_id`. Las filas de reversión conservan pago, obligación, cliente y sucursales originales; `reversal_of_application_id` apunta a la aplicación que compensan. `amount` se almacena positivo y el signo neto se deriva del tipo. La FK a `sale_reversals` se exige solo para `application_kind='reverse'` originado por cancelación; otros flujos de reversión mantienen su referencia tipada propia. Una aplicación compensatoria no es una nueva aplicación de pago ni puede exceder el remanente no revertido.

### 32.3 Crédito a favor o reintegro

La resolución `customer_credit` aplica al dinero efectivamente cobrado: se inserta un único `customer_credit_ledger` con `event_type='sale_cancellation_credit_issued'`, `source_sale_reversal_id` y cliente/moneda coincidentes. No hay movimiento de caja/fondos. Si la resolución es `refund_to_customer`, se generan componentes de reintegro y movimientos salientes reales; no se crea crédito por esa porción. Todo crédito monetario previamente aplicado a la obligación de la venta se restaura automáticamente con `event_type='credit_application_reversed'`, `reversal_of_entry_id` al asiento de aplicación original, `source_credit_entry_id` al crédito original y `source_sale_reversal_id`; no se emite efectivo ni un segundo crédito. La restricción de exclusividad y conciliación impide otorgar crédito y reintegrar efectivo por la misma porción. El crédito monetario de cancelación no reutiliza `return_credit_issued`, que sigue reservado a devoluciones.


### 32.4 Contrato de detalle y claves

`sale_reversal_items` es B/H y contiene `id`, `business_id`, `branch_id`, `sale_reversal_id`, `original_sale_id`, `original_sale_item_id`, `product_id`, `tracks_stock_snapshot`, `quantity_base`, `base_unit_id`, `unit_cost_snapshot`, `original_inventory_movement_id`, `original_cost_event_id`, `created_at`, `idempotency_key` y `correlation_id`. UNIQUE por comercio/reversión/renglón original; FK compuestas aseguran que el renglón pertenece a la venta original y coincide en sucursal/producto. Una reversión integral debe incluir todos los renglones de la venta, también los no inventariables.

`sale_reversal_refund_components` es B/H y contiene `id`, `business_id`, `branch_id` (ejecución), `sale_reversal_id`, `original_sale_id`, `original_payment_branch_id NULL`, `original_payment_id NULL`, `original_application_id NULL`, `original_sale_payment_component_id NULL`, `refund_source_type`, `refund_sequence`, `refund_payment_method_id`, `refund_fund_account_id`, `refund_cash_session_id`, `amount`, `currency_code`, `idempotency_key`, `correlation_id` y `created_at`. FK compuestas/XOR: para cobro inicial, `(business_id,branch_id,original_sale_id,original_sale_payment_component_id)` a `sale_payment_components`; para cobro posterior, `(business_id,original_payment_branch_id,original_payment_id,original_sale_id,original_application_id)` a la aplicación correspondiente. FK a cabecera `(business_id,branch_id,sale_reversal_id,original_sale_id)` y a sesión/cuenta con sucursal de ejecución. UNIQUE por comercio/reversión/secuencia e idempotencia. La suma reintegrada acumulada por fuente original no supera el importe cobrado/aplicado atribuible y no reintegrado.


## 33. Cobros iniciales de venta — `sale_payment_components`

**Ámbito:** B/H. Fuente tipada de importes recibidos en el momento de confirmar una venta, incluidas ventas mostrador sin cliente. No sustituye `receivable_payments` ni `payment_components`, que siguen representando cobros posteriores de cuenta corriente.

Campos: `id UUID PK`, `business_id UUID NOT NULL`, `branch_id UUID NOT NULL`, `sale_id UUID NOT NULL`, `component_sequence INTEGER NOT NULL`, `payment_method_id UUID NOT NULL`, `method_name_snapshot TEXT NOT NULL`, `method_type_snapshot TEXT NOT NULL`, `amount NUMERIC(24,6) NOT NULL`, `currency_code CHAR(3) NOT NULL`, `cash_session_id UUID NULL`, `fund_account_id UUID NULL`, `external_reference TEXT NULL`, `idempotency_key TEXT NOT NULL`, `correlation_id UUID NOT NULL`, `created_at TIMESTAMPTZ NOT NULL`.

Claves y reglas: UNIQUE `(business_id,id)`, `(business_id,idempotency_key)`, `(business_id,branch_id,sale_id,component_sequence)` y `(business_id,branch_id,sale_id,id)`. FK compuestas a venta, medio habilitado, sesión/caja o cuenta de fondos. `amount > 0`; efectivo exige sesión abierta de la sucursal y `fund_account_id NULL`; medio bancario/electrónico exige cuenta de fondos válida y `cash_session_id NULL`; nunca ambos. La suma de componentes coincide con el importe aceptado como pago al confirmar. El movimiento de fondos puede quedar `pending` por liquidación diferida; el componente no se considera reintegrable hasta que el movimiento se confirme o se acredite la anulación externa del pago. Venta sin cliente debe quedar totalmente pagada; venta nominativa puede quedar parcialmente pagada y el resto se refleja en su obligación. Cada componente genera como máximo un movimiento entrante en `cash_movements` o `fund_movements`, que lo referencia como fuente; no existe FK inversa.

Para venta nominativa, `receivable_applications` registra la aplicación inicial con `application_source_type='sale_payment_component'`; el componente solo puede aplicarse a la obligación de su propia venta. Para venta sin cliente no se crea aplicación ni cuenta corriente nominativa. Los cobros posteriores siguen usando `receivable_payments` y `payment_components`.

La cancelación usa `sale_reversal_refund_components` con `refund_source_type='sale_payment_component'` para el cobro inicial, o `refund_source_type='receivable_application'` para un cobro posterior aplicado a esa venta. El reintegro se limita al importe atribuible, confirmado y no reintegrado; si el movimiento de origen sigue `pending`, la cancelación queda bloqueada hasta confirmación o anulación externa. Caja/fondos apuntan al detalle de reintegro.


## 34. Evidencia de entrega/retiro de ventas directas — `sale_fulfillment_events`

**Ámbito:** H/B. Historial append-only de hechos de cumplimiento por renglón de una venta directa; no se utiliza para ventas originadas en pedidos web, que se validan por `order_deliveries` y `delivery_sales`.

Campos: `id UUID PK`, `business_id UUID NOT NULL`, `branch_id UUID NOT NULL`, `sale_id UUID NOT NULL`, `sale_item_id UUID NOT NULL`, `event_sequence INTEGER NOT NULL`, `event_type TEXT NOT NULL` (`handover_confirmed`/`handover_not_completed`), `fulfillment_mode TEXT NOT NULL` (`counter`/`pickup`/`delivery`), `quantity_base NUMERIC(24,9) NOT NULL`, `evidence_method TEXT NOT NULL`, `evidence_file_id UUID NULL`, `evidence_sha256 CHAR(64) NULL` (hexadecimal minúsculo), `external_reference TEXT NULL`, `recipient_name_snapshot TEXT NULL`, `confirmed_by_membership_id UUID NOT NULL`, `witness_membership_id UUID NULL`, `reason_code TEXT NULL`, `reason TEXT NULL`, `confirmed_at TIMESTAMPTZ NOT NULL`, `idempotency_key TEXT NOT NULL`, `correlation_id UUID NOT NULL`, `created_at TIMESTAMPTZ NOT NULL`.

Claves: UNIQUE `(business_id,id)`, `(business_id,idempotency_key)`, `(business_id,branch_id,sale_id,sale_item_id,event_sequence)`. FK compuestas a `sales`, `sale_items` del mismo documento/producto/sucursal, membresías y `stored_files(business_id,id)` para evidencia privada. CHECK `quantity_base > 0`; solo la suma de `handover_confirmed` por renglón se limita a `sale_items.quantity_base`. `handover_not_completed` documenta un intento fallido y no se suma con otros intentos como si fueran entregas acumulativas. Para habilitar cancelación integral, debe existir al menos un evento `handover_not_completed` con cantidad igual a la cantidad completa del renglón y no debe existir ningún `handover_confirmed`.

Evidencia y reglas:
- `handover_confirmed`: `recipient_signature` exige archivo privado + SHA-256; `carrier_proof` exige referencia externa o archivo privado + SHA-256. La hora de venta, el usuario que cobró o un checkbox no prueban entrega.
- `handover_not_completed`: `recipient_cancelled_before_handover` exige solicitud del receptor en archivo privado + SHA-256; `carrier_returned_undelivered` exige referencia/archivo del transportista; `two_staff_custody_confirmation` exige dos membresías distintas y evidencia de custodia. Todos requieren motivo controlado.
- La cancelación integral exige que cada renglón tenga al menos un evento `handover_not_completed` que documente la cantidad completa del renglón y que no exista ningún `handover_confirmed`. Los intentos fallidos son hechos históricos independientes y no se suman entre sí; un evento posterior `handover_confirmed` bloquea la cancelación aunque exista un intento fallido previo. Sin evento o evidencia suficiente, el estado es desconocido y se bloquea la cancelación.
- Cualquier cantidad entregada, incluso parcial, impide `sale_reversals`; corresponde el flujo de devolución. La cancelación parcial del remanente no forma parte de v1.
- Los eventos confirmados son inmutables; un evento posterior agrega un hecho nuevo, nunca modifica el anterior. La aprobación de cancelación conserva en el hash la evaluación de todos los eventos de cumplimiento y su evidencia.

Para pedidos web, `order_deliveries` debe conservar método/evidencia de confirmación y `delivery_sales` enlaza esa entrega con la venta. Toda venta con puente `delivery_sales` se considera entregada y no admite cancelación integral.


## 32. Claves candidatas e integridad de la recepción física de devoluciones — 18/12/2026

Esta sección concreta las claves del renglón de venta y de la recepción física para su uso por los ledgers. Prevalece sobre cualquier mención anterior que dejara estas relaciones como parciales.

### 32.1 `sale_items`

Además de las claves ya declaradas en §2.1, declarar UNIQUE `(business_id,branch_id,product_id,id)`. La tupla permite que `inventory_movements` y `product_cost_events` referencien el renglón por tenant, sucursal y producto sin duplicar `sale_id` en el ledger. La fila fuente ya conserva su FK compuesta a `sales`, que demuestra que la sucursal pertenece a la venta; la FK de producto demuestra pertenencia al tenant.

- FK ledger: `(business_id,branch_id,product_id,sale_item_id)` → `sale_items(business_id,branch_id,product_id,id)`.
- Índice hijo de `inventory_movements`: UNIQUE parcial `(business_id,branch_id,product_id,sale_item_id) WHERE sale_item_id IS NOT NULL); el CHECK de `movement_type` exige esta fuente para `sale_issue`.
- Índices hijos de `product_cost_events`: UNIQUE parcial separado para `event_type='sale_issue'` y `event_type='negative_stock_provisional'`, ambos sobre `(business_id,branch_id,product_id,sale_item_id)` y con `sale_item_id IS NOT NULL`. Un renglón puede originar ambos hechos distintos, pero como máximo uno de cada tipo. No crear UNIQUE global por `sale_item_id`.
- Las FK son `ON DELETE RESTRICT ON UPDATE RESTRICT`. La historia confirmada no se elimina ni cambia de tenant/sucursal/producto.

### 32.2 `sale_return_receipts`

La recepción física no expone `product_id` ni unidad base: ambos se resuelven por `sale_return_item_id` → `sale_return_items.original_sale_item_id` → `sale_items.product_id`, y por `products.base_unit_id`. No se agregan columnas redundantes al registro de recepción.

- Declarar UNIQUE `(business_id,id)` en `sale_return_receipts`.
- FK ledger: `(business_id,sale_return_receipt_id)` → `sale_return_receipts(business_id,id)`.
- Índice hijo UNIQUE parcial `(business_id,sale_return_receipt_id) WHERE sale_return_receipt_id IS NOT NULL` en ambos ledgers: una recepción física utilizable origina como máximo un movimiento `customer_return_receipt` y un evento de costo `customer_return`. Las recepciones no aceptadas no generan esos efectos.
- Un constraint trigger diferible al COMMIT valida la cadena completa: tenant de recepción/devolución/detalle/venta/producto; sucursal receptora del movimiento/evento igual a `sale_return_receipts.branch_id`; producto igual al del renglón de venta original; `accepted_into_stock=true`; condición apta para stock; cantidad del ledger igual a `quantity_received_base`; signo positivo; unidad del movimiento igual a `products.base_unit_id`. La cantidad acumulada recibida continúa limitada por la cantidad devuelta pendiente según §13.
- El evento de costo debe referenciar el mismo `sale_return_receipt_id` y el movimiento positivo correlacionado; el trigger valida que ambos ledgers compartan esa fuente y coincidan en tenant/sucursal/producto/cantidad.
- FK y trigger usan `ON DELETE RESTRICT ON UPDATE RESTRICT`; no se crea FK inversa desde la recepción al ledger.

La FK simple tenant-safe identifica la recepción; el trigger diferible aporta las invariantes derivadas que no pueden expresarse con sus columnas actuales. Esta definición es documental, no DDL ni implementación.



## 35. Precedencia global de locks y publicación de notificaciones — 21/12/2026

La confirmación de ventas, cobros, devoluciones y reversos se rige por la precedencia de [CONTRATO_GLOBAL_ORDEN_LOCKS_PUBLICACION_EVENTOS_2026-12-21.md](CONTRATO_GLOBAL_ORDEN_LOCKS_PUBLICACION_EVENTOS_2026-12-21.md): idempotencia/contexto; documentos y detalles; cliente/productos; inventario; costo; obligaciones/aplicaciones/crédito; caja/fondos; Club; cierre técnico.

Una venta con stock bloquea inventario antes de costo; una venta sin stock omite ambas clases. La venta mostrador omite obligación nominativa. Los componentes de cobro y aplicaciones se validan antes de generar el movimiento de caja/fondos; no se adquieren luego recursos de clases anteriores.

La fila notifications, si corresponde, se inserta dentro de la transacción de dominio y notification_deliveries registra la entrega por canal. sync_operations es solo el registro idempotente de comandos entrantes; audit_events es auditoría append-only. Ninguno de los dos reemplaza la entrega de notificaciones. No se incorpora outbox genérica en v1.
