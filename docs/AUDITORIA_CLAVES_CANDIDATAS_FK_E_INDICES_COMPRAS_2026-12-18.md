# Auditoría de claves candidatas, FK compuestas e índices — compras, inventario, costos y fondos

**Fecha:** 18 de diciembre de 2026.  
**Estado:** auditoría documental de segundo nivel; no es DDL, migración, ejecución PostgreSQL ni implementación.  
**Base:** diccionarios físicos vigentes de compras/proveedores, inventario, catálogo/precios/costos y cajas/fondos; matriz relacional y contrato de integridad agregada.  
**Alcance:** verificar que cada FK compuesta tenga una clave candidata exacta en el padre, que las relaciones preserven tenant/sucursal/proveedor/moneda, que las fuentes sean tipadas y unidireccionales y que las FK del lado hijo dispongan de índices de soporte.

## 1. Dictamen

La cadena de compras y proveedores tiene una estructura lógica consistente en sus principales hechos: recepción física, movimiento de inventario, evento de costo, pago por componentes, aplicación a obligaciones y ledger de crédito. Se mantiene la dirección canónica desde los ledgers hacia sus fuentes, sin FK inversas redundantes en documentos/componentes.

Sin embargo, **el dominio todavía no está listo para DDL**. Esta auditoría identifica una clave candidata ausente que impide una FK ya descrita, una relación de pertenencia que no tiene una clave candidata exacta declarada, relaciones fuente cuya coincidencia de sucursal/producto depende de triggers o servicios, y una cobertura de índices del lado hijo que todavía es genérica y no demostrable columna por columna.

No se agregan entidades ni se modifica el total documental de 202.

## 2. Claves candidatas y FK: hallazgos

### K-01 — Falta clave candidata exacta para pago+sucursal

supplier_payment_components declara FK (business_id,branch_id,supplier_payment_id) hacia supplier_payments, pero la lista de claves candidatas del padre solo enumera (business_id,branch_id,id,supplier_id,currency_code) y no declara la tupla exacta (business_id,branch_id,id).

La PK global id y UNIQUE (business_id,id) no sustituyen una UNIQUE de tres columnas en el orden de la FK. Por lo tanto, la FK documentada no puede crearse tal como está escrita.

**Corrección requerida:** declarar UNIQUE (business_id,branch_id,id) en supplier_payments, conservar además la clave con proveedor/moneda para las FK que verifican titularidad y moneda, y verificar el índice único real antes de DDL.

### K-02 — Ledger de crédito: pertenencia del detalle de devolución no demostrada por FK exacta

supplier_credit_ledger conserva source_purchase_return_id y source_purchase_return_item_id y afirma que, si se informa el detalle, este debe pertenecer a la devolución. La clave candidata actualmente listada para purchase_return_items es (business_id,return_id,id,purchase_receipt_item_id,purchase_item_id,product_id). Esa clave no permite referenciar solo (business_id,return_id,id).

**Corrección requerida:** agregar la clave candidata exacta UNIQUE (business_id,return_id,id) a purchase_return_items y documentar la FK (business_id,source_purchase_return_id,source_purchase_return_item_id) desde el ledger. Mantener la clave más extensa para las relaciones que verifican también renglón/producto/recepción. No reemplazarla por validación exclusiva de API.

### K-03 — Moneda del componente de pago: regla descrita, integridad física incompleta

supplier_payment_components.currency_code debe coincidir con supplier_payments.currency_code, pero la FK actual al pago solo incluye comercio, sucursal e id. El detalle no replica supplier_id, y no existe una clave candidata exacta del pago declarada para (business_id,branch_id,id,currency_code).

**Cierre requerido:** elegir explícitamente una de estas defensas:
- agregar al detalle la moneda snapshot y declarar la clave candidata correspondiente en el pago, con FK compuesta que incluya moneda; o
- conservar la estructura actual y exigir un constraint trigger diferible/servicio transaccional que compare moneda del componente y del pago en el COMMIT.

No duplicar supplier_id en el componente solo para construir una FK si no existe una necesidad de dominio adicional. La titularidad del proveedor ya se hereda del pago y se verifica en aplicaciones/ledgers.

### K-04 — Fuente de inventario/costo: sucursal y producto requieren trigger o redundancia explícita

inventory_movements y product_cost_events tienen business_id, branch_id y product_id, mientras que purchase_receipt_items y purchase_return_items no declaran las tres columnas de contexto como parte de sus claves candidatas. La pertenencia a sucursal se obtiene a través de la cabecera de recepción/devolución.

El diccionario permite FK compuesta o constraint trigger diferible, pero no deja fijada la solución física exacta para estas fuentes. La mención genérica a “FK tipada” no basta para construir una FK que incluya sucursal/producto.

