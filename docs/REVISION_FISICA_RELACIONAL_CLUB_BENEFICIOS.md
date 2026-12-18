# Revisión física relacional — Club de Beneficios

**Fecha:** 18 de diciembre de 2026.  
**Estado:** revisión documental de cierre relacional del quinto dominio; no es DDL ni prueba PostgreSQL.  
**Fuentes:** diccionario físico Club, ventas/devoluciones, inventario, matriz maestra, inventario RLS y matriz relacional.

## 1. Dictamen

El Club tiene decisiones funcionales consistentes: un programa por comercio, socio asociado a cliente, puntos compartidos, ledger append-only, lotes con vencimiento fijado, FEFO, canjes online e idempotentes, saldo negativo por reversión y compensación con acreditaciones futuras.

El diccionario describe bien los procesos, pero aún no declara columnas concretas, PK/FK y restricciones para las 11 entidades. La revisión establece el contrato relacional mínimo. La acreditación de puntos con saldo negativo debe separar la porción que compensa deuda de puntos de la porción que crea un lote disponible. La reversión de canje ya quedó definida documentalmente en `CONTRATO_FISICO_REVERSO_CANJES_CLUB.md`; faltan incorporar sus columnas exactas y restricciones al cierre previo al DDL.

No se incorporan entidades nuevas. Se usan las 11 ya incluidas en la matriz.

## 2. Claves candidatas

| Tabla | Clave candidata requerida |
|---|---|
| `loyalty_programs` | UNIQUE `(business_id,id)`; UNIQUE `(business_id)` si existe un solo programa por comercio |
| `loyalty_program_events` | `(business_id,program_id,id)`; UNIQUE por clave idempotente |
| `clients` | `(business_id,id)` |
| `loyalty_memberships` | UNIQUE `(business_id,client_id)`; `(business_id,client_id,id)`; UNIQUE parcial `(business_id,identifier_normalized)` para socios activos |
| `loyalty_membership_events` | `(business_id,membership_id,id)`; UNIQUE idempotency key |
| `loyalty_point_ledger` | `(business_id,membership_id,id)`, `(business_id,client_id,id)` |
| `loyalty_point_lots` | `(business_id,membership_id,id)`; UNIQUE por asiento de acreditación que origina el lote |
| `loyalty_lot_consumptions` | `(business_id,membership_id,id)`; UNIQUE por asiento débito/lote/porción |
| `loyalty_redemptions` | `(business_id,branch_id,id)`; UNIQUE idempotency key |
| `loyalty_redemption_events` | `(business_id,redemption_id,id)`; UNIQUE idempotency key |
| `loyalty_rewards` | `(business_id,id)`; UNIQUE por código de recompensa dentro del comercio |
| `loyalty_point_expiration_runs` | `(business_id,id)`; UNIQUE por ventana/fecha de proceso |

## 3. Relaciones y FK tenant-safe

### 3.1 Programa y configuración

- `loyalty_programs(business_id)` → comercio. UNIQUE por comercio si el modelo conserva un programa único.
- `loyalty_program_events(business_id,program_id)` → programa del mismo comercio.
- Los eventos guardan actor/membresía y versión; no se actualiza la regla aplicada a lotes históricos.
- Vigencias de reglas no se solapan cuando son excluyentes. Versiones publicadas son inmutables.
- Un programa inactivo conserva socios, lotes y ledgers; impide nuevas operaciones ordinarias conforme a la regla.

### 3.2 Membresía e identidad

- `loyalty_memberships(business_id,client_id)` → cliente del mismo comercio; UNIQUE una membresía por cliente.
- `loyalty_membership_events(business_id,membership_id)` → membresía del mismo comercio.
- `identifier_normalized` es la identificación telefónica normalizada de la membresía; UNIQUE parcial por comercio para membresías activas. La sincronización con el teléfono del cliente se realiza mediante operación transaccional que valida colisiones antes de cambiarlo.
- La baja/suspensión es lógica; no elimina puntos, lotes ni historial.
- El saldo consolidado no implica que una membresía inactiva pueda canjear: estado activo se valida server-side.

### 3.3 Ledger, lotes y consumos

`loyalty_point_ledger` debe contener:
- `business_id`, `membership_id`, `client_id`, `branch_id NULL`.
- `entry_type`, `points_delta BIGINT` firmado, fecha efectiva y fecha servidor.
- Actor, motivo, idempotency key, correlation id y snapshot de regla.
- Referencias tipadas: `source_sale_id`, `source_sale_item_id`, `source_sale_return_id`, `source_sale_return_item_id`, `source_redemption_id`, `source_expiration_run_id`, `source_point_lot_id`, `reversal_of_ledger_entry_id`. Solo las referencias compatibles con el tipo de asiento se informan.
- FK compuestas a membresía/cliente, venta/renglón, devolución/renglón, canje, proceso de expiración y lote; todas con business_id y titular cuando corresponda.
- CHECK por tipo de evento para combinación de fuentes y signo. No se admite `source_type/source_id` polimórfico.
- UNIQUE idempotency key por comercio y UNIQUE parcial por fuente/evento que impida acreditar/revertir dos veces.

