# Diccionario físico — gastos, pagos y asignaciones

**Fecha:** 20/12/2026  
**Estado:** ficha física preliminar de alcance controlado; no es DDL aprobado ni esquema PostgreSQL verificado.  
**Objetivo:** consolidar exclusivamente los campos y reglas respaldados por documentación existente, dejando explícitas las brechas. No completar columnas por analogía con compras, pagos de proveedores ni caja/fondos.

## 1. Entidades y límites

| Entidad | Ámbito documentado | Responsabilidad | Cobertura física actual |
|---|---|---|---|
| expenses | T/B | Documento de gasto del comercio o imputado a sucursal, con fuente única | Incompleta: no hay columnas de cabecera verificadas |
| expense_payments | B/H | Hechos de pagos parciales de un gasto | Incompleta: no hay columnas de cabecera verificadas |
| expense_payment_components | B/H | Componentes de un pago por medio de pago | Parcial: campos enumerados en §2 |
| expense_allocations | H/T | Distribución de un gasto entre sucursales o destinos de costo sin duplicar egreso | Incompleta: no hay columnas verificadas |

Los ámbitos son los perfiles funcionales registrados en la matriz maestra; no constituyen por sí solos políticas RLS implementadas.

## 2. expense_payment_components — campos expresamente documentados

La documentación de cajas/fondos enumera los siguientes campos:

| Campo | Evidencia / semántica | Estado |
|---|---|---|
| id | Identificador de componente | Nombre confirmado; tipo SQL no revalidado aquí |
| business_id | Ámbito de comercio | Nombre confirmado; tipo SQL no revalidado aquí |
| branch_id | Sucursal asociada al pago | Nombre confirmado; nulabilidad y tipo SQL por cotejar |
| expense_payment_id | Pago padre | Nombre confirmado; FK compuesta exacta por cerrar |
| payment_method_id | Medio de pago | Nombre confirmado; FK exacta por cerrar |
| method_name_snapshot | Nombre histórico del medio | Nombre confirmado; tipo/longitud por cerrar |
| method_type_snapshot | Clasificación histórica del medio | Nombre confirmado; catálogo/tipo por cerrar |
| amount | Importe del componente | Nombre confirmado; precisión/escala por cerrar |
| currency_code | Moneda del componente | Nombre confirmado; debe ser compatible con el pago y la moneda funcional v1 |
| external_reference | Referencia externa opcional | Nullable expresamente indicado; tipo/longitud por cerrar |
| component_sequence | Orden del componente dentro del pago | Nombre canónico adoptado en esta ficha; tipo y rango por cerrar |
| fund_account_id | Cuenta de fondos cuando corresponda | Nullable expresamente indicado; FK/condición por cerrar |
| created_at | Fecha de creación | Nombre confirmado; tipo/default por cotejar |
| created_by_membership_id | Membresía creadora | Nombre confirmado; FK y nulabilidad por cotejar |

No se declara un campo inverso cash_movement_id ni fund_movement_id en el componente. Los ledgers de caja/fondos apuntan al componente fuente.

### 2.1 Clave e invariantes documentales

- UNIQUE candidato: (business_id, expense_payment_id, component_sequence).
- La suma de los componentes de un pago debe ser exactamente igual al importe del pago.
- Los componentes confirmados son inmutables; una corrección se registra mediante reversión/compensación coordinada.
- Un componente efectivo produce salida en cash_movements; uno bancario/electrónico produce fund_movements o partida pendiente según la naturaleza/confirmación del medio.
- El mismo componente no puede originar dos efectos financieros ni contabilizarse simultáneamente en cash_movements y fund_movements, salvo una transferencia caja-fondo explícita que constituye otro proceso.
- El componente no guarda FK inversa al movimiento; la referencia fuente es unidireccional desde el ledger.

La suma exacta es una invariante agregada. No queda garantizada por un CHECK ordinario de fila: requiere validación transaccional y protección ante concurrencia (bloqueo/constraint trigger diferible o mecanismo equivalente).

## 3. Resolución de la discrepancia de secuencia

Se adopta component_sequence como nombre canónico. La lista de campos de expense_payment_components y la restricción UNIQUE del apartado de gastos usan ese nombre. La única mención a component_number aparece en la lista general de índices del diccionario de cajas/fondos y en la descripción resumida de la matriz maestra. Se considera una referencia inconsistente que debe corregirse, no una segunda columna. No se crea alias ni campo duplicado.

## 4. Contratos funcionales confirmados, sin completar columnas inferidas

### expenses

- Conserva el documento de gasto.
- Tiene una fuente financiera única.
- Puede corresponder al comercio o imputarse a una sucursal.
- El gasto confirmado menos pagos/compensaciones válidas determina el saldo pendiente, que es derivado.
- La asignación del gasto no crea un segundo pago ni otro movimiento de caja/fondos.

No están verificados: columnas de importe bruto/neto, moneda de cabecera, impuestos, descuentos, fechas, vencimiento, estado, proveedor, número documental, categoría/clasificación, fuente, evidencia, anulaciones/reversiones ni tipos/defaults.

### expense_payments

- Conserva cada pago de un gasto.
- Se admiten pagos parciales.
- Un pago puede tener varios componentes de medios de pago.
- La suma de componentes debe igualar el importe total del pago.

