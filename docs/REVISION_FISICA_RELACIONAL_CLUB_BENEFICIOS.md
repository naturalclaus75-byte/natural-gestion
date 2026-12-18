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

Una acreditación positiva crea asiento de ledger y lote en la misma transacción. La suma del lote disponible coincide con los puntos acreditados que no se aplican a deuda previa.

### 4.2 Acreditación con saldo negativo

La regla funcional exige compensar primero saldo negativo. La operación debe calcular bajo lock:
- deuda de puntos pendiente;
- puntos nuevos elegibles;
- porción que compensa saldo negativo;
- excedente que queda disponible.

La transacción registra asientos separados o un desglose explícito que permita demostrar ambos efectos. Solo el excedente crea un lote nuevo con vencimiento desde la nueva acreditación. No se crea lote por la porción que cancela deuda de puntos.

### 4.3 Devolución/anulación de venta

- La reversión de puntos referencia venta y renglón original, devolución y renglón de devolución.
- Se recuperan primero puntos disponibles de los lotes originales.
- Si los puntos fueron consumidos, la porción no recuperable genera saldo negativo; la devolución comercial no se bloquea.
- El crédito monetario de devolución permanece en customer_credit_ledger y no se mezcla con puntos.
- Una devolución parcial solo revierte puntos de la cantidad/renglón devuelto.
- La misma devolución/renglón no puede revertir dos veces el mismo crédito de puntos.

### 4.4 Reversión de canje: contrato cerrado documentalmente

La política queda definida en [CONTRATO_FISICO_REVERSO_CANJES_CLUB.md](CONTRATO_FISICO_REVERSO_CANJES_CLUB.md):
- La porción elegible se restaura exclusivamente al lote consumido originalmente, si ese lote sigue vigente al confirmar la reversión, conservando su vencimiento.
- La porción cuyo lote venció no se restaura como saldo disponible; no se reactiva, no se extiende y no se sustituye con puntos de acreditaciones posteriores.
- La cantidad restaurada/no restaurable se limita al consumo original menos reversiones previas. Los consumos originales permanecen inmutables; la compensación se registra con filas/eventos append-only vinculados al consumo original.
- Solo se revierte la parte del beneficio no entregada/cancelable o físicamente recuperada y aceptada. Beneficios digitales emitidos, activados o consumidos son irreversibles por el flujo ordinario.
- La operación es online, autorizada, idempotente y atómica con el efecto de inventario cuando corresponda. No genera caja, efectivo ni crédito monetario.
- Se reutilizan `loyalty_redemptions`, `loyalty_redemption_events`, `loyalty_point_ledger` y `loyalty_lot_consumptions`; no se agrega entidad.

La política funcional queda cerrada; la definición de columnas exactas, tipos/CHECK, constraints agregadas, estados definitivos y predicados RLS permanece pendiente antes del DDL.

## 5. Constraints e invariantes

| Entidad/proceso | Declarativa | Transaccional |
|---|---|---|
| Programa | UNIQUE por comercio, FK tenant | versión/vigencia no solapada |
| Membresía | UNIQUE comercio/cliente; UNIQUE parcial teléfono activo | sincronizar teléfono cliente y membresía |
| Ledger | FK tipadas, CHECK signo/tipo, idempotencia | saldo no negativo salvo reversión autorizada |
| Lote | FK a crédito, UNIQUE asiento fuente | disponible derivado y vencimiento inmutable |
| Consumo | FK lote/ledger, UNIQUE débito-lote | suma = débito; no consumir más que saldo |
| Canje | FK socio/recompensa/sucursal, idempotencia | locks FEFO; saldo suficiente; efecto único |
| Expiración | FK lote/run, UNIQUE lote/ventana | expirar solo remanente una vez |
| Devolución | FK venta/renglón/devolución | reversión proporcional y saldo negativo |
| Reversión canje | FK al débito y consumo original, mismo lote | restaurar solo porción vigente; vencida no disponible; límite acumulado e idempotencia |

## 6. Hallazgos

- **CL-01:** las entidades tienen definición conceptual pero no una lista de columnas/tuplas FK completa; se establecen las claves candidatas y referencias tipadas en esta revisión.
- **CL-02:** referencias de origen descritas genéricamente como venta/devolución/canje/lote deben ser FK tipadas, no un par polimórfico.
- **CL-03:** el teléfono normalizado único debe residir en un campo identificable de membresía o en una proyección controlada; no se puede aplicar UNIQUE parcial a un valor que no existe como columna.
- **CL-04:** el ledger y los lotes deben permitir conciliar la porción de acreditación que compensa saldo negativo versus la porción que crea lote disponible.
- **CL-05:** contrato funcional de reversión de canje cerrado en `CONTRATO_FISICO_REVERSO_CANJES_CLUB.md`; quedan pendientes columnas exactas, CHECK/FK, constraints agregadas, RLS SQL y pruebas.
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

## 8. Pendientes antes del DDL

1. Cerrar fórmula de acumulación: base elegible, pagos parciales, exclusiones y redondeo.
2. Definir restauración de puntos y lotes al revertir un canje, incluida expiración durante el período.
3. Definir campos exactos de cada una de las 11 entidades, tipos, nulabilidad, PK/FK y claves compuestas.
4. Cerrar la estructura para compensación de saldo negativo y lotes.
5. Definir la política de canje/consulta al suspender membresía con puntos disponibles.
6. Cerrar recompensas y entrega física/inventario asociada, si aplica.
7. Completar RLS, permisos, índices y pruebas PostgreSQL.

## 9. Conclusión

El Club puede integrarse con seguridad mediante FK compuestas por comercio, membresía, cliente, sucursal y fuentes tipadas. El ledger es autoritativo; lotes y consumos explican disponibilidad y FEFO. La política funcional de reversión de canjes está cerrada documentalmente; siguen pendientes el desglose físico exacto de acreditaciones que compensan saldo negativo, las columnas/constraints definitivas, RLS SQL y pruebas antes del DDL.

Esta revisión es documental. No se creó DDL, migración, tabla PostgreSQL, API ni código de aplicación. No se modificó Natural Claus.
