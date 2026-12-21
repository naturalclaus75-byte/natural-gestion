# Auditoría de conciliación de locks en dominios restantes y notificaciones — 21/12/2026

**Estado:** auditoría documental complementaria pre-DDL. No es DDL, implementación, certificación de RLS ni prueba PostgreSQL.  
**Dependencias:** contrato global de orden de locks/publicación de eventos; diccionarios y revisiones físicas de inventario, pedidos/reservas/entregas/producción, auditoría/alertas/notificaciones y suscripciones SaaS; matriz maestra de entidades, matriz relacional y matriz RLS.

## 1. Dictamen

La revisión encuentra contratos transaccionales útiles y compatibles en términos generales con la precedencia global ya definida, pero todavía no demuestra un orden completo, inequívoco y ejecutable para todos los caminos concurrentes. No se detecta fundamento para agregar una outbox genérica ni una entidad nueva de notificaciones. Se reutilizan `notifications` y `notification_deliveries`; `subscription_notices` conserva la planificación SaaS y se materializa mediante servicio confiable en el tenant.

**M06-B26 y M06-B27 permanecen abiertos.** La documentación actual no sustituye el cotejo exhaustivo de cada servicio, el cierre columna por columna, las políticas RLS SQL ni las pruebas PostgreSQL.

## 2. Conciliación de dominios restantes con la precedencia global

La precedencia de referencia es: ingreso/idempotencia; contexto y autorización; documentos comerciales; maestros; inventario; costo; obligaciones/créditos; caja/fondos; Club; auditoría/notificaciones y resultado terminal. Dentro de cada clase, las claves se bloquean en orden estable, nunca según el orden del payload. No se mantienen locks de dominio durante llamadas de red.

### 2.1 Pedidos, propuestas y reservas

- Aceptar/rechazar pedido y aceptar propuestas: bloquear cabecera, renglones y acumulados del pedido en orden estable; validar estado/versión y cantidades; escribir proyección y evento juntos. La aceptación por sí sola no mueve stock ni crea venta/cobro.
- Crear reserva: después de bloquear/validar el pedido y renglones, bloquear saldos de inventario por `(business_id, branch_id, product_id)`; validar disponibilidad neta de reservas; insertar reserva/eventos y actualizar `reserved_quantity` en la misma transacción.
- Expirar/liberar: el worker reclama el trabajo mediante lease/idempotencia y luego revalida la reserva y el vencimiento server-side. El efecto sobre reserva y saldo es único; no genera movimiento físico.
- Riesgo residual: la documentación no detalla una tabla de orden global de claves para operaciones simultáneas que involucren más de una reserva, varios pedidos o mezcla de reservas y documentos de venta. Se debe aplicar orden por clase y clave estable, y reiniciar la transacción completa ante deadlock/serialization failure.

### 2.2 Entregas y conversión a venta

- La confirmación de entrega/venta es una operación compuesta: pedido y renglones, entrega y detalles, documentos de venta según su rango global, reservas, saldos de inventario, costos, obligaciones/créditos, caja/fondos si hay cobro, y Club cuando corresponda. Los documentos de una misma clase se ordenan por clave estable.
- El diccionario exige atomicidad para venta, movimientos/costos, consumo de reserva, puente, efectos financieros y Club; el reintento debe devolver la venta ya vinculada y no duplicar efectos.
- El texto previo enumera pedido/entrega/reservas/saldos, pero no fija en todos los casos el orden exacto entre `delivery_sales`, cabecera de venta, reserva y documento de venta cuando coexisten. La regla global prevalece: resolver los documentos por rango canónico; no usar el orden narrativo de la lista como un orden alternativo.
- La confirmación probatoria de entrega es inmutable; una venta vinculada a entrega confirmada no puede entrar al flujo de cancelación integral descrito para ventas no entregadas.

### 2.3 Producción

- La confirmación bloquea la orden de producción y sus detalles según rango de documento, y luego los saldos de todos los ingredientes y del producto terminado ordenados por `(business_id, branch_id, product_id)`.
- Consumos, salidas, movimientos de inventario y eventos de costo se confirman atómicamente. El costo se procesa después de inventario conforme al orden global.
- La receta publicada es inmutable y su publicación se serializa por `(business_id, recipe_code)`; validar ciclos requiere una operación transaccional de grafo. La publicación de receta no debe mantener locks sobre inventario/costo.
- Riesgo residual: los documentos describen el bloqueo determinista de saldos, pero no especifican con suficiente precisión el rango de locks de orden/receta frente a otros documentos de producción concurrentes ni los casos de producción que compartan productos como ingredientes y salidas. Deben incluirse en la matriz ejecutable de servicios y pruebas de interbloqueo.

### 2.4 Ajustes, conteos y transferencias

