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
## 9. Ampliación del cotejo: compras, proveedor, caja y fondos

Se recuperaron los diccionarios físicos que faltaban en el primer corte. Esta sección sustituye la observación anterior de que no se había recuperado un diccionario específico de compras/caja: esos diccionarios sí existen y permiten un inventario más preciso.

### 9.1 Compras y proveedores

| Entidad | Campos monetarios/moneda expresamente definidos | Observación |
|---|---|---|
| purchases | currency_code CHAR(3), exchange_rate_snapshot NUMERIC(20,8) nullable, subtotal_amount, discount_amount, tax_amount, other_charges_amount, total_amount NUMERIC(24,6) | La tasa solo contempla registro externo expresado en otra moneda; no habilita multimoneda funcional en v1. Documento conserva snapshots. |
| purchase_items | unit_cost_document NUMERIC(20,6), unit_cost_base_snapshot NUMERIC(20,6), discount_amount, tax_amount, line_total | La moneda es la de la compra; no se declara currency_code propio por renglón. |
| purchase_receipt_items | unit_cost_base_snapshot NUMERIC(20,6) | Snapshot de costo de adquisición por unidad base; deriva de renglón/documento y cargos capitalizables aprobados. No se declara moneda propia en el detalle. |
| purchase_returns / purchase_return_items | unit_cost_origin_snapshot NUMERIC(20,6), quantity_returned_base | Conserva costo original para trazabilidad; moneda gobierna la compra/obligación, pero la valuación monetaria de devolución sigue pendiente. |
| payables | currency_code CHAR(3), original_amount NUMERIC(24,6) | Obligación inmutable derivada del documento financiero; clave candidata incluye proveedor y moneda. |
| supplier_payments | currency_code CHAR(3), total_amount NUMERIC(24,6) | Pago independiente, puede aplicarse a varias obligaciones del mismo proveedor. |
| supplier_payment_components | amount NUMERIC(24,6), currency_code CHAR(3) | Moneda debe coincidir con pago; la revisión advierte que requiere constraint trigger diferible o validación equivalente al COMMIT, no queda demostrada por FK actual. |
| payable_applications | amount NUMERIC(24,6), currency_code CHAR(3) | Fuente y obligación deben coincidir en proveedor y moneda; aplicaciones y reversos acumulados requieren control transaccional. |
| supplier_credit_ledger | amount_delta NUMERIC(24,6), currency_code CHAR(3) | Crédito/anticipo del mismo proveedor; signo deriva de tipo de evento. |
| supplier_payment_reversals / components | currency_code en clave candidata; importes de reversión por componente | Misma moneda que pago y componente original; acumulado de modalidades no puede superar componente original. |
| acquisition_cost_allocations | Importe de asignación en el contrato de costos | No crea segundo pago ni egreso; capitalización sigue pendiente y no debe presumirse moneda independiente de la fuente. |

**Conclusión de compras:** el dominio está sustancialmente especificado a nivel documental para moneda de compra, obligación, pago, componentes, aplicaciones y crédito. Sigue pendiente la decisión contable sobre capitalización de cargos, devolución a proveedor y costo de inventario; además deben formalizarse constraints agregadas y probarse. El campo exchange_rate_snapshot es una excepción informativa para datos externos, no una política de conversión de saldos.

### 9.2 Caja, fondos y arqueos

