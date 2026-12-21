# Diccionario físico — cajas, fondos, arqueos y liquidaciones

**Estado:** especificación física preliminar; requiere revisión de integración y aprobación antes del DDL.  
**Alcance:** cajas por sucursal, sesiones, movimientos de efectivo, arqueos, diferencias, transferencias físicas entre cajas, cuentas de fondos, movimientos bancarios/electrónicos, gastos y pagos, liquidaciones de operadores y cierres offline.

**Fuera de alcance:** conexión bancaria automática, iniciación de transferencias bancarias, procesamiento directo de tarjetas, integración concreta con adquirentes, contabilidad de doble partida completa, ARCA y DDL ejecutable.

## 1. Principios y separación de procesos

1. Una caja física pertenece a una única sucursal. Una sesión abierta pertenece a una caja y no puede coexistir con otra sesión abierta de esa caja, aunque se utilicen dispositivos diferentes.
2. La apertura requiere validación online y confirmación del servidor. La operación offline solo puede continuar sobre una sesión ya abierta y confirmada.
3. El cierre puede capturarse offline, pero queda pendiente de sincronización/procesamiento. No se abre otra sesión en esa caja hasta procesar el cierre anterior.
4. Efectivo físico, cuentas bancarias y fondos pendientes de acreditación son saldos distintos; no se suman ni trasladan automáticamente.
5. Los movimientos confirmados son append-only. Los errores se corrigen con movimientos compensatorios autorizados, nunca editando o borrando el original.
6. Venta, cobro, pago a proveedor, pago de gasto, movimiento manual, transferencia física y liquidación son hechos distintos aunque estén relacionados.
7. Cada componente financiero genera como máximo un efecto de caja o de fondos por concepto y referencia. No se duplica el efecto en cabecera y detalle.
8. Los saldos se derivan de ledgers; no se almacenan como importes editables autoritativos.
9. Las operaciones conservan sucursal de origen y destino. Un informe consolidado no fusiona cajas ni concede permiso de movimiento entre sucursales.
10. Los movimientos de caja/fondos no alteran ventas, compras, obligaciones, créditos ni aplicaciones de esos dominios.
11. Las devoluciones de venta generan crédito al cliente, no salida de caja, según el diccionario de ventas.
12. Movimientos manuales, gastos, pagos a proveedores, transferencias, arqueos de control, liquidaciones y reaperturas no se encolan offline en Android v1. Sí pueden sincronizarse ventas/cobros offline sobre sesión abierta, según el diccionario de ventas.

## 2. Convenciones y claves

- Todas las entidades incluyen business_id; las entidades operativas incluyen branch_id y referencias de caja/sesión/cuenta cuando corresponda.
- FK compuestas garantizan coincidencia de comercio, sucursal, caja, sesión, cuenta y documento fuente.
- Importes NUMERIC de precisión suficiente, nunca FLOAT/DOUBLE; moneda funcional y código de moneda como snapshot.
- En v1 cada comercio opera con una moneda funcional; ARS es valor inicial para comercios argentinos. Se respetan las reglas de redondeo ya definidas.
- Timestamps de servidor en TIMESTAMPTZ. Hora declarada del dispositivo se conserva separadamente para operaciones offline.
- Cada comando mutante usa idempotency_key con unicidad por comercio y tipo de operación.
- Números visibles se asignan en servidor por sucursal y tipo documental; no se reutilizan.
- Las referencias a origen son FK concretas. No se admiten referencias polimórficas sin integridad referencial verificable.
- Configuraciones y borradores son editables según permisos/estado; movimientos confirmados, cierres y eventos son inmutables.

## 3. Cajas físicas — cash_registers

**Ámbito:** B. Una caja pertenece a una sucursal.

Campos mínimos: id, business_id, branch_id, code, name, status (active/inactive), description, created_at/by, updated_at/by, deactivated_at/by y deactivation_reason.

Reglas:
- UNIQUE(business_id, branch_id, code).
- Sucursal y comercio deben coincidir.
- No se elimina físicamente una caja con sesiones o movimientos.
- Una caja inactiva no admite nuevas sesiones, pero conserva consulta histórica.
- No se desactiva con una sesión abierta o cierre pendiente sin resolver.
- Consultar una caja no implica permiso de abrir, mover fondos, arquear, cerrar o reabrir.

## 4. Sesiones de caja — cash_sessions

**Ámbito:** B/H.

Campos mínimos: id, business_id, branch_id, cash_register_id, session_number BIGINT, status, opened_at_server, opened_by_membership_id, opening_amount, currency_code, opening_note, opening_device_id, closed_at_server nullable, close_processed_at nullable, closing_amount_declared nullable, closing_note nullable, closed_by_membership_id nullable, last_local_sequence_at_close nullable, created_at.

Estados conceptuales:
- open: apertura confirmada por servidor.
- close_pending_sync: cierre capturado localmente, no procesado por servidor.
- closed: cierre procesado.
- reconciliation_required: conflicto o diferencia que requiere revisión y bloquea nueva sesión.
- reopened_exception: fase operativa posterior a reapertura autorizada; el cierre anterior permanece histórico.

Restricciones y reglas:
- UNIQUE(business_id, cash_register_id, session_number).
- Una sola sesión no finalizada por caja mediante índice único parcial o bloqueo transaccional. Incluye open, close_pending_sync y cierres no procesados.
- Apertura online, hora de servidor, caja/sucursal/usuario y monto inicial explícito; puede ser cero.
- El monto inicial es fondo de apertura/arrastre documentado, no venta ni ingreso operativo.
- No se abre sesión nueva hasta procesar el cierre anterior y resolver bloqueos.
- Una sesión cerrada no se edita; reapertura excepcional se registra como evento independiente.

