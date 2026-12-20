# Manifiesto de cobertura de 202 entidades PostgreSQL

Fecha de corte: 19/12/2026. Fuente primaria: `docs/MATRIZ_ENTIDADES_POSTGRESQL.md`.

## Alcance y criterios

Este manifiesto enumera las entidades del inventario maestro y conserva su ámbito, clave y resumen relacional declarados. La presencia en una matriz no demuestra que columnas, índices, FK, constraints, triggers, RLS o servicios estén implementados. Los estados de diccionario, relación y RLS deben verificarse contra sus documentos especializados; no se marcan como cerrados por inferencia.

Conteo deduplicado: **202 entidades**. La matriz contiene 201 filas tabulares y una entidad de catálogo global, `currency_definitions`, definida en el apartado de moneda funcional. Las referencias previas de cobertura de diccionarios indicaban 5 entidades sin ficha física y 9 referencias parciales. Las fichas preliminares de `business_settings` y `branch_settings` se documentaron el 19/12/2026; ambas mantienen pendientes compartidos de representación del valor, catálogo de claves y cierre de moneda/RLS. Estado actualizado tras las fichas preliminares de importaciones y preferencias: 1 entidad sin ficha y 13 con definición parcial/condicionada. 92 entidades tienen fila en auditorías específicas de columnas; son conteos preliminares, no certificación de cierre.

| Control | Estado |
|---|---|
| Inventario maestro | 202 entidades (201 filas tabulares + `currency_definitions`) |
| Diccionarios físicos | 4 ausentes y 10 parciales/condicionados; `business_settings` y `branch_settings` cuentan con fichas preliminares |
| Auditoría de columnas | 92/202 con fila específica |
| RLS | Perfiles agrupados; falta desglose tabla/rol/operación |
| Relaciones | Falta validar individualmente claves candidatas, FK y sus índices |

## Inventario entidad por entidad

### Identidad (25)

| Entidad | Ámbito | PK/UNIQUE declarada | Relación / invariante |
|---|---|---|---|
| `users` | G | `id`; email normalizado UNIQUE | Identidad global; autenticación delegada, sin contraseñas en claro |
| `businesses` | T raíz | `id` | Tenant; ciclo de vida administrativo (`active`, `closed`) y zona horaria; no duplica estado SaaS |
| `branches` | B | `id`; UNIQUE(`business_id,code`) | FK tenant; UNIQUE(`business_id,id`); una principal activa por comercio |
| `business_memberships` | T | `id`; UNIQUE(`business_id,user_id`) | FK a users y businesses; estado invitada/activa/suspendida/revocada |
| `roles` | T | `id`; UNIQUE(`business_id,code`) | Roles plantilla o personalizados dentro del comercio |
| `permissions` | G | `id`; UNIQUE(`code`) | Catálogo global único con `catalog_scope` (`tenant`/`platform`); separación estructural de permisos comerciales y de plataforma según `CONCILIACION_FISICA_CATALOGO_PERMISOS.md` |
| `role_permissions` | T | PK compuesta(`business_id,role_id,permission_id`) | FK compuesta a roles; permiso global |
| `membership_roles` | T/H | `id`; índice único parcial para vínculo vigente | Asignaciones con UUID propio, revocación lógica e historial; no admite Propietario |
| `membership_branch_scopes` | T | PK(`business_id,membership_id`) | `all_branches` o `selected_branches`; un único modo vigente; FK tenant-safe a membresía |
| `membership_branches` | B | PK(`membership_id,branch_id`) | FK compuesta a membresía y sucursal del mismo tenant; solo para alcance seleccionado |
| `business_ownership_periods` | T/H | `id`; índice único parcial por `business_id` con `valid_to IS NULL` | Historial de titularidad; máximo un titular vigente; período vinculado a membresía y usuario |
| `business_invitations` | T/X | `id`; token_hash UNIQUE; idempotencia por comercio | Invitación de un uso, email normalizado, alcance propuesto, expiración y revocación |
| `business_invitation_roles` | T | PK(`business_id,invitation_id,role_id`) | Roles propuestos; FK tenant-safe; no admite Propietario |
| `business_invitation_branches` | B | PK(`business_id,invitation_id,branch_id`) | Sucursales propuestas para alcance seleccionado |
| `ownership_transfer_requests` | T/H | `id`; una solicitud abierta por comercio | Titular saliente/entrante, doble autenticación reciente, aceptación, expiración y ejecución atómica |
| `business_recovery_cases` | G/X | `id` | Expediente de plataforma; soporte/revisión independiente; no concede acceso al tenant |
| `business_recovery_case_evidence` | G/X | `id` | Referencias privadas e integridad de evidencias; acceso restringido y auditado |
| `business_recovery_case_events` | G/H | `id` | Historial append-only de decisiones y transiciones |
| `business_recovery_case_notifications` | G/X | `id` | Estado/reintentos de notificaciones del expediente, sin contenido sensible innecesario |
| `auth_sessions` | G/X | `id` | Sesiones revocables por identidad; no almacena tokens en claro |
| `registered_devices` | G/X | `id`; UNIQUE(`user_id,device_public_id`) | Dispositivo aleatorio por instalación, revocable; no usa ID de hardware |
| `role_permission_events` | H/T | `id` | Eventos append-only de concesión/revocación de permisos de rol |
| `membership_scope_events` | H/T | `id` | Historial append-only de cambios de modo y sucursales asignadas |
| `business_settings` | T | PK(`business_id,key`) | Configuración exclusiva del comercio; incluye `functional_currency_code` ISO 4217 validado, ARS predeterminado para comercios argentinos |
| `branch_settings` | B | PK(`business_id,branch_id,key`) | Solo parámetros expresamente sobrescribibles por sucursal |