- Ajustes/conteos: bloquear primero sesión/documento y detalles aplicables; al conciliar, bloquear todas las filas de saldo afectadas ordenadas por tenant, sucursal y producto; recalcular diferencias; generar ajuste, movimientos y costo dentro de una única transacción. No aplicar snapshots obsoletos.
- Transferencias: bloquear transferencia y renglones; en despacho, bloquear saldos de origen ordenados por producto, registrar salida y costo origen; en recepción, bloquear saldos destino ordenados por producto, registrar entrada por cantidad efectivamente recibida y mantener diferencia/tránsito separado. Nunca considerar la mercadería despachada como stock destino.
- Las transferencias entre sucursales son online-only en v1. Las recepciones parciales deben tener idempotencia por evento/etapa y no duplicar movimientos.
- Riesgo residual: falta un contrato único que compare despacho, recepción parcial, resolución de diferencia y reversión concurrentes sobre la misma transferencia. Debe fijar si la cabecera/renglón se bloquea una vez por transacción y el orden estable de detalles de origen/destino; probar carreras entre despacho, recepción, diferencia y cierre.

### 2.5 Suscripciones SaaS y separación de plano

- Suscripciones, períodos, facturas, pagos y aplicaciones son del plano G/H de plataforma; avisos y grants son G/X. No se deben bloquear ni escribir desde el runtime comercial del tenant.
- La transición SaaS actualiza proyección contractual y evento append-only en la misma transacción. La recepción externa requiere inbox durable/idempotente, pero la tabla física se mantiene sin decidir hasta verificar infraestructura reutilizable.
- La materialización de aviso desde `subscription_notices` hacia `notifications` tenant-scoped debe ser una operación de servicio separada: validar el evento y el comercio de origen en plataforma, resolver destinatarios mediante el tenant y sus permisos vigentes, y escribir de forma idempotente. No exponer tablas G/H o G/X a RLS comercial.
- No mantener locks del plano SaaS mientras se realiza envío externo. No se identificó una necesidad que justifique outbox genérica en v1.

## 3. Revisión física y operativa de notificaciones

### 3.1 Responsabilidades ya definidas

- `notifications`: evento lógico tenant-scoped y destinatario efectivo, con referencias opcionales al origen de seguridad cuando corresponda.
- `notification_deliveries`: una entrega por canal/destinatario, intentos, estados y referencia externa saneada.
- `subscription_notices`: aviso planificado en el plano SaaS; no replica intentos por canal ni estado del proveedor.
- `audit_events`: libro append-only de auditoría; no es cola de entrega.
- `sync_operations`: ingreso/idempotencia de comandos offline; no es outbox saliente.
- Los grupos de notificación no conceden permisos ni amplían alcance. La membresía, permiso, canal y sucursal del destinatario se revalidan al resolver y antes del despacho.
- Fallo de un canal no bloquea los demás. Aceptación del proveedor no equivale a lectura ni atención. Un webhook tardío no puede revertir estado terminal.

### 3.2 Cierres físicos todavía no demostrados

Los documentos describen atributos funcionales, pero no se encuentra una definición física completa y verificable, columna por columna, para las dos entidades compartidas. Antes del DDL deben quedar fijados:

1. PK, claves candidatas y FK compuestas tenant-safe entre notificación, destinatario, membresía, grupo/alerta y entrega.
2. Clave de deduplicación de evento lógico y unicidad de entrega por notificación + canal + destinatario efectivo + episodio/versión. La clave debe permitir un nuevo episodio legítimo sin duplicar reintentos del anterior.
3. Estado y timestamps separados para notificación lógica y entrega por canal; vocabulario terminal y transiciones monotónicas.
4. Claim/lease del worker: propietario del lease, vencimiento, heartbeat si aplica, intento/ordinal, recuperación tras caída y protección frente a dos workers concurrentes.
5. Política de reintento: backoff, jitter, límite técnico, clasificación de errores, expiración y destino de fallos terminales. No se declara una dead-letter queue separada sin justificarla; el estado terminal y la consulta/reproceso autorizado deben quedar especificados.
6. Idempotencia de despacho y webhook por proveedor/cuenta/ambiente/referencia externa; firma y protección contra replay. Un webhook tardío no puede degradar un estado terminal.
7. Minimización de payload, retención por clase de notificación, saneamiento de errores y prohibición de credenciales, tokens, URL firmadas y datos sensibles completos.
8. Predicados RLS separados para destinatario, administrador autorizado, servicio worker y plano SaaS; INSERT/UPDATE/SELECT/DELETE por operación, sin BYPASSRLS ni acceso directo del proveedor.
9. Revalidación de membresía, permiso, sucursal, preferencias y canal inmediatamente antes de despachar; revocación/cambio de destinatario debe cancelar lo no iniciado o generar una nueva entrega autorizada, no alterar la evidencia histórica.
10. Reconciliación periódica entre aviso SaaS, notificación tenant y entregas por canal, con claves idempotentes y sin duplicar el motor de jobs.

