# Matriz de fuentes tipadas de caja y fondos — NaturalGestion

**Fecha:** 21 de diciembre de 2026.  
**Estado:** conciliación documental de fuentes y etapas; no es DDL ni acredita constraints desplegadas.  
**Fuentes:** diccionario físico de cajas/fondos, diccionarios de ventas/cobros y compras/proveedores, auditoría relacional de gastos, contratos de reversión de venta/pago a proveedor y matriz relacional.

## 1. Criterio

Los ledgers de caja y fondos son libros distintos: cash_movements representa efectivo físico; fund_movements representa cuentas bancarias, operadores, billeteras, clearing y otros fondos. El ledger apunta a la fuente tipada. Los componentes/documentos no guardan FK inversa al movimiento.

Cada movimiento debe tener una única fuente compatible con su tipo y dirección, salvo apertura y movimientos manuales que tienen sus propios requisitos. La misma fuente económica no puede producir dos efectos incompatibles ni ser publicada dos veces por reintentos.

## 2. Fuentes de cash_movements

| Fuente tipada | Hecho origen | Dirección/etapa | Regla de unicidad / control |
|---|---|---|---|
| payment_component_id | Componente de cobro posterior | Entrada de efectivo | Un movimiento por componente; no duplicar en fondos |
| sale_payment_component_id | Componente de cobro inicial de venta | Entrada de efectivo | Un movimiento por componente; no duplicar en fondos |
| supplier_payment_component_id | Componente de pago a proveedor | Salida de efectivo | Un movimiento por componente; no duplicar en fondos |
| expense_payment_component_id | Componente de pago de gasto | Salida de efectivo | Un movimiento por componente; no duplicar en fondos |
| sale_reversal_refund_component_id | Componente de reintegro de cancelación de venta | Salida de efectivo | Porción/componente compensatorio idempotente y limitada al original |
| supplier_payment_reversal_component_id | Componente de reversión/reintegro de pago proveedor | Entrada de efectivo, si se recibe físicamente | Una porción no puede ser simultáneamente efectivo recibido y crédito comercial |
| internal_cash_transfer_event_id | Evento de transferencia física entre cajas | Despacho: salida; recepción: entrada | Un movimiento por evento/etapa; recepciones parciales son eventos distintos |
| cash_fund_transfer_id | Transferencia entre caja y cuenta de fondos | Salida/entrada según dirección y etapa | Fuente + tipo/dirección; no registrar movimiento manual paralelo |
| cash_count_adjustment_id | Ajuste aprobado de arqueo | Entrada si sobrante; salida si faltante | Un movimiento por ajuste publicado; el ajuste no guarda FK inversa |
| reversal_of_cash_movement_id | Compensación de movimiento de efectivo | Dirección opuesta al original | Reversión acumulada no supera el original neto de reversos |

**Sin fuente documental comercial:** opening_float, manual_income y manual_withdrawal. Requieren sesión/caja/sucursal, actor, motivo, idempotencia y autorización; no pueden sustituir una fuente existente.

## 3. Fuentes de fund_movements