## 5. Eventos de sesión — cash_session_events

**Ámbito:** H/T, append-only.

Campos: id, business_id, branch_id, cash_session_id, event_type, event_at_server, actor_membership_id nullable para workers, device_id nullable, local_sequence nullable, reason, metadata mínima, correlation_id, idempotency_key, created_at.

Eventos: opened, close_requested, close_received, close_processed, reconciliation_required, reopened, reopen_rejected, close_reconciled.

Reglas:
- Cada transición válida genera evento.
- La cabecera/proyección no puede omitir el historial.
- Reapertura requiere permiso especial, motivo, referencia al cierre previo y aprobación independiente cuando la política lo exija.
- Eventos no se actualizan ni eliminan.

## 6. Movimientos de efectivo — cash_movements

**Ámbito:** B/H, ledger append-only del efectivo físico.

Campos: id, business_id, branch_id, cash_register_id, cash_session_id, movement_number BIGINT, movement_type, direction (in/out), amount, currency_code, occurred_at_server, created_by_membership_id, description, reason_code, payment_method_id nullable, FK fuente concreta nullable (payment_component_id, sale_payment_component_id, supplier_payment_component_id, sale_reversal_refund_component_id, supplier_payment_reversal_component_id, expense_payment_component_id, internal_cash_transfer_event_id, cash_fund_transfer_id, cash_count_adjustment_id, reversal_of_cash_movement_id), device_id/local_sequence/occurred_at_device nullable, idempotency_key, created_at.

Tipos: opening_float, customer_collection, customer_sale_payment, customer_sale_refund, supplier_payment, supplier_payment_refund, expense_payment, manual_income, manual_withdrawal, transfer_dispatch, transfer_receipt, reversal, cash_count_adjustment.

Reglas:
- amount > 0; direction debe ser coherente con tipo.
- CHECK por `movement_type` exige la fuente tipada correspondiente; fuentes mutuamente excluyentes. UNIQUE parcial por fuente y etapa impide doble contabilización. Transferencias parciales se identifican por evento/etapa, no solo por cabecera.
- FK compuesta `(business_id,branch_id,cash_register_id,cash_session_id)` a sesión de la misma caja/sucursal; FK a sucursal, membresía y dispositivo; cada FK fuente tipada incluye `business_id` y sucursal cuando el origen es B.
- Cada componente de cobro/pago en efectivo genera exactamente un movimiento. No se genera otro movimiento por la cabecera del documento.
- La referencia canónica es unidireccional: `cash_movements` referencia al componente fuente (`payment_component_id`, `sale_payment_component_id`, `supplier_payment_component_id`, `sale_reversal_refund_component_id`, `supplier_payment_reversal_component_id` o `expense_payment_component_id`). Los componentes no almacenan una FK inversa al movimiento.
- FK fuente única: un componente no puede crear dos movimientos para el mismo efecto.
- Cada FK fuente tiene índice único parcial por comercio para impedir dos movimientos de efectivo del mismo componente. La transacción de dominio impide que el mismo componente genere también un movimiento de fondos.
- Un medio bancario, tarjeta o billetera no incrementa el efectivo físico.
- Los movimientos automáticos requieren sesión válida y abierta en la sucursal receptora/pagadora.
- Movimientos manuales exigen permiso, motivo, actor y evidencia cuando corresponda; umbrales pueden requerir aprobación independiente.
- No se registran movimientos directos en sesión cerrada. Las correcciones posteriores son compensatorias y autorizadas.
- Un movimiento confirmado no se edita ni elimina.
- Saldo teórico = fondo inicial + entradas - salidas confirmadas no revertidas.

## 7. Ingresos y retiros manuales

No se crea una segunda entidad financiera: se registran en cash_movements con tipo manual_income/manual_withdrawal.

Campos/condiciones obligatorios: reason_code, descripción, actor, fecha servidor, sucursal/caja/sesión, idempotency_key y aprobación si corresponde. Puede vincularse evidencia documental.

- Ingreso manual no se clasifica automáticamente como venta, cobro, anticipo o crédito.
- Retiro manual no se clasifica automáticamente como gasto ni pago a proveedor.
- Si existe operación fuente (pago, gasto, transferencia), se vincula al documento/componente correspondiente y no se duplica como movimiento manual.
- No se altera cuenta corriente de clientes/proveedores con movimientos manuales.

## 8. Arqueos — cash_counts y cash_count_items

### 8.1 Cabecera — cash_counts

**Ámbito:** B/H. Campos: id, business_id, branch_id, cash_register_id, cash_session_id, count_number, status (draft/submitted/reviewed/closed/voided_by_reversal), count_type (interim/closing/surprise), started_at, submitted_at, reviewed_at, closed_at, counted_by_membership_id, reviewed_by_membership_id nullable, theoretical_total_snapshot, declared_total, difference_total, note, idempotency_key, created_at.

Reglas:
- Un arqueo pertenece a una sesión/caja de la misma sucursal.
- Puede ser intermedio, de cierre o sorpresivo.
- El arqueo intermedio no cierra sesión ni modifica saldos.
- Al enviarse, los valores declarados quedan fijados. La revisión no los reescribe.
- El arqueo cerrado es inmutable; corrección mediante nuevo arqueo o ajuste compensatorio.
- El arqueo de cierre queda vinculado al snapshot de cierre de sesión.

### 8.2 Detalle — cash_count_items

Campos: id, business_id, branch_id, cash_count_id, payment_method_id nullable, currency_code, denomination nullable, quantity nullable, counted_amount, theoretical_amount, difference_amount, count_method (denomination_breakdown/declared_total/device_or_terminal_report), note, created_at.

