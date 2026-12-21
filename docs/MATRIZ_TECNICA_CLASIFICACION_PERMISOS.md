# Matriz técnica de clasificación del catálogo de permisos

**Estado:** especificación documental normativa propuesta para revisión previa al DDL.  
**Fecha:** 18 de diciembre de 2026.  
**Fuente única de códigos:** `CATALOGO_ATOMICO_PERMISOS.md`.  
**Cobertura:** 203 identificadores concretos; `platform.*` se trata como espacio reservado, no como permiso asignable.

## 1. Semántica de las columnas

- **is_special:** indica que el permiso requiere tratamiento reforzado, trazabilidad y una concesión explícita. No implica por sí solo doble aprobación en cada uso.
- **is_delegable:** indica si el permiso puede incluirse en un rol concedido por un actor autorizado. “Sí” nunca significa autoasignación ni delegación libre: exige `security.permissions.delegate`, autoridad suficiente sobre cada código, ámbito compatible y auditoría. “No” significa que no se delega mediante roles comerciales en v1; su uso queda reservado a titularidad, procesos de sistema o procedimientos especiales expresamente definidos.
- **ámbito:** `tenant` = recurso/configuración del comercio; `branch` = operación acotada a sucursal; `self` = solo recursos propios del usuario/membresía; `contextual` = el alcance exacto lo determina el recurso consultado (informe/archivo) y nunca excede los permisos y sucursales de origen; `platform` = plano de control separado.
- **segregación:** condición de gobierno. “Según umbral/política” significa que la operación concreta determina si se exige actor distinto, no que pueda omitirse una regla que ya lo exige.
- **motivo:** explica la clasificación general y no sustituye la descripción funcional del catálogo canónico.

## 2. Reglas globales obligatorias

1. La evaluación efectiva es intersección de: permiso concedido por rol vigente, ámbito permitido, membresía activa, estado contractual del comercio, sesión/dispositivo válidos, política del dominio y estado del recurso.
2. Para `branch`, el backend debe comprobar que la sucursal objetivo pertenece al alcance explícito de la membresía. Para `tenant`, la operación sigue limitada al tenant activo; no concede acceso a otros comercios.
3. `self` exige además coincidencia del sujeto autenticado con el propietario del recurso. No se convierte en lectura general por asignarse a un rol.
4. `contextual` no es un comodín: informes se resuelven por código cerrado; archivos por clasificación, relación y alcance; las columnas sensibles requieren permiso separado.
5. Los permisos `platform.*` no se insertan en roles tenant ni en membresías. El marcador `platform.*` del catálogo es una familia reservada y no debe persistirse como código concreto.
6. Permiso especial no delegable no se vuelve delegable por ser titular, Administrador o por combinar roles. Los procedimientos de sistema y autoridad del Propietario son rutas de gobierno separadas, auditadas y sin permisos de plataforma.
7. El uso de un permiso de aprobación debe validar actor distinto cuando el flujo exige segregación. El mismo actor no puede ejecutar y aprobar la misma operación protegida.
8. Exportar, imprimir, descargar y acceder a columnas sensibles exige permisos específicos acumulativos y una autorización de lectura subyacente.
9. Las excepciones de crédito/reserva/envío y otras autorizaciones por operación no se transforman en grants permanentes.
10. Workers y procesos automáticos utilizan principales técnicos con permisos mínimos y ámbito específico; no heredan roles humanos.

## 3. Matriz exhaustiva por código

