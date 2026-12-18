# Revisión física relacional — cajas, fondos y liquidaciones

**Fecha:** 18 de diciembre de 2026.  
**Estado:** revisión documental de cierre relacional del tercer dominio; no es DDL ni prueba PostgreSQL.  
**Fuentes:** diccionario físico de cajas/fondos, ventas/cobros, compras/proveedores, matriz maestra, inventario RLS y matriz relacional.

## 1. Dictamen

El dominio separa correctamente efectivo físico, cuentas de fondos, sesiones, arqueos, transferencias y liquidaciones. La revisión identifica referencias circulares y fuentes de movimientos que no distinguen etapas de una transferencia.

Se establece una única dirección de referencia: los ledgers de caja/fondos apuntan al documento o componente que origina el efecto. Los documentos/componentes no almacenan una FK inversa al movimiento publicado. Además, los movimientos deben identificar una única fuente tipada, compatible con su tipo/dirección.

**Resultado:** contrato relacional definido documentalmente con pendientes concretos para etapas de transferencias y estados de conciliación. No autoriza DDL definitivo.

## 2. Claves candidatas requeridas

| Tabla | Clave candidata |
|---|---|
| `branches` | `(business_id,id)` |
| `cash_registers` | `(business_id,branch_id,id)` |
| `cash_sessions` | `(business_id,branch_id,cash_register_id,id)` |
| `cash_counts` | `(business_id,branch_id,cash_session_id,id)` |
| `cash_count_adjustments` | `(business_id,branch_id,id)` |
| `payment_methods` | `(business_id,id)` |
| `branch_payment_methods` | `(business_id,branch_id,payment_method_id)` |
| `fund_accounts` | clave tipada por alcance; separar UNIQUE comercio+id y comercio+sucursal+id o usar trigger para NULL-safe |
| `fund_movements` | `(business_id,fund_account_id,id)` |
| `internal_cash_transfers` | `(business_id,id)` |
| `internal_cash_transfer_events` | `(business_id,internal_cash_transfer_id,id)` |
| `fund_transfers` | `(business_id,id)` |
| `cash_fund_transfers` | `(business_id,branch_id,id)` |
| `settlements` | `(business_id,fund_account_id,id)` |
| `settlement_adjustments` | `(business_id,settlement_id,id)` |
| `payment_components`, `supplier_payment_components`, `expense_payment_components` | `(business_id,branch_id,id)` |

Los componentes financieros tienen claves candidatas propias en sus diccionarios de origen. Las FK desde los ledgers deben incluir tenant y sucursal cuando el movimiento tenga origen sucursal.

## 3. Relaciones por dominio

### 3.1 Cajas y sesiones

- `cash_registers(business_id,branch_id)` → `branches(business_id,id)`.
- `cash_sessions(business_id,branch_id,cash_register_id)` → caja exacta.
- `cash_session_events` y `cash_session_closures` apuntan a sesión del mismo comercio/sucursal.
- `cash_counts` debe validar que caja y sesión pertenecen a la misma sucursal/comercio.
- `cash_count_items` pertenece al arqueo; si informa medio de pago, debe estar habilitado para la sucursal y ser compatible con la moneda.
- Índice único parcial por caja para una sola sesión no finalizada; incluye cierre pendiente y estado de conciliación que bloquee reapertura.
- Apertura exige validación online. Cierre offline conserva secuencia/corte y bloquea nueva apertura hasta procesamiento server-side.

### 3.2 Movimientos de efectivo

`cash_movements` conserva `business_id,branch_id,cash_register_id,cash_session_id`. FK compuesta a sesión asegura que caja, sucursal y comercio coinciden. La sesión debe estar operativa al contabilizar; la FK no valida estado temporal.

La fuente debe ser tipada y mutuamente exclusiva:
- `payment_component_id` para cobro cliente.
- `supplier_payment_component_id` para pago proveedor.
- `expense_payment_component_id` para pago de gasto.
- `internal_cash_transfer_event_id` para despacho/recepción física entre cajas.
- `cash_fund_transfer_id` para la etapa de efectivo de depósito/retiro entre caja y cuenta.
- `cash_count_adjustment_id` para ajuste aprobado.
- `reversal_of_cash_movement_id` para reversión.

CHECK por `movement_type` define la fuente requerida. Ingresos/retiros manuales y fondo de apertura no llevan fuente documental comercial, pero exigen tipo, motivo, actor, sesión y autorización. No aceptar dos fuentes para un mismo movimiento.

Índices únicos parciales por fuente impiden duplicar cada efecto. En transferencias con varias etapas, la unicidad se define por evento/etapa, no solo por la cabecera.

### 3.3 Arqueos y ajustes