Reglas:
- Para desglose por denominación, denomination y quantity son obligatorios y counted_amount equivale al producto.
- Si se declara un total sin desglose, se identifica el método.
- El teórico se obtiene del ledger al corte del arqueo, no de un campo editable.
- La suma de detalles debe coincidir con total declarado.
- El conteo por sí solo no crea ingreso ni egreso.

## 9. Diferencias y ajustes de arqueo

### Registro de aprobación — cash_count_adjustments

**Ámbito:** B/H, registro inmutable de una decisión de regularización.

Campos: id, business_id, branch_id, cash_count_id, adjustment_amount_signed, currency_code, status (requested/approved/rejected/posted/cancelled_by_reversal), reason, requested_by_membership_id, approved_by_membership_id nullable, requested_at, approved_at nullable, idempotency_key, created_at.

Reglas:
- El ajuste referencia un arqueo cerrado/revisado y no modifica sus valores.
- El signo y el importe deben corresponder a la diferencia que se autoriza; no puede exceder el saldo de diferencia aún no regularizado.
- La aprobación requiere permiso específico y, cuando aplique, actor distinto del solicitante.
- La publicación genera un único `cash_movements` tipo `cash_count_adjustment` que referencia el ajuste como fuente. La unicidad se impone en el ledger; el ajuste no guarda FK inversa.
- Rechazo/cancelación no genera movimiento. Corrección posterior requiere reversión compensatoria y nuevo ajuste.
- El registro de ajuste no puede modificarse ni eliminarse después de solicitado; los cambios de estado se registran como eventos o transiciones auditadas.

- Diferencia = contado menos teórico; positiva es sobrante, negativa es faltante.
- Toda diferencia se registra aunque sea informativa.
- Umbrales de revisión/aprobación son configurables; ninguna tolerancia elimina la diferencia del historial.
- La diferencia no modifica automáticamente el ledger.
- Una regularización aprobada crea cash_movements tipo cash_count_adjustment, con referencia única al arqueo/diferencia, motivo, actor y aprobador.
- El ajuste no altera arqueo ni importes originales.
- Diferencias no regularizadas permanecen como incidencias abiertas.
- Reabrir una sesión no equivale a aprobar un ajuste.

## 10. Transferencias físicas entre cajas — internal_cash_transfers

**Ámbito:** B/H. La transferencia física exige despacho y recepción separados.

Cabecera: id, business_id, source_branch_id, source_cash_register_id, source_cash_session_id, destination_branch_id, destination_cash_register_id, transfer_number, amount, currency_code, status (draft/dispatched/partially_received/received/discrepancy/cancelled_before_dispatch), requested_by, dispatched_by nullable, received_by nullable, requested_at, dispatched_at nullable, received_at nullable, reason, note, idempotency_key.

Eventos append-only — internal_cash_transfer_events: id, business_id, internal_cash_transfer_id, event_type (created/approved/dispatched/receipt_recorded/discrepancy_reported/resolved/cancelled), event_at_server, actor_membership_id, amount, reason, evidence_reference, idempotency_key.

Reglas:
- Origen/destino son cajas distintas del mismo comercio; pueden ser de sucursales distintas.
- Ambas cajas activas; despacho exige sesión abierta en origen.
- Despacho genera salida en origen y saldo en tránsito; no genera entrada en destino.
- Recepción genera entrada por importe efectivamente recibido; nunca supera lo despachado menos recepciones anteriores.
- Diferencias quedan en tránsito hasta resolución explícita, no se cierran por tiempo.
- Recepción puede ser parcial y repetida, cada evento idempotente.
- Transferencia no está recibida por el mero despacho ni por una confirmación que sustituya el control de recepción.
- Cierre exige recepción completa o resolución autorizada de diferencia, con evidencia/responsable.
- No se permiten transferencias entre comercios.
- cash_movements registra una salida al despacho y una o más entradas de recepción, vinculadas al encabezado; no se duplica por reintentos.

## 11. Cuentas de fondos — fund_accounts

**Ámbito:** T/B con alcance explícito.

Tipos: bank_account, payment_operator, wallet, cash_clearing, other_financial.

Campos: id, business_id, account_scope (business/branch), branch_id nullable con CHECK, account_type, code, name, provider_name nullable, masked_reference nullable, currency_code, status, is_reconciliation_required, opening_balance_snapshot, opening_balance_date, created_at/by, external_account_reference nullable, closed_at/by nullable, closure_reason nullable.

Reglas:
- Cuenta business puede ser utilizada por sucursales autorizadas; cuenta branch solo desde su sucursal.
- CHECK conjunto: `account_scope='business'` exige `branch_id IS NULL`; `account_scope='branch'` exige `branch_id IS NOT NULL` y FK a `branches(business_id,id)`. No depender de NULL en una FK compuesta para validar el alcance.
- No se guardan credenciales, tokens ni claves secretas.
- Cuenta cerrada conserva historia y no recibe movimientos nuevos.
- Saldo derivado de fund_movements y partidas pendientes identificadas; saldo inicial es snapshot documentado.
- Efectivo físico de caja no se registra como fund_account duplicada.
- Cuenta de operador no implica que el dinero esté acreditado en banco.

## 12. Movimientos de fondos — fund_movements

**Ámbito:** B/H o T/H según cuenta. Ledger append-only bancario/electrónico.

Campos: id, business_id, branch_id nullable según alcance, fund_account_id, movement_number, movement_type, direction, amount, currency_code, occurred_at_server, created_by_membership_id, description, external_reference nullable, FK fuente concreta nullable (payment_component_id, sale_payment_component_id, supplier_payment_component_id, sale_reversal_refund_component_id, supplier_payment_reversal_component_id, expense_payment_component_id, supplier_credit_entry_id, settlement_id, settlement_adjustment_id, fund_transfer_id, cash_fund_transfer_id, reversal_of_fund_movement_id), status (pending/confirmed/reversed), idempotency_key, created_at.

