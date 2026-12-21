# Auditoría de cierre relacional del dominio de gastos

**Fecha:** 21 de diciembre de 2026.  
**Estado:** auditoría documental; relaciones conceptuales cotejadas, contratos físicos aún incompletos.  
**Alcance:** `expenses`, `expense_payments`, `expense_payment_components`, `expense_allocations` y su integración con caja/fondos y capitalización de costos.  
**No es:** DDL aprobado, migración, implementación ni prueba PostgreSQL.

## 1. Dictamen ejecutivo

La matriz relacional enumera las relaciones de gastos, pero no especifica las tuplas completas hija → padre, las claves candidatas exactas, los índices de soporte ni los predicados de integridad de todas las relaciones. El diccionario físico de gastos confirma que las cabeceras de `expenses`, `expense_payments` y `expense_allocations` siguen incompletas. `expense_payment_components` tiene campos parciales, y `acquisition_cost_allocations` sí dispone de un contrato físico más desarrollado en el diccionario de compras.

Por lo tanto, el dominio no está listo para generar DDL. Se puede fijar la dirección de las relaciones y las invariantes; no se pueden declarar como existentes las FK o claves candidatas aún no respaldadas por columnas verificadas.

## 2. Contratos confirmados

### 2.1 `expense_payment_components`

El diccionario de cajas/fondos y el diccionario físico de gastos coinciden en estos campos documentados:

- `id`, `business_id`, `branch_id`, `expense_payment_id`, `payment_method_id`;
- snapshots `method_name_snapshot`, `method_type_snapshot`;
- `amount`, `currency_code`, `external_reference` nullable;
- `component_sequence`;
- `fund_account_id` nullable;
- `created_at`, `created_by_membership_id`.

Reglas ya documentadas:
- UNIQUE candidato `(business_id, expense_payment_id, component_sequence)`;
- los componentes suman exactamente el importe del pago;
- el componente confirmado es inmutable;
- caja/fondos referencia al componente como fuente, nunca al revés;
- un componente no puede originar dos movimientos financieros;
- efectivo genera `cash_movements`; medio bancario/electrónico genera `fund_movements`.

**Pendiente:** tipos SQL, nulabilidad/defaults verificados contra una fuente autoritativa; clave candidata exacta de `expense_payments`; FK compuesta al pago; FK a medio habilitado; FK a cuenta de fondos; FK de membresía creadora; FK de ledgers al componente; índices hijos y predicados de exclusión/XOR.

### 2.2 `expenses`

Confirmado: documento fuente único, ámbito T/B, y saldo derivado de gasto confirmado menos pagos/compensaciones válidas.

No están confirmados: columnas completas, clave candidata tenant-safe, sucursal opcional y discriminador T/B físico, fuente tipada, clasificación, proveedor, importes, moneda, impuestos, estado, fecha, vencimiento, número documental ni claves de reversión.

### 2.3 `expense_payments`

Confirmado: hechos de pagos parciales asociados a un gasto y sucursal pagadora; componentes multimedio desglosan el pago.

No están confirmados: columnas completas, clave candidata, importe, moneda, estado, fecha, idempotencia, referencia a caja/sesión o cuenta, datos de reversión ni tuplas exactas para FK a gasto y sucursal pagadora.

### 2.4 `expense_allocations`

Confirmado: distribución de gasto entre sucursales o destinos de costo, sin crear otro pago ni duplicar egreso.

No están confirmados: tipo de destino, claves de sucursal, base/método de prorrateo, importe/cantidad, moneda, snapshots, acumulados, reversión, idempotencia, claves candidatas ni FK.

No confundir esta entidad con `acquisition_cost_allocations`: la segunda tiene un contrato separado y más detallado.

## 3. Integración con caja y fondos

La dirección documental correcta es:

- `cash_movements` → `expense_payment_components` para salida de efectivo;
- `fund_movements` → `expense_payment_components` para salida de fondos bancarios/electrónicos;
- el componente no contiene `cash_movement_id` ni `fund_movement_id`.

