# Matriz de segregación mínima por permiso

**Estado:** especificación documental normativa propuesta; pendiente de aprobación de producto y materialización técnica.  
**Fecha:** 18 de diciembre de 2026.  
**Fuente de códigos:** `CATALOGO_ATOMICO_PERMISOS.md`.  
**Base de clasificación:** columna «Segregación / control» de `MATRIZ_TECNICA_CLASIFICACION_PERMISOS.md`, descripción funcional canónica y clases cerradas de `REGISTRO_VERSIONADO_POLITICAS_SEGREGACION.md`.

## 1. Resultado de conciliación

La cobertura vigente es de 203 códigos concretos según la matriz técnica. La revisión de casos comerciales detectó que `subscription.payment_review.request_own` estaba en el catálogo y en la matriz técnica, pero faltaba en esta matriz. Se incorpora abajo con clase mínima `none`; la conciliación exhaustiva automatizada/física de los 203 códigos deberá repetirse antes del DDL. No debe conservarse como vigente el conteo histórico de 202.

Distribución propuesta:

| Clase mínima | Cantidad |
|---|---:|
| `none` | 106 |
| `platform_controlled` | 11 |
| `second_actor_conditional` | 86 |

La clase es el **mínimo global** asociado al permiso. La política versionada del comercio puede endurecerla, nunca debilitarla. Las reglas propias del dominio, auditoría transaccional, autorización de lectura subyacente, alcance y controles legales siguen vigentes aunque la clase sea `none`.

## 2. Criterio de asignación

- `none`: operaciones ordinarias sin segregación genérica adicional. No significa ausencia de permisos, validaciones, trazabilidad de dominio ni controles transaccionales.
- `audit_only`: requiere evento de auditoría específico. No introduce por sí sola un segundo actor.
- `second_actor_conditional`: exige aprobación previa de un actor distinto cuando se active el disparador definido por dominio/política. La auditoría sigue siendo obligatoria.
- `second_actor_always`: no se asigna a ningún código actual; se reserva para operaciones cuya especificación exija aprobación independiente en todos los casos, sin umbral ni excepción ordinaria.
- `two_approvers`: no se asigna a ningún código actual; se reserva para operaciones que requieran dos aprobadores humanos distintos entre sí y del ejecutor.
- `platform_controlled`: permiso exclusivo del plano de control; no se delega ni configura desde un comercio.

Los textos «segundo actor cuando umbral/política lo exija», «doble aprobación según política», «revisión independiente para autoelevación» y «segregación según riesgo» se traducen a `second_actor_conditional`. La condición concreta se define en la regla del dominio, no en el nombre del permiso.

Las operaciones descritas como «auditoría obligatoria» sin exigencia explícita de separación se clasifican `audit_only`. Esto no impide que una regla de riesgo del dominio exija un segundo actor adicional.

## 3. Matriz completa por código

