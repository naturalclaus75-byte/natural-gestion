# Contrato de outbox transaccional y orquestación comercial

**Fecha:** 19 de diciembre de 2026.  
**Estado:** especificación documental; no es DDL ni implementación.  
**Propósito:** fijar la frontera entre atomicidad PostgreSQL y efectos asíncronos, y establecer una jerarquía candidata de recursos para revisión técnica.

## 1. Principio rector

El outbox no sustituye una transacción atómica entre ledgers que residen en la misma base PostgreSQL. Una operación comercial confirmada no puede publicar una venta, dejar pendiente su inventario, y luego intentar completar caja o Club como si fueran pasos independientes.

La transacción de dominio debe confirmar conjuntamente todos los hechos internos que el contrato funcional declara inseparables. El outbox se inserta en esa misma transacción para comunicar el commit a procesos posteriores. La publicación externa ocurre después del commit y nunca mientras se mantienen locks de dominio.

## 2. Clasificación de efectos

| Efecto | Frontera propuesta | Regla |
|---|---|---|
| Venta, renglones y obligación | Transacción de dominio | Atómicos e idempotentes |
| Aplicaciones iniciales de cobro | Transacción de dominio | Atómicas con venta y obligación |
| Movimientos de inventario y costos | Transacción de dominio | Atómicos con el hecho fuente |
| Movimiento de caja/fondos inicial | Transacción de dominio | Si corresponde al componente y la sesión es válida |
| Acreditación Club por venta | Transacción de dominio | Atómica con la fuente comercial y ledger/lotes |
| Consumo de reserva y puente de entrega | Transacción de conversión | Atómicos con entrega/venta/inventario/costo |
| Notificación WhatsApp/email/push | Outbox posterior al commit | No puede condicionar retroactivamente el commit comercial |
| Webhook a tercero / sincronización externa | Outbox posterior al commit | Idempotencia por destino y evento |
| Proyección de búsqueda o analítica externa | Outbox posterior al commit | Reprocesable y reconstruible |
| Integración bancaria/adquirente | Proceso separado con estado explícito | No declarar acreditación por mera emisión del mensaje |

La clasificación no autoriza sacar del commit un ledger PostgreSQL que los diccionarios actuales exigen atómico. Cualquier excepción requiere cambiar primero el contrato del dominio, describir estados intermedios y definir reconciliación.

## 3. Registro físico propuesto

Entidad lógica: `outbox_events`. No se declara tabla existente ni se aprueba DDL.

Campos mínimos a evaluar:
- `id`, `business_id`, `event_type`, `schema_version`.
- `aggregate_type`, `aggregate_id`, `aggregate_sequence` cuando el orden por agregado sea necesario.
- `source_operation_type`, `source_operation_id`, `idempotency_key`, `correlation_id`.
- `destination` o consumidor lógico, sin secretos de conexión.
- `payload` mínimo versionado y `payload_hash`; evitar datos personales innecesarios.
- `status`: `pending`, `claimed`, `processed`, `retry`, `dead_letter`, `cancelled_by_compensation` (este último solo si se define una semántica explícita).
- `available_at`, `attempt_count`, `lease_owner`, `lease_expires_at`, `claimed_at`, `processed_at`.
- `last_error_code` y detalle técnico saneado; nunca tokens, credenciales o payloads sensibles completos.
- `created_at` servidor.

Restricciones candidatas:
- Unicidad tenant-scoped para la clave idempotente del evento fuente/destino.
- Hash canónico: misma clave y mismo hash devuelve el resultado previo; misma clave con hash distinto es conflicto.
- `aggregate_sequence` única por agregado y flujo cuando se requiera orden estricto.
- CHECK de coherencia entre estado y campos de lease/fecha.
- FK tipadas a fuentes concretas cuando sea viable; no crear referencias polimórficas sin integridad verificable.
- El evento es append-only en cuanto a identidad, fuente, tipo, versión y payload. Los cambios de estado/claim deben auditarse como transiciones controladas o eventos de intento separados.

## 4. Transacción productora