| Fuente tipada | Hecho origen | Dirección/etapa | Regla de unicidad / control |
|---|---|---|---|
| payment_component_id | Componente de cobro posterior | Entrada a cuenta de fondos/clearing o pendiente | Un movimiento por componente/efecto; no duplicar en caja |
| sale_payment_component_id | Componente de cobro inicial | Entrada a cuenta de fondos/clearing o pendiente | Un movimiento por componente/efecto; no duplicar en caja |
| supplier_payment_component_id | Componente de pago a proveedor | Salida de fondos o pendiente | Un movimiento por componente/efecto; no duplicar en caja |
| expense_payment_component_id | Componente de pago de gasto | Salida de fondos o pendiente | Un movimiento por componente/efecto; no duplicar en caja |
| sale_reversal_refund_component_id | Reintegro de cancelación de venta | Salida de fondos cuando el dinero se devuelve por esa vía | Porción idempotente y limitada al componente/cobro original |
| supplier_payment_reversal_component_id | Reintegro efectivo de pago proveedor | Entrada de fondos solo cuando el dinero fue efectivamente recibido | No crear entrada si el pago nunca se liquidó; no duplicar con crédito comercial |
| supplier_credit_entry_id | Asiento del ledger de crédito proveedor | Solo si el evento representa reintegro monetario efectivamente recibido | Semántica por tipo obligatoria; no referenciar crédito a favor para compras futuras como si fuera efectivo |
| settlement_id | Liquidación de operador | Entrada de fondos acreditados/conciliados | Una liquidación puede tener estado parcial; no anticipar el neto completo |
| settlement_adjustment_id | Comisión, retención, chargeback, diferencia u otro ajuste de liquidación | Signo/dirección según tipo | Un movimiento por ajuste; no reescribir cobros originales |
| fund_transfer_id | Transferencia entre cuentas propias | Débito y crédito, uno por dirección | Unicidad parcial por transferencia + dirección |
| cash_fund_transfer_id | Depósito/retiro entre caja y cuenta | Efecto en la cuenta según dirección y etapa confirmada | Fuente + movimiento_type/dirección/etapa; no acreditar al despachar si falta confirmación |
| reversal_of_fund_movement_id | Compensación de movimiento de fondos | Dirección opuesta al original | Acumulado revertido no supera original neto |

Los movimientos manuales de fondos requieren motivo, referencia y permiso. Los saldos confirmados se derivan solo de movimientos confirmados; los pendientes se informan por separado.

## 4. Fuentes de componentes que deben cubrirse

| Componente | Dominio | Ledger permitido | Estado de cierre documental |
|---|---|---|---|
| payment_components | Cobros posteriores | Caja o fondos, nunca ambos para el mismo efecto | Dirección canónica conocida; faltan constraints y prueba |
| sale_payment_components | Cobros iniciales de venta | Caja o fondos, nunca ambos para el mismo efecto | Fuente tipada identificada; cerrar claves/índices y prueba |
| supplier_payment_components | Pagos a proveedores | Caja o fondos, nunca ambos para el mismo efecto | Dirección canónica documentada; cerrar constraints y prueba |
| expense_payment_components | Pagos de gastos | Caja o fondos, nunca ambos para el mismo efecto | Cabeceras de gasto/pago incompletas; FK física pendiente |
| sale_reversal_refund_components | Reintegros por cancelación de venta | Caja o fondos según medio y destino | Contrato de reversión definido; integración física pendiente |
| supplier_payment_reversal_components | Reintegros/reversiones de pago proveedor | Caja/fondos solo para dinero recibido; crédito comercial por ledger separado | Contrato de reversión definido; exclusión entre dinero/crédito requiere prueba |

## 5. Transferencias y liquidaciones: controles especiales

### 5.1 Transferencias físicas entre cajas

El ledger de caja referencia internal_cash_transfer_events, no solo la cabecera, porque puede haber despacho y varias recepciones parciales. Cada evento genera como máximo un movimiento. La suma recibida no supera lo despachado; las diferencias permanecen en tránsito hasta resolución.

### 5.2 Transferencias entre cuentas

fund_transfers genera dos movimientos vinculados: débito y crédito. La unicidad es por transferencia + dirección; una UNIQUE simple por fund_transfer_id impediría el par legítimo. Ambos lados deben coincidir en comercio, moneda e importe y confirmarse juntos o por outbox recuperable.

### 5.3 Transferencias caja-fondo

cash_fund_transfers distingue cash_to_fund y fund_to_cash. El despacho, acreditación bancaria, débito de fondos y recepción física no son el mismo evento. La fuente actual en los ledgers es la cabecera más tipo/dirección. Si se habilitan recepciones parciales o etapas repetibles, se necesita evento/detalle tipado antes del DDL; no se debe simular unicidad por cabecera.

### 5.4 Liquidaciones de operadores

