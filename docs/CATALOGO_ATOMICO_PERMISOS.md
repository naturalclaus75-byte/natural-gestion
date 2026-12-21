# Catálogo atómico de permisos — NaturalGestion

**Fecha de cierre documental:** 18 de diciembre de 2026.  
**Estado:** catálogo normativo propuesto para implementación. No es seed SQL, DDL ni autorización ya desplegada.  
**Ámbito:** permisos de comercio, sucursal y acciones de plataforma segregadas.

## 1. Convención de nombres

- Código estable en minúsculas: `dominio.recurso.acción`; cuando la familia ya es inequívoca puede usarse `dominio.acción`.
- Cada código identifica una capacidad concreta. No existen comodines como `*.admin`, `full_access` ni permisos genéricos que mezclen lectura, escritura, aprobación y exportación.
- `read` no concede crear, modificar, aprobar, anular, imprimir, exportar ni descargar.
- `manage` se reserva a configuración del recurso expresamente descrito; no reemplaza permisos transaccionales.
- `approve`, `confirm`, `cancel`, `reverse`, `export`, `print` y `download` son acciones separadas cuando generan efectos o exposición distintos.
- Los permisos de plataforma usan el prefijo `platform.` y nunca se asignan a membresías comerciales.
- La sucursal se evalúa aparte del código: el permiso habilita la acción, pero la membresía debe tener alcance sobre la sucursal afectada. Los recursos de comercio sin sucursal requieren permiso de alcance comercio.
- Este catálogo es la fuente normativa de códigos. Las matrices de roles, RLS y diccionarios deben referenciar estos identificadores y no crear alias locales.

## 2. Gobierno de identidad, roles y seguridad

| Código | Capacidad |
|---|---|
| `business.read` | Consultar datos generales del comercio |
| `business.manage` | Modificar configuración general del comercio, sin incluir suscripción ni seguridad |
| `branches.read` | Consultar sucursales |
| `branches.manage` | Crear, modificar, activar o desactivar sucursales |
| `security.members.read` | Consultar membresías y su estado |
| `security.members.invite` | Emitir invitaciones |
| `security.members.manage` | Activar, suspender o revocar membresías, sin cambiar roles |
| `security.roles.read` | Consultar roles y sus permisos |
| `security.roles.manage` | Crear, editar, archivar roles personalizados |
| `security.roles.assign` | Asignar o revocar roles en membresías |
| `security.permissions.delegate` | Delegar permisos comerciales que el actor está autorizado a conceder |
| `security.permissions.delegate_special` | Delegar permisos especiales expresamente delegables |
| `security.scopes.read` | Consultar alcances de sucursal |
| `security.scopes.manage` | Cambiar el alcance de sucursales de una membresía |
| `security.sessions.read_own` | Consultar sesiones propias |
| `security.sessions.revoke_own` | Revocar sesiones propias |
| `security.sessions.revoke_others` | Revocar sesiones de otros miembros por seguridad |
| `security.devices.read` | Consultar dispositivos vinculados al comercio |
| `security.devices.manage` | Vincular, cambiar alcance o revocar dispositivos del comercio |
| `security.audit.read` | Consultar auditoría de seguridad y administración |
| `security.audit.export` | Exportar auditoría de seguridad |
| `security.alerts.read` | Consultar alertas |
| `security.alerts.review` | Revisar alertas sin resolverlas |
| `security.alerts.handle` | Atender alertas críticas |
| `security.alerts.preventive.read` | Consultar alertas preventivas |
| `security.policies.manage` | Administrar políticas, versiones y etapas de escalamiento |
| `security.recipients.manage` | Administrar destinatarios y grupos de notificación de seguridad |
| `security.incidents.read` | Consultar incidencias críticas de configuración |
| `security.incidents.resolve` | Resolver incidencias críticas de configuración |

La titularidad no es un permiso ni un rol asignable: el Propietario se deriva del período de titularidad vigente. Su autoridad de gobierno no sustituye los permisos operativos explícitos.

## 3. Catálogo y operaciones comerciales

