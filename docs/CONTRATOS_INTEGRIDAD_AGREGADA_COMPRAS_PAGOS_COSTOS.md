# Contratos de integridad agregada — compras, recepciones, pagos y costos

**Fecha:** 18 de diciembre de 2026.  
**Estado:** especificación documental de invariantes transaccionales; no es SQL, DDL, trigger desplegado ni prueba ejecutada.  
**Ámbito:** compras, recepciones, diferencias, cierres, devoluciones, obligaciones, pagos, aplicaciones, créditos, reversiones y costos de adquisición.

## 1. Propósito y criterio técnico

Las invariantes de este documento abarcan varias filas o tablas. No deben expresarse como `CHECK` local que PostgreSQL no puede validar entre filas. Se implementarán, cuando se habilite DDL, mediante una combinación de:
- FK y UNIQUE tenant-safe para identidad y pertenencia.
- CHECK para reglas de una fila.
- Índices únicos parciales para exclusividad de una fuente.
- Servicios de dominio transaccionales que bloquean filas fuente y recalculan acumulados.
- Constraint triggers diferibles cuando aporten una defensa de integridad al COMMIT.
- Proyecciones reconciliables, nunca fuente autónoma de verdad.

Las validaciones de aplicación no sustituyen constraints ni locks. Los efectos documentales, inventario, costo, caja/fondos y ledgers se confirman en una sola transacción por operación.

## 2. Recepción y saldo pendiente de compra

Para cada renglón de compra, todas las cantidades se comparan en unidad base y con la precisión canónica del servidor:

`pendiente = ordered_base - accepted_base - closed_unreceived_base`

Invariantes:
1. `ordered_base > 0`; cantidades recibidas aceptadas y cierres confirmados son no negativos.
2. `accepted_base + closed_unreceived_base <= ordered_base`.
3. La suma de cierres confirmados no supera el saldo pendiente calculado al momento de confirmar el cierre.
4. Una recepción rechazada no incrementa `accepted_base`, stock ni costo; se conserva como diferencia/rechazo trazable.
5. Una modificación autorizada del renglón no reescribe recepciones históricas; el nuevo saldo esperado se reconcilia con versiones/eventos del documento.
6. Un cierre compensado/reabierto restaura saldo pendiente solo mediante evento compensatorio aprobado; nunca se elimina el cierre original.

La recepción confirma bajo lock de compra y renglones, revalida cantidad pendiente, sucursal, factor de conversión, autorización e idempotencia. Por cada renglón aceptado debe existir exactamente un efecto de inventario y uno de costo para esa fuente; ambos tienen mismo tenant, sucursal, producto, cantidad base y correlación. No puede confirmarse solo uno. La proyección de costo aplica la política vigente del comercio y conserva snapshots.

## 3. Diferencias de recepción y resoluciones

`purchase_receipt_discrepancies` conserva la detección original; el estado vigente se deriva de `purchase_receipt_discrepancy_events`. No se agrega un estado mutable duplicado.

- Cada evento referencia una diferencia del mismo comercio/sucursal y respeta la secuencia causal. La FK compuesta `(business_id,branch_id,discrepancy_id)` → `purchase_receipt_discrepancies(business_id,branch_id,id)` impide registrar eventos desde otra sucursal.
- Cada diferencia referencia su recepción mediante `(business_id,branch_id,receipt_id)` → `purchase_receipts(business_id,branch_id,id)`, por lo que su sucursal debe ser exactamente la receptora. La recepción puede estar en una sucursal alternativa autorizada respecto de la compra; no se impone igualdad con la sucursal de compra.
- La diferencia referencia el detalle mediante `(business_id,receipt_id,receipt_item_id)` y deriva de ese detalle el renglón/producto, sin duplicar `purchase_item_id`.
- La idempotencia evita duplicar el mismo evento lógico; la reapertura es compensatoria y referencia el evento revertido cuando corresponda.
- Una diferencia no modifica por sí sola cantidad aceptada, pendiente, stock, costo ni deuda.
- Las transiciones que implican aceptar, cerrar faltante, reconocer crédito, esperar reposición o despachar devolución requieren el documento/efecto tipado correspondiente. Una promesa del proveedor no es recepción ni crédito cobrado.
- Una resolución aprobada verifica versión/regla/hash y consume la aprobación junto al efecto.

