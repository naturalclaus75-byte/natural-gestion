# Auditoría de invariantes cuantitativos de los ledgers de inventario y costos

**Fecha:** 18 de diciembre de 2026.  
**Estado:** auditoría documental y propuesta de invariantes; no es DDL, implementación ni aprobación contable.  
**Fuentes cotejadas:** diccionarios físicos de inventario/movimientos, catálogo/precios/costos y ventas/clientes/cobros; revisión relacional de costos y stock negativo; registro de fuentes tipadas y contratos de recepción/devolución.

## 1. Dictamen

La exclusividad de fuentes y la correlación física de los ledgers están descritas documentalmente. La auditoría cuantitativa permite cerrar varias relaciones de cantidad, pero no autoriza a fijar una ecuación monetaria universal para `value_delta`.

Se separan tres niveles:

1. **Invariantes cuantitativos de cantidad:** pueden expresarse desde snapshots y cantidades fuente.
2. **Invariantes de correlación:** comparan el movimiento físico con el evento de costo que representa el mismo efecto.
3. **Valuación monetaria:** depende del método de costeo, moneda snapshot, tratamiento contable y reglas de redondeo; permanece parcialmente abierta.

No se debe convertir una propuesta algebraica en CHECK definitivo sin resolver primero sus supuestos y alcance.

## 2. Convenciones numéricas que ya constan en los diccionarios

- Cantidades base: `NUMERIC(24,9)`.
- Costos unitarios: `NUMERIC(20,6)`.
- Valores monetarios de eventos/capas: `NUMERIC(24,6)`.
- No usar FLOAT/REAL/DOUBLE ni tolerancias binarias.
- Las comparaciones entre snapshots decimales se realizan exactamente a la escala almacenada.
- El redondeo comercial ARS al múltiplo de $0,50, empate hacia arriba, se aplica en los límites documentales definidos; no se debe trasladar automáticamente a cada evento interno de valuación.
- Los eventos/capas aún necesitan moneda snapshot explícita o una referencia histórica inequívoca a la moneda funcional. El importe numérico sin moneda no es autosuficiente.

## 3. Inventario físico: cantidades y correlación

### 3.1 Movimiento

Para cada movimiento:
- `quantity_delta_base <> 0`.
- `quantity_after = quantity_before + quantity_delta_base`.
- El signo debe coincidir con `movement_type`.
- La cantidad del movimiento debe coincidir exactamente con la cantidad base efectiva del detalle fuente.
- La secuencia y los snapshots los calcula el servidor bajo lock; no se aceptan del cliente.

Para `sale_issue`, el movimiento refleja la salida física total confirmada del renglón. Los eventos de costo particionan la cantidad vendida entre la porción cubierta y la descubierta; su suma debe reconciliar con el movimiento.

### 3.2 Fracción provisional por venta

Sea:
- `Q_s`: cantidad base positiva del renglón vendido.
- `A`: cantidad disponible inmediatamente antes de confirmar la venta, calculada según el contrato de inventario/reservas y bajo el mismo lock de saldo.
- `C = min(Q_s, max(A, 0))`: porción cubierta por disponibilidad no negativa.
- `P = Q_s - C`: porción descubierta.

Invariantes propuestos:
- `Q_s > 0`, `C >= 0` y `P >= 0`.
- `C + P = Q_s`.
- `sale_issue.quantity_delta = -C`, solo si `C > 0`; si `C = 0`, no se crea evento `sale_issue`.
- `negative_stock_provisional.quantity_delta = -P`, solo si `P > 0`; si `P = 0`, no se crea evento provisional.
- `ABS(sale_issue.quantity_delta) + ABS(negative_stock_provisional.quantity_delta) = Q_s`, considerando ausente como cero.
- `P <= Q_s`.
- La suma de capas originadas por la porción provisional coincide con `P`, y cada capa nace una sola vez por evento provisional.

**Condición:** `A` debe ser la disponibilidad definida por el contrato de reservas y la política de venta, no una lectura aislada de `on_hand_quantity`. El servicio debe obtenerla bajo los locks de saldo ya especificados. La ecuación no decide si una reserva concreta se consume, libera o se excluye: eso debe respetar el flujo de fulfillment/reservas.