### Catálogo (20)

| Entidad | Ámbito | PK/UNIQUE declarada | Relación / invariante |
|---|---|---|---|
| `categories` | T | `id`; unicidad tenant/nombre normalizado/padre | Jerarquía tenant; sin ciclos; baja lógica |
| `unit_definitions` | G | `id`; UNIQUE(`code`) | Catálogo canónico global, administrado por plataforma |
| `units_of_measure` | T | `id`; UNIQUE(`business_id,code`) | Unidades del comercio, estándar o personalizadas; referencia global opcional |
| `unit_conversions` | T | `id` | Factor positivo, dimensión compatible y vigencias no contradictorias |
| `products` | T | `id`; SKU/barcode únicos parciales por comercio | Maestro compartido; FK tenant-safe a categoría y unidad base |
| `product_branch_settings` | B | UNIQUE(`business_id,branch_id,product_id`) | Habilitación, mínimos de advertencia, reposición y ubicación |
| `product_presentations` | T | `id`; UNIQUE(`business_id,product_id,code`) | Factor positivo a unidad base; vendible/comprable; sin precio autoritativo |
| `price_lists` | T | `id`; código único por comercio | Identidad lógica de lista comercial |
| `price_list_versions` | H/T | `id`; UNIQUE(lista,versión) | Versiones publicadas inmutables y vigencia temporal |
| `product_prices` | T | `id` | Precios generales por versión/producto/presentación |
| `branch_product_prices` | B | `id` | Excepciones por sucursal; nunca modifican precio general |
| `price_history` | H/T | `id` | Eventos append-only de cambios de precio general |
| `branch_price_history` | H/B | `id` | Eventos append-only de excepciones por sucursal |
| `costing_policies` | T | `id`; una política vigente | Método último costo o promedio ponderado, uniforme en sucursales |
| `costing_policy_history` | H/T | `id` | Transiciones autorizadas y no retroactivas |
| `product_branch_cost_state` | B | PK(`business_id,branch_id,product_id`) | Proyección reconciliable del valor/costo por producto/sucursal |
| `product_cost_events` | H/B | `id`; idempotencia y secuencia únicas | Libro append-only de impactos de valuación |
| `negative_stock_cost_layers` | H/B | `id` | Capas FIFO de costo provisional de salidas en stock negativo |
| `negative_stock_cost_regularizations` | H/B | `id`; idempotencia única | Regularización de recepción contra stock negativo |
| `negative_stock_cost_regularization_items` | H/B | `id` | Distribución de regularización contra capas provisionales |

### Inventario (19)

