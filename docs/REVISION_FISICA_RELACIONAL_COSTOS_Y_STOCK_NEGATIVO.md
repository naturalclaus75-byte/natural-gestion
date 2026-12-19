# Revisión física relacional — costos y regularización de stock negativo

**Fecha:** 18 de diciembre de 2026.  
**Estado:** revisión documental complementaria al dominio de inventario; no es DDL ni prueba PostgreSQL.  
**Fuentes:** diccionario físico de catálogo/precios/costos e inventario/movimientos, compras/proveedores, matriz relacional y reglas operativas.

## 1. Dictamen

El diccionario de costos distingue proyección de costo, eventos append-only, capas de costo provisional y regularizaciones. Sin embargo, `product_cost_events.source_type/source_id/source_line_id` y `negative_stock_cost_regularizations.receipt_source_type/receipt_source_id/receipt_source_line_id` son referencias polimórficas sin FK. Deben sustituirse por fuentes tipadas.

El evento de costo también debe quedar vinculado al movimiento de inventario que acompaña cuando la operación afecta stock. La dirección será: evento de costo → movimiento de inventario; el movimiento no guarda una FK inversa al evento, evitando una relación circular.

## 2. Claves candidatas requeridas

- `product_branch_cost_state`: PK/UNIQUE `(business_id,branch_id,product_id)`.
- `product_cost_events`: `(business_id,branch_id,product_id,id)`; UNIQUE por secuencia y clave idempotente.
- `negative_stock_cost_layers`: `(business_id,branch_id,product_id,id)`; UNIQUE por evento de costo que origina la capa.
- `negative_stock_cost_regularizations`: `(business_id,branch_id,product_id,id)`; UNIQUE por idempotency key.
- `negative_stock_cost_regularization_items`: `(business_id,regularization_id,id,negative_stock_cost_layer_id)`.
- Detalles fuente: claves tenant-safe y de producto/sucursal conforme al contrato de inventario.

## 3. product_cost_events: fuentes tipadas

Eliminar `source_type/source_id/source_line_id`. Definir FK nullable:
- `purchase_receipt_item_id`
- `sale_item_id`
- `sale_return_receipt_id`
- `purchase_return_item_id`
- `inventory_adjustment_item_id`
- `stock_transfer_dispatch_item_id`
- `stock_transfer_receipt_item_id`
- `negative_stock_cost_regularization_item_id`
- `costing_policy_history_id`
- `reversal_of_event_id`

Agregar `inventory_movement_id UUID NULL` para el movimiento físico correlacionado cuando aplique. FK compuesta asegura mismo comercio, sucursal y producto. No se agrega FK inversa a inventory_movements.

CHECK por `event_type` define fuente obligatoria:
- purchase_receipt → purchase_receipt_item.
- sale_issue / negative_stock_provisional → sale_item.
- adjustment → inventory_adjustment_item.
- transfer_out → stock_transfer_dispatch_item.
- transfer_in → stock_transfer_receipt_item.
- negative_stock_regularization → negative_stock_cost_regularization_item.
- policy_transition → costing_policy_history.
- reversal → reversal_of_event_id.
- devoluciones → detalle de recepción/devolución correspondiente.

Cuando el evento tiene movimiento de inventario asociado, `inventory_movement_id` es NOT NULL y coincide en comercio/sucursal/producto y origen. Eventos de política o ajustes puramente valuatorios pueden no tener movimiento físico, pero deben tener fuente tipada y motivo.

UNIQUE parcial por fuente/efecto evita duplicar el mismo evento. El orden `sequence_number` es monotónico por comercio/sucursal/producto. Ledger append-only.

## 4. Capas de costo provisional

- `negative_stock_cost_layers.source_cost_event_id` → evento de costo del mismo comercio/sucursal/producto.
- `source_movement_id` → movimiento de inventario del mismo comercio/sucursal/producto.
- La capa se crea una sola vez por evento provisional.
- La cantidad original es positiva e inmutable; el remanente se deriva de detalles de regularización.
- La secuencia FIFO debe ser determinista por evento/fecha e id; no seleccionar arbitrariamente desde cliente.

## 5. Regularizaciones: recepción tipada

Reemplazar `receipt_source_type/receipt_source_id/receipt_source_line_id` por:
- `purchase_receipt_item_id UUID NULL`
- `stock_transfer_receipt_item_id UUID NULL`

CHECK XOR exige exactamente una fuente. Las FK compuestas incluyen comercio, sucursal y producto, ya sea con columnas redundantes o constraint trigger diferible. La fuente debe corresponder a la recepción de stock que está cubriendo la capa negativa.

El detalle `negative_stock_cost_regularization_items` referencia regularización y capa del mismo comercio/sucursal/producto. UNIQUE por regularización/capa impide consumir la misma capa dos veces en una misma regularización.

## 6. Invariantes transaccionales

