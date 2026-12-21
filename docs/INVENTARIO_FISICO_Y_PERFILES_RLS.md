# Inventario físico y perfiles de políticas RLS — NaturalGestion

**Estado:** especificación de cierre previa al DDL. No contiene migraciones ejecutables ni acredita políticas RLS implementadas.
**Fuente de entidades:** `docs/MATRIZ_ENTIDADES_POSTGRESQL.md` (matriz maestra vigente consultada en la rama `main`).
**Objetivo:** asignar a cada entidad propuesta un ámbito de seguridad y un perfil inicial de operaciones, sin inventar tablas ni confundir el diseño lógico con tablas ya creadas.

**Integridad referencial:** complementar este inventario con [MATRIZ_RELACIONES_CLAVES_FORANEAS_RESTRICCIONES.md](MATRIZ_RELACIONES_CLAVES_FORANEAS_RESTRICCIONES.md). Las FK compuestas y constraints no sustituyen RLS; ambas capas deben probarse de forma independiente.

## 1. Criterios de lectura

- El inventario enumera las entidades propuestas en la matriz maestra; una fila no prueba que exista una tabla física.
- `G`: plataforma/global. `T`: comercio/tenant. `B`: sucursal. `H`: histórico o ledger append-only. `X`: integración/operación técnica.
- En entidades mixtas se debe resolver el ámbito de cada fila o dividir la entidad; no se permite una política ambigua que abra el tenant completo.
- RLS limita filas por tenant. La API también valida identidad, membresía activa, permiso atómico, alcance de sucursal, estado de suscripción y reglas transaccionales.
- Los perfiles de abajo son el mínimo seguro. Una política más restrictiva es válida; una más permisiva requiere justificación documentada y pruebas.

## 2. Contexto y roles PostgreSQL requeridos

1. La API autentica y resuelve identidad, membresía, comercio, sucursal, permisos y suscripción desde fuentes confiables.
2. El contexto tenant y, cuando corresponda, sucursal se establece dentro de cada transacción mediante variables locales de transacción o mecanismo equivalente. El cliente no puede establecer directamente ese contexto.
3. Contexto ausente, vacío, inválido o revocado produce cero filas y rechazo de escrituras.
4. Las conexiones del pool se limpian al finalizar; no se conserva contexto entre transacciones.
5. Rol runtime sin `SUPERUSER`, `BYPASSRLS` ni propiedad de tablas protegidas. RLS habilitado y forzado en todas las tablas tenant-scoped.
6. Migraciones usan credencial separada. Workers no reciben bypass global: recuperan tenant desde el trabajo autenticado y abren contexto acotado por transacción.
7. Funciones `SECURITY DEFINER` quedan prohibidas por defecto. Cualquier excepción exige propietario restringido, `search_path` fijo, validación explícita de tenant/actor, superficie mínima y pruebas de bypass.

## 3. Perfiles de operación

| Perfil | SELECT | INSERT | UPDATE | DELETE |
|---|---|---|---|---|
| G — global | Solo datos globales necesarios para la función autenticada; no expone secretos internos. | Solo servicio de plataforma/migración. | Solo servicio de plataforma con auditoría/versionado. | Denegado en runtime; cambios de catálogo por desactivación/versionado. |
| T — comercio | `business_id` coincide con tenant de la transacción y membresía activa. | API con permiso, tenant derivado del servidor y FK tenant-safe. | API con permiso; no se permite cambiar tenant ni claves de pertenencia. | Denegado físicamente en runtime; baja lógica autorizada cuando aplique. |
| B — sucursal | Tenant coincide y sucursal pertenece al conjunto autorizado; informes consolidados filtran sucursales autorizadas. | API valida permiso, tenant, sucursal y relación con padre. | Igual que INSERT; cambio de sucursal solo mediante flujo de transferencia/corrección explícito. | Denegado por defecto; baja lógica solo para configuración mutable sin historia. |
| H — histórico | Tenant y sucursal del evento; lectura sensible requiere permiso y puede auditarse. | Solo operación de dominio validada, idempotente y transaccional. | Denegado para eventos confirmados; corrección por evento compensatorio. | Denegado en runtime, incluidos administradores comerciales. |
| X — técnico | Tenant, usuario/propósito y alcance de sucursal cuando corresponda. | API/worker autorizado con identificador de trabajo validado y tenant resuelto en servidor. | Solo transiciones de estado previstas; conservar historial de intentos y resultados. | Según retención documentada y proceso técnico aislado; nunca por endpoint comercial ordinario. |

**Diccionarios físicos comerciales:** catálogo, unidades, presentaciones, precios y costos se detallan en [DICCIONARIO_FISICO_CATALOGO_PRECIOS_COSTOS.md](DICCIONARIO_FISICO_CATALOGO_PRECIOS_COSTOS.md); saldos, movimientos, ajustes, conteos, transferencias, tránsito y conciliación de inventario se detallan en [DICCIONARIO_FISICO_INVENTARIO_MOVIMIENTOS.md](DICCIONARIO_FISICO_INVENTARIO_MOVIMIENTOS.md).

**Importante:** RLS no debe inferir permiso granular a partir de un UUID ni aceptar un `business_id` enviado libremente por web/Android. Los controles de sucursal y permiso se validan también en API; el predicado RLS de sucursal solo se incorpora cuando el contexto de sucursal sea confiable.

## 4. Inventario entidad por entidad

La columna “Perfil inicial” define el comportamiento base; las restricciones especiales de append-only, sucursal o acceso global prevalecen sobre el perfil general.