### 3.3 Orden de locks para workers

- El claim/lease de una entrega debe ser breve y no mantener locks de dominio mientras se llama a correo/WhatsApp/proveedor.
- Después del claim, el worker vuelve a validar el estado y destinatario en una transacción corta. Si necesita modificar una entidad de dominio, debe respetar íntegramente la precedencia global y no adquirir locks de orden inferior después de locks de notificación.
- La llamada de red ocurre fuera de la transacción de dominio. El resultado se persiste en una transacción nueva e idempotente.
- La auditoría de la entrega se inserta con el resultado correspondiente, sin convertir `audit_events` en cola ni introducir dependencia circular.
- El orden entre claim técnico, revalidación de seguridad y actualización de entrega requiere un contrato físico específico antes del DDL; la matriz global no autoriza invertir clases de lock.

## 4. Matriz de hallazgos y pruebas

| ID | Hallazgo | Estado | Criterio de cierre |
|---|---|---|---|
| RLN-01 | Aceptación de pedido y reservas siguen orden compatible, pero falta matriz de claves múltiples | Parcial | Orden estable de documentos, reservas y saldos; carreras pedido/reserva/venta. |
| RLN-02 | Entrega a venta no fija completamente el orden entre puente, entrega y venta | Abierto | Aplicar rangos canónicos de documento y probar reversión/conversión concurrente. |
| RLN-03 | Producción ordena saldos, pero falta cobertura de productos compartidos como ingrediente/salida | Abierto | Bloqueo de saldos único y ordenado; pruebas con recetas/órdenes concurrentes. |
| RLN-04 | Transferencia no cierra carreras despacho/recepción/diferencia/cierre | Abierto | Matriz de locks por etapa y pruebas de recepción parcial/reintento. |
| RLN-05 | Conteo/ajuste revalida saldo bajo bloqueo, pero falta prueba cruzada con ventas/compras/transferencias | Abierto | Conciliación concurrente sin snapshots obsoletos ni saldo perdido. |
| RLN-06 | `notifications`/`notification_deliveries` no tienen contrato físico completo verificable | Abierto | Columnas, FK, índices, estados, lease, retry, retención y RLS completos. |
| RLN-07 | Materialización `subscription_notices` → `notifications` está definida conceptualmente, no probada | Abierto | Idempotencia, destinatario revalidado, aislamiento G/X vs X/T y crash/recovery. |
| RLN-08 | Workers de notificación/alerta requieren pruebas de concurrencia y caída | Abierto | Dos workers, lease vencido, webhook duplicado/tardío, fallo por canal y reentrega. |

Pruebas mínimas que deben añadirse a la suite PostgreSQL:
- RLN-T01: dos pedidos intentan reservar el último disponible simultáneamente.
- RLN-T02: expiración de reserva y conversión a venta compiten; solo un efecto válido.
- RLN-T03: entregas parciales concurrentes no superan cantidades aceptadas ni duplican ventas/cargos.
- RLN-T04: producción A consume producto X y produce Y mientras producción B consume Y y produce X; no deadlock permanente ni confirmación parcial.
- RLN-T05: despacho/recepción parcial/reapertura de diferencia de transferencia se ejecutan concurrentemente sin duplicar movimiento ni tránsito.
- RLN-T06: conciliación de conteo compite con venta/compra/transferencia; corte y diferencia quedan consistentes.
- RLN-T07: dos workers reclaman la misma entrega; un solo claim vigente y un solo efecto externo idempotente.
- RLN-T08: worker cae después del claim, después del envío y antes de persistir respuesta; recuperación sin duplicación lógica.
- RLN-T09: webhook duplicado o tardío no degrada estado terminal ni duplica entrega.
- RLN-T10: aviso SaaS materializado dos veces o tras crash crea una sola notificación por destinatario lógico.
- RLN-T11: usuario revocado/canal deshabilitado antes del despacho no recibe el mensaje; evidencia y estado quedan auditados.
- RLN-T12: RLS niega cruce tenant, sucursal, destinatario y plano plataforma, con runtime sin BYPASSRLS.

## 5. Impacto y estado

- No se agregan entidades.
- No se modifica el criterio de no crear outbox genérica en v1.
- No se cambia la separación entre `sync_operations`, `audit_events`, `notifications`, `notification_deliveries` y `subscription_notices`.
- Se identifican ocho hallazgos RLN-01 a RLN-08 y doce pruebas RLN-T01 a RLN-T12.
- M06-B26 permanece abierto por conciliación exhaustiva y pruebas de locks.
- M06-B27 permanece abierto por cierre físico, RLS, workers y recuperación de notificaciones.
- No se creó DDL, no se ejecutó PostgreSQL y no se afirma que existan workers o integraciones operativas.
