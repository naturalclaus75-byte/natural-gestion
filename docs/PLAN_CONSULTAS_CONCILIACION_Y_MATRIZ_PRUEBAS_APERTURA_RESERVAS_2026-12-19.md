# Plan de consultas de conciliación y matriz de pruebas — apertura y reservas

**Fecha:** 19 de diciembre de 2026.  
**Estado:** diseño de consultas y pruebas pre-DDL; no son scripts productivos ni evidencia de ejecución.  
**Dependencias:** auditoría de saldos iniciales y reservas; diccionarios físicos de inventario y pedidos/reservas; auditoría integral de ledgers.

## 1. Objetivo y límites

Este documento traduce los invariantes aprobados documentalmente en controles reproducibles. Separa:

- consultas que pueden implementarse contra las columnas ya descritas;
- consultas de diagnóstico que no sustituyen una secuencia autoritativa;
- controles bloqueados por decisiones físicas pendientes;
- pruebas transaccionales que requieren PostgreSQL real y dos o más sesiones.

No se ejecuta SQL contra una base de NaturalGestion. No se inventan columnas para resolver brechas. Los ejemplos SQL son plantillas de diseño y deberán cotejarse con el DDL final, nombres de constraints, RLS y roles antes de ejecutarse.

## 2. Parámetros comunes de ejecución

Toda conciliación debe recibir o fijar explícitamente:

- `business_id`: comercio bajo revisión;
- `branch_id`: sucursal o conjunto autorizado de sucursales;
- `cutoff`: instante/corte consistente;
- watermark de secuencia por ledger cuando exista;
- modo de ejecución: solo lectura, sin reparación automática.

Las consultas de auditoría deben ejecutarse con snapshot consistente (`REPEATABLE READ` o mecanismo equivalente validado) o con watermark explícito que permita leer ledger y proyección al mismo corte. Nunca mezclar eventos leídos después del corte con una proyección anterior o posterior.

Las consultas deben ser tenant-scoped. La autorización de sucursal se valida en servidor/RLS; un parámetro recibido del cliente no concede acceso. Los resultados incluyen identificadores de filas fuente para poder investigar cada diferencia.

## 3. Consultas de conciliación física

### QI-01 — detectar ecuación rota en cada movimiento

Columnas documentadas: `business_id`, `branch_id`, `product_id`, `movement_sequence`, `quantity_before`, `quantity_delta_base`, `quantity_after`.

```sql
SELECT business_id, branch_id, product_id, id, movement_sequence,
       quantity_before, quantity_delta_base, quantity_after
FROM inventory_movements
WHERE business_id = :business_id
  AND branch_id = :branch_id
  AND quantity_after <> quantity_before + quantity_delta_base
ORDER BY product_id, movement_sequence;
```

**Esperado:** cero filas. Cualquier fila es crítica. Comparación NUMERIC exacta; no convertir a FLOAT ni aplicar tolerancia.

### QI-02 — detectar secuencias duplicadas

```sql
SELECT business_id, branch_id, product_id, movement_sequence,
       COUNT(*) AS row_count
FROM inventory_movements
WHERE business_id = :business_id
  AND branch_id = :branch_id
GROUP BY business_id, branch_id, product_id, movement_sequence
HAVING COUNT(*) <> 1;
```

**Esperado:** cero filas. Los huecos no son por sí mismos errores: la secuencia debe ser creciente y no reutilizable, no necesariamente contigua.

### QI-03 — detectar ruptura del encadenamiento before/after

```sql
WITH ordered AS (
  SELECT business_id, branch_id, product_id, id, movement_sequence,
         quantity_before, quantity_after,
         LAG(quantity_after) OVER (
           PARTITION BY business_id, branch_id, product_id
           ORDER BY movement_sequence
         ) AS previous_quantity_after
  FROM inventory_movements
  WHERE business_id = :business_id
    AND branch_id = :branch_id
)
SELECT *
FROM ordered
WHERE previous_quantity_after IS NOT NULL
  AND quantity_before <> previous_quantity_after
ORDER BY product_id, movement_sequence;
```

**Esperado:** cero filas después de excluir/cubrir correctamente el baseline inicial. Mientras no exista baseline formal, esta consulta solo valida continuidad entre movimientos observados; no demuestra que el primer movimiento parta del saldo histórico real.

### QI-04 — comparar último movimiento con proyección