| Código | Capacidad |
|---|---|
| `catalog.read` | Consultar productos, categorías y presentaciones |
| `catalog.products.create` | Crear productos |
| `catalog.products.update` | Modificar productos |
| `catalog.products.activate` | Activar o desactivar productos |
| `catalog.structure.manage` | Administrar categorías, unidades y presentaciones |
| `pricing.read` | Consultar precios |
| `pricing.manage` | Crear y modificar listas, versiones y precios |
| `costs.read` | Consultar costos y márgenes |
| `costs.policy.manage` | Administrar método y política de costos |
| `costs.sensitive.approve` | Autorizar cambios sensibles de costos cuando la regla lo exija |
| `clients.read` | Consultar fichas de clientes |
| `clients.contact.read` | Consultar datos de contacto y domicilio |
| `clients.create` | Crear clientes |
| `clients.update` | Modificar fichas de clientes |
| `clients.deactivate` | Desactivar clientes |
| `suppliers.read` | Consultar proveedores |
| `suppliers.create` | Crear proveedores |
| `suppliers.update` | Modificar proveedores |
| `suppliers.deactivate` | Desactivar proveedores |
| `sales.read` | Consultar ventas |
| `sales.create` | Crear borradores de venta |
| `sales.update_draft` | Modificar ventas no confirmadas |
| `sales.confirm` | Confirmar ventas |
| `sales.cancel` | Solicitar/ejecutar cancelación integral de venta mediante flujo compensatorio autorizado; no implica aprobarla |
| `sales.cancel.approve` | Aprobar una cancelación de venta cuando la política exige segundo actor; no permite ejecutarla |
| `sales.returns.create` | Registrar devoluciones |
| `sales.returns.confirm` | Confirmar devoluciones |
| `purchases.read` | Consultar compras |
| `purchases.create` | Crear compras |
| `purchases.update_draft` | Modificar compras no confirmadas |
| `purchases.confirm` | Confirmar compras |
| `purchases.receive` | Registrar recepción |
| `purchases.return` | Devolver mercadería al proveedor |
| `purchases.cancel` | Anular mediante reversión autorizada |
| `receivables.read` | Consultar cuenta corriente de clientes dentro del alcance |
| `receivables.read_consolidated` | Consultar deuda consolidada entre sucursales autorizadas |
| `receivables.policy.manage` | Administrar límites, plazos y períodos de gracia |
| `receivables.limit.override` | Autorizar una venta concreta que supera el límite |
| `receivables.overdue.override` | Autorizar una venta concreta con deuda vencida |
| `receivables.promises.read` | Consultar promesas de pago |
| `receivables.promises.create` | Registrar promesas de pago |
| `receivables.promises.update` | Modificar promesas de pago |
| `receivables.promises.cancel` | Cancelar promesas de pago |
| `receivables.export` | Exportar estados de cuenta autorizados |
| `payments.read` | Consultar cobros y aplicaciones |
| `payments.register` | Registrar cobros |
| `payments.apply` | Aplicar cobros a obligaciones |
| `payments.credit.manage` | Administrar anticipos y créditos de clientes |
| `payments.reverse` | Revertir cobros o aplicaciones mediante procedimiento compensatorio |
| `payables.read` | Consultar cuenta corriente de proveedores |
| `payables.read_consolidated` | Consultar deuda consolidada de proveedores |
| `supplier_payments.register` | Registrar pagos a proveedores |
| `supplier_payments.apply` | Aplicar pagos y créditos a obligaciones |
| `supplier_payments.reverse` | Solicitar/ejecutar reversión de pago/aplicaciones mediante compensación; no implica aprobarla |
| `supplier_payments.reverse.approve` | Aprobar una reversión de pago a proveedor cuando la política exige segundo actor; no permite ejecutarla |
| `expenses.read` | Consultar gastos |
| `expenses.manage` | Crear y modificar gastos no pagados |
| `expenses.pay` | Registrar pagos de gastos |
| `expenses.allocate` | Distribuir gastos entre sucursales |

## 4. Inventario, caja, fondos y Club