1. Recepción de compra/transferencia bloquea producto/sucursal, capas FIFO y secuencia de costo.
2. Una recepción puede cubrir primero stock negativo; solo el excedente incrementa stock positivo.
3. Cantidad aplicada a negativo + cantidad que entra a stock positivo = cantidad recibida.
4. Cantidad regularizada acumulada por capa ≤ cantidad original de la capa.
5. Diferencia de valuación se calcula con costo real de recepción menos costo provisional atribuido; no se reescriben ventas ni movimientos originales.
6. Evento de costo, movimiento de inventario, regularización y proyección se confirman juntos o se revierten todos.
7. Reintentos con la misma idempotency key devuelven resultado original; misma clave con payload distinto genera conflicto.
8. Bloqueos se ordenan por comercio, sucursal, producto, secuencia de evento y capa para evitar deadlocks.

## 7. Casos de aceptación

- Evento de costo con fuente de otro comercio/sucursal/producto: rechazo.
- Evento de costo stock-affecting sin movimiento correlacionado: rechazo.
- Movimiento de inventario sin evento de costo cuando el tipo requiere valuación: rechazo/revisión.
- Misma fuente crea dos eventos de costo del mismo efecto: rechazo.
- Capa negativa creada dos veces para el mismo evento provisional: rechazo.
- Dos recepciones concurrentes no regularizan más que cantidad pendiente de capas.
- Una capa no se regulariza por encima de su cantidad original.
- La parte que cubre negativo no se suma como stock positivo; el excedente sí.
- Reintento de recepción no duplica movimiento, evento, capa ni regularización.
- Reconstrucción de product_branch_cost_state coincide con ledger de costo y capas.

## 8. Pendientes antes del DDL

- Confirmar si una transferencia entrante puede regularizar stock negativo en destino; el contrato actual propone permitirlo si la recepción física se confirma y conserva costo origen.
- Completar tipos exactos de evento y signos para devoluciones, ajustes y transiciones de política.
- Completar constraints y triggers diferibles para cantidad y valor agregados.
- Cerrar precisión/redondeo de diferencias de costo y conciliación.
- Integrar con RLS y pruebas de concurrencia PostgreSQL.

Esta revisión es documental. No se creó DDL, migración, tabla PostgreSQL, API ni código de aplicación. No se modificó Natural Claus.


## Reconciliación documental posterior — 18 de diciembre de 2026

Al contrastar esta revisión con `DICCIONARIO_FISICO_CATALOGO_PRECIOS_COSTOS.md` vigente en `main`, se constata que `product_cost_events` y `negative_stock_cost_regularizations` ya se describen con referencias tipadas por columnas, CHECK de exclusividad según tipo de evento y FK de `product_cost_events` hacia `inventory_movement_id`. El diccionario no define los campos polimórficos `source_type/source_id/source_line_id` ni `receipt_source_type/receipt_source_id/receipt_source_line_id` señalados en el hallazgo inicial.

Por tanto, la sustitución de esas referencias se considera **resuelta en la especificación del diccionario**, no implementada en SQL. Permanecen pendientes la aprobación de las claves candidatas y tuplas FK exactas, constraints agregadas/diferibles, precisión y redondeo, pruebas y la decisión sobre regularización de stock negativo por transferencia entrante. Esta nota actualiza el estado documental sin borrar el registro histórico.


## 9. Cierre de claves de regularización y transición de política — 18/12/2026

Esta sección resuelve las tuplas fuente que habían quedado parciales en §5. Prevalece sobre la nota anterior de completar claves candidatas, sin convertir el diseño en DDL.

### 9.1 `negative_stock_cost_regularization_items`

- Declarar UNIQUE `(business_id,id)` en el detalle para la FK tenant-safe desde `product_cost_events`.
- Mantener la clave candidata de pertenencia UNIQUE `(business_id,regularization_id,id,negative_stock_cost_layer_id)` y la unicidad funcional por `(business_id,regularization_id,negative_stock_cost_layer_id)`.
- FK del evento: `(business_id,negative_stock_cost_regularization_item_id)` → `negative_stock_cost_regularization_items(business_id,id)`.
- Índice hijo UNIQUE parcial en `product_cost_events`: `(business_id,negative_stock_cost_regularization_item_id) WHERE negative_stock_cost_regularization_item_id IS NOT NULL`. Una regularización de detalle genera como máximo un evento de costo.
- No agregar `branch_id` ni `product_id` redundantes al detalle. Un constraint trigger diferible al COMMIT resuelve el detalle → cabecera `negative_stock_cost_regularizations` → capa `negative_stock_cost_layers` y verifica igualdad de `business_id/branch_id/product_id` entre cabecera, capa, evento y producto; verifica además que la recepción fuente tipada de la cabecera pertenece a la misma sucursal/producto y que la cantidad/valor del detalle respeta la cantidad pendiente de la capa. La FK tenant-safe al detalle no pretende probar por sí sola sucursal/producto.
- FK de detalle a cabecera y capa, y FK de evento a detalle: `ON DELETE RESTRICT ON UPDATE RESTRICT`.

### 9.2 `costing_policy_history`

