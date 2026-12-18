# Matriz inicial de permisos para roles plantilla

**Estado:** propuesta normativa documental para aprobación e implementación posterior.  
**Fecha:** 18 de diciembre de 2026.  
**Ámbito:** roles comerciales de NaturalGestion v1. No crea entidades ni configura usuarios.  
**Fuente de códigos:** [CATALOGO_ATOMICO_PERMISOS.md](CATALOGO_ATOMICO_PERMISOS.md).

## 1. Objetivo y reglas de aplicación

Esta matriz fija un punto de partida concreto para cinco plantillas no propietarias: Administrador, Encargado, Vendedor/cajero, Operador de stock y Consulta. No reemplaza los permisos atómicos ni las reglas específicas de cada módulo.

Reglas obligatorias:

1. Las plantillas no se asignan automáticamente. El titular decide qué membresía recibe cada rol.
2. Cada comercio puede personalizar sus roles, pero solo dentro de la autoridad de delegación del actor.
3. La asignación de rol y el alcance de sucursales son controles independientes. Un rol no amplía el alcance de una membresía.
4. Los permisos efectivos son la unión de los roles vigentes de la membresía, restringida por sucursal, tenant, estado de membresía y demás reglas de negocio.
5. La matriz contiene únicamente permisos ordinarios de partida. Ningún permiso especial, de aprobación segregada, de seguridad, de restauración ni de plataforma se hereda por ocupar un cargo.
6. Cuando una función no aparece concedida, se considera no concedida. No se infieren permisos por semejanza del nombre ni por pertenecer a un rol de mayor jerarquía operativa.
7. Consultar no habilita modificar; modificar no habilita aprobar; y ninguna de esas acciones implica exportar, imprimir o descargar.
8. Los módulos opcionales (Club, catálogo público, pedidos web, reservas, entregas, recetas y producción) solo se habilitan cuando el comercio los utiliza y el titular asigna expresamente los permisos correspondientes.
9. El backend debe comprobar permisos, alcance, estado y reglas transaccionales en cada operación. Ocultar controles en la interfaz no constituye autorización.

## 2. Plantillas y alcance recomendado

| Plantilla | Alcance recomendado inicial | Objetivo |
|---|---|---|
| Administrador | Todas las sucursales o selección explícita | Gestionar la operación general del comercio sin autoridad implícita para seguridad, excepciones o restauraciones |
| Encargado | Una o varias sucursales asignadas | Coordinar la operación diaria de las sucursales bajo su responsabilidad |
| Vendedor/cajero | Sucursal/es de atención asignadas | Atender clientes, registrar ventas y cobros y operar caja dentro de límites ordinarios |
| Operador de stock | Sucursal/es de depósito/operación asignadas | Gestionar compras, recepciones, conteos, ajustes ordinarios y transferencias |
| Consulta | Sucursal/es expresamente autorizadas | Consultar información operativa no sensible sin modificarla |

El rol Propietario no forma parte de estas cinco plantillas. La titularidad se deriva de `business_ownership_periods`; el sistema vincula a la membresía titular el rol reservado `titular_operativo`. Este último no es editable ni asignable manualmente y no contiene permisos `platform.*`.

## 3. Permisos iniciales por plantilla

Los códigos se escriben exactamente como figuran en el catálogo canónico. Las listas son conjuntos iniciales, no permisos implícitos ni una obligación de asignarlos todos.

### 3.1 Administrador

**Incluye:**

