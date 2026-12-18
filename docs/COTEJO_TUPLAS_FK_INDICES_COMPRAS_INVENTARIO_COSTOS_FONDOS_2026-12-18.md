# Cotejo de tuplas FK e índices de soporte — compras, inventario, costos y fondos

**Fecha:** 18 de diciembre de 2026  
**Estado:** auditoría documental de precisión relacional; pre-DDL. No acredita constraints ni índices desplegados.  
**Base revisada:** diccionarios físicos vigentes de compras/proveedores, inventario, catálogo/precios/costos y cajas/fondos; matriz global de FK; matriz inicial de índices y auditoría de claves candidatas.

## 1. Dictamen

La matriz inicial es una guía de cobertura, pero todavía no es un manifiesto físico final. El cotejo confirma algunas tuplas y detecta otras que no pueden cerrarse porque los diccionarios describen una FK como «compuesta» o «tupla exacta» sin enumerar las columnas completas, o porque la fuente no contiene las columnas de contexto que el ledger necesita validar.

No se debe traducir una descripción abreviada a DDL por inferencia. Se conserva como pendiente explícito.

## 2. Tuplas verificadas en la documentación

| Relación | Tupla hija → padre | Estado |
|---|---|---|
| `inventory_balances.last_movement_id` → `inventory_movements` | `(business_id,branch_id,product_id,last_movement_id)` → `(business_id,branch_id,product_id,id)` | Tupla explícita y clave candidata padre declarada. |
| `inventory_movements.reversal_of_movement_id` → `inventory_movements` | `(business_id,branch_id,product_id,reversal_of_movement_id)` → `(business_id,branch_id,product_id,id)` | Tupla explícita y clave candidata padre declarada. |
| `product_branch_cost_state.last_cost_event_id` → `product_cost_events` | `(business_id,branch_id,product_id,last_cost_event_id)` → `(business_id,branch_id,product_id,id)` | Tupla explícita y clave candidata padre declarada. |
| `product_cost_events.inventory_movement_id` → `inventory_movements` | `(business_id,branch_id,product_id,inventory_movement_id)` → `(business_id,branch_id,product_id,id)` | Tupla explicitada en la matriz de índices y compatible con las claves candidatas de inventario/costos; confirmar nullable/predicado en DDL. |
| `supplier_payment_components.supplier_payment_id` → `supplier_payments` | `(business_id,branch_id,supplier_payment_id)` → `(business_id,branch_id,id)` | Tupla explicitada; clave candidata padre agregada al diccionario. |
| `supplier_credit_ledger.source_purchase_return_item_id` → `purchase_return_items` | `(business_id,source_purchase_return_id,source_purchase_return_item_id)` → `(business_id,return_id,id)` | Tupla documentada como referencia tipada; clave candidata padre agregada. |

**Importante:** las tuplas anteriores acreditan la especificación de columnas, no la existencia física de constraints o índices.

## 3. Claves candidatas de padre cotejadas

Las siguientes claves están declaradas en los diccionarios vigentes y son las bases previstas para las relaciones de cadena:

- `purchases`: `(business_id,branch_id,id)`, `(business_id,supplier_id,id)`, `(business_id,branch_id,supplier_id,id)`.
- `purchase_items`: `(business_id,purchase_id,id,product_id)`.
- `purchase_receipts`: `(business_id,purchase_id,id)`.
- `purchase_receipt_items`: `(business_id,receipt_id,id,purchase_item_id)`, `(business_id,purchase_id,id,purchase_item_id,product_id)`.
- `purchase_returns`: `(business_id,branch_id,id,purchase_id,supplier_id)`, `(business_id,purchase_id,id)`, `(business_id,supplier_id,id)`.
- `purchase_return_items`: `(business_id,return_id,id)`, `(business_id,return_id,id,purchase_receipt_item_id,purchase_item_id,product_id)`.
- `supplier_payments`: `(business_id,branch_id,id)`, `(business_id,branch_id,id,supplier_id,currency_code)`.
- `inventory_movements`: `(business_id,branch_id,product_id,id)`.
- `product_cost_events`: `(business_id,branch_id,product_id,id)`.

La existencia documental de una UNIQUE candidata debe comprobarse contra la tupla completa de cada FK hija. Una clave más larga no respalda una FK más corta si no coincide exactamente en columnas y orden.

## 4. Hallazgos que impiden declarar cerrado el manifiesto

### 4.1 Moneda de componentes de pago

El componente de pago debe pertenecer al mismo pago, comercio, sucursal, proveedor y moneda. La FK actualmente explicitada al pago usa comercio, sucursal e ID; no basta para demostrar igualdad de moneda. Se debe elegir y documentar una única solución:

- incorporar `currency_code` al detalle y a la clave candidata/FK compuesta del pago; o
- conservar moneda solo en cabecera y usar constraint trigger diferible que valide el vínculo al COMMIT.

No se debe duplicar `supplier_id` ni moneda en el componente sin justificarlo como snapshot/clave de integridad.

### 4.2 Recepciones/devoluciones hacia inventario y costos

`inventory_movements` y `product_cost_events` necesitan demostrar coincidencia de tenant, sucursal, producto y unidad con el detalle fuente. Los detalles de compra/reception/devolución no contienen todos esos atributos de sucursal en la clave candidata actual; la sucursal se deriva de la cabecera de recepción/devolución.

