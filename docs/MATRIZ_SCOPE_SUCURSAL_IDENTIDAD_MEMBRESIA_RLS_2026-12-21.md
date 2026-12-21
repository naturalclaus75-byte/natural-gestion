# Matriz de scope de sucursal e identidad de membresía para RLS — 21/12/2026

**Estado:** análisis documental de las 202 entidades del diccionario PostgreSQL. Define una variante candidata para prototipo; no constituye diseño físico aprobado, DDL, implementación ni evidencia de pruebas.

## 1. Dictamen

La variante C1 anterior (un principal PostgreSQL por comercio+sucursal) es insuficiente para representar permisos diferentes de usuarios distintos dentro de la misma sucursal. Si varios usuarios comparten el mismo login, `session_user` no distingue sus membresías; por tanto, RLS no puede aplicar una autorización diferente para cada uno.

Se define **C1b como candidato de evaluación**: principal PostgreSQL fijo por combinación `(business_id, membership_id, branch_id)`. El principal no puede cambiar de comercio, membresía ni sucursal durante la sesión. La API autentica al usuario, valida membresía, rol, permiso y alcance, y selecciona el principal correspondiente; la base vuelve a verificar desde un mapeo protegido asociado a `session_user`.

C1b no se aprueba. Tiene costos importantes de cardinalidad, autenticación, pooling, revocación y operaciones offline. Debe compararse con B2 (contexto firmado) y con cualquier opción de proveedor que preserve identidad PostgreSQL individual.

## 2. Hallazgo de cobertura del diccionario

El diccionario contiene 202 entidades. La clasificación de alcance actual se distribuye así:

| Familia de alcance declarada | Cantidad |
|---|---:|
| Global (G) | 4 |
| Comercio raíz (T raíz) | 1 |
| Sucursal (B) | 19 |
| Comercio (T) | 34 |
| Historial comercio (T/H) | 4 |
| Comercio/integración (T/X) | 1 |
| Global/integración (G/X) | 5 |
| Global/histórico (G/H) | 1 |
| Histórico comercio (H/T) | 30 |
| Histórico sucursal (H/B) | 19 |
| Sucursal/histórico (B/H) | 42 |
| Transferencia con dos sucursales | 1 |
| Despacho de sucursal origen (H/B origen) | 2 |
| Recepción de sucursal destino (H/B destino) | 2 |
| Ámbito dinámico comercio/sucursal (T/B) | 8 |
| Ámbito financiero mixto (B/H o T/H) | 1 |
| Integración comercio (X/T) | 14 |
| Plataforma/global y variantes SaaS | 13 |
| Auditoría mixta tenant/plataforma | 1 |
| **Total** | **202** |

Las entidades G/X/G/H y las de plataforma no se deben exponer al runtime comercial por el solo hecho de pertenecer a un tenant. Se mantienen identidades técnicas de plataforma separadas. La lista nominal completa, agrupada por la clasificación del diccionario al momento de esta revisión, se incluye en el apéndice.

## 3. Identidad candidata C1b

### 3.1 Identidad inmutable por sesión

El principal autenticado se mapea de forma protegida a:

- `business_id`: un único comercio.
- `membership_id`: una única membresía activa.
- `branch_id`: una única sucursal operativa.
- Estado de principal/credencial, versión y fecha de revocación.
- Referencia a la identidad global de usuario, solo para trazabilidad.

La fuente de identidad dentro de las policies es `session_user` (o un mecanismo de autenticación PostgreSQL equivalente que el proveedor demuestre como no falsificable por el runtime). No se usa GUC libre, parámetro SQL, `current_user` modificable ni claim enviado por el cliente como autoridad.

El mapeo no puede ser modificable por el propio principal. Las políticas y funciones de comprobación deben fallar cerradas si el principal no existe, está revocado, la membresía no está activa, el tenant no coincide o la sucursal ya no está dentro del alcance.

### 3.2 Permisos efectivos

Además del mapeo, la DB debe poder comprobar el permiso concreto de la acción/tabla cuando se pretenda que RLS resista SQL arbitrario sin depender exclusivamente del filtro de API. El candidato debe resolver, por cada operación:

1. Membresía activa y perteneciente al tenant del principal.
2. Roles vigentes asignados a esa membresía.
3. Permiso canónico requerido para la operación/tabla/columna.
4. Sucursal fija del principal y vigencia de su alcance.
5. Estado contractual/operativo cuando la escritura esté condicionada por la suscripción.

La API sigue validando permisos antes de emitir/seleccionar la conexión. La comprobación DB es defensa en profundidad, no sustituto de autorización de dominio.

No basta con conceder a cada login la membresía a un rol amplio mediante `GRANT role`: si el login puede ejecutar `SET ROLE` hacia un rol más amplio, el aislamiento queda roto. Tampoco se debe permitir que el principal modifique `role_permissions`, membresías, alcances o el mapeo.

### 3.3 Funciones auxiliares

Si se necesitan funciones para resolver el mapeo/permiso desde policies, cualquier uso de `SECURITY DEFINER` requiere un gate independiente:
- propietario NOLOGIN y no utilizable por runtime;
- `search_path` fijo y seguro, con esquemas no confiables excluidos y `pg_temp` al final;
- EXECUTE revocado de PUBLIC y concedido solo donde corresponda;
- argumentos no confiables validados y tenant derivado de `session_user`;
- no devolver datos de otras membresías ni permitir SQL dinámico controlable;
- pruebas de SET ROLE, vistas, funciones, recursión RLS, errores y cambios de propietario;
- auditoría del código y grants efectivos en PostgreSQL real.

No se debe introducir una función privilegiada genérica que reciba `business_id`, `membership_id` o `branch_id` arbitrarios del caller y los acepte como autoridad.

## 4. Reglas de aplicación por familia de entidad

### 4.1 G — global/plataforma

- Catálogos globales de lectura mínima pueden tener grants de lectura al runtime cuando su contenido sea realmente público/compartido.
- Identidad global, sesiones y dispositivos globales no se abren completos al runtime tenant. Acceso por servicio de identidad y proyecciones mínimas.
- Suscripciones, pagos SaaS, backups, retención y expedientes de recuperación permanecen en el plano de control, con credenciales separadas.
- `audit_events` conserva separación entre eventos tenant y plataforma; no se resuelve con un único principal comercial.

### 4.2 T — comercio compartido

Una fila T puede ser común a todas las sucursales, pero no significa que todos los usuarios del tenant puedan verla o modificarla. RLS debe combinar:
- tenant exacto del principal;
- permiso de la membresía para la acción;
- restricciones adicionales por sensibilidad/columna;
- vínculo de propiedad y estado.

Ejemplos: `products`, `clients`, `suppliers`, `business_settings`, `roles`, `price_lists`, `loyalty_programs`.

Los catálogos compartidos no deben duplicarse por sucursal salvo que exista una excepción física explícita. La personalización local se representa en la entidad B correspondiente (por ejemplo `product_branch_settings` o `branch_product_prices`).

### 4.3 B — sucursal

Cada fila B exige coincidencia de `business_id` y `branch_id` con el principal C1b. El principal de branch A1 no puede consultar una fila B de A2 aunque conozca su UUID. INSERT/UPDATE `WITH CHECK` debe impedir asignar o mover la fila a otra sucursal. Las FK compuestas tenant+sucursal deben impedir referencias cruzadas.

Ejemplos: `inventory_balances`, `purchases`, `sales`, `cash_registers`, `payables`, `stock_counts`, `branch_settings`.

### 4.4 H — históricos y ledgers

El carácter histórico no elimina el scope. Cada evento hereda el ámbito de la fuente:
- H/T: solo cuando el hecho es realmente de comercio y no revela detalle operativo de una sucursal no autorizada.
- H/B: evento de una sucursal; requiere coincidencia de branch.
- eventos de operaciones cruzadas: scope explícito de origen/destino o registros separados por extremo.

