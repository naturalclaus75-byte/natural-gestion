# Auditoría monetaria de devoluciones inventariables y reversiones parciales

**Fecha:** 19 de diciembre de 2026.  
**Estado:** auditoría documental; no constituye aprobación contable, DDL ni implementación.  
**Alcance:** devolución física a proveedor, devolución comercial/física de cliente, reversión integral y parcial de eventos monetarios y de inventario.

## 1. Dictamen ejecutivo

La documentación permite cerrar invariantes de cantidad, procedencia y compensación, pero no aprobar una valuación monetaria uniforme para las devoluciones inventariables.

Se separan cuatro hechos:
1. Devolución comercial de cliente: reconoce el importe aprobado como crédito para futuras compras, calculado con snapshots de la venta; no es por sí misma entrada física de inventario.
2. Recepción física de devolución de cliente: solo la cantidad recibida y aceptada como utilizable incrementa stock; condición dañada/no vendible o no retornada no genera entrada.
3. Devolución física a proveedor: salida de mercadería previamente aceptada y disponible en sucursal; conserva el costo unitario snapshot de origen, pero no crea automáticamente crédito financiero.
4. Reversión: compensa un evento/documento original mediante nuevos asientos append-only; no equivale a una devolución comercial ni autoriza reescribir historia.

La valuación de customer_return y supplier_return, así como el prorrateo monetario de reversiones parciales, permanecen bloqueados.

## 2. Devolución física a proveedor

### 2.1 Invariantes de cantidad y fuente

Por cada detalle de recepción:
- la cantidad acumulada despachada a proveedor no puede superar la cantidad aceptada menos devoluciones previamente despachadas y no revertidas;
- se bloquea el detalle de recepción original y se serializan despachos concurrentes;
- el despacho exige existencia física disponible en sucursal, descontando reservas;
- cada detalle despachado genera exactamente un movimiento negativo y un evento de costo tipado, de forma atómica e idempotente;
- borradores no generan ledgers; un borrador puede cancelarse; un despacho confirmado es inmutable y cualquier corrección posterior es compensatoria;
- la fuente sigue siendo purchase_return_item_id y su cadena de compra/recepción, sin referencias polimórficas.

El snapshot de costo de origen es evidencia histórica obligatoria y no debe reemplazarse por el costo actual. Sin embargo, conservarlo no determina por sí solo el value_delta del evento supplier_return.

### 2.2 Alternativas monetarias no aprobadas

Deben evaluarse por separado:
- **A. Reversión del valor histórico de recepción:** usar el costo snapshot original para retirar el valor atribuible a las unidades devueltas.
- **B. Efecto según método vigente:** aplicar el método de costeo vigente por sucursal/producto, manteniendo el snapshot de origen solo como trazabilidad.
- **C. Tratamiento por causa/estado:** distinguir devolución por rechazo/calidad, daño posterior, error de recepción o devolución comercial acordada.

No se selecciona ninguna alternativa por intuición. No se presume que value_delta sea cantidad devuelta multiplicada por el snapshot de costo, ni que el método vigente pueda recalcular una devolución histórica sin política explícita.

La nota de crédito del proveedor, el reintegro y la aplicación a obligaciones siguen siendo eventos financieros separados del despacho físico.

## 3. Devolución de cliente: crédito, recepción física y costo

### 3.1 Crédito comercial

- El crédito reconocido se calcula con snapshots comerciales de la venta original y el importe aprobado.
- El crédito es para futuras compras del mismo cliente/comercio; no se convierte automáticamente en efectivo ni movimiento de caja.
- El crédito puede reconocerse según la devolución comercial confirmada, aunque la mercadería todavía no haya sido recibida físicamente.
- El importe de crédito no puede usarse como sustituto del valor de inventario ni como base implícita de value_delta.

### 3.2 Cantidades físicas