Solución pendiente: FK tipada al detalle más constraint trigger diferible que recorra cabecera y compra/devolución, o redundancia controlada con claves candidatas exactas. El trigger debe validar además cantidad, unidad, signo y tipo de evento. No describir una FK que solo valida tenant/ID como si validara sucursal/producto.

### 4.3 Fuentes de caja y fondos

Los diccionarios enumeran los campos fuente tipados de `cash_movements` y `fund_movements`, pero varias reglas no especifican todas las columnas de cada FK (incluida la sucursal nullable de cuentas business-scope). Por lo tanto, no se puede fijar todavía el orden definitivo de índices por fuente. Se requiere extraer cada FK completa, su nullability y su CHECK de exclusividad desde el modelo físico antes del DDL.

La exclusión entre ambos ledgers es transversal y no puede resolverse con dos UNIQUE parciales independientes: requiere bloqueo común y validación transaccional/constraint trigger diferible. Cada ledger conserva sus propios índices únicos parciales por fuente.

### 4.4 Compras, pagos, aplicaciones, créditos y costos de adquisición

En estas tablas la matriz inicial contiene varias filas con expresiones como «tupla exacta de cada FK», «índice parcial independiente» o «índices parciales separados». Son requisitos correctos como criterio, pero no son especificaciones ejecutables hasta enumerar para cada relación: columnas hijas, columnas padre, orden, nullability, CHECK/XOR y predicado parcial.

En particular, deben completarse explícitamente:
- `purchase_receipt_discrepancies` y sus eventos, incluida la FK de actor;
- `purchase_item_closures` y sus referencias a renglón/actor;
- `payables` y `payable_applications`, incluyendo moneda y sucursal de origen;
- cada fuente de `supplier_credit_ledger`, incluida reversión y detalle;
- cada FK de `acquisition_cost_allocations`, incluida la fuente externa tipada pendiente cuando `expense_id` sea NULL.

No se debe inventar una fuente externa mediante `source_type/source_id` polimórfico. No se debe crear UNIQUE simple en `acquisition_cost_allocations.expense_id`: el prorrateo de un gasto entre varios destinos es válido.

## 5. Reglas de índices de soporte que quedan ratificadas

1. Para cada FK, índice en la tabla hija cuyo prefijo sea exactamente la tupla FK en el mismo orden.
2. Si la FK es nullable y se propone índice parcial, el predicado debe incluir todas las filas que puedan contener una referencia no NULL.
3. Un índice UNIQUE parcial de fuente solo sustituye al índice de soporte cuando columnas y predicado son compatibles con la FK concreta.
4. Los índices padre PK/UNIQUE no sustituyen los índices del lado hijo.
5. Índices de búsqueda por fecha/estado no cubren una FK salvo que su prefijo sea la tupla completa.
6. Índices operativos se justifican por consultas representativas; no se agregan columnas indiscriminadamente a índices de integridad.
7. No se crean FK inversas en componentes de pago/cobro para facilitar consultas a los ledgers.
8. Las fuentes tipadas mantienen índices separados; no se combinan fuentes heterogéneas en un índice polimórfico.

## 6. Estado por dominio

| Dominio | Estado del cotejo |
|---|---|
| Compras y recepciones | Claves candidatas principales identificadas; varias FK hijas y actores aún no están enumerados con tupla completa. |
| Devoluciones y crédito proveedor | Clave candidata de detalle y FK tipada al ledger identificadas; falta cerrar todas las FK de origen/reversión y sus índices hijos. |
| Pagos y aplicaciones | FK pago-componente identificada; igualdad de moneda y varias FK de obligación/fuente/reversión pendientes. |
| Inventario | FK a último movimiento y autorreferencia de reversión exactas; FK de fuentes de compra/devolución requiere validación diferible de sucursal/producto. |
| Costos | Clave candidata de evento y referencia a movimiento exactas; fuentes de recepción/devolución requieren validación de contexto; capas/regularizaciones pendientes de extracción exacta. |
| Caja y fondos | Campos fuente tipados y reglas de no duplicación identificados; tuplas completas y nulabilidad de varias FK aún no están declaradas. |

## 7. Próxima secuencia obligatoria

1. Completar en cada diccionario una subsección explícita «FK: columnas hijas → columnas padre» para todas las relaciones de las tablas incluidas.
2. Incorporar una columna de nullability y condición CHECK/XOR para cada FK opcional.
3. Derivar desde esas tuplas el manifiesto de índices hijos, sin copiar frases genéricas.
4. Revalidar claves candidatas padre, incluyendo orden y unicidad efectiva.
5. Solo después fijar nombres de índices, predicados parciales y migraciones.
6. Validar con PostgreSQL: creación de FK, borrado/restricción de padres, planes EXPLAIN, concurrencia, rollback y RLS.

**Conclusión:** se corrigió la precisión del cotejo y se separaron relaciones demostradas de relaciones todavía abreviadas. La matriz inicial no debe tratarse como manifiesto final. M06 sigue bloqueado; no se generó DDL, backend ni código de aplicación. El inventario global permanece en 202 entidades.