`loyalty_point_lots`:
- FK a membresía y al asiento de acreditación del mismo socio/comercio.
- UNIQUE por asiento de crédito que crea el lote; si un asiento requiere más de un lote, definir la clave de partición de forma explícita.
- Guarda puntos originalmente asignados al lote, fecha de acreditación, plazo aplicado, fecha de vencimiento y versión de regla.
- La fecha de vencimiento no se actualiza por cambios futuros de configuración.
- La cantidad disponible es derivada del ledger, consumos, expiraciones y reversiones; no es un campo editable.

`loyalty_lot_consumptions`:
- FK a lote y asiento débito del mismo comercio/membresía/cliente.
- CHECK `points_consumed > 0`.
- UNIQUE por `(business_id,ledger_entry_id,point_lot_id)` para que el mismo débito no consuma dos veces el mismo lote.
- El orden FEFO es vencimiento ascendente, creación ascendente e id estable como desempate.
- La suma de consumos coincide con el débito de canje; consumos acumulados no superan la disponibilidad del lote.
- Locks de membresía y lotes seleccionados serializan canjes, expiraciones y reversiones.

### 3.4 Canjes, recompensas y eventos

- `loyalty_redemptions(business_id,branch_id)` → sucursal del mismo comercio.
- `loyalty_redemptions(business_id,membership_id)` → socio activo; cliente debe coincidir con la membresía.
- `loyalty_redemptions(business_id,reward_id)` → recompensa vigente del comercio, cuando el canje sea por recompensa catalogada.
- `loyalty_redemption_events(business_id,redemption_id)` → canje del mismo comercio.
- Ledger debit referencia canje; la unicidad por source_redemption_id impide doble débito.
- Recompensa y programa son de comercio; una sucursal no crea catálogo independiente.
- Un canje confirmado requiere un único asiento de débito y consumos FEFO cuya suma coincide exactamente con puntos del canje. Canje rechazado no deja consumos ni ledger parcial.

### 3.5 Expiraciones

- `loyalty_point_expiration_runs` pertenece al comercio y a una ventana/fecha de procesamiento.
- Cada débito de expiración referencia lote y run. UNIQUE por lote/ventana o por lote de vencimiento impide expiración duplicada.
- La expiración solo toma remanente positivo vigente vencido; lote ya consumido/revertido no vuelve a expirar.
- Un proceso reanudable guarda cursor y resultado, pero no convierte la fecha del dispositivo en autoridad.
- La suma expirada no supera puntos originales del lote menos consumos/reversiones anteriores.

## 4. Reglas de saldo, reversión y compensación

### 4.1 Acreditación con saldo no negativo

Una acreditación positiva crea un asiento de ledger en la misma transacción. El asiento desglosa `points_delta = points_applied_to_debt + points_allocated_to_new_lots`. Solo la segunda porción crea un lote; `points_original` coincide con ella. Si todo el crédito compensa deuda, no se crea lote.

### 4.2 Acreditación con saldo negativo

La regla queda representada en un único asiento positivo por evento de acreditación, con desglose obligatorio:

- `points_delta`: total de puntos acreditados.
- `points_applied_to_debt`: porción que cancela deuda previa.
- `points_allocated_to_new_lots`: excedente disponible.

CHECK: `points_delta = points_applied_to_debt + points_allocated_to_new_lots`; ambos componentes son no negativos. Bajo lock de membresía, `points_applied_to_debt` no puede superar la deuda pendiente. Solo `points_allocated_to_new_lots > 0` crea un lote en la misma transacción, con `points_original` exactamente igual. Si toda la acreditación compensa deuda, no se crea lote. La deuda se deriva como `SUM(points_debt_created) - SUM(points_applied_to_debt)` y nunca se almacena como saldo editable.

### 4.3 Devolución/anulación de venta

- La reversión de puntos referencia venta/renglón original, devolución/renglón de devolución y asiento de acreditación revertido.
- `sale_return_reversal` es un asiento negativo por el total de puntos que se revierten. `points_recovered_from_lots` registra la porción retirada de la disponibilidad del lote original mediante filas `return_recovery` de `loyalty_lot_consumptions`.
- `points_debt_created` registra el remanente que ya no está disponible, incluidos los puntos de la acreditación original que se aplicaron a deuda y nunca generaron lote. CHECK: `-points_delta = points_recovered_from_lots + points_debt_created`.
- No se recuperan puntos de lotes posteriores. La reversión no supera el crédito original menos reversiones previas.
- La devolución comercial no se bloquea por deuda de puntos.
- El crédito monetario de devolución permanece en `customer_credit_ledger` y no se mezcla con el ledger Club.