### 3.3 Capas de stock negativo

Para cada capa:
- `original_quantity > 0`.
- `original_provisional_value >= 0`.
- `provisional_unit_cost >= 0`.
- La cantidad regularizada acumulada no puede superar `original_quantity`.
- Remanente = `original_quantity - SUM(quantity_regularized)`, calculado sobre detalles confirmados.
- El remanente nunca puede ser negativo.
- La asignación de capas es FIFO determinista según la secuencia de costo/evento; desempate estable por identificador. No se permite selección arbitraria del cliente.

La capa original es inmutable. Las regularizaciones consumen su remanente mediante nuevos detalles.

## 4. Recepción que cubre stock negativo

Sea:
- `R`: cantidad base recibida y aceptada.
- `N`: cantidad aplicada a capas negativas.
- `E`: cantidad que ingresa a stock positivo.

Invariantes ya compatibles con el contrato:
- `R > 0`, `N >= 0` y `E >= 0`.
- `N + E = R`.
- `N` no supera la suma de remanentes elegibles de capas del mismo tenant/sucursal/producto.
- La asignación de `N` sigue FIFO determinista.
- Solo `E` incrementa el stock positivo.
- La recepción física genera su movimiento y evento de recepción una sola vez; la regularización no genera un segundo movimiento.
- La recepción, el movimiento, el evento de recepción, las regularizaciones, las capas consumidas y las proyecciones se confirman atómicamente.
- El reintento idempotente no duplica ninguno de esos efectos.

La selección de capas y el cálculo de `N` deben ocurrir bajo locks de producto/sucursal, saldo, costo y capas en el orden global documentado.

## 5. Regularización: fórmula de diferencia, no cierre monetario final

Para cada porción `q_i` asignada a una capa:
- `q_i = quantity_regularized > 0`.
- `c_p,i = provisional_unit_cost`.
- `c_r,i = receipt_unit_cost`.

La diferencia algebraica candidata es:

`D_i_raw = q_i × (c_r,i - c_p,i)`.

Y la diferencia total candidata:

`D_total_raw = SUM(D_i_raw)`.

Lectura económica propuesta:
- Si el costo real de recepción supera al provisional, la diferencia es positiva.
- Si es inferior, la diferencia es negativa.
- La regularización es valuatoria: `quantity_delta = 0`; no representa entrada/salida física.
- `cost_difference` y `total_cost_difference` deben reconciliarse con la suma de las diferencias por capa, sin duplicar el efecto de la recepción.

**No se fija aún** si `D_i^{raw}` se redondea por capa o si se suman primero los valores de precisión completa y se redondea una sola vez al total; tampoco se aprueba el modo de empate, la moneda snapshot, ni la asignación contable exacta del `value_delta`. Por eso esta ecuación es una base de revisión, no un CHECK productivo ni una decisión contable final.

El contrato debe evitar diferencias residuales acumuladas por redondeo: la suma de importes asignados a capas debe reconciliar exactamente con el importe total contabilizado, usando una regla determinista que aún debe aprobarse.

### 5.1 Propuesta coherente de ecuaciones para los cuatro eventos prioritarios

La siguiente partición es la propuesta de dominio que evita duplicar cantidades y permite reconciliar el valor del stock negativo. Es una **propuesta técnica explícita**, todavía sujeta a aprobación de moneda snapshot y redondeo; no se declara implementada.

Definiciones:
- `R`: cantidad base aceptada en la recepción.
- `Q_s`: cantidad base vendida.
- `C`: parte de la venta cubierta por disponibilidad no negativa.
- `P`: parte descubierta, con `C + P = Q_s`.
- `c_r`: costo unitario snapshot de recepción.
- `c_s`: costo unitario vigente aplicable a la porción cubierta de la venta.
- `c_p`: costo unitario provisional congelado en la capa negativa.
- `N`: cantidad de la recepción aplicada a capas negativas.
- `E`: excedente que ingresa a stock positivo, con `N + E = R`.

