# Matriz de índices de soporte FK — compras, inventario, costos y fondos

**Fecha:** 18 de diciembre de 2026  
**Estado:** especificación pre-DDL; no contiene SQL ejecutable ni acredita índices creados.  
**Base:** diccionarios físicos vigentes de compras/proveedores, inventario, catálogo/precios/costos y cajas/fondos; matriz relacional y auditoría de claves candidatas.

## 1. Reglas

1. PostgreSQL crea el índice PK/UNIQUE del padre, pero no crea automáticamente índices en la tabla hija que contiene la FK.
2. El índice hijo debe comenzar por la tupla completa de columnas referenciantes en el mismo orden. Se pueden añadir columnas al final para consultas.
3. Para FK opcionales puede usarse índice parcial con todas las columnas FK y predicado compatible, normalmente WHERE columna_fk IS NOT NULL.
4. Un UNIQUE parcial por fuente puede cumplir unicidad del efecto e índice FK a la vez, pero solo si cubre exactamente la tupla FK y su predicado no excluye filas referenciantes.
5. Las claves candidatas del padre y los índices del hijo son objetos distintos.
6. No se fijan nombres de índices. Se fijan columnas, orden, predicado y finalidad.
7. Cuando el diccionario no deja explícita la tupla completa de una FK, no se inventan columnas: se marca como pendiente de cotejo antes del DDL.
8. Los índices operativos adicionales deben validarse con consultas representativas y EXPLAIN (ANALYZE, BUFFERS).

## 2. Compras, recepciones y devoluciones