| Código | Capacidad |
|---|---|
| `inventory.read` | Consultar existencias y movimientos dentro del alcance |
| `inventory.count` | Registrar conteos y recuentos |
| `inventory.adjust` | Preparar y registrar ajustes ordinarios |
| `inventory.adjust.approve` | Aprobar ajustes sujetos a umbral o segregación |
| `inventory.transfer.create` | Crear y despachar transferencias |
| `inventory.transfer.receive` | Recibir transferencias en sucursal destino |
| `cash.read` | Consultar cajas, sesiones y movimientos |
| `cash.open` | Abrir sesión de caja |
| `cash.close` | Cerrar sesión de caja |
| `cash.manual_movement` | Registrar ingresos/retiros manuales con motivo |
| `cash.manual_movement.approve` | Aprobar movimientos manuales sujetos a umbral |
| `cash.reconcile` | Arqueo y revisión de diferencias |
| `cash.adjust.approve` | Aprobar ajustes compensatorios de caja |
| `cash.reopen` | Reabrir sesión cerrada mediante flujo especial |
| `cash.transfer.dispatch` | Despachar transferencia física de efectivo |
| `cash.transfer.receive` | Recibir transferencia física de efectivo |
| `funds.read` | Consultar cuentas y movimientos de fondos |
| `funds.accounts.manage` | Administrar cuentas de fondos y medios habilitados |
| `funds.transfer` | Transferir fondos entre cuentas propias |
| `funds.reconcile` | Conciliar liquidaciones y partidas pendientes |
| `club.read` | Consultar ficha, saldo e historial de movimientos dentro del alcance de sucursal autorizado |
| `club.read_consolidated` | Consultar movimientos/saldos consolidados de las sucursales autorizadas |
| `club.membership.manage` | Alta, activación, suspensión, reactivación y baja lógica de socios |
| `club.program.manage` | Administrar programa, reglas y vigencias |
| `club.rewards.manage` | Crear, modificar e inactivar recompensas |
| `club.earn.manual` | Acreditar puntos manualmente con motivo obligatorio |
| `club.redeem` | Confirmar canjes online en sucursal autorizada |
| `club.redeem.cancel` | Revertir canjes conforme al estado de entrega |
| `club.points.adjust` | Ajustar puntos mediante asiento compensatorio, nunca editar saldo |
| `club.history.export` | Exportar historial Club dentro del alcance |
| `club.audit.read` | Consultar eventos técnicos/administrativos del Club |

## 5. Informes, archivos, integraciones y operación

| Código | Capacidad |
|---|---|
| `reports.read.<report_code>` | Consultar el informe identificado; catálogo cerrado de códigos, sin comodín |
| `reports.read_consolidated.<report_code>` | Consultar ese informe en sucursales autorizadas |
| `reports.export.<report_code>` | Exportar el informe identificado |
| `reports.print.<report_code>` | Imprimir el informe; exige también autorización de lectura y columnas sensibles |
| `reports.sensitive.costs.read` | Incluir costos y márgenes |
| `reports.sensitive.contacts.read` | Incluir datos personales/de contacto |
| `reports.sensitive.receivables.read` | Incluir cuenta corriente |
| `reports.sensitive.funds.read` | Incluir fondos y movimientos financieros |
| `reports.sensitive.club.read` | Incluir datos Club |
| `reports.sensitive.audit.read` | Incluir auditoría |
| `files.read` | Consultar metadatos y archivos autorizados |
| `files.upload` | Cargar archivos permitidos |
| `files.download` | Descargar archivos autorizados |
| `files.delete` | Solicitar baja de archivos mutables según retención; no borrar evidencias históricas |
| `backups.read` | Consultar estado de copias/exportaciones propias |
| `backups.request` | Solicitar backup o restauración |
| `backups.restore.approve` | Autorizar restauración tenant-level |
| `backups.restore.execute` | Ejecutar restauración ya autorizada por servicio segregado |
| `imports.prepare` | Preparar importación |
| `imports.validate` | Validar importación y revisar errores |
| `imports.confirm` | Confirmar importación |
| `public_catalog.manage` | Administrar configuración de catálogo público |
| `public_catalog.publish` | Publicar/despublicar productos |
| `public_catalog.media.manage` | Administrar medios editoriales |
| `web_orders.read` | Consultar pedidos web |
| `web_orders.contact.read` | Consultar contacto/domicilio del pedido |
| `web_orders.accept` | Aceptar pedidos |
| `web_orders.reject` | Rechazar pedidos |
| `web_orders.update_draft` | Modificar borradores |
| `web_orders.cancel` | Cancelar pedidos o remanentes |
| `web_orders.branch.assign` | Asignar/reasignar sucursal |
| `web_orders.partial_proposal.manage` | Crear y enviar propuestas parciales |
| `reservations.read` | Consultar reservas |
| `reservations.manage` | Crear, renovar, consumir o liberar reservas manualmente |
| `reservations.exception.approve` | Aprobar excepción de reserva |
| `deliveries.read` | Consultar entregas |
| `deliveries.prepare` | Preparar entregas |
| `deliveries.dispatch` | Despachar entregas |
| `deliveries.confirm` | Confirmar entrega |
| `deliveries.incident.manage` | Registrar incidencias |
| `deliveries.to_sale` | Convertir entrega confirmada en venta, además de los permisos de venta requeridos |
| `shipping.read` | Consultar cargos y tarifas |
| `shipping.manage` | Administrar modalidades, zonas y tarifas |
| `shipping.exception.approve` | Aprobar excepciones de tarifa |
| `shipping.allocate` | Asignar/conciliar cargos entre entregas y ventas |
| `recipes.read` | Consultar recetas |
| `recipes.manage` | Crear y modificar borradores de recetas |
| `recipes.publish` | Publicar o retirar versiones |
| `production.read` | Consultar órdenes y resultados de producción |
| `production.manage` | Crear y modificar órdenes en borrador |
| `production.confirm` | Confirmar ejecución de producción |
| `production.reverse` | Revertir producción mediante compensación |
| `combos.read` | Consultar combos |
| `combos.manage` | Crear/modificar borradores de combos |
| `combos.publish` | Publicar o retirar versiones de combos |
| `notifications.read` | Consultar notificaciones propias/autorizadas |
| `notifications.preferences.manage` | Administrar preferencias propias |
| `notifications.channels.manage` | Administrar canales del comercio |
| `notifications.send.approve` | Aprobar envíos sensibles |
| `notifications.recipients.manage` | Administrar destinatarios del comercio |
| `sync.devices.read_own` | Consultar dispositivos propios |
| `sync.operations.read` | Consultar resultados de sincronización |
| `sync.conflicts.read` | Consultar conflictos |
| `sync.conflicts.resolve` | Resolver conflicto comercial con permiso del dominio afectado |
| `sync.operations.retry` | Reintentar operación técnica fallida sin cambiar su comando ni duplicar efectos |