```sql
WITH ranked AS (
  SELECT business_id, branch_id, product_id, id,
         movement_sequence, quantity_after,
         ROW_NUMBER() OVER (
           PARTITION BY business_id, branch_id, product_id
           ORDER BY movement_sequence DESC
         ) AS rn
  FROM inventory_movements
  WHERE business_id = :business_id
    AND branch_id = :branch_id
)
SELECT b.business_id, b.branch_id, b.product_id,
       b.on_hand_quantity, b.movement_sequence, b.last_movement_id,
       r.quantity_after AS ledger_quantity,
       r.movement_sequence AS ledger_sequence,
       r.id AS ledger_last_movement_id
FROM inventory_balances b
LEFT JOIN ranked r
  ON r.business_id = b.business_id
 AND r.branch_id = b.branch_id
 AND r.product_id = b.product_id
 AND r.rn = 1
WHERE b.business_id = :business_id
  AND b.branch_id = :branch_id
  AND (
    r.id IS NULL
    OR b.on_hand_quantity <> r.quantity_after
    OR b.movement_sequence <> r.movement_sequence
    OR b.last_movement_id IS DISTINCT FROM r.id
  );
```

**Esperado:** cero filas para productos con movimientos y baseline/migración correctamente representados. La consulta requiere adaptar el tratamiento de productos inicializados en cero sin movimientos; no debe interpretar automáticamente la ausencia de movimiento como error.

### QI-05 — comprobar existencia de movimiento para producto no inventariable

Plantilla condicionada a la tabla/columna maestra de producto y a su relación tenant-safe:

```sql
SELECT m.business_id, m.branch_id, m.product_id, m.id, m.movement_sequence
FROM inventory_movements m
JOIN products p
  ON p.business_id = m.business_id
 AND p.id = m.product_id
WHERE m.business_id = :business_id
  AND m.branch_id = :branch_id
  AND p.tracks_stock = FALSE;
```

**Esperado:** cero filas. Validar que el DDL real use exactamente esa clave candidata y que el alcance de sucursal sea el correcto.

## 4. Consultas de reservas: qué se puede comprobar ahora

### QR-01 — detectar acumuladores inválidos por detalle

Columnas documentadas: `quantity_reserved_base`, `quantity_consumed_base`, `quantity_released_base`.

```sql
SELECT business_id, branch_id, stock_reservation_id, id,
       quantity_reserved_base, quantity_consumed_base,
       quantity_released_base
FROM stock_reservation_items
WHERE business_id = :business_id
  AND branch_id = :branch_id
  AND (
    quantity_reserved_base <= 0
    OR quantity_consumed_base < 0
    OR quantity_released_base < 0
    OR quantity_consumed_base + quantity_released_base
       > quantity_reserved_base
  );
```

**Esperado:** cero filas. Es control de acumuladores actuales; no prueba que el ledger de eventos sea correcto.

### QR-02 — reservas activas vencidas al corte

```sql
SELECT business_id, branch_id, id, web_order_id, status, expires_at
FROM stock_reservations
WHERE business_id = :business_id
  AND branch_id = :branch_id
  AND status IN ('active', 'partially_consumed')
  AND expires_at <= :cutoff;
```

**Esperado:** cero filas después de que el worker de expiración procese el vencimiento. Durante la ventana entre el vencimiento y la ejecución del worker, reportar como demora operativa, no liberar stock desde la consulta.

### QR-03 — comparar suma de remanentes con proyección reservada

La ecuación por detalle es `reserved - consumed - released`. La inclusión depende del estado vigente de la cabecera y de la expiración procesada hasta el corte. La siguiente plantilla es válida solo cuando el estado y la expiración representan exactamente la vigencia al corte:

```sql
WITH item_remaining AS (
  SELECT i.business_id, i.branch_id, i.product_id,
         SUM(i.quantity_reserved_base
             - i.quantity_consumed_base
             - i.quantity_released_base) AS remaining_quantity
  FROM stock_reservation_items i
  JOIN stock_reservations r
    ON r.business_id = i.business_id
   AND r.branch_id = i.branch_id
   AND r.id = i.stock_reservation_id
  WHERE i.business_id = :business_id
    AND i.branch_id = :branch_id
    AND r.status IN ('active', 'partially_consumed')
    AND r.expires_at > :cutoff
  GROUP BY i.business_id, i.branch_id, i.product_id
)
SELECT b.business_id, b.branch_id, b.product_id,
       b.reserved_quantity,
       COALESCE(i.remaining_quantity, 0) AS ledger_projection
FROM inventory_balances b
LEFT JOIN item_remaining i
  ON i.business_id = b.business_id
 AND i.branch_id = b.branch_id
 AND i.product_id = b.product_id
WHERE b.business_id = :business_id
  AND b.branch_id = :branch_id
  AND b.reserved_quantity <> COALESCE(i.remaining_quantity, 0);
```