settlement_items incluye cada componente una sola vez por ciclo. La liquidación agrupa componentes, pero no reemplaza el hecho de cobro/pago. El neto acreditado debe conciliar bruto, comisiones, retenciones y ajustes. La acreditación bancaria se registra separadamente y no se presume por la mera recepción del cobro.

## 6. Hallazgo adicional: reintegro monetario vs crédito de proveedor

El contrato de reversión de pagos a proveedor distingue tres resultados por porción: dinero efectivamente recibido, crédito comercial para compras futuras o pago que nunca llegó a liquidarse. Estos resultados son mutuamente excluyentes.

La presencia de supplier_credit_entry_id en fund_movements exige un CHECK/validación por tipo que limite esa fuente a un asiento que represente dinero efectivamente recibido. Un asiento que acredita saldo comercial a favor del comercio para compras futuras no debe generar entrada de caja/fondos. Si el pago original nunca se liquidó, se cierra el pendiente sin entrada ni crédito ficticio.

La misma exclusión debe probarse bajo lock del componente original y clave idempotente; no basta con validar la solicitud en la interfaz.

## 7. Matriz de controles y pendientes

| Control | Estado documental | Pendiente para cierre |
|---|---|---|
| Fuente tipada en cash_movements | Definida conceptualmente | Columnas/FK/UNIQUE/índices y CHECK exactos |
| Fuente tipada en fund_movements | Definida conceptualmente | Columnas/FK/UNIQUE/índices y CHECK exactos |
| Unidireccionalidad componente → ledger | Acordada | Verificación exhaustiva en cada diccionario |
| Exclusión caja vs fondos | Regla descrita | Mecanismo transaccional/constraint concurrente y pruebas |
| Transferencias parciales | Eventos definidos para cajas | Gate físico para caja-fondo si se habilitan parciales |
| Liquidaciones | Componentes y ajustes diferenciados | Conciliación agregada, índices y pruebas |
| Reintegro vs crédito proveedor | Resultados separados en contrato | Restricción por tipo y prueba de exclusión |
| Reversiones | Contratos documentados | FK exactas, acumulados, locks y pruebas |

## 8. Pruebas obligatorias

1. Cada componente efectivo crea exactamente un movimiento de caja y ninguno de fondos.
2. Cada componente bancario/electrónico crea exactamente un movimiento de fondos o permanece pendiente; no crea caja.
3. Dos transacciones concurrentes no pueden publicar ambos ledgers para la misma fuente.
4. Un componente no puede generar dos movimientos del mismo efecto.
5. Una reversión de proveedor no puede crear simultáneamente reintegro monetario y crédito comercial para la misma porción.
6. Un pago no liquidado no puede crear una entrada de fondos ni crédito comercial sin evidencia.
7. Cada evento de transferencia física crea un único movimiento; recepción acumulada no supera despacho.
8. Una transferencia entre fondos crea exactamente débito y crédito por igual importe/moneda.
9. Una liquidación no incluye el mismo componente dos veces ni acredita el neto antes de confirmación.
10. Fallos/reintentos no duplican movimientos, aplicaciones, liquidaciones ni outbox.
11. La compensación acumulada no supera el movimiento original.
12. Los saldos derivados concilian por comercio, sucursal, cuenta, moneda y corte.

## 9. Límites

Esta matriz no crea entidades ni decide política de liquidación, proveedor, comisiones, tratamiento fiscal ni capitalización. No se generó DDL ni se ejecutó PostgreSQL. Las fuentes son requisitos documentales, no constraints desplegadas. M06 permanece bloqueado.


## 10. Conciliación de ledgers de crédito de clientes y proveedores

### 10.1 Crédito de clientes — customer_credit_ledger

La fuente física define estos tipos de evento: advance_created, payment_excess_credited, return_credit_issued, sale_cancellation_credit_issued, credit_applied, credit_application_reversed, credit_reversed y adjustment_authorized.

