# Matriz maestra de entidades — modelo PostgreSQL NaturalGestion

**Estado:** especificación relacional para revisión; no es DDL ni acredita implementación.  
**Ámbito:** multiempresa y multisucursal desde la primera versión.  
**Regla común:** las tablas tenant-scoped incorporan `business_id`; las de sucursal incorporan además `branch_id`. Las relaciones comerciales usan FK compuestas para impedir cruces entre comercios. UUID como PK salvo catálogos globales controlados. Importes `NUMERIC`, cantidades `NUMERIC` según unidad; fechas en UTC.

La matriz de relaciones, claves foráneas, restricciones declarativas, invariantes transaccionales, concurrencia, idempotencia y borrado se desarrolla en [MATRIZ_RELACIONES_CLAVES_FORANEAS_RESTRICCIONES.md](MATRIZ_RELACIONES_CLAVES_FORANEAS_RESTRICCIONES.md). Ese documento no reemplaza esta lista maestra ni constituye DDL.

## 1. Convenciones de ámbito y ciclo de vida

| Código | Ámbito | Claves de pertenencia |
|---|---|---|
| G | Global/plataforma | PK global; sin `business_id` |
| T | Comercio/tenant | `business_id`, PK y FK compuestas con tenant |
| B | Sucursal | `business_id + branch_id`, además de PK |
| H | Histórico/ledger | T o B; append-only, reversión compensatoria |
| X | Integración/operación técnica | Tenant y/o dispositivo; retención operacional definida |

- **G:** identidades globales, catálogo de permisos y definiciones de planes.
- **T:** catálogo compartido del comercio, clientes, proveedores, configuración comercial y Club.
- **B:** stock, cajas, operaciones y costos de cada sucursal.
- **H:** movimientos confirmados no se actualizan ni eliminan; correcciones por eventos compensatorios.
- **X:** importaciones, sincronización, exportaciones, notificaciones y auditoría; payloads sensibles minimizados y con retención explícita.

Las filas de catálogo compartido no se duplican por sucursal. El acceso a una sucursal requiere membresía activa, permiso y alcance válido.

## 2. Identidad, tenant y autorización

| Entidad propuesta | Ámbito | PK / unicidad principal | Relaciones y restricciones |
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

**Titularidad, invitaciones y seguridad:** los períodos de titularidad, transferencias, invitaciones, recuperación excepcional, sesiones y dispositivos se detallan físicamente en [DICCIONARIO_FISICO_GOBIERNO_IDENTIDAD_SESIONES.md](DICCIONARIO_FISICO_GOBIERNO_IDENTIDAD_SESIONES.md). El expediente de recuperación es de plataforma y no se abre a roles comerciales.

**Autorización:** no basta con FK/RLS. Cada solicitud valida identidad, membresía activa, rol/permisos, alcance de sucursal y estado de suscripción. Contexto tenant se establece por transacción; rol DB no puede omitir RLS.

El diccionario físico de catálogo, unidades, presentaciones, precios y costos se desarrolla en [DICCIONARIO_FISICO_CATALOGO_PRECIOS_COSTOS.md](DICCIONARIO_FISICO_CATALOGO_PRECIOS_COSTOS.md).

## 3. Catálogo, precios y costos

| Entidad propuesta | Ámbito | PK / unicidad principal | Relaciones y restricciones |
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

Precios y costos son conceptos distintos. Precio efectivo: excepción vigente por producto/presentación/sucursal, si existe; de lo contrario, precio general de la misma versión. Las listas tienen versiones publicadas inmutables. El costo se lleva por sucursal aunque el método se elija por comercio. El catálogo de unidades globales se separa de las unidades instanciadas por comercio para evitar una política RLS mixta.

## 4. Inventario, reservas y transferencias

| Entidad propuesta | Ámbito | PK / unicidad principal | Relaciones y restricciones |
|---|---|---|---|
| `inventory_balances` | B | PK `(business_id,branch_id,product_id)` | Proyección reconciliable; FK al último movimiento con clave candidata tenant/sucursal/producto |
| `inventory_movements` | H/B | `id`; UNIQUE tenant/idempotency, tenant/sucursal/producto/secuencia e identidad compuesta | Libro append-only; secuencia por producto/sucursal; fuentes tipadas y compensaciones tenant-safe |
| `inventory_adjustments` | B/H | `id`; UNIQUE tenant/idempotency y sucursal/número | Borrador y confirmación autorizada; evidencia de aprobación versionada; la confirmación genera movimientos |
| `inventory_adjustment_items` | B/H | `id`; UNIQUE tenant/ajuste/producto | Diferencia calculada por servidor; FK al movimiento generado y producto/sucursal del padre |
| `stock_counts` | B | `id`; UNIQUE tenant/sucursal/número e idempotencia | Sesiones de conteo completo/parcial/cíclico; corte y conciliación |
| `stock_count_items` | B/H | `id`; UNIQUE tenant/conteo/producto | Conteo/recuento; no contado no equivale a cero; movimiento solo al conciliar |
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

Transferencias: destino recibe costo contable de origen al despacho. Flete solo se incorpora al costo si se decide explícitamente, guardando base y prorrateo. Cantidad en tránsito no es stock disponible. El detalle físico de saldos, movimientos, ajustes, conteos, despachos, recepciones parciales, diferencias, reservas y conciliación con costos se especifica en [DICCIONARIO_FISICO_INVENTARIO_MOVIMIENTOS.md](DICCIONARIO_FISICO_INVENTARIO_MOVIMIENTOS.md).

## 5. Compras, proveedores, ventas y cuentas corrientes

| Entidad propuesta | Ámbito | PK / unicidad principal | Relaciones y restricciones |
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

Las deudas y créditos se derivan de documentos, pagos y aplicaciones; no se almacenan como un booleano editable. En v1 se permite registrar ventas y cobros asociados offline; compras, recepciones, devoluciones, anticipos, créditos, aplicaciones de crédito y excepciones de crédito son online only. El detalle físico de compras/proveedores se define en [DICCIONARIO_FISICO_COMPRAS_PROVEEDORES_RECEPCIONES.md](DICCIONARIO_FISICO_COMPRAS_PROVEEDORES_RECEPCIONES.md) y el de ventas/clientes/cobros en [DICCIONARIO_FISICO_VENTAS_CLIENTES_COBROS.md](DICCIONARIO_FISICO_VENTAS_CLIENTES_COBROS.md). La tabla `payment_components` corresponde al flujo de cobros de clientes; los pagos a proveedores usan `supplier_payment_components` para mantener FK concretas.

## 6. Cajas, fondos y conciliación

| Entidad propuesta | Ámbito | PK / unicidad principal | Relaciones y restricciones |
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
| `expense_payment_components` | B/H | `id`; UNIQUE candidato `(business_id, expense_payment_id, component_sequence)` | Desglose multimedio del pago de gasto; caja/fondos referencia al componente como fuente tipada |

La apertura requiere validación online y exclusividad server-side. Una sesión confirmada puede operar offline; cierre offline queda pendiente y bloquea nueva apertura hasta procesarse. Las diferencias no reescriben movimientos originales. El efectivo físico se mantiene en cash_movements; fondos bancarios/electrónicos en fund_movements; no se duplica el mismo efecto. Los depósitos y retiros entre ambos universos usan cash_fund_transfers. El detalle físico está en [DICCIONARIO_FISICO_CAJAS_FONDOS_ARQUEOS.md](DICCIONARIO_FISICO_CAJAS_FONDOS_ARQUEOS.md).

## 7. Club de beneficios

| Entidad propuesta | Ámbito | PK / unicidad principal | Relaciones y restricciones |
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

La reversión de puntos ya gastados puede producir saldo negativo; futuras acreditaciones compensan primero esa deuda. La devolución comercial no se bloquea por falta de puntos. El crédito monetario por devolución permanece en `customer_credit_ledger`; el efecto de puntos se registra exclusivamente en `loyalty_point_ledger`. Canjes offline fuera de v1. El detalle físico se especifica en [DICCIONARIO_FISICO_CLUB_BENEFICIOS.md](DICCIONARIO_FISICO_CLUB_BENEFICIOS.md).

## 8. Pedidos, catálogo y entregas

| Entidad propuesta | Ámbito | PK / unicidad principal | Relaciones y restricciones |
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

Reservas de 48 horas por defecto, configurables por comercio; se crean solo si el comercio las confirma al aceptar. Expiración libera remanente pero no cancela pedido. Cada entrega parcial puede originar una venta independiente.

La revisión física [REVISION_FISICA_RELACIONAL_PEDIDOS_RESERVAS_CATALOGO_ENTREGAS_PRODUCCION.md](REVISION_FISICA_RELACIONAL_PEDIDOS_RESERVAS_CATALOGO_ENTREGAS_PRODUCCION.md) precisa FK tenant/sucursal, claves candidatas, idempotencia, snapshots, transacciones y controles agregados de estas entidades. No incorpora entidades nuevas en esa revisión; el inventario global vigente es de 202. Quedan bloqueados antes del DDL el algoritmo de distribución de cargos de envío entre entregas parciales y el tratamiento de stock de combos.

## 9. Producción y combos