Reglas:
- Movimientos confirmados inmutables.
- Transferencia entre cuentas propias genera débito/crédito vinculados en una transacción lógica u outbox recuperable.
- Cobro registrado no equivale a acreditación bancaria; fondos pendientes se representan en cuenta de operador/clearing.
- Comisiones, retenciones y diferencias son movimientos/ajustes separados.
- Un componente no puede originar dos movimientos del mismo efecto.
- La FK fuente en `fund_movements` es canónica; los componentes no almacenan una FK inversa al movimiento. Índice único parcial por fuente y control transaccional cruzado con `cash_movements` evitan duplicación.
- FK a `fund_accounts` del mismo comercio y a membresía; FK tipadas tenant-safe a componentes de cobro/pago y de reembolso/reversión, `supplier_credit_ledger`, liquidación/ajuste, transferencia de fondos, transferencia caja-fondo y reversión. Cuando la fuente es un componente de sucursal, `branch_id` del movimiento es NOT NULL y coincide con el componente.
- `supplier_credit_entry_id` referencia el asiento de `supplier_credit_ledger` que reconoce un reintegro recibido del proveedor; la FK es tenant-safe y el asiento no guarda FK inversa al movimiento.
- Para cobros/pagos derivados de componentes, la FK fuente del movimiento es la relación autoritativa; no duplicar el vínculo guardando también `cash_movement_id` en la tabla componente.
- Saldo confirmado deriva de entradas y salidas confirmadas; pendientes se informan aparte.
- Movimiento manual de fondos exige motivo, referencia y permiso.

## 13. Transferencias entre cuentas — fund_transfers

**Ámbito:** B/H o T/H según las cuentas.

Campos: id, business_id, source_fund_account_id, destination_fund_account_id, source_branch_id nullable, destination_branch_id nullable, amount, currency_code, status, requested_at, confirmed_at nullable, requested_by_membership_id, confirmed_by_membership_id nullable, external_reference nullable, reason, idempotency_key.

Reglas:
- Origen y destino son cuentas distintas del mismo comercio y moneda funcional.
- Transferencia propia no es ingreso ni gasto.
- UNIQUE parcial por `(business_id,fund_transfer_id,direction)` permite un débito y un crédito, pero impide duplicar el mismo lado.
- Genera movimientos vinculados de débito y crédito; comisión se registra separadamente.
- Si transferencia externa está pendiente, no se muestra como acreditada en destino.
- Confirmación exige referencia/evidencia según política.
- Fallo se conserva y revierte con eventos/movimientos compensatorios.
- No se editan importes confirmados.

## 14. Depósitos/retiros entre caja y cuenta — cash_fund_transfers

**Ámbito:** B/H. Puente explícito entre efectivo y cuenta de fondos.

Campos: id, business_id, branch_id, cash_register_id nullable, cash_session_id nullable, fund_account_id nullable, direction (cash_to_fund/fund_to_cash), amount, currency_code, status (prepared/dispatched/credited/received/discrepancy/cancelled_before_dispatch), prepared_by, dispatched_by nullable, confirmed_by nullable, prepared_at, dispatched_at nullable, confirmed_at nullable, external_reference nullable, evidence_file_id nullable, reason, idempotency_key.

Reglas:
- cash_to_fund: despacho genera salida de efectivo y saldo en tránsito; la cuenta se acredita solo al confirmar el depósito.
- fund_to_cash: la cuenta se debita según evidencia del retiro y la caja recibe efectivo solo al confirmar recepción física.
- Diferencias permanecen pendientes y requieren resolución autorizada.
- No se registra ingreso/retiro manual por el mismo depósito/retiro.
- Importe confirmado no supera el despachado pendiente.
- No altera ventas, cobros, pagos ni gastos.
- CHECK exige `cash_register_id`, `cash_session_id` y `fund_account_id` válidos para la sucursal/comercio; caja/sesión son NULL juntas o NOT NULL juntas. La dirección define qué extremo es origen/destino; la sesión debe corresponder a la caja y sucursal.
- Cada etapa genera como máximo un movimiento por ledger y tipo; si se habilitan recepciones parciales se requiere detalle/evento tipado antes del DDL.

## 15. Medios de pago — payment_methods y branch_payment_methods

payment_methods es catálogo del comercio (T); branch_payment_methods habilita por sucursal (B).

Campos del medio: id, business_id, code, name, category, settlement_required, settlement_delay_days nullable, cash_effect, fund_effect, requires_external_reference, active, created_at, updated_at.

Categorías iniciales: cash, bank_transfer, debit_card, credit_card, digital_wallet, cheque, custom.

Reglas:
- Comercio configura; sucursal habilita/deshabilita para nuevas operaciones.
- Documentos históricos conservan snapshot de nombre, categoría y condiciones.
- Efectivo genera cash_movement; medio bancario/electrónico genera fund_movement o partida pendiente según naturaleza y confirmación.
- Un medio no puede generar efectivo y fondo por el mismo importe, salvo transferencia explícita entre ambos.
- Medios con liquidación diferida se registran en cuenta de operador/clearing, no como saldo bancario acreditado.
- Baja no invalida historia; habilitación conserva vigencia.
- La clasificación de medio debe ser inequívoca para el movimiento financiero que genera.

## 16. Integración con cobros y pagos

### 16.1 Cobros de clientes
- `receivable_payments` y `payment_components` conservan el hecho de cobro y sus componentes. Los movimientos de caja/fondos referencian al componente; no existe FK inversa desde el componente al movimiento. La clave única por fuente y la transacción garantizan un único efecto.
- Componente efectivo genera un cash_movement en caja/sesión receptora.
- Tarjetas, billeteras y medios bancarios generan movimiento de fondo/partida pendiente correspondiente.
- Aplicar cobro a obligación no genera otro movimiento.
- Crédito a favor de cliente no es efectivo ni genera movimiento de caja.

