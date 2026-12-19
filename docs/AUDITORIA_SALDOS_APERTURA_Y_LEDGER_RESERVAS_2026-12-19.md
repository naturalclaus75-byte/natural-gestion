# Auditoría de saldos iniciales, aperturas y ledger de reservas

**Fecha:** 19 de diciembre de 2026.  
**Estado:** auditoría documental pre-DDL. No acredita tablas, constraints, servicios ni workers desplegados.  
**Dependencias:** diccionario físico de inventario/movimientos; diccionario físico de pedidos/reservas/entregas; revisión relacional de pedidos y reservas; auditoría de conciliación integral de ledgers de inventario y costos.

## 1. Dictamen ejecutivo

La documentación ya define correctamente que `inventory_movements` es el libro autoritativo de variaciones físicas, que `inventory_balances` es una proyección y que `reserved_quantity` se deriva de reservas activas, no de movimientos físicos. También existen especificaciones para `stock_reservations`, `stock_reservation_items` y `stock_reservation_events`.

El cotejo encuentra dos brechas concretas:

1. No existe todavía un contrato inequívoco que ancle el primer saldo físico de cada combinación comercio/sucursal/producto, distinga apertura de ajuste ordinario y permita reconstruir desde ese origen.
2. El ledger de reservas tiene eventos append-only, pero los detalles también contienen acumuladores mutables (`quantity_consumed_base`, `quantity_released_base`) y no definen secuencia autoritativa, ecuación de reconstrucción por evento ni un corte consistente completo. La proyección puede reconciliarse conceptualmente, pero aún no puede certificarse mediante una consulta determinista sin cerrar esos puntos.

No se recomienda crear una segunda verdad de stock ni usar `inventory_balances` como origen. Tampoco se recomienda sumar el saldo inicial y volver a contabilizarlo como movimiento ordinario.

## 2. Saldo inicial, apertura y migración

### 2.1 Casos que deben distinguirse

| Caso | Tratamiento |
|---|---|
| Migración inicial desde sistema anterior | Corte de migración documentado; saldo inicial físico por sucursal/producto y evidencia de origen. |
| Apertura de nueva sucursal | Apertura independiente por sucursal; no copiar automáticamente saldo de otra. |
| Alta de producto con existencia inicial | Apertura tipada de ese producto/sucursal; no escribir saldo directo en proyección. |
| Alta de producto sin existencia | Inicializar proyección en cero de forma controlada, sin movimiento de cantidad cero. |
| Ajuste operativo posterior | Mantener el flujo de `inventory_adjustments` ordinario; no etiquetarlo como apertura. |
| Cambio/conversión de unidad base | Migración/conversión explícita, con factor y evidencia; no simularlo como apertura repetida. |

### 2.2 Recomendación documental condicionada

Reutilizar el documento tipado existente `inventory_adjustments` / `inventory_adjustment_items` para registrar la apertura inicial, sin incorporar una tabla paralela de saldos ni una fuente polimórfica nueva. Requiere una extensión explícita y controlada de tipo/motivo de ajuste, por ejemplo `opening_balance`, y reglas que lo diferencien de un ajuste físico ordinario.

La apertura confirmada debe generar exactamente un `inventory_movements` con fuente `inventory_adjustment_item_id`, y debe quedar identificada de manera inequívoca como apertura. No se aprueba introducir un nuevo `movement_type` genérico ni permitir que el cliente elija libremente el tipo. El código `adjustment` existente puede mantenerse si la fuente y el documento permiten distinguir el subtipo de apertura; si el CHECK/XOR exige granularidad explícita, la variante de movimiento debe resolverse en la matriz de tipos antes del DDL.

Condiciones obligatorias:

- Como primera ancla de una cadena nueva, `quantity_before = 0`, `quantity_delta_base = quantity_after = opening_quantity_base`; la primera secuencia aplicada es la inicial de esa cadena. No se inserta una apertura por cantidad cero.
- La apertura es única por `business_id, branch_id, product_id` y por versión de baseline. Una segunda apertura para la misma cadena se rechaza; correcciones posteriores son ajustes/compensaciones auditadas, no reemplazo de baseline.
- La apertura conserva `NUMERIC(24,9)` en unidad base, unidad base referenciada, instante de corte, actor, evidencia/origen, motivo, autorización e idempotencia. La fecha de captura del documento no reemplaza el orden por secuencia.
- El documento debe quedar confirmado e inmutable. La apertura, el movimiento y la proyección se escriben en una sola transacción; un fallo revierte todo.
- El baseline se fija en un corte inequívoco. No se importan movimientos anteriores al corte junto con la apertura si representan las mismas cantidades. Para migrar historia completa, se importa el ledger histórico validado y no se duplica un baseline que ya esté incluido.
- En una migración con historia parcial, el baseline representa el saldo de arranque en el corte y todos los movimientos posteriores deben quedar estrictamente después de ese ancla en la secuencia autoritativa.
- El saldo inicial negativo no se admite como apertura ordinaria. Si un legado presenta negativo, se conserva como excepción de migración con expediente y aprobación específicos; no se encubre como cantidad positiva ni se infiere costo.
- `tracks_stock=false` no genera apertura ni movimiento de inventario. Una apertura no crea valuación monetaria por sí sola; el costo de arranque sigue sujeto a la política monetaria pendiente.
- La apertura no se confunde con transferencia: cada sucursal tiene su propio baseline; los saldos entre sucursales no se copian ni se compensan entre sí.

### 2.3 Riesgos que bloquean el DDL

La propuesta requiere confirmar si el subtipo `opening_balance` puede alojarse en el contrato físico vigente de `inventory_adjustments` sin alterar la semántica de conteo/ajuste. También hay que especificar la clave única parcial de apertura y cómo se conserva el baseline si se reimporta una sucursal o se restaura un tenant. No se debe fijar DDL hasta resolver la interacción con las secuencias ya existentes y el procedimiento de migración histórica.

## 3. Ledger de reservas: cotejo del esquema actual

### 3.1 Elementos ya definidos

- `stock_reservations`: cabecera por comercio/sucursal/pedido, idempotencia, vencimiento, actor confirmador, estado y correlación.
- `stock_reservation_items`: renglón de pedido/producto, cantidad reservada, consumida y liberada en unidad base.
- `stock_reservation_events`: historial append-only de creación, renovación, consumo, liberación, expiración y compensación.
- La reserva nace solo por decisión expresa al aceptar un pedido; no al recibir el carrito.
- Reserva parcial permitida, limitada por pendiente aceptado y disponibilidad neta.
- TTL por defecto de 48 horas, configurable por comercio y uniforme entre sucursales; renovación requiere confirmación del cliente y evidencia.
- El worker de expiración es server-side, con claim/lease e idempotencia. Expirar no cancela por sí solo el pedido.
- Reservar no genera `inventory_movements` ni `product_cost_events`. Consumo junto con venta/entrega y salida física debe ser atómico.
- Ventas offline no crean, renuevan ni consumen reservas. La sincronización revalida disponibilidad y reservas vigentes en servidor.

### 3.2 Brechas estructurales

1. `stock_reservation_events` no define `event_sequence`/orden autoritativo por reserva o detalle. `occurred_at` no basta para ordenar eventos concurrentes.
2. Los acumuladores de `stock_reservation_items` son columnas mutables; falta declarar expresamente que son proyección y no historia autoritativa.
3. No está completa la semántica cuantitativa de `quantity_delta_base` por `event_type`: creación, consumo, liberación, expiración y compensación deben indicar si el signo expresa variación de reservado, de cantidad consumida/liberada o cantidad afectada. Sin contrato único se corre riesgo de sumar métricas incompatibles.
4. Los eventos permiten `reservation_item_id` NULL, pero no se cierra qué eventos son de cabecera (renovación) y cuáles requieren detalle (creación/consumo/liberación/expiración). Tampoco se fija cardinalidad para un evento de una reserva con múltiples productos.
5. La cabecera tiene `status`, pero no se define por completo cómo se deriva de los remanentes de todos sus detalles ni cómo se manejan estados mixtos con expiración parcial.
6. No se formaliza una referencia tipada desde cada consumo al renglón de entrega/venta que lo satisface; la coordinación transaccional está descrita, pero la prueba relacional exacta y el acumulado por entrega no están cerrados.
7. No se define cómo una reasignación de sucursal o una cancelación parcial del pedido afecta reservas ya creadas, sin perder la historia ni permitir consumir una reserva de otra sucursal.

## 4. Contrato cuantitativo recomendado para reservas

### 4.1 Unidades y ecuaciones