El catálogo cerrado de códigos y la máquina de estados siguen pendientes de definición comercial; no se inventan en este contrato.

## 4. Devolución física al proveedor

Por cada renglón de recepción, la cantidad neta devuelta confirmada no puede superar la cantidad aceptada que permanece elegible para devolución:

`returned_net <= accepted_base - previously_returned_net`

Además, al confirmar el despacho:
- Se bloquean en orden determinista el detalle de recepción y el saldo de inventario de sucursal/producto.
- Se descuenta lo ya reservado/no disponible según el contrato de inventario.
- La devolución debe conservar proveedor, compra, producto, unidad, moneda/costo snapshot y recepción fuente.
- La cantidad despachada genera un único movimiento negativo y un único evento de costo de devolución, atómicos.
- La devolución física no crea por sí sola nota de crédito, crédito de proveedor ni entrada de fondos.
- El reconocimiento del proveedor se registra aparte, con documento externo tipado o evidencia externa y asiento de crédito; el reintegro de dinero se registra cuando se recibe efectivamente.

El tratamiento de mercancía dañada/rechazada que permanece en sucursal (cuarentena, stock no vendible u otro) requiere decisión comercial y de inventario; queda fuera de una inferencia automática.

## 5. Obligaciones, pagos y aplicaciones

### 5.1 Obligación

- Una compra confirmada con `financial_effect=true` genera exactamente una obligación primaria por compra, proveedor y moneda.
- Una compra sin efecto financiero no genera obligación.
- El importe original de la obligación es inmutable.
- Saldo neto pendiente = importe original − aplicaciones netas confirmadas + ajustes compensatorios válidos.
- `status` es proyección; `settled` solo cuando el saldo neto es cero. Cancelación/reversión requiere compensación completa y trazable.

### 5.2 Pago y componentes

- `total_amount > 0`; todos los componentes confirmados son positivos, misma moneda y mismo proveedor/sucursal pagadora del pago.
- La suma exacta de componentes equivale a `total_amount`; no se tolera diferencia oculta por redondeo.
- Una fuente de pago produce como máximo un efecto de salida en caja o fondos, nunca ambos.
- Efectivo requiere sesión abierta de la sucursal pagadora; medio bancario/electrónico usa cuenta de fondos válida. Un medio pendiente no se considera liquidado.
- Confirmación del pago, componentes, aplicaciones, crédito excedente y efectos de caja/fondos son atómicos e idempotentes.

### 5.3 Aplicación de pago o crédito

Para cada obligación, la suma neta aplicada nunca supera su saldo pendiente. Para cada pago, el total aplicado nunca supera el total del pago. Para cada asiento de crédito, la suma neta aplicada nunca supera su saldo disponible.

- Proveedor y moneda deben coincidir entre fuente y obligación.
- Una aplicación positiva consume exactamente una fuente tipada (pago o crédito).
- Una reversión de aplicación referencia una aplicación original y una reversión de pago; no introduce una segunda fuente positiva.
- No se puede revertir acumulativamente más que el importe original de la aplicación.
- La aplicación de crédito se registra solo en `payable_applications`; no se crea un segundo evento de consumo en `supplier_credit_ledger`.
- El lock abarca obligación y fuente (pago o crédito) en orden determinista. Recalcular acumulados bajo lock evita que dos transacciones concurrentes gasten el mismo saldo.

## 6. Ledger de crédito del proveedor

El saldo disponible por comercio/proveedor/moneda se deriva de los asientos reconocidos, menos:
- aplicaciones netas registradas en `payable_applications`;
- reintegros efectivamente recibidos que reducen el crédito;
- reversiones compensatorias válidas.