| Tabla hija | FK o finalidad | Índice mínimo en hija | Estado/observación |
|---|---|---|---|
| purchase_items | Compra | (business_id,purchase_id) | El índice operativo (business_id,purchase_id,product_id) lo cubre por prefijo. |
| purchase_items | Producto, presentación y unidad | Tupla exacta de cada FK, con business_id al inicio | Cotejar columnas completas de §8; no asumir que el índice por compra/producto cubre estas FK. |
| purchase_receipts | Compra | (business_id,purchase_id) | El índice operativo (business_id,purchase_id,recorded_at) lo cubre. |
| purchase_receipt_items | Recepción (business_id,purchase_id,receipt_id) | (business_id,purchase_id,receipt_id) | Índice requerido para FK compuesta. |
| purchase_receipt_items | Renglón de compra (business_id,purchase_id,purchase_item_id,product_id) | (business_id,purchase_id,purchase_item_id,product_id) | Índice requerido; el índice corto por purchase_item_id no lo sustituye. |
| purchase_receipt_items | Producto/unidad | Tupla exacta de producto y de unidad | Requerido; cotejar las columnas declaradas en el diccionario. |
| purchase_receipt_discrepancies | Recepción, detalle y renglón | Tupla completa de cada FK | El índice por business_id,branch_id,detected_at es de consulta, no necesariamente cubre FK. |
| purchase_receipt_discrepancy_events | Discrepancia | (business_id,branch_id,discrepancy_id) | El índice de historial (business_id,branch_id,discrepancy_id,recorded_at) lo cubre si la FK coincide con ese prefijo. |
| purchase_receipt_discrepancy_events | Actor | Tupla exacta de FK a membresía | Requerido; verificar si la FK incluye sucursal. |
| purchase_item_closures | Renglón de compra | (business_id,purchase_item_id) | El índice de historial (business_id,purchase_item_id,closed_at) lo cubre. |
| purchase_returns | Compra/proveedor/sucursal | Tupla completa de FK declarada | El índice (business_id,branch_id,supplier_id,dispatched_at) es operativo; solo cubre FK si coincide el prefijo. |
| purchase_return_items | Cabecera de devolución | (business_id,purchase_id,return_id) | Requerido. |
| purchase_return_items | Detalle de recepción (business_id,purchase_id,purchase_receipt_item_id,purchase_item_id,product_id) | Misma tupla y orden | Requerido; no reemplazar por índice corto de purchase_receipt_item_id. |
| purchase_return_items | Clave candidata para ledger (business_id,return_id,id) | UNIQUE (business_id,return_id,id) en esta tabla | Es índice padre para supplier_credit_ledger, no índice hijo FK. Ya se agregó a la especificación. |
| payables | Compra/proveedor/sucursal de origen | (business_id,origin_branch_id,supplier_id,purchase_id) | Requerido para FK completa; UNIQUE (business_id,purchase_id) no sustituye este índice. |
| payables | Proveedor y vencimientos | (business_id,supplier_id,due_date,status) | Cubre FK simple business_id/supplier_id por prefijo, no FK más extensa. |
| supplier_payments | Sucursal/proveedor/membresías | Tupla exacta de cada FK | Índices de consulta (business_id,branch_id,payment_date) y (business_id,supplier_id,payment_date) no cubren FK que añada id/proveedor/moneda. |
| supplier_payment_components | Pago (business_id,branch_id,supplier_payment_id) | Misma tupla y orden | Requerido; UNIQUE (business_id,supplier_payment_id,component_sequence) no lo cubre. |
| supplier_payment_components | Medio de pago (business_id,branch_id,payment_method_id) | Misma tupla y orden | Requerido; FK no nullable. |
| supplier_payment_components | Cuenta de fondos / sesión de caja | (business_id,branch_id,fund_account_id) WHERE fund_account_id IS NOT NULL; equivalente para cash_session_id | Índices parciales separados; ajustar si la FK agrega columnas de alcance. |
| payable_applications | Obligación (proveedor, moneda, sucursal origen, obligación) | Tupla exacta FK, iniciando por business_id y siguiendo el orden FK | El índice de consulta business_id/supplier_id/payable_id/applied_at solo sirve si la tupla FK es su prefijo. |
| payable_applications | Pago o crédito fuente XOR | Índices parciales separados por supplier_payment_id y supplier_credit_entry_id, cada uno con su tupla FK completa | No mezclar las dos fuentes en un índice genérico. |
| payable_applications | Aplicación original revertida | (business_id,supplier_id,reversal_of_application_id) WHERE reversal_of_application_id IS NOT NULL | Requerido para FK autorreferente; no UNIQUE sin regla aprobada de reversión total. |
| payable_applications | Expediente de reversión | Tupla exacta (business_id,source_branch_id,supplier_payment_reversal_id,supplier_id,currency_code), parcial si nullable | Requerido; verificar predicado con CHECK. |
| supplier_credit_ledger | Proveedor/moneda | (business_id,supplier_id,currency_code,recorded_at) | El índice actual sin currency_code no cubre FK que incluye moneda. |
| supplier_credit_ledger | Pago/devolución/detalle de devolución | Índice parcial independiente por cada FK fuente, con tupla completa | Para detalle: (business_id,source_purchase_return_id,source_purchase_return_item_id) WHERE source_purchase_return_item_id IS NOT NULL. |
| supplier_credit_ledger | Reversión y componente | Índices parciales separados por cabecera y detalle con la tupla FK completa | El índice del componente debe incluir la reversión padre si la FK lo exige. |
| supplier_credit_ledger | Asiento original revertido | (business_id,supplier_id,currency_code,reversal_of_entry_id) WHERE reversal_of_entry_id IS NOT NULL | Requerido; no UNIQUE si se permiten reversiones parciales. |
| acquisition_cost_allocations | Recepción y renglón | Índices parciales separados por recepción y por recepción/detalle | Requerido; validar pertenencia del detalle a recepción. |
| acquisition_cost_allocations | Gasto interno | (business_id,expense_id) WHERE expense_id IS NOT NULL | No UNIQUE: un gasto puede prorratearse en varias asignaciones. |
| acquisition_cost_allocations | Proveedor/actor/reversión | Tupla exacta por FK; parcial para reversal_of_allocation_id | Requerido; idempotency_key no sustituye FK de actor/proveedor. |

## 3. Inventario y transferencias