| Entidad | Ámbito | PK/UNIQUE declarada | Relación / invariante |
|---|---|---|---|
| `inventory_balances` | B | PK `(business_id,branch_id,product_id)` | Proyección reconciliable; FK al último movimiento con clave candidata tenant/sucursal/producto |
| `inventory_movements` | H/B | `id`; UNIQUE tenant/idempotency, tenant/sucursal/producto/secuencia e identidad compuesta | Libro append-only; secuencia por producto/sucursal; fuentes tipadas y compensaciones tenant-safe |
| `inventory_adjustments` | B/H | `id`; UNIQUE tenant/idempotency y sucursal/número | Borrador y confirmación autorizada; evidencia de aprobación versionada; la confirmación genera movimientos |
| `inventory_adjustment_items` | B/H | `id`; UNIQUE tenant/ajuste/producto | Diferencia calculada por servidor; FK al movimiento generado y producto/sucursal del padre |
| `stock_counts` | B | `id`; UNIQUE tenant/sucursal/número e idempotencia | Sesiones de conteo completo/parcial/cíclico; corte y conciliación |
| `stock_count_items` | B | `id`; UNIQUE tenant/conteo/producto | Conteo/recuento; no contado no equivale a cero; movimiento solo al conciliar |
| `stock_reservations` | B | `id` | Pedido, sucursal, estado, expiración; reserva no mayor al disponible bajo bloqueo transaccional |
| `stock_reservation_items` | B | `id`; UNIQUE tenant/reserva/renglón de pedido | Cantidad reservada/consumida/liberada; no exceder saldo; detalle físico en diccionario de pedidos |
| `stock_reservation_events` | H/B | `id`; idempotencia única | Alta, renovación, consumo, liberación, expiración |
| `stock_transfers` | B, doble sucursal | `id`; UNIQUE tenant/número; claves candidatas origen/destino | Origen y destino distintos, ambos del mismo tenant; evidencia de aprobación |
| `stock_transfer_items` | B | `id`; UNIQUE tenant/transferencia/producto | Cantidad/costo origen; clave candidata de producto/unidad para despachos y recepciones |
| `stock_transfer_dispatches` | H/B origen | `id`; idempotencia; UNIQUE tenant/id/transferencia/origen | Despacho reduce stock origen y crea tránsito atómicamente |
| `stock_transfer_dispatch_items` | H/B origen | `id`; UNIQUE tenant/sucursal/producto/id | Cantidad despachada por renglón; enlaza movimiento y evento de costo de origen |
| `stock_transfer_receipts` | H/B destino | `id`; idempotencia; UNIQUE tenant/id/transferencia/destino | Una o varias recepciones parciales; solo recibido ingresa a destino |
| `stock_transfer_receipt_items` | H/B destino | `id`; UNIQUE tenant/sucursal/producto/id | Cantidad recibida por renglón; acumulado no supera despachado |
| `stock_transfer_discrepancies` | H/B | `id`; UNIQUE tenant/id | Hecho inmutable de detección de faltante/daño/pérdida |
| `stock_transfer_discrepancy_events` | H/B | `id`; UNIQUE tenant/id, discrepancia/secuencia e idempotencia | Ledger append-only de resoluciones, reaperturas y compensaciones; fuente tipada |
| `stock_transfer_charges` | B | `id` | Flete/gasto relacionado, separado de mercadería |
| `stock_transfer_charge_allocations` | H/B | `id` | Prorrateo por importe, cantidad o peso; no duplicar capitalización |

### Finanzas (48)