| Entidad propuesta | Ámbito fuente | Ámbito de seguridad | Perfil inicial |
|---|---|---|---|
| `users` | G | G | Lectura mínima autenticada según finalidad; escritura solo por proceso de plataforma/migración. Sin contexto tenant. |
| `businesses` | T raíz | T raíz | Acceso del tenant mediante membresía; alta inicial y cambios de titularidad por flujo privilegiado controlado. |
| `branches` | B | B | SELECT solo sucursales autorizadas; INSERT/UPDATE con permiso y sucursal validada; DELETE denegado o baja lógica autorizada. |
| `business_memberships` | T | T | SELECT/INSERT/UPDATE dentro del tenant activo con permiso; DELETE físico denegado salvo retención/purga separada. |
| `roles` | T | T | SELECT/INSERT/UPDATE dentro del tenant activo con permiso; DELETE físico denegado salvo retención/purga separada. |
| `permissions` | G | G | Lectura mínima autenticada según finalidad; escritura solo por proceso de plataforma/migración. Sin contexto tenant. |
| `role_permissions` | T | T | SELECT/INSERT/UPDATE dentro del tenant activo con permiso; DELETE físico denegado salvo retención/purga separada. |
| `membership_roles` | T | T | SELECT/INSERT/UPDATE dentro del tenant activo con permiso; DELETE físico denegado salvo retención/purga separada. |
| `membership_branch_scopes` | T | T | SELECT/INSERT/UPDATE dentro del tenant activo con permiso; DELETE físico denegado salvo retención/purga separada. |
| `membership_branches` | B | B | SELECT solo sucursales autorizadas; INSERT/UPDATE con permiso y sucursal validada; DELETE denegado o baja lógica autorizada. |
| `business_ownership_periods` | T/H | T + H | SELECT con permiso de titularidad; escritura solo por servicio transaccional de onboarding/transferencia; períodos cerrados inmutables. |
| `business_invitations` | T/X | T + X | Invitante/admin autorizado; destinatario solo por endpoint de canje autenticado, nunca SELECT público; token hash y transiciones controladas. |
| `business_invitation_roles` | T | T | Lectura/escritura solo por servicio de invitaciones y administración autorizada; FK tenant-safe; sin rol Propietario. |
| `business_invitation_branches` | B | B | Alcance de sucursal validado; solo sucursales del mismo tenant y por flujo de invitación. |
| `ownership_transfer_requests` | T/H | T + H | Solo titular actual/entrante y servicio autorizado; aceptación y ejecución online; eventos auditados. |
| `business_recovery_cases` | G/X | G/X plataforma | Fuera de RLS comercial; acceso exclusivo a revisores asignados y servicio de plataforma; cada lectura auditada. |
| `business_recovery_case_evidence` | G/X | G/X plataforma | Objetos privados; acceso mínimo de revisores del expediente; sin URL pública; lectura auditada. |
| `business_recovery_case_events` | G/H | G/H plataforma | Append-only; inserción por flujo de recuperación; UPDATE/DELETE denegados. |
| `business_recovery_case_notifications` | G/X | G/X plataforma | Servicio de notificaciones; estados/reintentos acotados; datos de destinatario minimizados. |
| `auth_sessions` | G/X | G/X usuario | SELECT solo sesiones propias; revocación por usuario/servicio de seguridad; sin tokens en claro. |
| `registered_devices` | G/X | G/X usuario | SELECT y revocación solo dispositivos propios; no usar identificadores de hardware; invalidar sesiones asociadas. |
| `role_permission_events` | H/T | H/T | Lectura con permiso de auditoría/administración; INSERT por transacción de dominio; UPDATE/DELETE denegados. |
| `membership_scope_events` | H/T | H/T | Lectura con permiso de auditoría/administración; INSERT por transacción de dominio; UPDATE/DELETE denegados. |
| `business_settings` | T | T | SELECT/INSERT/UPDATE dentro del tenant activo con permiso; DELETE físico denegado salvo retención/purga separada. |
| `branch_settings` | B | B | SELECT solo sucursales autorizadas; INSERT/UPDATE con permiso y sucursal validada; DELETE denegado o baja lógica autorizada. |
| `categories` | T | T | SELECT/INSERT/UPDATE dentro del tenant activo con permiso; DELETE físico denegado salvo retención/purga separada. |
| `unit_definitions` | G | G | Catálogo canónico global; lectura mínima; escritura solo plataforma/migración. |
| `units_of_measure` | T | T | Unidades estándar instanciadas o personalizadas por comercio; RLS tenant y permiso de catálogo. |
| `unit_conversions` | T | T | SELECT/INSERT/UPDATE dentro del tenant activo con permiso; DELETE físico denegado salvo retención/purga separada. |
| `products` | T | T | SELECT/INSERT/UPDATE dentro del tenant activo con permiso; DELETE físico denegado salvo retención/purga separada. |
| `product_branch_settings` | B | B | SELECT solo sucursales autorizadas; INSERT/UPDATE con permiso y sucursal validada; DELETE denegado o baja lógica autorizada. |
| `product_presentations` | T | T | SELECT/INSERT/UPDATE dentro del tenant activo con permiso; DELETE físico denegado salvo retención/purga separada. |
| `costing_policies` | T | T | SELECT/INSERT/UPDATE dentro del tenant activo con permiso; DELETE físico denegado salvo retención/purga separada. |
| `costing_policy_history` | H/T | H + ámbito indicado | SELECT dentro del tenant y sucursal autorizada; INSERT por operación de dominio validada; UPDATE/DELETE ordinarios denegados. |
| `product_branch_cost_state` | B | B | SELECT solo sucursales autorizadas; INSERT/UPDATE con permiso y sucursal validada; DELETE denegado o baja lógica autorizada. |
| `product_cost_events` | H/B | H + ámbito indicado | SELECT dentro del tenant y sucursal autorizada; INSERT por operación de dominio validada; UPDATE/DELETE ordinarios denegados. |
| `negative_stock_cost_layers` | H/B | H/B | Capas de origen inmutables; remanente derivado de regularizaciones confirmadas; sin UPDATE/DELETE. |
| `negative_stock_cost_regularizations` | H/B | H/B | Regularizaciones idempotentes vinculadas a recepciones; escritura solo por servicio de costeo. |
| `negative_stock_cost_regularization_items` | H/B | H/B | Detalle de consumo de capas; sin UPDATE/DELETE; límites bloqueados en transacción. |
| `price_lists` | T | T | SELECT/INSERT/UPDATE dentro del tenant activo con permiso; DELETE físico denegado salvo retención/purga separada. |
| `price_list_versions` | H/T | H/T | Versiones publicadas inmutables; publicación transaccional con permiso especial. |
| `product_prices` | T | T | Precio general por versión/producto/presentación; inmutable al publicar. |
| `branch_product_prices` | B | B | Excepción por sucursal y versión; validar alcance y permiso específico. |
| `price_history` | H/T | H/T | Eventos append-only de precios generales; lectura con permiso de historial y sin UPDATE/DELETE. |
| `branch_price_history` | H/B | H/B | Eventos append-only de excepciones por sucursal; lectura con permiso y alcance de sucursal. |
| `inventory_balances` | B | B | SELECT solo sucursales autorizadas; INSERT/UPDATE con permiso y sucursal validada; DELETE denegado o baja lógica autorizada. |
| `inventory_movements` | H/B | H + ámbito indicado | SELECT con permiso y sucursal autorizada; INSERT solo por operación de dominio transaccional; UPDATE/DELETE denegados. |
| `inventory_adjustments` | B/H | B + H al confirmar | Borradores visibles por sucursal; confirmar requiere permiso de ajuste, motivo y aprobación si corresponde; confirmado inmutable. |
| `inventory_adjustment_items` | B/H | B + H al confirmar | Detalle tenant/sucursal; diferencia calculada y saldo revalidado por servidor; movimiento enlazado al confirmar. |
| `stock_counts` | B | B | Sesiones por sucursal; permisos de conteo/conciliación separados; cancelación solo antes de conciliar. |
| `stock_count_items` | B | B + referencia H al conciliar | Conteos y recuentos por sesión; solo renglones aceptados generan ajustes; historial de conteo protegido. |
| `stock_reservations` | B | B | SELECT solo sucursales autorizadas; INSERT/UPDATE con permiso y sucursal validada; DELETE denegado o baja lógica autorizada. |
| `stock_reservation_items` | B | B | SELECT solo sucursales autorizadas; INSERT/UPDATE con permiso y sucursal validada; DELETE denegado o baja lógica autorizada. |
| `stock_reservation_events` | H/B | H + ámbito indicado | SELECT dentro del tenant y sucursal autorizada; INSERT por operación de dominio validada; UPDATE/DELETE ordinarios denegados. |
| `stock_transfers` | B | B | SELECT solo sucursales autorizadas; INSERT/UPDATE con permiso y sucursal validada; DELETE denegado o baja lógica autorizada. |
| `stock_transfer_items` | B | B | SELECT solo sucursales autorizadas; INSERT/UPDATE con permiso y sucursal validada; DELETE denegado o baja lógica autorizada. |
| `stock_transfer_dispatches` | H/B | H + ámbito indicado | SELECT con permiso y alcance sobre origen; INSERT por despacho transaccional; UPDATE/DELETE denegados. |
| `stock_transfer_dispatch_items` | H/B | H + ámbito indicado | SELECT con permiso y alcance de origen; INSERT atómico con movimiento/costo; UPDATE/DELETE denegados. |
| `stock_transfer_receipts` | H/B | H + ámbito indicado | SELECT dentro del tenant y sucursal autorizada; INSERT por operación de dominio validada; UPDATE/DELETE ordinarios denegados. |
| `stock_transfer_receipt_items` | H/B | H + ámbito indicado | SELECT dentro del tenant y sucursal autorizada; INSERT por operación de dominio validada; UPDATE/DELETE ordinarios denegados. |
| `stock_transfer_discrepancies` | H/B | H + ámbito de origen/destino según hecho | SELECT con permiso y alcance de la transferencia; INSERT por detección validada; hecho original append-only, sin UPDATE/DELETE. |
| `stock_transfer_discrepancy_events` | H/B | H + ámbito de origen/destino según resolución | SELECT con permiso de transferencias/diferencias y alcance de ambas sucursales cuando corresponda; INSERT solo por servicio transaccional de resolución; UPDATE/DELETE denegados. |
| `stock_transfer_charges` | B | B | SELECT solo sucursales autorizadas; INSERT/UPDATE con permiso y sucursal validada; DELETE denegado o baja lógica autorizada. |
| `stock_transfer_charge_allocations` | H/B | H + ámbito indicado | SELECT dentro del tenant y sucursal autorizada; INSERT por operación de dominio validada; UPDATE/DELETE ordinarios denegados. |
| `suppliers` | T | T | SELECT/INSERT/UPDATE dentro del tenant activo con permiso; DELETE físico denegado salvo retención/purga separada. |
| `purchases` | B | B | SELECT solo sucursales autorizadas; INSERT/UPDATE con permiso y sucursal validada; DELETE denegado o baja lógica autorizada. |
| `purchase_items` | B | B | SELECT solo sucursales autorizadas; INSERT/UPDATE con permiso y sucursal validada; DELETE denegado o baja lógica autorizada. |
| `purchase_receipts` | B/H | B + H | Lectura/escritura según sucursal y operación; movimientos confirmados append-only, corrección por reversión. |
| `purchase_receipt_items` | B/H | B + H | Detalle presentado/aceptado/rechazado; solo cantidades aceptadas generan stock/costo; confirmado inmutable. |
| `purchase_receipt_discrepancies` | H/B | H + ámbito de sucursal | Fila base inmutable al confirmar; no altera stock/deuda por sí sola. |
| `purchase_receipt_discrepancy_events` | H/B | H + ámbito de sucursal | Resoluciones append-only; transición autorizada; UPDATE/DELETE denegados. |
| `purchase_item_closures` | H/B | H + ámbito de sucursal | Cierre append-only de saldo no recibido; permiso específico y motivo; no afecta stock/deuda. |
| `purchase_returns` | B/H | B + H | Lectura/escritura según sucursal y operación; movimientos confirmados append-only, corrección por reversión. |
| `purchase_return_items` | B/H | B + H | Devolución vinculada a recepción original; salida física, costo y existencia revalidados transaccionalmente. |
| `clients` | T | T | SELECT/INSERT/UPDATE dentro del tenant activo con permiso; DELETE físico denegado salvo retención/purga separada. |
| `sales` | B/H | B + H | Lectura/escritura según sucursal y operación; movimientos confirmados append-only, corrección por reversión. |
| `sale_items` | B/H | B + H | Lectura/escritura según sucursal y operación; movimientos confirmados append-only, corrección por reversión. |
| `sale_payment_components` | B/H | B + H | Cobros iniciales de venta; fuente de entrada tipada a caja/fondos, incluso sin cliente. |
| `sale_fulfillment_events` | H/B | H + B | Historial append-only de entrega/no entrega por renglón; evidencia privada y verificación server-side. |
| `sale_returns` | B/H | B + H | Lectura/escritura según sucursal y operación; movimientos confirmados append-only, corrección por reversión. |
| `sale_reversals` | B/H | B + H | Expediente integral de cancelación; solo antes de entrega/retirada acreditada; aprobación y ejecución por servicio; append-only al confirmar. |
| `sale_reversal_items` | B/H | B + H | Detalle de todos los renglones originales; fuente de movimientos/eventos compensatorios para productos inventariables. |
| `sale_reversal_refund_components` | B/H | B + H | Distribución de reintegro por cobro inicial o aplicación posterior; fuente de salida de caja/fondos, nunca ambas. |
| `receivable_adjustments` | H/T | H + tenant/cliente | Asiento compensatorio de obligación; lectura consolidada con permiso; INSERT por servicio; UPDATE/DELETE denegados. |
| `sale_return_items` | B/H | B + H | Lectura/escritura según sucursal y operación; movimientos confirmados append-only, corrección por reversión. |
| `sale_item_tax_snapshots` | B/H | B + H | Snapshots administrativos inmutables; no constituyen comprobantes fiscales. |
| `sale_discount_allocations` | B/H | B + H | Asignación snapshot inmutable; suma debe conciliar con descuento general. |
| `sale_return_receipts` | B/H | B + H | Recepción física por sucursal; solo cantidad aceptada/usada genera stock. |
| `business_credit_policies` | T | T | Administración solo con permiso; una versión vigente; cambios auditados. |
| `client_credit_settings` | T | T | Override por cliente; lectura/escritura con permiso; no altera snapshots previos. |
| `credit_policy_events` | H/T | H + tenant | Historial append-only de políticas; UPDATE/DELETE denegados. |
| `credit_authorizations` | B/H | B + H | Excepción puntual de venta; permiso especial y motivo obligatorio; inmutable. |
| `payment_promises` | T | T | Una activa por cliente/comercio; gestión con permisos independientes. |
| `payment_promise_receivables` | H/T | H + tenant y sucursal de cada obligación | Asociación de consulta; debe validar cliente/comercio y alcance de los documentos. |
| `payment_promise_events` | H/T | H + tenant | Historial append-only; modificación/cancelación con permisos especiales separados. |
| `account_statement_exports` | H/T | H + alcance de sucursales del snapshot | Exportar requiere permiso específico; registrar filtros, usuario y contenido/hash. |
| `receivables` | B/H | B + H | Obligación conserva sucursal de origen; consulta consolidada por cliente requiere permiso y alcance explícito. |
| `receivable_payments` | B/H | B + H | Lectura/escritura según sucursal y operación; movimientos confirmados append-only, corrección por reversión. |
| `payment_components` | B/H | B + H | Lectura/escritura según sucursal y operación; movimientos confirmados append-only, corrección por reversión. |
| `receivable_applications` | B/H | B + H | Aplicación entre sucursales requiere autorización sobre origen y destino; append-only y reversible por compensación. |
| `customer_credit_ledger` | H/B | H + alcance de origen/operación | Saldo consolidado por cliente; movimientos conservan sucursal; UPDATE/DELETE denegados. |
| `payables` | B | B con consulta consolidada por proveedor/tenant | Obligación conserva sucursal de origen; cuenta corriente compartida; consulta cruzada requiere permiso consolidado explícito. |
| `supplier_payments` | B/H | B + H | Pago solo online; permiso en sucursal pagadora; confirmado inmutable y reversible por evento compensatorio. |
| `supplier_payment_components` | B/H | B + H | Medios habilitados por sucursal; suma igual al pago; vínculos a caja/fondos; inmutable al confirmar. |
| `supplier_payment_reversals` | B/H | B + H | Expediente de reversión total/parcial; sucursal pagadora, proveedor y permiso específico; append-only al confirmar. |
| `supplier_payment_reversal_components` | B/H | B + H | Detalle por componente original; movimiento entrante de reintegro solo al confirmarse efectivamente. |
| `payable_applications` | H/T | H + ámbito indicado | SELECT dentro del tenant y sucursal autorizada; INSERT por operación de dominio validada; UPDATE/DELETE ordinarios denegados. |
| `supplier_credit_ledger` | H/T | H + ámbito indicado | Cuenta corriente consolidada por proveedor/comercio; aplicaciones y reintegros append-only; acceso consolidado con permiso. |
| `expenses` | T/B | T o B por fila | Debe definirse explícitamente por fila; tenant siempre obligatorio y branch_id solo cuando el registro sea de sucursal. |
| `expense_payments` | B/H | B + H | Lectura/escritura según sucursal y operación; movimientos confirmados append-only, corrección por reversión. |
| `expense_allocations` | H/T | H + ámbito indicado | SELECT dentro del tenant y sucursal autorizada; INSERT por operación de dominio validada; UPDATE/DELETE ordinarios denegados. |
| `acquisition_cost_allocations` | H/B | H + ámbito indicado | Capitalización solo con política explícita; evitar doble asignación; append-only y reversible. |
| `cash_registers` | B | B | SELECT solo sucursales autorizadas; INSERT/UPDATE con permiso y sucursal validada; DELETE denegado o baja lógica autorizada. |
| `cash_sessions` | B/H | B + H | Apertura online exclusiva por caja; lectura por sucursal; cierre pendiente bloquea nueva sesión; transiciones autorizadas. |
| `cash_movements` | B/H | B + H | Ledger de efectivo; lectura por sucursal; inserción por operación validada; UPDATE/DELETE denegados; reversión compensatoria. |
| `cash_session_events` | H/T | H + tenant | Eventos append-only; transición solo por servicio de dominio; UPDATE/DELETE denegados. |
| `cash_session_closures` | B/H | B + H | Snapshot de cierre; acceso por sucursal; procesamiento idempotente; inmutable tras confirmar. |
| `cash_count_items` | B/H | B + H | Detalle de arqueo; validar pertenencia a sesión/caja/sucursal; cierre inmutable. |
| `cash_count_adjustments` | B/H | B + H | Solicitud/aprobación con permiso específico; publicar movimiento solo por servicio; UPDATE/DELETE ordinarios denegados. |
| `internal_cash_transfer_events` | H/T | H + tenant y alcance origen/destino | Eventos append-only; requiere permiso de ambas sucursales; UPDATE/DELETE denegados. |
| `fund_movements` | B/H o T/H | Alcance de fund_account_id | Acceso heredado de cuenta; movimientos append-only; no exponer cuenta business sin permiso consolidado. |
| `fund_transfers` | T/B | Alcance de cuentas origen/destino | Operación requiere permiso sobre ambas cuentas; validación de mismo comercio/moneda. |
| `cash_fund_transfers` | B/H | B + H | Requiere permiso sobre caja y cuenta destino/origen; despacho y confirmación separados. |
| `expense_payment_components` | B/H | B + H | Permiso de pago de gasto; medios habilitados; componentes inmutables al confirmar. |
| `cash_counts` | B/H | B + H | Arqueos por sesión; borrador según permiso; enviados/cerrados inmutables; ajuste por movimiento separado. |
| `internal_cash_transfers` | B/H | B + H | Acceso requiere permiso sobre origen y destino; despacho/recepción separados; ledger compensatorio. |
| `payment_methods` | T | T | SELECT/INSERT/UPDATE dentro del tenant activo con permiso; DELETE físico denegado salvo retención/purga separada. |
| `branch_payment_methods` | B | B | SELECT solo sucursales autorizadas; INSERT/UPDATE con permiso y sucursal validada; DELETE denegado o baja lógica autorizada. |
| `fund_accounts` | T/B | T o B por fila | account_scope business/branch obligatorio; branch_id coherente con alcance; acceso consolidado requiere permiso específico. |
| `settlements` | T/B | T o B por fila | Cuenta de operador y alcance explícito; lectura por sucursal/permiso consolidado; conciliación con permiso específico. |
| `settlement_items` | T/B | T o B por fila | Validar alcance de cuenta y componentes incluidos; unicidad para evitar doble liquidación. |
| `settlement_adjustments` | H/T | H + ámbito indicado | SELECT dentro del tenant y sucursal autorizada; INSERT por operación de dominio validada; UPDATE/DELETE ordinarios denegados. |
| `loyalty_programs` | T | T | SELECT/INSERT/UPDATE dentro del tenant activo con permiso de configuración; historial de vigencias; DELETE físico denegado. |
| `loyalty_program_events` | H/T | H + tenant | SELECT con permiso de auditoría; INSERT por operación validada; UPDATE/DELETE denegados. |
| `loyalty_memberships` | T | T | SELECT/INSERT/UPDATE dentro del tenant y permiso Club; baja lógica; DELETE físico denegado. |
| `loyalty_membership_events` | H/T | H + tenant | SELECT con permiso Club/auditoría; INSERT por transición validada; UPDATE/DELETE denegados. |
| `loyalty_point_lots` | H/T | H + tenant y socio | SELECT según permiso y alcance; INSERT por acreditación validada; UPDATE/DELETE ordinarios denegados. |
| `loyalty_point_ledger` | H/T | H + tenant y socio | SELECT según permiso y alcance; INSERT solo por transacción de dominio; UPDATE/DELETE denegados. |
| `loyalty_lot_consumptions` | H/T | H + tenant y lote | SELECT según permiso y alcance; INSERT por canje/reversión validada; UPDATE/DELETE denegados. |
| `loyalty_rewards` | T | T | SELECT/INSERT/UPDATE dentro del tenant con permiso; DELETE físico denegado. |
| `loyalty_redemptions` | B/H | B + H | Lectura/escritura según sucursal y permiso de canje; confirmadas append-only, reversión compensatoria. |
| `loyalty_redemption_events` | H/B | H + sucursal | SELECT según alcance y permiso; INSERT por transición autorizada; UPDATE/DELETE denegados. |
| `loyalty_point_expiration_runs` | X/T | X + tenant | Solo worker autorizado; lectura de estado por permiso técnico/auditoría; idempotencia y checkpoints protegidos. |
| `catalog_settings` | T | T | SELECT/INSERT/UPDATE dentro del tenant activo con permiso; DELETE físico denegado salvo retención/purga separada. |
| `catalog_products` | T | T | SELECT/INSERT/UPDATE dentro del tenant activo con permiso; DELETE físico denegado salvo retención/purga separada. |
| `catalog_product_media` | T | T | SELECT/INSERT/UPDATE dentro del tenant activo con permiso; DELETE físico denegado salvo retención/purga separada. |
| `web_orders` | T/B | T o B por fila | Debe definirse explícitamente por fila; tenant siempre obligatorio y branch_id solo cuando el registro sea de sucursal. |
| `web_order_items` | T/B | T o B por fila | Debe definirse explícitamente por fila; tenant siempre obligatorio y branch_id solo cuando el registro sea de sucursal. |
| `web_order_events` | H/T | H + ámbito indicado | SELECT dentro del tenant y sucursal autorizada; INSERT por operación de dominio validada; UPDATE/DELETE ordinarios denegados. |
| `order_partial_proposals` | H/T | H + ámbito indicado | SELECT dentro del tenant y sucursal autorizada; INSERT por operación de dominio validada; UPDATE/DELETE ordinarios denegados. |
| `order_deliveries` | B/H | B + H | Lectura/escritura según sucursal y operación; movimientos confirmados append-only, corrección por reversión. |
| `order_delivery_items` | B/H | B + H | Lectura/escritura según sucursal y operación; movimientos confirmados append-only, corrección por reversión. |
| `delivery_sales` | H/B | H + ámbito indicado | SELECT dentro del tenant y sucursal autorizada; INSERT por operación de dominio validada; UPDATE/DELETE ordinarios denegados. |
| `order_shipping_charges` | T/B | T o B por fila | Debe definirse explícitamente por fila; tenant siempre obligatorio y branch_id solo cuando el registro sea de sucursal. |
| `order_shipping_allocations` | H/B | H + ámbito indicado | SELECT dentro del tenant y sucursal autorizada; INSERT por operación de dominio validada; UPDATE/DELETE ordinarios denegados. |
| `recipes` | T | T | SELECT/INSERT/UPDATE dentro del tenant activo con permiso; DELETE físico denegado salvo retención/purga separada. |
| `combos` | T | T | Composición lógica del catálogo; cambios versionados/snapshot al vender; no borrar si tiene historial. |
| `combo_items` | T | T | Componentes del combo con FK tenant-safe a combo/producto; validar cantidades y vigencia. |
| `recipe_items` | T | T | SELECT/INSERT/UPDATE dentro del tenant activo con permiso; DELETE físico denegado salvo retención/purga separada. |
| `production_orders` | B/H | B + H | Lectura/escritura según sucursal y operación; movimientos confirmados append-only, corrección por reversión. |
| `production_consumptions` | B/H | B + H | Lectura/escritura según sucursal y operación; movimientos confirmados append-only, corrección por reversión. |
| `production_outputs` | B/H | B + H | Lectura/escritura según sucursal y operación; movimientos confirmados append-only, corrección por reversión. |
| `subscription_plans` | G plataforma | G plataforma | Catálogo versionado; lectura solo de campos publicables; escritura plataforma/migración. Sustituye el nombre legado `plans`. |
| `subscriptions` | G/H plataforma asociada a tenant | G/H plataforma | Plano de control autoritativo; `business_id` es referencia contractual. Tenant consulta por API/proyección y permiso; ninguna escritura directa ni RLS tenant sobre tablas de control. |
| `subscription_periods` | G/H plataforma | G/H plataforma | Períodos mensuales inmutables/snapshot; sin solapamiento; consulta tenant por API/proyección. |
| `subscription_invoices` | G/H plataforma | G/H plataforma | Cargos SaaS emitidos por la plataforma; lectura propia por API y permiso de facturación; no documento comercial del tenant. |
| `subscription_payments` | G/H plataforma | G/H plataforma | Pagos recibidos por la plataforma; confirmación/conciliación confiable e idempotente. |
| `subscription_payment_applications` | G/H plataforma | G/H plataforma | Aplicaciones parciales/total a facturas SaaS; no usar ledger/caja tenant. |
| `subscription_adjustments` | G/H plataforma opcional | G/H plataforma | Créditos/descuentos/notas de plataforma solo si se aprueban; trazabilidad compensatoria. |
| `subscription_events` | G/H plataforma | G/H plataforma | Append-only; transiciones por servicio; consulta del tenant filtrada por API/proyección. |
| `subscription_notices` | G/X plataforma | G/X plataforma | Registra intención/planificación; no duplica entregas. La notificación efectiva usa `notifications` y `notification_deliveries`. |
| `subscription_access_grants` | G/X plataforma | G/X plataforma | Emisión/revocación solo por servicio; grant firmado entregado al dispositivo, sin acceso directo a tabla. |
| `subscription_retention_jobs` | G/X plataforma | G/X plataforma | Evaluación/ejecución de retención postcancelación; worker aislado e idempotente. |
| `subscription_retention_events` | G/H plataforma | G/H plataforma | Historial append-only de exportación, bloqueo, conservación y baja. |
| `subscription_backup_jobs` | G/X plataforma opcional | G/X plataforma | Solo si no existe un motor de jobs de infraestructura reutilizable; autorización privilegiada y auditoría. |
| `import_runs` | X/T | X/T | Tenant obligatorio; usuario/actor/propósito y dispositivo validados; workers con contexto transaccional de tenant; payload mínimo. |
| `import_rows` | X/T | X/T | Tenant obligatorio; usuario/actor/propósito y dispositivo validados; workers con contexto transaccional de tenant; payload mínimo. |
| `stored_files` | T | T | SELECT/INSERT/UPDATE dentro del tenant activo con permiso; DELETE físico denegado salvo retención/purga separada. |
| `report_runs` | X/T | X/T | SELECT por tenant y actor/permiso; API valida código, versión, filtros y alcance antes de consultar; worker recupera contexto confiable; filtros/corte/sucursales fijados; payload mínimo; sin SQL arbitrario. |
| `report_exports` | X/T | X/T | Artefacto privado vinculado a ejecución; generación por worker autorizado; descarga revalida membresía, permiso, columnas sensibles y sucursales; URL no es autorización; expiración/revocación controladas. |
| `notifications` | X/T | X/T | Tenant obligatorio; usuario/actor/propósito y dispositivo validados; workers con contexto transaccional de tenant; payload mínimo. |
| `notification_preferences` | T | T | SELECT/INSERT/UPDATE dentro del tenant activo con permiso; DELETE físico denegado salvo retención/purga separada. |
| `notification_groups` | T | T | Administración con permiso específico; FK tenant-safe; grupos no conceden permisos. |
| `notification_group_memberships` | T/H | T/H | Asignaciones vigentes/revocadas con historial; validar que grupo y membresía pertenezcan al mismo tenant y que la membresía esté activa. |
| `notification_deliveries` | X/T | X/T | Entregas tenant-scoped; los avisos SaaS se materializan por servicio en el tenant destinatario después de validar membresía y permisos; idempotencia por destinatario/canal. |
| `business_device_registrations` | X/T | X/T | Vinculación tenant del dispositivo global; usuario y membresía autorizados; revocación y workers con contexto transaccional de tenant. |
| `device_sync_cursors` | X/T | X/T | Tenant obligatorio; usuario/actor/propósito y dispositivo validados; workers con contexto transaccional de tenant; payload mínimo. |
| `sync_operations` | X/T | X/T | Tenant obligatorio; usuario/actor/propósito y dispositivo validados; workers con contexto transaccional de tenant; payload mínimo. |
| `sync_conflicts` | X/T | X/T | Tenant obligatorio; usuario/actor/propósito y dispositivo validados; workers con contexto transaccional de tenant; payload mínimo. |
| `audit_events` | H/T + G/H plataforma | H/T y G/H separados | Eventos tenant: SELECT por permiso/alcance e INSERT por servicio; eventos plataforma: acceso solo roles de plataforma/auditoría. Append-only; UPDATE/DELETE ordinarios denegados. |
| `security_alerts` | X/T | X/T | Tenant obligatorio; consulta por permiso y alcance; atención solo por permiso específico; estado no se deriva de entregas. |
| `security_alert_events` | H/T | H + ámbito indicado | Historial append-only; INSERT por servicio confiable; SELECT por permiso/alcance; UPDATE/DELETE ordinarios denegados. |
| `security_alert_policies` | T | T | Administración solo por propietario/administradores con permiso; cambios generan nueva versión; tenant estricto. |
| `security_alert_policy_versions` | H/T | H/T | Versiones inmutables; SELECT por administradores autorizados; creación/publicación por servicio/API autorizada; sin UPDATE/DELETE ordinarios. |
| `security_alert_escalation_stages` | H/T | H/T | Hijas de versión inmutable; orden y plazos validados; sin ciclos ni edición histórica. |
| `security_alert_recipient_assignments` | H/T | H/T | Asignaciones versionadas; validar tipo/referencia, membresía, rol/grupo, vigencia y sucursal; cambios auditados. |
| `security_alert_escalation_runs` | H/T | H/T | Workers con tenant/política confiables; idempotencia y concurrencia; historial no editable por usuarios. |
| `security_alert_escalation_recipients` | H/T | H/T | Snapshot de destinatarios resueltos; referencias tenant-safe; sin acceso a datos de otros usuarios fuera del propósito. |
| `security_alert_configuration_incidents` | X/T | X/T | Solo propietario/administradores autorizados; apertura/resolución idempotente; no atiende alerta original. |
| `security_alert_preventions` | X/T | X/T | Consulta por administradores responsables; resolución automática auditada; nuevo episodio ante recurrencia. |
| `security_alert_prevention_events` | H/T | H/T | Historial append-only de episodios; INSERT por servicio confiable; sin UPDATE/DELETE ordinarios. |
| `currency_definitions` | G | G | Lectura mínima autenticada según finalidad; escritura solo por proceso de plataforma/migración. Sin contexto tenant. |