- Comercio y sucursales: `business.read`, `business.manage`, `branches.read`.
- Catálogo: `catalog.read`, `catalog.products.create`, `catalog.products.update`, `catalog.products.activate`, `catalog.structure.manage`.
- Precios: `pricing.read`, `pricing.manage`.
- Clientes: `clients.read`, `clients.contact.read`, `clients.create`, `clients.update`, `clients.deactivate`.
- Proveedores: `suppliers.read`, `suppliers.create`, `suppliers.update`, `suppliers.deactivate`.
- Ventas: `sales.read`, `sales.create`, `sales.update_draft`, `sales.confirm`, `sales.returns.create`.
- Compras: `purchases.read`, `purchases.create`, `purchases.update_draft`, `purchases.confirm`, `purchases.receive`, `purchases.return`.
- Cuentas y cobros: `receivables.read`, `payments.read`, `payments.register`, `payments.apply`, `payables.read`, `supplier_payments.register`, `supplier_payments.apply`.
- Gastos: `expenses.read`, `expenses.manage`, `expenses.pay`, `expenses.allocate`.
- Inventario: `inventory.read`, `inventory.count`, `inventory.adjust`, `inventory.transfer.create`, `inventory.transfer.receive`.
- Caja: `cash.read`, `cash.open`, `cash.close`, `cash.manual_movement`, `cash.reconcile`.
- Fondos: `funds.read`, `funds.reconcile`.
- Club, si está habilitado: `club.read`, `club.membership.manage`, `club.program.manage`, `club.rewards.manage`.
- Archivos e importación: `files.read`, `files.upload`, `imports.prepare`, `imports.validate`, `imports.confirm`.
- Catálogo público, si está habilitado: `public_catalog.manage`, `public_catalog.publish`, `public_catalog.media.manage`.
- Pedidos web, si están habilitados: `web_orders.read`, `web_orders.accept`, `web_orders.reject`, `web_orders.update_draft`, `web_orders.cancel`, `web_orders.branch.assign`, `web_orders.partial_proposal.manage`.
- Reservas y entregas, si están habilitadas: `reservations.read`, `reservations.manage`, `deliveries.read`, `deliveries.prepare`, `deliveries.dispatch`, `deliveries.confirm`, `deliveries.incident.manage`, `deliveries.to_sale`.
- Envíos, si están habilitados: `shipping.read`, `shipping.manage`, `shipping.allocate`.
- Recetas/producción/combos, si están habilitados: `recipes.read`, `recipes.manage`, `recipes.publish`, `production.read`, `production.manage`, `production.confirm`, `combos.read`, `combos.manage`, `combos.publish`.
- Notificaciones: `notifications.read`, `notifications.preferences.manage`, `notifications.channels.manage`, `notifications.recipients.manage`.
- Sincronización: `sync.operations.read`, `sync.conflicts.read`.

**No incluye de forma predeterminada:** permisos `security.*`; `costs.read`, `costs.policy.manage` y `costs.sensitive.approve`; cancelación de ventas y confirmación de devoluciones; `payments.credit.manage` y reversiones; lectura/exportación consolidada; permisos de aprobación especial; transferencias de fondos; reapertura de caja; permisos Club de acreditación manual, ajuste o reversión; exportaciones, columnas sensibles, backups/restauración y permisos `platform.*`.

### 3.2 Encargado

**Incluye:**

- Lectura operativa: `business.read`, `branches.read`, `catalog.read`, `pricing.read`, `clients.read`, `clients.contact.read`, `suppliers.read`.
- Ventas: `sales.read`, `sales.create`, `sales.update_draft`, `sales.confirm`, `sales.returns.create`.
- Cobros ordinarios: `receivables.read`, `payments.read`, `payments.register`, `payments.apply`.
- Compras y recepción: `purchases.read`, `purchases.create`, `purchases.update_draft`, `purchases.confirm`, `purchases.receive`.
- Inventario: `inventory.read`, `inventory.count`, `inventory.adjust`, `inventory.transfer.create`, `inventory.transfer.receive`.
- Caja: `cash.read`, `cash.open`, `cash.close`, `cash.manual_movement`, `cash.reconcile`.
- Gastos: `expenses.read`, `expenses.manage`.
- Club, si está habilitado: `club.read`, `club.membership.manage`, `club.redeem`.
- Pedidos/reservas/entregas, si están habilitados: `web_orders.read`, `web_orders.accept`, `web_orders.reject`, `web_orders.update_draft`, `reservations.read`, `reservations.manage`, `deliveries.read`, `deliveries.prepare`, `deliveries.dispatch`, `deliveries.confirm`, `deliveries.incident.manage`.
- Sincronización: `sync.operations.read`, `sync.conflicts.read`.

**No incluye:** configuración general del comercio, administración de usuarios/roles, administración de precios o estructura del catálogo, costos, cancelación/anulación de ventas, confirmación de devoluciones, políticas de crédito, excepciones por límite/deuda vencida, administración de fondos, aprobaciones especiales, exportaciones ni seguridad.

### 3.3 Vendedor/cajero

**Incluye:**

