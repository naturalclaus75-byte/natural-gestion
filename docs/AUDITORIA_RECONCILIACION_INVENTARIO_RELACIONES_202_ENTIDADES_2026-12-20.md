# Auditoría de reconciliación del inventario y relaciones — 202 entidades

**Fecha de corte:** 20/12/2026  
**Rama:** main  
**Estado:** reconciliación documental. No es DDL ni certificación de integridad PostgreSQL.

## 1. Dictamen

Se cotejaron los nombres de entidad de la matriz maestra y el inventario físico/RLS mediante comparación exacta, no por similitud. Ambos contienen **202 nombres únicos idénticos**, sin duplicados ni faltantes. El manifiesto de cobertura de 202 entidades conserva exactamente el mismo conjunto.

La distribución de la matriz maestra es:

| Dominio | Entidades |
|---|---:|
| Identidad, tenant y autorización | 25 |
| Catálogo, precios y costos | 20 |
| Inventario, reservas y transferencias | 19 |
| Compras, proveedores, ventas y cuentas corrientes | 48 |
| Cajas, fondos y conciliación | 20 |
| Club de beneficios | 11 |
| Pedidos, catálogo y entregas | 12 |
| Producción y combos | 7 |
| SaaS, importaciones, archivos, informes y sincronización | 39 |
| Moneda y catálogo global | 1 |
| **Total** | **202** |

La matriz maestra contiene 202 filas de entidad en su inventario, incluida currency_definitions como catálogo global G. La cifra canónica es 202.

## 2. Fuentes y resultado de comparación

| Fuente | Conteo único | Resultado |
|---|---:|---|
| `MATRIZ_ENTIDADES_POSTGRESQL.md` | 202 | Base canónica |
| `INVENTARIO_FISICO_Y_PERFILES_RLS.md` | 202 | Igualdad exacta con la matriz maestra |
| `MANIFIESTO_COBERTURA_202_ENTIDADES_2026-12-19.md` | 202 | Igualdad exacta con la matriz maestra |
| `MATRIZ_RELACIONES_CLAVES_FORANEAS_RESTRICCIONES.md` | 163 | Fila relacional individual para 163 entidades |
| `MATRIZ_POLITICAS_RLS.md` | 13 | Filas individualizadas; las demás siguen en reglas de familia/transversales |

La matriz relacional contiene además filas de catálogos/valores que no son entidades del inventario; esas filas no se cuentan como entidades. Se compararon únicamente los nombres que coinciden con la matriz maestra.

## 3. Reconciliación de relaciones

Antes de esta actualización, el manifiesto del 19/12 registraba 153 entidades con fila propia, 39 con mención contextual y 10 sin fila relacional. La revisión relacional de alertas y monedas ya aportaba los contratos para esas diez entidades, pero aún no estaban integrados como filas explícitas en la matriz central.

Se agregó la sección 16 a `MATRIZ_RELACIONES_CLAVES_FORANEAS_RESTRICCIONES.md` con diez filas explícitas:

- `security_alert_events`
- `security_alert_policies`
- `security_alert_policy_versions`
- `security_alert_escalation_stages`
- `security_alert_escalation_runs`
- `security_alert_escalation_recipients`
- `security_alert_configuration_incidents`
- `security_alert_preventions`
- `security_alert_prevention_events`
- `currency_definitions`

Resultado actual tras la actualización: **163 entidades con fila relacional propia, 39 con mención contextual sin fila propia y 0 entidades sin referencia relacional**. Las 39 contextuales no se declaran cerradas por esa sola mención; deben recibir fila propia cuando corresponda o una justificación explícita N/A cuando no tengan relaciones salientes.

Las nuevas filas se apoyan en `REVISION_FISICA_RELACIONAL_AUDITORIA_SEGURIDAD_ALERTAS_NOTIFICACIONES.md`, `DICCIONARIO_FISICO_AUDITORIA_ALERTAS_SEGURIDAD.md`, `DICCIONARIO_FISICO_EVENTOS_PREVENCION_ALERTAS.md` y `DICCIONARIO_FISICO_MONEDAS.md`. Para eventos de prevención, la FK compuesta al episodio y la secuencia/idempotencia siguen siendo candidatas sujetas al cierre de columnas del padre.

## 4. Brechas contextuales que permanecen

Estas entidades todavía no tienen fila relacional individual, aunque la matriz contiene menciones contextuales o reglas agrupadas:

