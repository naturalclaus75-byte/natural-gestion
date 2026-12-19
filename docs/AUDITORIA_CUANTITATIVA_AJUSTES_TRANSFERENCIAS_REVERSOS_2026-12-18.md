# Auditoría cuantitativa de ajustes, transferencias y reversiones

**Fecha:** 18 de diciembre de 2026.  
**Estado:** revisión documental de invariantes de cantidad y correlación; no es DDL, implementación ni aprobación contable.  
**Fuentes principales:** `DICCIONARIO_FISICO_INVENTARIO_MOVIMIENTOS.md`, `DICCIONARIO_FISICO_CATALOGO_PRECIOS_COSTOS.md`, `REGISTRO_FUENTES_TIPADAS_LEDGERS_INVENTARIO_COSTOS_2026-12-18.md`, `AUDITORIA_INVARIANTES_CUANTITATIVOS_LEDGERS_COSTOS_2026-12-18.md` y contrato tipado de reversión integral de venta.

## 1. Dictamen

Se pueden fijar invariantes cuantitativos de cantidad para ajustes físicos, despachos/recepciones de transferencias y compensaciones. No se puede cerrar todavía una fórmula monetaria común para estos dominios.

Se distinguen:
- **Efecto físico:** movimiento append-only y variación de saldo por sucursal.
- **Efecto de valuación:** evento de costo, cuando corresponda, sin inferir que su `value_delta` sea cantidad por costo unitario.
- **Tránsito:** cantidad despachada que aún no ingresó a destino ni tiene diferencia resuelta.
- **Compensación:** nuevo evento/movimiento vinculado al original, sin editar el historial.

## 2. Ajustes de inventario

### 2.1 Ajuste confirmado

Para cada detalle de ajuste:
- `S`: saldo físico revalidado por servidor bajo lock al confirmar.
- `K`: cantidad física contada y aceptada.
- `Δ = K - S`: diferencia que aplica el ajuste.
- El snapshot inicial de preparación se conserva como evidencia, pero no sustituye a `S` si el saldo cambió antes de confirmar.
- Si `Δ > 0`, el movimiento `adjustment` es positivo; si `Δ < 0`, es negativo; si `Δ = 0`, no se crea movimiento ni evento de cantidad.
- La cantidad del movimiento debe ser exactamente `Δ`, en unidad base del producto.
- Un renglón confirmado genera como máximo un movimiento físico; si el ajuste afecta valuación, su evento de costo se correlaciona con ese movimiento y con el mismo detalle.
- Ajustes de varios productos se confirman atómicamente o no se confirma ninguno.
- El detalle no puede modificar directamente `inventory_balances`; la proyección se actualiza en la transacción del movimiento.
- Productos con `tracks_stock=false` no admiten este ajuste de inventario.

### 2.2 Conteos y conciliación

- Conteo presentado no altera stock.
- Solo renglones incluidos y aceptados pueden producir ajuste.
- Un producto ausente del conteo no equivale a cantidad cero.
- La diferencia se calcula contra el saldo teórico al corte, incorporando movimientos posteriores si el método de conteo no congeló el alcance.
- Si no puede reconstruirse un corte consistente, no se aplica el ajuste.
- La conciliación de toda la sesión, sus ajustes, movimientos, eventos de costo aplicables y proyecciones es atómica.
- Una sesión conciliada es inmutable; toda corrección posterior requiere un nuevo ajuste trazable.

### 2.3 Límite monetario

El snapshot `cost_snapshot` y la política de costo vigente sirven de evidencia de valuación, pero no definen por sí solos `value_delta`. Quedan abiertos el tratamiento de faltantes, sobrantes, mermas, ganancias, daños, ajustes exclusivamente valuatorios y su relación con capas de stock negativo. No se debe escoger una fórmula `Δ × cost_snapshot` sin aprobación del método de costeo y de la política contable.

## 3. Transferencias entre sucursales

### 3.1 Conservación física y tránsito

Por renglón de transferencia, usando cantidades base acumuladas:
- `D`: cantidad total despachada.
- `A`: cantidad efectivamente recibida y aceptada como inventariable.
- `L`: cantidad de diferencias cuya resolución quedó confirmada y descontada del tránsito.
- `T`: cantidad que permanece en tránsito.