| Permiso canónico | Clase mínima | Fundamento heredado |
|---|---|---|
| `business.read` | `none` | no por defecto; aplicar regla de dominio y umbrales |
| `business.manage` | `none` | no por defecto; aplicar regla de dominio y umbrales |
| `branches.read` | `none` | no por defecto; aplicar regla de dominio y umbrales |
| `branches.manage` | `none` | no por defecto; aplicar regla de dominio y umbrales |
| `security.members.read` | `none` | no por defecto; aplicar regla de dominio y umbrales |
| `security.members.invite` | `second_actor_conditional` | auditoría obligatoria; segregación según riesgo y regla del flujo |
| `security.members.manage` | `second_actor_conditional` | revisión independiente para autoelevación o cambio de autoridad propia |
| `security.roles.read` | `none` | no por defecto; aplicar regla de dominio y umbrales |
| `security.roles.manage` | `second_actor_conditional` | revisión independiente para autoelevación o cambio de autoridad propia |
| `security.roles.assign` | `second_actor_conditional` | revisión independiente para autoelevación o cambio de autoridad propia |
| `security.permissions.delegate` | `second_actor_conditional` | revisión independiente para autoelevación o cambio de autoridad propia |
| `security.permissions.delegate_special` | `second_actor_conditional` | revisión independiente para autoelevación o cambio de autoridad propia |
| `security.scopes.read` | `none` | no por defecto; aplicar regla de dominio y umbrales |
| `security.scopes.manage` | `second_actor_conditional` | revisión independiente para autoelevación o cambio de autoridad propia |
| `security.sessions.read_own` | `none` | no por defecto; aplicar regla de dominio y umbrales |
| `security.sessions.revoke_own` | `none` | no por defecto; aplicar regla de dominio y umbrales |
| `security.sessions.revoke_others` | `second_actor_conditional` | auditoría obligatoria; segregación según riesgo y regla del flujo |
| `security.devices.read` | `none` | no por defecto; aplicar regla de dominio y umbrales |
| `security.devices.manage` | `second_actor_conditional` | auditoría obligatoria; segregación según riesgo y regla del flujo |
| `security.audit.read` | `second_actor_conditional` | control de acceso sensible y auditoría; doble aprobación según política |
| `security.audit.export` | `second_actor_conditional` | control de acceso sensible y auditoría; doble aprobación según política |
| `security.alerts.read` | `none` | no por defecto; aplicar regla de dominio y umbrales |
| `security.alerts.review` | `none` | no por defecto; aplicar regla de dominio y umbrales |
| `security.alerts.handle` | `second_actor_conditional` | auditoría obligatoria; segregación según riesgo y regla del flujo |
| `security.alerts.preventive.read` | `none` | no por defecto; aplicar regla de dominio y umbrales |
| `security.policies.manage` | `second_actor_conditional` | auditoría obligatoria; segregación según riesgo y regla del flujo |
| `security.recipients.manage` | `second_actor_conditional` | auditoría obligatoria; segregación según riesgo y regla del flujo |
| `security.incidents.read` | `none` | no por defecto; aplicar regla de dominio y umbrales |
| `security.incidents.resolve` | `second_actor_conditional` | auditoría obligatoria; segregación según riesgo y regla del flujo |
| `catalog.read` | `none` | no por defecto; aplicar regla de dominio y umbrales |
| `catalog.products.create` | `none` | no por defecto; aplicar regla de dominio y umbrales |
| `catalog.products.update` | `none` | no por defecto; aplicar regla de dominio y umbrales |
| `catalog.products.activate` | `none` | no por defecto; aplicar regla de dominio y umbrales |
| `catalog.structure.manage` | `none` | no por defecto; aplicar regla de dominio y umbrales |
| `pricing.read` | `none` | no por defecto; aplicar regla de dominio y umbrales |
| `pricing.manage` | `none` | no por defecto; aplicar regla de dominio y umbrales |
| `costs.read` | `none` | no por defecto; aplicar regla de dominio y umbrales |
| `costs.policy.manage` | `none` | no por defecto; aplicar regla de dominio y umbrales |
| `costs.sensitive.approve` | `second_actor_conditional` | segundo actor cuando umbral/política lo exija; nunca autoaprobación |
| `clients.read` | `none` | no por defecto; aplicar regla de dominio y umbrales |
| `clients.contact.read` | `none` | no por defecto; aplicar regla de dominio y umbrales |
| `clients.create` | `none` | no por defecto; aplicar regla de dominio y umbrales |
| `clients.update` | `none` | no por defecto; aplicar regla de dominio y umbrales |
| `clients.deactivate` | `none` | no por defecto; aplicar regla de dominio y umbrales |
| `suppliers.read` | `none` | no por defecto; aplicar regla de dominio y umbrales |
| `suppliers.create` | `none` | no por defecto; aplicar regla de dominio y umbrales |
| `suppliers.update` | `none` | no por defecto; aplicar regla de dominio y umbrales |
| `suppliers.deactivate` | `none` | no por defecto; aplicar regla de dominio y umbrales |
| `sales.read` | `none` | no por defecto; aplicar regla de dominio y umbrales |
| `sales.create` | `none` | no por defecto; aplicar regla de dominio y umbrales |
| `sales.update_draft` | `none` | no por defecto; aplicar regla de dominio y umbrales |
| `sales.confirm` | `none` | no por defecto; aplicar regla de dominio y umbrales |
| `sales.cancel` | `second_actor_conditional` | segundo actor cuando umbral/política lo exija; nunca autoaprobación |
| `sales.cancel.approve` | `second_actor_conditional` | aprobación por actor distinto del solicitante/ejecutor; no autoriza ejecución |
| `sales.returns.create` | `none` | no por defecto; aplicar regla de dominio y umbrales |
| `sales.returns.confirm` | `second_actor_conditional` | auditoría obligatoria; segregación según riesgo y regla del flujo |
| `purchases.read` | `none` | no por defecto; aplicar regla de dominio y umbrales |
| `purchases.create` | `none` | no por defecto; aplicar regla de dominio y umbrales |
| `purchases.update_draft` | `none` | no por defecto; aplicar regla de dominio y umbrales |
| `purchases.confirm` | `none` | no por defecto; aplicar regla de dominio y umbrales |
| `purchases.receive` | `none` | no por defecto; aplicar regla de dominio y umbrales |
| `purchases.return` | `second_actor_conditional` | auditoría obligatoria; segregación según riesgo y regla del flujo |
| `purchases.cancel` | `second_actor_conditional` | segundo actor cuando umbral/política lo exija; nunca autoaprobación |
| `receivables.read` | `none` | no por defecto; aplicar regla de dominio y umbrales |
| `receivables.read_consolidated` | `none` | no por defecto; aplicar regla de dominio y umbrales |
| `receivables.policy.manage` | `second_actor_conditional` | auditoría obligatoria; segregación según riesgo y regla del flujo |
| `receivables.limit.override` | `second_actor_conditional` | segundo actor cuando umbral/política lo exija; nunca autoaprobación |
| `receivables.overdue.override` | `second_actor_conditional` | segundo actor cuando umbral/política lo exija; nunca autoaprobación |
| `receivables.promises.read` | `none` | no por defecto; aplicar regla de dominio y umbrales |
| `receivables.promises.create` | `none` | no por defecto; aplicar regla de dominio y umbrales |
| `receivables.promises.update` | `none` | no por defecto; aplicar regla de dominio y umbrales |
| `receivables.promises.cancel` | `second_actor_conditional` | segundo actor cuando umbral/política lo exija; nunca autoaprobación |
| `receivables.export` | `second_actor_conditional` | control de acceso sensible y auditoría; doble aprobación según política |
| `payments.read` | `none` | no por defecto; aplicar regla de dominio y umbrales |
| `payments.register` | `none` | no por defecto; aplicar regla de dominio y umbrales |
| `payments.apply` | `none` | no por defecto; aplicar regla de dominio y umbrales |
| `payments.credit.manage` | `second_actor_conditional` | auditoría obligatoria; segregación según riesgo y regla del flujo |
| `payments.reverse` | `second_actor_conditional` | segundo actor cuando umbral/política lo exija; nunca autoaprobación |
| `payables.read` | `none` | no por defecto; aplicar regla de dominio y umbrales |
| `payables.read_consolidated` | `none` | no por defecto; aplicar regla de dominio y umbrales |
| `supplier_payments.register` | `none` | no por defecto; aplicar regla de dominio y umbrales |
| `supplier_payments.apply` | `none` | no por defecto; aplicar regla de dominio y umbrales |
| `supplier_payments.reverse` | `second_actor_conditional` | segundo actor cuando umbral/política lo exija; nunca autoaprobación |
| `supplier_payments.reverse.approve` | `second_actor_conditional` | aprobación por actor distinto del solicitante/ejecutor; no autoriza ejecución |
| `expenses.read` | `none` | no por defecto; aplicar regla de dominio y umbrales |
| `expenses.manage` | `none` | no por defecto; aplicar regla de dominio y umbrales |
| `expenses.pay` | `second_actor_conditional` | auditoría obligatoria; segregación según riesgo y regla del flujo |
| `expenses.allocate` | `none` | no por defecto; aplicar regla de dominio y umbrales |
| `inventory.read` | `none` | no por defecto; aplicar regla de dominio y umbrales |
| `inventory.count` | `none` | no por defecto; aplicar regla de dominio y umbrales |
| `inventory.adjust` | `second_actor_conditional` | segundo actor cuando umbral/política lo exija; nunca autoaprobación |
| `inventory.adjust.approve` | `second_actor_conditional` | segundo actor cuando umbral/política lo exija; nunca autoaprobación |
| `inventory.transfer.create` | `none` | no por defecto; aplicar regla de dominio y umbrales |
| `inventory.transfer.receive` | `none` | no por defecto; aplicar regla de dominio y umbrales |
| `cash.read` | `none` | no por defecto; aplicar regla de dominio y umbrales |
| `cash.open` | `none` | no por defecto; aplicar regla de dominio y umbrales |
| `cash.close` | `none` | no por defecto; aplicar regla de dominio y umbrales |
| `cash.manual_movement` | `none` | no por defecto; aplicar regla de dominio y umbrales |
| `cash.manual_movement.approve` | `second_actor_conditional` | segundo actor cuando umbral/política lo exija; nunca autoaprobación |
| `cash.reconcile` | `none` | no por defecto; aplicar regla de dominio y umbrales |
| `cash.adjust.approve` | `second_actor_conditional` | segundo actor cuando umbral/política lo exija; nunca autoaprobación |
| `cash.reopen` | `second_actor_conditional` | segundo actor cuando umbral/política lo exija; nunca autoaprobación |
| `cash.transfer.dispatch` | `second_actor_conditional` | auditoría obligatoria; segregación según riesgo y regla del flujo |
| `cash.transfer.receive` | `second_actor_conditional` | auditoría obligatoria; segregación según riesgo y regla del flujo |
| `funds.read` | `none` | no por defecto; aplicar regla de dominio y umbrales |
| `funds.accounts.manage` | `second_actor_conditional` | auditoría obligatoria; segregación según riesgo y regla del flujo |
| `funds.transfer` | `second_actor_conditional` | auditoría obligatoria; segregación según riesgo y regla del flujo |
| `funds.reconcile` | `none` | no por defecto; aplicar regla de dominio y umbrales |
| `club.read` | `none` | no por defecto; aplicar regla de dominio y umbrales |
| `club.read_consolidated` | `none` | no por defecto; aplicar regla de dominio y umbrales |
| `club.membership.manage` | `none` | no por defecto; aplicar regla de dominio y umbrales |
| `club.program.manage` | `second_actor_conditional` | auditoría obligatoria; segregación según riesgo y regla del flujo |
| `club.rewards.manage` | `none` | no por defecto; aplicar regla de dominio y umbrales |
| `club.earn.manual` | `second_actor_conditional` | auditoría obligatoria; segregación según riesgo y regla del flujo |
| `club.redeem` | `none` | no por defecto; aplicar regla de dominio y umbrales |
| `club.redeem.cancel` | `second_actor_conditional` | segundo actor cuando umbral/política lo exija; nunca autoaprobación |
| `club.points.adjust` | `second_actor_conditional` | segundo actor cuando umbral/política lo exija; nunca autoaprobación |
| `club.history.export` | `second_actor_conditional` | control de acceso sensible y auditoría; doble aprobación según política |
| `club.audit.read` | `second_actor_conditional` | control de acceso sensible y auditoría; doble aprobación según política |
| `reports.read.<report_code>` | `none` | no por defecto; aplicar regla de dominio y umbrales |
| `reports.read_consolidated.<report_code>` | `second_actor_conditional` | auditoría obligatoria; segregación según riesgo y regla del flujo |
| `reports.export.<report_code>` | `second_actor_conditional` | control de acceso sensible y auditoría; doble aprobación según política |
| `reports.print.<report_code>` | `second_actor_conditional` | auditoría obligatoria; segregación según riesgo y regla del flujo |
| `reports.sensitive.costs.read` | `second_actor_conditional` | control de acceso sensible y auditoría; doble aprobación según política |
| `reports.sensitive.contacts.read` | `second_actor_conditional` | control de acceso sensible y auditoría; doble aprobación según política |
| `reports.sensitive.receivables.read` | `second_actor_conditional` | control de acceso sensible y auditoría; doble aprobación según política |
| `reports.sensitive.funds.read` | `second_actor_conditional` | control de acceso sensible y auditoría; doble aprobación según política |
| `reports.sensitive.club.read` | `second_actor_conditional` | control de acceso sensible y auditoría; doble aprobación según política |
| `reports.sensitive.audit.read` | `second_actor_conditional` | control de acceso sensible y auditoría; doble aprobación según política |
| `files.read` | `none` | no por defecto; aplicar regla de dominio y umbrales |
| `files.upload` | `none` | no por defecto; aplicar regla de dominio y umbrales |
| `files.download` | `second_actor_conditional` | control de acceso sensible y auditoría; doble aprobación según política |
| `files.delete` | `second_actor_conditional` | control de acceso sensible y auditoría; doble aprobación según política |
| `backups.read` | `none` | no por defecto; aplicar regla de dominio y umbrales |
| `backups.request` | `second_actor_conditional` | auditoría obligatoria; segregación según riesgo y regla del flujo |
| `backups.restore.approve` | `second_actor_conditional` | segundo actor cuando umbral/política lo exija; nunca autoaprobación |
| `backups.restore.execute` | `second_actor_conditional` | segundo actor cuando umbral/política lo exija; nunca autoaprobación |
| `imports.prepare` | `none` | no por defecto; aplicar regla de dominio y umbrales |
| `imports.validate` | `none` | no por defecto; aplicar regla de dominio y umbrales |
| `imports.confirm` | `second_actor_conditional` | segundo actor cuando umbral/política lo exija; nunca autoaprobación |
| `public_catalog.manage` | `none` | no por defecto; aplicar regla de dominio y umbrales |
| `public_catalog.publish` | `none` | no por defecto; aplicar regla de dominio y umbrales |
| `public_catalog.media.manage` | `none` | no por defecto; aplicar regla de dominio y umbrales |
| `web_orders.read` | `none` | no por defecto; aplicar regla de dominio y umbrales |
| `web_orders.contact.read` | `second_actor_conditional` | auditoría obligatoria; segregación según riesgo y regla del flujo |
| `web_orders.accept` | `none` | no por defecto; aplicar regla de dominio y umbrales |
| `web_orders.reject` | `none` | no por defecto; aplicar regla de dominio y umbrales |
| `web_orders.update_draft` | `none` | no por defecto; aplicar regla de dominio y umbrales |
| `web_orders.cancel` | `second_actor_conditional` | segundo actor cuando umbral/política lo exija; nunca autoaprobación |
| `web_orders.branch.assign` | `second_actor_conditional` | auditoría obligatoria; segregación según riesgo y regla del flujo |
| `web_orders.partial_proposal.manage` | `second_actor_conditional` | auditoría obligatoria; segregación según riesgo y regla del flujo |
| `reservations.read` | `none` | no por defecto; aplicar regla de dominio y umbrales |
| `reservations.manage` | `none` | no por defecto; aplicar regla de dominio y umbrales |
| `reservations.exception.approve` | `second_actor_conditional` | segundo actor cuando umbral/política lo exija; nunca autoaprobación |
| `deliveries.read` | `none` | no por defecto; aplicar regla de dominio y umbrales |
| `deliveries.prepare` | `none` | no por defecto; aplicar regla de dominio y umbrales |
| `deliveries.dispatch` | `second_actor_conditional` | auditoría obligatoria; segregación según riesgo y regla del flujo |
| `deliveries.confirm` | `second_actor_conditional` | auditoría obligatoria; segregación según riesgo y regla del flujo |
| `deliveries.incident.manage` | `second_actor_conditional` | auditoría obligatoria; segregación según riesgo y regla del flujo |
| `deliveries.to_sale` | `second_actor_conditional` | segundo actor cuando umbral/política lo exija; nunca autoaprobación |
| `shipping.read` | `none` | no por defecto; aplicar regla de dominio y umbrales |
| `shipping.manage` | `second_actor_conditional` | auditoría obligatoria; segregación según riesgo y regla del flujo |
| `shipping.exception.approve` | `second_actor_conditional` | segundo actor cuando umbral/política lo exija; nunca autoaprobación |
| `shipping.allocate` | `second_actor_conditional` | auditoría obligatoria; segregación según riesgo y regla del flujo |
| `recipes.read` | `none` | no por defecto; aplicar regla de dominio y umbrales |
| `recipes.manage` | `none` | no por defecto; aplicar regla de dominio y umbrales |
| `recipes.publish` | `second_actor_conditional` | auditoría obligatoria; segregación según riesgo y regla del flujo |
| `production.read` | `none` | no por defecto; aplicar regla de dominio y umbrales |
| `production.manage` | `none` | no por defecto; aplicar regla de dominio y umbrales |
| `production.confirm` | `second_actor_conditional` | auditoría obligatoria; segregación según riesgo y regla del flujo |
| `production.reverse` | `second_actor_conditional` | segundo actor cuando umbral/política lo exija; nunca autoaprobación |
| `combos.read` | `none` | no por defecto; aplicar regla de dominio y umbrales |
| `combos.manage` | `none` | no por defecto; aplicar regla de dominio y umbrales |
| `combos.publish` | `second_actor_conditional` | auditoría obligatoria; segregación según riesgo y regla del flujo |
| `notifications.read` | `none` | no por defecto; aplicar regla de dominio y umbrales |
| `notifications.preferences.manage` | `none` | no por defecto; aplicar regla de dominio y umbrales |
| `notifications.channels.manage` | `second_actor_conditional` | auditoría obligatoria; segregación según riesgo y regla del flujo |
| `notifications.send.approve` | `second_actor_conditional` | segundo actor cuando umbral/política lo exija; nunca autoaprobación |
| `notifications.recipients.manage` | `second_actor_conditional` | auditoría obligatoria; segregación según riesgo y regla del flujo |
| `sync.devices.read_own` | `none` | no por defecto; aplicar regla de dominio y umbrales |
| `sync.operations.read` | `none` | no por defecto; aplicar regla de dominio y umbrales |
| `sync.conflicts.read` | `none` | no por defecto; aplicar regla de dominio y umbrales |
| `sync.conflicts.resolve` | `second_actor_conditional` | auditoría obligatoria; segregación según riesgo y regla del flujo |
| `sync.operations.retry` | `second_actor_conditional` | auditoría obligatoria; segregación según riesgo y regla del flujo |
| `subscription.read_own` | `none` | no por defecto; aplicar regla de dominio y umbrales |
| `subscription.documents.download_own` | `none` | no por defecto; aplicar regla de dominio y umbrales |
| `subscription.plan.change_request` | `none` | no por defecto; aplicar regla de dominio y umbrales |
| `subscription.cancel.request` | `second_actor_conditional` | auditoría obligatoria; segregación según riesgo y regla del flujo |
| `subscription.cancel.withdraw` | `second_actor_conditional` | auditoría obligatoria; segregación según riesgo y regla del flujo |
| `subscription.payment_method.manage_own` | `second_actor_conditional` | auditoría obligatoria; segregación según riesgo y regla del flujo |
| `subscription.data.export_own` | `second_actor_conditional` | auditoría obligatoria; segregación según riesgo y regla del flujo |
| `subscription.payment_review.request_own` | `none` | auditoría obligatoria de presentación y adjuntos; sin segunda aprobación por defecto; solo solicita revisión de pago propio |
| `platform.plans.manage` | `platform_controlled` | segregación de plano de control; actor distinto para aprobación/ejecución |
| `platform.subscriptions.manage` | `platform_controlled` | segregación de plano de control; actor distinto para aprobación/ejecución |
| `platform.billing.reconcile` | `platform_controlled` | segregación de plano de control; actor distinto para aprobación/ejecución |
| `platform.suspensions.manage` | `platform_controlled` | segregación de plano de control; actor distinto para aprobación/ejecución |
| `platform.retention.manage` | `platform_controlled` | segregación de plano de control; actor distinto para aprobación/ejecución |
| `platform.support_access.request` | `platform_controlled` | segregación de plano de control; actor distinto para aprobación/ejecución |
| `platform.support_access.approve` | `platform_controlled` | segregación de plano de control; actor distinto para aprobación/ejecución |
| `platform.support_access.execute` | `platform_controlled` | segregación de plano de control; actor distinto para aprobación/ejecución |
| `platform.backups.restore.request` | `platform_controlled` | segregación de plano de control; actor distinto para aprobación/ejecución |
| `platform.backups.restore.approve` | `platform_controlled` | segregación de plano de control; actor distinto para aprobación/ejecución |
| `platform.backups.restore.execute` | `platform_controlled` | segregación de plano de control; actor distinto para aprobación/ejecución |

