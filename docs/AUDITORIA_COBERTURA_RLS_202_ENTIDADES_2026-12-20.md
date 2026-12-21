# Auditoría de cobertura RLS por entidad y operación — NaturalGestion

**Fecha:** 20/12/2026  
**Rama:** main  
**Estado:** auditoría documental de cobertura; no es política SQL, migración ni prueba PostgreSQL.

## 1. Dictamen

La matriz maestra contiene 202 entidades únicas. Al cotejar exactamente los nombres de entidad con las filas individualizadas de `MATRIZ_POLITICAS_RLS.md`, se identificaron **33 entidades con fila nombrada** y **0 entidades cubiertas solo por reglas generales/de familia**.

Las 0 entidades restantes se enumeran abajo para que la brecha sea rastreable y no quede oculta dentro de rótulos como “ventas”, “notificaciones”, “inventario” o “plataforma”. La clasificación general de ámbito y CRUD es útil como marco, pero no reemplaza el predicado y la autorización de cada tabla.

## 2. Las 202 entidades individualizadas en la matriz RLS

- `businesses`
- `branches`
- `users`
- `business_memberships`
- `permissions`
- `units_of_measure`
- `inventory_balances`
- `subscription_plans`
- `audit_events`
- `security_alerts`
- `security_alert_events`
- `security_alert_policies`
- `security_alert_configuration_incidents`
- `roles`
- `role_permissions`
- `membership_roles`
- `membership_branch_scopes`
- `membership_branches`
- `business_ownership_periods`
- `business_invitations`
- `business_invitation_roles`
- `business_invitation_branches`
- `ownership_transfer_requests`
- `business_recovery_cases`
- `business_recovery_case_evidence`
- `business_recovery_case_events`
- `business_recovery_case_notifications`
- `auth_sessions`
- `registered_devices`
- `role_permission_events`
- `membership_scope_events`
- `business_settings`
- `branch_settings`

Las 52 filas individualizadas no prueban que existan policies SQL ni que cada predicado/grant haya sido ejecutado.

- `unit_definitions`
- `unit_conversions`
- `categories`
- `products`
- `product_branch_settings`
- `product_presentations`
- `price_lists`
- `price_list_versions`
- `product_prices`
- `branch_product_prices`
- `price_history`
- `branch_price_history`
- `costing_policies`
- `costing_policy_history`
- `product_branch_cost_state`
- `product_cost_events`
- `negative_stock_cost_layers`
- `negative_stock_cost_regularizations`
- `negative_stock_cost_regularization_items`

Las 52 filas individualizadas no prueban que existan policies SQL ni que cada predicado/grant haya sido ejecutado.

- `inventory_movements`
- `inventory_adjustments`
- `inventory_adjustment_items`
- `stock_counts`
- `stock_count_items`
- `stock_reservations`
- `stock_reservation_items`
- `stock_reservation_events`
- `stock_transfers`
- `stock_transfer_items`
- `stock_transfer_dispatches`
- `stock_transfer_dispatch_items`
- `stock_transfer_receipts`
- `stock_transfer_receipt_items`
- `stock_transfer_discrepancies`
- `stock_transfer_discrepancy_events`
- `stock_transfer_charges`
- `stock_transfer_charge_allocations`

Las 70 filas individualizadas no prueban que existan policies SQL ni que cada predicado/grant haya sido ejecutado.

- `cash_registers`
- `cash_sessions`
- `cash_session_events`
- `cash_session_closures`
- `cash_movements`
- `cash_counts`
- `cash_count_items`
- `cash_count_adjustments`
- `internal_cash_transfers`
- `internal_cash_transfer_events`
- `payment_methods`
- `branch_payment_methods`
- `fund_accounts`
- `fund_movements`
- `fund_transfers`
- `cash_fund_transfers`
- `settlements`
- `settlement_items`
- `settlement_adjustments`
- `expense_payment_components`

Las 90 filas individualizadas no prueban que existan policies SQL ni que cada predicado/grant haya sido ejecutado.

- `loyalty_programs`
- `loyalty_program_events`
- `loyalty_memberships`
- `loyalty_membership_events`
- `loyalty_point_lots`
- `loyalty_point_ledger`
- `loyalty_lot_consumptions`
- `loyalty_rewards`
- `loyalty_redemptions`
- `loyalty_redemption_events`
- `loyalty_point_expiration_runs`