| Código canónico | is_special | is_delegable | Ámbito | Segregación / control | Criterio |
|---|---:|---|---|---|---|
| `business.read` | No | Sí, con autoridad de delegación | tenant | no por defecto; aplicar regla de dominio y umbrales | permiso ordinario; delegación limitada por autoridad del delegante |
| `business.manage` | No | Sí, con autoridad de delegación | tenant | no por defecto; aplicar regla de dominio y umbrales | permiso ordinario; delegación limitada por autoridad del delegante |
| `branches.read` | No | Sí, con autoridad de delegación | tenant | no por defecto; aplicar regla de dominio y umbrales | permiso ordinario; delegación limitada por autoridad del delegante |
| `branches.manage` | No | Sí, con autoridad de delegación | tenant | no por defecto; aplicar regla de dominio y umbrales | permiso ordinario; delegación limitada por autoridad del delegante |
| `security.members.read` | No | Sí, con autoridad de delegación | tenant | no por defecto; aplicar regla de dominio y umbrales | gobierno de acceso; reservado y no delegable por plantilla |
| `security.members.invite` | Sí | No | tenant | auditoría obligatoria; segregación según riesgo y regla del flujo | gobierno de acceso; reservado y no delegable por plantilla |
| `security.members.manage` | Sí | No | tenant | revisión independiente para autoelevación o cambio de autoridad propia | gobierno de acceso; reservado y no delegable por plantilla |
| `security.roles.read` | No | Sí, con autoridad de delegación | tenant | no por defecto; aplicar regla de dominio y umbrales | gobierno de acceso; reservado y no delegable por plantilla |
| `security.roles.manage` | Sí | No | tenant | revisión independiente para autoelevación o cambio de autoridad propia | gobierno de acceso; reservado y no delegable por plantilla |
| `security.roles.assign` | Sí | No | tenant | revisión independiente para autoelevación o cambio de autoridad propia | gobierno de acceso; reservado y no delegable por plantilla |
| `security.permissions.delegate` | Sí | No | tenant | revisión independiente para autoelevación o cambio de autoridad propia | gobierno de acceso; reservado y no delegable por plantilla |
| `security.permissions.delegate_special` | Sí | No | tenant | revisión independiente para autoelevación o cambio de autoridad propia | gobierno de acceso; reservado y no delegable por plantilla |
| `security.scopes.read` | No | Sí, con autoridad de delegación | tenant | no por defecto; aplicar regla de dominio y umbrales | gobierno de acceso; reservado y no delegable por plantilla |
| `security.scopes.manage` | Sí | No | tenant | revisión independiente para autoelevación o cambio de autoridad propia | gobierno de acceso; reservado y no delegable por plantilla |
| `security.sessions.read_own` | No | Sí, con autoridad de delegación | self | no por defecto; aplicar regla de dominio y umbrales | limitado al propio usuario o sus propios datos contractuales |
| `security.sessions.revoke_own` | No | Sí, con autoridad de delegación | self | no por defecto; aplicar regla de dominio y umbrales | limitado al propio usuario o sus propios datos contractuales |
| `security.sessions.revoke_others` | Sí | No | tenant | auditoría obligatoria; segregación según riesgo y regla del flujo | gobierno de acceso; reservado y no delegable por plantilla |
| `security.devices.read` | No | Sí, con autoridad de delegación | tenant | no por defecto; aplicar regla de dominio y umbrales | gobierno de acceso; reservado y no delegable por plantilla |
| `security.devices.manage` | Sí | No | tenant | auditoría obligatoria; segregación según riesgo y regla del flujo | gobierno de acceso; reservado y no delegable por plantilla |
| `security.audit.read` | No | Sí, con autoridad de delegación | tenant | control de acceso sensible y auditoría; doble aprobación según política | gobierno de acceso; reservado y no delegable por plantilla |
| `security.audit.export` | Sí | No | tenant | control de acceso sensible y auditoría; doble aprobación según política | gobierno de acceso; reservado y no delegable por plantilla |
| `security.alerts.read` | No | Sí, con autoridad de delegación | tenant | no por defecto; aplicar regla de dominio y umbrales | gobierno de acceso; reservado y no delegable por plantilla |
| `security.alerts.review` | No | Sí, con autoridad de delegación | tenant | no por defecto; aplicar regla de dominio y umbrales | gobierno de acceso; reservado y no delegable por plantilla |
| `security.alerts.handle` | Sí | No | tenant | auditoría obligatoria; segregación según riesgo y regla del flujo | gobierno de acceso; reservado y no delegable por plantilla |
| `security.alerts.preventive.read` | No | Sí, con autoridad de delegación | tenant | no por defecto; aplicar regla de dominio y umbrales | gobierno de acceso; reservado y no delegable por plantilla |
| `security.policies.manage` | Sí | No | tenant | auditoría obligatoria; segregación según riesgo y regla del flujo | gobierno de acceso; reservado y no delegable por plantilla |
| `security.recipients.manage` | Sí | No | tenant | auditoría obligatoria; segregación según riesgo y regla del flujo | gobierno de acceso; reservado y no delegable por plantilla |
| `security.incidents.read` | No | Sí, con autoridad de delegación | tenant | no por defecto; aplicar regla de dominio y umbrales | gobierno de acceso; reservado y no delegable por plantilla |
| `security.incidents.resolve` | Sí | No | tenant | auditoría obligatoria; segregación según riesgo y regla del flujo | gobierno de acceso; reservado y no delegable por plantilla |
| `catalog.read` | No | Sí, con autoridad de delegación | tenant | no por defecto; aplicar regla de dominio y umbrales | permiso ordinario; delegación limitada por autoridad del delegante |
| `catalog.products.create` | No | Sí, con autoridad de delegación | tenant | no por defecto; aplicar regla de dominio y umbrales | permiso ordinario; delegación limitada por autoridad del delegante |
| `catalog.products.update` | No | Sí, con autoridad de delegación | tenant | no por defecto; aplicar regla de dominio y umbrales | permiso ordinario; delegación limitada por autoridad del delegante |
| `catalog.products.activate` | No | Sí, con autoridad de delegación | tenant | no por defecto; aplicar regla de dominio y umbrales | permiso ordinario; delegación limitada por autoridad del delegante |
| `catalog.structure.manage` | No | Sí, con autoridad de delegación | tenant | no por defecto; aplicar regla de dominio y umbrales | permiso ordinario; delegación limitada por autoridad del delegante |
| `pricing.read` | No | Sí, con autoridad de delegación | tenant | no por defecto; aplicar regla de dominio y umbrales | permiso ordinario; delegación limitada por autoridad del delegante |
| `pricing.manage` | No | Sí, con autoridad de delegación | tenant | no por defecto; aplicar regla de dominio y umbrales | permiso ordinario; delegación limitada por autoridad del delegante |
| `costs.read` | No | Sí, con autoridad de delegación | tenant | no por defecto; aplicar regla de dominio y umbrales | permiso ordinario; delegación limitada por autoridad del delegante |
| `costs.policy.manage` | No | Sí, con autoridad de delegación | tenant | no por defecto; aplicar regla de dominio y umbrales | permiso ordinario; delegación limitada por autoridad del delegante |
| `costs.sensitive.approve` | Sí | No | tenant | segundo actor cuando umbral/política lo exija; nunca autoaprobación | capacidad sensible o de efecto compensatorio; concesión explícita y auditada |
| `clients.read` | No | Sí, con autoridad de delegación | branch | no por defecto; aplicar regla de dominio y umbrales | permiso ordinario; delegación limitada por autoridad del delegante |
| `clients.contact.read` | No | Sí, con autoridad de delegación | branch | no por defecto; aplicar regla de dominio y umbrales | permiso ordinario; delegación limitada por autoridad del delegante |
| `clients.create` | No | Sí, con autoridad de delegación | branch | no por defecto; aplicar regla de dominio y umbrales | permiso ordinario; delegación limitada por autoridad del delegante |
| `clients.update` | No | Sí, con autoridad de delegación | branch | no por defecto; aplicar regla de dominio y umbrales | permiso ordinario; delegación limitada por autoridad del delegante |
| `clients.deactivate` | No | Sí, con autoridad de delegación | branch | no por defecto; aplicar regla de dominio y umbrales | permiso ordinario; delegación limitada por autoridad del delegante |
| `suppliers.read` | No | Sí, con autoridad de delegación | tenant | no por defecto; aplicar regla de dominio y umbrales | permiso ordinario; delegación limitada por autoridad del delegante |
| `suppliers.create` | No | Sí, con autoridad de delegación | tenant | no por defecto; aplicar regla de dominio y umbrales | permiso ordinario; delegación limitada por autoridad del delegante |
| `suppliers.update` | No | Sí, con autoridad de delegación | tenant | no por defecto; aplicar regla de dominio y umbrales | permiso ordinario; delegación limitada por autoridad del delegante |
| `suppliers.deactivate` | No | Sí, con autoridad de delegación | tenant | no por defecto; aplicar regla de dominio y umbrales | permiso ordinario; delegación limitada por autoridad del delegante |
| `sales.read` | No | Sí, con autoridad de delegación | branch | no por defecto; aplicar regla de dominio y umbrales | permiso ordinario; delegación limitada por autoridad del delegante |
| `sales.create` | No | Sí, con autoridad de delegación | branch | no por defecto; aplicar regla de dominio y umbrales | permiso ordinario; delegación limitada por autoridad del delegante |
| `sales.update_draft` | No | Sí, con autoridad de delegación | branch | no por defecto; aplicar regla de dominio y umbrales | permiso ordinario; delegación limitada por autoridad del delegante |
| `sales.confirm` | No | Sí, con autoridad de delegación | branch | no por defecto; aplicar regla de dominio y umbrales | permiso ordinario; delegación limitada por autoridad del delegante |
| `sales.cancel` | Sí | No | branch | segundo actor cuando umbral/política lo exija; nunca autoaprobación | capacidad sensible de ejecución compensatoria; reservado a concesión especial y auditada |
| `sales.cancel.approve` | Sí | Sí, solo con autoridad especial de delegación | branch | segundo actor distinto del solicitante/ejecutor; nunca autoaprobación | capacidad exclusiva de aprobación; no permite ejecutar ni modificar la operación |
| `sales.returns.create` | No | Sí, con autoridad de delegación | branch | no por defecto; aplicar regla de dominio y umbrales | permiso ordinario; delegación limitada por autoridad del delegante |
| `sales.returns.confirm` | Sí | No | branch | auditoría obligatoria; segregación según riesgo y regla del flujo | capacidad sensible o de efecto compensatorio; concesión explícita y auditada |
| `purchases.read` | No | Sí, con autoridad de delegación | branch | no por defecto; aplicar regla de dominio y umbrales | permiso ordinario; delegación limitada por autoridad del delegante |
| `purchases.create` | No | Sí, con autoridad de delegación | branch | no por defecto; aplicar regla de dominio y umbrales | permiso ordinario; delegación limitada por autoridad del delegante |
| `purchases.update_draft` | No | Sí, con autoridad de delegación | branch | no por defecto; aplicar regla de dominio y umbrales | permiso ordinario; delegación limitada por autoridad del delegante |
| `purchases.confirm` | No | Sí, con autoridad de delegación | branch | no por defecto; aplicar regla de dominio y umbrales | permiso ordinario; delegación limitada por autoridad del delegante |
| `purchases.receive` | No | Sí, con autoridad de delegación | branch | no por defecto; aplicar regla de dominio y umbrales | permiso ordinario; delegación limitada por autoridad del delegante |
| `purchases.return` | Sí | No | branch | auditoría obligatoria; segregación según riesgo y regla del flujo | capacidad sensible o de efecto compensatorio; concesión explícita y auditada |
| `purchases.cancel` | Sí | No | branch | segundo actor cuando umbral/política lo exija; nunca autoaprobación | capacidad sensible o de efecto compensatorio; concesión explícita y auditada |
| `receivables.read` | No | Sí, con autoridad de delegación | branch | no por defecto; aplicar regla de dominio y umbrales | permiso ordinario; delegación limitada por autoridad del delegante |
| `receivables.read_consolidated` | No | Sí, con autoridad de delegación | branch | no por defecto; aplicar regla de dominio y umbrales | permiso ordinario; delegación limitada por autoridad del delegante |
| `receivables.policy.manage` | Sí | No | branch | auditoría obligatoria; segregación según riesgo y regla del flujo | capacidad sensible o de efecto compensatorio; concesión explícita y auditada |
| `receivables.limit.override` | Sí | No | branch | segundo actor cuando umbral/política lo exija; nunca autoaprobación | capacidad sensible o de efecto compensatorio; concesión explícita y auditada |
| `receivables.overdue.override` | Sí | No | branch | segundo actor cuando umbral/política lo exija; nunca autoaprobación | capacidad sensible o de efecto compensatorio; concesión explícita y auditada |
| `receivables.promises.read` | No | Sí, con autoridad de delegación | branch | no por defecto; aplicar regla de dominio y umbrales | permiso ordinario; delegación limitada por autoridad del delegante |
| `receivables.promises.create` | No | Sí, con autoridad de delegación | branch | no por defecto; aplicar regla de dominio y umbrales | permiso ordinario; delegación limitada por autoridad del delegante |
| `receivables.promises.update` | No | Sí, con autoridad de delegación | branch | no por defecto; aplicar regla de dominio y umbrales | permiso ordinario; delegación limitada por autoridad del delegante |
| `receivables.promises.cancel` | Sí | No | branch | segundo actor cuando umbral/política lo exija; nunca autoaprobación | capacidad sensible o de efecto compensatorio; concesión explícita y auditada |
| `receivables.export` | Sí | No | branch | control de acceso sensible y auditoría; doble aprobación según política | capacidad sensible o de efecto compensatorio; concesión explícita y auditada |
| `payments.read` | No | Sí, con autoridad de delegación | branch | no por defecto; aplicar regla de dominio y umbrales | permiso ordinario; delegación limitada por autoridad del delegante |
| `payments.register` | No | Sí, con autoridad de delegación | branch | no por defecto; aplicar regla de dominio y umbrales | permiso ordinario; delegación limitada por autoridad del delegante |
| `payments.apply` | No | Sí, con autoridad de delegación | branch | no por defecto; aplicar regla de dominio y umbrales | permiso ordinario; delegación limitada por autoridad del delegante |
| `payments.credit.manage` | Sí | No | branch | auditoría obligatoria; segregación según riesgo y regla del flujo | capacidad sensible o de efecto compensatorio; concesión explícita y auditada |
| `payments.reverse` | Sí | No | branch | segundo actor cuando umbral/política lo exija; nunca autoaprobación | capacidad sensible o de efecto compensatorio; concesión explícita y auditada |
| `payables.read` | No | Sí, con autoridad de delegación | branch | no por defecto; aplicar regla de dominio y umbrales | permiso ordinario; delegación limitada por autoridad del delegante |
| `payables.read_consolidated` | No | Sí, con autoridad de delegación | branch | no por defecto; aplicar regla de dominio y umbrales | permiso ordinario; delegación limitada por autoridad del delegante |
| `supplier_payments.register` | No | Sí, con autoridad de delegación | branch | no por defecto; aplicar regla de dominio y umbrales | permiso ordinario; delegación limitada por autoridad del delegante |
| `supplier_payments.apply` | No | Sí, con autoridad de delegación | branch | no por defecto; aplicar regla de dominio y umbrales | permiso ordinario; delegación limitada por autoridad del delegante |
| `supplier_payments.reverse` | Sí | No | branch | segundo actor cuando umbral/política lo exija; nunca autoaprobación | capacidad sensible de ejecución compensatoria; reservado a concesión especial y auditada |
| `supplier_payments.reverse.approve` | Sí | Sí, solo con autoridad especial de delegación | branch | segundo actor distinto del solicitante/ejecutor; nunca autoaprobación | capacidad exclusiva de aprobación; no permite ejecutar ni modificar el pago |
| `expenses.read` | No | Sí, con autoridad de delegación | branch | no por defecto; aplicar regla de dominio y umbrales | permiso ordinario; delegación limitada por autoridad del delegante |
| `expenses.manage` | No | Sí, con autoridad de delegación | branch | no por defecto; aplicar regla de dominio y umbrales | permiso ordinario; delegación limitada por autoridad del delegante |
| `expenses.pay` | Sí | No | branch | auditoría obligatoria; segregación según riesgo y regla del flujo | capacidad sensible o de efecto compensatorio; concesión explícita y auditada |
| `expenses.allocate` | No | Sí, con autoridad de delegación | tenant | no por defecto; aplicar regla de dominio y umbrales | permiso ordinario; delegación limitada por autoridad del delegante |
| `inventory.read` | No | Sí, con autoridad de delegación | branch | no por defecto; aplicar regla de dominio y umbrales | permiso ordinario; delegación limitada por autoridad del delegante |
| `inventory.count` | No | Sí, con autoridad de delegación | branch | no por defecto; aplicar regla de dominio y umbrales | permiso ordinario; delegación limitada por autoridad del delegante |
| `inventory.adjust` | No | Sí, con autoridad de delegación | branch | segundo actor cuando umbral/política lo exija; nunca autoaprobación | permiso ordinario; delegación limitada por autoridad del delegante |
| `inventory.adjust.approve` | Sí | No | branch | segundo actor cuando umbral/política lo exija; nunca autoaprobación | capacidad sensible o de efecto compensatorio; concesión explícita y auditada |
| `inventory.transfer.create` | No | Sí, con autoridad de delegación | branch | no por defecto; aplicar regla de dominio y umbrales | permiso ordinario; delegación limitada por autoridad del delegante |
| `inventory.transfer.receive` | No | Sí, con autoridad de delegación | branch | no por defecto; aplicar regla de dominio y umbrales | permiso ordinario; delegación limitada por autoridad del delegante |
| `cash.read` | No | Sí, con autoridad de delegación | branch | no por defecto; aplicar regla de dominio y umbrales | permiso ordinario; delegación limitada por autoridad del delegante |
| `cash.open` | No | Sí, con autoridad de delegación | branch | no por defecto; aplicar regla de dominio y umbrales | permiso ordinario; delegación limitada por autoridad del delegante |
| `cash.close` | No | Sí, con autoridad de delegación | branch | no por defecto; aplicar regla de dominio y umbrales | permiso ordinario; delegación limitada por autoridad del delegante |
| `cash.manual_movement` | No | Sí, con autoridad de delegación | branch | no por defecto; aplicar regla de dominio y umbrales | permiso ordinario; delegación limitada por autoridad del delegante |
| `cash.manual_movement.approve` | Sí | No | branch | segundo actor cuando umbral/política lo exija; nunca autoaprobación | capacidad sensible o de efecto compensatorio; concesión explícita y auditada |
| `cash.reconcile` | No | Sí, con autoridad de delegación | branch | no por defecto; aplicar regla de dominio y umbrales | permiso ordinario; delegación limitada por autoridad del delegante |
| `cash.adjust.approve` | Sí | No | branch | segundo actor cuando umbral/política lo exija; nunca autoaprobación | capacidad sensible o de efecto compensatorio; concesión explícita y auditada |
| `cash.reopen` | Sí | No | branch | segundo actor cuando umbral/política lo exija; nunca autoaprobación | capacidad sensible o de efecto compensatorio; concesión explícita y auditada |
| `cash.transfer.dispatch` | Sí | No | branch | auditoría obligatoria; segregación según riesgo y regla del flujo | capacidad sensible o de efecto compensatorio; concesión explícita y auditada |
| `cash.transfer.receive` | Sí | No | branch | auditoría obligatoria; segregación según riesgo y regla del flujo | capacidad sensible o de efecto compensatorio; concesión explícita y auditada |
| `funds.read` | No | Sí, con autoridad de delegación | branch | no por defecto; aplicar regla de dominio y umbrales | permiso ordinario; delegación limitada por autoridad del delegante |
| `funds.accounts.manage` | Sí | No | tenant | auditoría obligatoria; segregación según riesgo y regla del flujo | capacidad sensible o de efecto compensatorio; concesión explícita y auditada |
| `funds.transfer` | Sí | No | branch | auditoría obligatoria; segregación según riesgo y regla del flujo | capacidad sensible o de efecto compensatorio; concesión explícita y auditada |
| `funds.reconcile` | No | Sí, con autoridad de delegación | branch | no por defecto; aplicar regla de dominio y umbrales | permiso ordinario; delegación limitada por autoridad del delegante |
| `club.read` | No | Sí, con autoridad de delegación | branch | no por defecto; aplicar regla de dominio y umbrales | permiso ordinario; delegación limitada por autoridad del delegante |
| `club.read_consolidated` | No | Sí, con autoridad de delegación | branch | no por defecto; aplicar regla de dominio y umbrales | permiso ordinario; delegación limitada por autoridad del delegante |
| `club.membership.manage` | No | Sí, con autoridad de delegación | branch | no por defecto; aplicar regla de dominio y umbrales | permiso ordinario; delegación limitada por autoridad del delegante |
| `club.program.manage` | Sí | No | tenant | auditoría obligatoria; segregación según riesgo y regla del flujo | capacidad sensible o de efecto compensatorio; concesión explícita y auditada |
| `club.rewards.manage` | No | Sí, con autoridad de delegación | tenant | no por defecto; aplicar regla de dominio y umbrales | permiso ordinario; delegación limitada por autoridad del delegante |
| `club.earn.manual` | Sí | No | branch | auditoría obligatoria; segregación según riesgo y regla del flujo | capacidad sensible o de efecto compensatorio; concesión explícita y auditada |
| `club.redeem` | No | Sí, con autoridad de delegación | branch | no por defecto; aplicar regla de dominio y umbrales | permiso ordinario; delegación limitada por autoridad del delegante |
| `club.redeem.cancel` | Sí | No | branch | segundo actor cuando umbral/política lo exija; nunca autoaprobación | capacidad sensible o de efecto compensatorio; concesión explícita y auditada |
| `club.points.adjust` | Sí | No | branch | segundo actor cuando umbral/política lo exija; nunca autoaprobación | capacidad sensible o de efecto compensatorio; concesión explícita y auditada |
| `club.history.export` | Sí | No | branch | control de acceso sensible y auditoría; doble aprobación según política | capacidad sensible o de efecto compensatorio; concesión explícita y auditada |
| `club.audit.read` | Sí | No | branch | control de acceso sensible y auditoría; doble aprobación según política | capacidad sensible o de efecto compensatorio; concesión explícita y auditada |
| `reports.read.<report_code>` | No | Sí, con autoridad de delegación | contextual | no por defecto; aplicar regla de dominio y umbrales | código de informe y columnas sensibles autorizados por separado |
| `reports.read_consolidated.<report_code>` | Sí | No | contextual | auditoría obligatoria; segregación según riesgo y regla del flujo | código de informe y columnas sensibles autorizados por separado |
| `reports.export.<report_code>` | Sí | No | contextual | control de acceso sensible y auditoría; doble aprobación según política | código de informe y columnas sensibles autorizados por separado |
| `reports.print.<report_code>` | Sí | No | contextual | auditoría obligatoria; segregación según riesgo y regla del flujo | código de informe y columnas sensibles autorizados por separado |
| `reports.sensitive.costs.read` | Sí | No | contextual | control de acceso sensible y auditoría; doble aprobación según política | código de informe y columnas sensibles autorizados por separado |
| `reports.sensitive.contacts.read` | Sí | No | contextual | control de acceso sensible y auditoría; doble aprobación según política | código de informe y columnas sensibles autorizados por separado |
| `reports.sensitive.receivables.read` | Sí | No | contextual | control de acceso sensible y auditoría; doble aprobación según política | código de informe y columnas sensibles autorizados por separado |
| `reports.sensitive.funds.read` | Sí | No | contextual | control de acceso sensible y auditoría; doble aprobación según política | código de informe y columnas sensibles autorizados por separado |
| `reports.sensitive.club.read` | Sí | No | contextual | control de acceso sensible y auditoría; doble aprobación según política | código de informe y columnas sensibles autorizados por separado |
| `reports.sensitive.audit.read` | Sí | No | contextual | control de acceso sensible y auditoría; doble aprobación según política | código de informe y columnas sensibles autorizados por separado |
| `files.read` | No | Sí, con autoridad de delegación | contextual | no por defecto; aplicar regla de dominio y umbrales | archivo y clasificación; descarga/baja separadas |
| `files.upload` | No | Sí, con autoridad de delegación | contextual | no por defecto; aplicar regla de dominio y umbrales | archivo y clasificación; descarga/baja separadas |
| `files.download` | Sí | No | contextual | control de acceso sensible y auditoría; doble aprobación según política | archivo y clasificación; descarga/baja separadas |
| `files.delete` | Sí | No | contextual | control de acceso sensible y auditoría; doble aprobación según política | archivo y clasificación; descarga/baja separadas |
| `backups.read` | No | Sí, con autoridad de delegación | tenant | no por defecto; aplicar regla de dominio y umbrales | permiso ordinario; delegación limitada por autoridad del delegante |
| `backups.request` | Sí | No | tenant | auditoría obligatoria; segregación según riesgo y regla del flujo | capacidad sensible o de efecto compensatorio; concesión explícita y auditada |
| `backups.restore.approve` | Sí | No | tenant | segundo actor cuando umbral/política lo exija; nunca autoaprobación | capacidad sensible o de efecto compensatorio; concesión explícita y auditada |
| `backups.restore.execute` | Sí | No | tenant | segundo actor cuando umbral/política lo exija; nunca autoaprobación | capacidad sensible o de efecto compensatorio; concesión explícita y auditada |
| `imports.prepare` | No | Sí, con autoridad de delegación | tenant | no por defecto; aplicar regla de dominio y umbrales | permiso ordinario; delegación limitada por autoridad del delegante |
| `imports.validate` | No | Sí, con autoridad de delegación | tenant | no por defecto; aplicar regla de dominio y umbrales | permiso ordinario; delegación limitada por autoridad del delegante |
| `imports.confirm` | Sí | No | tenant | segundo actor cuando umbral/política lo exija; nunca autoaprobación | capacidad sensible o de efecto compensatorio; concesión explícita y auditada |
| `public_catalog.manage` | No | Sí, con autoridad de delegación | tenant | no por defecto; aplicar regla de dominio y umbrales | permiso ordinario; delegación limitada por autoridad del delegante |
| `public_catalog.publish` | No | Sí, con autoridad de delegación | tenant | no por defecto; aplicar regla de dominio y umbrales | permiso ordinario; delegación limitada por autoridad del delegante |
| `public_catalog.media.manage` | No | Sí, con autoridad de delegación | tenant | no por defecto; aplicar regla de dominio y umbrales | permiso ordinario; delegación limitada por autoridad del delegante |
| `web_orders.read` | No | Sí, con autoridad de delegación | branch | no por defecto; aplicar regla de dominio y umbrales | permiso ordinario; delegación limitada por autoridad del delegante |
| `web_orders.contact.read` | Sí | No | branch | auditoría obligatoria; segregación según riesgo y regla del flujo | capacidad sensible o de efecto compensatorio; concesión explícita y auditada |
| `web_orders.accept` | No | Sí, con autoridad de delegación | branch | no por defecto; aplicar regla de dominio y umbrales | permiso ordinario; delegación limitada por autoridad del delegante |
| `web_orders.reject` | No | Sí, con autoridad de delegación | branch | no por defecto; aplicar regla de dominio y umbrales | permiso ordinario; delegación limitada por autoridad del delegante |
| `web_orders.update_draft` | No | Sí, con autoridad de delegación | branch | no por defecto; aplicar regla de dominio y umbrales | permiso ordinario; delegación limitada por autoridad del delegante |
| `web_orders.cancel` | Sí | No | branch | segundo actor cuando umbral/política lo exija; nunca autoaprobación | capacidad sensible o de efecto compensatorio; concesión explícita y auditada |
| `web_orders.branch.assign` | Sí | No | tenant | auditoría obligatoria; segregación según riesgo y regla del flujo | capacidad sensible o de efecto compensatorio; concesión explícita y auditada |
| `web_orders.partial_proposal.manage` | Sí | No | branch | auditoría obligatoria; segregación según riesgo y regla del flujo | capacidad sensible o de efecto compensatorio; concesión explícita y auditada |
| `reservations.read` | No | Sí, con autoridad de delegación | branch | no por defecto; aplicar regla de dominio y umbrales | permiso ordinario; delegación limitada por autoridad del delegante |
| `reservations.manage` | No | Sí, con autoridad de delegación | branch | no por defecto; aplicar regla de dominio y umbrales | permiso ordinario; delegación limitada por autoridad del delegante |
| `reservations.exception.approve` | Sí | No | branch | segundo actor cuando umbral/política lo exija; nunca autoaprobación | capacidad sensible o de efecto compensatorio; concesión explícita y auditada |
| `deliveries.read` | No | Sí, con autoridad de delegación | branch | no por defecto; aplicar regla de dominio y umbrales | permiso ordinario; delegación limitada por autoridad del delegante |
| `deliveries.prepare` | No | Sí, con autoridad de delegación | branch | no por defecto; aplicar regla de dominio y umbrales | permiso ordinario; delegación limitada por autoridad del delegante |
| `deliveries.dispatch` | Sí | No | branch | auditoría obligatoria; segregación según riesgo y regla del flujo | capacidad sensible o de efecto compensatorio; concesión explícita y auditada |
| `deliveries.confirm` | Sí | No | branch | auditoría obligatoria; segregación según riesgo y regla del flujo | capacidad sensible o de efecto compensatorio; concesión explícita y auditada |
| `deliveries.incident.manage` | Sí | No | branch | auditoría obligatoria; segregación según riesgo y regla del flujo | capacidad sensible o de efecto compensatorio; concesión explícita y auditada |
| `deliveries.to_sale` | Sí | No | branch | segundo actor cuando umbral/política lo exija; nunca autoaprobación | capacidad sensible o de efecto compensatorio; concesión explícita y auditada |
| `shipping.read` | No | Sí, con autoridad de delegación | tenant | no por defecto; aplicar regla de dominio y umbrales | permiso ordinario; delegación limitada por autoridad del delegante |
| `shipping.manage` | Sí | No | tenant | auditoría obligatoria; segregación según riesgo y regla del flujo | capacidad sensible o de efecto compensatorio; concesión explícita y auditada |
| `shipping.exception.approve` | Sí | No | tenant | segundo actor cuando umbral/política lo exija; nunca autoaprobación | capacidad sensible o de efecto compensatorio; concesión explícita y auditada |
| `shipping.allocate` | Sí | No | tenant | auditoría obligatoria; segregación según riesgo y regla del flujo | capacidad sensible o de efecto compensatorio; concesión explícita y auditada |
| `recipes.read` | No | Sí, con autoridad de delegación | tenant | no por defecto; aplicar regla de dominio y umbrales | permiso ordinario; delegación limitada por autoridad del delegante |
| `recipes.manage` | No | Sí, con autoridad de delegación | tenant | no por defecto; aplicar regla de dominio y umbrales | permiso ordinario; delegación limitada por autoridad del delegante |
| `recipes.publish` | Sí | No | tenant | auditoría obligatoria; segregación según riesgo y regla del flujo | capacidad sensible o de efecto compensatorio; concesión explícita y auditada |
| `production.read` | No | Sí, con autoridad de delegación | branch | no por defecto; aplicar regla de dominio y umbrales | permiso ordinario; delegación limitada por autoridad del delegante |
| `production.manage` | No | Sí, con autoridad de delegación | branch | no por defecto; aplicar regla de dominio y umbrales | permiso ordinario; delegación limitada por autoridad del delegante |
| `production.confirm` | Sí | No | branch | auditoría obligatoria; segregación según riesgo y regla del flujo | capacidad sensible o de efecto compensatorio; concesión explícita y auditada |
| `production.reverse` | Sí | No | branch | segundo actor cuando umbral/política lo exija; nunca autoaprobación | capacidad sensible o de efecto compensatorio; concesión explícita y auditada |
| `combos.read` | No | Sí, con autoridad de delegación | tenant | no por defecto; aplicar regla de dominio y umbrales | permiso ordinario; delegación limitada por autoridad del delegante |
| `combos.manage` | No | Sí, con autoridad de delegación | tenant | no por defecto; aplicar regla de dominio y umbrales | permiso ordinario; delegación limitada por autoridad del delegante |
| `combos.publish` | Sí | No | tenant | auditoría obligatoria; segregación según riesgo y regla del flujo | capacidad sensible o de efecto compensatorio; concesión explícita y auditada |
| `notifications.read` | No | Sí, con autoridad de delegación | branch | no por defecto; aplicar regla de dominio y umbrales | permiso ordinario; delegación limitada por autoridad del delegante |
| `notifications.preferences.manage` | No | Sí, con autoridad de delegación | self | no por defecto; aplicar regla de dominio y umbrales | limitado al propio usuario o sus propios datos contractuales |
| `notifications.channels.manage` | Sí | No | tenant | auditoría obligatoria; segregación según riesgo y regla del flujo | capacidad sensible o de efecto compensatorio; concesión explícita y auditada |
| `notifications.send.approve` | Sí | No | branch | segundo actor cuando umbral/política lo exija; nunca autoaprobación | capacidad sensible o de efecto compensatorio; concesión explícita y auditada |
| `notifications.recipients.manage` | Sí | No | tenant | auditoría obligatoria; segregación según riesgo y regla del flujo | capacidad sensible o de efecto compensatorio; concesión explícita y auditada |
| `sync.devices.read_own` | No | Sí, con autoridad de delegación | self | no por defecto; aplicar regla de dominio y umbrales | limitado al propio usuario o sus propios datos contractuales |
| `sync.operations.read` | No | Sí, con autoridad de delegación | branch | no por defecto; aplicar regla de dominio y umbrales | permiso ordinario; delegación limitada por autoridad del delegante |
| `sync.conflicts.read` | No | Sí, con autoridad de delegación | branch | no por defecto; aplicar regla de dominio y umbrales | permiso ordinario; delegación limitada por autoridad del delegante |
| `sync.conflicts.resolve` | Sí | No | branch | auditoría obligatoria; segregación según riesgo y regla del flujo | capacidad sensible o de efecto compensatorio; concesión explícita y auditada |
| `sync.operations.retry` | Sí | No | branch | auditoría obligatoria; segregación según riesgo y regla del flujo | capacidad sensible o de efecto compensatorio; concesión explícita y auditada |
| `subscription.read_own` | No | Sí, con autoridad de delegación | self | no por defecto; aplicar regla de dominio y umbrales | limitado al propio usuario o sus propios datos contractuales |
| `subscription.documents.download_own` | No | Sí, con autoridad de delegación | self | no por defecto; aplicar regla de dominio y umbrales | limitado al propio usuario o sus propios datos contractuales |
| `subscription.plan.change_request` | No | Sí, con autoridad de delegación | self | no por defecto; aplicar regla de dominio y umbrales | limitado al propio usuario o sus propios datos contractuales |
| `subscription.cancel.request` | Sí | No | self | auditoría obligatoria; segregación según riesgo y regla del flujo | limitado al propio usuario o sus propios datos contractuales |
| `subscription.cancel.withdraw` | Sí | No | self | auditoría obligatoria; segregación según riesgo y regla del flujo | limitado al propio usuario o sus propios datos contractuales |
| `subscription.payment_method.manage_own` | Sí | No | self | auditoría obligatoria; segregación según riesgo y regla del flujo | limitado al propio usuario o sus propios datos contractuales |
| `subscription.data.export_own` | Sí | No | self | auditoría obligatoria; segregación según riesgo y regla del flujo | limitado al propio usuario o sus propios datos contractuales |
| `subscription.payment_review.request_own` | No | Sí, con autoridad de delegación | self | auditoría obligatoria de presentación y adjuntos; sin segunda aprobación por defecto | limitado a solicitar revisión de un pago propio; no altera pagos ni concede acceso de soporte |
| `platform.plans.manage` | Sí | No | platform | segregación de plano de control; actor distinto para aprobación/ejecución | solo personal/servicios del plano de control; nunca membresía tenant |
| `platform.subscriptions.manage` | Sí | No | platform | segregación de plano de control; actor distinto para aprobación/ejecución | solo personal/servicios del plano de control; nunca membresía tenant |
| `platform.billing.reconcile` | Sí | No | platform | segregación de plano de control; actor distinto para aprobación/ejecución | solo personal/servicios del plano de control; nunca membresía tenant |
| `platform.suspensions.manage` | Sí | No | platform | segregación de plano de control; actor distinto para aprobación/ejecución | solo personal/servicios del plano de control; nunca membresía tenant |
| `platform.retention.manage` | Sí | No | platform | segregación de plano de control; actor distinto para aprobación/ejecución | solo personal/servicios del plano de control; nunca membresía tenant |
| `platform.support_access.request` | Sí | No | platform | segregación de plano de control; actor distinto para aprobación/ejecución | solo personal/servicios del plano de control; nunca membresía tenant |
| `platform.support_access.approve` | Sí | No | platform | segregación de plano de control; actor distinto para aprobación/ejecución | solo personal/servicios del plano de control; nunca membresía tenant |
| `platform.support_access.execute` | Sí | No | platform | segregación de plano de control; actor distinto para aprobación/ejecución | solo personal/servicios del plano de control; nunca membresía tenant |
| `platform.backups.restore.request` | Sí | No | platform | segregación de plano de control; actor distinto para aprobación/ejecución | solo personal/servicios del plano de control; nunca membresía tenant |
| `platform.backups.restore.approve` | Sí | No | platform | segregación de plano de control; actor distinto para aprobación/ejecución | solo personal/servicios del plano de control; nunca membresía tenant |
| `platform.backups.restore.execute` | Sí | No | platform | segregación de plano de control; actor distinto para aprobación/ejecución | solo personal/servicios del plano de control; nunca membresía tenant |