| Entidad propuesta | Ámbito | PK / unicidad principal | Relaciones y restricciones |
|---|---|---|---|
| `recipes` | T | `id` | Receta común versionada |
| `recipe_items` | T | `id` | Ingredientes y cantidades |
| `production_orders` | B/H | `id` | Ejecución en una sucursal |
| `production_consumptions` | B/H | `id` | Consumo de componentes |
| `production_outputs` | B/H | `id` | Salida de producto terminado |
| `combos` | T | `id` | Composición lógica del catálogo; cambios versionados/snapshot al vender |
| `combo_items` | T | `id` | Componentes con FK tenant-safe a combo/producto; cantidades y orden; snapshot al vender |

Consumo y producción deben confirmarse atómicamente en una sola sucursal. Recetas y costos deben quedar versionados para preservar historia.

## 10. SaaS, importaciones, archivos, informes y sincronización

| Entidad propuesta | Ámbito | PK / unicidad principal | Relaciones y restricciones |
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

**Cierre relacional de suscripciones:** la tabla anterior es el inventario conceptual, no basta como contrato de FK. Aplicar [REVISION_FISICA_RELACIONAL_SUSCRIPCIONES_FACTURACION_CONTINUIDAD.md](REVISION_FISICA_RELACIONAL_SUSCRIPCIONES_FACTURACION_CONTINUIDAD.md): UNIQUE parcial de contrato por comercio para todos los estados no finalizados; períodos sin solapamiento por comercio; factura vinculada al período/contrato/tenant; pagos únicos por proveedor/cuenta/ambiente; aplicaciones con FK compuestas a pago y factura del mismo comercio, moneda y sumas controladas; eventos atómicos con transición; avisos idempotentes; grants tenant-dispositivo ≤72 h; jobs de retención con claim/lease. El estado contractual y las revocaciones son autoritativos en el plano de control y no se revierten al restaurar un tenant. No agregar entidades ni alterar el conteo vigente de 202 sin una revisión formal de la matriz.

| `import_runs` | X/T | `id` | Tipo, archivo, mapeo, estado y resumen |
| `import_rows` | X/T | `id` | Resultado por fila, acción y errores |
| `stored_files` | X/T | `id`; hash/versión | Objeto privado; tenant propietario y metadatos |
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
| `security_alert_recipient_assignments` | T | `id` | Asignaciones principales/respaldo por etapa, tipo de destinatario, referencia y alcance |
| `security_alert_escalation_runs` | X/T | `id`; idempotencia/ordinal por alerta-etapa | Ejecuciones de etapa/reiteración, transición y resultado de resolución |
| `security_alert_escalation_recipients` | H/T | `id`; deduplicación por ejecución/usuario/canal | Snapshot de destinatarios efectivos, procedencia, suplencia y canales |
| `security_alert_configuration_incidents` | X/T | `id`; incidente activo único por alerta/etapa | Ausencia de destinatarios efectivos en etapa final; resolución separada de alerta original |
| `security_alert_preventions` | X/T | `id`; episodio correlacionado | Riesgo preventivo de pérdida de destinatarios y resolución/recurrencia |
| `security_alert_prevention_events` | H/T | `id` | Historial append-only de detección, reevaluación, resolución y reapertura |

Los payloads de sincronización deben versionarse. No usar «última escritura gana» en ventas, caja, inventario ni finanzas. Operaciones offline preservadas hasta resolución.

## Especificación física de informes y exportaciones

El detalle de `report_runs`, `report_exports`, el snapshot especializado `account_statement_exports`, el catálogo versionado, permisos, cortes, RLS, archivos y auditoría se encuentra en [DICCIONARIO_FISICO_INFORMES_CONSULTAS_EXPORTACIONES.md](DICCIONARIO_FISICO_INFORMES_CONSULTAS_EXPORTACIONES.md). No se propone una tabla editable `report_definitions`, una tabla duplicada de eventos de exportación ni programación recurrente para v1.

## 11. Restricciones e invariantes obligatorias

| Invariante | Mecanismo PostgreSQL / aplicación transaccional |
|---|---|
| Ninguna relación cruza comercios | FK compuestas que incluyan `business_id` |
| Ninguna operación usa sucursal ajena | FK compuesta(`business_id,branch_id`) y autorización |
| Una sesión abierta por caja | Índice único parcial por caja donde estado = abierta; apertura con transacción |
| Idempotencia de operaciones | UNIQUE por tenant y clave idempotente; guardar respuesta de aplicación |
| Una entrega genera como máximo una venta | UNIQUE(`business_id,delivery_id`) |
| Cantidad recibida no supera despachada/solicitada | Bloqueo de renglón y validación transaccional |
| Cantidad devuelta no supera cantidad válida pendiente | Bloqueo de renglón y restricción/validación acumulada |
| Reserva no excede stock disponible | Bloqueo de saldo o actualización condicional serializable |
| No doble aplicación de cobro/crédito/pago | Bloqueo de obligación/ledger, saldo derivado y clave idempotente |
| Componentes de pago suman cabecera | Validación diferida/función transaccional; no confiar solo en CHECK entre filas |
| Costo promedio actualizado en orden | Bloqueo por producto/sucursal y secuencia de eventos |
| Lotes Club no se consumen dos veces | Bloqueo de lotes FEFO y UNIQUE de idempotencia |
| No se elimina operación confirmada | Permisos, triggers/funciones y API solo compensatoria |
| Vigencias de precios no se solapan en mismo alcance | EXCLUDE constraint sobre rango temporal y clave de alcance, o mecanismo equivalente |
| Una sucursal principal activa por comercio | Índice único parcial |
| Email global único normalizado | Índice único sobre email normalizado |

## 12. Borrado, retención y privacidad

- Identidades globales: desactivación/revocación; eliminación sujeta a obligaciones legales y relaciones vigentes.
- Comercios y sucursales: baja lógica; no borrar físicamente si existen operaciones.
- Catálogo: baja lógica/versionado; snapshots de documentos conservan descripción y códigos históricos.
- Ledgers y documentos confirmados: append-only y reversión compensatoria.
- Archivos: objetos privados por tenant, referencias auditadas; borrar objeto solo tras verificar que no hay referencias y que venció la retención.
- Datos técnicos/payloads: retención mínima necesaria; no incluir credenciales ni secretos en auditoría.
- Eliminación de tenant: flujo aislado y verificable, respetando ventana aprobada y retenciones legales.

## 13. Decisiones todavía abiertas antes del DDL

No bloquean esta matriz conceptual, pero deben resolverse o parametrizarse antes del esquema final: proveedor y estrategia de autenticación/API; proveedor de pagos SaaS; jurisdicción fiscal y emisión de comprobantes; escalas monetarias y de cantidades por unidad; tratamiento de descuentos, impuestos y ajustes de conciliación; criterio exacto de costos adicionales de compra y devolución; cardinalidad de roles personalizados; RPO/RTO y proveedor/región de backups; formatos y límites de archivos; y reglas detalladas de reservas parcialmente consumidas y prorrateo de envío. La regla comercial de redondeo ya está confirmada: ARS a múltiplos de $0,50 para precios unitarios, renglones y totales, y otras monedas según su escala habitual.

**Criterio de salida:** revisar esta matriz junto con los documentos operativos, convertir las relaciones y restricciones en un diccionario de datos completo y realizar pruebas de aislamiento y concurrencia antes de aprobar DDL. No se ha creado una base de datos ni se han implementado estas entidades.


## Moneda funcional y restricciones monetarias

| Entidad/configuración | Ámbito | Requisito y restricción |
|---|---|---|
| `currency_definitions` | G | `UNIQUE(code)`; catálogo de códigos admitidos, escala monetaria y metadatos de moneda |
| Documentos comerciales y financieros | T/B | Persisten `currency_code` e importes originales; en v1 deben coincidir con moneda funcional vigente del comercio |
| Historial de moneda funcional | H/T | Cambio autorizado, auditado y con vigencia; sin reexpresión automática de operaciones históricas |

En v1 no se permiten operaciones multimoneda dentro de un comercio, conversiones ni diferencias de cambio. Ventas, compras, caja y cuentas corrientes operan en la moneda funcional. El diseño deberá contemplar escalas y redondeos por moneda/tipo de importe; no asumir universalmente dos decimales. Una futura etapa podrá agregar tipos de cambio, moneda de liquidación y diferencias de cambio sin sobrescribir snapshots originales.

## Precisión numérica y monetaria (decisión confirmada)

| Dominio / entidad | Requisito de precisión |
|---|---|
| Unidades de medida y cantidades de documentos/stock | Precisión asociada a la unidad; referencia inicial de hasta 3 decimales para peso/volumen, con mayor precisión interna admitida cuando sea necesaria |
| Precios y costos unitarios | Hasta 4 decimales internos como referencia inicial; no truncar y permitir ampliar precisión |
| Importes de documentos, pagos, caja y cuentas | Escala según moneda funcional y catálogo de monedas; no asumir dos decimales universales |
| Cálculos derivados (descuentos, impuestos, márgenes, prorrateos) | Mantener precisión interna suficiente; redondeo determinista en límites definidos |
| Snapshots históricos | Conservar valores, moneda y resultados efectivamente aplicados; no recalcular por cambios posteriores |

Los tipos NUMERIC/DECIMAL y sus escalas concretas se fijarán en el diccionario físico por columna. La regla de redondeo y su secuencia están confirmadas; antes del DDL quedan pendientes los tratamientos de descuentos e impuestos, los ajustes de conciliación y sus tolerancias.

## Descuentos e impuestos: entidades y restricciones

La decisión funcional confirmada requiere que el diccionario físico contemple, como mínimo:

