# Auditoría de conciliación integral de ledgers de inventario y costos

**Fecha:** 19 de diciembre de 2026.  
**Estado:** auditoría documental pre-DDL; no acredita tablas, constraints ni servicios desplegados.  
**Alcance:** conciliación de documentos fuente, movimientos físicos, eventos de costo y proyecciones por comercio/sucursal/producto.

## 1. Dictamen

El diseño permite definir controles de reconstrucción de cantidades y correlación entre fuentes y ledgers. No permite todavía certificar una reconstrucción monetaria completa: faltan reglas aprobadas de valuación por tipo, moneda histórica, redondeo y transición de métodos.

Se distinguen tres niveles:
1. **Fuente de dominio:** documento y renglón confirmados (recepción, venta, devolución, ajuste, transferencia, producción o reversión).
2. **Ledgers append-only:** inventory_movements registra variaciones físicas; product_cost_events registra impactos de valuación. No son intercambiables.
3. **Proyecciones:** inventory_balances y product_branch_cost_state son reconstruibles y no constituyen historia autoritativa.

La conciliación debe ser por business_id, branch_id y product_id, con unidad base, fuentes tipadas y secuencias propias de cada ledger. No se debe unir por timestamp ni asumir que los dos números de secuencia son comparables.

## 2. Conciliación física reconstruible

### 2.1 Cadena de movimientos

Para cada comercio/sucursal/producto, ordenar por movement_sequence:
- la secuencia es única, creciente y no reutilizable;
- quantity_after = quantity_before + quantity_delta_base exactamente en NUMERIC(24,9);
- el quantity_before de cada movimiento posterior debe coincidir con el quantity_after precedente;
- la cantidad fuente convertida a unidad base debe coincidir exactamente con quantity_delta_base;
- el último quantity_after debe coincidir con inventory_balances.on_hand_quantity;
- la suma de deltas debe coincidir con la diferencia entre el saldo inicial autorizado y el saldo final.

No se declara que las secuencias deban ser contiguas: la regla vigente exige monotonía y no reutilización. Un salto debe registrarse para diagnóstico, pero solo se clasifica como error si se aprueba una política de continuidad o se demuestra pérdida de un movimiento.

### 2.2 Brecha de saldo inicial

Los diccionarios describen la reconstrucción desde movimientos, pero no identifican inequívocamente un evento tipado de apertura/migración que ancle el saldo inicial histórico de cada producto/sucursal. Antes de afirmar que la suma de quantity_delta_base reproduce todo saldo desde el origen, debe aprobarse una de estas soluciones:
- evento inicial tipado, inmutable y auditable, con cantidad y fecha de corte;
- baseline de migración versionado, conciliado y enlazado a la primera secuencia;
- demostrar que todos los saldos iniciales nacen de movimientos ordinarios ya contemplados.

No crear un movement_type libre ni permitir insertar saldos directamente. La apertura debe formar parte de la matriz XOR, permisos, idempotencia y trazabilidad.

### 2.3 Reservas

reserved_quantity no se suma al stock físico. Se reconstruye desde el ledger/eventos de reservas activas, descontando consumo, liberación y vencimiento conforme a la política. La disponibilidad se deriva como on_hand_quantity - reserved_quantity.

La conciliación debe comparar:
- suma neta de reservas activas por producto/sucursal;
- inventory_balances.reserved_quantity;
- reservas consumidas/liberadas y su vínculo con fulfillment/venta.

La documentación establece el principio, pero el contrato completo del ledger de reservas y sus transiciones aún debe ser cotejado antes de dar por automatizable este control. No usar snapshots offline como saldo autoritativo.

## 3. Correlación fuente ↔ movimiento ↔ evento de costo

La conciliación no es una relación uno-a-uno universal. La cardinalidad depende del tipo:

| Operación | Movimiento físico | Evento(s) de costo | Regla de conciliación |
|---|---|---|---|
| Recepción inventariable | 1 positivo | 1 purchase_receipt | Fuente, sucursal, producto, unidad y cantidad iguales |
| Venta inventariable | 1 negativo por cantidad total | 1–2: sale_issue y/o negative_stock_provisional para una venta inventariable de cantidad positiva | Suma absoluta de cantidades valuadas = cantidad física total; ambos pueden compartir movimiento |
| Devolución cliente aceptada | 1 positivo | 1 customer_return | Fuente de recepción aceptada y cantidad coincidente; valuación sigue bloqueada |
| Devolución proveedor despachada | 1 negativo | 1 supplier_return | Fuente de detalle de devolución, cantidad y sucursal coincidentes; valuación sigue bloqueada |
| Ajuste físico | 1 movimiento no nulo | 1 adjustment | Misma fuente y cantidad; costo por motivo pendiente |
| Transferencia | 1 transfer_out en origen y 1 transfer_in por recepción aceptada | Eventos de costo correlacionados por etapa | Tránsito y diferencias se concilian aparte; no exigir igualdad temporal entre sucursales |
| Producción | 1 por consumo/salida | 1 por consumo/salida | Fuente, producto, unidad y cantidad iguales |
| Reversión física | movimiento compensatorio | reversal correlacionado | Signo opuesto y acumulado no superior al original |
| Regularización de stock negativo | Ningún segundo movimiento | 1 negative_stock_regularization | Evento valuatorio sin cantidad física |
| Transición de política | Ningún movimiento | 1 policy_transition | Evento de alcance de política; no se suma como inventario |