## 4. Excepciones y decisiones explícitas

### 4.1 Seguridad y gobierno de acceso

Todos los permisos `security.*` se clasifican especiales y no delegables mediante roles comerciales en v1. Esto incluye lectura y administración: la exposición de estructura de acceso y auditoría es en sí misma sensible. El titular gobierna el comercio mediante el vínculo de titularidad y el rol reservado `titular_operativo`; no se habilita una delegación circular de gobierno de acceso.

### 4.2 Sesiones, preferencias y recursos propios

Los permisos terminados en `_own` y `notifications.preferences.manage` se limitan al sujeto autenticado. No habilitan administración de sesiones, dispositivos o preferencias de terceros. El servidor deriva el sujeto; no acepta un user_id arbitrario como prueba de propiedad.

### 4.3 Operaciones financieras y compensatorias

Cancelaciones, reversos, pagos, movimientos de caja, transferencias, créditos y excepciones deben preservar ledgers append-only, idempotencia, límites y auditoría. Cuando el flujo define doble control, el ejecutor y el aprobador deben ser distintos. El permiso de aprobar no implica permiso de ejecutar y viceversa.

### 4.4 Club

Los permisos de programa y recompensas tienen alcance tenant. Ficha, saldo, canje y movimientos de socio se limitan a sucursal/tenant según la operación y los predicados del dominio. Acreditación manual, reversión de canje, ajuste compensatorio, exportación e historial/auditoría no se conceden por plantilla inicial.