Las 101 filas individualizadas no prueban que existan policies SQL ni que cada predicado/grant haya sido ejecutado.

- `catalog_settings`
- `catalog_products`
- `catalog_product_media`
- `web_orders`
- `web_order_items`
- `web_order_events`
- `order_partial_proposals`
- `order_deliveries`
- `order_delivery_items`
- `delivery_sales`
- `order_shipping_charges`
- `order_shipping_allocations`
- `recipes`
- `recipe_items`
- `production_orders`
- `production_consumptions`
- `production_outputs`
- `combos`
- `combo_items`

Las 120 filas individualizadas no prueban que existan policies SQL ni que cada predicado/grant haya sido ejecutado.

- `suppliers`
- `purchases`
- `purchase_items`
- `purchase_receipts`
- `purchase_receipt_items`
- `purchase_receipt_discrepancies`
- `purchase_receipt_discrepancy_events`
- `purchase_item_closures`
- `purchase_returns`
- `purchase_return_items`
- `clients`
- `sales`
- `sale_items`
- `sale_payment_components`
- `sale_fulfillment_events`
- `sale_returns`
- `sale_reversals`
- `sale_reversal_items`
- `sale_reversal_refund_components`
- `sale_return_items`
- `sale_item_tax_snapshots`
- `sale_discount_allocations`
- `sale_return_receipts`

Las 143 filas individualizadas no prueban que existan policies SQL ni que cada predicado/grant haya sido ejecutado.

- `business_credit_policies`
- `client_credit_settings`
- `credit_policy_events`
- `credit_authorizations`
- `payment_promises`
- `payment_promise_receivables`
- `payment_promise_events`
- `account_statement_exports`
- `receivables`
- `receivable_payments`
- `payment_components`
- `receivable_applications`
- `customer_credit_ledger`
- `payables`
- `supplier_payments`
- `supplier_payment_components`
- `supplier_payment_reversals`
- `supplier_payment_reversal_components`
- `payable_applications`
- `supplier_credit_ledger`
- `expenses`
- `expense_payments`
- `expense_allocations`
- `acquisition_cost_allocations`

Las 167 filas individualizadas no prueban que existan policies SQL ni que cada predicado/grant haya sido ejecutado.

- `receivable_adjustments`
- `subscriptions`
- `subscription_periods`
- `subscription_invoices`
- `subscription_payments`
- `subscription_payment_applications`
- `subscription_events`
- `subscription_notices`
- `subscription_access_grants`
- `subscription_retention_jobs`
- `subscription_retention_events`
- `subscription_adjustments`
- `subscription_backup_jobs`
- `import_runs`
- `import_rows`
- `stored_files`
- `report_runs`
- `report_exports`
- `notifications`
- `notification_preferences`
- `notification_groups`
- `notification_group_memberships`
- `notification_deliveries`
- `business_device_registrations`
- `device_sync_cursors`
- `sync_operations`
- `sync_conflicts`
- `security_alert_policy_versions`
- `security_alert_escalation_stages`
- `security_alert_recipient_assignments`
- `security_alert_escalation_runs`
- `security_alert_escalation_recipients`
- `security_alert_preventions`
- `security_alert_prevention_events`
- `currency_definitions`

Las 202 filas individualizadas no prueban que existan policies SQL ni que cada predicado/grant haya sido ejecutado.

## 3. Las 0 entidades bajo reglas generales/de familia

### Identidad, tenant y autorización

### Catálogo, precios y costos

### Inventario, reservas y transferencias

### Compras, proveedores, ventas y cuentas corrientes

### Cajas, fondos y conciliación

### Club de beneficios

### Pedidos, catálogo y entregas

### Producción y combos

### SaaS, importaciones, archivos, informes y sincronización

### Moneda y catálogo global

## 4. Brecha por operación

Para cada una de las 0 entidades listadas en §3, la matriz actual no presenta una fila individual con el conjunto completo de los siguientes elementos. Se consideran pendientes hasta documentarlos y validarlos:

| Operación | Especificación necesaria por entidad |
|---|---|
| SELECT | Principales/roles permitidos; predicado `USING`; alcance T/B/H/X/G; columnas/datos sensibles; autorización adicional y alcance de sucursales. |
| INSERT | Principal/servicio autorizado; predicado `WITH CHECK`; tenant/branch/actor derivados del servidor; FK tenant-safe; transición/operación que origina la fila. |
| UPDATE | Predicado `USING` de fila previa y `WITH CHECK` de fila resultante; campos mutables; inmutabilidad de claves tenant/sucursal; estados permitidos; actor y auditoría. |
| DELETE | Denegación explícita o principal/proceso de purga; retención, legal hold, dependencias y evidencia; no inferir cascadas desde FK. |

La ausencia de una operación no debe quedar implícita. Para entidades append-only, declarar expresamente UPDATE/DELETE denegados al runtime. Para tablas G/H/G/X de plataforma, no aplicar políticas tenant genéricas ni inventar `business_id`.

## 5. Reglas de seguridad que se mantienen

1. RLS limita el tenant; la API valida identidad, membresía activa, permiso atómico, titularidad, sucursal y estado contractual.
2. El contexto de tenant/usuario/sucursal se establece por backend confiable y dentro de cada transacción. El cliente no recibe credenciales PostgreSQL ni puede fijar libremente el contexto.
3. Runtime no es superusuario, propietario de tablas protegidas ni tiene BYPASSRLS. Migraciones y servicios de plataforma usan identidades separadas.
4. Toda tabla tenant-scoped, incluidas auxiliares e históricas, debe tener RLS habilitado y forzado.
5. Las políticas INSERT y UPDATE requieren WITH CHECK; no basta USING.
6. Una FK válida no concede permiso. Un grupo de notificación no concede rol ni alcance.
7. Los historiales/ledgers confirmados se corrigen mediante compensación; no se editan ni eliminan por roles comerciales.
8. Las entidades G/H de control SaaS, recuperación, moneda y catálogos globales conservan su frontera de autoridad y no reciben tenant ficticio.
9. Las funciones privilegiadas requieren propietario controlado, search_path fijo, privilegio mínimo y pruebas de escape de contexto.

## 6. Pruebas mínimas de cierre

Para cada entidad y operación aplicable, el paquete de pruebas debe cubrir:
- mismo tenant con permiso permitido;
- mismo tenant sin permiso;
- otro tenant;
- sucursal autorizada y no autorizada;
- contexto nulo/malformado;
- intento de cambiar business_id/branch_id;
- principal de servicio correcto e incorrecto;
- INSERT/UPDATE que intenta enlazar una fila padre de otro tenant;
- DELETE de ledger/documento confirmado;
- acceso directo por runtime sin pasar por API;
- pool/rollback para demostrar limpieza de contexto;
- concurrencia y transiciones de estado cuando correspondan.

Los resultados deben ejecutarse con roles equivalentes a producción, sin propietario de tabla ni BYPASSRLS. No alcanza con tests unitarios que simulen el predicado.

## 7. Próximas acciones bloqueantes

1. Crear una matriz entidad × operación × principal para las 202 entidades, comenzando por los dominios de mayor sensibilidad: identidad/recuperación, ventas/cuentas corrientes, caja/fondos, archivos/informes, auditoría/alertas y plano SaaS.
2. Cerrar para cada fila `USING`, `WITH CHECK`, grants, funciones privilegiadas, scope de sucursal y política de borrado/retención.
3. Conciliar permisos atómicos de `MATRIZ_ROLES_PERMISOS.md` con roles técnicos de PostgreSQL y principales de workers/plataforma.
4. Definir identidad de servicio/plataforma y su relación física; no representar workers como usuarios humanos ficticios.
5. Verificar DDL/migraciones e introspección PostgreSQL cuando existan.
6. Ejecutar pruebas positivas/negativas de aislamiento, cambio de contexto, permisos, concurrencia y privilegios.

## 8. Límites y conclusión

- 202 entidades nominales cotejadas con la matriz maestra.
- 52 filas individualizadas en la matriz de políticas RLS.
- 0 entidades con reglas generales/de familia, enumeradas en §3.
- No se crearon políticas SQL, grants, tablas, funciones ni migraciones.
- No se ejecutó PostgreSQL ni se certificó aislamiento real.
- M06 permanece bloqueado.

**Conclusión:** la brecha RLS está ahora enumerada entidad por entidad, pero no cerrada. El siguiente trabajo debe completar predicados y grants por operación sin convertir las reglas de familia en una falsa certificación.