## 4. Reglas de interpretación y límites

1. La clase del permiso no reemplaza `is_special`, `is_delegable`, `scope_type` ni `is_sensitive`; son atributos independientes.
2. `second_actor_conditional` no habilita al comercio a eliminar el segundo actor: el disparador y el umbral deben cumplir el mínimo global y pueden endurecerse.
3. La misma persona con varios roles sigue siendo un solo actor. Ejecutar y aprobar la misma operación está prohibido cuando se exige segregación.
4. `audit_only` no convierte la lectura sensible en lectura general: se mantienen permisos de lectura, columnas sensibles, alcance y autorización acumulativa.
5. Para exportaciones, descargas y acceso a datos sensibles, el control de acceso y la auditoría son acumulativos. Cuando la matriz de origen indica doble aprobación «según política», se representa como `second_actor_conditional`, no como `two_approvers` automático.
6. Los permisos de restauración de backups conservan la separación entre solicitud, aprobación y ejecución. El servicio de ejecución no se convierte en aprobador humano.
7. Los permisos de plataforma se clasifican `platform_controlled`; su gobierno y segregación pertenecen al plano de control y no a la política editable del comercio.
8. Esta matriz no fija importes, cantidades, niveles de riesgo, ventanas anti-fraccionamiento ni moneda. Esos valores requieren definición por operación y unidad/moneda válida.
9. No se asigna `second_actor_always` ni `two_approvers` a un permiso actual porque las definiciones funcionales vigentes no justifican imponer universalmente esos requisitos. Se mantienen como clases disponibles para futuras operaciones que sí lo requieran.