### 4.5 Informes y archivos

Los permisos de informe con `<report_code>` son familias parametrizadas por una lista cerrada de reportes; el literal de plantilla no se almacena como permiso comodín. `reports.sensitive.*` son permisos acumulativos de columnas. `files.*` debe validar además tipo, clasificación, propietario lógico, retención y sucursal/tenant de origen.

### 4.6 Suscripción y plataforma

Los permisos `subscription.*_own` solo operan sobre la suscripción del propio comercio. No pueden cambiar el estado contractual efectivo, conciliar pagos ni evitar suspensión. Los permisos de plataforma se administran en un catálogo y plano de control separados; jamás se conceden por `role_permissions` tenant.

## 5. Reglas de persistencia sugeridas para la futura tabla permissions

Campos mínimos recomendados, sujetos a conciliación con el diccionario físico existente:

- `code` (único, estable y no reutilizable).
- `description` (descripción canónica).
- `is_special` (boolean NOT NULL).
- `is_delegable` (boolean NOT NULL).
- `scope_type` (enum/check: `tenant`, `branch`, `self`, `contextual`, `platform`).
- `segregation_policy` (código de política versionada, no texto libre en runtime).
- `is_active` (boolean; desactivar no borra historia).
- `created_at`, `updated_at` (server-side).
- Restricción: código `platform.` solo puede pertenecer al catálogo de plataforma separado y no asociarse a roles tenant.
- Restricción: `scope_type='self'` requiere predicado de propiedad del sujeto.
- Restricción: `is_delegable=false` impide asociar el permiso a roles comerciales personalizados; las excepciones de sistema se resuelven fuera del flujo de delegación tenant.