| event_type | quantity_delta propuesto | unit_cost propuesto | value_delta propuesto |
|---|---:|---:|---:|
| `purchase_receipt` | `+R` | `c_r` | `+R × c_r` |
| `sale_issue` | `-C`, solo si `C > 0` | `c_s` | `-C × c_s` |
| `negative_stock_provisional` | `-P`, solo si `P > 0` | `c_p` | `-P × c_p` |
| `negative_stock_regularization` | `0` | NULL (no es un costo unitario nuevo) | `-SUM(q_i × (c_r,i - c_p,i))` |

Interpretación:
- El movimiento de inventario de venta sigue siendo `-Q_s`. Los eventos `sale_issue` y `negative_stock_provisional` particionan esa cantidad; no deben duplicarla. Un movimiento se correlaciona con ambos eventos cuando `C > 0` y `P > 0`; la suma de sus cantidades absolutas debe ser `Q_s`.
- La recepción registra su cantidad aceptada completa `R` y su valor snapshot completo `R × c_r`. La distribución entre `N` y `E` no crea otra recepción ni otro movimiento.
- La capa provisional conserva el valor original `P × c_p`. Al liquidar una porción `q_i`, la diferencia de costo real contra provisional es `D_i = q_i × (c_r,i - c_p,i)`. Como el valor provisional se registró como magnitud negativa, el evento de regularización propuesto usa `-D_i`: si la recepción cuesta más, reduce el valor neto del inventario negativo; si cuesta menos, lo aumenta.
- La regularización no cambia cantidad física. La recepción ya aporta el único movimiento positivo; el evento de regularización solo corrige la valuación de la capa.
- La suma de `value_delta` de los cuatro eventos debe reconciliar con la variación de `inventory_value_positive` y `provisional_negative_value` según sus convenciones de signo y sus saldos separados. No se deben sumar esas proyecciones como si fueran una única cantidad física.

**Ejemplo de control algebraico (sin redondeo):** stock disponible 7 unidades a costo 5; venta de 10; recepción posterior de 5 unidades a costo 6. La venta se divide en `C = 7`, `P = 3`: eventos de venta `-7` y `-3`, con valores `-35` y `-15`. La recepción registra `+5` y `+30`. Se regularizan 3 unidades: `D = 3 × (6 - 5) = +3`, por lo que el evento de regularización aporta `-3`. El saldo neto de valor resultante es `35 - 35 - 15 + 30 - 3 = 12`, correspondiente a las 2 unidades positivas remanentes a costo 6. El ejemplo valida la coherencia algebraica, no fija el redondeo ni sustituye pruebas del algoritmo de costeo.

**Condiciones pendientes antes de aprobar estas ecuaciones:**
1. Confirmar que `value_delta` representa delta firmado de valor de inventario y que `provisional_negative_value` se almacena como magnitud no negativa.
2. Persistir `currency_code` (o referencia histórica inmutable equivalente) en eventos y capas.
3. Aprobar precisión intermedia, redondeo por capa vs. total, modo de empate y asignación del residuo de última capa.
4. Confirmar el costo unitario `c_s` que se congela en venta para cada método, especialmente cuando `C > 0` y coexisten capas negativas previas.
5. Validar con secuencias concurrentes y reconstrucción completa de la proyección desde los ledgers.

## 6. Correlación movimiento ↔ evento de costo

Para todo evento de costo que tenga efecto físico:
- mismo `business_id`, `branch_id` y `product_id`;
- misma fuente tipada de dominio;
- `inventory_movement_id` apunta al movimiento correspondiente;
- para venta, las cantidades valuadas de `sale_issue` y `negative_stock_provisional` se particionan y su suma absoluta coincide con el movimiento físico; para otros eventos, se compara la cantidad según el efecto de dominio;
- `sale_issue` y `negative_stock_provisional` pueden compartir el movimiento de venta y representan, respectivamente, la porción cubierta y descubierta;
- `negative_stock_regularization` y `policy_transition` no tienen movimiento físico;
- `adjustment` y `reversal` pueden carecer de movimiento solo cuando sean puramente valuatorios y el evento fuente/servicio lo demuestre.