No se debe dejar una fila en H/T solo porque el saldo se consolide a nivel comercio. Si el evento contiene `branch_id`, origen, caja, documento, usuario o dato sensible de una sucursal, el diccionario debe declarar qué sucursal puede verlo y cómo se evita que un principal de otra sucursal lo lea.

### 4.5 X — integraciones, sincronización e informes

La identidad de la fila no basta: cada proceso debe conservar solicitante, membresía, sucursal, dispositivo, propósito y correlación. Un worker no hereda automáticamente todos los permisos del usuario ni recibe un rol global. `report_runs` y `report_exports` congelan las sucursales incluidas y el actor solicitante; un usuario de branch solo descarga un artefacto cuyo scope siga autorizado. `sync_operations` y `sync_conflicts` heredan el scope del recurso y operación, no el que indique el payload offline.

## 5. Entidades mixtas y excepciones que requieren resolución física

| Entidad/familia | Riesgo si se trata como tenant-wide | Regla candidata |
|---|---|---|
| `receivable_adjustments` | Ajuste asociado a reversión/venta de una sucursal | Heredar branch de la obligación/venta; consolidación solo con permiso y scope completo |
| `payment_promise_receivables` | Una promesa puede asociar obligaciones de varias sucursales | Filtrar por obligación y scope; no exponer asociación a deuda ajena |
| `payable_applications` | Aplicación puede conectar pago y obligación de sucursales distintas | Conservar branch pagadora y branch de obligación; permitir lectura/escritura solo con ambos scopes o servicio coordinador |
| `supplier_credit_ledger` | Saldo consolidado puede ocultar origen del crédito | Mantener branch de origen y ledger append-only; proyección consolidada separada |
| `expense_allocations` | Distribución puede revelar costos de otras sucursales | Detalle por sucursal destino; lectura solo con scope de destino o consolidado explícito |
| `cash_session_events`, `cash_movements`, arqueos | Eventos financieros de caja específica | Heredar branch de caja/sesión; no usar tenant-only |
| `internal_cash_transfers` y eventos | Movimiento entre dos cajas/sucursales | Registros por origen/destino; cada principal ve su extremo; coordinación de ambos |
| `fund_accounts`, `fund_movements`, `fund_transfers` | Una cuenta puede ser business-scope o branch-scope | Discriminador de scope inmutable; branch_id obligatorio solo en cuentas B; validar ambos extremos en transferencias |
| `settlements`, `settlement_items`, `settlement_adjustments` | Una cuenta de operador puede ser común o local | Heredar scope de cuenta y componente; separar proyección consolidada |
| `web_orders`, `web_order_items`, eventos/propuestas | Pedido web puede estar sin asignar o reasignado a sucursal | Mientras no tenga sucursal, acceso por servicio de intake acotado; al asignar, fijar scope y auditar; no usar rol tenant global |
| `stock_transfers` y sus hijos | Cabecera conecta origen y destino; despacho y recepción pertenecen a extremos distintos | Cabecera con metadatos mínimos; despacho solo origen; recepción solo destino; discrepancias por scope de extremo |
| `receivable_applications` | Pago/cobro puede aplicarse a deuda originada en otra sucursal | Requiere permiso y alcance de ambos extremos; operación coordinada, no bypass de RLS |
| `customer_credit_ledger` y Club ledger | Saldo se consolida, pero el movimiento tiene sucursal de origen | Filtrar movimientos por branch; endpoint consolidado agrega solo sucursales autorizadas |
| `loyalty_point_ledger`, `loyalty_redemptions` | Puntos compartidos pueden tener movimientos/canjes de distintas sucursales | Socio/programa T; movimiento con branch de origen; canje B; consolidación por scope |
| `report_runs`, `report_exports` | Un export puede incluir varias sucursales y columnas sensibles | Congelar actor, permisos, sucursales, corte y columnas; descarga revalida autorización |
| `audit_events` | Evento de tenant puede describir una operación branch-specific | Guardar business y branch cuando corresponda; plataforma en esquema/identidad separada |
| `security_alerts` y derivados | Alertas pueden referir recursos de una sucursal | Scope heredado del recurso; alertas tenant-wide solo si no incluyen datos B |
| `stored_files`, medios y adjuntos | Objeto puede estar vinculado a documento branch-specific | Metadatos con scope heredado; servicio de descarga valida vínculo y permiso, no solo object key |