Cada asiento es append-only, con fuente tipada e idempotencia. El signo de `amount_delta` depende del tipo de evento y debe estar definido por CHECK:
- creación/reconocimiento de anticipo, excedente, nota de crédito, devolución reconocida o crédito emitido por reversión: positivo;
- reintegro de dinero recibido y reversión de crédito original: negativo;
- ajuste solo con motivo, autorización y signo permitido por su tipo.

Un crédito no puede ser consumido por dos aplicaciones concurrentes ni quedar negativo. Una aplicación de crédito y el asiento fuente deben pertenecer al mismo comercio, proveedor y moneda. Las proyecciones de saldo son reconstruibles desde ledger y aplicaciones.

## 7. Reversión parcial o total de pago

Se separan dos conciliaciones independientes para evitar confundir el origen de los fondos con su destino de restitución.

### 7.1 Descomposición de la reversión por fuente original

Para una reversión confirmada:

`reversal.amount = SUM(reversal_components.amount)`

Cada componente referencia un componente original del mismo pago. El acumulado confirmado de reversiones por componente original no supera el importe original de ese componente. La suma confirmada de expedientes tampoco supera el total original del pago.

La reversión de la aplicación/anticipo original se concilia con el expediente:
- las aplicaciones originales se compensan mediante filas `application_kind='reverse'`;
- el crédito original de anticipo/excedente se compensa mediante asiento `reversal`;
- no se modifica ni elimina la fuente original;
- la parte ya aplicada y la parte reconocida como crédito no pueden compensarse dos veces.

### 7.2 Destino de restitución por componente

Los detalles de reversión se particionan en exactamente uno de estos destinos:

`amount = cash_refund + supplier_account_credit + payment_not_settled`

Cada término representa la suma de detalles cuyo `settlement_type` correspondiente es ese destino; para cada detalle solo existe un tipo:
- `cash_refund`: el dinero fue recibido efectivamente; exactamente un movimiento entrante de caja o fondos.
- `supplier_account_credit`: el proveedor reconoce el importe como crédito para futuras compras; exactamente un asiento positivo `payment_reversal_credit_issued`, sin movimiento de caja/fondos.
- `payment_not_settled`: el pago electrónico original no llegó a liquidarse y existe evidencia; se revierte el movimiento saliente pendiente, sin ingreso ni crédito.

La suma de los tres destinos equivale al importe del expediente. Ningún componente puede tener simultáneamente movimiento entrante y crédito emitido. La solicitud de reversión no acredita restitución. La exclusión cruzada se valida bloqueando el componente original y el detalle de reversión en la misma transacción, además de índices únicos parciales en cada ledger y validación diferible al COMMIT.

La reversión de aplicaciones/crédito original y el destino de restitución son dimensiones distintas: compensar una deuda no demuestra que el proveedor haya devuelto dinero. Deben quedar ambas conciliadas sin doble reconocimiento.

## 8. Asignaciones de costos de adquisición

Un gasto fuente puede distribuirse entre varias recepciones o renglones. La prohibición es duplicar el efecto o superar el importe capitalizable aprobado, no crear más de una fila por gasto.

`allocated_net_by_source <= capitalizable_amount_approved_by_policy`

Reglas:
- `expense_id` identifica la fuente interna cuando existe; no debe tener UNIQUE simple porque impediría prorrateo entre múltiples destinos.
- `source_amount` es snapshot de la fuente, repetido en las filas de distribución; no se suma por fila.
- `allocated_amount` es el importe asignado a cada destino y la suma neta descuenta reversiones válidas.
- La idempotencia evita repetir la misma asignación; un lock de la fuente impide que asignaciones concurrentes excedan el límite agregado.
- La asignación debe pertenecer a la recepción y, si se informa, al renglón de esa recepción. La base de prorrateo queda en snapshot auditable.
- Gasto, recepción y asignación deben tener la misma moneda. No se permite conversión implícita ni tipo de cambio inventado.
- La capitalización requiere política comercial/contable explícita; hasta su aprobación, el valor permitido es cero y el gasto permanece como gasto.
- Una asignación confirmada se revierte con asiento compensatorio; no se edita ni elimina.
- Si el origen no es un `expenses` interno, falta definir una referencia externa tipada. No se permite resolverlo con `source_type/source_id` polimórfico.

