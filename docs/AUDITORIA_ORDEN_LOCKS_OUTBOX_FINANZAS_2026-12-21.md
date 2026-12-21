# Auditoría de orden de locks y atomicidad de operaciones financieras — NaturalGestion

**Fecha:** 21 de diciembre de 2026.  
**Estado:** conciliación documental pre-DDL; no es implementación ni prueba PostgreSQL.  
**Alcance:** orden de bloqueos entre inventario, costos, obligaciones, pagos/créditos, reversos y caja/fondos; idempotencia y outbox de operaciones financieras/offline.

## 1. Dictamen

Los contratos de dominio reconocen que los acumulados financieros deben validarse bajo locks, que el orden debe ser determinista y que una operación que cruza ledgers debe confirmarse atómicamente o mediante un mecanismo recuperable. El contrato de integridad agregada de compras propone un orden de locks explícito; los contratos de reversión de ventas/devoluciones describen secuencias propias y ordenan reconciliarlas con el orden global.

El cotejo detecta dos brechas:

1. **No existe todavía un orden global único y conciliado para todas las cadenas financieras.** El contrato de compras coloca inventario/costo antes de obligaciones y pagos; el contrato de reversión de devoluciones de ventas enumera primero crédito/aplicaciones y luego inventario/costo. Aunque son operaciones distintas, comparten agregados potenciales y no hay matriz global de compatibilidad ni prueba de deadlocks.
2. **La outbox durable de Android está documentada, pero no equivale a una outbox transaccional del servidor.** El diccionario offline declara que el comando recibido, la respuesta y los efectos comerciales se confirman en una transacción, pero el inventario de entidades no demuestra una entidad física/contrato de outbox server-side y su worker de publicación. Los contratos mencionan outbox recuperable sin cerrar su persistencia, estados, idempotencia, retención y reintentos.

No se afirma que los locks actuales sean incorrectos en cada operación; el problema es que falta una regla transversal única y verificable para operaciones que comparten recursos.

## 2. Contratos comparados

### 2.1 Orden de compras, recepción, inventario y pagos

El contrato de integridad agregada propone:
1. comercio/política;
2. proveedor;
3. compra y renglones;
4. recepción/diferencia/cierre/devolución y renglones;
5. inventario por sucursal/producto;
6. costo por sucursal/producto;
7. obligaciones;
8. pago/componentes o créditos;
9. detalle de reversión y fuentes originales;
10. caja/fondos.

Este orden está descrito como inicial para reducir deadlocks, con claves ordenadas de forma estable.

### 2.2 Reversión de devolución de ventas

El contrato de reversión de devoluciones propone:
1. comercio/membresía/permiso/sucursal;
2. devolución original y renglones;
3. venta y renglones;
4. saldo de crédito, aplicaciones y asientos monetarios fuente;
5. recepciones físicas, movimientos de inventario y saldos;
6. eventos de costo;
7. ledger Club/lotes/consumos;
8. numeración, idempotencia, auditoría y outbox.

El mismo contrato indica que debe reconciliarse con el orden global para no introducir inversión de locks. Esa conciliación todavía no está documentada como una tabla de precedencia común.

### 2.3 Operación offline y comandos server-side

El diccionario offline establece:
- outbox durable en Android;
- identidad idempotente por comercio/dispositivo/clave y hash del payload;
- registro/recuperación de idempotencia antes de ejecutar;
- comando aceptado, efectos comerciales y resultado persistido en una única transacción;
- timeout después de commit devuelve el resultado anterior;
- cada agregado del lote es atómico, no el lote entero;
- worker con lease/heartbeat y recuperación no sustituye la idempotencia de dominio.

El mismo diccionario declara que no existe aún código, DDL, worker ni outbox real. La outbox local del dispositivo no demuestra una outbox transaccional del servidor.

## 3. Hallazgos y acciones

### LCK-01 — Orden global de locks incompleto

**Hallazgo:** las secuencias por dominio no están conciliadas en una única precedencia global que abarque venta, devolución, reversión, inventario/costo, obligaciones, créditos, pagos, caja/fondos y Club.

**Riesgo:** dos operaciones que bloqueen los mismos agregados en distinto orden pueden producir deadlocks o reintentos repetidos. Un reintento idempotente evita duplicación, pero no sustituye un orden estable ni una política de reintentos acotada.

**Acción documental:** construir una matriz de clases de lock y precedencia, identificar operaciones que omiten clases, ordenar IDs dentro de cada clase, registrar excepciones y probar pares concurrentes. No cambiar aún el orden de cada contrato sin cotejar todos los dominios.

### OUT-01 — Outbox del servidor no demostrada físicamente

**Hallazgo:** se menciona outbox recuperable en contratos financieros y de reversión, pero el inventario consultado no demuestra una entidad/tabla de outbox del servidor ni su contrato físico completo. La outbox Android es local y cumple otro propósito.