- `cash_counts(business_id,branch_id,cash_session_id)` → sesión de caja de la misma sucursal.
- `cash_count_items(business_id,branch_id,cash_count_id)` → arqueo.
- `cash_count_adjustments` → arqueo revisado/cerrado y actores autorizados.
- **Eliminar `posted_cash_movement_id` de `cash_count_adjustments`:** el movimiento de caja referencia al ajuste como fuente; la FK inversa duplica relación y crea ciclo. Estado `posted` se comprueba por existencia del movimiento fuente.
- UNIQUE parcial en `cash_movements(cash_count_adjustment_id)` asegura un único movimiento publicado por ajuste.
- Suma de detalles = total declarado; diferencia = contado - teórico. El arqueo no cambia el ledger. El ajuste aprobado genera un movimiento compensatorio único.
- Importe acumulado regularizado no supera la diferencia autorizada; requiere bloqueo del arqueo/ajuste.

### 3.4 Fondos y cuentas

- `fund_accounts` tiene alcance `business` o `branch`. CHECK: cuenta business exige branch_id NULL; cuenta branch exige branch_id NOT NULL y sucursal del mismo comercio.
- `fund_movements` referencia cuenta del mismo comercio. Si deriva de un componente de sucursal, conserva branch_id no NULL aunque la cuenta sea global; si deriva de operación global puede ser NULL según el tipo.
- `fund_transfers` referencia cuentas distintas del mismo comercio y moneda. Si una cuenta es branch-scoped, la sucursal origen/destino debe coincidir con la cuenta correspondiente.
- Transferencia propia genera débito y crédito vinculados, no ingreso/gasto. La pareja debe ser atómica o recuperable por outbox, con idempotencia por etapa/dirección.
- `fund_movements` tiene una sola fuente tipada por movimiento: componente de cobro/pago/gasto, liquidación, ajuste de liquidación, transferencia entre cuentas, transferencia caja-fondo o reversión.
- Índices únicos parciales por fuente y, para transferencias con dos lados, por fuente+dirección. No usar UNIQUE simple por transfer_id si debe haber débito y crédito.

### 3.5 Transferencias físicas entre cajas

- `internal_cash_transfers` contiene cajas y sesiones de origen/destino del mismo comercio; ambas cajas deben ser distintas y cada sesión pertenecer a su caja/sucursal.
- Los movimientos de caja deben apuntar a `internal_cash_transfer_events`, no solo a la cabecera: una transferencia puede tener despacho y múltiples recepciones parciales.
- UNIQUE por evento de transferencia en `cash_movements`; dirección/tipo debe coincidir con el evento.
- Despacho genera salida y tránsito; cada recepción genera entrada por cantidad efectivamente recibida. La suma recibida no supera lo despachado; diferencia queda en tránsito hasta resolución.
- El evento es append-only; una corrección genera evento compensatorio.

### 3.6 Transferencias entre caja y cuenta de fondos

La estructura actual tiene un único `destination_fund_account_id` y campos llamados `source_cash_register_id/source_cash_session_id`, aunque la dirección puede ser `fund_to_cash`. Los nombres no describen ambos sentidos.

**Corrección de nombres propuesta:** `fund_account_id`, `cash_register_id`, `cash_session_id` neutrales. La dirección determina cuál es origen y cuál destino:
- `cash_to_fund`: caja/sesión es origen y cuenta de fondos es destino.
- `fund_to_cash`: cuenta de fondos es origen y caja/sesión es destino.

CHECK exige que los tres IDs sean NOT NULL y correspondan a la sucursal/comercio. La cuenta debe ser compatible con moneda y alcance. El ledger de efectivo y el de fondos apuntan a la cabecera de transferencia, distinguiendo etapa/tipo para que un mismo proceso tenga como máximo un débito y un crédito según corresponda. Si se necesitan varias recepciones parciales, hace falta una entidad de eventos/recepciones; no modelarlas con múltiples movimientos indistinguibles sobre la cabecera.

### 3.7 Liquidaciones

- `settlement_items` debe tener exactamente una fuente: `payment_component_id` o `supplier_payment_component_id`. CHECK XOR y FK compuestas por comercio/sucursal/titular.
- UNIQUE por componente para impedir que se incluya en dos liquidaciones incompatibles.
- `settlement_adjustments` referencia `settlements`; **eliminar `fund_movement_id` inverso**. `fund_movements` apunta a `settlement_adjustment_id` como fuente.
- Una liquidación puede originar un movimiento de acreditación de fondos; la conciliación no reescribe cobros/pagos originales.
- Suma bruta de ítems, comisiones, retenciones, ajustes y neto deben conciliarse con precisión monetaria; diferencias se conservan explícitamente.

### 3.8 Gastos y componentes

- `expense_payment_components` se vincula a `expense_payments`, medio habilitado y cuenta/sesión de destino.
- Los ledgers apuntan al componente; el componente no conserva FK inversa `cash_movement_id/fund_movement_id`.
- UNIQUE por comercio/pago/secuencia y unicidad parcial por fuente en cada ledger.
- Componentes suman exactamente el total del pago. La asignación del gasto a sucursales/costo de adquisición no crea un segundo movimiento de caja.

## 4. Fuentes y reglas de exclusividad