| Entidad | Ámbito | PK/UNIQUE declarada | Relación / invariante |
|---|---|---|---|
| `suppliers` | T | `id`; claves externas normalizadas únicas cuando aplique | Agenda común |
| `purchases` | B | `id`; UNIQUE(`business_id,branch_id,purchase_number`); documento externo único parcial cuando aplique | Documento de compra; efecto financiero explícito; no genera stock |
| `purchase_items` | B | `id` | Cantidad solicitada, recibida y pendiente |
| `purchase_receipts` | B/H | `id`; idempotencia única | Recepciones parciales; afecta stock y costo atómicamente |
| `purchase_receipt_items` | B/H | `id` | Cantidad presentada/aceptada/rechazada; solo aceptada genera stock y costo |
| `purchase_receipt_discrepancies` | H/B | `id`; idempotencia única | Faltantes, sobrantes, daños y rechazos; fila base inmutable al confirmar |
| `purchase_receipt_discrepancy_events` | H/B | `id`; idempotencia única | Resolución append-only; estado actual derivado de eventos |
| `purchase_item_closures` | H/B | `id`; idempotencia única | Cierre autorizado de cantidad no recibida; no altera stock ni deuda |
| `purchase_returns` | B/H | `id` | Vinculada a compra y sucursal; parcial o total |
| `purchase_return_items` | B/H | `id` | Salida física por cantidad aceptada y disponible; evento de costo vinculado |
| `clients` | T | `id` | Ficha única por comercio, no por sucursal |
| `sales` | B/H | `id`; UNIQUE idempotencia y número por sucursal | Documento interno de una sucursal; snapshots; confirmación atómica con inventario/costo y obligación |
| `sale_items` | B/H | `id`; UNIQUE(`business_id,sale_id,line_number`) | Snapshot de producto/presentación, unidad, cantidad, costo, precio, descuentos e impuestos |
| `sale_payment_components` | B/H | `id`; UNIQUE venta/secuencia e idempotencia | Cobros iniciales de venta, también mostrador sin cliente; fuente tipada de caja/fondos |
| `sale_fulfillment_events` | H/B | `id`; UNIQUE por renglón/secuencia e idempotencia | Evidencia append-only de entrega/no entrega de ventas directas; condición para cancelar sin entrega |
| `sale_returns` | B/H | `id`; idempotencia única | Devolución parcial/total vinculada a venta; crédito del mismo cliente |
| `sale_reversals` | B/H | `id`; UNIQUE por venta revertida e idempotencia | Cancelación integral de venta confirmada, solo antes de entrega/retirada; expediente compensatorio tipado |
| `sale_reversal_items` | B/H | `id`; UNIQUE reversión/renglón original | Detalle completo de renglones de venta; fuente tipada de inventario/costo compensatorio |
| `sale_reversal_refund_components` | B/H | `id`; UNIQUE reversión/secuencia e idempotencia | Distribución de reintegros por componente inicial o aplicación de cobro posterior; fuente tipada de salida de caja/fondos |
| `receivable_adjustments` | H/T | `id`; UNIQUE por reversión de venta e idempotencia | Asiento compensatorio append-only de obligación por cancelación integral; no mueve caja |
| `sale_return_items` | B/H | `id` | Acumulado devuelto no supera vendido; snapshots y disposición física |
| `sale_item_tax_snapshots` | B/H | `id` | Snapshot administrativo de tasas/bases por renglón; no fiscal |
| `sale_discount_allocations` | B/H | `id` | Asignación de descuentos por renglón mediante mayores restos |
| `sale_return_receipts` | B/H | `id`; idempotencia única | Recepción física parcial; solo cantidad usable ingresa a stock |
| `business_credit_policies` | T | `id`; una versión vigente por comercio | Límite, plazo, gracia y zona horaria general con vigencias |
| `client_credit_settings` | T | `id`; una versión vigente por cliente | Override opcional de límite/plazo/gracia; NULL hereda |
| `credit_policy_events` | H/T | `id`; idempotencia única | Historial append-only de políticas y overrides |
| `credit_authorizations` | B/H | `id`; idempotencia única | Excepción puntual de límite/mora vinculada a una venta |
| `payment_promises` | T | `id`; UNIQUE parcial cliente/comercio activo | Una promesa activa por cliente; no es pago ni reduce deuda |
| `payment_promise_receivables` | H/T | `id`; UNIQUE promesa/obligación | Asociación sin efecto financiero; documentos del mismo cliente |
| `payment_promise_events` | H/T | `id`; idempotencia única | Historial append-only; cambios/cancelación/cumplimiento/incumplimiento |
| `account_statement_exports` | H/T | `id` | Snapshot de estado de cuenta vinculado a report_runs y, cuando exista archivo, a report_exports; no duplica el artefacto |
| `receivables` | B/H | `id`; UNIQUE(`business_id,sale_id`) | Obligación por venta; sucursal de origen; cuenta consolidada por cliente/comercio |
| `receivable_payments` | B/H | `id`; idempotencia única y número por sucursal | Cobro independiente, puede aplicarse a varias obligaciones; sucursal receptora |
| `payment_components` | B/H | `id` | Componentes de cobros de clientes; suma exacta igual al cobro |
| `receivable_applications` | B/H | `id`; idempotencia única | Aplicación pago-obligación; puede cruzar sucursales con permisos |
| `customer_credit_ledger` | H/B | `id`; idempotencia única | Ledger append-only consolidado por cliente; origen/ejecución conserva sucursal |
| `payables` | B | `id`; UNIQUE(`business_id,purchase_id`) | Obligación por documento financiero; cuenta corriente consolidada por proveedor/comercio |
| `supplier_payments` | B/H | `id`; idempotencia única | Pago independiente; permite aplicar a varias obligaciones y generar crédito excedente |
| `supplier_payment_components` | B/H | `id` | Medios de pago; suma igual al total; caja/fondos de sucursal pagadora |
| `supplier_payment_reversals` | B/H | `id`; idempotencia única | Reversión total/parcial de pago confirmado; compensa aplicaciones, créditos y fondos |
| `supplier_payment_reversal_components` | B/H | `id` | Importe revertido por componente original; fuente tipada de reintegro a caja/fondos |
| `payable_applications` | H/T | `id`; idempotencia única | Aplicación de pago/crédito a obligación; conserva sucursal pagadora y de origen |
| `supplier_credit_ledger` | H/T | `id`; idempotencia única | Anticipos, excedentes, notas de crédito, reintegros y reversos; las aplicaciones se registran en `payable_applications` |
| `expenses` | T/B | `id` | Gasto de comercio o imputado a sucursal, con fuente única |
| `expense_payments` | B/H | `id` | Pagos parciales y medios |
| `expense_allocations` | H/T | `id` | Distribución de gasto entre sucursales o costos sin duplicar gasto |
| `acquisition_cost_allocations` | H/B | `id` | Asignación de flete/otros costos a recepción y productos |