Todas las cantidades se expresan en unidad base con `NUMERIC(24,9)`. Para cada detalle de reserva:

- `quantity_reserved_base > 0` es la cantidad original confirmada.
- `quantity_consumed_base >= 0` y `quantity_released_base >= 0` son proyecciones acumuladas.
- `quantity_remaining_base = quantity_reserved_base - quantity_consumed_base - quantity_released_base`; no se almacena como verdad independiente.
- Invariante: `quantity_consumed_base + quantity_released_base <= quantity_reserved_base`.
- El saldo reservado de un detalle es su remanente mientras la reserva está vigente y no expirada; al expirar se libera el remanente no consumido.
- `inventory_balances.reserved_quantity` = suma de remanentes activos de todos los detalles de reservas de ese comercio/sucursal/producto, al mismo corte.
- `available_quantity = on_hand_quantity - reserved_quantity`. No se suma tránsito ni se descuenta dos veces el consumo.

### 4.2 Semántica de eventos propuesta

| Evento | Efecto de reserva | Efecto físico |
|---|---|---|
| `created` | +cantidad confirmada en el detalle | Ninguno |
| `renewed` | 0; modifica vencimiento con evidencia | Ninguno |
| `consumed` | -cantidad consumida del remanente y +acumulado consumido | La venta/entrega genera exactamente una salida física coordinada |
| `released` | -cantidad liberada del remanente y +acumulado liberado | Ninguno |
| `expired` | libera el remanente no consumido y registra cantidad liberada | Ninguno |
| `compensated` | solo compensa un evento previo identificable y dentro de límites; no borra el original | Depende del efecto original; no crea salida física implícita |

Para evitar ambigüedad, se recomienda que `quantity_delta_base` represente el cambio firmado del saldo reservado: positivo al crear, negativo al consumir/liberar/expirar y cero en renovación. Cada evento que afecte cantidades debe apuntar a un detalle; renovación puede ser de cabecera o por detalle, pero debe declararse y probarse. La compensación debe incluir referencia tipada al evento compensado y no puede superar el efecto aún reversible. No sumar cantidad consumida como si fuera stock reservado.

### 4.3 Orden, concurrencia e idempotencia

- Incorporar una secuencia de evento monotónica y no reutilizable por reserva (o por detalle, si se aprueba granularidad estrictamente por detalle). La recomendación es secuencia por cabecera y orden determinista de detalles dentro de cada evento; no usar timestamps como orden autoritativo.
- Cada evento tiene clave idempotente única tenant-scoped; misma clave y mismo payload devuelve el resultado original; misma clave con hash distinto es conflicto.
- Crear/consumir/liberar/expirar bloquea primero la reserva/cabecera y después sus detalles ordenados; luego bloquea `inventory_balances` por (business, branch, product) en orden ascendente. Las operaciones de venta deben respetar el orden global de locks ya documentado y evitar ciclos.
- Consumo de reserva, venta, movimiento físico, evento de costo y actualización de proyecciones se confirman atómicamente. El consumo no crea un segundo movimiento ni vuelve a descontar el stock por separado.
- Expiración y cancelación concurrentes se serializan; solo una transición libera el remanente. Un worker con lease vencido no puede ejecutar el efecto sin reclamar y revalidar.
- Los eventos son append-only. Los acumuladores en `stock_reservation_items` y `inventory_balances.reserved_quantity` se tratan como proyecciones reconstruibles desde eventos.
- No aceptar eventos offline de reserva. El servidor decide expiración y vigencia usando reloj y estado propios.

## 5. Conciliación al mismo corte

Para cada comercio/sucursal/producto, reconstruir:

1. `on_hand_quantity` desde baseline de apertura aprobado más movimientos físicos posteriores, ordenados por `movement_sequence`.
2. `reserved_quantity` desde eventos de reserva confirmados hasta un corte consistente, ordenados por la secuencia del ledger de reservas y aplicando su semántica cuantitativa.
3. Comparar saldo reservado reconstruido con suma de remanentes por detalle y con `inventory_balances.reserved_quantity`.
4. Verificar que cada consumo se vincule a entrega/venta confirmada y a su salida física exactamente una vez; cada liberación/expiración debe carecer de movimiento físico asociado.
5. Verificar que no existan consumos/liberaciones acumulados por encima de lo reservado, eventos duplicados por idempotencia ni reservas activas vencidas al corte.
6. Comparar `available_quantity` derivada y no almacenada con el valor calculado desde ambas proyecciones.
7. Ejecutar todo en snapshot consistente o mediante watermark/corte explícito por ledger; no mezclar lectura de eventos de una hora con proyección posterior.