No se afirma que estos campos ya existan. Antes del DDL se debe comparar esta propuesta con el diccionario de identidad y gobierno para evitar columnas/entidades duplicadas.

## 6. Validaciones pendientes antes de DDL

1. Revisar el conjunto de 202 códigos contra el diccionario físico de identidad/gobierno y la matriz de roles.
2. Confirmar que el catálogo global tenant y el catálogo de plataforma sean físicamente separados o que exista una separación equivalente por constraints y RLS.
3. Registro versionado de políticas especificado; la asignación de clase mínima a los 202 permisos se detalla en `MATRIZ_SEGREGACION_POR_PERMISO.md`. Pendientes: umbrales por operación y reglas completas por dominio.
4. Determinar el mecanismo técnico que protege `titular_operativo` y evita asociar permisos no delegables a roles tenant ordinarios.
5. Definir si los permisos parametrizados de informes se representan como códigos concretos por reporte o mediante una relación permiso-recurso cerrada, sin comodines.
6. Incorporar los flags y ámbitos al diccionario físico, FK/constraints y matriz RLS sin agregar entidades salvo necesidad justificada.
7. Implementar evaluación y delegación transaccional; probar no escalamiento, autoelevación, roles múltiples, sucursales, revocación concurrente y rollback.

**Estado final de esta matriz:** clasificación documental propuesta y exhaustiva para los códigos concretos del catálogo. No es seed SQL, DDL, grants, RLS ejecutable ni autorización desplegada.