**Cierre requerido:** antes del DDL, por cada fuente de movimiento/evento definir:
1. FK tipada al detalle fuente con la clave exacta disponible;
2. validación de sucursal/producto derivada de la cabecera mediante constraint trigger diferible, o columnas redundantes controladas y claves candidatas en detalle/cabecera;
3. prueba de que tenant, sucursal, producto, unidad y cantidad coinciden entre detalle, movimiento y evento de costo.

La misma regla aplica a devoluciones a proveedor. No agregar FK inversa desde el detalle al movimiento/evento: la dirección canónica sigue siendo desde los ledgers hacia la fuente.

### K-05 — Claves compuestas principales que sí quedan alineadas

Con la documentación vigente, las siguientes relaciones tienen una ruta de clave candidata declarada compatible, sujeta a que se materialicen exactamente las UNIQUE indicadas:

- purchase_receipt_items → purchase_receipts por (business_id,purchase_id,receipt_id) y → purchase_items por (business_id,purchase_id,purchase_item_id,product_id).
- purchase_return_items → purchase_returns por (business_id,purchase_id,return_id) y → purchase_receipt_items por (business_id,purchase_id,purchase_receipt_item_id,purchase_item_id,product_id).
- payables → purchases por comercio, sucursal de origen, proveedor y compra.
- payable_applications → supplier_payments por comercio, sucursal pagadora, pago, proveedor y moneda; y → supplier_credit_ledger por comercio, proveedor, asiento y moneda.
- supplier_credit_ledger → supplier_payment_reversals y supplier_payment_reversal_components por comercio, sucursal, reversión, proveedor y moneda, con la clave candidata extensa declarada en el detalle de reversión.
- product_cost_events → inventory_movements por comercio, sucursal, producto y movimiento.
- cash_movements/fund_movements → componentes tipados como fuente; el componente no guarda FK inversa.

Estas relaciones no sustituyen las validaciones agregadas de saldo, cantidad, moneda y exclusividad entre ledgers.

## 3. Índices del lado hijo: brecha transversal

PostgreSQL no crea automáticamente índices en las columnas referenciantes de una FK. Los diccionarios contienen algunos índices de consulta y varios índices UNIQUE parciales por fuente, pero también usan la frase general “todas las FK deben tener índices de soporte”. Esa frase no demuestra cobertura completa.

Antes del DDL se debe producir un inventario columna por columna con: tabla hija, tupla FK exacta, tabla/clave candidata padre, índice hijo compatible, predicado parcial si corresponde y consulta/plan que lo justifica.

Como mínimo, deben verificarse los siguientes grupos:

| Tabla hija | Índices de FK/consulta que deben cotejarse |
|---|---|
| purchase_items | (business_id,purchase_id) y referencias a producto, presentación y unidad |
| purchase_receipts | (business_id,purchase_id) y sucursal/estado/fecha |
| purchase_receipt_items | (business_id,purchase_id,receipt_id), (business_id,purchase_id,purchase_item_id,product_id), producto/unidad y búsquedas por recepción |
| purchase_receipt_discrepancies / eventos | FK a recepción/detalle/renglón, secuencia/idempotencia y filtros por sucursal/fecha |
| purchase_returns / items | compra/proveedor/sucursal, recepción fuente, renglón/producto y actor |
| payables | compra única, proveedor/moneda/sucursal de origen y vencimiento/estado |
| supplier_payments / componentes | proveedor, sucursal pagadora, pago padre, medio habilitado, cuenta de fondos y sesión de caja |
| payable_applications | obligación, pago o crédito fuente, reversión, proveedor/moneda y fecha |
| supplier_credit_ledger | proveedor/moneda/fecha, fuente tipada, reversión y búsqueda de saldo |
| acquisition_cost_allocations | recepción, renglón, gasto fuente, proveedor y reversión; nunca UNIQUE simple por expense_id |
| inventory_movements | cada FK tipada de fuente, autorreferencia de reversión y secuencia por producto/sucursal |
| product_cost_events | cada FK tipada de fuente, movimiento correlacionado, autorreferencia y secuencia |
| cash_movements / fund_movements | cada FK fuente tipada, reversión, cuenta/sesión/sucursal y fecha |

Los índices únicos parciales por fuente pueden cubrir una FK cuando las columnas y el predicado son compatibles, pero debe verificarse individualmente. La exclusión entre cash_movements y fund_movements para un mismo componente cruza tablas y no se resuelve con un índice único ordinario: requiere bloqueo común y trigger diferible/servicio transaccional, además de los índices únicos propios de cada ledger.

## 4. Revisión de no duplicación de hechos económicos

### 4.1 Recepción, stock y costo

La recepción aceptada es la fuente del efecto físico y de valuación. Debe existir exactamente un movimiento positivo y un evento de costo por cada detalle aceptado que corresponda. Ambos se confirman en la misma transacción, con mismo tenant, sucursal, producto, cantidad base, unidad, costo snapshot e idempotencia/correlación. No se genera stock ni costo por la compra confirmada en sí misma, por cantidades rechazadas ni por diferencias abiertas.