Invariante:
`D = A + L + T`, con `D, A, L, T >= 0`.

Además:
- `D <= approved_quantity`.
- `A + resolved_difference_quantity <= D`.
- La suma de recepciones parciales aceptadas nunca supera la cantidad despachada.
- Una recepción dañada/no aceptada no incrementa stock disponible de destino.
- El tránsito no forma parte del stock físico ni de la disponibilidad de ninguna sucursal.
- Despacho: un movimiento `transfer_out` negativo en origen por la cantidad realmente despachada; el tránsito aumenta por esa misma cantidad.
- Recepción: un movimiento `transfer_in` positivo en destino solo por la cantidad aceptada; el tránsito disminuye por esa misma cantidad.
- La recepción parcial no vuelve a reducir el stock de origen.
- Una transferencia solo puede cancelarse antes del primer despacho. Después, toda corrección se representa mediante recepción, resolución de diferencia o transferencia compensatoria.
- El cierre exige `T = 0` y que todas las diferencias estén resueltas. No se permite cerrar cantidades inexplicadas.

### 3.2 Eventos de costo y conservación de snapshots

- `transfer_out` y `transfer_in` son eventos de costo tipados y correlacionados con sus respectivos movimientos.
- El despacho congela `origin_unit_cost_snapshot`; las recepciones parciales conservan ese snapshot y no lo recalculan con el costo previo del destino.
- La cantidad del evento de costo de salida debe corresponder a la cantidad despachada; la del evento de entrada, a la cantidad aceptada que ingresa a destino.
- El costo de origen no debe ser reemplazado por el costo promedio anterior del destino al recibir la mercadería.
- Flete y otros cargos no se capitalizan automáticamente: solo se incorporan por política explícita de capitalización y prorrateo.

### 3.3 Bloqueos monetarios y de stock negativo

No queda aprobado:
- si una recepción de transferencia en destino puede consumir capas negativas abiertas;
- cómo se distribuye una recepción entre capas negativas y excedente positivo;
- cómo se contabiliza una diferencia reconocida como pérdida/daño, una devolución a origen o una recepción tardía;
- si el valor en tránsito se conserva como subledger separado o se representa únicamente mediante las proyecciones ya previstas;
- el tratamiento de cambios de método de costeo entre despacho y recepción.

Por tanto, no se deriva `value_delta` de `quantity_delta × origin_unit_cost_snapshot` ni se presume que `transfer_in` regulariza stock negativo. Las reglas de cantidad anteriores sí son exigibles independientemente de esas decisiones monetarias.

## 4. Reversiones y compensaciones

### 4.1 Reversión física

Para un movimiento original de cantidad `q_o` y una o más compensaciones:
- cada compensación física debe tener el signo opuesto al movimiento original;
- cada compensación referencia el movimiento original, con mismo tenant, sucursal y producto;
- la suma acumulada de cantidades compensadas en valor absoluto no puede superar `|q_o|`;
- una compensación parcial no se fuerza a igualar el original completo;
- el saldo se actualiza por el nuevo movimiento compensatorio, nunca reescribiendo el original;
- el servicio serializa por lock del movimiento original y verifica el remanente antes de insertar la compensación;
- idempotencia, evento compensatorio y actualización de proyección se confirman en una misma transacción.

La reversión integral de venta tiene un contrato más restrictivo: revierte la venta completa y solo cuando la evidencia autoritativa confirma que no hubo entrega/retiro ni devolución incompatible. No se debe confundir con una devolución parcial de cliente.

### 4.2 Reversión de evento de costo

- El evento `reversal` referencia el evento de costo original mediante `reversal_of_event_id`.
- Si el original tuvo efecto físico, el evento compensatorio se correlaciona con el movimiento que compensa ese efecto; si el original fue puramente valuatorio, no se inventa un movimiento.
- La suma acumulada de cantidades compensadas no puede superar la cantidad original en magnitud.
- La suma acumulada del valor compensado no puede superar el valor original en magnitud ni invertir su signo económico sin regla explícita.
- El lock del evento original serializa la verificación del remanente y evita sobre-reversión concurrente.
- La reversión integral de venta compensa los snapshots históricos del costo original; no recalcula el costo con la política actual.

### 4.3 Reversión parcial y redondeo