## 7. Conciliación con el modelo físico existente

El modelo ya define `permissions` como catálogo global con `UNIQUE(code)`, mientras que `roles` y `role_permissions` son tenant-scoped. Por tanto, los flags y el ámbito de esta matriz son metadatos globales de cada código; no crean una concesión global a usuarios.

Reglas de integridad que deben materializarse antes de DDL:

1. `permissions` conserva una identidad global por código. La escritura del catálogo corresponde a migraciones/proceso de plataforma, no a usuarios tenant.
2. `role_permissions` puede asociar únicamente permisos activos que sean asignables a roles comerciales. Un permiso con `scope_type='platform'` queda excluido por constraint y validación de servicio.
3. Un permiso con `is_delegable=false` no puede ser agregado a un rol personalizado ni a un rol comercial ordinario mediante la API de delegación.
4. La única excepción de sistema prevista es la proyección de capacidades comerciales del titular en el rol reservado `titular_operativo`. Su composición la controla una migración/servicio de sistema, nunca un actor tenant. No habilita `platform.*` ni convierte permisos `security.*` en permisos operativos del rol.
5. La autoridad de gobierno del Propietario se deriva de `business_ownership_periods` y se valida como condición independiente en los servicios de seguridad. No debe simularse agregando permisos `security.*` al rol comercial.
6. La asignación de un permiso `branch` a un rol no define sucursales. La membresía debe conservar su alcance independiente y cada operación valida la sucursal objetivo.
7. `contextual` no autoriza alcance libre: el recurso y su código/tipo deben resolverse a partir de datos confiables del servidor.
8. El catálogo puede incluir códigos de plataforma en el registro global si se mantiene separación lógica estricta; alternativamente puede existir un catálogo de plataforma separado. En cualquiera de las opciones, es obligatorio impedir toda FK/asociación desde `role_permissions` tenant a un permiso de plataforma.