### 4.2 Devolución física

El despacho de devolución genera un movimiento negativo y un evento de costo vinculados al detalle de devolución, de manera atómica. No crea automáticamente crédito, nota de crédito ni entrada de fondos. El reconocimiento financiero del proveedor es un hecho posterior y tipado.

### 4.3 Pago, componentes y caja/fondos

Cada supplier_payment_component produce como máximo una salida: efectivo en cash_movements o fondos en fund_movements. La cabecera del pago y las aplicaciones a obligaciones no generan salidas adicionales. Los componentes no guardan FK inversa al ledger.

### 4.4 Aplicación de crédito

payable_applications es el único hecho de consumo de crédito. supplier_credit_ledger conserva creación/reconocimiento, reintegro y reversión; no incorpora un asiento duplicado credit_applied. La aplicación y el asiento fuente deben pertenecer al mismo comercio, proveedor y moneda, y el consumo se serializa bajo lock.

### 4.5 Reversión de pago

Se mantienen separadas la compensación de aplicaciones/crédito original y la disposición del importe revertido. Cada detalle tiene exactamente un destino: reintegro monetario efectivamente recibido, crédito para compras futuras o pago original no liquidado. Solo el primer caso genera entrada en caja/fondos; el segundo crea crédito positivo; el tercero cierra la salida pendiente sin fingir ingreso. La exclusividad cruzada requiere control transaccional común.

### 4.6 Costos de adquisición

El prorrateo de un gasto interno admite múltiples asignaciones. No se declara UNIQUE simple por expense_id; se bloquea la fuente y se valida el total neto asignado contra el importe capitalizable autorizado. Si expense_id es NULL, no se debe confirmar una asignación capitalizable hasta definir una fuente externa tipada y evidencia verificable.

## 5. Acciones documentales antes del DDL

1. Incorporar la clave candidata faltante (business_id,branch_id,id) en supplier_payments.
2. Incorporar (business_id,return_id,id) en purchase_return_items y la FK compuesta correspondiente desde supplier_credit_ledger.
3. Cerrar la validación de moneda del componente de pago mediante FK compuesta o constraint trigger diferible.
4. Elegir y documentar la solución exacta para comprobar sucursal/producto de fuentes de inventario y costo (FK con claves redundantes o trigger diferible).
5. Elaborar matriz exhaustiva de índices del lado hijo para todas las FK de las tablas auditadas.
6. Completar evidencia y tipado de documentos externos de crédito de proveedor; no aceptar solo texto libre como prueba de un crédito financiero.
7. Mantener bloqueada la capitalización de fuentes externas sin FK tipada.
8. Ejecutar pruebas PostgreSQL de claves, índices, concurrencia, rollback, RLS y exclusión de doble efecto antes de habilitar migraciones.

## 6. Límites y estado

Esta auditoría no genera DDL ni cambia el estado de implementación. Las 18 entidades de compras/proveedores siguen con cobertura nominal 18/18; el inventario global sigue en 202 entidades. La cobertura nominal no implica que todas las FK estén físicamente construibles ni que existan índices, triggers, servicios o pruebas desplegados.

No se modificó Natural Claus.

## 7. Seguimiento documental — matriz de índices

La clave candidata de `supplier_payments` `(business_id,branch_id,id)` y la de `purchase_return_items` `(business_id,return_id,id)` ya fueron incorporadas al diccionario físico y verificadas en `main`. Los hallazgos K-01 y K-02 quedan resueltos a nivel de especificación, pendientes de materialización y prueba en PostgreSQL.

Se creó `MATRIZ_INDICES_SOPORTE_FK_COMPRAS_INVENTARIO_COSTOS_FONDOS_2026-12-18.md`, que desglosa los índices mínimos por tabla hija y vínculo, diferencia índices FK de índices de consulta, identifica coberturas potenciales por prefijo y mantiene marcadas las tuplas que deben cotejarse contra las FK completas antes de DDL. Por lo tanto, la brecha de cobertura genérica se reduce, pero el manifiesto final exacto y EXPLAIN continúan pendientes.

## 8. Cotejo detallado de tuplas e índices

Se incorporó `COTEJO_TUPLAS_FK_INDICES_COMPRAS_INVENTARIO_COSTOS_FONDOS_2026-12-18.md`. El cotejo confirmó seis relaciones con tupla explícita y separó las demás en pendientes por falta de enumeración completa de columnas. La matriz inicial de índices no se considera manifiesto final: las expresiones genéricas deben reemplazarse por columnas hijas/padre, orden, nullability y predicado exactos.

Se mantienen bloqueantes: moneda componente/pago; contexto de sucursal/producto/unidad/cantidad entre fuente de recepción/devolución y ledgers; tuplas exactas de caja/fondos; y cierre de FK/índices en aplicaciones, crédito, reversión y asignaciones de costos. No se generó DDL.