## 6. Suscripción comercial y permisos exclusivos de plataforma

### 6.1 Comercio (solo su propia suscripción)

- `subscription.read_own`: consultar estado, plan, períodos, facturas y pagos propios.
- `subscription.documents.download_own`: descargar documentos SaaS propios.
- `subscription.plan.change_request`: solicitar cambio de plan.
- `subscription.cancel.request`: solicitar cancelación.
- `subscription.cancel.withdraw`: retirar solicitud antes de su fecha efectiva.
- `subscription.payment_method.manage_own`: administrar instrucciones/medios propios sin acceder a secretos del proveedor.
- `subscription.data.export_own`: exportar datos propios conforme a estado contractual y permisos de exportación.
- `subscription.payment_review.request_own`: presentar una solicitud de revisión de una discrepancia de pago propio, adjuntando referencias y evidencia permitida; no confirma, concilia, aplica ni revierte pagos.

Estos códigos no permiten alterar el estado contractual, confirmar pagos ni conceder acceso operativo durante suspensión. `subscription.payment_review.request_own` solo abre/actualiza una solicitud de atención sobre un pago propio y no concede acceso al equipo de soporte ni capacidad de conciliación.

El permiso de presentación no habilita consultar el expediente, leer mensajes, responder solicitudes de información, adjuntar evidencia adicional, descargar adjuntos, cerrar ni reabrir casos. Estas capacidades requieren definición y autorización explícitas; no se infieren de `subscription.read_own` ni de la pertenencia a un rol comercial. Las capacidades operativas del personal de plataforma para triage, asignación, mensajes y resolución tampoco quedan cubiertas por `platform.support_access.*`, que regula acceso privilegiado JIT a datos. Véase `MATRIZ_AUTORIZACION_CASOS_COMERCIALES_SAAS_PRE_DDL_2026-12-20.md`.

### 6.2 Plataforma (nunca asignable a usuarios de comercio)

- `platform.plans.manage`
- `platform.subscriptions.manage`
- `platform.billing.reconcile`
- `platform.suspensions.manage`
- `platform.retention.manage`
- `platform.support_access.request`
- `platform.support_access.approve`
- `platform.support_access.execute`
- `platform.backups.restore.request`
- `platform.backups.restore.approve`
- `platform.backups.restore.execute`

Acceso de soporte a datos comerciales es temporal, just-in-time, con motivo, alcance, vencimiento y auditoría de cada lectura/acción. Los roles de plataforma son independientes de las membresías tenant.

## 7. Semántica normativa de asignación y evaluación