- Descuento por renglón y su importe/base de cálculo.
- Descuento general de cabecera y distribución proporcional persistida por renglón.
- Base imponible por renglón después de descuentos.
- Categoría fiscal, regla/tasa aplicada y versión/vigencia de la regla.
- Uno o varios componentes impositivos por renglón cuando corresponda, con base, tasa/condición e importe calculado.
- Snapshot monetario completo de los valores aplicados en el documento confirmado.
- Ajustes explícitos de conciliación entre detalle y cabecera, con motivo, autoría y trazabilidad.

**Reglas:** el descuento general se asigna proporcionalmente según importes de renglón previos a ese descuento; los impuestos se calculan por renglón sobre la base posterior a descuentos; se conserva el resultado aplicado y nunca se recalculan documentos históricos por cambios posteriores. El redondeo sigue la política aprobada: ARS a múltiplos de $0,50 para precios unitarios, renglones y totales, empates hacia arriba; otras monedas según su escala habitual.

Las tasas, exenciones y categorías fiscales deben ser configurables por jurisdicción y condición fiscal. No se fija ninguna alícuota ni se presume cumplimiento fiscal argentino en esta etapa. Antes del DDL deben definirse las tablas concretas, claves, restricciones y pruebas de cálculo.

### Restricciones de distribución del descuento general

**Decisión confirmada:** aplicar el método de mayores restos para distribuir el descuento de cabecera entre renglones. Las cuotas se calculan proporcionalmente sobre los importes previos al descuento; la asignación inicial toma la parte entera en unidades de redondeo y las unidades residuales se entregan a los mayores restos fraccionarios. Empates por orden original del renglón. La suma de asignaciones debe ser exactamente igual al descuento de cabecera.

El diccionario físico deberá persistir la asignación efectiva por renglón y permitir verificar mediante validación transaccional que la suma coincide con el total de cabecera. El cálculo debe ser determinista y común a servidor/Android.

## Alcance documental y fiscal de v1

**Decisión confirmada:** v1 contempla documentos internos de gestión exclusivamente; no contempla comprobantes fiscales electrónicos ni integración con ARCA. El modelo físico deberá identificar el tipo documental y su condición interna/no fiscal, evitando reutilizarlo como comprobante fiscal autorizado. No se implementan en esta etapa CAE/CAI, numeración fiscal ni estados de autorización tributaria.

Los campos de descuentos, bases e impuestos aprobados para gestión deben conservar su naturaleza informativa/administrativa mientras no exista módulo fiscal. Una futura etapa requerirá entidades y restricciones separadas para comprobantes fiscales, numeración, autorización, respuestas, contingencias y auditoría.

## Medios de pago: entidades y reglas confirmadas

El modelo físico deberá contemplar:

- Catálogo de medios de pago por comercio (incluidos los tipos estándar y los personalizados).
- Relación de habilitación por sucursal, con estado y vigencia si corresponde.
- Detalle/aplicación de pagos con importe, moneda funcional, medio utilizado y snapshots históricos.
- Movimientos de caja asociados a pagos en efectivo u otros movimientos que afecten caja.
- Entidades separadas para cuentas financieras, liquidaciones, comisiones, retenciones y conciliaciones cuando sean aplicables.

Catálogo inicial aprobado: efectivo, transferencia bancaria, tarjeta de débito, tarjeta de crédito, billeteras virtuales y otros medios personalizados por el comercio. La definición pertenece al comercio; la habilitación pertenece a la sucursal. Las FK y restricciones deberán impedir utilizar un medio deshabilitado para nuevas operaciones de esa sucursal, sin invalidar documentos históricos.

No se debe equiparar pago registrado con liquidación/acreditación confirmada. La conciliación de fondos se modelará como proceso separado.


## Cobros múltiples, aplicaciones y anticipos: requisitos relacionales confirmados

El modelo relacional deberá representar separadamente:
- **payments:** cobros efectivamente recibidos, con comercio, sucursal, importe, moneda, fecha, medio y snapshot, usuario, origen y clave idempotente.
- **payment_allocations** (o entidad equivalente): aplicaciones de un pago a ventas/obligaciones, con importe asignado y vínculo al documento destino.
- **customer_credit_accounts / customer_credit_movements** (o entidades equivalentes): anticipos y saldos a favor no aplicados, con origen, saldo y movimientos de aplicación o reversión compensatoria; los créditos por devolución se acreditan al cliente y no admiten reintegro en dinero.
- **Receivables/document balances:** saldo pendiente derivado de documentos y aplicaciones; evitar duplicar saldos autoritativos editables.

Cardinalidad: una venta puede recibir muchas aplicaciones; un pago puede aplicarse a varias ventas; un pago puede conservar una parte sin aplicar como crédito. Las FK compuestas deben garantizar mismo comercio y titular/documento compatible. Constraints y transacciones deben impedir sobreaplicar el saldo de pago/crédito o la obligación. El excedente de un cobro solo se admite si se convierte explícitamente en crédito. Deben contemplarse aplicaciones parciales, reversión compensatoria, idempotencia y concurrencia. Los nombres son conceptuales y deberán cerrarse en el diccionario físico.



## Decisión confirmada: restricción de uso de créditos de clientes

Los importes acreditados por devoluciones de ventas se registrarán como créditos a favor del mismo cliente, vinculados a la devolución y venta originales. Su destino exclusivo será futuras compras del mismo cliente y comercio. No se admitirán reintegros en efectivo ni por el medio de pago original, transferencias a otros clientes ni salidas de caja para cancelar estos créditos.


- Los anticipos y saldos a favor de clientes solo se pueden aplicar a futuras compras del mismo cliente y comercio.
- No se permite reembolsar ese crédito en efectivo, transferirlo a otro cliente ni generar una salida de caja para cancelarlo.
- El saldo disponible se deriva de los anticipos/pagos recibidos menos las aplicaciones y reversiones válidas.
- Cada aplicación referencia el pago de origen y el documento de destino, y conserva comercio, sucursal, usuario, fecha e importe.
- La restricción debe validarse en servidor y en las operaciones online; cualquier operación offline futura deberá respetarla al sincronizar.



## Aclaración confirmada: límite de aplicación de créditos de clientes

- El crédito se aplica automáticamente hasta cubrir el importe pendiente de la compra, sin excederlo.
- Si el saldo a favor es mayor que la compra, el remanente continúa disponible en la cuenta corriente del mismo cliente y comercio.
- No se exige consumir todo el crédito en una única compra.
- El remanente no es reembolsable ni transferible a otro cliente.
- La aplicación debe ser atómica, idempotente y auditable; la suma aplicada no puede superar ni el crédito disponible ni el saldo pendiente del documento.



## Decisión confirmada: múltiples componentes de pago por compra

- Una compra puede cancelarse con crédito del cliente y uno o varios pagos nuevos.
- Los pagos nuevos pueden combinar distintos medios habilitados en la sucursal, por ejemplo efectivo, transferencia, débito, crédito o billetera virtual.
- El crédito se aplica hasta el importe pendiente; el resto se distribuye entre los pagos nuevos.
- La suma de crédito aplicado y pagos imputados no puede superar el importe pendiente de la compra.
- Cada pago y aplicación conserva importe, medio/snapshot, fecha, sucursal, usuario y referencia; el saldo de crédito no utilizado permanece en la cuenta corriente.
- El registro debe ser atómico e idempotente, sin duplicar pagos ni aplicaciones ante reintentos.



## Decisión confirmada: ventas a cuenta corriente sin pago inicial

- Se permite confirmar y entregar una venta sin recibir pago inicial.
- El total impago se registra como saldo pendiente en la cuenta corriente del cliente.
- Los cobros posteriores pueden ser parciales o totales, en uno o varios pagos y con distintos medios.
- Los pagos recibidos y sus aplicaciones al saldo de la venta se registran por separado y con trazabilidad.
- La venta a crédito no genera por sí misma un movimiento de caja ni acredita fondos.
- Límites de crédito, autorizaciones, vencimientos y permisos para vender a cuenta corriente requieren configuración y definición funcional posterior.


## Decisión confirmada: límite de crédito por cliente y excepción autorizada

- Configuración de límite por cliente dentro del comercio, compartida por todas sus sucursales.
- La exposición considera la deuda pendiente consolidada del cliente en el comercio y el importe que la nueva venta dejaría financiado, neto de pagos y créditos aplicados.
- Si la operación alcanza o supera el límite, se bloquea para usuarios sin permiso especial.
- Un usuario autorizado puede aprobar una excepción puntual; la aprobación no modifica el límite ni concede permisos permanentes.
- La excepción queda vinculada a la venta y registra autorizador, fecha/hora, motivo, límite vigente, exposición previa/posterior, importe financiado y sucursal.
- El control debe ser atómico/concurrente entre sucursales. El servidor valida el límite y la autorización; una operación offline no puede confirmar por sí sola una excepción central.
- Entidades conceptuales a reflejar en el diccionario físico: política/límite de crédito por cliente y comercio; permiso de autorización de excepción; evento de autorización de crédito asociado a la venta.


## Aclaración confirmada: límite predeterminado y sobrescritura por cliente

- El comercio configura un límite general predeterminado.
- Cada cliente puede tener un límite particular que reemplaza al general.
- Límite efectivo: particular vigente si existe; en caso contrario, general del comercio.
- Cambiar el límite general no modifica los límites particulares.
- Se identifica si el límite efectivo es heredado o personalizado y se conserva historial de cambios/vigencias.
- La política y la exposición siguen siendo consolidadas a nivel comercio, no por sucursal.


## Entidades y restricciones conceptuales: vencimientos y mora