Para todo evento físico:
- business_id, branch_id y product_id coinciden entre fuente, movimiento y evento;
- unidad base y cantidad se comparan en NUMERIC exacto, sin float ni tolerancias arbitrarias;
- la FK del evento a movimiento y la fuente tipada deben conducir al mismo detalle de dominio;
- la cantidad física no se duplica cuando una venta tiene parte cubierta y parte provisional;
- los productos tracks_stock=false no generan movimiento ni evento de valuación de inventario;
- la transacción confirma fuente, movimiento, evento y proyecciones aplicables de forma indivisible.

Un movimiento físico sin evento de costo, o evento físico sin movimiento, se marca como excepción de integridad salvo excepción explícita y tipada en el contrato del dominio. No se corrige borrando filas; se investiga y compensa mediante el flujo autorizado.

## 4. Conciliación de la proyección física

Para inventory_balances:
- on_hand_quantity = saldo final de la cadena de movimientos, con baseline de apertura aprobado;
- movement_sequence = secuencia del último movimiento aplicado;
- last_movement_id = ID de ese movimiento;
- reserved_quantity = saldo neto de reservas activas según su ledger;
- updated_at y last_reconciled_at son metadatos, no sustituyen secuencia ni fuente.

La reconstrucción debe ejecutarse en snapshot consistente. Si hay escrituras concurrentes, usar corte por secuencia y comparar la proyección al mismo corte; no comparar un ledger leído a un instante con una proyección posterior. Una diferencia detectada se registra como incidente y se corrige mediante reconstrucción controlada, nunca editando movimientos.

## 5. Conciliación de costo: controles posibles y límites

### 5.1 Controles documentales/estructurales

Se pueden especificar y verificar:
- secuencia única/creciente de product_cost_events por comercio/sucursal/producto;
- last_cost_event_id y valuation_sequence apuntan al último evento aplicado;
- cada evento tiene una fuente tipada compatible con event_type;
- los eventos físicos apuntan al movimiento correcto;
- las capas negativas nacen de un evento provisional y un movimiento de venta;
- por capa, SUM(quantity_regularized) no supera original_quantity;
- remanente de cantidad = original menos regularizaciones confirmadas;
- regularizaciones siguen FIFO determinista y una recepción no se duplica;
- la proyección conserva componentes separados para valor positivo y valor provisional negativo.

### 5.2 Reconciliación monetaria no certificable todavía

No se puede declarar como invariante productiva que inventory_value_positive o provisional_negative_value sean iguales a una suma simple de value_delta, porque:
- la semántica de value_delta y las ecuaciones por evento no están aprobadas en forma integral;
- faltan currency_code o referencia histórica inmutable de moneda en eventos/capas;
- precisión intermedia, escala de moneda, modo de empate y asignación de residuo no están cerrados;
- devolución inventariable, ajustes por motivo, transferencias/tránsito y reversos parciales tienen reglas pendientes;
- la transición entre last_cost y weighted_average carece de algoritmo completo;
- el valor de capas negativas necesita conciliación por capa, pero la fórmula del remanente monetario y el redondeo no están aprobados.

La propuesta algebraica de recepción/venta/regularización es candidata y no debe tratarse como política contable aprobada. No reconstruir current_unit_cost solo con el último unit_cost ni inferir promedio ponderado desde eventos hasta cerrar el algoritmo por método y transiciones.

## 6. Secuencias, idempotencia y consistencia temporal

- movement_sequence y sequence_number/valuation_sequence pertenecen a libros distintos. Cada uno ordena su propia proyección; no se comparan numéricamente entre sí.
- occurred_at puede representar tiempo de negocio, mientras recorded_at es tiempo de confirmación server-side. El orden autoritativo de aplicación es la secuencia, no el timestamp.
- Una operación multi-ledger se confirma atómicamente. El evento y movimiento se correlacionan por fuente tipada e inventory_movement_id; la clave idempotente evita duplicación dentro de cada ledger.
- Reintento con misma clave y mismo hash devuelve resultado persistido; misma clave con contenido distinto es conflicto.
- El esquema de product_cost_events no declara actualmente un correlation_id común equivalente al de inventory_movements. Las fuentes tipadas y la FK a movimiento cubren los casos físicos; debe decidirse si operaciones de valuación sin movimiento o transacciones con múltiples eventos necesitan un identificador común adicional. No agregarlo sin definir alcance y cardinalidad.
- Los huecos de secuencia se reportan como diagnóstico, no como pérdida demostrada, mientras la regla siga siendo creciente/no reutilizable y no contigua.

