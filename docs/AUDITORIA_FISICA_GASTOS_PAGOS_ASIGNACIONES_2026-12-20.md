# Auditoría física de gastos, pagos y asignaciones

**Fecha:** 20/12/2026  
**Estado:** auditoría documental de brechas; no es diccionario físico aprobado, DDL, migración ni implementación.  
**Base:** diccionario de cajas/fondos, revisión relacional de cajas/fondos, diccionario y revisión de compras/proveedores, contratos de integridad agregada y matrices maestras.

## 1. Dictamen

El modelo reconoce las entidades `expenses`, `expense_payments`, `expense_payment_components` y `expense_allocations`. En la revisión inicial no se encontró un contrato físico columna-por-columna completo; posteriormente se creó `docs/DICCIONARIO_FISICO_GASTOS.md` como ficha preliminar controlada. Esa ficha documenta campos parciales y brechas, pero no completa las columnas ausentes ni constituye un esquema físico verificado.

Por tanto, no se puede certificar la moneda de cabecera del gasto, el conjunto completo de importes/impuestos, la estructura física de pagos parciales, ni las claves exactas que enlazan gasto, sucursal, proveedor, medio de pago y asignaciones. La presencia de una entidad en la matriz maestra no equivale a un diccionario físico cerrado.

## 2. Evidencia confirmada

### 2.1 Entidades y responsabilidades

La matriz maestra enumera:
- `expenses` (T/B): documento de gasto del comercio o imputado a sucursal.
- `expense_payments` (B/H): pagos parciales y medios.
- `expense_allocations` (H/T): distribución del gasto entre sucursales o costos sin duplicar gasto.
- `expense_payment_components` (B/H): desglose multimedio del pago.

La matriz relacional resume las relaciones como gasto/fuente/clasificación, pago/gasto/sucursal pagadora, componentes/pago/medio/caja-fondo y asignaciones/gasto/sucursales o costo. Estas descripciones no especifican por sí solas todas las columnas, claves candidatas ni constraints.

### 2.2 Componentes de pago

El diccionario físico de cajas/fondos sí define parcialmente `expense_payment_components`:
- `id`, `business_id`, `branch_id`, `expense_payment_id`, `payment_method_id`.
- `method_name_snapshot`, `method_type_snapshot`, `amount`, `currency_code`, `external_reference` nullable y `component_sequence`.
- `fund_account_id` nullable; no guarda FK inversa `cash_movement_id` ni `fund_movement_id`.
- `created_at`, `created_by_membership_id`.

Se documentan unicidad por comercio/pago/secuencia, suma exacta de componentes igual al importe del pago, inmutabilidad de componentes confirmados y referencia unidireccional desde los ledgers. El componente efectivo produce salida en `cash_movements`; el componente bancario/electrónico produce `fund_movements`. La fuente no puede duplicar el efecto en ambos ledgers salvo una transferencia caja-fondo explícita.

**Resolución documental (20/12/2026):** se adopta `component_sequence` como nombre canónico. La lista de campos y la restricción UNIQUE del apartado de gastos ya lo usan; la mención aislada a `component_number` en el índice general era inconsistente y fue corregida. No se crea una segunda columna ni un alias.

### 2.3 Gasto y pagos

Está expresamente indicado que:
- `expenses` conserva el documento.
- `expense_payments` conserva cada pago.
- Se admiten pagos parciales; el saldo pendiente se deriva del gasto confirmado menos pagos/compensaciones válidas.
- Un pago puede componerse de varios medios, y la suma de componentes debe igualar el importe del pago.
- La imputación del gasto no crea un segundo pago ni un segundo movimiento de caja/fondos.

No se recuperó una especificación física suficiente para declarar columnas de cabecera, importe original, moneda de documento, impuestos, descuentos, fechas, vencimientos, estado, proveedor, número documental, reversión, evidencia, ni los importes/moneda/estados de `expense_payments`. Esos campos quedan **no verificados**, no implícitamente inexistentes.

## 3. Relación con compras y proveedores

El diccionario de compras define `acquisition_cost_allocations` con `expense_id UUID NULL`, `supplier_id UUID NULL`, `source_amount NUMERIC(24,6)`, `allocated_amount NUMERIC(24,6)` y `currency_code CHAR(3)`, además de referencias a recepción y opcionalmente a un detalle de recepción.