| Entidad | Campos monetarios/moneda expresamente definidos | Observación |
|---|---|---|
| cash_sessions | opening_amount, closing_amount_declared, currency_code | Moneda snapshot de sesión; debe ser la funcional del comercio. |
| cash_movements | amount, currency_code | Ledger de efectivo; cada movimiento tiene fuente tipada y dirección in/out. Saldo derivado, no editable. |
| cash_count_items | counted_amount, theoretical_amount, difference_amount, currency_code | Importes por medio/denominación; compatibilidad con medio y moneda de sucursal. |
| cash_count_adjustments | adjustment_amount_signed, currency_code | Ajuste de diferencia; publicación genera un único movimiento de caja. |
| internal_cash_transfers | amount, currency_code | Transferencia entre cajas; despacho/recepción parcial y diferencia por eventos. |
| fund_accounts | currency_code, opening_balance_snapshot | Cuenta de fondos con moneda y saldo inicial snapshot; alcance comercio/sucursal. |
| fund_movements | amount, currency_code | Ledger de fondos, con estados pending/confirmed/reversed y fuente tipada. |
| fund_transfers | amount, currency_code | Cuentas distintas del mismo comercio y moneda funcional; débito/crédito vinculados. |
| cash_fund_transfers | amount, currency_code | Movimiento entre efectivo y fondos; no altera ventas, cobros, pagos ni gastos. |
| settlements | gross_amount, commission_amount, withholding_amount, adjustment_amount, net_amount, currency_code | Conciliación de liquidación del operador; neto debe conciliar con componentes y ajustes. |
| settlement_items | gross_amount | Hereda moneda de settlement; fuente tipada de componente de cobro cliente o pago proveedor. |
| settlement_adjustments | amount, currency_code | Ajuste ligado a liquidación; fund_movements referencia el ajuste como fuente. |
| expense_payment_components | amount, currency_code | Componentes multimedio de pago de gasto; suman exactamente pago. |

El diccionario de cajas/fondos también confirma que cash_movements y fund_movements son ledgers separados, con referencia unidireccional al componente fuente; no debe existir doble efecto por el mismo componente. La revisión relacional exige misma empresa, sucursal cuando corresponda y moneda funcional. Los saldos se derivan de ledgers y partidas pendientes.

### 9.3 Gastos: límite del detalle recuperado

El diccionario de cajas/fondos especifica expense_payment_components con amount y currency_code, expense_payments como hechos de pago, expenses como documento y expense_allocations como distribución. Sin embargo, no se ha cotejado en esta etapa un diccionario independiente completo de expenses/expense_payments: no se declara inventario exhaustivo de sus columnas, moneda de cabecera, impuestos, saldo pendiente ni reglas de reconocimiento. La revisión de compras indica además que la capitalización de gastos de adquisición no es automática y sigue pendiente.

### 9.4 Facturación SaaS de plataforma

El diccionario físico SaaS confirma los conceptos siguientes, pero no aporta en las secciones revisadas un esquema columna-por-columna con nombres y tipos SQL completos:
- subscription_periods: precio, moneda, periodicidad y prestaciones snapshot.
- subscription_invoices: base/impuestos cuando correspondan, total, moneda, fechas, estado y snapshot.
- subscription_payments: importe/moneda, fecha, canal/proveedor, referencia externa y estado de confirmación.
- subscription_payment_applications: importe aplicado y moneda; un pago puede quedar parcialmente no aplicado.
- subscription_adjustments: moneda e importe si se habilitan créditos/descuentos/notas.

Estas entidades son G/H de plataforma, no ledgers financieros del comercio ni tablas sujetas a RLS tenant genérica. En v1 no se aplican pagos entre monedas distintas; no se convierte silenciosamente. El proveedor de pago, reembolsos/contracargos y política de conversión siguen pendientes.

## 10. Dictamen actualizado

Con los diccionarios físicos recuperados, el dominio de compras/proveedores/pagos y el de caja/fondos/liquidaciones ya tienen columnas monetarias identificables en la documentación. El primer corte subestimó esa cobertura porque no había recuperado esos archivos; queda corregido aquí. La brecha residual se concentra en: (a) diccionario integral de gastos y columnas de cabecera, (b) definición física columna-por-columna del SaaS de plataforma, (c) constraints/FK monetarias que aún se describen como validación transaccional o trigger, y (d) moneda histórica de eventos/capas de costo. Por lo tanto el inventario global sigue siendo parcial, pero compras y caja/fondos dejan de figurar como dominios sin diccionario físico.

Esta ampliación es documental. No se modificaron fórmulas contables, no se creó DDL, no se ejecutó SQL ni se validó PostgreSQL. M06 continúa bloqueado.

## 11. Cierre documental del dominio de gastos — 20/12/2026

Se realizó un cotejo específico de `expenses`, `expense_payments`, `expense_payment_components` y `expense_allocations` contra la matriz maestra, matriz relacional, diccionario de caja/fondos, revisión relacional de caja/fondos, compras/proveedores y contratos de integridad agregada.