No alcanza con dos FK independientes: el constraint trigger diferible debe comprobar que el evento y el movimiento corresponden a la misma fuente y al mismo efecto.

## 7. Reversiones parciales

- Una reversión conserva el vínculo al evento original y, cuando corresponda, al movimiento compensado.
- La cantidad acumulada compensada no puede superar la cantidad original.
- El valor acumulado compensado no puede superar el valor original en magnitud ni cambiar su signo económico sin una regla explícita.
- Para una reversión parcial, no se puede imponer igualdad de cada reverso individual con el original completo.
- El orden de aplicación y la prevención de sobre-reversión requieren serialización bajo lock del evento original; un CHECK fila-a-fila no puede garantizar el acumulado.

El criterio monetario exacto para reversos parciales (prorrateo, última fracción residual y redondeo) sigue pendiente; la reversión integral de venta conserva snapshots históricos y no recalcula costo.

## 8. Devoluciones inventariables: bloqueo contable explícito

La devolución física de cliente y la devolución física a proveedor tienen cantidades y signos físicos documentados, pero la valuación de una devolución inventariable no está aprobada de manera uniforme.

No se elige por inferencia entre:
- restaurar el costo snapshot del renglón vendido;
- aplicar el costo de salida histórico;
- aplicar el método de costo vigente;
- usar una política específica según condición/reintegrabilidad.

Hasta que se apruebe la regla:
- se puede validar tenant, producto, sucursal, unidad, condición, cantidad y correlación física;
- no se debe fijar una ecuación monetaria definitiva para `customer_return`;
- la devolución a proveedor conserva el snapshot de costo de origen, pero su impacto en costo/valuación debe seguir la política aprobada y no una suposición del trigger.

## 9. Transición de método de costeo

El diccionario admite `last_cost` y `weighted_average`, y exige una transición autorizada/versionada, pero no determina el algoritmo completo cuando hay:
- stock positivo;
- stock negativo y capas abiertas;
- recepciones que cubren capas y generan excedente;
- cambio de método con recepciones concurrentes;
- costo vigente NULL o sin historia.

Antes del DDL se requiere una estrategia determinista por estado inicial, fecha efectiva y método destino. La transición no reescribe snapshots ni eventos anteriores; si produce ajustes de valuación, deben ser eventos tipados y trazables.

## 10. Brechas y decisiones bloqueantes

| Tema | Estado | Cierre requerido |
|---|---|---|
| Cantidad de venta cubierta/no cubierta | Propuesta algebraica completa | Confirmar semántica exacta de disponibilidad/reservas en el flujo de fulfillment |
| Capas y FIFO | Invariantes de cantidad documentados | Definir secuencia/desempate exactos y pruebas concurrentes |
| Cantidad de recepción repartida | Cerrada: `N + E = R` | Validación agregada con locks |
| Diferencia de costo por capa | Fórmula candidata `q × (c_r - c_p)` | Aprobar escala, punto de redondeo y moneda |
| `value_delta` por tipo | Abierto | Catálogo de ecuaciones y convención de signo por evento |
| Devolución inventariable | Abierto | Aprobación contable de costo que vuelve/impacta |
| Reversión parcial monetaria | Abierto | Prorrateo, residual y acumulado bajo lock |
| Transición de método | Abierto | Algoritmo para stock positivo/negativo y capas abiertas |
| Moneda snapshot de eventos/capas | Abierto | Persistir código/escala o referencia histórica inmutable |
| Redondeo de valuación interna | Abierto | Regla decimal exacta, por capa y total |
| Transferencia entrante que cubre negativo | Abierto en revisión previa | Confirmar alcance v1 y conservación del costo origen |

## 10.1 Ajustes, transferencias y reversiones — auditoría complementaria

La revisión cuantitativa específica se incorpora en [AUDITORIA_CUANTITATIVA_AJUSTES_TRANSFERENCIAS_REVERSOS_2026-12-18.md](AUDITORIA_CUANTITATIVA_AJUSTES_TRANSFERENCIAS_REVERSOS_2026-12-18.md).