**Esperado:** cero filas. Esta consulta compara proyección de detalles con proyección de inventario, no reconstruye eventos. Requiere que la transición de estado de cabecera sea consistente con liberaciones parciales y expiración por detalle; hoy ese contrato está pendiente.

### QR-04 — detectar eventos sin detalle cuando son cuantitativos

No publicar una consulta definitiva todavía: el diccionario permite `reservation_item_id NULL`, pero falta cerrar qué tipos de evento son de cabecera y cuáles afectan cantidades de detalle. Al aprobar esa matriz, exigir `reservation_item_id IS NOT NULL` para todo evento cuantitativo y probar el CHECK/trigger correspondiente.

### QR-05 — reconstrucción desde eventos

**Bloqueada.** No ordenar por `occurred_at` para simular una secuencia transaccional. Antes de construir esta consulta deben existir: secuencia autoritativa, semántica inequívoca de `quantity_delta_base`, referencia de compensación y reglas de eventos por cabecera/detalle. Hasta entonces, QR-01 y QR-03 son controles de proyecciones actuales, no prueba del ledger append-only.

## 5. Matriz de pruebas PostgreSQL

Cada prueba debe ejecutarse sobre fixture aislada y repetible, con datos identificables por prefijo de prueba. Toda prueba negativa debe afirmar SQLSTATE y constraint/mensaje esperado; no aceptar un fallo incidental de permisos como si probara la regla de dominio.

| ID | Escenario | Preparación/acción | Resultado esperado |
|---|---|---|---|
| OP-01 | Apertura positiva | Abrir producto inventariable con cantidad > 0 | Un ajuste tipado, un movimiento y una proyección en una transacción |
| OP-02 | Apertura cero | Inicializar proyección en cero | Sin movimiento de cantidad cero |
| OP-03 | Duplicado | Repetir apertura para misma sucursal/producto | Rechazo por unicidad; sin segunda variación |
| OP-04 | Idempotencia | Reintentar misma clave y payload | Mismo resultado persistido, sin duplicación |
| OP-05 | Colisión idempotente | Misma clave con payload distinto | Conflicto explícito |
| OP-06 | Separación de sucursales | Abrir mismo producto con cantidades distintas en dos sucursales | Saldos independientes |
| OP-07 | Migración histórica | Importar baseline con corte y movimientos posteriores | Saldo reconstruido una sola vez; sin duplicación |
| OP-08 | No inventariable | Intentar apertura de `tracks_stock=false` | Rechazo; cero movimiento |
| OP-09 | Apertura negativa | Intentar saldo inicial negativo ordinario | Rechazo |
| RS-01 | Reserva total | Reservar todo el disponible | Reservado exacto; on_hand intacto |
| RS-02 | Reserva parcial | Reservar parte del disponible | Disponible disminuye por reservado, no por stock físico |
| RS-03 | Dos líneas mismo producto | Pedido con renglones separados del mismo producto | Detalles separados; agregado por producto correcto |
| RS-04 | Última unidad concurrente | Dos sesiones reservan simultáneamente la última cantidad | Solo una confirma; nunca sobre-reserva |
| RS-05 | Consumo parcial | Consumir parte de una reserva | Remanente correcto; una salida física coordinada |
| RS-06 | Consumo repetido | Reintentar misma operación | Sin segundo consumo ni movimiento |
| RS-07 | Liberación parcial | Liberar parte del remanente | Remanente y disponibilidad correctos; sin movimiento físico |
| RS-08 | Expiración | Vencer reserva activa | Solo remanente liberado; pedido no se cancela automáticamente |
| RS-09 | Worker duplicado | Dos workers reclaman el mismo vencimiento | Un único evento/liberación efectiva |
| RS-10 | Renovación vs expiración | Competencia de renovación y worker | Una transición serializada; evidencia de renovación |
| RS-11 | Cancelación vs consumo | Dos sesiones compiten por transición | Una transición válida; no doble efecto |
| RS-12 | Compensación parcial | Compensar evento consumido/liberado | No supera remanente reversible; original intacto |
| RS-13 | Venta offline sincronizada | Sincronizar venta mientras hay reserva activa | Backend revalida; no consume reserva por inferencia |
| RS-14 | RLS tenant | Intentar leer/modificar reserva de otro comercio | Sin visibilidad ni escritura cruzada |
| RS-15 | RLS sucursal | Membresía sin alcance sobre sucursal | Acceso denegado según política |
| RS-16 | Rollback atómico | Forzar error después de insertar evento pero antes de proyección | Sin evento parcial, venta o movimiento huérfano |
| RS-17 | Reconciliación | Ejecutar QI/QR sobre fixture sana y corrupta | Sana: cero diferencias; corrupta: identifica exactamente filas sembradas |