La relación concreta debe garantizar tenant y sucursal coherentes, fuente tipada, exclusión entre ledger de efectivo y ledger de fondos para el mismo efecto, y unicidad de la fuente cuando la modalidad no admite más de un movimiento. La especificación de componentes confirma el identificador conceptual `expense_payment_component_id` en la referencia de caja; la tupla compuesta y el nombre exacto en ambos ledgers deben cotejarse con el contrato físico completo de `cash_movements` y `fund_movements` antes del DDL.

No se debe agregar una FK inversa en el componente ni un segundo asiento por aplicar el pago a una obligación.

## 4. Integración con costos de adquisición

`acquisition_cost_allocations` está definida separadamente con:
- `business_id`, `branch_id`;
- `purchase_receipt_id`, `purchase_receipt_item_id` opcional;
- `expense_id` opcional y `supplier_id` opcional;
- `source_amount`, `allocated_amount`, `currency_code`;
- `allocation_basis_snapshot`, `idempotency_key`;
- `reversal_of_allocation_id`, membresía creadora y fecha.

Reglas documentadas:
- FK compuestas a recepción, renglón, gasto, proveedor y membresía;
- una fuente de gasto puede repartirse entre varias recepciones/renglones; no crear UNIQUE simple sobre `expense_id`;
- la suma neta capitalizada por gasto no puede superar el importe capitalizable;
- moneda de gasto, recepción y asignación debe coincidir, sin conversión implícita;
- la asignación confirmada es append-only y se corrige mediante reversión;
- por defecto, no se capitaliza hasta que una política explícita lo autorice.

**Brecha:** aunque el diccionario de compras describe una FK compuesta a gasto, el diccionario físico de gastos no confirma todavía la clave candidata de `expenses` ni la moneda de su cabecera. La FK exacta debe quedar condicionada a la clave real que se apruebe. La igualdad de moneda, la elegibilidad del gasto, la sucursal de imputación y el límite agregado requieren servicio transaccional/trigger diferible; no los resuelve una FK simple.

## 5. Matriz de cierre por relación

| Relación | Estado | Qué falta para cerrar |
|---|---|---|
| `expense_payments` → `expenses` | Conceptual | Columnas y clave candidata de ambas cabeceras; tupla tenant-safe; índices hijos. |
| `expense_payments` → sucursal pagadora | Conceptual | Campo branch físico, FK a `branches(business_id,id)`, alcance de sucursal y regla de origen del pago. |
| `expense_payment_components` → `expense_payments` | Campos parciales | Clave candidata padre, FK compuesta tenant/sucursal y tipos SQL finales. |
| componente → medio de pago habilitado | Parcial | Clave real de `branch_payment_methods`/medio y FK que demuestre habilitación para esa sucursal. |
| componente → `fund_accounts` | Parcial | Tupla compuesta según alcance de cuenta y regla de nulabilidad condicionada al medio. |
| componente → membresía creadora | Parcial | FK tenant-safe y política de retención/auditoría de membresía. |
| `cash_movements` → componente | Dirección conocida | Nombre y tupla exacta, clave candidata del componente, índice único parcial y CHECK por tipo/dirección. |
| `fund_movements` → componente | Dirección conocida | Tupla exacta, exclusión mutua con caja y unicidad por efecto. |
| `expense_allocations` → gasto | Conceptual | Cabecera, clave candidata, importes/moneda y detalle de destinos. |
| `expense_allocations` → sucursales destino | Conceptual | Entidad/destino tipado, claves compuestas y validación de alcance por destino. |
| `acquisition_cost_allocations` → gasto | Contrato hijo desarrollado | Clave candidata real de `expenses`, moneda y coherencia de sucursal/fuente. |
| `acquisition_cost_allocations` → recepción/renglón | Contrato separado documentado | Cotejo final de índices hijos, claves exactas y pruebas agregadas. |