- Declarar UNIQUE `(business_id,id)` como clave candidata tenant-safe, además de la PK.
- FK de evento: `(business_id,costing_policy_history_id)` → `costing_policy_history(business_id,id)`.
- Índice hijo no único `(business_id,costing_policy_history_id,branch_id,product_id) WHERE costing_policy_history_id IS NOT NULL`. Una transición de política puede afectar múltiples productos y sucursales; no corresponde UNIQUE por historial ni por producto/sucursal sin una regla de granularidad adicional.
- `costing_policy_history` es un hecho de alcance comercio, no contiene `branch_id` ni `product_id`. El servicio de transición debe determinar el conjunto de productos/sucursales afectados, crear un evento por cada par realmente alcanzado y validar que el método/estrategia y la fecha efectiva corresponden a la versión publicada. La FK acredita la transición del mismo tenant; el servicio/trigger diferible valida su alcance sobre cada evento.
- FK con `ON DELETE RESTRICT ON UPDATE RESTRICT`.

El evento `policy_transition` puede ser puramente valuatorio y no exige `inventory_movement_id`; el resto de su fuente tipada, motivo y efecto debe permanecer auditable. No se crea FK falsa que atribuya sucursal/producto al historial de política.

## 10.1 Reconciliación monetaria posterior — 19/12/2026

La revisión específica [AUDITORIA_MONETARIA_AJUSTES_TRANSFERENCIAS_TRANSICION_COSTEO_2026-12-19.md](AUDITORIA_MONETARIA_AJUSTES_TRANSFERENCIAS_TRANSICION_COSTEO_2026-12-19.md) examinó el costo de origen en transferencias, ajustes por motivo y transición entre `last_cost` y `weighted_average`.

**Aclaración de estado:** la frase de §8 que indica que el contrato “propone permitir” regularización de stock negativo mediante transferencia entrante registra una alternativa de diseño, no una decisión aprobada. Prevalece el bloqueo posterior de las auditorías cuantitativas: `transfer_in` no puede consumir capas negativas hasta que se aprueben su fórmula de valuación, asignación FIFO, relación con tránsito y tratamiento de diferencia contra el costo provisional.

También permanece sin algoritmo aprobado la transición de método, incluida la inicialización de costo por sucursal/producto y el tratamiento de capas negativas abiertas. No se crean reglas monetarias por inferencia.
 
## 10. Auditoría cuantitativa posterior — 18/12/2026

La auditoría [AUDITORIA_INVARIANTES_CUANTITATIVOS_LEDGERS_COSTOS_2026-12-18.md](AUDITORIA_INVARIANTES_CUANTITATIVOS_LEDGERS_COSTOS_2026-12-18.md) precisa las igualdades de cantidad de venta cubierta/no cubierta, consumo FIFO de capas y reparto de recepción entre regularización y stock positivo. La diferencia de costo por capa se expresa como fórmula algebraica candidata, no como política contable aprobada.

La auditoría mantiene abiertos el redondeo y moneda snapshot de valuación, `value_delta` por tipo, devolución inventariable, reversos parciales monetarios, transición entre métodos y regularización mediante transferencia entrante. No se debe traducir esos puntos a CHECK/trigger monetario definitivo hasta su aprobación. El avance es documental; no hay SQL ni ejecución PostgreSQL y M06 permanece bloqueado.


## 11. Auditoría monetaria de devoluciones y reversiones parciales — 19/12/2026

La auditoría [AUDITORIA_MONETARIA_DEVOLUCIONES_REVERSOS_PARCIALES_2026-12-19.md](AUDITORIA_MONETARIA_DEVOLUCIONES_REVERSOS_PARCIALES_2026-12-19.md) precisa que:
- purchase_return_item_id conserva la cadena de recepción y el snapshot de costo de origen, pero la fórmula de valor de salida a proveedor no está aprobada;
- sale_return_receipt_id solo origina entrada física/costo cuando la recepción está aceptada como utilizable; el importe de crédito al cliente no es costo;
- la valuación de devolución de cliente no está resuelta para costo histórico, costo vigente, otra sucursal ni capas negativas;
- las reversiones parciales deben bloquear el evento original y limitar cantidad/valor acumulados; prorrateo, residuo, moneda y redondeo permanecen abiertos.

No se agregan FK/índices ni se propone DDL monetario nuevo. M06 permanece bloqueado.


## 12. Conciliación integral de ledgers — 19/12/2026

La auditoría [AUDITORIA_CONCILIACION_INTEGRAL_LEDGERS_INVENTARIO_COSTOS_2026-12-19.md](AUDITORIA_CONCILIACION_INTEGRAL_LEDGERS_INVENTARIO_COSTOS_2026-12-19.md) fija la separación entre fuente tipada, ledger físico, ledger de costo y proyecciones.

Se mantiene como control estructural que los eventos físicos de costo deben apuntar al movimiento que representa la misma fuente/efecto. No se presupone una cardinalidad uno-a-uno para todos los tipos: la venta puede particionarse entre sale_issue y negative_stock_provisional compartiendo un movimiento. Las proyecciones se comparan al mismo corte y bajo secuencias propias.

Se detecta una brecha previa al DDL: no se identifica un evento/baseline tipado de saldo inicial por producto/sucursal. También falta cotejar el ledger completo de reservas. La conciliación monetaria sigue bloqueada por fórmulas, moneda, redondeo y transición de métodos. No se crea DDL ni se habilita M06.