Reglas documentadas:
- Un gasto puede distribuirse entre varias recepciones o renglones; no debe imponerse UNIQUE simple sobre `expense_id`.
- `source_amount` es snapshot repetido de la fuente y no se suma por fila.
- La suma neta de asignaciones confirmadas, descontando reversiones válidas, no puede superar el importe capitalizable aprobado.
- Gasto, recepción y asignación deben compartir moneda; no hay conversión implícita.
- La asignación no crea un segundo pago ni movimiento de caja.
- La capitalización requiere política explícita; hasta su aprobación, el importe capitalizable permitido es cero.
- Si la fuente no es un `expenses` interno, falta una referencia externa tipada; no se permite una relación polimórfica libre.

**Pendiente de cierre:** FK exactas entre `expense_id` y `expenses`, proveedor relacionado, sucursal, moneda, recepción y detalle; claves candidatas padre/hijo; índices de soporte; reglas de reversión y serialización de asignaciones concurrentes. No inferir que las relaciones descriptivas ya estén desplegadas.

## 4. Caja y fondos

La fuente de pago es `expense_payment_components`; los ledgers `cash_movements` y `fund_movements` apuntan al componente. No debe existir FK inversa en el componente ni duplicación del efecto financiero.

La revisión relacional requiere fuente tipada, tenant y sucursal coherentes, medio habilitado y cuenta/sesión de destino compatible. La exclusión entre los dos ledgers cruza tablas: necesita bloqueo compartido y validación transaccional/constraint trigger diferible o mecanismo equivalente, además de índices únicos parciales propios. Un UNIQUE aislado en cada ledger no demuestra exclusividad cruzada.

La moneda del componente está definida; no se ha demostrado la moneda de cabecera del gasto ni su igualdad con la moneda de pago. En v1 debe mantenerse una única moneda funcional por comercio y no introducir conversiones implícitas.

## 5. Matriz de brechas

| Área | Evidencia disponible | Cierre necesario |
|---|---|---|
| Cabecera `expenses` | Entidad y responsabilidad conceptual | Columnas, tipos, importes, moneda, fechas, estado, fuente y claves |
| `expense_payments` | Pagos parciales y medios | Columnas, importe, moneda, estado, fecha, reversión y FK |
| `expense_payment_components` | Campos parciales y reglas de suma | Resolver `component_sequence/component_number`, FK completas, índices y constraints |
| `expense_allocations` | Distribución entre sucursales o costos | Columnas, método/base de prorrateo, moneda, snapshots, reversión y acumulados |
| Proveedor/fuente | `supplier_id` opcional en asignación de costo; referencia a gasto | Semántica de proveedor en cabecera y FK compuestas |
| Impuestos | No hay inventario físico de gastos confirmado | Definir si se guardan como dato informado, cálculo configurable o no aplican |
| Saldo pendiente | Derivación conceptual | Fórmula, documentos incluidos, pagos, compensaciones y reversiones |
| Capitalización | Regla explícita de no automatizar | Política elegible, momento, prorrateo, redondeo y aprobación contable |
| Caja/fondos | Ledgers y fuente tipada documentados | Constraint diferible/transaccional cruzada y pruebas |
| RLS | Matriz general por entidad/dominio | Política individual de gastos, pagos, componentes y asignaciones; alcance por sucursal |

## 6. Pruebas requeridas antes de declarar cierre

1. Pago parcial: saldo pendiente igual a gasto confirmado menos pagos y compensaciones válidas.
2. Pago con varios medios: suma de componentes exactamente igual al pago.
3. Moneda: gasto, pago, componentes y asignaciones coinciden con moneda funcional y moneda gobernante definida.
4. Medio efectivo: un solo movimiento de caja y ninguna duplicación en fondos.
5. Medio electrónico: un solo movimiento/partida de fondos y ninguna salida de efectivo físico.
6. Reintento idempotente: no duplica pago, componente ni movimiento.
7. Reversión parcial/concurrente: acumulado no supera pago/componente original.
8. Asignación a varias sucursales/recepciones: suma neta no supera importe asignable.
9. Capitalización deshabilitada: ninguna asignación incrementa costo de inventario.
10. Capitalización habilitada por política aprobada: prorrateo reproducible, moneda coincidente y reversión compensatoria.
11. RLS: impedir lectura/escritura cruzada entre comercios y sucursales no autorizadas.
12. Concurrencia: dos asignaciones simultáneas no superan el máximo; dos publicaciones no duplican el egreso.

