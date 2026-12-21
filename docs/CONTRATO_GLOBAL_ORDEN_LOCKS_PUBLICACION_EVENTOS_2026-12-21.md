# Contrato global de orden de locks y publicación recuperable — NaturalGestion

**Fecha:** 21 de diciembre de 2026.  
**Estado:** propuesta documental consolidada pre-DDL. No es SQL, implementación ni prueba ejecutada.  
**Objetivo:** eliminar órdenes incompatibles entre dominios sin agregar entidades por anticipado y separar los comandos entrantes de la publicación de eventos salientes.

## 1. Dictamen

Se establece una precedencia global única para las operaciones transaccionales de v1. Las secuencias particulares de compras, reversión de devoluciones y Club se interpretan como subconjuntos de este orden y deberán ajustarse a él. Ningún servicio ni worker puede invertir las clases.

Se adopta además una decisión de arquitectura documental para v1:
- sync_operations es el registro de **comandos entrantes** e idempotencia de sincronización; no es outbox de eventos salientes.
- audit_events es el libro de auditoría append-only; no es una cola de entrega.
- notifications y notification_deliveries cubren la generación y entrega recuperable de **notificaciones**. La intención de notificación se inserta dentro de la transacción de dominio que la origina; cada canal se despacha de manera idempotente con lease/reintentos en sus registros existentes.
- subscription_notices planifica avisos de plataforma y los materializa mediante el servicio confiable en el tenant destinatario.
- No se incorpora una outbox genérica ni una tabla de eventos duplicada en v1. Los ledgers y eventos de dominio persistidos son la fuente autoritativa. Una integración externa distinta de notificaciones solo se incorporará cuando se defina su caso, proveedor/consumidor, garantías y retención; entonces se revisará formalmente el inventario de entidades.

Así se cierra la ambigüedad para v1 sin afirmar que una outbox genérica ya exista ni reutilizar una entidad de comandos como cola de salida.

## 2. Precedencia global obligatoria

Cada transacción adquiere solo las clases que necesita, pero nunca cambia su orden:

| Orden | Clase | Recursos incluidos | Regla |
|---:|---|---|---|
| 0 | Idempotencia/ingreso | Clave de operación de dominio; sync_operations cuando el comando viene de Android | Reclamar o recuperar la clave antes de ejecutar efectos. Misma clave/hash recupera resultado; hash distinto es conflicto. Mantener la fila/clave hasta persistir resultado terminal. |
| 1 | Contexto tenant y políticas | Comercio, configuración/versiones de política, membresía del usuario, alcance y autorización vigentes | Validar identidad, tenant, sucursal, permisos y estado SaaS. Bloquear solo filas/versiones mutables necesarias; no bloquear aquí la membresía de Club. |
| 2 | Documentos fuente/destino | Ventas, devoluciones, reversos, compras, recepciones, devoluciones a proveedor, gastos, pagos, transferencias, sesiones de caja y demás cabeceras/renglones participantes | Bloquear primero las cabeceras y después sus detalles. Dentro de la clase, orden fijo por rango de tipo de entidad y luego (business_id, branch_id NULLS FIRST, id). Una operación que toca original y compensatorio debe usar el mismo rango global, no «origen primero» arbitrario. |
| 3 | Maestros comerciales | Clientes, proveedores, productos y otros maestros que deban congelarse durante la operación | Orden por rango de entidad y claves tenant-safe. En producto, fijar unidad base y tracks_stock antes de inventario/costo. |
| 4 | Inventario | inventory_balances y cualquier agregado de disponibilidad/stock bloqueable | Orden por (business_id, branch_id, product_id). Inicializar proyección inexistente idempotentemente y volver a leer/bloquear en sentencia posterior. |
| 5 | Costo | product_branch_cost_state y agregados de costo afectados | Orden por (business_id, branch_id, product_id). Siempre después de inventario. |
| 6 | Obligaciones, aplicaciones y crédito comercial | receivables, payables, aplicaciones, componentes de pago y ledgers de crédito de cliente/proveedor | Orden por rango de entidad y luego claves tenant-safe/ID. Revalidar acumulados bajo lock. Una aplicación de crédito no se suma como cobro. |
| 7 | Caja y fondos | Sesiones/cuentas/proyecciones y movimientos fuente de cash_movements, fund_movements, transferencias entre ambos universos | Orden por tipo de ledger y luego (business_id, branch_id/account_id, id). La misma fuente se valida de forma excluyente entre ambos ledgers. No se vuelve a bloquear una clase anterior. |
| 8 | Club | Programa, membresía Club, ledger de puntos, lotes y consumos | Orden por programa/membresía y luego lotes FEFO (expires_at, created_at, id). Toda operación que también toque inventario/costo debe haber adquirido esas clases antes. |
| 9 | Cierre técnico | Eventos append-only, auditoría, notificaciones/entregas, resultado terminal de comando | Insertar efectos y registros de publicación dentro de la frontera transaccional aplicable. Los workers de entrega solo bloquean sus filas de trabajo y no retienen locks de dominio durante llamadas externas. |