### 16.2 Pagos a proveedores
- supplier_payments y supplier_payment_components conservan pago y componentes.
- Componente efectivo genera salida en caja/sesión pagadora.
- Componente bancario/electrónico genera salida/partida pendiente en cuenta de fondos.
- Aplicar pago a payable no genera segunda salida.
- Anticipos/créditos de proveedor no son otro pago ni otro movimiento de fondos.

### 16.3 Gastos

Entidad de detalle — expense_payment_components:
- id, business_id, branch_id, expense_payment_id, payment_method_id.
- method_name_snapshot, method_type_snapshot, amount, currency_code, external_reference nullable, component_sequence.
- fund_account_id nullable. No almacena `cash_movement_id` ni `fund_movement_id`: los ledgers de caja/fondos apuntan al componente como fuente.
- created_at, created_by_membership_id.

Reglas:
- UNIQUE(business_id, expense_payment_id, component_sequence).
- Suma de componentes exactamente igual al importe del pago de gasto.
- Los ledgers de caja/fondos referencian el componente como fuente; el componente no guarda FK inversa al movimiento. El tipo de medio determina si se genera efectivo, fondos o pendiente.
- Componentes confirmados inmutables; una reversión debe coordinar gasto, pago y movimiento fuente.
- El mismo componente no puede originar dos movimientos de caja/fondos.
- expenses conserva documento; expense_payments conserva cada pago.
- Se propone expense_payment_components para soportar varios medios en un pago, suma exacta igual a cabecera.
- Componente efectivo genera salida de cash_movements; bancario/electrónico genera fund_movements.
- expense_allocations distribuye gasto entre sucursales o costo de adquisición sin duplicar egreso.
- Imputar gasto a costo de adquisición no crea nuevo movimiento de caja ni segundo pago.
- Saldo pendiente deriva de gasto confirmado menos pagos/compensaciones válidas.

## 17. Liquidaciones de operadores — settlements, settlement_items y settlement_adjustments

**Ámbito:** T/B explícito según cuenta de operador y sucursal atribuible.

settlements: id, business_id, fund_account_id, operator_name_snapshot, external_settlement_reference, period_start, period_end, gross_amount, commission_amount, withholding_amount, adjustment_amount, net_amount, expected_credit_at nullable, actual_credit_at nullable, status (draft/submitted/partially_reconciled/reconciled/disputed/cancelled_by_reversal), currency_code, created_at/by, idempotency_key.

settlement_items: id, business_id, settlement_id, payment_component_id nullable, supplier_payment_component_id nullable, gross_amount, included_at. CHECK exige exactamente una de las dos fuentes; FK tipadas tenant-safe. UNIQUE por componente evita incluirlo en liquidaciones incompatibles.

settlement_adjustments: id, business_id, settlement_id, adjustment_type (commission/withholding/refund/chargeback/difference/other), amount, currency_code, description, external_reference nullable, created_at, created_by_membership_id. `fund_movements` referencia el ajuste como fuente; no existe FK inversa desde el ajuste.

Reglas:
- Cobro registrado y liquidación son eventos distintos.
- Una liquidación agrupa componentes; cada componente se incluye una sola vez por ciclo.
- Suma bruta de ítems debe conciliar con bruto informado por operador; diferencias quedan explícitas.
- Neto esperado = bruto menos comisiones, retenciones y ajustes según signo definido.
- Acreditación bancaria se registra separadamente y se vincula a liquidación.
- Liquidación parcial no marca acreditado el total.
- Chargebacks, devoluciones de operador y ajustes no borran cobros originales.
- Conciliación bancaria automática queda fuera de v1; se admite carga/conciliación manual con referencia y evidencia.

## 18. Cierre de sesión y snapshot — cash_session_closures

**Ámbito:** B/H append-only.

Campos: id, business_id, branch_id, cash_session_id, closure_number, close_requested_at_device nullable, close_received_at_server nullable, close_processed_at_server nullable, local_sequence_final nullable, device_id nullable, theoretical_cash_snapshot, counted_cash_snapshot, difference_snapshot, counts_snapshot_reference, movements_cutoff_at_server, closed_by_membership_id, processed_by_membership_id nullable, status (pending_sync/processed/reconciliation_required/superseded_by_reopen), note, idempotency_key, created_at.

Reglas:
- Cierre local captura arqueo, secuencia local final y dispositivo.
- Servidor procesa movimientos pendientes en orden lógico/idempotente antes de cerrar definitivamente.
- El corte identifica movimientos aceptados y cursor/última secuencia procesada.
- Secuencias incompatibles, movimientos faltantes o diferencias sin resolver mantienen cierre en revisión y bloquean nueva sesión.
- Cierre procesado guarda snapshots; no se recalcula silenciosamente con movimientos futuros.
- Cierre procesado no se edita ni elimina. Reapertura crea evento/fase nueva conservando el cierre anterior.
- Próxima sesión requiere cierre procesado y bloqueos resueltos.

## 19. Reversos y correcciones

- Movimiento confirmado se revierte con nuevo movimiento de signo contrario, referencia al original, motivo y permiso.
- Una reversión no puede superar importe original; parciales acumuladas tampoco.
- Revertir cobro/pago debe coordinar documento fuente y aplicaciones del dominio; asiento de caja aislado no basta.
- Corrección de liquidación conserva original y agrega ajuste/reversión.
- No se editan saldos de caja, fondos, gastos, cobros, pagos ni liquidaciones.
- La compensación es atómica o usa outbox transaccional y reconciliación idempotente.

