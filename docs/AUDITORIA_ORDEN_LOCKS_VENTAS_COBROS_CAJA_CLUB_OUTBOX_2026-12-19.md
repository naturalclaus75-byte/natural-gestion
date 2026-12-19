# Auditoría transversal de locks — ventas, cobros, caja, Club y outbox

**Fecha:** 19 de diciembre de 2026.  
**Estado:** auditoría documental pre-DDL; no certifica un orden global ejecutable ni habilita M06.

## 1. Alcance y fuentes cotejadas

Se revisaron los contratos de:
- `DICCIONARIO_FISICO_VENTAS_CLIENTES_COBROS.md`
- `DICCIONARIO_FISICO_CAJAS_FONDOS_ARQUEOS.md`
- `DICCIONARIO_FISICO_CLUB_BENEFICIOS.md`
- `CONTRATO_TRANSACCIONAL_RLS_CLUB_BENEFICIOS.md`
- `REVISION_FISICA_RELACIONAL_VENTAS_COBROS_CREDITOS.md`
- `REVISION_FISICA_RELACIONAL_CAJAS_FONDOS_LIQUIDACIONES.md`
- `REVISION_FISICA_RELACIONAL_CLUB_BENEFICIOS.md`
- `REVISION_FISICA_RELACIONAL_PEDIDOS_RESERVAS_CATALOGO_ENTREGAS_PRODUCCION.md`
- `MATRIZ_ESTADOS_RESERVAS_Y_ORDEN_GLOBAL_LOCKS_2026-12-19.md`
- `DECISIONES_CONTRATO_APERTURA_Y_CONSUMO_RESERVAS_2026-12-19.md`

La auditoría identifica contratos documentados y dependencias explícitas. No presupone que una tabla, procedimiento, outbox o lock exista en PostgreSQL.

## 2. Hechos contractuales confirmados

### 2.1 Venta y entrega

1. La venta confirmada es inmutable y su confirmación reúne en una unidad lógica el documento, obligación, inventario/costo, aplicaciones iniciales, caja cuando corresponda y puntos Club.
2. La conversión de entrega requiere una única transacción lógica para venta, renglones, `delivery_sales`, consumo de reserva, inventario/costo y efectos financieros iniciales. UNIQUE `(business_id,delivery_id)` e idempotencia impiden una segunda venta por entrega.
3. La venta directa sin pedido/reserva comienza en el dominio venta. El flujo de entrega debe respetar la jerarquía pedido/renglones → entrega/detalles → reserva/detalles → venta/puente → productos → balances → costos.
4. El documento de ventas exige bloqueo/versionado de productos afectados en orden determinista para venta inventariable; la política de stock y el saldo se revalidan dentro de la transacción.
5. El control de crédito se serializa por cliente/comercio, incluso entre sucursales. El diccionario requiere bloqueo/serialización por cliente para impedir que operaciones concurrentes superen el límite.

### 2.2 Cobros, aplicaciones y créditos monetarios

1. Cobro, componente, aplicación, crédito de cliente y movimiento de caja/fondos son hechos distintos.
2. Las aplicaciones deben bloquear tanto el saldo disponible del pago como las obligaciones destino, en orden estable; la suma aplicada no puede superar el pago disponible ni el saldo de la obligación.
3. La aplicación de créditos bloquea/versiona el saldo del cliente y se confirma atómicamente con su asiento.
4. Un componente de pago produce como máximo un movimiento en efectivo o fondos, nunca ambos. El ledger financiero referencia al componente; no existe FK inversa desde el componente.
5. El excedente de cobro solo se convierte en crédito por asiento explícito; nunca puede permanecer simultáneamente como disponible del pago y crédito.

### 2.3 Caja y fondos

1. La sesión debe estar abierta y corresponder a la caja/sucursal exacta cuando se contabiliza un efecto automático.
2. Una sola sesión no finalizada puede existir por caja; la apertura requiere bloqueo/chequeo transaccional. Los cierres pendientes bloquean nueva apertura.
3. Cada componente en efectivo produce exactamente un movimiento de caja. Los medios bancarios/electrónicos producen el efecto de fondos que corresponda o quedan pendientes; no se inventa acreditación.
4. Transferencias entre cuentas/fondos son atómicas o recuperables por outbox, con idempotencia por etapa/dirección.
5. Los documentos de caja definen invariantes y algunas necesidades de bloqueo, pero no publican un orden transversal completo entre sesión, componente, cuenta de fondos, documento comercial y ledgers de origen.