La revisión confirma reglas parciales de pagos, componentes multimedio, saldo pendiente derivado y asignaciones a costos. No se encontró `docs/DICCIONARIO_FISICO_GASTOS.md`; tampoco hay definición columna-por-columna suficiente de cabeceras, importes, impuestos, moneda de gasto, pagos, reversos y asignaciones. El componente `expense_payment_components` sí tiene campos explícitos, pero existe una discrepancia documental entre `component_sequence` y el índice descrito con `component_number`, que debe resolverse antes del DDL.

Se creó [Auditoría física de gastos, pagos y asignaciones](AUDITORIA_FISICA_GASTOS_PAGOS_ASIGNACIONES_2026-12-20.md), que clasifica evidencia, brechas, reglas de no duplicación, relación con costos de adquisición, pruebas propuestas y secuencia de cierre. No se inventó un diccionario definitivo ni se aprobaron impuestos, política de capitalización, fórmulas ni moneda de cabecera.

**Dictamen:** gastos está parcialmente modelado, pero físicamente incompleto. El inventario monetario global sigue siendo parcial; la brecha de gastos queda ahora caracterizada con precisión. No hay DDL ni ejecución PostgreSQL; M06 continúa bloqueado.

## 12. Cotejo físico monetario de facturación SaaS — 20/12/2026

Se revisaron el diccionario físico SaaS, la revisión relacional, la matriz de entidades, la matriz de relaciones, RLS y el diccionario global de monedas. La separación del plano de control está definida, al igual que snapshots de precio, factura inmutable, pagos idempotentes, aplicaciones limitadas por pago/saldo, prohibición de conversión silenciosa y separación de los ledgers tenant.

Sin embargo, el diccionario SaaS no declara columnas SQL monetarias con nombre/tipo para subscription_plans/versiones, subscription_periods, subscription_invoices, subscription_payments, subscription_payment_applications ni subscription_adjustments. Los importes y la moneda están descritos conceptualmente, no como inventario físico completo. Tampoco están definidos precisión, escala y redondeo de facturación SaaS.

Se creó [Auditoría física monetaria de suscripciones y facturación SaaS](AUDITORIA_FISICA_MONETARIA_SUSCRIPCIONES_SAAS_2026-12-20.md), con inventario por entidad, reglas vigentes, relaciones por materializar, riesgos, pruebas propuestas y secuencia de cierre. Se destaca que la moneda funcional del tenant no debe extrapolarse al plano de control de la plataforma; la moneda de facturación SaaS debe definirse explícitamente.

**Dictamen:** la estructura monetaria SaaS sigue físicamente incompleta. No se inventaron nombres de columnas ni tipos SQL, no se generó DDL ni se ejecutó PostgreSQL. M06 continúa bloqueado.

## 13. Consolidación global de cobertura monetaria — 20/12/2026

Se cotejaron conjuntamente este inventario, el diccionario global de monedas, el diccionario de catálogo/precios/costos, las matrices de entidades/relaciones/RLS y las revisiones de costos, compras/proveedores, caja/fondos, gastos y facturación SaaS.

La cobertura se clasifica por dominio: catálogo de monedas (preliminar transversal); precios/listas (inventario físico documental amplio); ventas/cobros/crédito y costos (contrato parcial con cierres de integridad y moneda histórica pendientes); compras/proveedores y caja/fondos/liquidaciones (campos monetarios identificados, pero constraints agregadas, reversos y pruebas aún abiertos); gastos (físicamente incompleto); SaaS (requisitos conceptuales sin columnas monetarias SQL completas).

Se creó [Matriz de cobertura monetaria global](MATRIZ_COBERTURA_MONETARIA_GLOBAL_2026-12-20.md), que detalla clases de cobertura, moneda gobernante, snapshots, relaciones, controles, RLS, concurrencia, evidencia de pruebas y secuencia de cierre. La matriz distingue inventario documental amplio de autorización de DDL: ningún dominio queda certificado para despliegue.

**Dictamen actualizado:** el inventario monetario global continúa parcial. No se debe fijar NUMERIC universal, inferir moneda histórica de costos ni derivar la moneda SaaS de la moneda tenant. Gastos y SaaS requieren completar sus diccionarios físicos; los demás dominios necesitan cotejo final de constraints, RLS, locks y pruebas PostgreSQL.

No se generó DDL ni migración, no se ejecutó SQL ni PostgreSQL y no se habilitó M06.