## 5. Reglas especiales por familia

### Identidad, titularidad y autorización
- `users` es identidad global: cada persona puede pertenecer a varios comercios. La lectura de perfil propio no concede lectura de otras membresías.
- `business_memberships`, `membership_roles`, `membership_branch_scopes` y `membership_branches` requieren protección especial: un miembro puede consultar su propia pertenencia según el diseño de privacidad; administración de membresías requiere permiso administrativo; cambios de titularidad siguen el flujo separado de doble aceptación y recuperación excepcional.
- `roles`, `role_permissions` y `business_settings` son tenant-scoped aunque el catálogo `permissions` sea global. Ninguna membresía puede concederse a sí misma permisos ni ampliar su alcance.
- `businesses` es raíz tenant: su creación se realiza en onboarding controlado; acceso posterior exige membresía activa. El titular único no se puede reemplazar mediante UPDATE ordinario.

### Catálogo, costos, precios e inventario
- Catálogo, clientes y proveedores compartidos son T. La configuración de producto, stock, costo y caja por sucursal es B.
- `inventory_balances` y `product_branch_cost_state` son proyecciones mutables reconciliables; solo procedimientos/API de dominio autorizados pueden actualizarlas. No reemplazan libros históricos.
- `inventory_movements`, `product_cost_events`, `price_history`, `costing_policy_history` y eventos de reservas/transferencias son H: sin UPDATE/DELETE ordinarios.
- Una transferencia tiene origen y destino del mismo tenant; el usuario debe tener alcance y permisos para cada lado. No existe una sucursal única de la transferencia: SELECT/INSERT/UPDATE deben validar `origin_branch_id` y `destination_branch_id` según la acción. Despachos se autorizan sobre origen; recepciones sobre destino; la conciliación de diferencias puede requerir ambos alcances. El despacho/recepción se registra como eventos separados y no se simula como una sucursal única accesible.
- `stock_transfer_discrepancies` conserva el hecho de detección inmutable. `stock_transfer_discrepancy_events` conserva resolución/reapertura/compensación append-only; el estado actual de la diferencia es una proyección derivada de esos eventos.