### Cajas y fondos (20)

| Entidad | Ámbito | PK/UNIQUE declarada | Relación / invariante |
|---|---|---|---|
| `cash_registers` | B | `id`; UNIQUE(`business_id,branch_id,code`) | Caja física de una sucursal; baja lógica, no borrado con historia |
| `cash_sessions` | B/H | `id`; UNIQUE caja/número; índice único parcial sesión no finalizada | Apertura online; cierre pendiente bloquea otra sesión hasta procesar |
| `cash_session_events` | H/T | `id`; idempotencia por evento | Eventos append-only de apertura, cierre, conflicto, reapertura y conciliación |
| `cash_session_closures` | B/H | `id`; UNIQUE sesión/cierre | Snapshot inmutable del cierre, secuencia offline y corte de movimientos |
| `cash_movements` | B/H | `id`; idempotencia y FK fuente únicas | Ledger de efectivo; componentes fuente concretos; saldo derivado |
| `cash_counts` | B/H | `id`; UNIQUE sesión/número | Cabecera de arqueo intermedio, sorpresa o cierre |
| `cash_count_items` | B/H | `id` | Detalle por medio/denominación; contado vs teórico al corte |
| `cash_count_adjustments` | B/H | `id`; idempotencia única; movimiento publicado único | Aprobación/rechazo de regularización de diferencia; publicación genera un cash_movement |
| `internal_cash_transfers` | B/H | `id`; número único por comercio | Transferencia física entre cajas con despacho y recepción separados |
| `internal_cash_transfer_events` | H/T | `id`; idempotencia por evento | Eventos append-only de despacho, recepción parcial y resolución |
| `payment_methods` | T | `id` | Catálogo de medios con clasificación de efecto efectivo/fondos/liquidación |
| `branch_payment_methods` | B | UNIQUE(`business_id,branch_id,payment_method_id`) | Habilitación e historial por sucursal |
| `fund_accounts` | T/B | `id`; UNIQUE comercio/alcance/código | Cuentas bancarias, operadores, billeteras y clearing; alcance explícito |
| `fund_movements` | B/H o T/H | `id`; idempotencia y FK fuente únicas | Ledger append-only de fondos no físicos y partidas pendientes |
| `fund_transfers` | T/B | `id`; número único por comercio | Transferencias entre cuentas propias; débito/crédito vinculados |
| `cash_fund_transfers` | B/H | `id`; número único por comercio | Depósito/retiro entre caja y cuenta; efectivo/fondo en tránsito |
| `settlements` | T/B | `id`; referencia externa única por cuenta cuando exista | Liquidación de operador, bruto, comisiones, retenciones y neto |
| `settlement_items` | T/B | `id`; UNIQUE componente/liquidación compatible | Componentes incluidos en liquidación sin duplicación |
| `settlement_adjustments` | H/T | `id` | Comisión, retención, contracargo, diferencia y ajuste independiente |
| `expense_payment_components` | B/H | `id`; UNIQUE pago/número de componente | Desglose multimedio del pago de gasto; FK a caja o fondos |