La tabla es una lista de revisión de casos críticos, no reemplaza el apéndice exhaustivo ni la conciliación de cada fila de la matriz RLS.

## 6. Operaciones entre sucursales: prohibición de principal global ordinario

No se concede al runtime comercial un login que pueda leer todas las sucursales para resolver operaciones cruzadas.

### 6.1 Transferencia de stock y caja

- Solicitud/cabecera: metadata mínima con tenant, origen, destino, estado e identificador; acceso solo a campos necesarios para cada extremo.
- Despacho: principal de la membresía autorizada en sucursal origen.
- Recepción: principal de la membresía autorizada en sucursal destino.
- Diferencias: evento tipado con extremo responsable; una resolución que afecte ambos lados exige autorización de ambos extremos o flujo de aprobación específico.
- El coordinador de aplicación orquesta dos operaciones idempotentes, cada una bajo el principal branch correspondiente. No mantiene una conexión con lectura general.
- Transferencia física de caja/fondos sigue el mismo patrón, con comprobación de cuentas y moneda.

### 6.2 Aplicaciones de cobros, créditos y obligaciones

Una aplicación cruzada debe verificar:
- mismo tenant y tercero (cliente/proveedor);
- saldo disponible y obligación pendiente bajo lock;
- sucursal de origen del crédito/pago;
- sucursal de destino de la obligación;
- permisos del ejecutor en el extremo requerido;
- idempotencia y asiento compensatorio.

Si la aplicación necesita tocar ambos extremos, se ejecuta mediante orquestación de operaciones acotadas con credenciales por sucursal. No se resuelve concediendo al login de cada usuario acceso a todos los ledgers del tenant.

### 6.3 Informes consolidados

El servicio de informes valida el permiso consolidado y el conjunto exacto de sucursales autorizadas. Puede ejecutar lecturas por sucursal y agregar resultados; el artefacto registra el snapshot de alcance, corte temporal, actor, columnas y versión del informe. La descarga vuelve a comprobar que el actor mantiene acceso al artefacto. No se concede un rol de lectura global al pool normal.

## 7. Riesgos y costo de C1b

1. **Cardinalidad:** un principal por membresía+sucursal puede crecer como usuarios activos × sucursales autorizadas. Se deben medir límites de roles, autenticación, rotación y conexiones.
2. **Pooling:** el pooler debe preservar el `session_user` autenticado. Un pool con usuario backend común destruye el aislamiento. La compatibilidad con transaction pooling, prepared statements y cancelación debe probarse.
3. **Usuarios multi-sucursal:** la API elige una sucursal por operación, pero no puede reutilizar el principal de otra sucursal ni dar membresía a roles de otras sucursales.
4. **Revocación:** cambios de membresía, roles, permisos o alcance deben invalidarse sin depender de una caché de autorización indefinida. Revocar credenciales no basta si existen conexiones abiertas; el prototipo debe medir y cerrar sesiones según SLA.
5. **Offline:** las operaciones se revalidan al sincronizar con el estado vigente y la identidad/alcance que tenían al crearse; el principal actual no debe convertir una operación de otra sucursal en autorizada.
6. **Workers:** cada worker usa identidad separada y tareas acotadas. Ningún worker de conveniencia debe estar disponible a la API normal con SQL arbitrario.
7. **Migraciones y soporte:** identidades administrativas, restauración y soporte JIT permanecen fuera del runtime comercial y se auditan por separado.

## 8. Matriz de pruebas adicional C1b