### Documentos, pagos, saldos y caja
- Cabeceras e ítems heredan tenant y sucursal del documento padre. FK compuestas impiden adjuntar ítems de otro comercio/sucursal.
- Pagos, componentes, aplicaciones, créditos y saldos deben conservar el tenant y la procedencia; las aplicaciones no pueden superar saldos ni cruzar clientes/proveedores o comercios.
- Los ledgers de crédito, deuda, pagos aplicados y ajustes confirmados son append-only. Un error se corrige mediante reversión/aplicación compensatoria, no editando el asiento original.
- Las cuentas corrientes compartidas por comercio pueden tener operaciones originadas en sucursales distintas; lectura consolidada requiere permiso y el alcance de sucursales correspondiente.

### Club, pedidos y producción
- Club y clientes son comunes al comercio; cada canje, acreditación o reversión conserva sucursal de origen cuando exista. El ledger, los lotes históricos, consumos y eventos confirmados son append-only.
- La consulta de saldo compartido no concede acceso al historial completo: cada movimiento se filtra por tenant, permiso Club y alcance de sucursal; el acceso consolidado requiere permiso explícito.
- Los canjes y las acreditaciones manuales requieren operación online autorizada. La acreditación automática originada en una venta offline se produce únicamente después de la aceptación del evento por el servidor y con idempotencia.
- La expiración se ejecuta mediante worker controlado; cada lote genera como máximo un asiento de vencimiento. Los procesos y checkpoints no son editables por usuarios comerciales.
- Pedidos del catálogo pueden nacer sin una sucursal final confirmada; su ámbito inicial T/B debe quedar resuelto al asignarse/aceptarse y antes de crear reservas, entregas o ventas.
- Entregas y producción son B; sus hijos heredan sucursal y tenant del padre. La relación entrega-venta es única e idempotente.