- Lectura necesaria para atención: `catalog.read`, `pricing.read`, `clients.read`, `clients.contact.read`.
- Ventas: `sales.read`, `sales.create`, `sales.update_draft`, `sales.confirm`.
- Cuenta y cobros: `receivables.read`, `payments.read`, `payments.register`, `payments.apply`.
- Caja: `cash.read`, `cash.open`, `cash.close`, `cash.reconcile`.
- Club, si está habilitado: `club.read`, `club.redeem`.
- Pedidos y atención digital, si están habilitados: `web_orders.read`, `web_orders.accept`, `web_orders.reject`, `web_orders.update_draft`, `reservations.read`, `reservations.manage`, `deliveries.read`, `deliveries.prepare`, `deliveries.confirm`.
- Sincronización: `sync.operations.read`.

**No incluye:** alta/edición/baja de productos o clientes; consulta de costos; compras; ajustes/transferencias de inventario; cancelación de ventas; devoluciones; gestión de crédito/anticipos; promesas de pago; movimientos manuales de caja; arqueos compensatorios; acreditación o ajuste manual de puntos; reversión de canjes; exportación; seguridad ni administración.

### 3.4 Operador de stock

**Incluye:**

- Lectura de operación: `catalog.read`, `suppliers.read`, `inventory.read`.
- Compras y recepción: `purchases.read`, `purchases.create`, `purchases.update_draft`, `purchases.confirm`, `purchases.receive`.
- Inventario: `inventory.count`, `inventory.adjust`, `inventory.transfer.create`, `inventory.transfer.receive`.
- Si el comercio utiliza producción y asigna expresamente el módulo: `recipes.read`, `production.read`, `production.manage`, `production.confirm`, `combos.read`.
- Sincronización: `sync.operations.read`, `sync.conflicts.read`.

**No incluye:** costos y márgenes; cambios de precios/productos; administración de proveedores; ventas y cobros; pagos a proveedores; aprobación de ajustes de inventario; aprobación de movimientos de caja; devolución a proveedor; reversión de producción; publicación de recetas/combos; exportaciones ni seguridad.

### 3.5 Consulta

**Incluye únicamente lectura operativa no sensible:**

- `business.read`, `branches.read`, `catalog.read`, `pricing.read`, `clients.read`, `suppliers.read`, `sales.read`, `purchases.read`, `inventory.read`.
- Cuando el comercio lo habilite y el titular lo asigne expresamente: `web_orders.read`, `reservations.read`, `deliveries.read`, `recipes.read`, `production.read`, `combos.read`, `sync.operations.read`.

**No incluye de forma predeterminada:** datos de contacto/domicilio; costos/márgenes; cuentas corrientes, cobros, pagos, caja o fondos; historial Club; auditoría; alertas; archivos descargables; exportaciones, impresión ni descarga; cualquier creación, modificación, confirmación, aprobación o administración.

## 4. Permisos que quedan excluidos de todas las plantillas iniciales

No se incluyen automáticamente en ninguna de las cinco plantillas:

- Gobierno de identidad y delegación: todos los permisos `security.*`, incluidos `security.roles.manage`, `security.roles.assign`, `security.permissions.delegate` y `security.permissions.delegate_special`.
- Excepciones de crédito: `receivables.limit.override`, `receivables.overdue.override`.
- Costos: `costs.sensitive.approve`; el acceso a costos requiere asignación expresa de `costs.read`.
- Aprobaciones de inventario/caja: `inventory.adjust.approve`, `cash.manual_movement.approve`, `cash.adjust.approve`, `cash.reopen`.
- Finanzas consolidadas o movimientos de fondos: `receivables.read_consolidated`, `payables.read_consolidated`, `funds.accounts.manage`, `funds.transfer`.
- Pagos/créditos y reversos: `payments.credit.manage`, `payments.reverse`, `supplier_payments.reverse`, `purchases.cancel`, `sales.cancel`, `sales.returns.confirm`; las aprobaciones `sales.cancel.approve` y `supplier_payments.reverse.approve` tampoco se incluyen en plantillas.
- Club sensible: `club.read_consolidated`, `club.earn.manual`, `club.redeem.cancel`, `club.points.adjust`, `club.history.export`, `club.audit.read`.
- Exportaciones y columnas sensibles: `reports.export.*`, `reports.print.*`, `reports.read_consolidated.*`, `reports.sensitive.*`, `receivables.export`, `club.history.export`, `files.download`.
- Backups: `backups.restore.approve`, `backups.restore.execute`; solicitar o consultar backups también requiere asignación expresa.
- Seguridad crítica: `security.alerts.handle`, `security.incidents.resolve`, administración de políticas y destinatarios.
- Todo permiso `platform.*`, que pertenece exclusivamente al plano de plataforma y nunca a una membresía comercial.