## 5. Pendientes reales

- Aprobar umbrales iniciales por operación, moneda y unidad, sin inventar valores.
- Definir el contrato de persistencia de aprobación en cada dominio y sus FK concretas.
- Resolver la aprobación de cambios de política en comercios unipersonales.
- Completar el inventario de reglas por dominio y comprobar que ninguna operación protegida queda sin regla.
- Cerrar constraints, índices, triggers, grants, RLS, concurrencia y pruebas PostgreSQL.

**Límite:** esta matriz no crea DDL, seeds, endpoints, servicios ni motor desplegado. La asignación es una especificación documental previa a implementación.


## 6. Disparadores operativos

La clase mínima de cada permiso se concreta en disparadores, métricas y persistencia de aprobación por dominio en [MATRIZ_DISPARADORES_APROBACIONES_POR_OPERACION.md](MATRIZ_DISPARADORES_APROBACIONES_POR_OPERACION.md). Esa matriz no asigna importes ni cantidades iniciales: deben aprobarse por operación, moneda/unidad y ventana antes de habilitar reglas condicionales.


## 7. Brecha de cobertura de casos comerciales — 20/12/2026

Se corrigió la omisión de `subscription.payment_review.request_own`: clase mínima `none`, ámbito `self`, auditoría de presentación/adjuntos y sin segunda aprobación por defecto. Esta capacidad no autoriza lectura, respuesta, adjuntos adicionales, descarga ni reapertura. Véase `MATRIZ_AUTORIZACION_CASOS_COMERCIALES_SAAS_PRE_DDL_2026-12-20.md`. La cifra histórica de 202 códigos queda reemplazada por 203 códigos declarados en la matriz técnica; el cotejo completo y su automatización siguen pendientes. No es seed SQL ni política desplegada.