La política de gastos elegibles, momento de capitalización, método de prorrateo y tratamiento de moneda siguen pendientes de aprobación; este documento no los decide.

## 9. Orden de locks y concurrencia

Se aplica la precedencia global definida en [CONTRATO_GLOBAL_ORDEN_LOCKS_PUBLICACION_EVENTOS_2026-12-21.md](CONTRATO_GLOBAL_ORDEN_LOCKS_PUBLICACION_EVENTOS_2026-12-21.md). Para compras/recepciones, la secuencia es: idempotencia y contexto tenant/política; documentos de compra/recepción/devolución y detalles ordenados por rango global e ID; proveedor y productos (maestros); inventory_balances; product_branch_cost_state; obligaciones, aplicaciones/pagos y ledger de crédito proveedor; caja/fondos; auditoría/notificaciones y resultado terminal.

El proveedor se bloquea como maestro antes de inventario/costo. Las cabeceras de pagos se incluyen en el rango documental correspondiente, pero obligaciones, aplicaciones y componentes financieros se bloquean en la clase 6 y los ledgers de caja/fondos en la clase 7. No se debe adquirir una clase anterior después de entrar a una posterior.

Dentro de cada clase, ordenar las claves de forma estable por comercio, sucursal y clave/ID; no seguir el orden accidental del payload. Reintentos solo con idempotencia persistida y sobre la transacción completa. Se conservan las claves precisas de inventario y costo de §15.

## 10. Matriz mínima de pruebas obligatorias

| Caso | Resultado esperado |
|---|---|
| Dos recepciones concurrentes intentan consumir el mismo saldo | Una espera; ninguna excede la cantidad pendiente |
| Cierre de cantidad mayor al saldo pendiente | Rechazo sin efecto parcial |
| Reapertura de cierre | Solo evento compensatorio aprobado; historia original permanece |
| Dos devoluciones concurrentes exceden cantidad elegible | Se serializan; el acumulado nunca supera lo recibido elegible |
| Recepción falla al insertar evento de costo | Rollback de recepción, stock y costo |
| Dos pagos aplican simultáneamente al mismo saldo | No se supera obligación ni fuente |
| Dos aplicaciones consumen el mismo crédito | Una espera; saldo nunca negativo |
| Reintento con misma clave y mismo hash | Devuelve resultado persistido, sin duplicar efectos |
| Misma clave con payload distinto | Conflicto, sin efecto |
| Reversión acumulada supera componente original | Rechazo |
| Reversión con dos destinos para el mismo componente | Rechazo |
| Reintegro marcado cash_refund sin dinero recibido | No se confirma entrada |
| Pago no liquidado genera ingreso/crédito | Rechazo |
| Asignaciones concurrentes superan gasto capitalizable | Se serializan; no superan el límite |
| Un gasto se distribuye en varias recepciones dentro del límite | Permitido, si la política lo autoriza |
| Fuente de costo sin tipo/documento verificable | No capitalizable hasta definir referencia tipada |
| Tenant/sucursal/proveedor/moneda incompatibles | Rechazo sin filtración ni efecto |

## 11. Pendientes explícitos que no se resuelven aquí

1. Catálogo de documentos de compra y decisión sobre pedido de compra separado en v1.
2. Catálogos de motivos/transiciones de diferencias y cierres.
3. Tratamiento de mercadería dañada/rechazada que queda en sucursal.
4. Política de valuación de devoluciones y gastos capitalizables.
5. Fuente externa tipada de costos de adquisición cuando no exista `expense_id`.
6. Política de moneda y tipo de cambio para documentos de proveedor en moneda distinta; no se permite conversión implícita.
7. Umbrales de aprobación por operación.
8. Implementación y prueba de triggers diferibles, locks, índices únicos parciales, RLS y conciliaciones.

