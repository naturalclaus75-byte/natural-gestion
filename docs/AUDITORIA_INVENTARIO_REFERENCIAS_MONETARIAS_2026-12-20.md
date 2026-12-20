# Auditoría del inventario de referencias monetarias

**Fecha:** 20/12/2026  
**Estado:** auditoría documental preliminar; no es DDL, migración ni implementación.  
**Alcance:** referencias de moneda, importes y snapshots monetarios en catálogo/precios, ventas/cobros/créditos, costos de inventario, reversos y facturación SaaS.

## 1. Reglas vigentes
- currency_definitions es catálogo global (G), con code como clave candidata UNIQUE.
- business_settings.functional_currency_code es configuración tenant-scoped; ARS es el valor inicial para comercios argentinos. La FK a currency_definitions(code) está pendiente de formalización.
- En v1 cada comercio opera con una sola moneda funcional. No se admiten operaciones multimoneda dentro del comercio, conversiones ni diferencias de cambio.
- Los documentos y componentes comerciales/financieros deben conservar moneda e importes snapshot. La moneda debe coincidir con la funcional vigente al confirmar.
- Un cambio futuro de moneda funcional no reinterpreta ni reexpresa documentos, pagos, saldos o ledgers históricos.
- El redondeo comercial ARS a múltiplos de $0,50 con empates hacia arriba está confirmado para precios unitarios, renglones y totales. No equivale a aprobar redondeo interno de costos.
- No se debe fijar un NUMERIC universal: precisión interna, escala contabilizada y redondeo dependen del dominio.

## 2. Inventario documental explícito

| Entidad / dominio | Columnas o evidencia explícita | Moneda / alcance | Estado relacional |
|---|---|---|---|
| currency_definitions | code y metadatos de escala | Catálogo global | UNIQUE(code); fuente/versionado y PK definitiva pendientes |
| business_settings | functional_currency_code | Moneda funcional por comercio | FK a catálogo global requerida, aún no formalizada |
| product_prices, branch_product_prices | currency_code | Moneda funcional al publicar | Referencia global y validación transaccional descritas; formalización pendiente |
| Historiales de precios | currency_code | Conserva moneda histórica | Referencia global indicada; cotejar nombres exactos |
| sales | currency_code, currency_scale, importes de cabecera | Snapshot de moneda funcional | Campos definidos en diccionario de ventas; completar constraints/FK |
| sale_items | unit_price, unit_cost_snapshot, importes de línea | Moneda gobernada por venta según contrato | No duplicar moneda por línea sin justificación; formalizar herencia |
| receivables | original_amount, currency_code | Obligación derivada de venta | Saldo derivado de aplicaciones/créditos; completar igualdad/FK con venta |
| receivable_payments | amount, currency_code | Cobro posterior | Campos y regla de moneda documentados; completar FK |
| payment_components | amount | Distribución por medio | No inferir moneda propia; debe gobernar el pago/cobro padre |
| receivable_applications | amount | Aplicación/reversión | Signo deriva de application_kind; imponer igualdad de moneda entre pago y obligación |
| customer_credit_ledger | amount_delta, currency_code | Crédito monetario futuro, separado de caja y puntos | Coherencia tenant/cliente/moneda y fuente tipada |
| sale_returns | recognized_credit_amount, currency_code | Crédito futuro basado en snapshots de venta | Vínculo al origen descrito; reversos y acumulados requieren controles |
| sale_return_items | recognized_credit_amount | Importe aprobado por renglón | Moneda gobernada por cabecera; no inferir columna adicional |
| payment_promises | committed_amount, currency_code | Importe comprometido en moneda funcional | Validar igualdad con comercio y obligaciones asociadas |
| account_statement_exports | currency_code | Snapshot de estado de cuenta | Snapshot, no ledger autoritativo |
| sale_payment_components | amount, currency_code | Cobro recibido al confirmar venta | Claves y fuente tipada descritas; conciliar con venta y fondos |
| sale_reversal_refund_components | amount, currency_code | Reintegro de cobro original | FK compuestas/XOR de origen descritas; validar moneda y acumulado |
| supplier_payment_reversals | currency_code en clave candidata de matriz | Moneda del pago original | Relación compuesta descrita; cotejar diccionario físico |
| supplier_payment_reversal_components | currency_code en clave candidata de matriz | Moneda del componente original | Coincidencia y suma acumulada descritas; cotejar columnas |
| supplier_credit_ledger | currency_code en referencia de fuente de reversión | Crédito a favor del comercio | FK compuesta de reversión documentada; completar otras fuentes |
| subscription_periods | Requisito conceptual de precio/moneda snapshot | Plano de control SaaS | No afirmar nombre físico de columna sin diccionario |
| Facturas/pagos/aplicaciones SaaS | Moneda e importes snapshot descritos | Factura y pago deben coincidir en v1 | Reglas descritas; cotejar columnas y FK físicas |
| product_cost_events | unit_cost, value_delta | Moneda histórica no identificada inequívocamente | Bloqueante: no hay currency_code ni referencia inmutable demostrada |
| negative_stock_cost_layers | provisional_unit_cost, original_provisional_value | Moneda histórica no identificada inequívocamente | Bloqueante: no hay currency_code ni referencia inmutable demostrada |
| product_branch_cost_state | current_unit_cost, last_valid_average_cost y valores de inventario | Proyección por sucursal/producto | Depende de cerrar moneda de eventos y transición de costeo |