### Club (11)

| Entidad | Ámbito | PK/UNIQUE declarada | Relación / invariante |
|---|---|---|---|
| `loyalty_programs` | T | `id`; una configuración vigente por comercio | Reglas versionadas comunes a todas las sucursales |
| `loyalty_program_events` | H/T | `id`; idempotencia única | Historial append-only de cambios de configuración y vigencias |
| `loyalty_memberships` | T | `id`; UNIQUE(`business_id,client_id`) | Socio vinculado a cliente común; teléfono normalizado único entre membresías activas |
| `loyalty_membership_events` | H/T | `id`; idempotencia única | Alta, activación, suspensión y baja lógica auditables |
| `loyalty_point_lots` | H/T | `id` | Lotes de acreditación; vencimiento fijado y saldo derivado |
| `loyalty_point_ledger` | H/T | `id`; idempotencia única | Ledger append-only de créditos, débitos, vencimientos, reversiones y ajustes |
| `loyalty_lot_consumptions` | H/T | `id`; idempotencia y vínculo lote/débito | Distribución FEFO de cada débito entre lotes |
| `loyalty_rewards` | T | `id` | Catálogo común de recompensas |
| `loyalty_redemptions` | B/H | `id`; idempotencia única | Canje online en sucursal; débito y consumos atómicos |
| `loyalty_redemption_events` | H/B | `id`; idempotencia única | Confirmación, rechazo y reversión compensatoria |
| `loyalty_point_expiration_runs` | X/T | `id`; clave de ventana única | Ejecuciones reanudables de vencimientos por lote |

### Pedidos y entregas (12)

| Entidad | Ámbito | PK/UNIQUE declarada | Relación / invariante |
|---|---|---|---|
| `catalog_settings` | T | PK(`business_id`) | Estado, marca, contacto y configuración |
| `catalog_products` | T | `id`; UNIQUE(`business_id,product_id`) | Publicación explícita del producto |
| `catalog_product_media` | T | `id` | Archivos privados y orden editorial |
| `web_orders` | T/B | `id` | Pedido recibido, sucursal/modalidad y snapshot |
| `web_order_items` | T/B | `id` | Snapshot de producto, presentación, cantidad y precio |
| `web_order_events` | H/T | `id` | Historial de estado, actor, motivo y fecha |
| `order_partial_proposals` | H/T | `id` | Propuesta parcial y respuesta explícita del cliente |
| `order_deliveries` | B/H | `id` | Entrega parcial, sucursal, modalidad, fecha y responsable |
| `order_delivery_items` | B/H | `id` | Cantidad entregada acumulada no supera aceptada |
| `delivery_sales` | H/B | `id`; UNIQUE(`business_id,delivery_id`) | Una entrega genera como máximo una venta |
| `order_shipping_charges` | T/B | `id` | Tarifa aplicada y snapshot |
| `order_shipping_allocations` | H/B | `id` | Distribución de envío entre entregas/ventas sin duplicar |

### Producción (7)

| Entidad | Ámbito | PK/UNIQUE declarada | Relación / invariante |
|---|---|---|---|
| `recipes` | T | `id` | Receta común versionada |
| `recipe_items` | T | `id` | Ingredientes y cantidades |
| `production_orders` | B/H | `id` | Ejecución en una sucursal |
| `production_consumptions` | B/H | `id` | Consumo de componentes |
| `production_outputs` | B/H | `id` | Salida de producto terminado |
| `combos` | T | `id` | Composición lógica del catálogo; cambios versionados/snapshot al vender |
| `combo_items` | T | `id` | Componentes con FK tenant-safe a combo/producto; cantidades y orden; snapshot al vender |

### Operación SaaS (39)