1. Autenticar y autorizar el comando; derivar tenant, actor y sucursal desde contexto confiable.
2. Reclamar idempotencia y comparar hash del comando.
3. Adquirir locks de dominio conforme al orden aprobado para ese caso.
4. Revalidar estados, cantidades, saldos, políticas y permisos después de adquirir locks.
5. Insertar los hechos y proyecciones internas requeridas.
6. Insertar el/los eventos outbox con claves deterministas, versión y payload derivado de snapshots confirmados.
7. Guardar resultado idempotente de la operación.
8. Commit único.

Si cualquier paso anterior falla, no debe persistir ni el hecho de dominio ni su evento outbox. Un timeout después del commit se resuelve reintentando la misma clave, no creando otra operación.

## 5. Worker publicador y lease

- Reclamar lotes pequeños mediante una operación atómica de claim; no mantener una transacción abierta durante I/O externo.
- El claim asigna owner, lease y contador de intento. La expiración del lease permite recuperación, no garantiza que el worker anterior se haya detenido.
- Antes de marcar processed, el worker debe comprobar que sigue siendo propietario del lease mediante token/versión de claim.
- Si el proceso externo acepta una solicitud pero se pierde la respuesta, repetir con la misma clave idempotente de destino.
- Aplicar backoff exponencial acotado con jitter, límite configurable y clasificación de errores transitorios/permanentes.
- Tras el límite, enviar a dead-letter con causa saneada, alerta y procedimiento de reintento/reconciliación autorizado.
- Un worker no modifica ledgers comerciales fuente ni inventa una nueva clave para recuperar el mismo evento.
- No depender de timestamps del dispositivo para orden global. Para eventos de un agregado, usar secuencia asignada en servidor dentro de la transacción productora.

## 6. Consumidor

Cada consumidor debe:
1. Validar tipo y versión de esquema.
2. Registrar deduplicación por evento/destino.
3. Validar que el evento corresponde al tenant/destino esperado.
4. Ejecutar su efecto externo con clave idempotente estable.
5. Persistir resultado, referencia externa y estado en su propio límite transaccional.
6. Si la llamada externa no es idempotente, definir consulta/reconciliación antes de reintentar; no prometer entrega exactamente una vez.

La garantía real es publicación al menos una vez más deduplicación/idempotencia del consumidor. No se afirma “exactly once” sobre redes o proveedores externos.

## 7. Orden candidato de locks: clases y límites

Esta sección es una propuesta de arquitectura para cotejo con SQL/procedimientos futuros, no una instrucción ejecutable certificada.

### 7.1 Clases de recursos

A. Comando/idempotencia y contexto de operación.  
B. Agregados de flujo web: pedido/renglones → entrega/detalles → reserva/detalles.  
C. Documento fuente comercial y renglones: venta o devolución; en canje, documento de canje.  
D. Agregado financiero del cliente: cliente/crédito consolidado, obligaciones y cobros/aplicaciones requeridos.  
E. Recursos de pago y caja/fondos: componentes, sesión/caja receptora y cuenta/fondo según medio.  
F. Inventario y costo: productos ordenados por tenant/sucursal/producto → balances → estado/eventos/capas de costo.  
G. Club: membresía → lotes FEFO ordenados por vencimiento/creación/ID → ledger/consumos.  
H. Outbox y auditoría transaccional.

### 7.2 Regla de no inversión

- Un servicio de clase posterior no puede adquirir locks de una clase anterior.
- Ningún worker de outbox puede volver a bloquear el agregado fuente para completar una transacción comercial ya confirmada.
- Los servicios internos reciben el lock set/contexto de orquestación y no adquieren silenciosamente locks de clases anteriores.
- Si dos operaciones necesitan los mismos recursos en distinto orden, el orden debe corregirse antes de implementar; no se acepta “resolver” solo con reintentos.
- Multi-recurso: ordenar claves dentro de cada clase de forma estable y uniforme.
- Lecturas previas sin lock son orientativas; revalidar después de adquirir el conjunto de locks.
- No mantener locks durante llamadas de red, broker, WhatsApp, email, proveedor o interacción humana.

### 7.3 No se declara aún un orden total C–G