La matriz técnica propone los metadatos `is_special`, `is_delegable`, `scope_type` y `segregation_policy`. Antes del DDL debe cotejarse si alguno ya existe en el diccionario; no se agregará una entidad para alojar estos atributos.


## 8. Correspondencia con el catálogo físico

La conciliación con el diccionario core se documenta en [CONCILIACION_FISICA_CATALOGO_PERMISOS.md](CONCILIACION_FISICA_CATALOGO_PERMISOS.md). Los metadatos de esta matriz se almacenarán en la tabla global `permissions`; no son concesiones. `is_sensitive` existente se mantiene separado de `is_special`. El catálogo usa `catalog_scope` para distinguir códigos comerciales y de plataforma; `role_permissions` solo puede referenciar el ámbito `tenant` mediante FK compuesta. La matriz contiene los 203 códigos concretos declarados y su clasificación y no constituye seed SQL.


## 9. Matriz explícita de clases de segregación

La columna general «Segregación / control» se traduce a una clase mínima estable para cada uno de los 203 códigos en [MATRIZ_SEGREGACION_POR_PERMISO.md](MATRIZ_SEGREGACION_POR_PERMISO.md). Esa matriz es la referencia para poblar conceptualmente `permissions.segregation_policy`; no constituye seed ni DDL. La política del comercio puede endurecer el mínimo global, nunca rebajarlo.


## 10. Conciliación con casos comerciales — 20/12/2026

La revisión confirma que `subscription.payment_review.request_own` ya está incluido en esta matriz técnica con ámbito `self`, delegabilidad condicionada a autoridad del delegante y auditoría de presentación/adjuntos, sin segunda aprobación por defecto. Se detectó que faltaba su correspondiente fila en `MATRIZ_SEGREGACION_POR_PERMISO.md`; se incorporó con clase mínima `none`. La matriz de autorización `MATRIZ_AUTORIZACION_CASOS_COMERCIALES_SAAS_PRE_DDL_2026-12-20.md` documenta que no existen códigos específicos aprobados para lectura/respuesta/adjuntos tenant ni para funciones operativas de soporte de plataforma. No se agregan códigos ni se concede acceso por inferencia.