`users`, `businesses`, `permissions`, `business_recovery_cases`, `business_recovery_case_evidence`, `business_recovery_case_events`, `business_recovery_case_notifications`, `auth_sessions`, `registered_devices`, `unit_definitions`, `sale_fulfillment_events`, `receivable_adjustments`, `loyalty_programs`, `subscription_plans`, `subscriptions`, `subscription_periods`, `subscription_invoices`, `subscription_payments`, `subscription_payment_applications`, `subscription_events`, `subscription_notices`, `subscription_access_grants`, `subscription_retention_jobs`, `subscription_retention_events`, `subscription_adjustments`, `subscription_backup_jobs`, `import_runs`, `import_rows`, `stored_files`, `report_runs`, `report_exports`, `notifications`, `notification_preferences`, `notification_groups`, `notification_group_memberships`, `notification_deliveries`, `audit_events`, `security_alerts`, `security_alert_recipient_assignments`.

No todas estas entidades necesariamente necesitan FK salientes. La revisión debe distinguir entidad raíz/global, proyección, ledger, tabla de relación, agregado y referencia externa. Si no corresponde FK saliente, se registra N/A con motivo y se revisan igualmente las FK entrantes, claves candidatas y restricciones aplicables.

## 5. Diccionarios físicos: actualización del corte anterior

El manifiesto del 19/12 registraba cinco entidades sin referencia en los diccionarios físicos consultados en aquel corte. Se verificó que ahora cuentan con documentos específicos:

| Entidad(es) | Documento actual | Estado documental |
|---|---|---|
| `branch_settings` | `DICCIONARIO_FISICO_CONFIGURACION_SUCURSAL.md` | Ficha específica; columnas y cierre condicionados a configuración del comercio |
| `import_runs`, `import_rows` | `DICCIONARIO_FISICO_IMPORTACIONES.md` | Ficha específica de cabecera y filas; no DDL |
| `notification_preferences` | `DICCIONARIO_FISICO_PREFERENCIAS_NOTIFICACION.md` | Ficha específica; relaciones y campos aún pendientes |
| `security_alert_prevention_events` | `DICCIONARIO_FISICO_EVENTOS_PREVENCION_ALERTAS.md` | Ficha específica; FK/columnas candidatas pendientes |
| `currency_definitions` | `DICCIONARIO_FISICO_MONEDAS.md` | Ficha específica; PK natural vs. UUID pendiente |

La ficha `DICCIONARIO_FISICO_CONFIGURACION_COMERCIO.md` también desarrolla `business_settings`, previamente clasificada como cobertura agrupada. No se recalcula aquí el total global de encabezados específicos/agrupados: el manifiesto histórico contiene un corte anterior y requiere una pasada automatizada completa por los 202 nombres para actualizar esos subtotales sin errores de clasificación.

## 6. RLS: diferencia entre perfil, política y ejecución

El inventario físico/RLS conserva una entrada para cada una de las 202 entidades. La matriz de políticas RLS contiene 13 filas con entidad nombrada y 189 entidades siguen bajo reglas generales/de familia.

Esto no constituye un defecto de igualdad de inventarios, pero sí una brecha de especificación ejecutable. Antes de DDL debe generarse una matriz entidad × operación × principal que indique para cada tabla SELECT/INSERT/UPDATE/DELETE, `USING`, `WITH CHECK`, grants, funciones privilegiadas, alcance tenant/sucursal y pruebas positivas/negativas.

La existencia de perfiles documentales no prueba policies SQL, `FORCE ROW LEVEL SECURITY`, grants efectivos ni aislamiento con roles equivalentes a producción.

## 7. Conteos históricos y discrepancias

- La cifra 193 corresponde al inventario inicial auditado.
- El inventario pasó a 201 tras incorporaciones tipadas posteriores.
- Una entidad adicional del lote de transferencias elevó el total a 202.
- La cifra 200 que permanece en un párrafo de la matriz maestra describe un corte histórico de una revisión de archivos/informes; no es el total vigente.
- La cifra canónica actual es 202, confirmada por igualdad exacta entre matriz maestra e inventario RLS.

No se deben sobrescribir cifras históricas si describen correctamente el corte en que se emitió la revisión; se deben etiquetar como históricas y remitir al total vigente.

## 8. Pendientes para cierre relacional definitivo