### 7.1 Roles múltiples

- Una membresía puede tener varios roles vigentes.
- Los permisos efectivos son la **unión** de permisos concedidos por todos sus roles vigentes.
- No existe una regla de denegación por rol: quitar un permiso de un rol no revoca el mismo permiso concedido por otro rol. La revocación debe quitarlo de todas las fuentes vigentes que lo conceden.
- El alcance de sucursal es una restricción independiente de la membresía, no se suma ni amplía por combinar roles. La operación requiere que la sucursal esté dentro del alcance vigente.
- Revocar un rol surte efecto en nuevas solicitudes al confirmar la transacción; no invalida hechos ya confirmados. Operaciones offline pendientes se revalidan al sincronizar.
- Una membresía suspendida/revocada no obtiene permisos por mantener asignaciones históricas.

### 7.2 Concesión y delegación

- No existen permisos directos permanentes asignados a una membresía en v1. Los permisos comerciales se conceden exclusivamente mediante `role_permissions` y asignaciones vigentes en `membership_roles`.
- Se permiten roles personalizados por comercio. No pueden usar códigos reservados de plataforma, representar al Propietario ni conceder capacidades que el actor no está autorizado a delegar. El rol reservado `titular_operativo` es una excepción de sistema: no es personalizable, no se invita ni asigna manualmente y solo se vincula a la membresía que mantiene la titularidad vigente.
- Solo un actor con `security.roles.manage`, `security.roles.assign` y `security.permissions.delegate` puede administrar roles/asignaciones.
- El actor solo puede conceder permisos que estén dentro de su propia autoridad de delegación. La comprobación se hace sobre el conjunto completo de permisos del rol, no solo sobre el nombre del rol.
- Permisos especiales requieren además `security.permissions.delegate_special` y deben estar expresamente marcados como delegables. La delegación no es implícita por ser Administrador.
- El Propietario vigente es autoridad máxima de gobierno comercial. En onboarding/transferencia recibe la asignación de un rol reservado, administrado por el sistema, `titular_operativo`; ese rol no se denomina ni representa como `Propietario`, no puede asignarse manualmente ni editarse como rol personalizado, y contiene el conjunto inicial completo de permisos comerciales delegables/no delegables aplicables al titular, excepto permisos de plataforma. La titularidad sigue derivándose exclusivamente de `business_ownership_periods`. La transferencia cambia atómicamente la membresía vinculada al rol reservado. La condición de titular no evita controles por operación ni aprobaciones especiales.
- No se puede autoasignar un rol, permiso o alcance que aumente la autoridad propia. La modificación de autoridad del actor requiere un segundo autorizador con autoridad suficiente; el Propietario no puede autoaprobar una elevación que afecte sus propios controles de segregación.
- El último Propietario no puede ser revocado ni quedar sin titularidad por un cambio ordinario. La transferencia usa el procedimiento de titularidad existente.

### 7.3 Excepciones puntuales

- Una excepción comercial no es un permiso permanente ni altera el rol. Se registra ligada a una operación concreta, con actor solicitante, autorizador, permiso especial, motivo, límites, fecha server-side y resultado.
- El autorizador debe ser distinto del ejecutor cuando la matriz marque segregación de funciones. El actor no puede aprobar su propia excepción.
- La excepción solo habilita la validación específica indicada (por ejemplo, superar límite o vender con deuda vencida); no omite otras reglas, permisos, límites de stock, estado SaaS, controles de caja ni aislamiento tenant.
- La aprobación es online y previa a confirmar la operación. Una autorización offline o un dato enviado por el dispositivo no es válido.
- Cada excepción tiene idempotencia, caducidad ligada a la operación y uso único. No puede reutilizarse para otra venta/documento.

### 7.4 Auditoría y revocación

- Toda alta, modificación, asignación, delegación y revocación genera evento append-only en la misma transacción.
- Las filas de `role_permissions` son la proyección vigente; `role_permission_events` conserva el historial.
- Los cambios de rol y alcance registran actor, comercio, membresía afectada, antes/después, motivo, fecha server-side y correlación.
- El backend vuelve a evaluar permisos en cada operación sensible. Caché solo con invalidación inmediata/segura al cambiar roles, permisos, alcance, membresía o sesión.
- La revocación se aplica a nuevas solicitudes después del commit; no reescribe movimientos ni resultados ya confirmados.

## 8. Clasificación de permisos especiales

