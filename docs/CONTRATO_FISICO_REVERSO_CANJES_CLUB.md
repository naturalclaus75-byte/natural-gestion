# Contrato físico — reversión de canjes del Club de Beneficios

**Fecha:** 18 de diciembre de 2026.  
**Estado:** contrato documental de reglas e integridad; no es DDL, migración ni implementación.  
**Ámbito:** canjes online del Club, reversión total o parcial y sus efectos sobre puntos y, cuando corresponda, recompensas físicas.

## 1. Objetivo y principios

La reversión corrige un canje confirmado mediante hechos compensatorios. Nunca modifica ni elimina el canje, el débito original, sus consumos FEFO ni los eventos históricos.

Principios obligatorios:

- Los puntos no son dinero ni generan movimientos de caja.
- La reversión de canje no se confunde con la reversión de una devolución de venta.
- Solo se restauran puntos de los lotes efectivamente consumidos por el canje original.
- Se conserva la fecha de vencimiento original de cada lote. Un lote vencido nunca se reactiva.
- No se acredita una cantidad mayor a la efectivamente consumida y aún no restaurada.
- La reversión del beneficio y la compensación de puntos deben ser coherentes y atómicas cuando ambas sean necesarias.
- Toda reversión requiere autorización, motivo, actor, sucursal, referencia al canje y clave idempotente.
- Se reutilizan las entidades existentes; no se agrega ninguna tabla.

## 2. Estados y elegibilidad del beneficio

La reversión debe distinguir el estado real de entrega del beneficio, no inferirlo únicamente del estado administrativo del canje:

1. **Confirmado y no entregado:** puede revertirse si la recompensa sigue bajo control del comercio y puede cancelarse sin efecto externo irreversible.
2. **Entregado parcialmente:** solo puede revertirse la porción no entregada y cancelable. La porción ya entregada requiere devolución física aceptada o prueba de reversibilidad del beneficio; de lo contrario, queda fuera de la reversión.
3. **Entregado totalmente, físico:** solo puede revertirse si el comercio recuperó físicamente la recompensa, verificó su condición y el flujo de inventario acepta el ingreso compensatorio. No se presume devolución por una mera declaración.
4. **Entregado digital o consumido/activado:** se considera irreversible una vez emitido, revelado, activado o utilizado. No se restauran puntos por una reversión administrativa posterior.
5. **Canje cancelado antes de confirmarse:** no tuvo débito ni consumo y, por tanto, no requiere reversión de puntos.

Un canje confirmado no se revierte solo porque el cliente lo solicite: debe existir cancelación efectiva de la entrega o recuperación verificable del beneficio. Si la recompensa ya no puede recuperarse, la reversión del canje se rechaza; cualquier atención comercial excepcional se tramita como ajuste de puntos separado, con permiso especial, autorización y motivo explícito, sin alterar el canje original.

## 3. Reversión de puntos por lote

La fuente de verdad es la relación entre el débito original de `loyalty_point_ledger` y sus filas de `loyalty_lot_consumptions`.

Para cada consumo original se determina:

- cantidad consumida originalmente;
- cantidad ya restaurada por reversiones previas;
- cantidad máxima aún reversible;
- vigencia del lote original en el instante efectivo de la reversión;
- estado de entrega/cancelación del beneficio que habilita esa porción.

La cantidad restaurable total nunca supera el saldo consumido no revertido.

### 3.1 Lote original todavía vigente

La porción elegible se devuelve conceptualmente al mismo lote de origen, conservando su vencimiento original, fecha de acreditación, socio y regla histórica. No se crea un lote nuevo ni se reinicia el plazo de 12 meses.

La restauración se representa con un asiento positivo compensatorio en `loyalty_point_ledger`, tipificado como reversión de débito de canje y vinculado mediante `reversal_of_ledger_entry_id` al débito original. La distribución por lote debe quedar explícita mediante una extensión append-only de `loyalty_lot_consumptions` o un vínculo equivalente al consumo original que identifique el lote y la cantidad restaurada; no se actualiza ni elimina el consumo original.