| Tabla hija | FK o finalidad | Índice mínimo en hija | Estado/observación |
|---|---|---|---|
| inventory_balances | PK producto/sucursal y último movimiento | PK (business_id,branch_id,product_id) | El padre inventory_movements debe tener UNIQUE (business_id,branch_id,product_id,id); la PK de balances identifica una fila por saldo. |
| inventory_movements | Sucursal, producto, unidad y actor | Índice por cada tupla FK exacta, con business_id y branch_id donde aplique | El índice de historial por producto/secuencia no cubre necesariamente unidad y actor. |
| inventory_movements | Cada fuente tipada (compra, venta, devolución, ajuste, transferencia, producción) | UNIQUE parcial independiente por cada FK fuente, con tupla FK completa y WHERE source_fk IS NOT NULL | Requerido para impedir doble efecto y soportar FK. No polimorfismo. |
| inventory_movements | Movimiento original compensado | (business_id,branch_id,product_id,reversal_of_movement_id) WHERE reversal_of_movement_id IS NOT NULL | Requerido para FK autorreferente; no UNIQUE si hay reversión parcial. |
| inventory_movements | Secuencia por producto/sucursal | UNIQUE (business_id,branch_id,product_id,movement_sequence) | Ya definido; también soporta historial ordenado. |
| inventory_adjustments | Sucursal, actor, política y aprobación | Índice por cada tupla FK exacta; además (business_id,branch_id,status,created_at) | Índice de estado es operativo, no sustituye FK de actor/política. |
| inventory_adjustment_items | Cabecera, producto y unidad | (business_id,adjustment_id,branch_id) y tuplas exactas de producto/unidad | Requerido; conservar branch-safe. |
| stock_counts y detalles | Sucursal, sesión, producto, unidad y actor | Cabecera (business_id,branch_id,status,created_at); detalle (business_id,stock_count_id,product_id) más cada FK exacta | Cotejar columnas completas antes de DDL. |
| stock_transfers | Sucursal origen y destino | Índices separados (business_id,origin_branch_id) y (business_id,destination_branch_id) | No un único índice combinado: las FK son independientes. |
| stock_transfer_dispatches | Transferencia y sucursal origen | (business_id,transfer_id,origin_branch_id) | UNIQUE de número de despacho se mantiene por separado. |
| stock_transfer_dispatch_items | Despacho y renglón de transferencia | (business_id,dispatch_id,transfer_id,branch_id); (business_id,transfer_id,transfer_item_id,product_id,base_unit_id) | Requeridos para las dos FK. Las UNIQUE candidatas de este detalle son claves padre para ledgers. |
| stock_transfer_receipts | Transferencia y sucursal destino | (business_id,transfer_id,destination_branch_id) | Requerido. |
| stock_transfer_receipt_items | Recepción y renglón de transferencia | (business_id,receipt_id,transfer_id,branch_id); (business_id,transfer_id,transfer_item_id,product_id,base_unit_id) | Requeridos para ambas FK. |
| stock_transfer_discrepancies | Transferencia/renglón y detalles de despacho/recepción | (business_id,transfer_id,transfer_item_id,product_id,base_unit_id); parciales separados por cada detalle fuente | Requerido; CHECK exige al menos una fuente tipada. |
| stock_transfer_discrepancy_events | Discrepancia/renglón/sucursal/actor y fuentes de resolución | Tupla completa por FK; índices parciales por cada fuente de resolución | El índice de secuencia (business_id,discrepancy_id,event_sequence) no cubre todas las FK. |
| stock_reservation_items | Reserva y línea de pedido | (business_id,stock_reservation_id) y tupla exacta de web_order_item_id | UNIQUE por reserva/web_order_item evita duplicación, pero verificar FK completa por separado. |

## 4. Costos y valuación

| Tabla hija | FK o finalidad | Índice mínimo en hija | Estado/observación |
|---|---|---|---|
| product_cost_events | Sucursal, producto, actor y política | Índice por cada tupla FK exacta | UNIQUE por secuencia no cubre todas las FK. |
| product_cost_events | Movimiento de inventario (business_id,branch_id,product_id,inventory_movement_id) | Misma tupla WHERE inventory_movement_id IS NOT NULL | Requerido; evento referencia movimiento, nunca a la inversa. |
| product_cost_events | Fuente tipada por event_type | UNIQUE parcial separado por cada fuente con tupla tenant/sucursal/producto exacta | Requerido para evitar doble evento. Para recepción/devolución falta además resolver sucursal/producto derivados de cabecera. |
| product_cost_events | Evento original compensado | (business_id,branch_id,product_id,reversal_of_event_id) WHERE reversal_of_event_id IS NOT NULL | Requerido para FK autorreferente; no UNIQUE si hay compensaciones parciales. |
| product_branch_cost_state | Último evento de costo | PK (business_id,branch_id,product_id) | El padre product_cost_events debe tener UNIQUE (business_id,branch_id,product_id,id). |
| negative_stock_cost_layers / regularizaciones | Evento fuente, sucursal y producto | Índice por cada FK exacta y (business_id,branch_id,product_id,created_at) para FIFO | Extraer columnas completas de §§18–19 antes de DDL; no inferirlas del nombre. |

## 5. Caja, fondos y liquidaciones