## 12. Criterio de salida

Este contrato reduce ambigüedades de integridad agregada, pero no cierra el dominio para DDL. Antes de migrar se requiere cerrar las decisiones de §11, cotejar las claves candidatas reales y ejecutar la matriz de pruebas con PostgreSQL. No se generó SQL ni se implementó backend.



## 13. Integridad atómica de recepción/devolución con inventario y costos — 18/12/2026

La cadena completa se define en [CIERRE_CADENA_RECEPCIONES_DEVOLUCIONES_INVENTARIO_COSTOS_2026-12-18.md](CIERRE_CADENA_RECEPCIONES_DEVOLUCIONES_INVENTARIO_COSTOS_2026-12-18.md). Se establece como contrato agregado que una recepción aceptada o devolución físicamente despachada produce exactamente un movimiento y un evento de costo vinculados, con coincidencia de comercio, sucursal, producto, unidad base, signo y cantidad. El evento de costo referencia al movimiento; los detalles fuente no mantienen enlaces inversos.

La igualdad derivada de cabeceras y la magnitud/cambio de signo se comprueban mediante constraint trigger diferible al COMMIT. La transacción incluye documento, movimiento, evento, saldos/proyecciones e idempotencia. La ausencia o divergencia de cualquiera de los efectos revierte todo. La devolución física no crea crédito financiero por sí misma.

No se declara implementado el trigger ni se resuelve aquí la política contable de valuación de devoluciones.



## 14. Referencia al manifiesto físico de recepciones/devoluciones — 18/12/2026

La integridad agregada de la cadena de recepciones y devoluciones físicas se implementará conforme al [MANIFIESTO_FK_INDICES_CADENA_RECEPCIONES_DEVOLUCIONES_INVENTARIO_COSTOS_2026-12-18.md](MANIFIESTO_FK_INDICES_CADENA_RECEPCIONES_DEVOLUCIONES_INVENTARIO_COSTOS_2026-12-18.md). El manifiesto fija cinco FK exactas, cuatro índices UNIQUE parciales por fuente y un índice no único para la FK del evento de costo al movimiento. La unidad de product_cost_events se deriva de products.base_unit_id; no se duplica base_unit_id en el evento. El trigger diferible valida la igualdad con detalle y movimiento, además de sucursal, producto, signo, cantidad y existencia coordinada.

Este contrato sigue siendo especificación documental. No hay constraints, índices ni triggers desplegados; M06 permanece bloqueado hasta implementación y pruebas PostgreSQL.

## 15. Claves de bloqueo precisas para inventario y costo — 18/12/2026

Para la cadena recepción/devolución, la clase de lock de inventario corresponde a la PK de inventory_balances (business_id,branch_id,product_id); la clase de lock de costo corresponde a la PK de product_branch_cost_state (business_id,branch_id,product_id). El orden es inventario y luego costo, con claves ordenadas por comercio/sucursal/producto. Antes se bloquea la fila products por (business_id,product_id) para congelar base_unit_id y tracks_stock. Se conserva la precedencia global: documentos fuente, maestros (producto), inventario y costo, y luego obligaciones/pagos/caja-fondos. No se adquiere costo antes de inventario.

Si una fila de proyección no existe, se inicializa idempotentemente y se relee/bloquea en una sentencia posterior; no se considera bloqueada una fila inexistente. En READ COMMITTED, después de esperar un lock se relee en una nueva sentencia. Solo se bloquean las proyecciones para productos tracks_stock=true.

El contrato de devolución física se limita a productos inventariables en v1; la política de valuación monetaria del evento de devolución continúa pendiente y no se deduce de estas claves de lock.