- Política de vencimiento general del comercio y sobrescritura opcional por cliente, con vigencias e historial; la aplicación debe indicar si el plazo es heredado o personalizado.
- Cada saldo financiado/documento conserva snapshot del plazo aplicado y su fecha de vencimiento; modificar la política no recalcula saldos históricos.
- La deuda vencida se evalúa de forma consolidada para el cliente en todas las sucursales del comercio.
- Deuda vencida bloquea nuevas ventas a crédito; las ventas de contado no quedan afectadas.
- Se permite excepción puntual únicamente a usuarios con permiso especial; debe existir evento auditable vinculado a la venta con autorizador, fecha/hora del servidor, motivo, sucursal y deuda vencida evaluada.
- Validación, autorización y confirmación deben ser atómicas/concurrentes a nivel comercio. No se concede excepción offline sin validación del servidor.
- Entidades físicas, claves, índices, restricciones y pruebas de concurrencia quedan pendientes del diccionario físico; esta decisión es documental, no DDL implementado.


## Entidades y reglas conceptuales: período de gracia

- Configuración general del período de gracia por comercio, con sobrescritura opcional por cliente.
- El período particular vigente reemplaza al general; sin particular, se hereda el general. La interfaz identifica el origen y se conserva historial/vigencias.
- El período de gracia afecta la determinación de deuda vencida para el bloqueo de nuevas ventas a crédito; no modifica la fecha de vencimiento original del saldo.
- La definición física deberá resolver unidades, límites válidos, tratamiento del valor cero y cálculo exacto de la fecha desde la que se considera vencida la deuda.


## Cómputo confirmado del período de gracia

- Los días de gracia son corridos: incluyen sábados, domingos y feriados.
- La fecha de vencimiento original del saldo no se modifica.
- El período de gracia solo difiere la condición de deuda vencida a efectos del bloqueo de nuevas ventas a crédito.
- La definición física/pruebas deberán precisar el límite temporal exacto y la zona horaria aplicable.


## Límite temporal confirmado para deuda vencida

- El último día de gracia se incluye completo.
- La deuda se considera vencida al finalizar ese día.
- El bloqueo de nuevas ventas a crédito comienza desde el día calendario siguiente.
- El cálculo utiliza la zona horaria del comercio y tiempo autoritativo del servidor.
- Deben probarse límites de día, cambios de mes/año y dispositivos con reloj desfasado.


## Entidad/consulta conceptual: informe de deuda vencida

- Informe de clientes con deuda vencida con, como mínimo, cliente, importe adeudado, días de atraso y sucursal de origen por cada saldo/documento.
- Debe ofrecer detalle por origen y total consolidado por cliente a nivel comercio.
- El cálculo de atraso usa la fecha efectiva de inicio de mora determinada por vencimiento más gracia y el tiempo/zona horaria del servidor.
- Aplicar control de acceso por sucursal; la vista consolidada requiere permiso para consultar el alcance comercial completo.
- El diseño físico deberá contemplar índices para consultas por comercio, cliente, sucursal, vencimiento/estado y filtros de mora; el informe no debe duplicar saldos al consolidar.


## Entidades y vistas conceptuales: estado de cuenta individual

- Vista/consulta de estado de cuenta por cliente, con movimientos de ventas financiadas, pagos/cobranzas, aplicaciones de pagos y créditos, fechas, importes originales, importes aplicados y saldo pendiente.
- Mostrar estado vigente/vencido, días de atraso y sucursal de origen de cada movimiento/saldo.
- Soportar vista por sucursal y consolidada a nivel comercio, aplicando permisos de alcance.
- Permitir generar una salida imprimible y un artefacto para envío; los canales de envío quedan pendientes de definición.
- La consulta debe reconstruir saldos desde movimientos y aplicaciones contabilizados, sin duplicar importes ni confundir recibos con sus aplicaciones. La emisión deberá guardar trazabilidad temporal y del usuario que la generó.


## Reglas de consulta: estado de cuenta por período

- Filtros obligatorios de rango: fecha desde y fecha hasta, con validación de que desde no sea posterior a hasta.
- Mostrar saldo inicial acumulado anterior al período, movimientos dentro del rango y saldo final.
- Definir la fecha de contabilización como criterio de inclusión de movimientos; conservar además fechas operativas/originales relevantes.
- Permitir alcance por sucursal o consolidado según permisos.
- Las pruebas deben verificar límites inclusivos, períodos sin movimientos, pagos aplicados fuera/dentro del período y conciliación saldo inicial + débitos/créditos = saldo final.


## Requisitos de exportación: estado de cuenta

- Formatos requeridos: impresión, PDF y Excel.
- Mantener idénticos período, filtros, alcance de sucursal y datos de la consulta original.
- Incluir saldo inicial, movimientos detallados y saldo final; no exportar solo el saldo neto.
- Registrar trazabilidad de generación (usuario, fecha/hora, parámetros de consulta).
- Probar consistencia de totales entre pantalla, PDF y Excel.


## Requisitos de envío por WhatsApp

- Canal solicitado: envío directo del estado de cuenta por WhatsApp.
- Aprobación explícita obligatoria antes de cada envío; no se permite envío automático sin confirmación.
- Vista previa previa al envío con destinatario/número, período, alcance y contenido/importes.
- Registrar usuario aprobador, fecha/hora, destinatario, referencia/versión del documento, canal e información de resultado/entrega disponible.
- Sin aprobación, no ejecutar el envío.
- Proveedor/API, requisitos de consentimiento del contacto, plantillas y costos quedan pendientes de análisis de integración.

## Requisito de entidades: avisos de vencimiento y aprobación individual

La matriz deberá contemplar entidades o agregados para avisos de deuda próxima a vencer, su destinatario/contenido versionado, aprobación individual y despacho/resultado. La relación debe permitir rastrear el aviso hasta el cliente y saldo/documento que lo originó, además de comercio y sucursal de alcance.

Invariantes obligatorios: un aviso preparado no se puede despachar; cada despacho requiere una aprobación explícita vigente para ese destinatario y esa versión del mensaje; la autorización general del comercio no sustituye esa aprobación; reintentos idempotentes no generan envíos duplicados. Se deben definir FK, restricciones de estado, permisos, retención y auditoría antes del DDL. No se han creado estas entidades ni restricciones.
## Aclaración confirmada: primer recordatorio tres días antes del vencimiento

El sistema preparará el primer aviso de deuda próxima a vencer con una anticipación de tres días corridos respecto de la fecha de vencimiento. El aviso quedará pendiente de revisión y aprobación individual; esta anticipación no habilita el envío automático. La zona horaria del comercio y la fecha de vencimiento registrada serán la referencia para determinar cuándo preparar el aviso.
## Aclaración confirmada: segundo recordatorio en la fecha de vencimiento

Si el saldo continúa pendiente, el sistema preparará un segundo aviso en la propia fecha de vencimiento. Este aviso también quedará pendiente de revisión y aprobación individual; no se enviará automáticamente. Debe distinguirse de un aviso de deuda vencida: la fecha de vencimiento no implica por sí sola que haya terminado el período de gracia configurado ni que se active el bloqueo por mora. Se conservarán la fecha de preparación, el estado del saldo evaluado y la trazabilidad del aviso.
## Decisión confirmada: no generar un tercer aviso al finalizar el período de gracia

No se preparará un tercer recordatorio cuando termine el período de gracia y la deuda pase a considerarse vencida. El esquema de avisos de vencimiento queda limitado a dos instancias: una tres días corridos antes y otra en la fecha de vencimiento, ambas sujetas a aprobación individual previa. La mora y sus efectos operativos (incluido el bloqueo de nuevas ventas a crédito según las reglas aprobadas) se siguen calculando independientemente de estos avisos.
## Requisito de entidad: promesas de pago

Incorporar a la matriz una entidad para promesas de pago con FK al comercio, cliente y usuario creador; importe, fecha prevista, timestamps, observaciones y estado. Prever relación opcional con los saldos/documentos a los que se refiere y una bitácora de cambios. Restricciones y pruebas deben garantizar importes positivos, pertenencia al mismo comercio, permisos y trazabilidad, y que la promesa no genere pagos ni aplicaciones ni reduzca deuda. La definición física queda pendiente.


## Promesas de pago: tratamiento del incumplimiento

| Elemento | Regla funcional confirmada | Control para el diseño físico |
|---|---|---|
| Fecha prevista incumplida | No genera alerta automática. | No crear una obligación de notificación ni un disparador automático por este evento. |
| Estado de promesa | Se conserva para consulta y seguimiento autorizado. | Mantener estado e historial de cambios auditables. |
| Efecto financiero | Ninguno; la promesa no es un pago. | No insertar movimientos de caja, pagos ni aplicaciones por cambio de estado. |
| Efecto sobre deuda y crédito | No altera saldo, vencimiento original, mora ni bloqueo de crédito. | El cálculo debe depender de saldos/documentos y cobros reales, no del estado de la promesa. |

La matriz describe requisitos; no representa tablas o restricciones ya implementadas.


## Promesas de pago: unicidad de promesa activa

| Elemento | Regla funcional confirmada | Control para el diseño físico |
|---|---|---|
| Ámbito de unicidad | Máximo una promesa activa por cliente y comercio. | Clave lógica comercio + cliente, independiente de la sucursal. |
| Alta concurrente | No se pueden activar dos promesas simultáneamente. | Restricción única parcial por estado activo o serialización transaccional equivalente. |
| Historial | Las promesas anteriores se conservan. | No sobrescribir ni eliminar promesas finalizadas. |
| Liberación | Depende de estados terminales aún por definir. | Formalizar catálogo y transiciones de estado antes del DDL. |