La disponibilidad del lote se calcula incorporando las restauraciones válidas. La suma de restauraciones no puede superar el consumo original de ese lote.

### 3.2 Lote original vencido al momento de revertir

La porción correspondiente no se restaura como saldo disponible. No se crea un lote sustituto, no se cambia la fecha de vencimiento y no se posterga la expiración.

La cantidad no restaurable se registra en `loyalty_redemption_events.points_not_restored` y en una fila `record_kind=redemption_nonrestorable` de `loyalty_lot_consumptions`, con `reason_code='original_lot_expired'`, referencia al consumo original y al evento de reversión, pero sin `ledger_entry_id`. No se crea asiento positivo en `loyalty_point_ledger`, porque no hubo restauración de puntos disponibles. El vencimiento original permanece como hecho histórico y no se revierte.

La regla se aplica aunque el canje se haya confirmado cuando el lote estaba vigente: la reversión se evalúa con la vigencia del lote en el momento de confirmarla. No existe derecho a recuperar puntos que ya habrían vencido si no se hubieran canjeado.

### 3.3 Puntos posteriores y lotes no originales

No se usan puntos de acreditaciones posteriores para simular la restauración del lote consumido. Tampoco se modifica el vencimiento ni la disponibilidad de lotes ajenos al débito original.

Si hubo acreditaciones posteriores, se mantienen como hechos independientes. La reversión del canje restaura exclusivamente los consumos originales todavía elegibles; no compensa deuda ni crea saldo negativo por la porción vencida.

## 4. Representación append-only y relaciones

Se reutilizan:

- `loyalty_redemptions`: documento original del canje y su estado de reversión derivado.
- `loyalty_redemption_events`: eventos de solicitud, autorización, reversión total/parcial, rechazo y cancelación de entrega.
- `loyalty_point_ledger`: asiento compensatorio positivo únicamente por la porción restaurable; no se genera asiento por la porción no restaurable.
- `loyalty_lot_consumptions`: distribución original FEFO y filas append-only `redemption_restoration` o `redemption_nonrestorable`, ambas referenciadas al consumo original, mismo lote y evento de reversión.

No se agregan entidades. Antes del DDL deberán incorporarse al diccionario columnas tipadas explícitas, por ejemplo:

- En `loyalty_redemptions`: referencia al canje original para un documento de reversión, tipo de documento y estado/cantidad acumulada revertida derivada. Si el modelo conserva una única cabecera con eventos, la reversión se representa en eventos y no se duplica la cabecera.
- En `loyalty_redemption_events`: tipo de evento, cantidad/porción afectada, actor, autorizador cuando corresponda, motivo, fecha del servidor, clave idempotente y referencia al evento o canje compensado.
- En `loyalty_point_ledger`: `entry_type='redemption_reversal'`, `reversal_of_ledger_entry_id` al débito original, `source_redemption_id` al canje, `points_delta` positivo igual exclusivamente a `points_restored_to_existing_lots`; los demás componentes de asignación/deuda son cero.
- En `loyalty_redemption_events`: `event_type`, `reversal_of_event_id`, `benefit_quantity_affected`, `points_affected`, `points_restored`, `points_not_restored`, `reason_code`, `idempotency_key`, actor/autorizador y timestamps del servidor.
- En `loyalty_lot_consumptions`: `record_kind`, `reverses_consumption_id`, `redemption_event_id`, `ledger_entry_id` nullable solo para `redemption_nonrestorable`, `points_consumed` como magnitud positiva, `reason_code` y timestamps. Las filas originales no se alteran.

El diccionario y la matriz fijan estos nombres y checks para el cierre documental: `loyalty_redemption_events.points_affected = points_restored + points_not_restored`; `loyalty_point_ledger.points_delta = points_restored_to_existing_lots` en asientos `redemption_reversal`; la suma de filas `redemption_restoration` coincide con ese asiento; las filas `redemption_nonrestorable` no tienen ledger y suman `points_not_restored`. No se admite `source_type/source_id` polimórfico.

## 5. Canjes parciales y límites acumulados