**Acción documental:** decidir si la publicación de eventos externos se resuelve con una tabla outbox transaccional, un registro de comandos/eventos ya existente o un mecanismo equivalente. Deben definirse clave idempotente, agregado/tenant, secuencia, payload mínimo/hash, estado/lease, intentos, próximo reintento, dead-letter, retención, worker y confirmación del consumidor. No crear entidad hasta conciliar matriz maestra, diccionario offline, auditoría, notificaciones y plano SaaS.

### AT-01 — Límite de atomicidad de la operación

Una operación financiera que afecta documento, componentes, aplicaciones/créditos, caja/fondos, proyecciones y auditoría debe tener una frontera transaccional explícita. Si interviene un servicio externo, la confirmación local y el evento a publicar deben quedar coordinados sin afirmar que la llamada externa es parte de la transacción PostgreSQL. El worker debe ser al menos una vez con consumidores idempotentes, salvo que se defina y pruebe otro contrato.

## 4. Matriz de pruebas pendientes

| ID | Prueba | Resultado esperado |
|---|---|---|
| TX-01 | Venta/cobro concurrente con reversión de venta | Sin deadlock persistente ni doble efecto |
| TX-02 | Devolución con recepción física concurrente con ajuste/transferencia de stock | Orden estable; cantidades y saldos íntegros |
| TX-03 | Reversión de devolución concurrente con aplicación de crédito | Sin doble consumo ni saldo negativo |
| TX-04 | Pago proveedor concurrente con reversión parcial | Acumulado ≤ original; sin doble salida/reintegro |
| TX-05 | Cobro/pago con caja y fondos | Exclusión mutua mantenida bajo carrera |
| TX-06 | Dos transacciones con múltiples productos/sucursales | Locks ordenados por claves; sin inversión |
| TX-07 | Deadlock/serialization failure | Rollback y reintento acotado con misma clave |
| TX-08 | Timeout luego del commit | Respuesta persistida recuperada sin repetir efectos |
| TX-09 | Caída del worker después de publicar y antes de marcar enviado | Reentrega idempotente; sin efecto externo duplicado |
| TX-10 | Evento outbox no entregable | Backoff, alerta y dead-letter según política |
| TX-11 | Purga/retención de payload | Se conserva tombstone/hash/clave mientras sea necesario anti-replay/auditoría |
| TX-12 | Evento de otro tenant o agregado | Rechazo; sin filtración ni publicación cruzada |

## 5. Criterios de cierre

1. Matriz global de clases de locks aprobada y conciliada con cada contrato de dominio.
2. Orden estable de IDs dentro de cada clase y reglas para filas inexistentes/proyecciones.
3. Política de reintento por deadlock/serialization failure, con límite y misma clave idempotente.
4. Contrato server-side de outbox/inbox/event delivery aprobado y reconciliado con el inventario de entidades, si se adopta.
5. Atomicidad de comando, resultado, efectos de dominio y registro de publicación demostrada.
6. Pruebas PostgreSQL concurrentes, crash/recovery, reentrega y RLS ejecutadas en entorno aislado.

## 6. Estado

No se modificó el orden de locks en los contratos existentes ni se creó una tabla outbox. No se generó DDL, código ni worker; no se ejecutó PostgreSQL. La outbox local Android no se considera evidencia de outbox server-side. Los hallazgos refinan M06-B15, M06-B16, M06-B17 y M06-B18. M06 permanece bloqueado.


## 7. Resolución de arquitectura posterior al dictamen inicial — 21/12/2026

El contrato [CONTRATO_GLOBAL_ORDEN_LOCKS_PUBLICACION_EVENTOS_2026-12-21.md](CONTRATO_GLOBAL_ORDEN_LOCKS_PUBLICACION_EVENTOS_2026-12-21.md) resuelve documentalmente la brecha de diseño identificada en esta auditoría:

- Se establece precedencia global única: idempotencia/ingreso; contexto tenant/políticas; documentos por rango fijo; maestros; inventario; costo; obligaciones/aplicaciones/crédito; caja/fondos; Club; cierre técnico.
- Los contratos de compras, reversión de devoluciones, Club, sincronización offline, ventas/cobros y caja/fondos fueron alineados. La precedencia aún requiere cotejo final de todos los servicios/excepciones y pruebas PostgreSQL; por eso M06-B26 continúa abierto.
- Para v1 se decide no crear una outbox genérica. sync_operations es solo ingreso idempotente; audit_events es auditoría; notifications y notification_deliveries constituyen el mecanismo de notificación recuperable; subscription_notices planifica avisos SaaS que el servicio confiable materializa en el tenant.
- Las integraciones externas distintas de notificaciones quedan diferidas hasta que se defina un caso/proveedor/consumidor. No se reutilizará una entidad con semántica distinta ni se agregará tabla sin revisión del inventario.

La auditoría inicial queda actualizada por esta resolución. M06-B27 permanece abierto para cerrar columnas, FK, RLS, índices, leases, workers, idempotencia, backoff, retención y pruebas de crash/recovery de las entidades de notificación existentes. No se generó DDL ni se ejecutó PostgreSQL.