## 20. Saldos derivados, informes y conciliación

Proyecciones:
- Saldo teórico por sesión: fondo inicial + entradas - salidas confirmadas.
- Efectivo en tránsito: despachos físicos no recibidos/resueltos.
- Saldo de cuenta de fondos: saldo inicial + entradas - salidas confirmadas.
- Fondos pendientes: cobros registrados sin liquidación/acreditación, separados del saldo bancario.
- Liquidación: componentes incluidos, bruto, comisiones, retenciones, ajustes y neto acreditado.
- Diferencia de arqueo: contado menos teórico al corte.
- Gasto pendiente: importe confirmado menos pagos/compensaciones válidas.

Informes mínimos:
- Movimientos por caja, sesión, sucursal, usuario, tipo, medio y período.
- Aperturas/cierres, arqueos, diferencias y ajustes.
- Transferencias entre cajas: despachado, recibido, tránsito y diferencias.
- Fondos por cuenta, sucursal, medio, operador y acreditación.
- Liquidaciones por operador/período: bruto, comisiones, retenciones, neto y diferencias.
- Gastos, pagos, saldos pendientes e imputaciones.
- Consolidado de comercio con desglose por sucursal/caja/cuenta.
- Impresión/PDF/Excel con permisos y auditoría.

Las proyecciones se reconstruyen desde ledgers y documentos fuente. Conciliación detecta faltantes, duplicaciones, movimientos huérfanos, importes no coincidentes y relaciones inválidas; no reescribe el origen para forzar totales.

## 21. Concurrencia, idempotencia y secuencias

1. Aperturas simultáneas de una caja se serializan server-side; solo una confirma.
2. Cada movimiento tiene idempotency_key única dentro del contexto de comercio/operación.
3. Una referencia de componente no crea dos movimientos del mismo efecto.
4. Arqueos usan corte consistente; movimientos concurrentes se incluyen o excluyen según cursor explícito.
5. Cierres procesan movimientos offline con identidad de dispositivo y secuencia; reintentos no duplican.
6. Transferencias serializan despacho/recepciones parciales para que recibido nunca supere enviado.
7. Cuenta de fondos respeta moneda funcional de v1.
8. Secuencias visibles se asignan en servidor y no se reutilizan.
9. Eventos automáticos de liquidación/acreditación/conciliación son idempotentes.
10. Operación completa o estado pendiente explícito; nunca efectos parciales ocultos.

## 22. Offline y sincronización

Permitido:
- Ventas y cobros offline sobre sesión previamente abierta/confirmada, conforme al diccionario de ventas.
- Guardar dispositivo, usuario, sucursal, sesión, secuencia local, hora de dispositivo y clave idempotente.
- Mantener movimientos y cierre local pendientes hasta procesamiento server-side.

No permitido offline:
- Abrir sesión nueva.
- Ingresos/retiros manuales, gastos, pagos a proveedores, transferencias entre cajas, depósitos/retiros a cuentas, arqueos extraordinarios y reaperturas.
- Liquidaciones, acreditaciones, conciliaciones de fondos.
- Cambiar medios de pago, cuentas de fondos o políticas de caja.

El cierre offline conserva efectivo contado y secuencia final. El servidor procesa movimientos anteriores de forma idempotente. Hasta procesar el cierre no se abre otra sesión en esa caja. Conflictos no se descartan ni se aplican parcialmente.

## 23. Seguridad, permisos y RLS

- RLS valida tenant, sucursal autorizada y relaciones caja-sesión-cuenta.
- Permisos separados: consultar; abrir; registrar ingreso manual; registrar retiro manual; arquear; revisar diferencias; aprobar ajustes; cerrar; solicitar reapertura; aprobar reapertura; administrar medios; administrar cuentas de fondos; transferir efectivo; transferir fondos; administrar/pagar gastos; conciliar liquidaciones; exportar.
- Umbrales de autorización son puntuales y quedan vinculados al movimiento.
- No se permite autoaprobación cuando se requiera segregación de funciones.
- Cuentas de alcance comercio requieren permiso consolidado; acceso a una sucursal no habilita otras.
- Las funciones de dominio validan estado, saldo, moneda, idempotencia, referencias y límites; RLS no las reemplaza.
- UPDATE/DELETE ordinarios denegados sobre ledgers, cierres, arqueos cerrados, liquidaciones conciliadas y eventos.
- Lecturas sensibles, exportaciones, consolidaciones y reaperturas quedan auditadas.

## 24. Índices y restricciones mínimas