## Actualización de cobertura RLS — lote identidad — 20/12/2026

Se incorporaron veinte filas de autorización por operación para identidad, membresías, roles, alcances, invitaciones, titularidad, recuperación, sesiones y dispositivos. La cobertura pasa a **0 entidades individualizadas** y **169 bajo reglas generales/de familia**. La lista exhaustiva pendiente fue reducida en consecuencia.

Las nuevas filas especifican SELECT, INSERT, UPDATE y DELETE a nivel de intención, con límites diferenciados para G/X, T/B y H. No son predicados SQL ni grants desplegados. M06 continúa bloqueado.


## Actualización de cobertura RLS — lote catálogo/precios/costos — 20/12/2026

Se incorporaron diecinueve filas individuales para catálogo, unidades, precios y costeo. La matriz pasa a **0 entidades individualizadas** y **150 bajo reglas generales/de familia**. Se separa explícitamente el catálogo global `unit_definitions`, los datos tenant/sucursal y los ledgers/proyecciones de costo.


## Actualización de cobertura RLS — lote inventario/transferencias — 20/12/2026

Se incorporaron dieciocho filas individuales para movimientos, ajustes, conteos, reservas, transferencias, despachos, recepciones y diferencias. La cobertura pasa a **0 entidades individualizadas** y **132 bajo reglas generales/de familia**. Se documenta la exigencia de alcance de ambas sucursales y la separación entre hechos inmutables y eventos de resolución.


## Actualización de cobertura RLS — lote cajas/fondos/conciliación — 20/12/2026

Se agregaron veinte filas individuales para cajas, sesiones, arqueos, transferencias internas, cuentas/movimientos de fondos y conciliaciones. La cobertura pasa a **0 entidades individualizadas** y **112 bajo reglas generales/de familia**. Se explicita el requisito de autorización sobre ambos extremos de transferencias y el alcance de cuentas business/branch.


## Actualización de cobertura RLS — lote Club de Beneficios — 20/12/2026

Se agregaron once filas individuales para programa, socios, eventos, ledger, lotes, consumos, recompensas, canjes y expiraciones. La cobertura pasa a **0 entidades individualizadas** y **101 bajo reglas generales/de familia**. Se preservan las reglas de puntos no monetarios, saldo negativo compensado y canjes exclusivamente online en v1.


## Actualización de cobertura RLS — lote catálogo público/pedidos/producción — 20/12/2026

Se agregaron diecinueve filas individuales para catálogo público, pedidos web, propuestas parciales, entregas, cargos de envío, recetas, combos y producción. La cobertura pasa a **202 entidades individualizadas** y **82 bajo reglas generales/de familia**. Se conserva la separación entre proyección pública y datos tenant, y entre pedido/entrega/venta.


## Actualización de cobertura RLS — lote compras/ventas/devoluciones — 20/12/2026

Se agregaron veintitrés filas individuales para proveedores/clientes, compras, recepciones, ventas, cobros iniciales, cumplimiento, devoluciones y reversiones. La cobertura pasa a **202 entidades individualizadas** y **59 bajo reglas generales/de familia**. Se preserva la separación entre documentos, cobros, stock, costos y eventos de reversión.


## Actualización de cobertura RLS — lote crédito/cuentas corrientes/pagos/gastos — 20/12/2026

Se agregaron veinticuatro filas individuales para políticas y autorizaciones de crédito, promesas, obligaciones, cobros, pagos a proveedores, aplicaciones, ledgers y gastos. La cobertura pasa a **202 entidades individualizadas** y **35 bajo reglas generales/de familia**. Se mantiene la separación entre permisos de gestión, autorizaciones puntuales y hechos financieros append-only.


## Cierre de individualización RLS nominal — 20/12/2026

Se agregaron las treinta y cinco filas restantes de SaaS, importaciones, archivos, informes, notificaciones, sincronización, alertas y moneda global. La cobertura documental queda en **202/202 entidades con fila individual** y **0 entidades solo bajo reglas generales/de familia**.

Este cierre solo acredita que cada entidad tiene una fila con intención SELECT/INSERT/UPDATE/DELETE. No significa que los predicados `USING`/`WITH CHECK`, roles/grants o funciones privilegiadas estén definidos en SQL, desplegados o probados. M06 permanece bloqueado.