### 2.4 Club

1. La acreditación por venta bloquea/serializa la venta fuente, luego la membresía, y crea ledger/lotes en la misma transacción o consumidor estrictamente idempotente.
2. El canje bloquea membresía y luego lotes candidatos FEFO en orden estable: vencimiento, creación e ID.
3. Devolución/anulación bloquea venta/asiento de acumulación y membresía en orden determinista; recupera solo lotes originales y genera deuda por la parte no disponible.
4. Reversión de canje bloquea canje, débito, consumos y lotes originales en orden estable.
5. Expiración usa claim/lease, pero revalida bajo locks compatibles con canje/devolución/reversión.
6. El contrato Club exige orden interno documento fuente → membresía → ledger fuente/lotes. No define cómo intercalar esos recursos con inventario, caja, crédito de cliente y reservas en una transacción comercial completa.

## 3. Grafo de dependencias documentadas

Las flechas indican precedencia contractual o recurso que debe estar validado antes de confirmar el siguiente efecto; no son una certificación de orden SQL:

- **Venta directa:** comando/idempotencia → venta/renglones → validación de crédito del cliente (si aplica) → inventario/productos/saldos/costos → aplicaciones y componentes iniciales → sesión/caja o cuenta de fondos → membresía/ledger/lotes Club → resultado/outbox.
- **Entrega web:** comando/idempotencia → pedido/renglones → entrega/detalles → reserva/detalles → venta/renglones/puente → inventario/productos/saldos/costos → aplicaciones/efectos financieros → sesión/caja o fondos → membresía/ledger/lotes Club → resultado/outbox.
- **Cobro posterior:** comando/idempotencia → cobro/componentes → pago disponible y obligaciones destino → aplicación/proyección de cuenta corriente → sesión/caja o cuenta de fondos → resultado/outbox.
- **Canje:** comando/idempotencia → canje/débito → membresía → lotes FEFO → entrega/efecto de inventario si el beneficio lo requiere → resultado/outbox.
- **Devolución:** comando/idempotencia → devolución/renglón original → venta/asiento de acumulación → cliente/crédito monetario si aplica → inventario si hay recepción física aceptada → membresía/ledger/lotes Club → resultado/outbox.

Los flujos de venta y entrega tienen solapamientos reales. La matriz de reservas ya propone un orden común para pedido, entrega, reserva, venta, inventario y costos. El Club añade un suborden de recursos de socio. Caja/cobros aún no especifican una posición única compatible para todos los caminos.

## 4. Riesgos y brechas

| ID | Hallazgo | Riesgo | Cierre requerido |
|---|---|---|---|
| LK-01 | Ventas exige bloqueo por cliente para crédito y también bloqueos de stock; no define precedencia entre cliente, venta y productos. | Dos operaciones mixtas pueden invertir el orden si servicios separados toman locks parciales. | Publicar orden único para venta, cliente/obligación, inventario y reversión. |
| LK-02 | Aplicaciones bloquean pago y obligaciones, pero no se fija un orden canónico para múltiples pagos/obligaciones ni su relación con crédito cliente. | Deadlock o doble aplicación bajo concurrencia cruzada. | Ordenar por clase y claves estables; incluir ledger/proyección de crédito. |
| LK-03 | Caja exige sesión abierta y movimientos únicos por componente, pero no define lock order sesión/caja → componente → ledger ni su posición frente a venta/cobro. | Efecto financiero duplicado, sesión cerrada durante contabilización o ciclos de locks. | Definir lock y revalidación de sesión antes de insertar movimiento; armonizar con el documento fuente. |
| LK-04 | Club fija fuente → membresía → ledger/lotes, sin ubicación global frente a inventario/caja/credit. | Un flujo podría bloquear membresía y esperar venta mientras otro bloquea venta y espera membresía. | Toda operación de venta debe adquirir primero la fuente comercial y luego membresía; ningún servicio Club debe volver a tomar locks de clases anteriores. |
| LK-05 | Reversión de venta/devolución coordina inventario, crédito, caja/fondos y Club, pero no hay un orden transversal único publicado. | Deadlocks y reversión parcial de hechos relacionados. | Orquestador único con lock set completo y rollback integral. |
| LK-06 | Outbox aparece como alternativa en ciertos flujos, pero no se ha cotejado un contrato físico común de outbox, deduplicación, lease, orden, estados y claves. | Mensaje duplicado/perdido o efecto externo declarado antes del commit. | Definir outbox transaccional y consumidores idempotentes; no llamar servicios externos con locks de dominio abiertos. |
| LK-07 | La conversión de entrega exige que `delivered`, consumo de reserva, venta y puente queden coherentes, pero el momento de confirmación probatoria y conversión sigue abierto. | Entrega marcada como entregada sin venta/consumo o consumo prematuro. | Una única operación de dominio debe registrar la evidencia de entrega y convertirla atómicamente; si se separa, usar estado intermedio explícito y no consumir hasta el commit de conversión. |
| LK-08 | El diccionario de reservas exige lock de pedido/renglones y balances al crear reserva; la jerarquía nueva agrega entrega y reserva antes de venta y productos. | Inversión con venta directa si el servicio de inventario adquiere locks de pedido/reserva. | Inventario no puede llamar hacia atrás a pedido/reserva; venta directa no bloquea clases anteriores a venta. |
| LK-09 | La unicidad de componente entre cash_movements y fund_movements se valida transaccionalmente; los índices parciales por ledger no bastan para excluir el otro ledger por sí solos. | Doble contabilización entre ledgers. | Procedimiento/trigger transaccional único con idempotencia y prueba concurrente. |