### SaaS, archivos, informes y sincronización
- `subscription_plans` y `currency_definitions` son catálogos G. Suscripciones, períodos, pagos y eventos SaaS pertenecen al plano de control de plataforma (G/H) y se consultan desde el tenant mediante proyección/API; no son ledgers del comercio.
- `stored_files` debe tener tenant propietario, metadatos de entidad y autorización. Storage privado y URL firmada breve; validar permiso en emisión y descarga, no confiar solo en prefijo/ruta del objeto.
- `report_runs` y `report_exports` heredan tenant, usuario solicitante y sucursales incluidas. La descarga vuelve a validar pertenencia y permisos; no basta con conocer el UUID o URL.
- `notifications` y `notification_deliveries` son X/T y quedan asociadas al tenant destinatario. Los avisos SaaS se originan en `subscription_notices` G/X y se materializan en el tenant mediante servicio confiable; las preferencias y grupos no amplían permisos.
- `registered_devices`, `device_sync_cursors`, `sync_operations` y `sync_conflicts` validan usuario, dispositivo registrado, tenant, sucursal y clave idempotente; payloads no deben poder introducir otro tenant.
- `audit_events` es append-only y admite H/T para eventos de comercio y G/H para eventos de plataforma; cada ámbito tiene roles de lectura separados. El runtime no puede modificar ni borrar eventos.

## 6. Integridad física obligatoria antes de las políticas

1. Toda tabla T/B/H/X tenant-owned incorpora `business_id NOT NULL`, salvo justificación formal cuando la relación al tenant se materialice por una FK compuesta inequívoca y la política sea segura; se prefiere columna explícita.
2. Toda tabla B incorpora `branch_id NOT NULL` y FK compuesta `(business_id, branch_id)` a `branches(business_id,id)`.
3. Cada relación hijo-padre tenant-scoped usa FK compuesta que incluya `business_id`; si ambos son B, incluir `branch_id` cuando la relación deba permanecer en la misma sucursal.
4. En tablas con múltiples sucursales (transferencias, entregas entre sucursales, liquidaciones consolidadas) definir explícitamente sucursal origen/destino y validar ambas dentro del mismo tenant; no forzar una sola `branch_id` si destruye la semántica del evento.
5. Los campos tenant, actor, autor, sucursal de origen y claves de idempotencia no se aceptan como autoridad desde el cliente.
6. Índices y restricciones únicas deben incluir `business_id` cuando la unicidad sea por comercio. No usar unicidad global accidental para SKU, código de caja, cliente o clave operativa.
7. Tablas de eventos confirmados deben restringir UPDATE/DELETE además de RLS: permisos SQL, triggers defensivos o procedimientos controlados según diseño.

## 7. Pruebas asignadas al inventario

Cada tabla deberá tener pruebas positivas y negativas bajo el rol real de runtime. Como mínimo:

- SELECT/INSERT/UPDATE/DELETE para los perfiles G, T, B, H y X.
- Intento de cambiar `business_id`, `branch_id`, `user_id`, `membership_id`, `actor_id` o propietario del archivo.
- Acceso directo a hijos, ítems, históricos, vistas, exportaciones y objetos storage usando UUID ajeno.
- Usuario de sucursal A intentando consultar/escribir en sucursal B del mismo tenant.
- Usuario de tenant A intentando consultar/escribir tenant B.
- Contexto ausente, inválido, expirado o revocado; reutilización de conexión del pool.
- Reintentos e idempotencia de workers, sincronización, notificaciones e importaciones entre tenants.
- Operaciones concurrentes sobre saldos, pagos, reservas, lotes Club y sesiones de caja.
- Intentos de borrar o alterar ledgers, movimientos confirmados y auditoría.
- Restauración tenant-level sin modificar filas/archivos de otros comercios.

## 8. Pendientes para declarar cerrado el inventario físico

La matriz maestra contiene ahora las entidades de gobierno de identidad y el primer grupo de entidades físicas de catálogo, precios y costos. El perfil de seguridad distingue unidades globales de unidades por comercio y precios generales de excepciones por sucursal. Este inventario debe considerarse actualizado como perfil inicial; todavía no define un esquema SQL final. Antes de DDL ejecutable se deben cerrar:
- columnas completas, tipos, nulabilidad, defaults y PK/FK/UNIQUE/índices de cada entidad;
- ámbito definitivo de entidades mixtas T/B, G/T y T/B/H;
- tratamiento de entidades con sucursal origen y destino;
- partición de cabeceras, líneas y eventos, y herencia de tenant/sucursal;
- nombres físicos definitivos y compatibilidad entre modelo de datos, matriz maestra y migraciones;
- predicados concretos por tabla y pruebas automatizadas asociadas;
- roles SQL reales, funciones autorizadas, proveedor de identidad, backend/pool y storage.

**Criterio de cierre:** ninguna entidad pasa a DDL sin ámbito inequívoco, columnas de pertenencia, FK tenant-safe, perfil CRUD, rol de ejecución y pruebas positivas/negativas asignadas. La seguridad solo se considera implementada después de aplicar migraciones y ejecutar pruebas en PostgreSQL con el rol runtime real.

## 9. Documentos relacionados

- [Modelo de datos inicial](MODELO_DE_DATOS.md)
- [Matriz maestra de entidades PostgreSQL](MATRIZ_ENTIDADES_POSTGRESQL.md)
- [Matriz de políticas RLS](MATRIZ_POLITICAS_RLS.md)
- [Seguridad de autenticación, sesiones y aislamiento RLS](SEGURIDAD_AUTENTICACION_SESIONES_RLS.md)
- [Identidad, titularidad y recuperación](IDENTIDAD_TITULARIDAD_Y_RECUPERACION.md)
- [Matriz de roles y permisos](MATRIZ_ROLES_PERMISOS.md)
- [Diccionario físico de gobierno de identidad y sesiones](DICCIONARIO_FISICO_GOBIERNO_IDENTIDAD_SESIONES.md)
- [Roadmap](ROADMAP.md)