1. Convertir las 39 menciones contextuales en filas individuales donde haya relaciones que requieran integridad referencial; documentar N/A justificado para las restantes.
2. Cotejar todas las columnas de cada FK con los diccionarios y claves candidatas de sus tablas padre; no completar columnas por inferencia.
3. Generar manifiesto de índices de soporte para cada FK, incluidas las FK compuestas y parciales.
4. Cerrar CHECK, XOR, EXCLUDE, unicidad parcial, triggers diferibles y reglas ON DELETE/UPDATE por entidad.
5. Formalizar las claves de moneda en `business_settings` y los demás dominios; mantener pendiente PK natural vs. surrogate de `currency_definitions`.
6. Completar matriz RLS entidad × operación × principal y grants.
7. Validar todas las constraints y policies contra DDL e introspección PostgreSQL cuando exista un entorno aislado.
8. Ejecutar pruebas de aislamiento, integridad, concurrencia, rollback, idempotencia y restauración antes de solicitar aprobación M06.

## 9. Límites

- La auditoría compara documentación del repositorio `naturalclaus75-byte/natural-gestion`, rama `main`.
- No se inspeccionó una base PostgreSQL conectada ni se ejecutaron consultas SQL.
- No se generaron migraciones ni se crearon tablas.
- Las FK candidatas de alertas y moneda siguen sujetas al cierre de columnas, claves e índices.
- No se declara que las 202 entidades tengan columnas/constraints completamente cerradas.
- M06 permanece bloqueado.

**Conclusión:** el inventario nominal de 202 entidades está reconciliado. La matriz central de relaciones ya cubre individualmente 163 entidades y mantiene 39 pendientes de fila individual o justificación N/A. El siguiente trabajo debe completar esas relaciones contextuales y cerrar las claves/índices/constraints, no agregar entidades por inferencia.


## Actualización de cobertura relacional — 20/12/2026 (lote identidad)

Se revisó `REVISION_FISICA_RELACIONAL_IDENTIDAD_TENANCY_GOBIERNO.md` y se incorporaron nueve filas individuales en la sección 17 de la matriz central: `users`, `businesses`, `permissions`, `business_recovery_cases`, `business_recovery_case_evidence`, `business_recovery_case_events`, `business_recovery_case_notifications`, `auth_sessions` y `registered_devices`.