- cash_registers(business_id, branch_id, code) UNIQUE.
- cash_sessions(business_id, cash_register_id, session_number) UNIQUE.
- Índice único parcial de sesión no finalizada por cash_register_id; incluye cierre pendiente.
- cash_movements(business_id, cash_session_id, occurred_at_server, id).
- Unicidad idempotente de cash_movements y fund_movements por comercio/operación.
- Unicidad de referencia fuente de componente financiero en ledger correspondiente.
- cash_counts(business_id, cash_session_id, count_number) UNIQUE.
- cash_count_adjustments(business_id, cash_count_id, idempotency_key) UNIQUE; UNIQUE parcial en cash_movements(cash_count_adjustment_id).
- internal_cash_transfers(business_id, transfer_number) UNIQUE.
- internal_cash_transfer_events(internal_cash_transfer_id, idempotency_key) UNIQUE.
- fund_accounts(business_id, account_scope, code) UNIQUE.
- fund_movements(business_id, fund_account_id, occurred_at_server, id).
- fund_transfers(business_id, transfer_number) UNIQUE.
- cash_fund_transfers(business_id, transfer_number) UNIQUE.
- settlements(business_id, fund_account_id, external_settlement_reference) UNIQUE cuando exista referencia.
- settlement_items(settlement_id, payment_component_id) UNIQUE y equivalente para componente de proveedor.
- expense_payment_components(business_id, expense_payment_id, component_sequence) UNIQUE. La referencia anterior a component_number era inconsistente y queda sustituida por el nombre canónico documentado en §16.3.
- FK compuestas para tenant, sucursal, caja, sesión, cuenta y documento fuente.
La matriz inicial de índices por FK y tabla hija está en `MATRIZ_INDICES_SOPORTE_FK_COMPRAS_INVENTARIO_COSTOS_FONDOS_2026-12-18.md`. Antes del DDL, cotejar las tuplas completas y predicados contra las FK de `cash_movements` y `fund_movements`: componentes de cobro/pago/reversión, ledger de crédito, liquidaciones/ajustes, transferencias, sucursal, caja/sesión, cuenta y membresía. Los índices UNIQUE parciales por fuente solo se consideran soporte cuando sus columnas y predicado coinciden con la relación concreta.
- La exclusión entre `cash_movements` y `fund_movements` para una misma fuente es transversal a dos tablas; además de índices únicos parciales propios, requiere lock compartido y validación transaccional/constraint trigger diferible. No puede garantizarse con un UNIQUE ordinario aislado.
- CHECK amount > 0; dirección/tipo coherentes; alcance de cuenta business/branch coherente; moneda consistente.

## 25. Pruebas de aceptación obligatorias

1. Dos dispositivos abren simultáneamente la misma caja: solo una sesión confirma.
2. Caja abierta opera offline y sincroniza ventas/cobros sin duplicar movimientos.
3. Cierre offline queda pendiente y bloquea nueva apertura.
4. Cierre con secuencia incompleta o conflicto queda en revisión.
5. Cobro en efectivo genera un solo movimiento; aplicar a deuda no genera otro.
6. Cobro con tarjeta/billetera no incrementa efectivo físico.
7. Pago a proveedor en efectivo genera una salida en caja pagadora.
8. Pago mixto efectivo/banco produce movimientos por componente, sumando el pago.
9. Gasto pagado con varios medios no duplica gasto ni egreso.
10. Arqueo intermedio no modifica ledger ni cierra sesión.
11. Sobrante/faltante queda registrado; solo autorización explícita crea ajuste.
12. Transferencia entre cajas genera salida al despachar y entrada al recibir; no recibido queda en tránsito.
13. Recepción parcial repetida no supera despachado.
14. Depósito no acredita banco antes de confirmación; reintento no duplica.
15. Transferencia entre cuentas propias no se contabiliza como ingreso/gasto.
16. Liquidación agrupa componentes sin incluir dos veces un cobro.
17. Comisión, retención, contracargo y diferencia no modifican cobro original.
18. Cuenta de fondos de comercio no es visible sin permiso consolidado.
19. Desactivar caja/cuenta no elimina historia ni permite movimientos nuevos.
20. Reversión compensa asiento y conserva original.
21. RLS impide cruzar comercios, sucursales no autorizadas, cajas y cuentas incompatibles.
22. Consulta consolidada y exportación quedan auditadas.
23. Reintentos no duplican caja, fondos, pagos ni liquidaciones.

## 26. Pendientes antes del DDL definitivo

1. Cerrar umbrales de aprobación para ingresos/retiros manuales, ajustes de arqueo, diferencias de transferencias y reaperturas.
2. Definir códigos de motivo y evidencia exigida por operación.
3. Cerrar segregación de funciones y montos que requieren doble aprobación.
4. Definir proveedores/adquirentes a integrar luego de v1; v1 admite carga y conciliación manual.
5. Definir si las cuentas de operadores serán centrales por comercio o separadas por sucursal según contrato.
6. Alinear expense_payment_components con el diseño físico definitivo de gastos.
7. Cerrar contratos de outbox entre caja, ventas, cobros, pagos a proveedores, gastos, inventario y auditoría.
8. Determinar si transferencias entre sucursales requieren aprobación previa siempre o según umbral.
9. Definir conservación de comprobantes/evidencias de arqueos, depósitos y conciliaciones.
10. Revisar clasificaciones de fondos, liquidaciones y ajustes con asesoramiento contable antes de implementar contabilidad formal.

## 27. Referencias cruzadas y alcance documental

- [DICCIONARIO_FISICO_VENTAS_CLIENTES_COBROS.md](DICCIONARIO_FISICO_VENTAS_CLIENTES_COBROS.md): cobros, componentes y aplicaciones de clientes.
- [DICCIONARIO_FISICO_COMPRAS_PROVEEDORES_RECEPCIONES.md](DICCIONARIO_FISICO_COMPRAS_PROVEEDORES_RECEPCIONES.md): pagos a proveedores, componentes y aplicaciones.
- [DICCIONARIO_FISICO_INVENTARIO_MOVIMIENTOS.md](DICCIONARIO_FISICO_INVENTARIO_MOVIMIENTOS.md): movimientos de stock independientes de caja/fondos.
- [MODELO_DE_DATOS.md](MODELO_DE_DATOS.md): reglas funcionales generales.
- [MATRIZ_ENTIDADES_POSTGRESQL.md](MATRIZ_ENTIDADES_POSTGRESQL.md): inventario maestro.
- [INVENTARIO_FISICO_Y_PERFILES_RLS.md](INVENTARIO_FISICO_Y_PERFILES_RLS.md): ámbito y acceso.

Este documento define una propuesta física preliminar. No crea tablas, migraciones, políticas RLS ejecutables, API, backend ni funcionalidades de aplicación. Nombres, campos, estados e índices se revisan en conjunto antes de aprobar DDL.


## 28. Disparadores de aprobación y persistencia