**Diccionario físico de compras y proveedores:** documentos de compra, recepciones, diferencias, devoluciones, obligaciones, pagos, créditos y costos de adquisición se detallan en [DICCIONARIO_FISICO_COMPRAS_PROVEEDORES_RECEPCIONES.md](DICCIONARIO_FISICO_COMPRAS_PROVEEDORES_RECEPCIONES.md).


**Diccionario físico de ventas, clientes, cobros y cuentas corrientes:** [DICCIONARIO_FISICO_VENTAS_CLIENTES_COBROS.md](DICCIONARIO_FISICO_VENTAS_CLIENTES_COBROS.md).


**Diccionario físico de cajas, fondos, arqueos y liquidaciones:** [DICCIONARIO_FISICO_CAJAS_FONDOS_ARQUEOS.md](DICCIONARIO_FISICO_CAJAS_FONDOS_ARQUEOS.md).


## Perfil complementario: suscripciones, facturación SaaS y continuidad

El perfil entidad por entidad se encuentra en la sección 4 de este inventario y se desarrolla en [DICCIONARIO_FISICO_SUSCRIPCIONES_FACTURACION_SAAS_CONTINUIDAD.md](DICCIONARIO_FISICO_SUSCRIPCIONES_FACTURACION_SAAS_CONTINUIDAD.md). Las entidades de suscripción, períodos, facturación, pagos, aplicaciones y eventos son G/H del plano de control de plataforma; avisos, grants y jobs son G/X. El comercio consulta una proyección mediante API y nunca modifica el estado contractual ni accede directamente a las tablas de control.

Los avisos SaaS se planifican en `subscription_notices` y se materializan como notificaciones tenant-scoped para miembros autorizados. `notifications` y `notification_deliveries` permanecen X/T y no duplican el ledger de avisos de plataforma. `audit_events` admite H/T y G/H con roles separados. La tolerancia offline de 72 horas no extiende la vigencia contractual. La suspensión/cancelación bloquea escrituras sin borrar datos ni colas; restaurar un tenant no reactiva suscripción ni permisos revocados.

Esta clasificación es documental; no implica RLS SQL, servicios ni procesos implementados.


## Revisión relacional de identidad y gobierno

Se incorpora [REVISION_FISICA_RELACIONAL_IDENTIDAD_TENANCY_GOBIERNO.md](REVISION_FISICA_RELACIONAL_IDENTIDAD_TENANCY_GOBIERNO.md) como contrato complementario del núcleo y de las entidades auxiliares de gobierno. Los perfiles de users/permissions (G), comercios/membresías/roles (T), sucursales/alcances (B), historiales (H) y sesiones/dispositivos/recuperación (G/X o T/X) deben respetar las FK compuestas allí indicadas. En particular, no se debe confundir identidad global con autorización tenant, ni exponer expedientes de recuperación a RLS comercial. La membresía estable por usuario/comercio y el reingreso auditado se aplican a las políticas y pruebas. La revisión no implementa políticas SQL.


## Revisión relacional de suscripciones SaaS y continuidad

Se incorpora [REVISION_FISICA_RELACIONAL_SUSCRIPCIONES_FACTURACION_CONTINUIDAD.md](REVISION_FISICA_RELACIONAL_SUSCRIPCIONES_FACTURACION_CONTINUIDAD.md) como contrato complementario para las entidades de suscripción y continuidad.

- `subscription_plans` es catálogo G; lectura publicable y escritura de plataforma.
- Suscripciones, períodos, facturas, pagos, aplicaciones, ajustes y eventos son G/H del plano de control. Aunque tengan `business_id` contractual, no reciben RLS tenant ni acceso directo del runtime comercial. El tenant consulta una proyección/API filtrada y autorizada.
- Avisos, grants y jobs de retención/backup son G/X; solo servicios/Workers de plataforma. No se exponen por consultas tenant.
- `notifications` y `notification_deliveries` materializadas son X/T y mantienen RLS tenant; su vínculo al aviso de plataforma se resuelve por correlación/FK tenant-safe sin exponer las tablas de control.
- Las claves compuestas deben demostrar que suscripción, período, factura, pago y aplicación pertenecen al mismo comercio/contrato. Aplicaciones concurrentes no pueden superar pago disponible ni saldo exigible.
- El estado contractual autoritativo se mantiene en el plano de control. La restauración de un tenant debe reconciliarlo y nunca reactivar suscripción, permisos, dispositivos ni grants revocados.
- La evidencia offline no puede depender solo del reloj local, firma del grant o secuencia. Si no se demuestra que la operación precede a la suspensión efectiva, queda en revisión.
- Jobs de retención/restauración deben ser idempotentes y usar claim/lease; no se debe duplicar el motor general de jobs.

No se implementan políticas RLS SQL, workers, pasarelas, grants ni procesos de backup/restauración.

## 15. Cierre de perfiles RLS para auditoría, alertas y notificaciones

La revisión [`REVISION_FISICA_RELACIONAL_AUDITORIA_SEGURIDAD_ALERTAS_NOTIFICACIONES.md`](`REVISION_FISICA_RELACIONAL_AUDITORIA_SEGURIDAD_ALERTAS_NOTIFICACIONES.md`) concreta los perfiles:

- `audit_events` H/T: lectura por permiso de auditoría y alcance tenant/sucursal; inserción por servicio confiable; UPDATE/DELETE prohibidos. Eventos G/H: servicios y roles de plataforma específicos, sin tenant ficticio ni política tenant genérica.
- `security_alerts`: lectura según permiso y alcance; revisión/atención mediante permisos distintos y servicio transaccional; historial append-only.
- Políticas/versiones/etapas/asignaciones: administración separada, versionado inmutable y tenant exacto.
- Grupos/membresías: administración específica; solo listas de distribución, nunca permisos ni alcance.
- Ejecuciones/destinatarios: worker con contexto confiable; consulta según relación/permiso; no admitir tenant/actor/destinatario arbitrario desde payload.
- Notificaciones/entregas: tenant y destinatario validados; preferencias propias; consulta de entregas según relación con notificación/alerta; proveedores sin acceso a tablas.

RLS filtra tenant; la API debe validar sucursal, permiso y elegibilidad individual. Los workers recuperan el contexto desde registros confiables. Las políticas SQL y pruebas con rol runtime siguen pendientes. Esta revisión no agrega entidades; el inventario global vigente es de 202.

## 16. Cierre de perfiles RLS para archivos, informes y exportaciones

La revisión [REVISION_FISICA_RELACIONAL_ARCHIVOS_INFORMES_EXPORTACIONES.md](REVISION_FISICA_RELACIONAL_ARCHIVOS_INFORMES_EXPORTACIONES.md) concreta los perfiles sin agregar entidades:

- `stored_files`: SELECT de metadatos solo por tenant y relación/propósito autorizado; el acceso al binario se resuelve por servicio que valida propietario, permiso, sucursal y vigencia. INSERT/UPDATE por API/worker confiable; DELETE físico solo por retención aislada y después de verificar referencias.
- `report_runs`: SELECT por tenant y actor solicitante o permiso administrativo específico; INSERT por API tras validar informe, actor, filtros y alcance; UPDATE solo para transiciones controladas por servicio; DELETE ordinario denegado.
- `report_exports`: SELECT/descarga por tenant, vínculo a ejecución y permiso vigente de exportación/columnas sensibles; generación y transiciones por worker autorizado; archivo privado.
- `account_statement_exports`: SELECT por tenant, cliente, alcance de sucursales y permiso sensible de cuenta corriente; snapshot inmutable; no permite apuntar a un artefacto de otra ejecución.
- Workers reclaman trabajos con lease y recuperan tenant/actor/scope desde filas confiables. No usan payload como autoridad ni rol BYPASSRLS.
- RLS no sustituye la autorización de sucursal, informe, columna, impresión o descarga en API.

La URL/object key no es autorización. La revocación vuelve a bloquear nuevos accesos; una URL firmada ya emitida conserva validez hasta expirar si el proveedor no ofrece revocación inmediata. Los predicados SQL y pruebas con rol runtime siguen pendientes.


## 9. Cierre de RLS para catálogo, pedidos, reservas, entregas y producción

La revisión [REVISION_FISICA_RELACIONAL_PEDIDOS_RESERVAS_CATALOGO_ENTREGAS_PRODUCCION.md](REVISION_FISICA_RELACIONAL_PEDIDOS_RESERVAS_CATALOGO_ENTREGAS_PRODUCCION.md) precisa los siguientes perfiles y límites:

- `catalog_settings`, `catalog_products` y `catalog_product_media`: datos tenant-scoped. La publicación pública se sirve mediante una proyección/API de superficie mínima; no habilitar SELECT anónimo directo sobre tablas internas ni sobre `stored_files`. El acceso a medios valida el propietario y el tenant.
- `web_orders` y `web_order_items`: siempre pertenecen a un tenant. Un pedido sin sucursal asignada sigue siendo T, no B global ni una fila visible para todas las sucursales. Solo la bandeja autorizada del comercio y el servicio de asignación pueden consultarlo hasta que se determine sucursal.
- `web_order_events` y `order_partial_proposals`: históricos append-only; actores humanos tenant-safe y actores de servicio tipados. El cliente externo puede responder a propuestas por flujo público acotado, sin adquirir membresía ni acceso al panel.
- `stock_reservations` y sus detalles: B, lectura y mutación limitadas al tenant/sucursal, pedido/renglón y permiso. No se acepta origen polimórfico sin FK tipadas. Los eventos son H/B append-only.
- `order_deliveries`, `order_delivery_items` y `delivery_sales`: B/H; ambas sucursales, entrega y venta deben pertenecer al mismo tenant y coincidir en la sucursal de cumplimiento. Una entrega solo puede convertirse una vez.
- `order_shipping_charges` y `order_shipping_allocations`: T/B/H según el alcance de la fila; las asignaciones y documentos confirmados son históricos y requieren permisos financieros/logísticos diferenciados.
- `recipes`, `recipe_items`, `combos` y `combo_items`: T; administración de catálogo/producción. Versiones aplicadas a órdenes/ventas se conservan inmutables.
- `production_orders`, `production_consumptions` y `production_outputs`: B/H; solo usuarios con permiso de producción y alcance de la sucursal pueden operar. Consumos, salidas, movimientos de inventario y costos se confirman atómicamente.
- Workers de expiración de reservas y tareas programadas usan claim/lease, tenant recuperado de trabajo confiable y contexto RLS por transacción; nunca rol BYPASSRLS global.
- Las ventas Android offline no pueden crear ni consumir reservas de pedidos. Al sincronizar, el servidor valida disponibilidad neta de reservas activas bajo bloqueo de saldo.

Los predicados SQL, la proyección pública y las pruebas con rol anónimo/runtime siguen pendientes; este inventario es especificación, no RLS implementado.


## 12. Perfiles RLS y límites de acceso — pedidos, catálogo, reservas y producción

El detalle de columnas y contratos está en [DICCIONARIO_FISICO_PEDIDOS_RESERVAS_CATALOGO_ENTREGAS_PRODUCCION.md](DICCIONARIO_FISICO_PEDIDOS_RESERVAS_CATALOGO_ENTREGAS_PRODUCCION.md). Aplicar estos perfiles a las 22 entidades existentes, sin crear tablas adicionales:

| Entidades | Ámbito | Perfil y controles especiales |
|---|---|---|
| catalog_settings, catalog_products | T | RLS por tenant; administración por permiso de catálogo; nunca SELECT anónimo directo |
| catalog_product_media | T/X | Tenant y permiso de catálogo; autorización del objeto también en stored_files; sin acceso directo a bucket/key |
| web_orders, web_order_items | T/B | Pedido público se ingresa por endpoint limitado; lectura interna por sucursal/permisos; contacto/domicilio con permiso sensible |
| web_order_events | H/B | Append-only; actor humano tenant-safe o actor de servicio tipado; lectura con permiso de pedidos/auditoría |
| order_partial_proposals | H/B | Lectura por pedido/sucursal; creación y respuesta por flujos autorizados; respuesta cliente no crea membresía |
| stock_reservations, stock_reservation_items | B | Sucursal autorizada; creación/renovación/liberación por permisos específicos y servicio transaccional |
| stock_reservation_events | H/B | Append-only; worker/servicio o usuario autorizado; no UPDATE/DELETE |
| order_deliveries, order_delivery_items | B/H | Sucursal de cumplimiento; preparar, despachar y confirmar son permisos separados; confirmada inmutable |
| delivery_sales | H/B | Solo inserción por servicio de conversión; lectura por permisos de ventas y pedidos; no UPDATE/DELETE |
| order_shipping_charges, order_shipping_allocations | T/B/H | Administrar tarifa/cargo separado de consultar; asignaciones append-only y servicio de dominio |
| recipes, recipe_items | T | Lectura de recetas según permiso; edición solo borrador; versión publicada inmutable |
| production_orders | B/H | Sucursal autorizada; crear/editar borrador y confirmar/revertir requieren permisos separados |
| production_consumptions, production_outputs | H/B | Append-only; solo servicio de producción; movimientos y costos vinculados en misma transacción |
| combos, combo_items | T | Administración de versiones y publicación; snapshots de ventas inmutables |

Reglas adicionales:
- El rol público no recibe contexto tenant ni permiso SQL para consultar tablas comerciales. El servicio público proyecta solo publicaciones permitidas y aplica rate limiting/anti-enumeración.
- Un pedido recibido por el canal público se registra con actor/origen de servicio; no se inventa una membresía.
- RLS tenant/sucursal no sustituye los permisos atómicos ni las validaciones cruzadas de sucursal en pedido, reserva, entrega, venta y producción.
- Workers de expiración y tareas programadas usan claim/lease, tenant/sucursal resueltos desde el trabajo y transacciones acotadas; no usan BYPASSRLS.
- Históricos confirmados deniegan UPDATE/DELETE en runtime. Correcciones mediante compensación.


## 13. Perfil de acceso — protocolo de sincronización

El detalle de columnas y constraints se encuentra en [DICCIONARIO_FISICO_SINCRONIZACION_OFFLINE_COLAS.md](DICCIONARIO_FISICO_SINCRONIZACION_OFFLINE_COLAS.md).

- `business_device_registrations`: X/T; el usuario consulta sus dispositivos habilitados y puede solicitar revocación propia según política. Alta, asociación tenant, cambio de alcance y revocación se ejecutan por API autorizada y quedan auditados.
- `device_sync_cursors`: X/T; lectura/escritura solo por servicio de sincronización y dispositivo registrado. El cliente no puede fijar cursor server-side, tenant, stream no permitido ni ACK mayor a lo entregado.
- `sync_operations`: X/T; INSERT por endpoint autenticado; payload inmutable; lectura del resultado limitada al mismo tenant/dispositivo y actor/permiso. Workers solo transicionan estados permitidos con lease.
- `sync_conflicts`: X/T; lectura por usuarios con permiso de revisión y alcance de sucursal; resolución solo por permiso específico, actor tenant-safe y decisión auditada. El conflicto original no se elimina.
- El cliente nunca elige `business_id`, `membership_id`, actor, branch autorizada ni estado SaaS. La API los deriva de identidad y registro de dispositivo.
- RLS tenant no sustituye el alcance de sucursal ni la autorización de cada comando. No hay BYPASSRLS para workers.


### Reglas RLS y permisos para reversión de devoluciones

La reversión se ejecuta sobre las mismas entidades existentes `sale_returns`, `sale_return_items`, `customer_credit_ledger`, `inventory_movements`, `product_cost_events` y `loyalty_point_ledger`; no se agrega tabla. RLS conserva el aislamiento por comercio y alcance de sucursal de origen/ejecución. La operación requiere permiso atómico específico de reversión, distinto del permiso de crear/confirmar devolución, y aprobación adicional cuando lo exija el umbral/segregación de funciones. Los asientos históricos permanecen append-only; no se concede UPDATE/DELETE para simular una reversión. Los detalles de elegibilidad, atomicidad y validaciones están en `CONTRATO_FISICO_REVERSO_DEVOLUCIONES_VENTAS.md`. Los predicados SQL, grants y pruebas de rol continúan pendientes.


### Reversión de canjes del Club
La reversión de canjes reutiliza `loyalty_redemptions`, `loyalty_redemption_events`, `loyalty_point_ledger` y `loyalty_lot_consumptions`; no agrega entidad. RLS conserva aislamiento por comercio y alcance de sucursal del canje y de la recepción física de la recompensa. Se exige permiso atómico específico de reversión, motivo, actor y referencia al canje/consumo original. Solo funciones/transacciones de dominio pueden insertar eventos y asientos compensatorios. Los originales permanecen append-only y UPDATE/DELETE ordinarios están denegados. La restauración de puntos solo incrementa disponibilidad en el mismo lote original si sigue vigente; los puntos vencidos no se reactivan ni se sustituyen. La reversión física exige recepción y validación del artículo; los beneficios digitales emitidos/activados/consumidos no son reversibles por el flujo ordinario. Predicados SQL, grants y pruebas de rol continúan pendientes.


### Cierre físico del ledger y lotes del Club
Las escrituras del Club mantienen append-only y RLS por comercio/sucursal. `loyalty_point_ledger` incorpora desglose obligatorio entre puntos aplicados a deuda, asignados a lotes nuevos, recuperados de lotes, deuda creada y restaurados a lotes existentes; CHECK por tipo y función transaccional validan la conciliación. `loyalty_lot_consumptions` conserva registros tipados `redemption_consumption`, `return_recovery`, `redemption_restoration` y `redemption_nonrestorable`; esta última clase no tiene asiento positivo de ledger ni modifica disponibilidad. Las filas compensatorias referencian el consumo original y el mismo lote. La deuda se deriva de `points_debt_created - points_applied_to_debt`; no existe saldo editable. Se exige permiso específico para reversión de canje/ajuste y escritura solo por transacciones de dominio. Las restricciones agregadas, predicados SQL y pruebas de rol siguen pendientes de ejecución.


## Club de Beneficios — perfil físico y permisos de escritura (cierre documental 18-12-2026)

El inventario contiene 202 entidades; el Club conserva exactamente once. Columnas, tipos, claves candidatas, índices y FK compuestas se especifican en `DICCIONARIO_FISICO_CLUB_BENEFICIOS.md` §20. Perfiles por entidad:

- `loyalty_programs`: T; SELECT con permiso de configuración/consulta Club; INSERT/UPDATE solo administración autorizada; DELETE físico denegado.
- `loyalty_program_events`: H/T; SELECT con permiso de auditoría/configuración; INSERT solo por transición de programa validada; UPDATE/DELETE denegados.
- `loyalty_memberships`: T; SELECT/alta/activación/suspensión/reactivación/baja lógica con permisos atómicos; no DELETE físico. Suspensión/inactividad conserva puntos e historial.
- `loyalty_membership_events`: H/T; SELECT según permiso Club/auditoría; INSERT por transición validada; UPDATE/DELETE denegados.
- `loyalty_point_ledger`: H/T; SELECT por permiso y alcance; INSERT solo por transacción de dominio; UPDATE/DELETE denegados.
- `loyalty_point_lots`: H/T; SELECT por permiso y alcance; INSERT junto con crédito que asigna puntos; UPDATE/DELETE denegados.
- `loyalty_lot_consumptions`: H/T; SELECT por permiso y alcance; INSERT junto con canje, devolución o reversión autorizada; UPDATE/DELETE denegados.
- `loyalty_redemptions`: B/H; SELECT por sucursal y permiso; creación/confirmación/cancelación solo por servicio de dominio. Hechos confirmados append-only.
- `loyalty_redemption_events`: H/B; SELECT por alcance; INSERT por transición autorizada; UPDATE/DELETE denegados.
- `loyalty_rewards`: T; SELECT para operación Club; INSERT/UPDATE con permiso de catálogo/recompensas; DELETE físico denegado, usar inactivación.
- `loyalty_point_expiration_runs`: X/T; solo worker autorizado puede reclamar/actualizar lease, cursor y estado técnico; lectura técnica/auditoría acotada; nunca acceso runtime comercial directo para contabilizar puntos.

Los permisos de sucursal no se heredan por compartir saldo. El acceso consolidado exige permiso explícito de consulta consolidada Club. Las operaciones de puntos son online y server-side; Android offline no crea canjes ni asientos Club.


## 9. Aplicación de metadatos del catálogo global de permisos

La clasificación por código se encuentra en [MATRIZ_TECNICA_CLASIFICACION_PERMISOS.md](MATRIZ_TECNICA_CLASIFICACION_PERMISOS.md). La tabla global `permissions` conserva catálogo y metadatos; `role_permissions` solo puede asociar permisos comerciales activos y delegables conforme al servicio de gobierno. El rol reservado `titular_operativo` se compone exclusivamente por mecanismo de sistema; nunca se permite que una API tenant inserte permisos no delegables. Los códigos `platform.*` no pueden aparecer en roles/membresías tenant. Los predicados RLS deben combinar permiso, tenant, sucursal, sujeto propio cuando aplique y recurso contextual. Estos son requisitos documentales; no hay constraints SQL ni políticas ejecutables desplegadas.


### 9.1 Restricción estructural del catálogo tenant

La tabla global `permissions` conserva un único catálogo, pero distingue `catalog_scope='tenant'` y `catalog_scope='platform'`. La proyección `role_permissions` solo admite `permission_catalog_scope='tenant'` y referencia `permissions(id,catalog_scope)` mediante FK compuesta; así, la separación no depende únicamente de filtros de aplicación. El servicio debe validar además `is_active`, delegabilidad, autoridad del actor y ámbito. El rol reservado `titular_operativo` se protege con `system_role_key` y orígenes de asignación/concesión controlados, según [la conciliación física](CONCILIACION_FISICA_CATALOGO_PERMISOS.md). Estas restricciones aún son documentales, no políticas SQL desplegadas.


### 9.2 Políticas de segregación transaccional

La especificación [REGISTRO_VERSIONADO_POLITICAS_SEGREGACION.md](REGISTRO_VERSIONADO_POLITICAS_SEGREGACION.md) propone catálogo global de clases de control y raíz/versiones/reglas tenant para la política efectiva. Se trata de una familia distinta de `security_alert_policy_versions`. Las entidades propuestas aún no se incorporan al inventario físico aprobado: antes deben cerrarse los umbrales, aprobaciones por dominio y reglas para comercios unipersonales. La futura RLS será tenant-safe y las versiones publicadas serán inmutables. No hay tablas ni políticas SQL creadas.


## 18. Cotejo de metadatos de aprobación y RLS

La extensión de metadatos de aprobación no cambia la clasificación T/B/H/X ni concede acceso por sí misma. Los campos de política, regla, hash, aprobador, vencimiento y consumo permanecen protegidos por el mismo tenant/sucursal y permisos que el expediente de dominio. Las FK compuestas deben impedir referencias cruzadas entre comercios; las filas históricas y ledgers conservan su política append-only. La matriz de entidades que requieren estas extensiones y los índices/FK propuestos está en [COTEJO_FISICO_CAMPOS_APROBACION_POR_DOMINIO.md](COTEJO_FISICO_CAMPOS_APROBACION_POR_DOMINIO.md).


### RLS de cancelaciones y reversiones de documentos financieros

El inventario incorpora ocho entidades nuevas para cobros, cumplimiento y reversos: `sale_payment_components`, `sale_fulfillment_events`, `sale_reversals`, `sale_reversal_items`, `sale_reversal_refund_components`, `receivable_adjustments`, `supplier_payment_reversals` y `supplier_payment_reversal_components`. Todas quedan bajo RLS habilitado/forzado, FK tenant-safe y alcance de sucursal; lectura consolidada exige permiso explícito. Las escrituras se realizan exclusivamente mediante servicios de dominio; las filas confirmadas son append-only y UPDATE/DELETE runtime están denegados. La reversión de venta requiere evidencia autoritativa de no entrega/retirada; la reversión de pago conserva sucursal pagadora y proveedor, y no acredita fondos hasta el movimiento real. Aprobación, consumo y efectos se ejecutan atómicamente. Predicados SQL, grants y pruebas PostgreSQL siguen pendientes.


### RLS y perfiles de detalles fuente de reversión

`sale_reversal_items` y `sale_reversal_refund_components` son B/H, con `business_id` y `branch_id` obligatorios, FK compuestas a la cabecera y a las fuentes originales tipadas; el cobro posterior puede provenir de otra sucursal y conserva `original_payment_branch_id` separado de la sucursal de ejecución. Lectura exige permiso de consulta de reversos y alcance de sucursal; INSERT solo por servicio de dominio con autorización vigente. Confirmados append-only, sin UPDATE/DELETE runtime. Los ledgers de inventario, costo, caja y fondos mantienen sus propias políticas; solo las funciones transaccionales pueden insertar los efectos y cada ledger referencia el detalle como fuente tipada. El total de entidades queda en 202. SQL RLS/grants y pruebas de rol continúan pendientes.


### RLS de cobros iniciales de venta

`sale_payment_components` es B/H, con `business_id`, `branch_id` y FK compuesta a `sales` de la misma sucursal. Lectura requiere permiso de ventas/cobros y alcance de sucursal; INSERT solo por servicio de dominio al confirmar venta, con medio habilitado y sesión/cuenta compatible. Confirmado append-only; UPDATE/DELETE runtime denegados. Caja/fondos referencian el componente como fuente y mantienen su propio RLS; no se admite doble efecto en ambos ledgers. El total global de entidades asciende a 202.


### RLS de evidencia de cumplimiento de ventas

`sale_fulfillment_events` es H/B, tenant/sucursal-scoped, con FK compuestas a venta y renglón del mismo documento, actor y testigo de membresías del mismo comercio, y evidencia privada mediante `stored_files`. Lectura exige permiso de ventas y alcance de sucursal; INSERT solo por servicio de dominio con evidencia verificada. Eventos confirmados append-only; UPDATE/DELETE runtime denegados. La evidencia documental no concede por sí sola autorización de cancelación: `sales.cancel` y `sales.cancel.approve` se evalúan por separado. Archivos solo se leen por servicio autorizado; no exponer rutas públicas.


## 6. Perfil de acceso del plano de control SaaS

Para las entidades `subscription_*` clasificadas G/H o G/X, aplicar el contrato de [CIERRE_SEGURIDAD_PLANO_CONTROL_SAAS_PRE_DDL.md](CIERRE_SEGURIDAD_PLANO_CONTROL_SAAS_PRE_DDL.md):

- G/H conserva propiedad y control de plataforma aunque la fila contenga `business_id`; no se trata como T/H.
- G/X contiene procesos y grants técnicos de plataforma; no se consulta directamente desde el runtime comercial.
- El runtime comercial no recibe privilegios SQL directos sobre estas entidades. La consulta del comercio ocurre mediante API/proyección filtrada por tenant derivado de autenticación y permisos.
- Los servicios de suscripción, facturación, webhooks, conciliación, soporte JIT, auditoría y restauración son perfiles funcionales separados. Sus nombres PostgreSQL, credenciales y GRANT efectivos quedan pendientes de diseño.
- RLS no sustituye GRANT/REVOKE, ownership, separación de roles ni controles de funciones/vistas privilegiadas.
- No conceder BYPASSRLS, propiedad de tablas ni credenciales de migración al runtime comercial.
- Las pruebas deben usar los roles equivalentes a producción, no owner/superuser, e incluir intentos de acceso cruzado y restauración.

Esta sección es una clasificación documental, no crea roles ni políticas SQL.


## Reconciliación del inventario nominal — 20/12/2026

La auditoría `AUDITORIA_RECONCILIACION_INVENTARIO_RELACIONES_202_ENTIDADES_2026-12-20.md` confirma igualdad exacta de los 202 nombres de entidad entre la matriz maestra y este inventario. La cobertura por entidad de este documento es un perfil de acceso documental; no demuestra policies SQL, grants efectivos ni pruebas PostgreSQL.

La matriz de políticas RLS contiene actualmente 13 filas individualizadas; las restantes se encuentran bajo reglas de familia/transversales y requieren descomposición entidad × operación × principal antes del DDL. M06 continúa bloqueado.