La matriz describe requisitos; no representa tablas o restricciones ya implementadas.


## Promesas de pago: vencimiento automático e incumplimiento

| Elemento | Regla funcional confirmada | Control para el diseño físico |
|---|---|---|
| Fecha prevista alcanzada sin pago correspondiente | Cambiar automáticamente el estado a «Incumplida». | Proceso idempotente, auditable y coordinado con cobros y altas concurrentes. |
| Unicidad de promesa activa | La promesa incumplida deja de ocupar el único cupo activo del cliente en el comercio. | El estado «Incumplida» debe quedar excluido del índice/restricción de promesa activa. |
| Nueva promesa | Se permite registrar una nueva promesa luego de la transición a «Incumplida». | Validación transaccional de unicidad por comercio y cliente. |
| Efectos colaterales | No genera alertas, pagos, aplicaciones ni movimientos de caja; no altera deuda, vencimientos, mora o bloqueo de crédito. | Asegurar que la transición de estado no invoque procesos financieros ni notificaciones. |
| Precisión pendiente | Zona horaria/instante de corte y tratamiento de pagos parciales o múltiples documentos. | Definir antes del DDL y cubrir con pruebas de límites y concurrencia. |

La matriz describe requisitos; no representa tablas o restricciones ya implementadas.


## Promesas de pago: cumplimiento íntegro y pagos parciales

| Elemento | Regla funcional confirmada | Control para el diseño físico |
|---|---|---|
| Cumplimiento | Solo se considera «Cumplida» cuando está cubierto el 100 % del importe comprometido mediante pagos reales registrados y aplicados. | Comparar el importe comprometido con pagos válidamente imputados a la promesa. |
| Pago parcial | No cumple ni libera la promesa activa. | Mantener la promesa activa hasta completar el importe o alcanzar la fecha prevista. |
| Fecha prevista | Si al llegar la fecha queda importe comprometido sin cubrir, pasa a «Incumplida». | Proceso idempotente y seguro ante concurrencia con cobros. |
| Efecto del cobro parcial | Reduce la deuda por el importe efectivamente cobrado, según su aplicación válida. | Mantener separados promesa, pago y aplicación; evitar doble contabilización. |
| Importe prometido | Se conserva como dato histórico original. | No sobrescribir el compromiso por el importe parcial abonado. |
| Imputación | Pendiente definir el detalle para promesas asociadas a varios documentos. | Especificar asignación y conciliación antes del DDL. |

La matriz describe requisitos; no representa tablas o restricciones ya implementadas.

## Ajuste de matriz: relación múltiple entre promesa y documentos pendientes

La matriz lógica deberá contemplar una entidad asociativa entre promesa de pago y documento/saldo pendiente. Cada asociación deberá garantizar que promesa y documento pertenezcan al mismo comercio y cliente; el documento puede proceder de cualquier sucursal del comercio. La promesa mantiene un importe comprometido total, sin convertir las asociaciones en pagos o aplicaciones. El diseño físico deberá definir cómo conciliar pagos aplicados a varios documentos asociados y prevenir doble imputación al evaluar cumplimiento. No se define aún DDL ni estructura física definitiva.

## Aclaración confirmada: imputación global de pagos a una promesa con varios documentos

Cuando una promesa esté asociada a varias deudas o documentos pendientes del mismo cliente, no se fijará de antemano un importe comprometido individual para cada documento. La promesa tendrá un único importe total comprometido. Para evaluar su cumplimiento se computarán los pagos reales efectivamente registrados y aplicados a cualquiera de los documentos asociados, hasta alcanzar ese importe total.

Cada pago solo podrá computarse una vez, aunque se distribuya entre varios documentos. Los pagos aplicados a documentos no asociados a la promesa no computarán para ella. La imputación financiera seguirá las reglas generales de pagos y aplicaciones: esta regla solo determina el seguimiento del compromiso y no altera la distribución real del cobro, los saldos, ni los vencimientos de los documentos.

La promesa se marcará «Cumplida» únicamente cuando la suma de pagos computables alcance el 100 % del importe comprometido. Los pagos parciales mantienen la promesa activa; si llega la fecha prevista y queda cualquier parte del compromiso sin cubrir, pasará a «Incumplida» según las reglas ya aprobadas. El importe comprometido histórico no se reduce ni se redistribuye por pagos parciales.

Pruebas previas al DDL: pagos aplicados a uno o varios documentos asociados; pagos mixtos y parciales; pagos aplicados a documentos no asociados; pagos distribuidos entre varios documentos sin doble cómputo; pago total concurrente con la transición por fecha; y compromiso superior o inferior al total de las deudas asociadas. Esta aclaración es documental y no implica DDL ni implementación.

## Aclaración confirmada: corte de vencimiento de promesas por fecha local del comercio

La promesa permanecerá vigente durante todo el día calendario de su fecha prevista. Si al finalizar ese día todavía no se ha cubierto el 100 % del importe comprometido mediante pagos reales computables y aplicados a los documentos asociados, pasará automáticamente al estado «Incumplida». El corte se determinará usando la zona horaria configurada para el comercio y el tiempo autoritativo del servidor, no el reloj local del dispositivo.

El proceso deberá coordinarse de forma segura con pagos que se registren cerca del instante de corte: un pago válido contabilizado dentro del día previsto deberá poder completar la promesa; después del corte, la transición a «Incumplida» deberá ser consistente e idempotente. Se conservarán fecha/hora de transición, estado previo y trazabilidad. Esta regla no altera vencimientos de las deudas, mora, saldos ni bloqueos de crédito. Es una decisión documental y no implica DDL ni lógica implementada.

## Decisión confirmada: cancelación manual de promesas activas

Un usuario que cuente con el permiso correspondiente podrá cancelar manualmente una promesa de pago que todavía esté activa. La cancelación deberá registrar como mínimo el usuario responsable, fecha y hora del servidor, motivo y referencia a la promesa. La operación quedará auditada y no eliminará ni modificará el historial previo.

La promesa cancelada pasará a un estado terminal «Cancelada», dejará de ocupar el cupo de única promesa activa del cliente en el comercio y permitirá registrar una nueva promesa. No se considerará cumplida ni incumplida. La cancelación no genera pagos, aplicaciones, movimientos de caja ni notificaciones, y no altera deudas, saldos, vencimientos, mora ni bloqueos de crédito.

La autorización se validará en servidor. La cancelación y el alta concurrente de otra promesa deberán coordinarse transaccionalmente para impedir dos promesas activas simultáneas. También deberá impedirse cancelar una promesa ya cumplida, incumplida o cancelada; cualquier corrección excepcional deberá resolverse mediante un procedimiento autorizado y auditado, no reescribiendo el historial. Esta decisión es documental y no implica DDL ni implementación.

## Aclaración confirmada: autorización individual para cancelar promesas

La cancelación manual de una promesa activa requerirá la autorización de un solo usuario que tenga el permiso especial correspondiente. No se exigirá una segunda aprobación ni un esquema de doble control. El usuario que ejecuta la cancelación será quien quede identificado como responsable en la auditoría, junto con fecha/hora del servidor y motivo. Se mantienen la validación server-side, la trazabilidad y las demás condiciones de cancelación ya definidas. Esta aclaración es documental y no implica DDL ni implementación.

## Decisión confirmada: modificación auditada de promesas activas

Se permitirá modificar el importe comprometido y/o la fecha prevista de una promesa mientras permanezca activa. Cada modificación conservará los valores anteriores y nuevos, el usuario responsable, la fecha y hora del servidor y el motivo del cambio. El historial será consultable y no se sobrescribirán los datos históricos.

La modificación no registrará pagos ni aplicaciones, y no alterará por sí misma los saldos, vencimientos originales de las deudas, mora ni bloqueos de crédito. El importe comprometido vigente será la referencia para determinar el cumplimiento: los pagos reales computables ya aplicados a documentos asociados se contrastarán con el nuevo importe. Si se modifica la fecha prevista, el corte automático de incumplimiento utilizará la nueva fecha y la zona horaria del comercio. Las modificaciones deberán validarse en servidor y coordinarse transaccionalmente con pagos y procesos automáticos de vencimiento.

No se permitirá modificar promesas cumplidas, incumplidas o canceladas; cualquier corrección excepcional deberá seguir un procedimiento separado, autorizado y auditable. Los permisos específicos para modificar promesas y la exigencia de motivo obligatorio deberán definirse en la matriz de permisos antes del DDL. Esta decisión es documental y no implica DDL ni implementación.

## Decisión confirmada: permiso especial para modificar promesas

La modificación del importe comprometido y/o de la fecha prevista de una promesa activa requerirá un permiso especial específico. Este permiso será independiente del permiso especial para cancelar promesas: tener uno no concede automáticamente el otro. La operación identificará al usuario autorizado que la ejecutó y conservará los valores anteriores y nuevos, fecha/hora del servidor y motivo. La validación será obligatoria en servidor y quedará auditada. Esta decisión no define todavía si el permiso podrá asignarse a roles o usuarios individuales; se resolverá en el relevamiento de permisos. Es una definición documental, no una implementación.

## Decisión confirmada: permisos de consulta y gestión de promesas