Como mínimo, se consideran especiales y no delegables salvo autorización expresa en el catálogo de gobierno:

- `receivables.limit.override`, `receivables.overdue.override`;
- `inventory.adjust.approve`;
- `sales.cancel.approve`, `supplier_payments.reverse.approve`;
- `cash.manual_movement.approve`, `cash.adjust.approve`, `cash.reopen`;
- `costs.sensitive.approve`;
- `club.earn.manual`, `club.points.adjust`, `club.redeem.cancel`;
- `backups.restore.approve`, `backups.restore.execute`;
- `security.alerts.handle`, `security.incidents.resolve`;
- `notifications.send.approve`;
- `platform.*`, siempre fuera del ámbito tenant.

La clasificación especial exige motivo, auditoría y controles de segregación cuando el flujo lo determine. Ser especial no significa que toda operación requiera doble aprobación: esa condición se define por tipo de operación, umbral y riesgo en su regla específica.

## 9. Reglas de composición obligatorias

- Consultar no habilita modificar; modificar no habilita aprobar; aprobar no habilita ejecutar si el flujo separa ambas acciones.
- Exportar, imprimir y descargar son capacidades separadas y requieren permiso de lectura subyacente y permisos de columnas sensibles.
- El permiso consolidado no amplía el alcance de sucursales: solo agrega consulta sobre las sucursales que ya están autorizadas.
- Convertir una entrega en venta exige permiso de entrega y los permisos de venta, crédito, stock, caja y Club que correspondan al efecto real.
- Resolver un conflicto offline exige el permiso del dominio afectado; nunca puede forzar una operación rechazada por seguridad, suscripción o integridad.
- Los workers y procesos automáticos usan identidades técnicas acotadas; no heredan el rol Propietario ni roles comerciales amplios.

## 10. Pendientes técnicos antes del DDL

1. Conciliar cada código con el catálogo global `permissions` y retirar alias/duplicados de las matrices.
2. Clasificación exhaustiva propuesta de 202 códigos concretos en `MATRIZ_TECNICA_CLASIFICACION_PERMISOS.md`: flags `is_special`, `is_delegable`, ámbito (`tenant`, `branch`, `self`, `contextual`, `platform`) y controles de segregación. Pendiente conciliación física, aprobación y materialización; `platform.*` es familia reservada, no código persistible.
3. Distribución inicial de las cinco plantillas documentada en `MATRIZ_PERMISOS_INICIALES_PLANTILLAS.md`. Pendiente validar los flags y restricciones de cada código y materializarla mediante asignación explícita; no hay autoasignación por nombre de rol.
4. Implementar el servicio transaccional de delegación, asignación, revocación y evaluación efectiva; garantizar que el actor no delegue autoridad superior a la propia.
5. Implementar grants, RLS y pruebas negativas de escalamiento, sucursal, tenant, múltiples roles, revocación y concurrencia.

No se incorporan entidades nuevas. La especificación no afirma que el catálogo, los roles o la autorización estén implementados.


## Contrato de comandos contractuales SaaS — 20/12/2026

La matriz [MATRIZ_COMANDOS_CONTRACTUALES_SAAS_Y_AUTORIZACION_PREIMPLEMENTACION_2026-12-20.md](MATRIZ_COMANDOS_CONTRACTUALES_SAAS_Y_AUTORIZACION_PREIMPLEMENTACION_2026-12-20.md) especifica el uso de los permisos SaaS existentes, sin agregar alias ni códigos:
- `subscription.read_own`, `subscription.documents.download_own`, `subscription.plan.change_request`, `subscription.cancel.request`, `subscription.cancel.withdraw`, `subscription.payment_method.manage_own` y `subscription.data.export_own` se mantienen como capacidades tenant separadas.
- Las operaciones de activación, renovación, confirmación/conciliación de pagos, suspensión/reactivación y retención son autoridad de plataforma mediante servicios segregados; nunca se habilitan desde un permiso tenant.
- Se registra como brecha pendiente que el catálogo no contiene una capacidad tenant específica para solicitar formalmente revisión de una discrepancia de pago. No se reutiliza `platform.billing.reconcile` para ese fin.
- Se conserva la clasificación de segregación ya definida para cancelación, retirada, medio de pago y exportación; los disparadores efectivos se evalúan en la política versionada, sin asumir aprobación doble universal.

Esta referencia es documental. No concede grants ni implementa autorización.