No están verificados: columnas de importe/moneda de cabecera, estado, fecha efectiva, fecha de registro, actor, idempotencia, referencia externa, reversión, FK completas ni tipos/defaults.

### expense_allocations

- Distribuye el gasto entre sucursales o destinos de costo.
- No genera un segundo egreso ni duplica el documento fuente.
- La asignación a costo de adquisición se relaciona con acquisition_cost_allocations, cuyo contrato está documentado separadamente.

No están verificados: columnas de destino, base/método de prorrateo, importe/cantidad asignada, moneda, snapshots, reversión, acumulados, FK y tipos/defaults. No asumir que expense_allocations y acquisition_cost_allocations son la misma entidad.

## 5. Moneda y precisión

- El componente tiene amount y currency_code documentados.
- No se ha demostrado la moneda de cabecera de expenses ni de expense_payments.
- En v1 las operaciones tenant usan una única moneda funcional por comercio; no se permiten conversiones implícitas.
- Debe definirse si el pago hereda moneda de gasto y si el componente la hereda del pago, y formalizarse con FK/validación transaccional.
- No se asigna NUMERIC(p,s) por analogía con supplier_payments, purchases o cash_movements.
- El redondeo comercial ARS a múltiplos de $0,50 no define la precisión interna de importes ni costos de gastos.

## 6. Relaciones, constraints y seguridad pendientes

1. PK y tipos exactos de las cuatro entidades.
2. FK tenant-safe de expenses a comercio, sucursal, fuente y clasificación; definición de la fuente única y sus exclusiones.
3. FK de expense_payments a expenses y sucursal pagadora, con coherencia de business_id.
4. FK de componentes a pago, medio, membresía y cuenta de fondos, incluyendo nulabilidad y predicados.
5. FK y cardinalidad de expense_allocations a sucursales/destinos, sin relación polimórfica libre.
6. UNIQUE de componente con business_id, expense_payment_id y component_sequence; índices de soporte de todas las FK.
7. CHECK amount > 0, moneda válida y coherencia del tipo de medio/cuenta cuando aplique.
8. Control agregado de suma de componentes igual al pago y pagos/compensaciones no superiores al gasto confirmado.
9. Exclusión transversal de doble efecto entre cash_movements y fund_movements.
10. Reversos compensatorios, idempotencia y concurrencia de pagos/asignaciones.
11. RLS por entidad, sucursal, rol y operación; USING/WITH CHECK y grants. La matriz de perfiles no equivale a políticas SQL ejecutadas.
12. Autorización explícita para cancelar un gasto confirmado, revertir un pago confirmado y, si corresponde, revertir asignaciones. El catálogo actual no contiene esos permisos específicos; no interpretar `expenses.manage` ni `expenses.pay` como autorización implícita de reversión. Véase [brecha de autorización de gastos](BRECHA_AUTORIZACION_CANCELACION_REVERSOS_GASTOS_2026-12-20.md).

## 7. Pruebas requeridas

- Pago parcial y saldo derivado.
- Componentes de varios medios que suman exactamente el pago.
- Rechazo de suma menor/mayor, incluyendo escrituras concurrentes.
- Rechazo de componente con moneda incompatible con pago/gasto.
- Rechazo de duplicación del mismo componente en caja y fondos.
- Reversión total/parcial sin alterar el hecho original ni exceder importes.
- Idempotencia de publicación y reversión.
- Asignación a varias sucursales sin duplicar gasto ni egreso.
- Aislamiento tenant/sucursal y permisos por rol/operación.
- Rollback integral ante fallo de cualquier efecto financiero.

Estas pruebas están especificadas, no ejecutadas.

## 8. Condiciones para declarar el diccionario completo

Este documento no completa artificialmente las columnas ausentes. Para elevarlo a diccionario físico completo se requiere una fuente autoritativa de diseño para expenses, expense_payments y expense_allocations, y un cotejo del tipo SQL/nulabilidad/default de cada campo de expense_payment_components. Luego deben conciliarse las cuatro entidades con matrices maestra, relacional, índices, RLS y manifiesto de columnas.

**Dictamen:** expense_payment_components tiene un contrato de campos parcial y se resuelve documentalmente su ordinal como component_sequence. Las cabeceras de gastos, pagos y asignaciones continúan físicamente incompletas. No hay aprobación de DDL, no se ejecutó SQL/PostgreSQL y M06 permanece bloqueado.


## 9. Brecha de autorización de cancelaciones y reversos

El catálogo contempla `expenses.read`, `expenses.manage`, `expenses.pay` y `expenses.allocate`, pero no un permiso específico para cancelar gastos confirmados ni revertir pagos confirmados. La clasificación especial de `expenses.pay` no implica autorización de reversión. Cancelación de documento, reversión de pago y reversión de asignación son operaciones distintas y no deben quedar cubiertas por un permiso genérico sin alcance definido. La decisión de nombres, delegabilidad, ámbito y aprobación segregada queda pendiente; no se altera el catálogo hasta resolverla. Véase [análisis de brecha](BRECHA_AUTORIZACION_CANCELACION_REVERSOS_GASTOS_2026-12-20.md).