| Tabla hija | FK o finalidad | Índice mínimo en hija | Estado/observación |
|---|---|---|---|
| cash_sessions | Caja/sucursal y actor apertura/cierre | (business_id,branch_id,cash_register_id) y FK actor exacta | UNIQUE (business_id,cash_register_id,session_number) es numeración; no sustituye otras FK. |
| cash_session_events | Sesión/sucursal/actor | (business_id,branch_id,cash_session_id) y tupla exacta de actor | Requerido para historial y FK. |
| cash_movements | Sesión/caja/sucursal (business_id,branch_id,cash_register_id,cash_session_id) | Misma tupla y orden | El índice de historial por sesión/fecha no cubre la FK branch/register/session. |
| cash_movements | Fuente tipada de cobro/pago/reembolso/gasto/transferencia/ajuste | UNIQUE parcial separado por cada fuente y etapa, con tupla FK completa | Requerido; cada componente origina como máximo un efecto en caja o fondos. |
| cash_movements | Movimiento original compensado | Tupla exacta de FK a reversal_of_cash_movement_id, parcial si nullable | Requerido; extraer sucursal/caja/sesión que incluya la FK real. |
| fund_accounts | Sucursal para account_scope=branch | (business_id,branch_id) WHERE branch_id IS NOT NULL | Requerido; CHECK de alcance business/branch es independiente. |
| fund_movements | Cuenta, sucursal y actor | (business_id,fund_account_id); índice por branch_id nullable y actor | El índice operativo (business_id,fund_account_id,occurred_at_server,id) cubre FK de cuenta. |
| fund_movements | Fuente tipada: componentes, crédito, liquidación, transferencias y reversión | UNIQUE parcial separado por fuente, con tupla FK completa | Requerido; supplier_credit_entry_id es fuente tipada de reintegro recibido. |
| fund_movements | Movimiento original compensado | Tupla exacta de FK a reversal_of_fund_movement_id, parcial si nullable | Requerido; no asumir branch_id NOT NULL en cuentas business-scope. |
| cash_counts | Sesión/caja/sucursal/actor | (business_id,cash_session_id) y cada tupla FK exacta | UNIQUE de número por sesión se mantiene aparte. |
| cash_count_adjustments | Arqueo/actor | (business_id,cash_count_id) y FK actor exacta | UNIQUE parcial de cash_movements por ajuste puede cubrir la FK si incluye business_id. |
| fund_transfers | Cuenta origen y destino, sucursales y actores | Índices separados por (business_id,source_fund_account_id) y (business_id,destination_fund_account_id), más FK de sucursal/actor | Requerido; origen y destino son FK independientes. |
| cash_fund_transfers | Sesión/cuenta/cabecera y eventos | Índice separado por cada FK completa | Extraer tuplas exactas de §14 antes del DDL. |
| settlements | Cuenta de fondos y actor | (business_id,fund_account_id) y FK actor exacta | UNIQUE de referencia externa no sustituye índice de cuenta. |
| settlement_items | Liquidación y componente de cliente/proveedor | (business_id,settlement_id); índices parciales separados por (business_id,payment_component_id) y (business_id,supplier_payment_component_id) | Requerido por fuente XOR; verificar si la FK añade otras columnas. |

## 6. Índices existentes potencialmente reutilizables

Se pueden reutilizar solo si la FK concreta coincide con el prefijo y predicado:

- purchase_items (business_id,purchase_id,product_id) cubre FK (business_id,purchase_id).
- purchase_receipts (business_id,purchase_id,recorded_at) cubre FK (business_id,purchase_id).
- purchase_receipt_discrepancy_events (business_id,branch_id,discrepancy_id,recorded_at) cubre FK con ese prefijo.
- purchase_item_closures (business_id,purchase_item_id,closed_at) cubre FK (business_id,purchase_item_id).
- payables (business_id,supplier_id,due_date,status) cubre FK simple (business_id,supplier_id), no una FK que añada moneda/sucursal/id.
- supplier_payments (business_id,branch_id,payment_date) cubre FK simple (business_id,branch_id), no (business_id,branch_id,id).
- inventory_movements (business_id,branch_id,product_id,movement_sequence) cubre consultas por prefijo producto/sucursal, no fuentes tipadas.
- product_cost_events (business_id,branch_id,product_id,sequence_number) cubre secuencia, no todas las FK fuente.
- cash_movements (business_id,cash_session_id,occurred_at_server,id) cubre FK simple por comercio/sesión, no la FK compuesta branch/register/session.
- fund_movements (business_id,fund_account_id,occurred_at_server,id) cubre FK (business_id,fund_account_id).