## 6. Restricciones e invariantes que deben implementarse cuando se cierre el esquema

1. Toda FK de dominio debe ser tenant-safe; una FK simple por UUID no demuestra pertenencia al mismo comercio.
2. Las FK compuestas deben apuntar a claves candidatas declaradas exactamente en el mismo orden de columnas.
3. Toda FK hija debe tener índice de soporte compatible; PostgreSQL no crea automáticamente índices en la tabla hija.
4. El pago debe corresponder al gasto, al comercio y a la sucursal pagadora autorizada.
5. La suma de componentes debe igualar el pago en moneda y precisión compatibles.
6. Un componente confirmado origina como máximo un efecto financiero permitido; no duplicar en caja y fondos.
7. La suma neta de pagos/compensaciones no puede superar el importe confirmado del gasto.
8. La suma neta de asignaciones no puede superar el total distribuible; validar bajo locks deterministas.
9. La suma neta de capitalización no puede superar el importe capitalizable de la fuente.
10. Monedas de gasto, pago, componente, asignación y recepción deben coincidir cuando la regla de dominio lo requiera; ninguna conversión implícita.
11. Los hechos confirmados son append-only; la corrección usa reversión/compensación tipada y autorizada.
12. Idempotencia, unicidad lógica y límites acumulados deben ser resistentes a reintentos y concurrencia.
13. RLS y permisos no sustituyen las FK; las FK tampoco conceden acceso.
14. No usar `source_type/source_id` polimórfico sin referencias tipadas y restricciones que garanticen la fuente.

## 7. Discrepancia de nomenclatura detectada

La matriz maestra de entidades describe `expense_payment_components` con “UNIQUE pago/número de componente”, mientras que los diccionarios físicos ya resolvieron `component_sequence` como nombre canónico y la restricción candidata exacta `(business_id, expense_payment_id, component_sequence)`.

Debe actualizarse la descripción resumida de la matriz maestra para eliminar la expresión ambigua “número de componente”. No se debe crear `component_number` como columna ni alias.

## 8. Pruebas transaccionales obligatorias (pendientes de ejecución)

- pago parcial y pagos sucesivos: saldo derivado correcto;
- varios medios: suma exacta y ledger correcto por tipo;
- intento de pagar desde sucursal no autorizada: rechazo;
- componente de otro tenant/pago: rechazo por FK/servicio;
- doble inserción de movimiento para el mismo componente: rechazo;
- efectivo y fondos simultáneos para el mismo efecto: rechazo;
- reintento concurrente de pago: un único pago/egreso;
- suma de pagos superior al gasto: rechazo atómico;
- distribución entre sucursales autorizadas: suma exacta, sin segundo egreso;
- destino de otro tenant o fuera de alcance: rechazo completo;
- dos distribuciones concurrentes que exceden el remanente: no sobreasignar;
- capitalización repetida de un gasto: no exceder importe capitalizable;
- moneda incompatible: rechazo;
- UPDATE/DELETE de hechos confirmados: denegado;
- reversión sin permiso específico: denegada;
- reversión duplicada o acumulada excesiva: denegada.

## 9. Acciones documentales

1. Mantener `DICCIONARIO_FISICO_GASTOS.md` como ficha preliminar, sin declarar cerradas las cabeceras.
2. Alinear la matriz maestra con `component_sequence`.
3. Incorporar una referencia a esta auditoría en la matriz relacional y en README.
4. Completar el manifiesto de columnas y el inventario de índices solo después de obtener el diseño físico autoritativo.
5. No crear DDL ni políticas RLS ejecutables hasta cerrar las decisiones de autorización, moneda, fuente, destinos y claves candidatas.

## 10. Estado

No se agregaron columnas, claves candidatas ficticias ni FK. No se modificó el catálogo de permisos ni las plantillas. No se ejecutó PostgreSQL, DDL, migración ni pruebas. M06 continúa bloqueado.