Cierres documentales de cantidad:
- Ajustes: `delta = cantidad_contada_aceptada - saldo_revalidado`; diferencia cero no genera movimiento. El snapshot de preparación no reemplaza el saldo revalidado bajo lock.
- Transferencias: por renglón, `despachado = recibido_aceptado + diferencia_resuelta + tránsito`; las recepciones parciales solo ingresan a destino por cantidad aceptada. El tránsito no pertenece al stock disponible de ninguna sucursal.
- Reversiones: la compensación tiene signo opuesto y vínculo al original; el acumulado compensado no puede exceder el efecto original. La validación agregada requiere lock del original.

Bloqueos monetarios conservados:
- valuación de ajustes por motivo;
- interacción de transferencias entrantes con capas de stock negativo y valuación de diferencias;
- representación monetaria del tránsito;
- prorrateo, redondeo y residuo de reversiones parciales.

Estas reglas de cantidad no aprueban `value_delta`, no permiten inferir cantidad por costo unitario y no habilitan DDL monetario.

## 11. Criterio de salida

No se debe escribir CHECK/trigger monetario definitivo hasta aprobar los bloqueos de §§5 y 8–10. Sí se puede preparar, por separado, un borrador de validaciones cuantitativas de cantidad, fuente y correlación, siempre que no incluya una fórmula monetaria aún no aprobada.

**Estado real:** auditoría documental. No se generó DDL, no se modificó PostgreSQL y no se ejecutó el harness. M06 permanece bloqueado.


## 12. Cotejo cuantitativo de devoluciones y reversiones parciales — 19/12/2026

Se agregan como invariantes de cantidad/fuente, sujetos a validación transaccional:
- proveedor: cantidad devuelta despachada acumulada por detalle de recepción ≤ cantidad aceptada original menos devoluciones netas previas;
- cliente: cantidad devuelta confirmada neta de reversiones ≤ cantidad vendida; cantidad físicamente recibida ≤ cantidad devuelta pendiente de recepción;
- solo cantidad físicamente recibida y aceptada como utilizable incrementa stock; dañada/no retornada no genera movimiento positivo;
- reversión: acumulado compensado de cantidad y valor no supera el efecto original neto de compensaciones previas, con lock del original.

Estos límites no determinan la valuación de customer_return/supplier_return. La candidata de prorrateo de reversión parcial y su residuo se documenta como no aprobada en [AUDITORIA_MONETARIA_DEVOLUCIONES_REVERSOS_PARCIALES_2026-12-19.md](AUDITORIA_MONETARIA_DEVOLUCIONES_REVERSOS_PARCIALES_2026-12-19.md). Moneda snapshot y redondeo siguen bloqueantes.


## 13. Auditoría de conciliación integral — 19/12/2026

La auditoría [AUDITORIA_CONCILIACION_INTEGRAL_LEDGERS_INVENTARIO_COSTOS_2026-12-19.md](AUDITORIA_CONCILIACION_INTEGRAL_LEDGERS_INVENTARIO_COSTOS_2026-12-19.md) consolida controles de reconstrucción:
- ledger físico: encadenamiento exacto de quantity_before/quantity_after y saldo final contra inventory_balances al mismo corte;
- fuente/movimiento/evento: correlación por fuente tipada, sucursal, producto, unidad y cantidad, respetando la partición de venta cubierta/provisional;
- proyección de reservas separada de stock físico;
- capas negativas: cantidades regularizadas acumuladas no superiores al original y FIFO determinista;
- secuencias de inventario y costos independientes; no se comparan entre sí ni se ordena por timestamp como autoridad.

Se identifica la falta de ancla documental inequívoca para saldos iniciales y el contrato de reservas aún incompleto. La conciliación monetaria integral no puede certificarse hasta aprobar value_delta, moneda snapshot, redondeo, devoluciones, ajustes, transferencias, reversos y transición de método. No hay DDL ni pruebas PostgreSQL ejecutadas; M06 sigue bloqueado.