Estas son pruebas propuestas, no ejecutadas.

## 7. Secuencia recomendada de cierre

1. Elaborar el diccionario físico de gastos a partir de una fuente de diseño autoritativa, cotejando las cuatro entidades y todas sus columnas.
2. Resolver nombres canónicos, claves candidatas, FK tenant/sucursal, índices hijos y constraints.
3. Cerrar moneda de cabecera y herencia a pagos/componentes/asignaciones.
4. Definir semántica documental, impuestos, saldo pendiente, compensaciones y reversos.
5. Mantener capitalización deshabilitada hasta una política contable aprobada.
6. Completar revisión relacional, RLS individual y matriz de pruebas.
7. Recién entonces preparar DDL y ejecutar pruebas en una base PostgreSQL aislada.

## 8. Dictamen y límites

El dominio de gastos está **parcialmente modelado, pero físicamente incompleto**. Hay reglas suficientes para preservar la separación entre documento, pago, componente financiero y asignación; no hay evidencia suficiente para certificar columnas, monedas de cabecera, FK y constraints de todo el dominio.

No se creó un diccionario físico definitivo inventando campos. No se generó DDL, no se modificó PostgreSQL y no se ejecutaron pruebas. M06 permanece bloqueado.

## Fuentes revisadas

- `DICCIONARIO_FISICO_CAJAS_FONDOS_ARQUEOS.md` §§16.3, 24–27.
- `REVISION_FISICA_RELACIONAL_CAJAS_FONDOS_LIQUIDACIONES.md` §§3.8 y 4.
- `DICCIONARIO_FISICO_COMPRAS_PROVEEDORES_RECEPCIONES.md` §17 y referencias de índices/FK.
- `REVISION_FISICA_RELACIONAL_COMPRAS_PAGOS_CREDITOS_PROVEEDOR.md` reglas de `acquisition_cost_allocations`.
- `CONTRATOS_INTEGRIDAD_AGREGADA_COMPRAS_PAGOS_COSTOS.md` §8.
- `MATRIZ_ENTIDADES_POSTGRESQL.md` entidades de gastos.
- `MATRIZ_RELACIONES_CLAVES_FORANEAS_RESTRICCIONES.md` cobertura de gastos y caja/fondos.
- `MATRIZ_POLITICAS_RLS.md`.
- `AUDITORIA_INVENTARIO_REFERENCIAS_MONETARIAS_2026-12-20.md` §§9.3 y 10.


## 9. Ficha física de alcance controlado — 20/12/2026

Se creó [Diccionario físico de gastos](DICCIONARIO_FISICO_GASTOS.md). La ficha consolida los campos confirmados de `expense_payment_components`, resuelve `component_sequence` como ordinal canónico y separa los contratos funcionales conocidos de las columnas aún no verificadas en `expenses`, `expense_payments` y `expense_allocations`.

El diccionario no inventa cabeceras, impuestos, fechas, estados, moneda de documento, importes ni claves. Mantiene como pendientes los tipos SQL/nulabilidad/defaults, las FK exactas, RLS, restricciones agregadas y pruebas PostgreSQL. Por tanto el dominio de gastos sigue físicamente incompleto; el avance no habilita DDL.


## 9. Brecha de autorización detectada en revisión posterior

El catálogo actual contiene `expenses.read`, `expenses.manage`, `expenses.pay` y `expenses.allocate`, pero no permisos específicos para cancelar gastos confirmados ni revertir pagos confirmados. La matriz técnica clasifica `expenses.pay` como especial/no delegable; eso no habilita la reversión. Se creó un análisis separado de operaciones, candidatos y decisiones pendientes en [BRECHA_AUTORIZACION_CANCELACION_REVERSOS_GASTOS_2026-12-20.md](BRECHA_AUTORIZACION_CANCELACION_REVERSOS_GASTOS_2026-12-20.md). No se agregó ningún permiso al catálogo ni se modificaron las plantillas.