La reutilización exige verificar definición real del índice, orden, predicado y nulabilidad.

## 7. Restricciones de diseño

- No crear UNIQUE simple en acquisition_cost_allocations.expense_id: rompe el prorrateo legítimo.
- No indexar columnas de estado derivado inexistentes, como purchase_receipt_discrepancies.resolution_status.
- No crear un índice polimórfico para varias fuentes.
- No crear índices parciales que excluyan filas referenciantes de una FK no parcial.
- No confundir índice padre UNIQUE con índice hijo de soporte.
- No agregar FK inversas en componentes de cobro/pago para facilitar búsquedas de ledgers.
- La exclusión cash_movements/fund_movements es transversal: índices parciales por ledger no bastan; requiere lock compartido y validación transaccional/constraint trigger diferible.

## 8. Cierre

La matriz identifica las tuplas explícitas y las coberturas mínimas, y marca dónde debe extraerse la FK completa del diccionario antes de DDL. No significa que todos los índices estén creados ni que la definición física esté cerrada.

Pendientes:
1. Cotejar todas las tuplas marcadas como exactas contra cada definición completa de FK y ajustar el orden definitivo.
2. Cerrar moneda componente/pago (FK compuesta o constraint trigger diferible).
3. Cerrar tenant/sucursal/producto/unidad/cantidad entre recepción/devolución y ledgers de inventario/costo.
4. Definir fuentes externas tipadas para crédito de proveedor y costos capitalizables.
5. Elaborar manifiesto final de índices: nombre, tabla, columnas, orden, predicado, FK cubierta y justificación.
6. Validar con EXPLAIN (ANALYZE, BUFFERS) usando fixtures representativos y pruebas de borrado/restricción de padres, historial, saldos y colas.
7. Ejecutar pruebas PostgreSQL de concurrencia, doble fuente caja/fondos, idempotencia, rollback y RLS.

**Conclusión:** mejora la especificación documental, pero M06 sigue bloqueado. No se genera DDL, backend ni funcionalidades. El inventario permanece en 202 entidades.

## 9. Cotejo de precisión de tuplas FK

La matriz se complementa con `COTEJO_TUPLAS_FK_INDICES_COMPRAS_INVENTARIO_COSTOS_FONDOS_2026-12-18.md`. Ese documento separa las tuplas efectivamente enumeradas de las relaciones que siguen descritas en forma abreviada. No tratar las filas «tupla exacta» o «índices parciales separados» como manifiesto ejecutable hasta completar columnas, orden, nullability y CHECK/XOR en cada diccionario.

Confirmadas documentalmente, entre otras: `inventory_balances.last_movement_id`, `inventory_movements.reversal_of_movement_id`, `product_branch_cost_state.last_cost_event_id`, `product_cost_events.inventory_movement_id`, `supplier_payment_components.supplier_payment_id` y `supplier_credit_ledger.source_purchase_return_item_id`, según el cotejo citado. Las relaciones recepción/devolución hacia inventario/costo siguen necesitando validar sucursal/producto/unidad/cantidad mediante FK completa o constraint trigger diferible.

La matriz inicial es una guía de cobertura, no un manifiesto final de índices. M06 continúa bloqueado.

## 10. Índices hijos derivados del cierre FK de compras

El §24.6 de `DICCIONARIO_FISICO_COMPRAS_PROVEEDORES_RECEPCIONES.md` enumera prefijos de índices hijos para las relaciones de compras, recepción, diferencias, cierres y devoluciones. Esos prefijos son candidatos de soporte y deben cotejarse con las FK finales: no crear índices redundantes cuando una UNIQUE/índice existente cubra exactamente la tupla y todas las filas referenciables. El cierre sigue condicionado por las claves candidatas extendidas y la decisión final de la FK de diferencias. No es un manifiesto DDL cerrado.

## 7. Cotejo de claves maestras y consecuencias para índices — 18/12/2026

Claves padre verificadas documentalmente para las FK de compras:
- branches, business_memberships, suppliers, products y units_of_measure: (business_id,id).
- product_presentations: (business_id,product_id,id).

La FK a presentación debe usar el orden hijo (business_id,product_id,presentation_id). El índice hijo que la soporte debe comenzar exactamente por esas tres columnas y en ese orden; un índice con presentation_id antes de product_id no soporta esa FK.