| ID | Prueba | Resultado obligatorio |
|---|---|---|
| C-X1 | Principal M1/A1 consulta fila T sin permiso | Denegado por permiso DB o por grants/columnas; no basta con tenant |
| C-X2 | M1/A1 consulta fila T con permiso | Permitido dentro de tenant |
| C-X3 | M1/A1 consulta fila B de A2 | Denegado, incluso con UUID conocido |
| C-X4 | M1/A1 intenta consultar fila B de tenant B | Denegado |
| C-X5 | M1/A1 intenta suplantar M2 o A2 con GUC/SET ROLE | Denegado |
| C-X6 | M1/A1 intenta modificar mapeo, membresía, roles o permisos | Denegado |
| C-X7 | Se revoca permiso/rol/alcance mientras la sesión sigue abierta | Próxima sentencia/operación denegada según SLA definido; sin caché obsoleta |
| C-X8 | Dos usuarios M1 y M2 de misma sucursal con permisos distintos | La visibilidad/acciones DB difieren correctamente |
| C-X9 | Un usuario autorizado en A1 y A2 alterna operaciones | Cada operación usa principal fijo correcto; sin contaminación |
| C-X10 | Pool alterna tenant, membresía y sucursal bajo carga | Cero contaminación entre principals |
| C-X11 | Función SECURITY DEFINER intenta leer contexto ajeno o cambia search_path | Sin escalamiento ni acceso cruzado |
| C-X12 | Transferencia A1→A2 | A1 solo despacha; A2 solo recibe; coordinación idempotente |
| C-X13 | Aplicación financiera entre sucursales | Requiere scope/permiso de ambos extremos |
| C-X14 | Informe consolidado | Solo sucursales autorizadas; snapshot verificable |
| C-X15 | Worker de plataforma/operación intenta ser usado por runtime comercial | Denegado |
| C-X16 | Suscripción suspendida con conexión preexistente | No se permiten nuevas escrituras comerciales |
| C-X17 | Operación offline creada bajo branch A1 se sincroniza tras revocación/cambio de alcance | Revalidación según política; nunca se transforma en branch A2 |
| C-X18 | Consulta de filas H/T con atributo branch de origen | No revela hechos de sucursales no autorizadas |

## 9. Gates antes de fixture ejecutable

1. Confirmar proveedor PostgreSQL, versión, pooler y mecanismo de autenticación.
2. Confirmar si el proveedor permite logins individuales por membresía+sucursal y preserva `session_user`.
3. Definir si la base debe imponer permisos de lectura/acción por membresía además del scope tenant/branch. Este documento recomienda que sí para cumplir el threat model reforzado.
4. Resolver el catálogo de permisos DB: granularidad tabla/acción/columna y correspondencia exacta con códigos canónicos.
5. Clasificar físicamente cada entidad H/T y X/T que tenga referencia branch o fuente branch; corregir scope ambiguo antes de DDL.
6. Diseñar vistas/funciones de operaciones cruzadas y probar que no se convierten en bypass genérico.
7. Implementar fixture en una base descartable y ejecutar C-X1…C-X18.
8. Comparar costo/operación C1b contra B2 y emitir ADR con revisión de seguridad.
9. No ejecutar M06 ni crear políticas productivas hasta aprobar los gates.

## 10. Conclusión

C1 por tenant+sucursal no es suficiente para distinguir usuarios ni permisos de una misma sucursal. C1b (principal por tenant+membresía+sucursal) es un candidato más completo, pero su costo y compatibilidad operativa no están demostrados. Las entidades T siguen siendo compartidas dentro del comercio, aunque su acceso debe estar limitado por permisos de membresía. Los datos B e históricos branch-origin deben quedar estrictamente limitados a la sucursal. Las operaciones cruzadas deben usar orquestación acotada, no un login global del runtime.

No se ejecutó PostgreSQL, no se creó DDL, no se implementaron roles/policies ni se realizaron pruebas. M06 sigue bloqueado.

## 11. Apéndice — inventario nominal de las 202 entidades por alcance declarado

Este apéndice reproduce el agrupamiento del diccionario `MATRIZ_ENTIDADES_POSTGRESQL.md` revisado en esta fecha. No implica que la clasificación sea correcta en todos los casos: las entidades mixtas deben pasar los gates de la sección 9.

### G (4)
- `users`
- `permissions`
- `unit_definitions`
- `currency_definitions`