Para cada `cash_movements` y `fund_movements`:
1. exactamente una fuente tipada para movimientos automáticos;
2. fuente compatible con `movement_type` y `direction`;
3. misma empresa, sucursal y moneda funcional;
4. fuente única por ledger y etapa;
5. idempotency key única por comercio/operación;
6. una fuente no puede crear simultáneamente efectivo y fondos salvo que el proceso sea explícitamente una transferencia caja-fondo con dos movimientos complementarios;
7. reversión apunta a movimiento original del mismo comercio/cuenta/sucursal, no a sí misma ni a otra reversión.

Los movimientos manuales no tienen documento fuente, pero requieren permiso, motivo, actor y evidencia cuando aplique.

## 5. Restricciones agregadas y concurrencia

| Proceso | Declarativo | Transaccional |
|---|---|---|
| Apertura | UNIQUE parcial sesión no finalizada por caja | lock de caja y chequeo de estado |
| Caja/sesión | FK compuesta caja-sucursal-sesión | sesión abierta y no cerrada al movimiento |
| Arqueo | FK arqueo/detalle; importes no negativos | suma de detalles y corte consistente |
| Ajuste arqueo | FK al arqueo; UNIQUE movimiento por ajuste | diferencia no regularizada y aprobación |
| Transferencia caja | FK a evento de transferencia | despacho/recepción acumulados y tránsito |
| Fondo | FK cuenta y moneda | cuenta activa, alcance y saldo |
| Transferencia fondos | cuentas distintas; moneda común | débito/crédito atómicos y por dirección |
| Caja-fondo | CHECK por dirección y FK a cuenta/sesión | secuencia despacho/acreditación/recepción |
| Liquidación | XOR de componente; UNIQUE componente | bruto/neto/ajustes y acreditación conciliados |
| Gasto | FK componente y pago | componentes suman pago; sin doble egreso |

## 6. Hallazgos

- **CF-01:** FK inversas redundantes en componentes de cobro/pago/gasto y movimientos. Se elimina la dirección componente→movimiento.
- **CF-02:** `cash_count_adjustments.posted_cash_movement_id` duplica `cash_movements.cash_count_adjustment_id`; se elimina el campo inverso.
- **CF-03:** `settlement_adjustments.fund_movement_id` duplica `fund_movements.settlement_adjustment_id`; se elimina el campo inverso.
- **CF-04:** movimiento de transferencia de caja debe referenciar evento, no cabecera, por recepciones parciales.
- **CF-05:** `cash_fund_transfers` usa nombres de columnas que no describen dirección `fund_to_cash`; renombrar a identificadores neutrales y CHECK por dirección.
- **CF-06:** `cash_movements` no listaba `cash_fund_transfer_id` como fuente aunque el flujo de depósito/retiro genera efecto de efectivo.
- **CF-07:** `fund_accounts.account_scope/branch_id` necesita CHECK conjunto y FK tenant-safe; NULL no valida alcance por sí solo.
- **CF-08:** `settlement_items` requiere CHECK XOR y FK tipadas para cobro cliente o pago proveedor.

## 7. Casos de aceptación

1. Dos aperturas simultáneas para una caja: solo una confirma.
2. Movimiento con caja/sesión de sucursales distintas: rechazo.
3. Movimiento automático sin fuente o con dos fuentes: rechazo.
4. Un componente genera dos movimientos en el mismo ledger: rechazo.
5. Un componente genera efectivo y fondos simultáneamente: rechazo salvo transferencia caja-fondo autorizada.
6. Ajuste de arqueo sin aprobación o duplicado: rechazo.
7. Transferencia de caja despachada y recepción parcial: saldo en tránsito correcto, sin duplicar.
8. Dos recepciones concurrentes no superan lo despachado.
9. Transferencia de fondos con misma cuenta origen/destino: rechazo.
10. Transferencia de cuenta business a branch valida alcance y sucursal.
11. Depósito caja-fondo no acredita fondos antes de confirmación; retiro no aumenta caja antes de recepción.
12. Liquidación no incluye dos veces un componente ni modifica el pago original.
13. Comisión/retención/diferencia tiene movimiento separado y trazable.
14. RLS bloquea caja/cuenta de otra sucursal sin permiso consolidado.
15. Reversión crea asiento compensatorio y no modifica movimiento original.

## 8. Pendientes antes del DDL

1. Aprobar renombres neutrales en `cash_fund_transfers`.
2. Confirmar si caja-fondo permite recepciones parciales; si sí, definir eventos/entidad hija e incorporarla a matriz/RLS.
3. Cerrar tipos de fuente, XOR y claves únicas por etapa para los dos ledgers.
4. Completar reglas de alcance de cuentas business/branch y transferencias entre alcances.
5. Definir políticas de aprobación/segregación de funciones y umbrales.
6. Completar pruebas PostgreSQL de concurrencia, idempotencia, deadlocks y conciliación.

## 9. Conclusión

El contrato de cajas/fondos queda organizado alrededor de ledgers con referencias unidireccionales a fuentes tipadas, separación entre efectivo y fondos, y control de etapas de transferencias. Las decisiones sobre transferencias caja-fondo parciales y los renombres de columnas deben aprobarse antes del DDL.

Esta revisión es documental. No se creó DDL, migración, tabla PostgreSQL, API ni código de aplicación. No se modificó Natural Claus.