La cadena de sucursal queda fijada mediante dos FK: purchase_receipt_discrepancies (business_id,branch_id,receipt_id) → purchase_receipts (business_id,branch_id,id), y purchase_receipt_discrepancy_events (business_id,branch_id,discrepancy_id) → purchase_receipt_discrepancies (business_id,branch_id,id). Por ello, los índices hijos requeridos son exactamente (business_id,branch_id,receipt_id) en diferencias y (business_id,branch_id,discrepancy_id) en eventos. La FK directa al detalle recibido exige además (business_id,receipt_id,receipt_item_id) en diferencias. Se elimina la referencia redundante a purchase_item_id de la diferencia; el renglón/producto se deriva del detalle.

Las claves padre UNIQUE (business_id,branch_id,id) se declaran en purchase_receipts y purchase_receipt_discrepancies. La recepción alternativa respecto de la compra sigue siendo válida: la igualdad que se impone es diferencia/recepción, no compra/recepción. El manifiesto de índices sigue abierto para el resto de las FK y los dominios de inventario/costos.



## 11. Índices y claves para la cadena de recepción/devolución — decisión 18/12/2026

Consultar el contrato completo [CIERRE_CADENA_RECEPCIONES_DEVOLUCIONES_INVENTARIO_COSTOS_2026-12-18.md](CIERRE_CADENA_RECEPCIONES_DEVOLUCIONES_INVENTARIO_COSTOS_2026-12-18.md). Se agregan como claves candidatas padre UNIQUE (business_id,id) en purchase_receipt_items y purchase_return_items; se mantienen las UNIQUE actuales de pertenencia a recepción/devolución.

Índices hijos a incorporar al manifiesto final: inventory_movements(business_id,purchase_receipt_item_id) y (business_id,purchase_return_item_id) con predicados IS NOT NULL; product_cost_events(business_id,purchase_receipt_item_id) y (business_id,purchase_return_item_id) con predicados IS NOT NULL; y (business_id,branch_id,product_id,inventory_movement_id) con inventory_movement_id IS NOT NULL. Las UNIQUE parciales anti-duplicación por fuente se cotejan separadamente. No se consideran índices definitivos hasta comprobar la FK exacta, el orden, nullability y predicado.

La sucursal/producto/unidad/cantidad se validan por constraint trigger diferible; no se intenta codificar cantidad firmada en una FK ni se crea UNIQUE sobre cantidades. Sigue pendiente el manifiesto completo y EXPLAIN.



## 12. Manifiesto exacto de índices para recepción/devolución — 18/12/2026

La sección anterior queda precisada por [MANIFIESTO_FK_INDICES_CADENA_RECEPCIONES_DEVOLUCIONES_INVENTARIO_COSTOS_2026-12-18.md](MANIFIESTO_FK_INDICES_CADENA_RECEPCIONES_DEVOLUCIONES_INVENTARIO_COSTOS_2026-12-18.md). Índices hijos exactos:

- inventory_movements UNIQUE (business_id,purchase_receipt_item_id) WHERE purchase_receipt_item_id IS NOT NULL.
- inventory_movements UNIQUE (business_id,purchase_return_item_id) WHERE purchase_return_item_id IS NOT NULL.
- product_cost_events UNIQUE (business_id,purchase_receipt_item_id) WHERE purchase_receipt_item_id IS NOT NULL.
- product_cost_events UNIQUE (business_id,purchase_return_item_id) WHERE purchase_return_item_id IS NOT NULL.
- product_cost_events INDEX (business_id,branch_id,product_id,inventory_movement_id) WHERE inventory_movement_id IS NOT NULL (no único; soporte de FK-PCE-IM).

Cada índice tiene las columnas de su FK en idéntico orden. Los cuatro índices UNIQUE parciales por fuente impiden doble efecto por detalle; el índice no único de inventory_movement_id solo soporta FK-PCE-IM y no impone unicidad global evento/movimiento. Claves candidatas padre requeridas: purchase_receipt_items(business_id,id) y purchase_return_items(business_id,id). No agregar base_unit_id a product_cost_events: su unidad es la unidad base del producto y se contrasta con detalle y movimiento mediante trigger diferible.

Este manifiesto es una especificación previa a DDL. M06 sigue bloqueado hasta generar y probar las migraciones y verificar EXPLAIN.