| Entidad | Ámbito | PK/UNIQUE declarada | Relación / invariante |
|---|---|---|---|
| `subscription_plans` | G plataforma | `id`; código/versión única | Catálogo versionado de planes SaaS, lectura de campos publicables y escritura exclusiva de plataforma |
| `subscriptions` | G/H plataforma (asociada a tenant) | `id`; una vigente por comercio | Estado contractual autoritativo en plano de control; `business_id` identifica el comercio pero no concede escritura/RLS tenant directa; proyección de consulta tenant-safe |
| `subscription_periods` | G/H plataforma | `id`; no solapamiento por suscripción | Períodos mensuales, plan/precio/moneda/beneficios snapshot y vencimiento; acceso tenant mediante servicio/proyección |
| `subscription_invoices` | G/H plataforma | `id`; referencia documental única | Cargos SaaS emitidos por la plataforma; no son documentos del tenant |
| `subscription_payments` | G/H plataforma | `id`; idempotencia y referencia externa | Pagos recibidos por plataforma, confirmación y conciliación |
| `subscription_payment_applications` | G/H plataforma | `id`; idempotencia | Aplicaciones parciales/total a facturas SaaS; sin ledger tenant |
| `subscription_events` | G/H plataforma | `id`; append-only | Historial contractual autoritativo; lectura limitada al comercio mediante servicio/proyección |
| `subscription_notices` | G/X plataforma | `id`; idempotencia por evento/tenant/tipo | Intención/planificación del aviso SaaS; la entrega real se materializa en `notifications` y `notification_deliveries`, sin duplicar estado de proveedor/canal |
| `subscription_access_grants` | G/X plataforma | `id`; dispositivo/tenant/vigencia | Grant emitido por plano de control; se entrega al dispositivo por API, sin lectura/escritura directa de tabla desde tenant |
| `subscription_retention_jobs` | G/X plataforma | `id`; claim/idempotencia | Evaluación y ejecución de ventana postcancelación y cierre |
| `subscription_retention_events` | G/H plataforma | `id`; append-only | Evidencia de exportación, bloqueo, conservación, anonimización y baja |
| `subscription_adjustments` | G/H plataforma (opcional) | `id`; referencia contractual | Créditos/descuentos/notas de plataforma, si se aprueban |
| `subscription_backup_jobs` | G/X (opcional) | `id`; reutilizar jobs comunes si existen | Seguimiento técnico de backups/restauraciones; no duplicar motor de jobs |
| `import_runs` | X/T | `id` | Tipo, archivo, mapeo, estado y resumen |
| `import_rows` | X/T | `id` | Resultado por fila, acción y errores |
| `stored_files` | T | `id`; hash/versión | Objeto privado; tenant propietario y metadatos |
| `report_runs` | X/T | `id`; idempotencia/correlación por tenant | Código/versión del informe, actor/membresía, filtros validados, alcance y sucursales fijadas, corte server-side, estado y resultado mínimo; sin SQL arbitrario |
| `report_exports` | X/T | `id` | FK tenant-safe a report_runs; artefacto privado, formato, hash/tamaño, estado, expiración/revocación y descarga reautorizada |
| `notifications` | X/T | `id` | Evento y destinatario lógico |
| `notification_preferences` | T | PK(`business_id,user_id,channel,event_type`) | Preferencias de usuario/canal |
| `notification_groups` | T | `id`; UNIQUE(`business_id,code`) | Grupos tenant-scoped para destinatarios; no son roles ni conceden permisos |
| `notification_group_memberships` | T/H | `id`; asignación vigente única por grupo/membresía | Integrantes con vigencia/revocación; FK compuestas tenant-safe; solo membresías activas elegibles |
| `notification_deliveries` | X/T | `id`; idempotencia por evento/destinatario/canal | Entregas tenant-scoped; los avisos SaaS se materializan por servicio en el tenant destinatario, después de validar su membresía; no almacena secretos del proveedor |
| `business_device_registrations` | X/T | `id`; UNIQUE(`business_id,device_id`) | Vincula dispositivo global con un comercio y usuario/membresía autorizados; revocable |
| `device_sync_cursors` | X/T | `id` | Versiones/cursor de datos y configuración |
| `sync_operations` | X/T | `id`; UNIQUE(`business_id,device_registration_id,idempotency_key`), UNIQUE por client_operation_id y secuencia de dispositivo | Payload inmutable versionado, hash canónico, dispositivo, secuencia, estado y respuesta terminal persistida |
| `sync_conflicts` | X/T | `id` | Entidad, operación, motivo, revisión y resolución |
| `audit_events` | H/T + G/H plataforma | `id` | Libro append-only común; eventos tenant y eventos de plataforma con ámbito explícito, sin tenant ficticio |
| `security_alerts` | X/T | `id`; idempotencia/deduplicación por tenant y regla | Alerta derivada, origen, severidad, estado de atención y política/versión aplicada |
| `security_alert_events` | H/T | `id`; correlación por tenant | Historial append-only de creación, reclasificación, revisión, atención y transiciones |
| `security_alert_policies` | T | `id`; clave por comercio/severidad | Política lógica de alertas y escalamiento por comercio |
| `security_alert_policy_versions` | H/T | `id`; versión única por política | Configuración inmutable, vigencia, canales, intervalos y reglas aplicadas |
| `security_alert_escalation_stages` | H/T | `id`; orden único por versión | Etapas y plazos de escalamiento, incluida reiteración final |
| `security_alert_recipient_assignments` | H/T | `id` | Asignaciones principales/respaldo por etapa, tipo de destinatario, referencia y alcance |
| `security_alert_escalation_runs` | H/T | `id`; idempotencia/ordinal por alerta-etapa | Ejecuciones de etapa/reiteración, transición y resultado de resolución |
| `security_alert_escalation_recipients` | H/T | `id`; deduplicación por ejecución/usuario/canal | Snapshot de destinatarios efectivos, procedencia, suplencia y canales |
| `security_alert_configuration_incidents` | X/T | `id`; incidente activo único por alerta/etapa | Ausencia de destinatarios efectivos en etapa final; resolución separada de alerta original |
| `security_alert_preventions` | X/T | `id`; episodio correlacionado | Riesgo preventivo de pérdida de destinatarios y resolución/recurrencia |
| `security_alert_prevention_events` | H/T | `id` | Historial append-only de detección, reevaluación, resolución y reapertura |