### T raíz (1)
- `businesses`

### B (19)
- `branches`
- `membership_branches`
- `business_invitation_branches`
- `branch_settings`
- `product_branch_settings`
- `branch_product_prices`
- `product_branch_cost_state`
- `inventory_balances`
- `stock_counts`
- `stock_count_items`
- `stock_reservations`
- `stock_reservation_items`
- `stock_transfer_items`
- `stock_transfer_charges`
- `purchases`
- `purchase_items`
- `payables`
- `cash_registers`
- `branch_payment_methods`

### T (34)
- `business_memberships`
- `roles`
- `role_permissions`
- `membership_branch_scopes`
- `business_invitation_roles`
- `business_settings`
- `categories`
- `units_of_measure`
- `unit_conversions`
- `products`
- `product_presentations`
- `price_lists`
- `product_prices`
- `costing_policies`
- `suppliers`
- `clients`
- `business_credit_policies`
- `client_credit_settings`
- `payment_promises`
- `payment_methods`
- `loyalty_programs`
- `loyalty_memberships`
- `loyalty_rewards`
- `catalog_settings`
- `catalog_products`
- `catalog_product_media`
- `recipes`
- `recipe_items`
- `combos`
- `combo_items`
- `stored_files`
- `notification_preferences`
- `notification_groups`
- `security_alert_policies`

### T/H (4)
- `membership_roles`
- `business_ownership_periods`
- `ownership_transfer_requests`
- `notification_group_memberships`

### T/X (1)
- `business_invitations`

### G/X (5)
- `business_recovery_cases`
- `business_recovery_case_evidence`
- `business_recovery_case_notifications`
- `auth_sessions`
- `registered_devices`

### G/H (1)
- `business_recovery_case_events`

### H/T (30)
- `role_permission_events`
- `membership_scope_events`
- `price_list_versions`
- `price_history`
- `costing_policy_history`
- `receivable_adjustments`
- `credit_policy_events`
- `payment_promise_receivables`
- `payment_promise_events`
- `account_statement_exports`
- `payable_applications`
- `supplier_credit_ledger`
- `expense_allocations`
- `cash_session_events`
- `internal_cash_transfer_events`
- `settlement_adjustments`
- `loyalty_program_events`
- `loyalty_membership_events`
- `loyalty_point_lots`
- `loyalty_point_ledger`
- `loyalty_lot_consumptions`
- `web_order_events`
- `order_partial_proposals`
- `security_alert_events`
- `security_alert_policy_versions`
- `security_alert_escalation_stages`
- `security_alert_recipient_assignments`
- `security_alert_escalation_runs`
- `security_alert_escalation_recipients`
- `security_alert_prevention_events`

### H/B (19)
- `branch_price_history`
- `product_cost_events`
- `negative_stock_cost_layers`
- `negative_stock_cost_regularizations`
- `negative_stock_cost_regularization_items`
- `inventory_movements`
- `stock_reservation_events`
- `stock_transfer_discrepancies`
- `stock_transfer_discrepancy_events`
- `stock_transfer_charge_allocations`
- `purchase_receipt_discrepancies`
- `purchase_receipt_discrepancy_events`
- `purchase_item_closures`
- `sale_fulfillment_events`
- `customer_credit_ledger`
- `acquisition_cost_allocations`
- `loyalty_redemption_events`
- `delivery_sales`
- `order_shipping_allocations`

### B/H (42)
- `inventory_adjustments`
- `inventory_adjustment_items`
- `purchase_receipts`
- `purchase_receipt_items`
- `purchase_returns`
- `purchase_return_items`
- `sales`
- `sale_items`
- `sale_payment_components`
- `sale_returns`
- `sale_reversals`
- `sale_reversal_items`
- `sale_reversal_refund_components`
- `sale_return_items`
- `sale_item_tax_snapshots`
- `sale_discount_allocations`
- `sale_return_receipts`
- `credit_authorizations`
- `receivables`
- `receivable_payments`
- `payment_components`
- `receivable_applications`
- `supplier_payments`
- `supplier_payment_components`
- `supplier_payment_reversals`
- `supplier_payment_reversal_components`
- `expense_payments`
- `cash_sessions`
- `cash_session_closures`
- `cash_movements`
- `cash_counts`
- `cash_count_items`
- `cash_count_adjustments`
- `internal_cash_transfers`
- `cash_fund_transfers`
- `expense_payment_components`
- `loyalty_redemptions`
- `order_deliveries`
- `order_delivery_items`
- `production_orders`
- `production_consumptions`
- `production_outputs`