### 4.4 Reversión de canje: contrato cerrado documentalmente

La política queda definida en [CONTRATO_FISICO_REVERSO_CANJES_CLUB.md](CONTRATO_FISICO_REVERSO_CANJES_CLUB.md):
- La porción elegible se restaura exclusivamente al lote consumido originalmente, si ese lote sigue vigente al confirmar la reversión, conservando su vencimiento.
- La porción cuyo lote venció no se restaura como saldo disponible; no se reactiva, no se extiende y no se sustituye con puntos de acreditaciones posteriores.
- La cantidad restaurada/no restaurable se limita al consumo original menos reversiones previas. Los consumos originales permanecen inmutables; la compensación se registra con filas/eventos append-only vinculados al consumo original.
- Solo se revierte la parte del beneficio no entregada/cancelable o físicamente recuperada y aceptada. Beneficios digitales emitidos, activados o consumidos son irreversibles por el flujo ordinario.
- La operación es online, autorizada, idempotente y atómica con el efecto de inventario cuando corresponda. No genera caja, efectivo ni crédito monetario.
- Se reutilizan `loyalty_redemptions`, `loyalty_redemption_events`, `loyalty_point_ledger` y `loyalty_lot_consumptions`; no se agrega entidad.

La política funcional y el desglose físico de ledger/lotes quedan cerrados documentalmente; faltan completar las columnas/FK de todas las entidades, estados definitivos, predicados RLS y constraints agregadas ejecutables antes del DDL.

### 4.5 Conciliación de disponibilidad, deuda y reversión

El ledger y el detalle de lotes deben conciliar con estas magnitudes:

- Deuda pendiente = `SUM(points_debt_created) - SUM(points_applied_to_debt)`; no puede ser negativa.
- Disponibilidad de lote = `points_original - redemption_consumption - return_recovery - expiration_debit + redemption_restoration`.
- `redemption_nonrestorable` deja trazabilidad de puntos vencidos no restaurados, pero no modifica disponibilidad ni crea asiento positivo.
- Saldo neto = puntos disponibles en lotes vigentes menos deuda pendiente. Para conciliar con `SUM(points_delta)`, se descuenta la expiración efectiva aún no contabilizada por el worker; cuando se registra `expiration_debit`, esa expiración pendiente deja de descontarse.

La reversión de canje usa `redemption_restoration` solo para lote original vigente y `redemption_nonrestorable` sin asiento de ledger cuando el lote ya venció. La restauración + porción no restaurable nunca supera el consumo original.

## 5. Constraints e invariantes

| Entidad/proceso | Declarativa | Transaccional |
|---|---|---|
| Programa | UNIQUE por comercio, FK tenant | versión/vigencia no solapada |
| Membresía | UNIQUE comercio/cliente; UNIQUE parcial teléfono activo | sincronizar teléfono cliente y membresía |
| Ledger | FK tipadas, CHECK por `entry_type` y desglose, idempotencia | conciliación deuda/lotes y no doble asignación |
| Lote | FK a crédito asignado, UNIQUE asiento fuente | disponible derivado; vencimiento inmutable |
| Consumo | FK lote/ledger/evento y autorreferencia; CHECK `record_kind` | límites acumulados de consumo, recuperación, expiración y restauración |
| Canje | FK socio/recompensa/sucursal, idempotencia | locks FEFO; saldo suficiente; efecto único |
| Expiración | FK lote/run, UNIQUE lote/ventana | expirar solo remanente una vez |
| Devolución | FK venta/renglón/devolución | reversión proporcional y saldo negativo |
| Reversión canje | FK al débito y consumo original, mismo lote | restaurar solo porción vigente; vencida no disponible; límite acumulado e idempotencia |

## 6. Hallazgos

- **CL-01:** las entidades tienen definición conceptual pero no una lista de columnas/tuplas FK completa; se establecen las claves candidatas y referencias tipadas en esta revisión.
- **CL-02:** referencias de origen descritas genéricamente como venta/devolución/canje/lote deben ser FK tipadas, no un par polimórfico.
- **CL-03:** el teléfono normalizado único debe residir en un campo identificable de membresía o en una proyección controlada; no se puede aplicar UNIQUE parcial a un valor que no existe como columna.
- **CL-04:** resuelto documentalmente: desglose obligatorio de créditos entre deuda y nuevos lotes, y de reversiones de ventas entre recuperación del lote original y deuda creada. La ecuación de conciliación queda definida en el diccionario.
- **CL-07:** resuelto documentalmente: representación append-only de consumos, recuperaciones, restauraciones de canje y porciones vencidas no restaurables mediante `record_kind` en `loyalty_lot_consumptions`; la porción no restaurable no tiene asiento positivo de ledger.
- **CL-05:** contrato y representación física de reversión de canje cerrados en `CONTRATO_FISICO_REVERSO_CANJES_CLUB.md`, diccionario y matriz relacional: asiento positivo solo por restauración vigente y detalle sin ledger para puntos vencidos. Pendientes: implementación de constraints agregadas, RLS SQL y pruebas PostgreSQL.
- **CL-06:** consumos, expiraciones y reversiones necesitan claves únicas por fuente y por lote para evitar dobles efectos concurrentes.