## 3. Distinciones necesarias
1. amount, unit_cost, value_delta, tax_amount y total_amount son magnitudes monetarias en sus diccionarios, pero no todos tienen currency_code propio.
2. En ventas, pagos y obligaciones, la moneda de cabecera puede gobernar renglones y aplicaciones. No duplicar currency_code en tablas hijas sin una necesidad de snapshot independiente.
3. Componentes de pago por medio no implican multimoneda: deben sumar el pago y heredar su moneda.
4. El crédito de cliente es saldo monetario para compras futuras, no efectivo en caja; puntos Club pertenecen a otro ledger.
5. Costos de inventario no son intercambiables con precios comerciales, créditos de devolución ni importes de venta.
6. subscription_periods y otros artefactos SaaS tienen requisitos de moneda snapshot, pero la matriz no siempre demuestra el nombre físico de la columna.

## 4. Hallazgos y brechas bloqueantes
- **Costos históricos:** definir moneda snapshot o referencia inmutable a la versión de moneda funcional en product_cost_events y negative_stock_cost_layers. La elección entre código directo y referencia versionada sigue abierta.
- **Cambio de moneda funcional:** falta procedimiento para saldos abiertos, caja, créditos, cuentas corrientes, compras abiertas, precios vigentes, stock/capas negativas y documentos en tránsito. La no reexpresión histórica sí está confirmada.
- **FK exactas:** formalizar la FK de business_settings.functional_currency_code y completar FK de cada currency_code, claves candidatas e índices del lado hijo.
- **Facturación SaaS:** se exige moneda compatible entre factura, pago y aplicación; falta cotejar columnas y constraints físicas. Aplicaciones entre monedas quedan prohibidas hasta política explícita.
- **Compras, caja, fondos y gastos:** la matriz enumera estos dominios, pero no se recuperó en esta revisión un diccionario físico específico con nombres de columna. No se certifica cobertura completa.

## 5. No resolver por inferencia
- No aprobar fórmulas de value_delta, valuación de devoluciones, ajustes, tránsito, transferencia entrante contra stock negativo ni transición last_cost/weighted_average.
- No fijar precisión final ni NUMERIC(p,s) global para eventos/capas.
- No suponer moneda de un importe solo por el nombre de la entidad o porque hoy el comercio use ARS.
- No asumir que una FK existe solo porque una relación se describa en prosa.

## 6. Recomendaciones para el cierre físico (no aprobaciones)
1. Mantener matriz única por entidad/columna: tipo de importe, moneda gobernante, origen del snapshot, momento de captura, FK a catálogo/cabecera, inmutabilidad y regla de cambio funcional.
2. En documentos con moneda de cabecera, formalizar herencia a renglones, componentes, aplicaciones y ledgers derivados; evitar columnas redundantes.
3. Para costos, decidir primero el modelo de snapshot histórico; después aprobar precisión, escala, signo y redondeo por evento.
4. Completar diccionarios físicos de compras/proveedores/pagos, caja/fondos/cuentas corrientes, gastos y facturación SaaS antes de declarar inventario exhaustivo.
5. Añadir pruebas negativas para moneda incompatible, moneda inexistente/deshabilitada, modificación de catálogo con historia, cambio funcional y reversos acumulados; agregar pruebas concurrentes donde haya sumas.

## 7. Pruebas propuestas
- Rechazar functional_currency_code inexistente o deshabilitado.
- Rechazar publicación de precio con moneda distinta de la funcional vigente.
- Rechazar venta, compra, pago, aplicación o movimiento de fondos en moneda distinta de la funcional v1.
- Rechazar aplicación SaaS entre factura y pago con monedas distintas.
- Confirmar que snapshots históricos no cambian al modificar catálogo o moneda funcional.
- Confirmar que moneda referenciada no se elimina ni cambia de código.
- Confirmar que renglones/componentes heredan moneda correcta de cabecera.
- Confirmar que eventos/capas de costo no se interpretan hasta tener moneda histórica inequívoca.
- Probar reversiones parciales concurrentes para impedir que el acumulado supere el original.

## 8. Dictamen
El inventario queda **parcialmente trazado**, no exhaustivo. Se identifican referencias explícitas en precios, ventas/cobros/créditos, devoluciones/reintegros y reversos de pagos a proveedores; también requisitos conceptuales en facturación SaaS. Permanecen sin cotejo físico suficiente compras/caja/fondos/gastos y faltan FK exactas en varios dominios. La brecha de moneda histórica de costos es crítica.

Este documento no modifica fórmulas contables, no crea DDL, no ejecuta SQL ni valida PostgreSQL. **M06 permanece bloqueado.**