Por cada renglón original de venta:
- la suma de cantidades devueltas confirmadas, neta de reversiones válidas, no supera la cantidad originalmente vendida;
- la suma de recepciones físicas no supera la cantidad devuelta pendiente de recepción;
- solo la cantidad efectivamente inspeccionada y aceptada como utilizable genera entrada positiva;
- recepciones parciales se admiten; cada recepción aceptada se registra una sola vez;
- mercadería dañada o no retornada no incrementa stock;
- la sucursal receptora puede diferir de la sucursal de venta y gobierna saldo y costo local.

La cantidad recibida aceptada y la condición vendible son invariantes de inventario independientes del importe de crédito.

### 3.3 Valuación del evento customer_return

Alternativas abiertas:
- **A. Restaurar costo de salida histórico:** recuperar el costo snapshot atribuido a la porción vendida, conservando la trazabilidad del evento sale_issue o negative_stock_provisional.
- **B. Costo vigente al retorno:** valorar la entrada al método actual de la sucursal.
- **C. Política por condición y trazabilidad:** aplicar reglas distintas a mercadería vendible, reacondicionable, dañada o sin correspondencia inequívoca con una salida histórica.

No se aprueba ninguna. El precio/importe acreditado al cliente no es costo de inventario. Tampoco se debe asignar automáticamente a una devolución que entra a otra sucursal el costo vigente de la sucursal de venta.

Debe definirse cómo se trata una devolución cuando la venta original fue parcialmente cubierta por stock positivo y parcialmente por una capa de stock negativo provisional. No se restaura una capa ni se cancela un evento provisional por simple coincidencia de cantidad sin una regla de asignación inequívoca.

## 4. Reversiones integrales y parciales

### 4.1 Reversión integral de venta

La reversión integral de venta confirmada requiere evidencia autoritativa de no entrega/retiro para todos los renglones y compensa los eventos originales usando snapshots históricos. No recalcula costos con la política actual.

No debe confundirse con una devolución de cliente posterior a la entrega. Si existió entrega, custodia/retorno físico o devolución, se utiliza el flujo correspondiente, no una cancelación que simule que la venta nunca ocurrió.

### 4.2 Reversión parcial de evento de costo

Invariantes:
- cada evento compensatorio referencia el evento original del mismo comercio, sucursal y producto;
- signo económico opuesto, salvo regla explícita para eventos de naturaleza especial;
- cantidad acumulada compensada no supera la cantidad original en magnitud;
- valor acumulado compensado no supera el valor original neto de compensaciones anteriores;
- se bloquea el evento original y se calcula el remanente dentro de la transacción;
- cada compensación es append-only, idempotente y correlacionada con su movimiento compensatorio cuando el original tuvo efecto físico;
- una compensación valuatoria pura no inventa movimiento físico.

La reversión parcial requiere definir cómo se prorratea el importe original, cómo se conserva el residuo y cómo se limita la suma acumulada. Un CHECK por fila no asegura el límite agregado.

### 4.3 Candidata técnica de prorrateo, no aprobada

Para un evento original con cantidad absoluta Q y valor absoluto V, una fracción acumulada compensada q_acum podría calcularse así:
- importe acumulado objetivo = redondeo monetario de V × q_acum / Q;
- importe del tramo actual = importe acumulado objetivo menos importe ya compensado;
- el último tramo que completa Q absorbe el residuo y debe dejar el total compensado exactamente igual a V.

Es solo una candidata algebraica. No se aprueba hasta fijar moneda/escala histórica, precisión intermedia, modo de empate, momento de redondeo, tratamiento de Q=0, V=0, unit_cost NULL y eventos valuatorios no proporcionales a cantidad. No se deben redondear tramos de forma independiente si ello permite que la suma supere o quede por debajo del original.

## 5. Reversión de una devolución de cliente

El contrato físico existente separa reversión del crédito reconocido, salida física de mercadería que efectivamente había ingresado y continúa disponible, reversión del evento customer_return y compensación independiente de puntos del Club.