No se concluye que exista un ciclo concreto ya ejecutable porque los diccionarios no describen todos los locks SQL reales. Sí existen brechas suficientes para impedir certificar que el orden actual propuesto sea global.

## 5. Orden de orquestación recomendado para evaluación

No aprobar todavía como orden final de PostgreSQL. Para diseñar el orquestador, adoptar estas reglas:

1. Reclamar idempotencia y validar contexto/permisos sin esperar recursos externos.
2. En flujos web, bloquear pedido/renglones → entrega/detalles → reserva/detalles.
3. Bloquear la fuente comercial y sus renglones/puente (venta o devolución) antes de cualquier subservicio que pueda necesitarla.
4. Adquirir todos los locks de crédito/obligaciones/pagos que correspondan, con orden por clase y claves estables; definir si el lock del cliente antecede o sigue a la cabecera de venta.
5. Adquirir productos y proyecciones de inventario por `(business_id,branch_id,product_id)` ascendente; luego estado/eventos de costo.
6. Adquirir la sesión/caja o cuenta de fondos y validar su estado temporal antes de insertar los movimientos financieros; su posición exacta debe cerrarse contra pagos y reversos.
7. Para efectos Club derivados de venta/devolución, bloquear membresía después de la fuente comercial y antes de ledger/lotes; lotes en FEFO estable.
8. Insertar eventos/outbox/auditoría transaccionalmente. No mantener locks mientras se publica a broker, se envía WhatsApp, se consulta proveedor o se espera a un tercero.

La secuencia 4–6 y la ubicación de Club frente a inventario/caja permanecen deliberadamente sin certificación hasta resolver LK-01..LK-06. No se debe codificar un orden parcial como si fuera global.

## 6. Decisiones específicas sobre entrega y venta

- La entrega solo puede consumir reserva después de evidencia probatoria válida de entrega.
- La opción preferida es que una única transacción de conversión registre la confirmación probatoria `delivered`, venta/renglones, puente, consumo de reserva, inventario/costo y efectos iniciales financieros/Club que correspondan.
- Si el negocio necesita separar el registro de entrega de la conversión a venta, se debe introducir un estado intermedio explícito, no terminal ni consumible; la entrega no puede quedar en `delivered` con efectos pendientes sin reconciliación durable.
- La venta por entrega es única; un reintento devuelve el mismo resultado y no duplica venta, stock, cobro, caja, puntos ni outbox.
- Una venta directa nunca toma locks de pedido/reserva; una entrega sí sigue la jerarquía web antes de llegar a la venta. Ambos caminos convergen en un único servicio interno de confirmación de venta que recibe el lock set ya adquirido y no adquiere clases anteriores.

## 7. Outbox: contrato mínimo pendiente

Antes de usar outbox como alternativa a una transacción lógica, documentar:
- registro en la misma transacción que el hecho de dominio y su idempotency/correlation key;
- tipo de evento y versión de esquema;
- destino/consumidor, clave de deduplicación y hash del payload;
- estados pending/claimed/processed/retry/dead-letter (o vocabulario aprobado);
- claim/lease, expiración y recuperación por worker;
- orden por agregado cuando sea necesario, sin usar timestamp local;
- política de reintentos, backoff, límite y observabilidad;
- consumidor idempotente que registre el efecto y el resultado en una transacción propia;
- tratamiento de fallo permanente y reconciliación manual autorizada;
- prohibición de publicar/red externa antes del commit o con locks de dominio abiertos.