### 2.1 Orden de IDs y filas ausentes

- Dentro de cada clase, ordenar todas las claves antes de adquirir el primer lock; no ordenar según el orden accidental del payload.
- Cuando una operación necesita múltiples sucursales/productos/cuentas, ordenar por tenant, sucursal y clave estable.
- Una fila inexistente no está bloqueada. Crear con mecanismo idempotente/único, finalizar la sentencia y releer en una sentencia posterior antes de validar el acumulado.
- En READ COMMITTED, después de esperar un lock, volver a leer el estado en una sentencia posterior. No validar acumulados con una lectura previa sin lock.
- No mantener locks de dominio durante llamadas de red, proveedor de pagos, correo, WhatsApp ni storage.
- Deadlock/serialization failure: rollback completo y reintento acotado de toda la transacción con la misma clave idempotente; no reintentar una fracción del ledger.

### 2.2 Rango de tipos dentro de la clase documental

Para evitar que dos operaciones bloqueen cabeceras relacionadas en orden opuesto, cada implementación deberá usar el mismo catálogo de rangos, no el orden de llegada del payload. Como mínimo:
1. venta y renglones;
2. devolución de venta y renglones;
3. reversión de venta/devolución y detalles;
4. compra y renglones;
5. recepción/diferencia/cierre/devolución de compra y detalles;
6. gasto y asignaciones;
7. pagos/cobros y componentes;
8. transferencias y sesiones/arqueos de caja.

Cuando una FK o contrato de dominio exija un orden distinto, se documentará una excepción formal y una prueba de concurrencia cruzada antes de aprobarla. Los rangos anteriores son una precedencia de locks, no una afirmación sobre orden cronológico del negocio.

## 3. Conciliación de contratos por dominio

### 3.1 Compras, recepciones y costo

El orden de compras queda: idempotencia/contexto → compra/recepción/devolución y detalles → proveedor/productos → inventario → costo → obligaciones/pagos/crédito → caja/fondos → cierre técnico. El orden anterior de §9 del contrato de compras se ajusta: proveedor pasa a la clase de maestros; producto se bloquea antes de inventario; inventario continúa antes de costo; documentos fuente se ordenan por rango global. Las claves de inventario y costo ya descritas en §15 se conservan.

### 3.2 Ventas, cobros y reversos

La venta/cobro queda: comando/contexto → venta y detalles → cliente/productos → inventario → costo si el efecto de la operación lo requiere → obligación/aplicaciones/crédito → componentes y caja/fondos → Club → cierre técnico. La venta sin stock omite inventario/costo; la venta mostrador omite obligación nominativa.

La reversión de devolución ya no bloquea crédito antes de inventario/costo. Debe bloquear documentos originales/compensatorios, maestros, inventario y costo, después obligación/crédito y caja/fondos, y finalmente Club. Se conserva la regla de que todos los efectos monetarios, físicos, de costo y puntos aplicables se confirman atómicamente o se rechaza la reversión integral.

### 3.3 Club

Acreditación por venta, devolución, canje, reversión y expiración deben seguir el mismo rango. Si la operación afecta inventario (por ejemplo, entrega/reintegro físico de recompensa), inventario/costo se bloquea antes de membresía/lotes. Los lotes se bloquean FEFO. El worker de expiración no debe bloquear primero lotes y luego intentar adquirir un recurso de rango anterior.

### 3.4 Caja y fondos

Los componentes de pago se resuelven antes de caja/fondos; el ledger efectivo y el ledger bancario/electrónico son mutuamente excluyentes por fuente. Una transferencia entre efectivo y fondos se procesa después de bloquear el documento de transferencia, luego las proyecciones de origen/destino en orden estable y registra ambos lados en una sola unidad atómica. No hay llamada externa bajo esos locks.

## 4. Publicación recuperable sin tabla genérica nueva

### 4.1 Tipos de registro y responsabilidades

| Entidad existente | Responsabilidad | No debe utilizarse como |
|---|---|---|
| sync_operations | Comando entrante, identidad, hash, estado y resultado idempotente | Outbox de eventos salientes |
| audit_events | Evidencia histórica append-only | Cola de despacho/estado de proveedor |
| notifications | Evento lógico de notificación y destinatario | Ledger financiero ni registro de comando |
| notification_deliveries | Intentos/estado por canal, idempotencia y reintentos | Outbox genérica de toda integración |
| subscription_notices | Planificación de aviso SaaS | Entrega directa a proveedor/canal |

### 4.2 Transacción de origen y worker