| Evento | Efecto de saldo | Referencia de origen/destino documentada | Control que debe cerrarse |
|---|---|---|---|
| advance_created | Aumenta | source_payment_id | Pago del mismo cliente/comercio; no duplicar crédito por reintento |
| payment_excess_credited | Aumenta | source_payment_id | Solo excedente separado del importe aplicado |
| return_credit_issued | Aumenta | source_return_id; source_sale_id cuando corresponda | Devolución confirmada, cliente y venta coincidentes |
| sale_cancellation_credit_issued | Aumenta | source_sale_reversal_id | Solo cuando la cancelación resuelve el dinero cobrado como crédito, no como reintegro |
| credit_applied | Disminuye | source_credit_entry_id + target_receivable_id | Crédito elegible y obligación del mismo cliente; no superar ambos saldos |
| credit_application_reversed | Restaura | source_credit_entry_id + reversal_of_entry_id; destino original | Solo compensación válida de la aplicación original; no revertir una reversión |
| credit_reversed | Disminuye | reversal_of_entry_id | No superar el crédito original neto de aplicaciones/reversiones |
| adjustment_authorized | Según signo aprobado | Actor, motivo y autorización; fuente según tipo aprobado | No permitir saldo negativo ni ajuste sin evidencia |

La tabla receivable_applications registra cobros posteriores o componentes de cobro inicial; customer_credit_ledger registra el consumo del crédito comercial mediante credit_applied y su compensación. No se demuestra duplicación de consumos. No obstante, el contrato de reversión de devoluciones menciona ambos mecanismos para deshacer una aplicación de crédito, mientras que el discriminador físico de receivable_applications solo enumera fuentes de cobro. Debe aclararse si la reversión se registra solo en customer_credit_ledger o si requiere un asiento compensatorio relacionado en receivable_applications; si ambos, deben quedar vinculados y computarse una sola vez en el saldo de obligación. El saldo de crédito deriva de customer_credit_ledger; el saldo de obligación incorpora aplicaciones de cobros y de crédito una sola vez.

### 10.2 Crédito de proveedores — supplier_credit_ledger

La fuente física define advance_created, payment_excess_created, credit_note_received, return_credit_confirmed, payment_reversal_credit_issued, refund_received, reversal y adjustment. La aplicación del crédito a obligaciones se registra exclusivamente en payable_applications, que referencia el asiento fuente; no se duplica con un evento credit_applied.

| Evento | Efecto de saldo de crédito | Fuente documentada | Efecto de caja/fondos |
|---|---|---|---|
| advance_created | Aumenta | source_supplier_payment_id | El pago original ya generó su salida; no duplicarla |
| payment_excess_created | Aumenta | source_supplier_payment_id | No crea otra salida |
| credit_note_received | Aumenta | external_document_reference | Ninguno por sí mismo |
| return_credit_confirmed | Aumenta | source_purchase_return_id; detalle opcional | Ninguno por la devolución física sola |
| payment_reversal_credit_issued | Aumenta | source_supplier_payment_reversal_id + componente | Ninguno; es saldo para compras futuras |
| refund_received | Disminuye | Fuente/evidencia de reintegro; movimiento de fondos asociado | Entrada solo al recibir dinero efectivamente |
| reversal | Compensa asiento original | reversal_of_entry_id y fuente de reversión | Según el hecho compensatorio, sin duplicación |
| adjustment | Según signo aprobado | Actor, motivo y autorización | No automático |

La aplicación de crédito de proveedor se registra una sola vez en payable_applications. El movimiento de fondos puede referenciar supplier_credit_entry_id únicamente cuando el asiento represente reintegro monetario efectivamente recibido. Un crédito comercial para futuras compras no es dinero recibido. Un pago rechazado/no liquidado cierra el pendiente sin entrada de fondos ni crédito ficticio.

**Pendiente físico:** completar el CHECK/XOR exacto por tipo para ambas tablas, columnas de fuente obligatoria/prohibida, signos, FK compuestas, claves candidatas, índices y acumulados. Esta matriz resume el contrato documental; no declara constraints desplegadas.