Sigue pendiente aprobar:
- prorrateo monetario de cada reversión parcial;
- precisión intermedia y escala de moneda;
- si se redondea por tramo o al total acumulado;
- asignación determinista del residuo a la última fracción;
- tratamiento de eventos originales con `value_delta = 0`, `unit_cost = NULL` o efectos solo valuatorios.

No se debe imponer igualdad individual entre un reverso parcial y el original completo. El control es acumulado, bajo lock y con regla monetaria aprobada.

## 5. Matriz de cierre

| Dominio | Cantidad / correlación | Valuación monetaria |
|---|---|---|
| Ajuste físico | Cerrable: `Δ = contado aceptado - saldo revalidado`; cero no genera movimiento | Abierta por motivo y método |
| Conteo | Cerrable: no afecta stock hasta conciliación atómica; corte consistente obligatorio | Hereda el bloqueo del ajuste |
| Transferencia despacho | Cerrable: salida origen = cantidad realmente despachada | Snapshot origen congelado; fórmula de valor abierta |
| Transferencia recepción | Cerrable: entrada destino = cantidad aceptada; parcial permitida | Conserva costo snapshot origen; regularización de negativo y `value_delta` abiertos |
| Tránsito | Cerrable: `D = A + L + T`, sin tránsito negativo | Modelo monetario del tránsito no cerrado |
| Diferencias | Cantidad resuelta una sola vez y sin doble conteo | Pérdida/daño/devolución a origen pendiente |
| Reversión física | Cerrable: compensación opuesta y acumulado no mayor al original | No aplica al movimiento por sí solo |
| Reversión de costo | Cantidad acumulada limitada; referencia obligatoria al original | Prorrateo, residual y redondeo pendientes |

## 5.1 Resultado de revisión monetaria posterior — 19/12/2026

La auditoría [AUDITORIA_MONETARIA_AJUSTES_TRANSFERENCIAS_TRANSICION_COSTEO_2026-12-19.md](AUDITORIA_MONETARIA_AJUSTES_TRANSFERENCIAS_TRANSICION_COSTEO_2026-12-19.md) amplía el análisis monetario:
- no existe aún una regla aprobada por motivo para sobrante, faltante, merma/daño o ajuste puramente valuatorio;
- el costo de origen de una transferencia se conserva, pero el valor monetario del tránsito carece de subledger definido;
- la fórmula de promedio ponderado en destino solo es candidata para recepción íntegra, sin capas negativas ni diferencias;
- la regularización de capas negativas mediante `transfer_in` permanece no aprobada, aunque una revisión relacional anterior la mencionara como propuesta;
- el algoritmo de transición entre `last_cost` y `weighted_average` no está definido.

No se altera el estado de los bloqueos ni se declara una fórmula monetaria productiva.

## 6. Condiciones antes de convertir a DDL

1. Completar las ecuaciones monetarias por tipo de ajuste, transferencia y reversión.
2. Resolver la interacción de transferencias entrantes con capas de stock negativo.
3. Definir la representación/conciliación monetaria del tránsito y las diferencias.
4. Aprobar moneda snapshot, precisión, redondeo y residual.
5. Validar locks, idempotencia, concurrencia, rollback y reconstrucción de proyecciones con PostgreSQL real.
6. Traducir solo invariantes aprobadas a CHECK, FK, índices y constraint triggers; las reglas agregadas requieren servicio/trigger transaccional, no CHECK fila-a-fila.

**Estado real:** revisión documental. No se generó DDL, no se modificó PostgreSQL y no se ejecutó el harness. M06 permanece bloqueado.


### Nota complementaria: devoluciones inventariables y reversiones parciales — 19/12/2026

El análisis complementario [AUDITORIA_MONETARIA_DEVOLUCIONES_REVERSOS_PARCIALES_2026-12-19.md](AUDITORIA_MONETARIA_DEVOLUCIONES_REVERSOS_PARCIALES_2026-12-19.md) confirma límites de cantidad para devolución a proveedor, devolución de cliente y compensaciones. Se distingue el crédito comercial de cliente de la entrada física aceptada, y el snapshot de costo de origen del proveedor de la valuación monetaria que aún debe aprobarse.

No se fija una ecuación de value_delta para devoluciones. El prorrateo de reversos parciales, residuo, moneda y redondeo también sigue pendiente. El avance es documental; no habilita DDL monetario ni M06.