La reversión parcial se expresa en unidades de beneficio y puntos asociados, según el snapshot del canje original. No se recalcula con el catálogo actual ni con reglas actuales.

- La suma de cantidades revertidas no puede superar la cantidad confirmada del canje.
- La suma de puntos restaurados y no restaurables no puede superar los puntos debitados originalmente.
- Una misma porción no puede revertirse dos veces.
- Si la recompensa no tiene unidades parciales divisibles, solo se admite reversión total o ninguna.
- En un canje con entrega parcial, la cantidad máxima elegible es la parte no entregada más la parte físicamente recuperada y aceptada.
- Redondeos de puntos en reversiones parciales se asignan de forma determinista usando el snapshot original; el residual se aplica a la última porción para que el total nunca exceda el débito original.

## 6. Efectos sobre inventario y otros dominios

Cuando la recompensa es un artículo inventariable, la devolución física se registra en el dominio de inventario mediante un movimiento compensatorio vinculado al movimiento de salida original y al canje. Solo se acepta si el artículo está físicamente recibido y su estado permite reincorporarlo. Si el artículo fue consumido, vendido, transferido o no puede verificarse, no se genera stock ficticio ni se confirma la reversión de esa porción.

Cuando la recompensa es un descuento, servicio, código digital, acceso o beneficio consumido, se debe comprobar su cancelabilidad efectiva. No se genera movimiento de caja por puntos restaurados. Si existió un pago monetario separado, su eventual reversión pertenece al contrato del medio/dominio correspondiente y no se resuelve mediante el ledger Club.

El registro de costos, si corresponde, se compensa exclusivamente en el dominio de costos y con referencia al evento original. La reversión de puntos no modifica ventas, créditos monetarios, pagos ni devoluciones.

## 7. Transacción, concurrencia e idempotencia

La operación de reversión se ejecuta online en una única transacción:

1. Validar tenant, sucursal, actor, permisos y estado del programa/membresía.
2. Bloquear el canje y sus eventos relevantes.
3. Bloquear el débito original, consumos y lotes involucrados en orden determinista.
4. Validar entrega, recuperabilidad y porción todavía no revertida.
5. Calcular por lote la porción restaurable vigente y la no restaurable vencida.
6. Registrar eventos de reversión y asientos/filas compensatorios.
7. Registrar el efecto físico de inventario cuando aplique y sea elegible.
8. Verificar límites acumulados y conciliación entre débito, consumos y compensaciones.
9. Confirmar todo junto.

Una falla en cualquier efecto requerido provoca rollback completo. No se permite confirmar la restauración de puntos si la recuperación física del beneficio es condición de esa reversión y el movimiento de inventario falla.

La clave idempotente es única por comercio y operación. Repetir la misma clave y el mismo payload devuelve el resultado persistido; misma clave con payload distinto produce conflicto. Los locks serializan reversiones concurrentes del mismo canje y canje/reversión del mismo socio. Un reintento nunca crea asientos ni restauraciones duplicados.

## 8. Permisos, autorización y RLS

- Operar un canje no concede permiso para revertirlo.
- Se requiere permiso atómico específico de reversión de canje, distinto de crear/confirmar canje.
- Se exige motivo obligatorio y referencia al canje/consumo original.
- La política de doble control se aplica cuando la matriz de permisos o el umbral de riesgo lo exija; el actor no puede autoaprobar cuando la segregación de funciones esté configurada.
- El alcance de sucursal valida la sucursal del canje y la sucursal donde se recibe físicamente la recompensa. Una reversión entre sucursales requiere permiso sobre ambos ámbitos o permiso consolidado explícito.
- El historial consolidado requiere permiso Club consolidado.
- RLS mantiene aislamiento por comercio y alcance; las escrituras se realizan solo por funciones/transacciones de dominio.
- Se deniegan UPDATE/DELETE ordinarios sobre canjes confirmados, eventos, ledger, lotes y consumos.

Los predicados SQL, grants y pruebas con roles reales quedan pendientes.

## 9. Constraints e invariantes