### Moneda y globales (1)

| Entidad | Ámbito | PK/UNIQUE declarada | Relación / invariante |
|---|---|---|---|
| `currency_definitions` | G | UNIQUE(code) | Catálogo global de monedas; integridad referencial y política de cambios pendientes. |

## Brechas prioritarias ya detectadas

- Diccionario físico preliminar incorporado: `security_alert_prevention_events` en `docs/DICCIONARIO_FISICO_EVENTOS_PREVENCION_ALERTAS.md`; no equivale a cierre físico ni a DDL.
- Diccionarios preliminares incorporados: `import_runs` y `import_rows` en conjunto; `notification_preferences`. Sus pendientes físicos y de validación se mantienen en las respectivas fichas.
- Con referencias parciales o fichas preliminares aún incompletas: `business_settings`, `branch_settings`, `stock_transfer_charges`, `stock_transfer_charge_allocations`, `expenses`, `expense_payments`, `expense_allocations`, `expense_payment_components`, `subscription_backup_jobs`, `currency_definitions`.
- `currency_definitions` cuenta con ficha física preliminar en `docs/DICCIONARIO_FISICO_MONEDAS.md`. Se documentan su alcance global, UNIQUE(code), moneda funcional y referencias de precios; siguen pendientes PK definitiva, FK explícita desde `business_settings`, catálogo/versionado, inventario completo de `currency_code`, moneda snapshot de costos y precisión monetaria por dominio.
- `security_alert_prevention_events` se conserva preliminarmente como ledger append-only separado de `security_alert_preventions`, para no sobrescribir detección, reevaluación, resolución y reapertura. Quedan pendientes FK/índices exactos, taxonomías, criterio de recurrencia, retención y validación PostgreSQL.
- La cobertura RLS debe desglosarse por tabla, rol y operación, con `USING`, `WITH CHECK`, grants, funciones permitidas y pruebas con roles runtime.
- Para entidades raíz/globales sin FK saliente, documentar N/A con justificación.

## Orden de cierre

1. Completar las fichas ausentes y parciales.
2. Resolver las decisiones de moneda y eventos de prevención.
3. Extender auditorías columna por columna a las 110 entidades no incluidas en las auditorías específicas actuales.
4. Cerrar por entidad columnas, tipos, nulabilidad, defaults, PK, UNIQUE/candidate keys, FK, CHECK/XOR, índices, mutabilidad, RLS y pruebas.
5. Descomponer perfiles RLS y validarlos con PostgreSQL y roles reales.
6. Preparar plan de migración por dominio solo después de cerrar las brechas y obtener autorización específica para DDL.

No se consultó PostgreSQL ni se ejecutó SQL. No se generó DDL, no se migraron datos y M06 sigue bloqueado.