Las diferencias entre ledger, acumuladores de detalle y `inventory_balances` son incidentes de integridad. Se corrigen mediante reconstrucción controlada de proyecciones, nunca editando eventos históricos.

## 6. Matriz mínima de pruebas pendientes

- Apertura inicial positiva y apertura cero sin movimiento.
- Segunda apertura duplicada rechazada; mismo idempotency key/payload devuelve resultado; colisión de payload rechazada.
- Dos sucursales abren el mismo producto con saldos distintos sin contaminación cruzada.
- Migración con ledger histórico completo no duplica saldo; migración con corte parcial establece baseline único y secuencia posterior consistente.
- `tracks_stock=false` no permite apertura ni movimiento.
- Apertura negativa rechazada salvo flujo excepcional de migración expresamente autorizado.
- Reserva total/parcial, múltiples productos y múltiples renglones del mismo producto.
- Consumo parcial repetido, liberación parcial y expiración de remanente.
- Renovación concurrente con expiración; cancelación concurrente con consumo.
- Dos reservas concurrentes sobre el último disponible: no sobre-reservar.
- Venta ordinaria/offline sincronizada compite con reserva: servidor aplica política y no consume reserva por el flujo offline.
- Consumo coordinado con entrega/venta produce una sola salida física y una sola disminución de reservado.
- Reintento de worker expirador no duplica liberación.
- Compensación parcial no excede efecto original y conserva referencia.
- Reconstrucción por secuencia coincide con proyecciones al mismo corte.
- RLS, permisos de sucursal, aislamiento tenant, actor de sistema, lease y rollback.

## 7. Decisiones y estado

**Recomendación de diseño:** usar el flujo de ajuste tipado existente para el baseline de apertura, sujeto a confirmar un subtipo inequívoco, unicidad por producto/sucursal y reglas de corte/migración. No crear una tabla paralela ni insertar saldos directamente.

**Reservas:** conservar las tres entidades existentes; reforzar el contrato de eventos con secuencia, semántica de delta, cardinalidad de evento, referencia de compensación y regla de derivación de estado. Declarar acumuladores de detalle como proyecciones reconstruibles.

**No cerrado:** la extensión exacta del subtipo de apertura, la forma física final de la secuencia de reservas, el FK de consumo a fulfillment/venta y el diseño de migración histórica requieren cierre antes del DDL. Los umbrales de stock negativo siguen gobernados por la política comercial ya pendiente; esta auditoría no los redefine.

**Estado real:** solo revisión y especificación documental. No se creó DDL ni SQL productivo, no se modificó PostgreSQL, no se ejecutaron pruebas ni harness y M06 permanece bloqueado.
## 8. Cotejo físico adicional — 19/12/2026

El diccionario de inventario confirma que `inventory_adjustments` ya dispone de `reason_code` controlado, snapshots de saldo y ecuación de conteo. La opción de menor impacto es reservar `reason_code='opening_balance'`, conservando `movement_type='adjustment'` y la fuente tipada existente. No se requiere un nuevo movement_type para la apertura. La clave única de apertura y el manifiesto de corte/migración siguen pendientes de aprobación y DDL.

El diccionario de pedidos confirma que `order_delivery_items` expone el renglón de pedido, producto y cantidad entregada, y que `delivery_sales` relaciona entrega con venta. Para consumo de reservas web, se recomienda FK tipada desde evento a `order_delivery_item_id`; la venta se deriva por la entrega y no se duplica `sale_id` en el evento.

Se propone incorporar `event_sequence`, `order_delivery_item_id` y `compensates_event_id` a `stock_reservation_events`, con delta firmado del saldo reservado y evento por detalle. La derivación exhaustiva de estado de cabecera, compensaciones parciales y orden global de locks siguen sin cerrar. Véase [DECISIONES_CONTRATO_APERTURA_Y_CONSUMO_RESERVAS_2026-12-19.md](DECISIONES_CONTRATO_APERTURA_Y_CONSUMO_RESERVAS_2026-12-19.md).

Estas son recomendaciones de diseño basadas en los diccionarios existentes, no DDL aprobado ni implementado.