1. La operación de dominio confirma hechos, ledger, auditoría y la fila notifications cuando corresponda dentro de la misma transacción de base de datos.
2. El registro de notificación contiene referencia al evento de origen y destinatario lógico, con payload minimizado; no duplica importes ni saldos.
3. notification_deliveries se crea/deduplica por notificación, destinatario y canal. Su worker reclama una entrega con lease/claim, registra intentos y backoff, y conserva el resultado del proveedor. Para WhatsApp, el worker solo puede despachar después de validar aprobación individual previa sobre el contenido exacto/versionado y el destinatario normalizado exacto; activar canal, plantilla o alerta no equivale a aprobación.
4. Para WhatsApp, la aprobación debe estar vigente, no consumida y vinculada por hash al contenido y destinatario; su consumo se registra atómicamente con la autorización del despacho. Un reintento conserva clave/hash y no vuelve a enviar contenido distinto. Si cambia contenido o destinatario, se invalida el intento anterior y se requiere una nueva entrega y aprobación. La separación solicitante/aprobador se aplica cuando la política lo exige.\n5. La llamada externa ocurre fuera de la transacción que modificó el dominio. Si el worker cae después de entregar y antes de marcar éxito, reintenta con clave idempotente estable cuando el proveedor lo admita; si no lo admite, se documenta el límite de entrega y la reconciliación.
6. Una notificación fallida no revierte la venta, cobro, compra, gasto o movimiento confirmado. La entrega es un efecto derivado recuperable, no la fuente de verdad financiera.
7. Los avisos SaaS se materializan en el tenant destinatario mediante el servicio confiable, revalidando destinatario y membresía; no se permite acceso runtime del tenant a tablas G/X.

### 4.3 Eventos externos distintos de notificaciones

No se presupone un webhook genérico ni un proveedor de pagos ya elegido. Las integraciones externas no definidas quedan fuera de v1. Antes de incorporarlas se debe especificar si basta una entidad tipada ya existente o si hace falta una nueva cola de integración, y actualizar inventario, RLS, retención, contratos y pruebas. No se debe reutilizar sync_operations ni audit_events para suplir esa carencia.

## 5. Pruebas de aceptación pendientes

| ID | Escenario | Resultado requerido |
|---|---|---|
| GL-01 | Compra/recepción concurrente con pago/reversión | Orden común; sin deadlock persistente ni doble efecto |
| GL-02 | Devolución/reversión concurrente con venta/cobro | Acumulados y compensaciones correctos |
| GL-03 | Devolución con stock y Club concurrente con canje/expiración | Inventario antes de Club; saldo/lotes íntegros |
| GL-04 | Dos operaciones multirenglón y multisucursal con productos en distinto orden de payload | Orden canónico idéntico |
| GL-05 | Dos comandos con misma clave y hash | Un solo efecto y resultado persistido |
| GL-06 | Misma clave y hash distinto | Conflicto, sin segundo efecto |
| GL-07 | Deadlock o serialization failure inducido | Rollback completo y reintento acotado con misma clave |
| GL-08 | Fila de balance/costo inexistente bajo carrera | Inicialización idempotente y relectura bloqueada |
| GL-09 | Fuente de pago intenta crear caja y fondos simultáneamente | Una sola ruta admitida |
| GL-10 | Caída del worker antes/después de llamada externa | Lease recuperable, reintento idempotente y estado trazable |
| GL-11 | Notificación se genera con dominio confirmado y worker no disponible | Dominio confirmado; entrega pendiente durable |
| GL-12 | Aviso SaaS hacia tenant | Materialización aislada y destinatario revalidado |\n| GL-13 | Worker intenta despachar WhatsApp sin aprobación vigente o con hash/destinatario distinto | Envío denegado; queda evidencia; cambio requiere nueva aprobación |\n| GL-14 | Reintento de WhatsApp ya aprobado | Conserva contenido, destinatario, hash y clave; no duplica aprobación ni permite alteración |
| GL-13 | Evento de tenant A intenta entregarse a tenant B | Rechazo por FK/servicio y sin filtración |
| GL-14 | Purga de payload de entrega | Se conserva clave/hash/tombstone requerido para anti-replay y auditoría |

## 6. Cambios requeridos en documentos fuente

- Compras: sustituir §9 por la precedencia global; conservar §15 y ajustar su referencia al rango documental/maestros.
- Reversión de devoluciones: sustituir §6; mover crédito después de inventario/costo y Club al final.
- Club: alinear §5 y §6; inventario/costo siempre antes de membresía/lotes si ambos intervienen.
- Offline: precisar que sync_operations es registro de ingreso idempotente y no outbox saliente.
- Caja/fondos y ventas: agregar referencia al orden global y a la publicación mediante notifications/notification_deliveries, cuando corresponda.

## 7. Estado y límites

Este contrato consolida una propuesta documental de orden y de responsabilidades de entidades existentes. No demuestra que los locks, workers, leases o constraints estén implementados. No crea tablas, columnas ni DDL; no ejecuta PostgreSQL. Las decisiones sobre proveedores externos de pago y otras integraciones quedan diferidas. M06 permanece bloqueado.