Los contratos existentes sí imponen subórdenes:
- Venta/crédito: serialización por `(business_id,client_id)`.
- Cobros/aplicaciones: saldo del pago y obligaciones destino bloqueados en orden estable.
- Caja: sesión abierta válida al contabilizar; componente produce como máximo un efecto de caja o fondos.
- Inventario: productos afectados en orden determinista antes de actualizar balances y costos.
- Club: documento fuente → membresía → ledger/lotes; canje bloquea membresía y lotes FEFO.
- Entrega: pedido → entrega → reserva → venta/puente → inventario/costos.

Pero todavía no existe una especificación de procedimientos que muestre exactamente qué filas se bloquean y cuándo. En particular, las relaciones FK de venta a caja/sesión, el agregado de crédito compartido, la posición de caja/fondos y la posición de Club pueden producir dependencias que deben probarse con SQL real. Esta especificación no inventa una precedencia final para ocultar esa brecha.

## 8. Orquestadores requeridos

- `confirm_sale`: venta directa; adquiere recursos de venta, crédito, pagos/caja, inventario/costos y Club conforme al orden global aprobado; confirma todo en una transacción.
- `convert_delivery_to_sale`: pedido → entrega → reserva → venta/puente y mismos efectos internos de `confirm_sale`, sin reentrar ni invertir locks.
- `confirm_customer_payment`: cobro/componentes, aplicaciones, crédito explícito si corresponde y caja/fondos; no crea una segunda entrada por cada obligación.
- `confirm_sale_return`: devolución comercial/crédito, recepción física si la hay, inventario/costos y reversión Club según contrato.
- `confirm_redemption`: canje, membresía/lotes FEFO y entrega/inventario cuando corresponda.
- Los nombres son contratos lógicos propuestos, no funciones existentes.

## 9. Pruebas mínimas de outbox

| ID | Escenario | Resultado |
|---|---|---|
| OB-01 | Rollback después de insertar evento, antes del commit | No queda hecho ni outbox |
| OB-02 | Commit exitoso y worker detenido | Evento pendiente recuperable |
| OB-03 | Proveedor acepta y worker pierde respuesta | Reintento con misma clave; no duplicar efecto |
| OB-04 | Lease vence y dos workers compiten | Solo propietario vigente confirma estado |
| OB-05 | Mismo evento/clave, payload distinto | Conflicto, no sobrescribir |
| OB-06 | Eventos del mismo agregado llegan fuera de orden | Consumidor retiene/reconcilia secuencia |
| OB-07 | Error permanente | Dead-letter y alerta, sin mutar fuente |
| OB-08 | Evento de otro tenant/destino | Rechazo y auditoría saneada |
| OB-09 | Reintento tras timeout posterior al commit | Mismo resultado idempotente |
| OB-10 | Compensación del hecho fuente | Evento compensatorio tipado; no borrar evento original |
| OB-11 | Worker antiguo retorna tras perder lease | No puede marcar processed ni alterar claim vigente |
| OB-12 | Payload contiene dato sensible innecesario | Prueba de minimización y redacción |

## 10. Decisiones y bloqueos

Cerrado como principio:
- Los ledgers internos declarados atómicos permanecen en la transacción de dominio.
- El outbox se escribe dentro del mismo commit y publica después.
- Publicación al menos una vez; consumidores idempotentes; no prometer exactly-once de extremo a extremo.
- No I/O externo con locks de dominio abiertos.
- La conversión de entrega conserva su atomicidad de dominio.

Pendiente antes de DDL:
1. Inspeccionar procedimientos reales y FKs/índices que determinan locks implícitos.
2. Resolver orden total entre crédito cliente, pagos/obligaciones, caja/sesión/fondos, inventario/costos y membresía/Club.
3. Decidir si la sesión de caja se bloquea como parte de la operación de venta o se valida mediante un mecanismo de serialización equivalente; no aceptar carrera cierre vs cobro.
4. Definir esquema físico de outbox, políticas de retención, privacidad, lease y dead-letter.
5. Ejecutar pruebas PostgreSQL concurrentes, de rollback, reintento y caída de proveedor.

**No se generó DDL, no se creó tabla, no se modificó PostgreSQL y no se ejecutaron pruebas. M06 permanece bloqueado.**