La consulta de promesas de pago estará disponible para los usuarios que tengan permiso de acceso a la cuenta corriente del cliente, respetando en todo momento sus permisos y alcance de sucursales. Las acciones de registrar, modificar y cancelar promesas requerirán permisos específicos e independientes. El permiso de modificación será distinto del permiso de cancelación; el permiso de registro también será explícito. Todas las operaciones de escritura se validarán en el servidor y quedarán auditadas con el usuario responsable y fecha/hora autoritativa. La consulta no habilita ninguna acción de gestión. La asignación de estos permisos a roles o usuarios individuales se definirá en el relevamiento general de roles y permisos. Esta decisión es documental y no implica implementación.

## Decisión confirmada: auditoría común de autorizaciones y excepciones

Las excepciones de crédito, las modificaciones y cancelaciones de promesas de pago y las aprobaciones individuales de mensajes de WhatsApp deberán quedar registradas en un mecanismo común de auditoría. Cada registro conservará, como mínimo, el usuario responsable, fecha y hora autoritativas del servidor, comercio y sucursal cuando corresponda, acción realizada, entidad afectada, motivo y resultado. Se conservará además la referencia necesaria para reconstruir qué se autorizó y qué operación se ejecutó, sin reemplazar los registros transaccionales propios de cada módulo.

La auditoría será de solo anexado para los usuarios operativos: no podrán editarse ni borrarse registros históricos mediante las funciones normales del sistema. El acceso a su consulta estará sujeto a permisos específicos y al alcance de comercio/sucursales. Los intentos rechazados y las autorizaciones denegadas también deberán registrarse cuando correspondan a estas operaciones sensibles. El diseño técnico, retención y permisos detallados de auditoría se definirán antes del DDL. Esta decisión es documental y no implica implementación.

## Decisión confirmada: consulta y exportación de auditoría

Los usuarios que cuenten con permiso específico de auditoría podrán consultar los registros del mecanismo común mediante filtros por período, usuario, sucursal, tipo de acción, entidad afectada y resultado. La consulta respetará el alcance de comercio y sucursales autorizado para cada usuario. Los resultados podrán exportarse a PDF y Excel, conservando los filtros aplicados, el período, el alcance consultado y los datos de trazabilidad necesarios para interpretar el reporte.

La consulta y exportación serán de solo lectura y no permitirán modificar ni eliminar registros. La generación de cada exportación deberá quedar registrada en la auditoría común, identificando usuario, fecha/hora del servidor, filtros y alcance utilizados y formato generado. Esta decisión es documental y no implica implementación.

## Decisión confirmada: inmutabilidad de los registros de auditoría

Los registros de auditoría serán inmutables para todos los usuarios del comercio, incluidos propietarios y administradores. Ningún permiso operativo o administrativo habilitará su edición ni eliminación mediante la aplicación o sus funciones habituales.

Las correcciones excepcionales solo podrán realizarse mediante un procedimiento técnico especial, restringido y autorizado. Ese procedimiento deberá generar un nuevo registro vinculado al original, conservar íntegramente el evento original y dejar trazabilidad de la solicitud, autorización, responsable, fecha/hora del servidor, motivo, datos corregidos y resultado. No se permitirá sobrescribir ni borrar el registro original. El mecanismo deberá proteger también la integridad de la secuencia histórica y someterse a pruebas de acceso, integridad y recuperación.

Esta decisión es documental; no implica que el mecanismo esté implementado ni define todavía la tecnología concreta de protección.

## Decisión confirmada: conservación indefinida de auditorías

Los registros de auditoría se conservarán indefinidamente, sin vencimiento ni eliminación automática por antigüedad. La obligación de conservación seguirá vigente aunque el comercio o alguno de sus usuarios deje de operar o pierda acceso al servicio. La baja operativa de un comercio no autoriza a borrar ni purgar su historial de auditoría.

La política de backups y recuperación deberá contemplar la preservación de estos registros y su integridad a largo plazo. El acceso posterior a la baja quedará restringido a los procedimientos autorizados de consulta, cumplimiento y recuperación; conservar los registros no implica mantener habilitado el acceso operativo del comercio. Cualquier obligación legal de privacidad, conservación o supresión que resulte aplicable deberá analizarse al definir la política jurídica y técnica del servicio, sin habilitar una eliminación automática por plazo.

Esta decisión es documental y no implica implementación.

## Decisión confirmada: auditoría de acceso a información sensible

El sistema registrará los accesos y consultas de información sensible, aunque sean operaciones de solo lectura y no produzcan cambios. Se incluyen, como mínimo, fichas y datos de contacto de clientes, cuentas corrientes, saldos, movimientos y demás información financiera o comercial sensible que se defina en el inventario de datos.

Cada evento deberá identificar al usuario y su membresía, comercio, sucursal o alcance consultado cuando corresponda, fecha y hora autoritativas del servidor, tipo de acceso/consulta, entidad o recurso consultado, resultado (permitido o denegado) y contexto técnico suficiente para investigar el acceso. No se registrarán contraseñas, tokens, secretos ni el contenido sensible completo de la consulta dentro del evento; se utilizarán referencias e identificadores adecuados para mantener trazabilidad sin duplicar innecesariamente los datos protegidos.

Estos eventos formarán parte del mecanismo común de auditoría y estarán sujetos a las mismas reglas de inmutabilidad, consulta restringida y conservación indefinida. Los registros deberán permitir investigar accesos autorizados e intentos denegados, respetando el alcance de permisos y sucursales. La instrumentación deberá evitar registrar datos sensibles en claro y considerar volumen, rendimiento, integridad y protección contra manipulación.

Esta decisión es documental; no implica que el registro de accesos esté implementado ni define todavía el detalle técnico de cada evento.

## Decisión confirmada: consulta del historial de accesos a información sensible

Los usuarios con permiso específico de auditoría podrán consultar el historial de accesos y consultas de información sensible. La consulta ofrecerá filtros por período, usuario, cliente o entidad consultada, tipo de dato/recurso y resultado del acceso (permitido o denegado). Cuando corresponda, también permitirá acotar por sucursal, respetando siempre el alcance de comercio y sucursales autorizado para quien consulta.

El resultado mostrará la trazabilidad necesaria para identificar quién accedió, cuándo, a qué recurso y con qué resultado, sin exponer innecesariamente el contenido sensible consultado. La consulta será de solo lectura y sus accesos y exportaciones, si se habilitan, quedarán registrados en la auditoría común. Esta decisión no concede acceso a los datos subyacentes que el usuario no esté autorizado a consultar; el permiso de auditoría habilita la revisión de los eventos, no amplía los permisos operativos sobre clientes o finanzas.

Esta decisión es documental y no implica implementación.

## Decisión confirmada: auditoría de consultas al propio historial de auditoría

La matriz deberá contemplar que los eventos de consulta del historial de auditoría se almacenan en el mecanismo común de eventos de auditoría, identificando explícitamente esta clase de evento. Sus atributos mínimos son actor/membresía, tenant, alcance/sucursales, timestamp de servidor, tipo de historial, período consultado, filtros estructurados, resultado y correlación/idempotencia. Los filtros deben evitar contenido sensible completo y secretos.

La exportación se conserva como evento diferenciado y relacionado con la consulta de origen cuando corresponda. Deben documentarse las restricciones de solo anexado, inmutabilidad, conservación indefinida, integridad referencial y prevención de recursión. No se prescribe todavía una tabla física ni DDL definitivo.


## Decisión confirmada: canales múltiples para alertas de auditoría

Cada comercio podrá seleccionar varios canales simultáneos para recibir alertas derivadas de eventos de auditoría. Los canales previstos son notificaciones dentro de NaturalGestion, correo electrónico y WhatsApp. La configuración podrá habilitar uno, varios o todos los canales disponibles, según las capacidades y configuraciones vigentes del comercio.

La selección de canales no modifica los criterios de detección, severidad, autorización ni trazabilidad de la alerta. El sistema deberá conservar el evento que originó la alerta, destinatarios o grupos de destino, canales seleccionados, fecha/hora de generación y de cada intento de entrega, resultado y referencia del proveedor cuando corresponda. Los fallos de un canal no deberán borrar la alerta ni impedir registrar el resultado de los demás canales. Los reintentos deberán ser controlados e idempotentes para evitar notificaciones duplicadas.

WhatsApp y correo requerirán configuración válida del canal y destinatarios autorizados; no se presumirá que están conectados ni se enviará información sensible innecesaria en el mensaje. La notificación interna deberá permanecer consultable según permisos. Las preferencias de canal y los cambios de configuración serán auditables.

Esta decisión define los canales disponibles y seleccionables, no implica que las integraciones o el motor de alertas estén implementados.
La matriz deberá contemplar configuración de canales por comercio y entidades/relaciones para alerta, canal de entrega, destinatario, intento, estado y referencia del proveedor, con tenant_id y trazabilidad. No definir aún tablas físicas ni DDL.


## Decisión confirmada: niveles de severidad de alertas

La matriz deberá incluir el nivel de severidad de cada alerta (informativa, advertencia, alta o crítica), referencia a la regla y versión de configuración que la asignó, y trazabilidad de eventuales reclasificaciones. Severidad, resultado del evento de origen y estado de entrega multicanal son conceptos separados. No definir todavía DDL ni tipos físicos definitivos.

Esta decisión es documental y no implica implementación.


## Decisión confirmada: envío inmediato de alertas críticas

La matriz deberá contemplar prioridad de despacho para alertas críticas, política de envío aplicada y marcas temporales de generación, encolado, inicio de intentos y resultado de entrega por canal. Los intentos deberán ser idempotentes y estar relacionados con la alerta y el evento de auditoría de origen. No definir aún tablas físicas ni DDL.