## 7. Matriz de severidad para conciliación

| Hallazgo | Clasificación | Acción |
|---|---|---|
| Cadena quantity_before/after rota | Crítico | Bloquear certificación del saldo afectado e investigar |
| Proyección física distinta del ledger al mismo corte | Crítico | Reconstrucción controlada; no editar ledger |
| Fuente física sin movimiento esperado | Crítico | Revisar atomicidad/idempotencia y documento fuente |
| Movimiento/evento con fuente o cantidad discordante | Crítico | Bloquear conciliación del producto/sucursal |
| Evento de costo sin movimiento para tipo físico | Crítico | Revisar trigger/servicio y correlación |
| Duplicado por idempotencia/fuente | Crítico | Rechazar; investigar doble efecto |
| Saldo de reserva distinto del ledger de reservas | Alto | Recalcular proyección al mismo corte |
| Capa negativa sobreconsumida o FIFO roto | Crítico | Bloquear nuevas regularizaciones afectadas |
| Secuencia con salto sin otra anomalía | Informativo | Diagnóstico; no asumir pérdida |
| Diferencia monetaria sin moneda/regla aprobada | No certificable | Mantener bloqueo monetario; no corregir por fórmula inventada |

## 8. Pruebas reproducibles que faltan

Antes de considerar cerrada esta auditoría:
1. reconstruir saldo físico desde baseline/opening más movimientos y comparar snapshots, secuencias y inventory_balances;
2. probar rollback cuando falla la escritura de evento de costo después de insertar movimiento (y viceversa);
3. concurrencia de dos salidas sobre la misma sucursal/producto y de dos recepciones sobre las mismas capas;
4. idempotencia repetida y colisión de misma clave con payload distinto;
5. venta cubierta/provisional en proporciones 100/0, 0/100 y mixtas;
6. recepción que regulariza varias capas FIFO y deja excedente positivo;
7. correlación exacta de todos los tipos de fuente, incluida reversión y devolución;
8. reconstrucción de reservas al mismo corte que saldo físico;
9. reversos parciales concurrentes sin superar cantidades/valores originales;
10. reconstrucción de product_branch_cost_state una vez aprobadas todas las ecuaciones monetarias, moneda y redondeo.

El harness sintético existente no prueba estas cadenas completas ni las tablas reales. No se declara ejecutado ni suficiente.

## 9. Decisiones necesarias antes de DDL/habilitación

1. Aprobar el ancla de saldo inicial y el mecanismo de migración/apertura.
2. Cerrar el ledger de reservas y sus reglas de corte/consumo/liberación.
3. Aprobar las ecuaciones monetarias por tipo, moneda snapshot, precisión y redondeo.
4. Cerrar devolución, ajustes, transferencias/tránsito, reversos parciales y transición de costeo.
5. Definir si se requiere correlation_id en eventos de costo no físicos o multi-evento.
6. Convertir las reglas aprobadas en constraints, triggers/servicios y consultas de conciliación; separar controles fila-a-fila de controles agregados bajo lock.
7. Ejecutar pruebas con PostgreSQL real, incluyendo rollback, concurrencia, idempotencia, reconstrucción y RLS/ACL.

**Estado real:** solo auditoría documental. No se generó DDL ni SQL productivo, no se modificó PostgreSQL, no se ejecutó el harness y no se habilitó M06.
## 10. Seguimiento — apertura y reservas (19/12/2026)

La auditoría complementaria [AUDITORIA_SALDOS_APERTURA_Y_LEDGER_RESERVAS_2026-12-19.md](AUDITORIA_SALDOS_APERTURA_Y_LEDGER_RESERVAS_2026-12-19.md) cotejó los diccionarios físicos de inventario y de pedidos/reservas.

- Para saldo inicial se recomienda reutilizar el flujo tipado de ajustes, con subtipo inequívoco `opening_balance`, primera ancla única por producto/sucursal y corte de migración documentado. La recomendación requiere cerrar el subtipo, unicidad y secuencias preexistentes antes del DDL.
- Para reservas se identificó la falta de secuencia autoritativa de eventos, semántica inequívoca de `quantity_delta_base`, clasificación de eventos de cabecera/detalle y FK tipada de consumo a fulfillment/venta.
- Los acumuladores por detalle y `inventory_balances.reserved_quantity` deben tratarse como proyecciones reconstruibles desde eventos; la disponibilidad continúa siendo `on_hand_quantity - reserved_quantity`.
- La conciliación física y de reservas queda especificada a nivel de invariantes, pero no certificada con consultas ejecutables ni pruebas PostgreSQL reales.

Por lo tanto, los dos pendientes identificados en §9 avanzan documentalmente, pero no se consideran cerrados para DDL: permanecen bloqueados hasta completar las definiciones físicas y ejecutar las pruebas correspondientes. No se generó SQL productivo ni se modificó PostgreSQL.