1. El asiento compensatorio referencia un débito de canje del mismo comercio, socio y membresía.
2. El canje referenciado coincide con `source_redemption_id` del débito original.
3. Cada restauración por lote referencia un consumo del débito original y el mismo lote.
4. La suma de filas `redemption_restoration` + `redemption_nonrestorable` por consumo no supera `points_consumed` original.
5. `redemption_restoration` exige un asiento `redemption_reversal` positivo y lote vigente; `redemption_nonrestorable` no admite asiento de ledger y requiere `original_lot_expired`.
6. La suma de porciones revertidas del canje no supera la cantidad/puntos originales.
7. Las porciones vencidas quedan identificadas en el evento y la fila `redemption_nonrestorable`, sin asiento positivo y sin cómputo en disponibilidad.
8. No existe restauración en lote distinto al consumido originalmente.
9. No se permite restaurar lote vencido ni alterar su fecha.
10. No se permite doble reversión por idempotencia ni por unicidad de fuente/porción.
11. La suma de consumos originales concuerda con el débito original; las compensaciones concuerdan con la porción elegible.
12. Las relaciones son tenant-safe y socio-safe mediante FK compuestas.
13. Todo evento confirmado y asiento compensatorio es append-only.

Los límites agregados requieren locks y constraint trigger diferible o procedimiento transaccional con validación equivalente; CHECK por fila no es suficiente.

## 10. Casos de aceptación

1. Revertir canje no entregado con lotes vigentes restaura los mismos lotes y conserva vencimientos.
2. Revertir canje no entregado después del vencimiento no reactiva los lotes.
3. Si el canje consumió varios lotes, la reversión restaura cada porción al lote original correspondiente.
4. Un lote parcialmente vencido restaura solo la porción aún vigente y no restaura la porción vencida.
5. Una acreditación posterior no se usa para sustituir un lote original vencido.
6. La suma restaurada nunca supera el débito original.
7. Reversión parcial no supera unidades no entregadas/recuperadas y puntos proporcionales del snapshot.
8. Una recompensa indivisible no admite reversión parcial.
9. Un beneficio digital ya emitido/activado/consumido no admite reversión ordinaria.
10. Una recompensa física entregada solo se revierte tras recepción y verificación física.
11. Si el artículo fue vendido/consumido/transferido y no puede recuperarse, no se crea stock ficticio.
12. Un canje rechazado/cancelado antes de confirmación no genera restauración.
13. Dos reversiones concurrentes no restauran la misma porción.
14. Reintentar con la misma clave devuelve el resultado original sin duplicar.
15. Misma clave con payload distinto produce conflicto.
16. Fallo de inventario revierte también eventos y asientos Club de esa transacción.
17. Usuario sin permiso específico no puede revertir un canje.
18. Usuario de otra sucursal no accede al historial ni ejecuta la reversión fuera de su alcance.
19. La reversión no crea caja, efectivo, crédito monetario ni saldo negativo.
20. Ledger, lotes, consumos y eventos originales permanecen inmutables.

## 11. Pendientes técnicos previos al DDL

- Incorporar columnas exactas, tipos, nulabilidad, PK/FK compuestas y CHECK al diccionario y matriz relacional.
- Incorporar la representación física ya fijada: asiento positivo de ledger solo para puntos restaurados; porción vencida en `loyalty_redemption_events` y fila `redemption_nonrestorable` sin ledger. Los checks y nombres de campos están especificados en el diccionario y matriz relacional; queda su implementación y prueba en PostgreSQL.
- Cerrar estados de canje y eventos de entrega con el dominio de recompensas/inventario.
- Cerrar predicados RLS y permisos atómicos.
- Implementar constraint triggers/procedimientos y probar concurrencia, idempotencia y rollback en PostgreSQL.

**Conclusión:** la política funcional queda cerrada documentalmente: restauración al mismo lote solo si sigue vigente; puntos vencidos no se reactivan; no se sustituyen con lotes posteriores; la entrega debe ser cancelable o recuperada. No se agrega entidad y no se ha creado DDL, código ni prueba ejecutada.