La revisión distingue tres raíces con N/A saliente justificado (`users`, `businesses`, `permissions)) de seis entidades con relaciones salientes. N/A no significa que no existan referencias entrantes. Se preservan como bloqueantes la vinculación durable issuer/subject, el actor tipado de eventos de recuperación, los metadatos privados de almacenamiento y el cierre de índices/constraints.

**Cobertura actualizada:** 172 entidades con fila relacional individual, 30 con mención contextual sin fila propia y 0 sin referencia. Total inventario: 202. El conjunto nominal del inventario no cambia.

No se generó DDL, no se ejecutó PostgreSQL, no se crearon migraciones ni se certificaron RLS/GRANT. M06 continúa bloqueado.


## Actualización de cobertura relacional — lote catálogo/ventas/cuentas/Club — 20/12/2026

Se revisaron los contratos de unidades, cumplimiento de venta, reversos de ventas/cuentas corrientes y Club de Beneficios. Se incorporaron cuatro filas individuales en la sección 18 de la matriz central: `unit_definitions`, `sale_fulfillment_events`, `receivable_adjustments` y `loyalty_programs`.

La revisión registra `unit_definitions` como raíz global con relación entrante desde `units_of_measure`; no inventa su clave física. `sale_fulfillment_events` enlaza venta/renglón, actores membership y evidencia privada; `receivable_adjustments` enlaza cliente, obligación y reversión del mismo tenant; `loyalty_programs` pertenece al comercio y es compartido por sucursales.

**Cobertura actualizada:** 176 entidades con fila relacional individual, 26 con mención contextual sin fila propia y 0 sin referencia; total 202. Permanecen pendientes las columnas/índices exactos, constraints agregadas, RLS/GRANT y pruebas PostgreSQL.

No se generó DDL, no se ejecutó PostgreSQL ni se crearon migraciones. M06 continúa bloqueado.


## Actualización de cobertura relacional — lote SaaS y continuidad — 20/12/2026

Se revisó `REVISION_FISICA_RELACIONAL_SUSCRIPCIONES_FACTURACION_CONTINUIDAD.md` y se incorporaron trece filas individuales en la sección 19 de la matriz central: `subscription_plans`, `subscriptions`, `subscription_periods`, `subscription_invoices`, `subscription_payments`, `subscription_payment_applications`, `subscription_events`, `subscription_notices`, `subscription_access_grants`, `subscription_retention_jobs`, `subscription_retention_events`, `subscription_adjustments` y `subscription_backup_jobs`.

Se conserva la frontera del plano de control: G/H/G/X no equivale a tenant-owned; no se inventa un motor físico de jobs ni se duplica uno común; los backups dedicados siguen opcionales; pagos y contratos SaaS no se mezclan con ledgers comerciales.

**Cobertura actualizada:** 189 entidades con fila relacional individual, 13 con mención contextual sin fila propia y 0 sin referencia; total 202. Los bloqueos de proveedor de pago, identidad de proveedor, RPO/RTO, región, cifrado/custodia de claves y evidencia temporal offline permanecen abiertos.

No se generó DDL, no se ejecutó PostgreSQL ni se crearon migraciones. M06 continúa bloqueado.


## Cierre de cobertura nominal relacional — lote archivos, informes, importaciones, notificaciones y auditoría — 20/12/2026

Se revisaron `DICCIONARIO_FISICO_IMPORTACIONES.md`, `DICCIONARIO_FISICO_PREFERENCIAS_NOTIFICACION.md`, `REVISION_FISICA_RELACIONAL_ARCHIVOS_INFORMES_EXPORTACIONES.md` y `REVISION_FISICA_RELACIONAL_AUDITORIA_SEGURIDAD_ALERTAS_NOTIFICACIONES.md`. La sección 20 de la matriz central incorpora filas individuales para las trece entidades restantes: `import_runs`, `import_rows`, `stored_files`, `report_runs`, `report_exports`, `notifications`, `notification_preferences`, `notification_groups`, `notification_group_memberships`, `notification_deliveries`, `audit_events`, `security_alerts` y `security_alert_recipient_assignments`.

**Cobertura nominal:** 202/202 entidades con fila relacional individual; 0 contextuales pendientes; 0 sin referencia. Se distingue explícitamente N/A de raíces cuando corresponde, y se prohíben las referencias polimórficas libres como única integridad para actores, recursos, destinos o resultados de importación.

Este resultado cierra el inventario nominal de la matriz relacional, pero no las columnas/constraints/índices exactos ni la implementación. RLS/GRANT siguen documentales; storage, mensajería, antimalware, URL firmadas, identidad de principales de servicio y retención legal requieren cierre. No se generó DDL, no se ejecutó PostgreSQL ni se crearon migraciones. M06 continúa bloqueado.


## Verificación exacta final de cobertura nominal — 20/12/2026

La comprobación final comparó los primeros campos de todas las filas de tablas de `MATRIZ_RELACIONES_CLAVES_FORANEAS_RESTRICCIONES.md` contra los 202 nombres únicos de `MATRIZ_ENTIDADES_POSTGRESQL.md`. Resultado: **202/202 cubiertas, 0 faltantes y 0 entidades extra**. La matriz contiene además filas de reglas y tuplas FK no pertenecientes al inventario, excluidas de la comparación.

Esto certifica únicamente la cobertura nominal documental. No certifica que las columnas, claves, índices, constraints, políticas RLS o grants existan físicamente ni que las relaciones candidatas hayan superado pruebas PostgreSQL. M06 permanece bloqueado.


## Brecha RLS individualizada — 20/12/2026

El cotejo exacto de `MATRIZ_POLITICAS_RLS.md` contra las 202 entidades confirma 13 filas con entidad nombrada y 189 bajo reglas generales/de familia. La lista exhaustiva de esas 189, con los requisitos faltantes por SELECT/INSERT/UPDATE/DELETE, se documentó en `AUDITORIA_COBERTURA_RLS_202_ENTIDADES_2026-12-20.md`.

La cobertura relacional nominal 202/202 no debe confundirse con cierre RLS: las policies/grants siguen sin ejecución PostgreSQL. M06 continúa bloqueado.


## Avance de individualización RLS — lote identidad — 20/12/2026

La matriz RLS ahora contiene 33 entidades con filas individualizadas (antes 13), tras agregar 20 entidades de identidad/tenancy/recuperación. Las 169 entidades restantes siguen cubiertas por reglas generales/de familia y están enumeradas en `AUDITORIA_COBERTURA_RLS_202_ENTIDADES_2026-12-20.md`.

La tabla nueva describe intención por operación, no predicados SQL ni grants efectivos. No se ejecutó PostgreSQL. M06 permanece bloqueado.


## Avance de individualización RLS — lote catálogo/precios/costos — 20/12/2026

La matriz RLS ahora contiene 52 entidades con filas individualizadas (antes 33), tras agregar 19 entidades de catálogo, unidades, precios y costeo. Las 150 restantes siguen cubiertas por reglas generales/de familia y están enumeradas en `AUDITORIA_COBERTURA_RLS_202_ENTIDADES_2026-12-20.md`.

La tabla define intención por operación, no predicados SQL ni grants efectivos. No se ejecutó PostgreSQL. M06 permanece bloqueado.


## Avance de individualización RLS — lote inventario y transferencias — 20/12/2026

La matriz RLS contiene ahora 70 entidades con filas individualizadas (antes 52), tras agregar 18 entidades de inventario, reservas y transferencias. Las 132 restantes continúan bajo reglas generales/de familia y están enumeradas en `AUDITORIA_COBERTURA_RLS_202_ENTIDADES_2026-12-20.md`.

No se generaron policies SQL ni grants; no se ejecutó PostgreSQL. M06 permanece bloqueado.


## Avance de individualización RLS — lote cajas, fondos y conciliación — 20/12/2026

La matriz RLS contiene ahora 90 entidades con filas individualizadas (antes 70), tras agregar 20 entidades de cajas, fondos, arqueos y conciliación. Las 112 restantes continúan bajo reglas generales/de familia y están enumeradas en `AUDITORIA_COBERTURA_RLS_202_ENTIDADES_2026-12-20.md`.

No se generaron policies SQL ni grants; no se ejecutó PostgreSQL. M06 permanece bloqueado.


## Avance de individualización RLS — lote Club de Beneficios — 20/12/2026

La matriz RLS contiene ahora 101 entidades con filas individualizadas (antes 90), tras agregar las once entidades del Club de Beneficios. Las 101 restantes continúan bajo reglas generales/de familia y están enumeradas en `AUDITORIA_COBERTURA_RLS_202_ENTIDADES_2026-12-20.md`.

No se generaron policies SQL ni grants; no se ejecutó PostgreSQL. M06 permanece bloqueado.


## Avance de individualización RLS — lote catálogo público, pedidos y producción — 20/12/2026

La matriz RLS contiene ahora 120 entidades con filas individualizadas (antes 101), tras agregar 19 entidades de catálogo público, pedidos, entregas y producción. Las 82 restantes continúan bajo reglas generales/de familia y están enumeradas en `AUDITORIA_COBERTURA_RLS_202_ENTIDADES_2026-12-20.md`.

No se generaron policies SQL ni grants; no se ejecutó PostgreSQL. M06 permanece bloqueado.


## Avance de individualización RLS — lote compras, ventas y devoluciones — 20/12/2026

La matriz RLS contiene ahora 143 entidades con filas individualizadas (antes 120), tras agregar 23 entidades de compras, ventas, recepciones y devoluciones. Las 59 restantes continúan bajo reglas generales/de familia y están enumeradas en `AUDITORIA_COBERTURA_RLS_202_ENTIDADES_2026-12-20.md`.

No se generaron policies SQL ni grants; no se ejecutó PostgreSQL. M06 permanece bloqueado.


## Avance de individualización RLS — lote crédito, cuentas corrientes, pagos y gastos — 20/12/2026

La matriz RLS contiene ahora 167 entidades con filas individualizadas (antes 143), tras agregar 24 entidades de crédito, cuentas corrientes, pagos y gastos. Las 35 restantes continúan bajo reglas generales/de familia y están enumeradas en `AUDITORIA_COBERTURA_RLS_202_ENTIDADES_2026-12-20.md`.

No se generaron policies SQL ni grants; no se ejecutó PostgreSQL. M06 permanece bloqueado.


## Cierre nominal de individualización RLS — 20/12/2026

La matriz RLS alcanza 202 entidades con filas individualizadas; no quedan entidades cubiertas únicamente por reglas generales/de familia. La sección 15 incluye las 35 filas finales de SaaS, importaciones, archivos, informes, notificaciones, sincronización, alertas y monedas.

La cobertura es documental y por intención de operación. No hay policies SQL, grants, DDL ni pruebas PostgreSQL ejecutadas. M06 permanece bloqueado.