### B, doble sucursal (1)
- `stock_transfers`

### H/B origen (2)
- `stock_transfer_dispatches`
- `stock_transfer_dispatch_items`

### H/B destino (2)
- `stock_transfer_receipts`
- `stock_transfer_receipt_items`

### T/B (8)
- `expenses`
- `fund_accounts`
- `fund_transfers`
- `settlements`
- `settlement_items`
- `web_orders`
- `web_order_items`
- `order_shipping_charges`

### B/H o T/H (1)
- `fund_movements`

### X/T (14)
- `loyalty_point_expiration_runs`
- `import_runs`
- `import_rows`
- `report_runs`
- `report_exports`
- `notifications`
- `notification_deliveries`
- `business_device_registrations`
- `device_sync_cursors`
- `sync_operations`
- `sync_conflicts`
- `security_alerts`
- `security_alert_configuration_incidents`
- `security_alert_preventions`

### G plataforma (1)
- `subscription_plans`

### G/H plataforma (asociada a tenant) (1)
- `subscriptions`

### G/H plataforma (6)
- `subscription_periods`
- `subscription_invoices`
- `subscription_payments`
- `subscription_payment_applications`
- `subscription_events`
- `subscription_retention_events`

### G/X plataforma (3)
- `subscription_notices`
- `subscription_access_grants`
- `subscription_retention_jobs`

### G/H plataforma (opcional) (1)
- `subscription_adjustments`

### G/X (opcional) (1)
- `subscription_backup_jobs`

### H/T + G/H plataforma (1)
- `audit_events`

## 12. Crosswalk obligatorio con la matriz RLS

La comparación automatizada de las primeras columnas del diccionario de entidades y de la matriz RLS encontró 202 entidades en cada archivo, pero **26 diferencias de clasificación de ámbito**. Algunas son etiquetas equivalentes o extensiones de plataforma; otras cambian el significado de sucursal y deben resolverse antes del DDL.

| Entidad | Diccionario | Matriz RLS | Tratamiento requerido |
|---|---|---|---|
| `membership_roles` | T/H | T | Confirmar si la revocación/historia se modela como evento separado o fila histórica |
| `units_of_measure` | T | G/T | Decidir si catálogo es tenant o global con override tenant; alinear diccionario y RLS |
| `stock_count_items` | B | B/H | Confirmar si es detalle mutable B y si al conciliar genera historial separado |
| `stock_transfers` | B, doble sucursal | B | RLS debe expresar explícitamente los dos extremos y evitar acceso general a ambas sucursales |
| `stock_transfer_dispatches` | H/B origen | H/B | La RLS debe precisar branch de origen |
| `stock_transfer_dispatch_items` | H/B origen | H/B | La RLS debe precisar branch de origen |
| `stock_transfer_receipts` | H/B destino | H/B | La RLS debe precisar branch de destino |
| `stock_transfer_receipt_items` | H/B destino | H/B | La RLS debe precisar branch de destino |
| `fund_movements` | B/H o T/H | T/H o B/H | Etiqueta invertida; confirmar discriminador y herencia desde fund_account |
| `subscription_plans` | G plataforma | G | Marcar explícitamente ownership plataforma en ambos documentos |
| `subscriptions` | G/H plataforma (asociada a tenant) | G/H | Documentar separación plano control/proyección tenant |
| `subscription_periods` | G/H plataforma | G/H | Etiqueta plataforma explícita en diccionario o RLS |
| `subscription_invoices` | G/H plataforma | G/H | Etiqueta plataforma explícita en diccionario o RLS |
| `subscription_payments` | G/H plataforma | G/H | Etiqueta plataforma explícita en diccionario o RLS |
| `subscription_payment_applications` | G/H plataforma | G/H | Etiqueta plataforma explícita en diccionario o RLS |
| `subscription_events` | G/H plataforma | G/H | Etiqueta plataforma explícita en diccionario o RLS |
| `subscription_notices` | G/X plataforma | G/X | Etiqueta plataforma explícita en ambos documentos |
| `subscription_access_grants` | G/X plataforma | G/X | Etiqueta plataforma explícita en ambos documentos |
| `subscription_retention_jobs` | G/X plataforma | G/X | Etiqueta plataforma explícita en ambos documentos |
| `subscription_retention_events` | G/H plataforma | G/H | Etiqueta plataforma explícita en ambos documentos |
| `subscription_adjustments` | G/H plataforma (opcional) | G/H | Alinear opcionalidad y ownership |
| `subscription_backup_jobs` | G/X (opcional) | G/X | Alinear opcionalidad y ownership plataforma |
| `stored_files` | T | X/T | Definir si el metadato/objeto es T o X/T; el archivo hereda scope del recurso vinculado |
| `business_device_registrations` | X/T | T/X | Normalizar orden de clasificación sin cambiar semántica |
| `security_alert_recipient_assignments` | H/T | T | Determinar si es asignación vigente T con historial separado o entidad histórica |
| `security_alert_escalation_runs` | H/T | X/T | Determinar si es ejecución operativa X/T con historial inmutable o H/T |