La exclusión no impide que el titular delegue algunos permisos cuando el catálogo los marque como delegables y el procedimiento de gobierno lo permita. Los permisos no delegables, las restricciones de segregación y la aprobación por operación no pueden ser eludidos.

## 5. Notas de interpretación y controles adicionales

- `sales.returns.create` permite iniciar una devolución; no confirmar su efecto. La confirmación queda fuera de las plantillas iniciales.
- `sales.cancel`, `purchases.cancel`, `payments.reverse` y `supplier_payments.reverse` son acciones compensatorias y no se deducen de crear o confirmar documentos. `sales.cancel.approve` y `supplier_payments.reverse.approve` son permisos separados de aprobación previa; no conceden ejecución y solo pueden asignarse explícitamente por autoridad especial.
- `inventory.adjust` permite el ajuste ordinario dentro de umbrales; si se requiere aprobación por monto, cantidad, diferencia o riesgo, debe intervenir `inventory.adjust.approve` con segregación configurada.
- `cash.manual_movement` exige motivo y registro; superar umbral requiere `cash.manual_movement.approve`. El arqueo no modifica por sí solo el saldo.
- `club.redeem` es online-only y requiere membresía/programa/recompensa vigentes, saldo y sucursal autorizada. No incluye acreditación manual ni reversión.
- `deliveries.to_sale` requiere además los permisos de venta, crédito, caja, inventario y Club que correspondan a los efectos concretos.
- El permiso de consulta de pedidos no concede acceso a contacto/domicilio; se requiere `web_orders.contact.read` para esos datos. No se incorpora a las plantillas iniciales.
- Los informes se conceden por código exacto `reports.read.<report_code>`; no se usa comodín ni se concede un catálogo completo por pertenecer a una plantilla. Exportar e imprimir requieren permisos separados.
- Los permisos de lectura sensible omitidos en Consulta no se habilitan por acceder a una pantalla general ni por combinar roles sin una concesión explícita.
- La asignación de más de un rol produce unión de permisos; por eso el titular debe revisar el conjunto efectivo y el alcance resultante antes de confirmar cambios.
- Los procesos automáticos y workers usan identidades técnicas acotadas, nunca una plantilla humana.

## 6. Casos mínimos de aceptación

1. Una membresía con Vendedor/cajero no puede editar precios ni productos.
2. Una membresía con Operador de stock puede contar y ajustar inventario ordinario, pero no aprobar un ajuste sujeto a aprobación.
3. Una membresía con Encargado no puede autorizar ventas que excedan el límite ni ventas con deuda vencida.
4. Una membresía con Administrador no puede administrar roles, elevar permisos propios ni resolver alertas críticas por el solo hecho de ser Administrador.
5. Ninguna plantilla puede exportar o imprimir informes sin el permiso exacto correspondiente y lectura de columnas sensibles.
6. Consulta no puede leer costos, datos de contacto, cuenta corriente, fondos ni auditoría por defecto.
7. Un rol válido en sucursal A no permite leer ni operar en sucursal B si la membresía no tiene alcance sobre B.
8. Combinar Vendedor/cajero y Operador de stock suma sus permisos, pero no agrega aprobaciones especiales ni amplía sucursales.
9. Una membresía suspendida o revocada no obtiene permisos por conservar asignaciones históricas.
10. Un permiso revocado deja de habilitar nuevas operaciones después del commit; los comandos offline pendientes se revalidan al sincronizar.

## 7. Decisión y pendientes

Esta matriz propone los conjuntos iniciales de las cinco plantillas no propietarias. Antes de implementarlos se debe:

1. Revisar los códigos contra el catálogo canónico y completar el mapeo de cada código a `permissions`.
2. Definir por código `is_special`, `is_delegable`, ámbito (`tenant`, `branch` o `platform`) y requisito de segregación.
3. Validar que las capacidades de cada flujo opcional existan en el catálogo y que no haya referencias a códigos retirados.
4. Implementar la asignación explícita de plantillas, el servicio de delegación/evaluación efectiva y la auditoría transaccional.
5. Traducir los permisos a predicados RLS/grants y ejecutar pruebas con el rol runtime real.

**No se asigna automáticamente ningún rol ni permiso. No se agregan entidades. No hay DDL, backend, API ni autorización implementada.**