Outbox no sustituye una transacción atómica cuando varios ledgers PostgreSQL deben confirmarse juntos. Es adecuado para efectos posteriores externos o dominios separados con estado explícito y recuperación.

## 8. Pruebas obligatorias derivadas

- LK-T01: dos ventas a crédito simultáneas del mismo cliente en sucursales distintas; límite respetado y sin deadlock.
- LK-T02: venta directa y entrega web sobre los mismos productos; disponible neto de reservas respetado.
- LK-T03: dos aplicaciones cruzadas (pago A→obligación B y pago B→obligación A) con orden determinista.
- LK-T04: cobro y cierre de sesión concurrentes; o el cobro confirma antes del cierre o se rechaza/reconcilia, nunca se contabiliza en sesión cerrada.
- LK-T05: componente de pago concurrente intentando insertarse en cash_movements y fund_movements; solo un ledger gana.
- LK-T06: confirmación de venta con efecto Club concurrente con canje/expiración del mismo socio; deuda/lotes no negativos.
- LK-T07: devolución concurrente con acreditación/canje del socio; reversión exacta sin recuperar lotes posteriores.
- LK-T08: conversión de entrega concurrente con cancelación/expiración de reserva; solo una transición efectiva.
- LK-T09: error después de cada efecto intermedio; rollback completo de la transacción unitaria.
- LK-T10: timeout posterior al commit y reintento de la misma clave; devuelve resultado persistido sin duplicados.
- LK-T11: worker con lease vencido no procesa un lote/outbox reclamado por otro.
- LK-T12: deadlock inducido entre caminos de venta, cobro, devolución, caja y Club; reintento completo idempotente y sin efectos dobles.

## 9. Dictamen y bloqueos

- **Cerrado documentalmente:** venta/entrega exige unidad atómica o mecanismo recuperable; idempotencia; aplicación de cobros con límites; sesión válida para caja; unicidad de efecto por componente; suborden interno Club.
- **No cerrado:** orden global entre cliente/crédito, pagos/obligaciones, inventario/costos, sesión/caja/fondos, membresía/Club y outbox.
- **No cerrado:** instante transaccional exacto de `delivered` y conversión a venta.
- **No documentado suficientemente:** contrato físico transversal de outbox.
- **No se detecta un ciclo SQL demostrado** sin código/procedimientos ejecutables; se identifican riesgos de inversión y faltan contratos para descartarlos.
- **No se generó DDL ni SQL productivo, no se modificó PostgreSQL, no se ejecutaron pruebas/harness y M06 permanece bloqueado.**

## 10. Próximas decisiones de cierre

1. Definir lock único del agregado cliente/crediticio y su precedencia respecto de `sales`.
2. Definir lock de caja/sesión y fondos y su precedencia respecto del componente de pago.
3. Confirmar si todos los efectos de venta y entrega permanecen en una sola transacción PostgreSQL, o identificar con precisión cuáles pasan a outbox.
4. Aprobar el contrato común de outbox.
5. Aprobar la operación única `delivered + delivery_sales + sale + reservation consumption` o diseñar el estado intermedio explícito.
6. Incorporar el orden transversal final en los diccionarios de ventas, caja, Club, reservas y en la matriz maestra de locks.

## 11. Frontera de atomicidad y contrato de outbox

El contrato complementario [CONTRATO_OUTBOX_TRANSACCIONAL_Y_ORQUESTACION_COMERCIAL_2026-12-19.md](CONTRATO_OUTBOX_TRANSACCIONAL_Y_ORQUESTACION_COMERCIAL_2026-12-19.md) distingue hechos internos y efectos externos. Los ledgers internos que los diccionarios declaran atómicos no deben moverse a consumidores asíncronos independientes. El evento outbox se inserta en la transacción productora y solo se publica después del commit.

Se propone publicación al menos una vez con deduplicación/idempotencia del consumidor; no se promete exactly-once extremo a extremo. El worker usa claim/lease y no mantiene locks de dominio durante I/O. Se detallan 12 pruebas OB-01..OB-12.

La jerarquía de recursos se expresa por clases candidatas, sin certificar el orden total entre crédito, pagos, caja/fondos, inventario/costos y Club. Para cerrar ese orden es indispensable cotejar los procedimientos y locks SQL efectivos, incluidos los locks implícitos de FKs/índices, y ejecutar pruebas PostgreSQL concurrentes.