Esta decisión es documental y no implica implementación.


## Decisión confirmada: panel de seguridad y atención de alertas críticas

La matriz deberá contemplar el ciclo de vida de atención de alertas críticas, separado del estado de entrega multicanal: pendiente de revisión/atención, revisada y atendida (estados finales o intermedios sujetos a definición detallada). Registrar transiciones con actor/membresía, timestamp servidor, estado anterior/nuevo y observación. Mantener relación con alerta y evento de origen, historial inmutable y alcance tenant/sucursal. No fijar aún DDL ni enumeraciones físicas.

Esta decisión es documental y no implica implementación.

## Decisión confirmada: escalamiento automático de alertas críticas no atendidas

Incluir en la revisión de entidades y relaciones los conceptos de política de escalamiento por comercio, versiones de política, etapas/plazos/destinatarios configurados y ejecuciones de escalamiento asociadas a alertas críticas. Las ejecuciones deben conservar timestamps de servidor, etapa, destinatarios, canales, resultados por canal, correlación e idempotencia. Mantener separados el estado de atención de la alerta y el estado de entrega/escalamiento. Una ejecución no podrá cerrar ni reconocer la alerta. Los cambios de política y cada ejecución deben ser auditables e inmutables en su historial. Aún no se fijan cardinalidad de etapas, repetición ni plazos máximos. No implica DDL ni implementación.

## Aclaración confirmada: escalamiento reiterado por etapas hasta la atención

El escalamiento de una alerta crítica podrá recorrer varias etapas sucesivas (por ejemplo, encargado y luego administrador) según la secuencia configurada por el comercio. Cada etapa tendrá su propio plazo y responsables o grupos de destino. Mientras la alerta no haya sido atendida explícitamente por un usuario autorizado, el proceso podrá avanzar a la siguiente etapa y continuar según la política configurada. La atención detendrá los escalonamientos futuros de esa alerta, sin borrar las etapas ni los intentos ya registrados. El avance entre etapas será idempotente, seguro ante concurrencia y basado en tiempo autoritativo del servidor. Cada etapa, destinatario, intento y resultado de entrega quedará trazado; el fallo de un canal no impedirá los demás. La política deberá definir qué ocurre al alcanzar la última etapa; ese comportamiento se relevará por separado. Esta aclaración es documental y no implica DDL ni implementación.

## Decisión confirmada: reiteración en la última etapa hasta la atención

Incluir en la revisión del modelo la configuración del intervalo de reiteración en la última etapa y el registro de cada ejecución repetida asociada a la alerta y etapa final. Conservar destinatarios, canales, resultados independientes, timestamps de servidor, correlación e idempotencia. Mantener independiente el estado de atención. La alerta seguirá abierta hasta atención explícita autorizada; no habrá cierre automático al alcanzar la última etapa. No implica DDL ni implementación.

## Decisión confirmada: intervalos de reiteración configurables por comercio y severidad

Incluir en el modelo entidades/relaciones para políticas de reiteración por comercio y severidad, sus versiones/vigencias y la referencia desde alertas y ejecuciones a la política aplicada. Verificar que cada reiteración pueda reconstruirse con su intervalo configurado y que los cambios de política no modifiquen el historial. La reiteración se detiene solo por atención autorizada. No implica DDL ni implementación.

## Decisión confirmada: asignaciones de destinatarios por etapa

Incluir en la matriz conceptual la relación entre versión de política de escalamiento, etapa y asignaciones de destinatarios. Cada etapa admite múltiples destinatarios y puede combinar referencias tipadas a usuarios individuales, roles y grupos de usuarios. La relación debe conservar tenant/comercio, tipo y referencia del destinatario, y permitir vincular la resolución efectiva a cada ejecución para auditoría histórica. Verificar integridad referencial, aislamiento entre comercios, alcance de sucursales y cambios de membresía o roles. Esta matriz es conceptual y no constituye DDL ni implementación.

## Decisión confirmada: consolidación de asignaciones que resuelven al mismo usuario

La matriz conceptual deberá contemplar la resolución de múltiples asignaciones (usuario individual, rol y/o grupo) hacia un único destinatario efectivo por ejecución de etapa y canal. Debe conservarse la trazabilidad de todas las asignaciones de origen sin crear entregas duplicadas. La identidad de deduplicación incluirá comercio, ejecución de etapa, usuario efectivo y canal; validar que los reintentos no creen entregas adicionales. Esta matriz es conceptual y no constituye DDL ni implementación.

## Decisión confirmada: entidades de destinatarios de respaldo

La matriz conceptual deberá distinguir asignaciones principales y de respaldo por etapa y versión de política. Ambos tipos permitirán referencias tipadas a usuarios individuales, roles y grupos, con múltiples asignaciones, resolución a usuarios efectivos y trazabilidad de procedencia. Incluir la clasificación del conjunto en las ejecuciones y entregas. La regla exacta de activación de los respaldos queda pendiente. Esta matriz es conceptual y no constituye DDL ni implementación.

## Decisión confirmada: entidades y relaciones para suplencia parcial de destinatarios

La matriz deberá contemplar, por cada etapa, asignaciones de destinatarios principales y de respaldo (usuario individual, rol o grupo), con vigencia y alcance sujetos al comercio y a las sucursales autorizadas. La resolución de una ejecución mantiene los principales elegibles e incorpora respaldos para cubrir destinatarios principales indisponibles o sin asignación vigente; no realiza un reemplazo total cuando todavía hay principales válidos.

La ejecución debe persistir la versión de política, el motivo de uso del respaldo, las referencias a asignaciones de origen, destinatarios efectivos deduplicados y resultados de entrega por canal. Debe distinguirse la indisponibilidad/asignación del destinatario de un fallo de entrega del proveedor, que tiene tratamiento independiente. Las entidades concretas y restricciones se definirán en el DDL posterior; esta matriz sigue siendo especificación, no esquema implementado.

## Decisión confirmada: transición de etapa vacía

La matriz de entidades deberá soportar ejecuciones de etapa sin destinatarios efectivos y registrar su transición inmediata a la etapa siguiente, sin esperar el plazo configurado. Se conservarán la etapa, política/versionado, evaluación de principales y respaldos, causas de ausencia/inelegibilidad, timestamp de servidor y etapa destino. La operación debe ser idempotente y segura ante concurrencia.

Para la última etapa no existe transición posterior: se registra la ausencia de destinatarios y se mantiene la alerta no atendida, bajo la política de reiteración del máximo nivel. No se generarán asignaciones ficticias ni se confundirá ausencia de destinatarios con entrega exitosa, atención o cierre.

## Decisión confirmada: entidad de alerta de configuración por ausencia de destinatarios finales

Incorporar al diseño de entidades una incidencia/alerta de configuración crítica asociada a la alerta crítica de origen cuando la última etapa no tenga destinatarios efectivos tras evaluar principales y respaldos. La entidad deberá permitir reconstruir tenant, alerta origen, etapa final, versión de política, instante de detección del servidor, causas de ausencia, estado de resolución y auditoría de correcciones.

La consulta queda restringida al propietario y administradores autorizados del comercio. La creación debe ser idempotente y protegida ante concurrencia. La incidencia no cambia el estado de atención de la alerta crítica, no detiene la reiteración del máximo nivel y no habilita destinatarios inventados. Reflejar las relaciones, restricciones de integridad, índices de consulta por tenant/estado y pruebas de aislamiento antes del DDL. Esta definición es documental; no implica que exista esquema implementado.

## Decisión confirmada: datos de resolución de incidencia por restablecimiento de destinatarios

La entidad de incidencia de configuración deberá representar su resolución automática cuando una reevaluación válida detecte al menos un destinatario efectivo en la última etapa, entre principales y respaldos. Conservar la fecha/hora del servidor, versión de política evaluada, resultado de elegibilidad, destinatarios efectivos y origen de la corrección. Si el cambio correctivo fue realizado por un usuario, conservar su identificador; si fue automático o no atribuible, registrar ese origen sin inventar un actor humano.

El cierre debe preservar el historial de la incidencia, ser idempotente y protegido ante concurrencia. Debe existir separación referencial y de estados respecto de la alerta crítica original: resolver la incidencia de configuración no atiende ni cierra la alerta de origen ni detiene sus reiteraciones. Reflejar estos atributos y restricciones en el diseño previo al DDL. Esta definición es documental y no implica implementación.

## Decisión confirmada: entidad de alerta preventiva por riesgo de pérdida de destinatarios

Incorporar al modelo una alerta preventiva asociada al comercio, política y etapa de escalamiento para registrar el riesgo de pérdida de cobertura por vencimiento próximo de asignaciones o por cambios conocidos en usuarios, roles, grupos, permisos o alcances. La entidad deberá conservar causa/evento disparador, fecha prevista cuando exista, evaluación de destinatarios efectivos al detectar el riesgo, timestamp de detección y estado/resolución.

Mantenerla diferenciada de la alerta crítica de auditoría y de la incidencia de configuración crítica por ausencia efectiva de destinatarios. Su generación y resolución deberán ser idempotentes y auditables. La validación de destinatarios al ejecutar el escalamiento seguirá siendo obligatoria y autoritativa. Reflejar relaciones, aislamiento por tenant e índices adecuados en el diseño previo al DDL. Esta definición es documental y no implica implementación.

## Aclaración confirmada: resolución y recurrencia de alertas preventivas