## 6. Criterios de aceptación

1. Todas las pruebas positivas terminan con efectos y proyecciones coherentes.
2. Las pruebas negativas fallan por la regla esperada, no por error de conexión, ACL o fixture incompleta.
3. Pruebas concurrentes usan sesiones independientes y barreras sincronizadas; no se simulan con una sola transacción secuencial.
4. Reintentos conservan idempotencia bajo timeout y pérdida de respuesta.
5. El rollback deja cero efectos parciales en fuente, ledgers y proyecciones.
6. QI-01 a QI-04 no devuelven diferencias en fixture sana; QR-01 a QR-03 tampoco, una vez cumplidas sus precondiciones.
7. QR-05 queda bloqueada hasta cerrar el contrato físico del ledger de eventos.
8. RLS/ACL se prueban con roles reales de runtime y tenant/sucursal distintos; no basta el rol propietario.
9. Se registra versión de PostgreSQL, migración, fixture, SQLSTATE, tiempo, plan EXPLAIN y resultado de cada caso.
10. Ninguna prueba de fixture sintética se presenta como validación de producción.

## 7. Orden recomendado de ejecución

1. Cerrar diseño físico de apertura y migración histórica.
2. Cerrar secuencia y semántica del ledger de reservas, transición de cabecera y FK de consumo.
3. Completar manifiesto de constraints, FK, índices, triggers y RLS de estas entidades.
4. Implementar fixture PostgreSQL aislada para las tablas físicas reales.
5. Ejecutar pruebas unitarias de invariantes, luego dos sesiones concurrentes, luego RLS/ACL y rollback.
6. Ejecutar consultas QI/QR y contrastar resultados con casos sembrados.
7. Revisar EXPLAIN/índices y aprobar criterios de rendimiento.
8. Solo después evaluar habilitación de M06, con revisión independiente.

## 8. Estado

Las consultas QI-01 a QI-05 y QR-01 a QR-03 son plantillas de lectura sujetas a cotejo con el DDL definitivo; QR-04/QR-05 quedan bloqueadas por decisiones del ledger de reservas. La matriz OP/RS define casos reproducibles, no pruebas ya ejecutadas.

No se creó SQL productivo ni migración, no se modificó PostgreSQL, no se ejecutó el harness ni se habilitó M06.
## 9. Addendum — pruebas de contrato físico propuestas (19/12/2026)

A partir del cotejo de diccionarios, agregar a la matriz:

- OP-10: reason_code reservado `opening_balance` solo es aceptado por flujo de apertura autorizado; un ajuste ordinario no puede usarlo.
- OP-11: dos sesiones intentan apertura simultánea del mismo producto/sucursal; solo una confirma, aunque usen claves idempotentes diferentes.
- OP-12: un producto con historia operativa previa no puede recibir apertura retroactiva que duplique saldo; se exige manifiesto/corte validado.
- RS-18: evento `consumed` debe apuntar a `order_delivery_item_id` del mismo pedido, producto y sucursal.
- RS-19: consumo acumulado no supera simultáneamente remanente reservado ni cantidad entregada.
- RS-20: consumo y venta/puente/movimiento/costo se confirman atómicamente; rollback no deja evento huérfano.
- RS-21: compensar un evento de reserva no genera movimiento físico; devolución física sigue su flujo tipado.
- RS-22: secuencia de eventos de una reserva es única y monotónica bajo dos sesiones concurrentes.
- RS-23: `renewed` es evento de cabecera con delta NULL; no cambia reservado ni reactiva una reserva terminal.
- RS-24: expiración parcial crea un evento por detalle y libera exactamente su remanente.

Estas pruebas no se consideran ejecutadas. Las pruebas de estado mixto de cabecera quedan pendientes hasta aprobar la tabla exhaustiva de transiciones.