## 7. Casos de aceptación

1. Un cliente solo tiene una membresía por comercio.
2. Teléfono normalizado duplicado entre socios activos del mismo comercio: rechazo.
3. Un socio de otro comercio no puede ser referenciado por ledger/lote/canje.
4. Ledger con cliente distinto de su membresía: rechazo.
5. Una venta de otro comercio/socio no puede generar puntos.
6. Un evento de venta confirmado genera una sola acreditación aunque el worker se reintente.
7. Acreditación compensa saldo negativo antes de crear lote.
8. Un lote conserva vencimiento original aunque cambie regla del programa.
9. Canje consume lotes FEFO y no excede disponibilidad.
10. Dos canjes concurrentes no consumen los mismos puntos.
11. Expiración concurrente con canje no genera saldo negativo por doble consumo.
12. Cada lote se expira una sola vez.
13. Devolución parcial revierte puntos solo de la cantidad devuelta.
14. Puntos consumidos antes de devolución generan saldo negativo, sin bloquear devolución comercial.
15. Crédito monetario de devolución no se mezcla con ledger Club.
16. Reintentar canje o devolución no duplica ledger ni consumos.
17. Usuario sin permiso no puede acreditar manualmente ni consultar el historial de otra sucursal.
18. Ledger, lotes, consumos y eventos no se actualizan/eliminan por runtime.
19. Una acreditación que cubre deuda por completo no crea lote.
20. Una acreditación que excede deuda crea lote solo por el excedente y conserva el desglose en ledger.
21. Dos acreditaciones concurrentes no aplican la misma deuda ni duplican lotes.
22. Una devolución recupera disponibilidad del lote original y crea deuda por la parte no disponible.
23. Revertir una acreditación cuya porción original canceló deuda crea deuda por esa porción; no recupera lotes posteriores.
24. Recuperación de lotes más deuda creada coincide exactamente con el débito de reversión de venta.
25. Reversión de canje vigente restaura el mismo lote; porción vencida queda en evento/detalle sin asiento positivo.
26. Restauración más porción no restaurable nunca supera el consumo original.
27. Expiración efectiva impide canje aunque el worker esté demorado; contabilizarla luego no duplica el efecto.
28. La conciliación descuenta expiraciones efectivas pendientes de contabilización una sola vez.

## 8. Pendientes antes del DDL

1. Cerrar fórmula comercial de acumulación: base elegible, pagos parciales, exclusiones y redondeo.
2. Completar columnas/tipos/nulabilidad y todas las tuplas FK de las 11 entidades, incluidas relaciones compuestas de consumos.
3. Definir política de canje/consulta al suspender membresía con puntos disponibles.
4. Cerrar estados definitivos de entrega y su integración con inventario/recompensas.
5. Completar predicados RLS, grants e índices.
6. Implementar y probar constraints agregadas/diferibles o procedimientos transaccionales equivalentes para deuda, disponibilidad por lote, límites de reversión e idempotencia.
7. Ejecutar pruebas PostgreSQL de concurrencia, idempotencia, expiración y rollback.

Las reglas de desglose de saldo negativo y restauración/no restauración de canjes quedan cerradas documentalmente; no deben reabrirse como decisiones funcionales.

## 9. Conclusión

El Club tiene definido documentalmente el desglose del ledger: los créditos ordinarios se separan entre deuda compensada y puntos asignados a nuevos lotes; las reversiones de ventas se separan entre puntos recuperados del lote original y deuda creada; las reversiones de canje restauran solo puntos de lotes originales vigentes y registran aparte las porciones vencidas no restaurables. La disponibilidad se deriva de lotes y movimientos tipados; la deuda se deriva de los componentes del ledger. No se agregan entidades.

Antes del DDL permanecen el cierre de todas las columnas/FK de las 11 entidades, estados definitivos de entrega, RLS SQL, constraints agregadas ejecutables y pruebas PostgreSQL.

Esta revisión es documental. No se creó DDL, migración, tabla PostgreSQL, API ni código de aplicación. No se modificó Natural Claus.