Los movimientos manuales, ajustes de arqueo, reaperturas, transferencias de caja/fondos y cambios de cuentas se rigen por [MATRIZ_DISPARADORES_APROBACIONES_POR_OPERACION.md](MATRIZ_DISPARADORES_APROBACIONES_POR_OPERACION.md). Los disparadores monetarios usan importe absoluto en moneda snapshot; diferencias de arqueo/transferencia conservan monto original y acumulado. La reapertura de sesión exige aprobación independiente siempre. Despacho y recepción de transferencias son transiciones distintas y no se consideran aprobadas por el mismo acto.

La autorización se conserva en el movimiento, ajuste, cierre/reapertura o transferencia tipada que produce el efecto, con FK a sesión/cuenta/sucursal y snapshot/hash del contenido aprobado. Los umbrales numéricos permanecen pendientes; no se aceptan aprobaciones huérfanas ni autoaprobación.


## 29. Cotejo de campos de aprobación

Se reutiliza `cash_count_adjustments` como expediente de aprobación, incluidos solicitante, aprobador, fechas y estado; se amplía con versión/regla/hash/vencimiento/consumo. Los movimientos manuales, si activan umbral, conservan el aprobador en la fila append-only de `cash_movements`. Las transferencias internas usan el evento append-only `approved`; `fund_transfers` y `cash_fund_transfers` necesitan separar aprobador de confirmador/despachador. El detalle de extensiones y FK está en [COTEJO_FISICO_CAMPOS_APROBACION_POR_DOMINIO.md](COTEJO_FISICO_CAMPOS_APROBACION_POR_DOMINIO.md).


## 12.1 Fuentes de caja/fondos para reversión de documentos

Se agregan dos fuentes tipadas a ambos ledgers, sin FK inversa desde el componente:

- `sale_reversal_refund_component_id`: salida (`direction='out'`) por reintegro efectivo al cliente. En efectivo requiere sesión abierta de la sucursal de ejecución; en medio bancario/electrónico exige cuenta de fondos compatible. Solo se inserta cuando el reintegro se ejecuta realmente. No se genera si la resolución de la venta es crédito a favor.
- `supplier_payment_reversal_component_id`: entrada (`direction='in'`) únicamente cuando el detalle tenga `settlement_type='cash_refund'` y el dinero haya sido efectivamente recibido. Si `settlement_type='supplier_account_credit'`, no se crea movimiento de caja/fondos: el importe se registra como crédito positivo del proveedor para futuras compras. Si `settlement_type='payment_not_settled'`, el movimiento saliente pendiente se cierra como `reversed`; no se crea movimiento entrante. La sucursal y cuenta deben respetar el alcance del componente y del pago original; la solicitud no acredita dinero.

Cada FK es compuesta tenant-safe, con sucursal obligatoria cuando el componente sea B/H, CHECK de exclusividad y UNIQUE parcial por fuente/efecto. Una fuente no puede generar simultáneamente `cash_movements` y `fund_movements`; la transacción de dominio valida ambos ledgers bajo bloqueo y clave idempotente. Los movimientos permanecen append-only y referencian al componente de reversión, nunca a la cabecera polimórfica.


### 12.2 Cobro inicial de venta como fuente de caja/fondos

`cash_movements` y `fund_movements` incorporan `sale_payment_component_id` como FK fuente tipada de entrada por cobro en el momento de confirmar una venta. El componente pertenece a `sales` y a una sucursal; efectivo exige sesión abierta y genera `cash_movements`, medio bancario/electrónico utiliza `fund_movements` y cuenta válida. No se registra el mismo componente en ambos ledgers. `sale_payment_components` no almacena FK inversa; cada ledger referencia al detalle como fuente con índice UNIQUE parcial por componente. Este anclaje permite registrar ventas mostrador sin cliente sin crear un cliente ficticio ni una cuenta corriente.


### 12.3 CHECK de tipo y dirección para nuevas fuentes

- `sale_payment_component_id` exige `movement_type='customer_sale_payment'` y `direction='in'`.
- `sale_reversal_refund_component_id` exige `movement_type='customer_sale_refund'` y `direction='out'`.
- `supplier_payment_reversal_component_id` exige `movement_type='supplier_payment_refund'` y `direction='in'`.

En `fund_movements` se usan los mismos códigos de efecto económico con dirección equivalente; el ledger de fondos no registra efectivo físico. Cada fuente es exclusiva y el importe/moneda/sucursal se comparan con el componente. CHECK por tipo y UNIQUE parcial por fuente evitan que un componente produzca otro movimiento de caja/fondos.


## 34. Precedencia global de locks y entrega de notificaciones — 21/12/2026

Los movimientos de caja/fondos se rigen por la clase 7 del [CONTRATO_GLOBAL_ORDEN_LOCKS_PUBLICACION_EVENTOS_2026-12-21.md](CONTRATO_GLOBAL_ORDEN_LOCKS_PUBLICACION_EVENTOS_2026-12-21.md). Primero se reclaman idempotencia/contexto, documentos y componentes fuente, maestros, inventario/costo si corresponden, y obligaciones/aplicaciones/crédito; después se bloquean las proyecciones de caja/fondos con claves ordenadas. Una fuente de pago no puede crear simultáneamente cash_movements y fund_movements.

Las transferencias entre efectivo y fondos bloquean primero su documento y luego las proyecciones de origen/destino en orden estable, registrando ambos lados en una sola unidad atómica. No se mantienen locks durante llamadas externas.

Cuando un movimiento de dominio requiere notificación, notifications se inserta en la transacción de origen y notification_deliveries administra la entrega por canal. audit_events no se utiliza como cola. No se crea outbox genérica en v1; otras integraciones externas quedan diferidas y requieren revisión de arquitectura e inventario.