**No corregir estas diferencias por sustitución mecánica.** Las 26 deben resolverse con el diccionario físico y los casos de uso. Los cuatro casos de transferencia (origen/destino) y `stock_transfers` son gates de aislamiento de sucursal; los casos mixtos de archivos, alertas y fondos necesitan herencia explícita del scope del recurso/cuenta.



## 13. Resultado de conciliación del crosswalk — 21/12/2026

Se revisaron semánticamente las 26 diferencias detectadas entre diccionario y RLS. Se actualizaron ambos documentos para que las 202 filas tengan exactamente la misma etiqueta de ámbito. **Resultado de comparación posterior: 202/202 coincidencias; 0 diferencias restantes.**

Decisiones aplicadas:
- `membership_roles` pasa a T/H: conserva historial de asignaciones/revocaciones.
- `units_of_measure` queda T; `unit_definitions` sigue siendo el catálogo global canónico.
- `stock_count_items` queda B/H: datos de conteo branch-scoped, con detalle protegido tras conciliación.
- `stock_transfers` se etiqueta B, doble sucursal; despachos H/B origen y recepciones H/B destino.
- `fund_movements` se normaliza como B/H o T/H y hereda scope de `fund_accounts`.
- Las entidades SaaS se etiquetan explícitamente como G/X o G/H de plataforma, con sus variantes opcionales.
- `stored_files` se clasifica X/T; el objeto/metadata sigue heredando el scope del recurso vinculado y no se descarga directamente desde SQL.
- `business_device_registrations` se normaliza X/T.
- `security_alert_recipient_assignments` queda T como configuración vigente; las ejecuciones conservan snapshots.
- `security_alert_escalation_runs` queda X/T como ejecución operativa del worker.

La coincidencia de etiquetas elimina la inconsistencia documental, pero **no certifica** que cada entidad tenga ya claves/columnas físicas correctas ni que sus policies estén implementadas. Los casos mixtos de sección 5 siguen requiriendo gates de diseño físico y pruebas C1b.


## 14. Autorización de permisos por membresía

El detalle de evaluación de roles, permisos, acciones SQL, columnas sensibles, funciones auxiliares, revocación y pruebas P-A…P-L se encuentra en `ESPECIFICACION_AUTORIZACION_DB_C1B_MEMBRESIA_SUCURSAL_PRE_DDL_2026-12-21.md`. El principal C1b debe representar una membresía concreta; un principal compartido por sucursal no puede imponer permisos diferentes de usuarios distintos.