El modelo deberá permitir cerrar automáticamente una alerta preventiva cuando una reevaluación válida confirme que desapareció el riesgo y la etapa cuenta con destinatarios efectivos suficientes conforme a la política vigente. Conservar causa de resolución, versión de política, resultado de elegibilidad, destinatarios efectivos, timestamp de servidor y actor/origen de la corrección.

La resolución debe ser idempotente y auditable. Si el riesgo reaparece, representar un nuevo episodio o reapertura con correlación a la alerta anterior, sin sobrescribir el historial. Mantener independencia respecto de alertas críticas e incidencias de configuración. Reflejar estados y relaciones en el diseño previo al DDL. Esta aclaración es documental y no implica implementación.


## Requisito transversal: decisión de sincronización frente a suspensión de suscripción

Las entidades de suscripciones, eventos de suscripción, dispositivos registrados, cursores de sincronización, operaciones de sincronización, conflictos y auditoría deberán relacionarse de forma suficiente para reconstruir: la suspensión efectiva, el último estado confirmado a cada dispositivo, el momento de creación declarado de la operación offline, la recepción por el servidor y la decisión final de sincronización. Cada operación de sincronización conservará un resultado y motivo de validación, con vínculo al evento de suscripción considerado. Las operaciones con fecha validada anterior a la suspensión podrán continuar las validaciones; las posteriores no se confirmarán como operaciones comerciales ordinarias; la incertidumbre requiere revisión. La restricción temporal debe ser verificable sin confiar exclusivamente en el reloj del dispositivo. Este requisito no prescribe todavía DDL ni columnas definitivas.


**Reglas SaaS ampliadas:** el detalle físico, estados, cobros/aplicaciones, suspensión, cancelación, ventana de retención, grants offline y recuperación se especifica en [DICCIONARIO_FISICO_SUSCRIPCIONES_FACTURACION_SAAS_CONTINUIDAD.md](DICCIONARIO_FISICO_SUSCRIPCIONES_FACTURACION_SAAS_CONTINUIDAD.md). Los cobros de la plataforma son independientes de cajas, fondos y ledgers del tenant. No implica DDL ni implementación.

## 15. Revisión física de auditoría, alertas y notificaciones

La revisión [REVISION_FISICA_RELACIONAL_AUDITORIA_SEGURIDAD_ALERTAS_NOTIFICACIONES.md](REVISION_FISICA_RELACIONAL_AUDITORIA_SEGURIDAD_ALERTAS_NOTIFICACIONES.md) confirma que las entidades ya enumeradas para `audit_events`, `security_alerts`, sus historiales, políticas/versiones, etapas, asignaciones, ejecuciones, destinatarios, incidencias, prevenciones, `notifications`, `notification_deliveries`, preferencias y grupos son suficientes para el alcance revisado. **Esta revisión no agrega entidades propias; el inventario global vigente, actualizado por los contratos de reversión, cobros iniciales, evidencia de cumplimiento y el ledger de resolución de diferencias, es de 202.**

La revisión exige ámbitos excluyentes tenant/plataforma, actores y destinos tipados, FK compuestas, versiones inmutables, idempotencia por episodio/entrega, separación entre atención y despacho, grupos sin efecto de autorización y workers con contexto confiable. Los hallazgos AUD-01 a AUD-18 y los 34 casos de aceptación se desarrollan en el documento específico. Las claves candidatas/columnas exactas, RLS SQL y pruebas PostgreSQL siguen pendientes; esta matriz no es DDL ni implementación.

## 16. Revisión física de archivos, informes y exportaciones

La revisión [REVISION_FISICA_RELACIONAL_ARCHIVOS_INFORMES_EXPORTACIONES.md](REVISION_FISICA_RELACIONAL_ARCHIVOS_INFORMES_EXPORTACIONES.md) confirma que las entidades existentes son suficientes; el total se mantiene en **200**, con las siete altas tipadas formalizadas en los contratos de reversión y cobros iniciales. Antes del DDL se deben cerrar: UNIQUE tenant-safe de `stored_files`, `report_runs`, `report_exports` y `account_statement_exports); FK compuestas archivo-ejecución-exportación-snapshot; idempotencia de solicitudes y artefactos; actor/membresía tenant-safe; vínculo propietario de archivo; snapshot inmutable de sucursales; watermarks/snapshot consistente para cortes multifuente; claim/lease de workers; y ciclo de vida/retención de objetos.

Se reutilizan `stored_files` para importaciones, medios, adjuntos y exportaciones; `report_runs` y `report_exports` para ejecución y artefactos; `account_statement_exports` para snapshot de estado de cuenta; y `audit_events` para trazabilidad. No se agregan tablas de eventos de exportación, programación recurrente, referencias genéricas ni colas paralelas. Las columnas y constraints exactas, RLS SQL, proveedor de storage, cifrado, antimalware y pruebas siguen pendientes. Esta matriz sigue siendo especificación, no DDL.


## 17. Pedidos, reservas, catálogo online, entregas y producción

El diccionario físico preliminar [DICCIONARIO_FISICO_PEDIDOS_RESERVAS_CATALOGO_ENTREGAS_PRODUCCION.md](DICCIONARIO_FISICO_PEDIDOS_RESERVAS_CATALOGO_ENTREGAS_PRODUCCION.md) desarrolla las entidades ya incluidas en esta matriz: `catalog_settings`, `catalog_products`, `catalog_product_media`, `web_orders`, `web_order_items`, `web_order_events`, `order_partial_proposals`, `order_deliveries`, `order_delivery_items`, `delivery_sales`, `order_shipping_charges`, `order_shipping_allocations`, `stock_reservations`, `stock_reservation_items`, `stock_reservation_events`, `recipes`, `recipe_items`, `production_orders`, `production_consumptions`, `production_outputs`, `combos` y `combo_items`.

Se agregan ocho entidades tipadas para cobros iniciales, evidencia de cumplimiento, cancelación de venta y reversión de pago a proveedor: el total pasa de **193 a 201**. Las demás relaciones y contratos permanecen sin cambios. Las claves compuestas deben asegurar coincidencia de tenant y sucursal entre pedido, renglón, reserva, entrega, venta, movimiento, receta, orden de producción y producto. Las reservas no mueven stock físico; las entregas parciales generan ventas independientes idempotentes; la producción consume ingredientes y genera salida en una sola transacción. Los combos descuentan componentes por defecto o SKU terminado, nunca ambos. El detalle de columnas, índices, RLS y pruebas está en el diccionario enlazado; sigue pendiente DDL y validación PostgreSQL.


## 18. Contrato de sincronización offline

Las cuatro entidades existentes `business_device_registrations`, `device_sync_cursors`, `sync_operations` y `sync_conflicts` se desarrollan columna por columna en [DICCIONARIO_FISICO_SINCRONIZACION_OFFLINE_COLAS.md](DICCIONARIO_FISICO_SINCRONIZACION_OFFLINE_COLAS.md). No se incorporan entidades nuevas en este dominio; el inventario global vigente es de 202.

La idempotencia se limita por comercio, registro de dispositivo y clave. `sync_operations` conserva además unicidad de `client_operation_id` y de secuencia local por dispositivo. El cursor de pull es opaco y separado del ACK de aplicación local. `sync_conflicts` se vincula por FK compuesta a la operación. Dispositivo, membresía, tenant, sucursal, permisos y suscripción se validan en servidor; el payload no los establece como autoridad.


## 19. Reconciliación canónica del inventario — 20/12/2026

La auditoría `AUDITORIA_RECONCILIACION_INVENTARIO_RELACIONES_202_ENTIDADES_2026-12-20.md` coteja nombres exactos y confirma 202 entidades únicas, idénticas en esta matriz, `INVENTARIO_FISICO_Y_PERFILES_RLS.md` y `MANIFIESTO_COBERTURA_202_ENTIDADES_2026-12-19.md`.

**Aclaración de corte histórico:** el párrafo de la revisión de archivos/informes que dice que el total se mantiene en 200 corresponde al corte de esa revisión. No es el total vigente. La secuencia histórica es 193 → 201 → 202; el total canónico actual es 202.

La matriz de relaciones incorpora diez filas explícitas para alertas de seguridad y catálogo de monedas. Quedan 39 entidades con mención contextual sin fila relacional individual; deben convertirse en filas cuando haya relaciones que requieran integridad o recibir N/A justificado. La igualdad de inventarios no implica cierre de columnas, constraints, índices ni DDL.


## 20. Precedencia global de locks y publicación de eventos — 21/12/2026

La precedencia transversal y el contrato de publicación recuperable se documentan en [CONTRATO_GLOBAL_ORDEN_LOCKS_PUBLICACION_EVENTOS_2026-12-21.md](CONTRATO_GLOBAL_ORDEN_LOCKS_PUBLICACION_EVENTOS_2026-12-21.md). No incorpora entidades nuevas ni modifica el inventario canónico de 202.

Responsabilidades de entidades existentes:
- sync_operations: comandos entrantes y resultado idempotente de sincronización.
- audit_events: auditoría append-only, no cola de despacho.
- notifications y notification_deliveries: notificación lógica y entrega recuperable por canal.
- subscription_notices: planificación de avisos SaaS, materializados por servicio confiable en el tenant destinatario.

No se agrega una outbox genérica en v1. Las integraciones externas distintas de notificaciones quedan diferidas y deberán justificar cualquier entidad adicional mediante revisión formal del inventario, RLS, retención y pruebas. M06-B26/B27 permanecen pendientes de materialización y pruebas PostgreSQL.