Cierres:
- el crédito solo puede revertirse si sigue disponible o si sus aplicaciones futuras pueden revertirse válidamente; no se crea saldo deudor implícito;
- el movimiento compensatorio de inventario referencia el movimiento positivo original y no supera su remanente no compensado;
- el evento compensatorio de costo referencia el customer_return original y conserva su base histórica;
- si el bien ya fue vendido, consumido, transferido o no está físicamente disponible, se rechaza la reversión física; no se fuerza stock negativo;
- devolución dañada/no ingresada no origina movimiento ni evento de costo que luego haya que revertir.

La reversión de la devolución no debe confundirse con la reversión de la venta original. La primera deshace efectos de la devolución; la segunda solo corresponde al supuesto de cancelación integral con no entrega acreditada.

## 6. Concurrencia, locks e idempotencia

Como mínimo:
- devolución proveedor: lock de compra/renglón, recepción original y detalle, producto, saldo y estado de costo; serializar el acumulado devuelto;
- devolución cliente: lock de venta/renglón original, devolución/renglón, recepción física y saldo/costo de sucursal receptora;
- reversión parcial: lock del evento original y de su movimiento original cuando corresponda; calcular remanente tras adquirir lock;
- reversión de devolución: lock de devolución/renglones, crédito/asientos y movimientos/eventos originales, inventario/costo y lotes de Club según orden global;
- clave idempotente, inserción de documento/eventos y actualización de proyecciones en la misma transacción;
- reintento con misma clave y mismo hash devuelve resultado persistido; misma clave con contenido distinto es conflicto.

Las operaciones multi-renglón deben ser atómicas: si un componente no puede compensarse, no se confirma una parte de la reversión.

## 7. Brechas del modelo físico

1. product_cost_events no tiene currency_code propio ni referencia histórica inmutable demostrada para value_delta; negative_stock_cost_layers presenta la misma brecha.
2. No está definida la escala monetaria histórica de cada evento ni la precisión intermedia para prorrateo.
3. El snapshot de costo de origen de devolución a proveedor se conserva, pero falta aprobar su relación con el valor retirado del inventario.
4. No existe regla aprobada de valuación para customer_return, especialmente con sucursal receptora distinta y ventas cubiertas/no cubiertas por stock.
5. La cardinalidad entre evento original y compensaciones parciales exige índice no único de referencia y control agregado serializado; no imponer unicidad simple a reversal_of_event_id.
6. Debe cerrarse el catálogo de tipos de reversión para distinguir reversión de venta, reversión de devolución, compensación física y ajuste valuatorio; no reutilizar una fuente tipada ambiguamente.
7. La candidata de prorrateo exige tratamiento explícito de residuo, importes cero y eventos cuya magnitud no sea proporcional a cantidad.
8. Faltan pruebas PostgreSQL reales de sobre-devolución concurrente, doble recepción, sobre-reversión parcial, residuo final, idempotencia y rollback total.

## 8. Matriz de estado

| Área | Cantidad/fuente | Valuación |
|---|---|---|
| Devolución a proveedor | Invariantes documentados; validar acumulado contra recepción y stock disponible | Abierta; snapshot de origen no determina fórmula |
| Devolución de cliente | Venta menos devoluciones netas; recepción aceptada separada | Abierta; no usar precio de venta como costo |
| Reversión integral de venta | Contrato de no entrega y compensación histórica | Snapshot histórico; sin repricing |
| Reversión parcial de costo | Acumulado bajo lock, no exceder original | Prorrateo/residuo/moneda/redondeo pendientes |
| Reversión de devolución | Crédito, stock, costo y Club separados | Compensar valores originales; reglas de remanente y moneda pendientes |

## 9. Criterio de salida

Antes de aprobar DDL monetario deben resolverse las alternativas de costo de devoluciones, moneda snapshot, precisión y redondeo, algoritmo de prorrateo/residuo y pruebas concurrentes. Se pueden especificar y probar por separado invariantes de cantidad, fuente, signo, correlación e idempotencia.

**Estado real:** solo documentación. No se generó DDL, no se modificó PostgreSQL, no se ejecutó el harness ni se habilitó M06.
