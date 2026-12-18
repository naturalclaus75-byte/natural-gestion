# Revisión física relacional — compras, pagos y créditos de proveedor

**Fecha:** 18 de diciembre de 2026.  
**Estado:** revisión documental de cierre relacional del segundo dominio; no es DDL ni prueba PostgreSQL.  
**Fuentes:** diccionarios físicos de compras/proveedores, cajas/fondos, inventario/movimientos, catálogo/costos; matriz maestra, inventario RLS, matriz relacional, reglas operativas y modelo de datos.

## 1. Dictamen

El diccionario de compras ya distingue correctamente compra, recepción, devolución física, obligación, pago, aplicación y crédito. La revisión detecta cuatro puntos que deben cerrarse antes del DDL:

1. Faltan claves candidatas compuestas explícitas para garantizar que proveedor, compra, recepción, renglón, obligación y pago pertenecen a la misma cadena documental.
2. `supplier_payment_components` repite la relación circular componente↔movimiento que se detectó en cobros de clientes.
3. `payable_applications.application_source_type/application_source_id` y `supplier_credit_ledger.source_type/source_id/source_line_id` son referencias polimórficas libres; no tienen FK verificable por tipo.
4. `supplier_credit_ledger` registra `credit_applied` aunque la misma aplicación ya se registra en `payable_applications`; debe evitarse duplicar el asiento de aplicación o establecer un vínculo único explícito.

Se define abajo el contrato de claves y las correcciones documentales. No se amplía el catálogo de 193 entidades en esta etapa. Si posteriormente se requiere un documento interno tipado para notas de crédito de proveedor, deberá aprobarse e incorporarse formalmente en matriz e inventario RLS antes del DDL.

## 2. Claves candidatas requeridas

| Tabla padre | Clave candidata | Uso |
|---|---|---|
| `branches` | `(business_id,id)` | Sucursal tenant-safe |
| `suppliers` | `(business_id,id)` | Proveedor del comercio |
| `purchases` | `(business_id,branch_id,id)` | Compra y sucursal de origen |
| `purchases` | `(business_id,supplier_id,id)` | Compra y proveedor |
| `purchases` | `(business_id,branch_id,supplier_id,id)` | Cadena completa para obligación |
| `purchase_items` | `(business_id,purchase_id,id,product_id)` | Renglón, compra y producto |
| `purchase_receipts` | `(business_id,purchase_id,id)` | Recepción y compra, sucursal receptora independiente |
| `purchase_receipt_items` | `(business_id,receipt_id,id,purchase_item_id)` y `(business_id,purchase_id,id,purchase_item_id,product_id)` | Detalle, recepción, compra y renglón original |
| `purchase_receipt_discrepancies` | `(business_id,receipt_id,id,receipt_item_id,purchase_item_id)` | Diferencia de la línea exacta |
| `purchase_returns` | `(business_id,branch_id,id,purchase_id,supplier_id)`, `(business_id,purchase_id,id)` y `(business_id,supplier_id,id)` | Devolución, sucursal, compra y proveedor |
| `purchase_return_items` | `(business_id,return_id,id,purchase_receipt_item_id,purchase_item_id,product_id)` | Detalle físico y origen |
| `payables` | `(business_id,origin_branch_id,id,supplier_id,currency_code)` | Obligación y titular/moneda |
| `supplier_payments` | `(business_id,branch_id,id,supplier_id,currency_code)` | Pago y titular/moneda |
| `supplier_payment_components` | `(business_id,branch_id,id)` | Componente de pago y sucursal |
| `supplier_credit_ledger` | `(business_id,supplier_id,id,currency_code)` | Asiento y titular/moneda |
| `payable_applications` | `(business_id,supplier_id,id)` | Aplicación y proveedor |
| `cash_sessions` | `(business_id,branch_id,id)` | Sesión de la sucursal pagadora |
| `fund_accounts` | `(business_id,id,account_scope,branch_id)` o clave equivalente compatible con NULL | Cuenta y alcance |

Las claves con `branch_id` nullable requieren diseño específico: una FK compuesta con NULL no valida la igualdad de alcance. Para cuentas de fondos se debe usar una clave tipada para alcance comercio/sucursal o constraint trigger que valide `account_scope` y `branch_id` en conjunto.

## 3. Relaciones físicas por cadena documental

### 3.1 Compra y renglones

- `purchases(business_id,branch_id)` → sucursal.
- `purchases(business_id,supplier_id)` → proveedor.
- Membresías creadora/confirmadora/canceladora del mismo comercio.
- Unicidad del documento externo por proveedor/tipo/número solo cuando esos campos estén informados, con normalización estable y UNIQUE parcial.
- `purchase_items(business_id,purchase_id)` → compra; `(business_id,product_id)` → producto.
- Presentación debe pertenecer al producto de la misma línea: FK `(business_id,product_id,presentation_id)` a clave candidata de presentaciones. La unidad base también debe pertenecer al producto/unidad válida.
- La compra con `financial_effect=true` genera una obligación; con false no genera payable. No se permite crear dos obligaciones para la misma compra.

### 3.2 Recepciones y diferencias

Una recepción puede ejecutarse en sucursal distinta de la sucursal asignada a la compra, siempre dentro del mismo comercio y con permiso para esa sucursal. Por ello:
- `purchase_receipts(business_id,purchase_id)` → compra; clave candidata `(business_id,purchase_id,id)` para sus detalles.
- `purchase_receipts(business_id,branch_id)` → sucursal receptora.
- `purchase_receipt_items` incorpora `purchase_id UUID NOT NULL` redundante para integridad. FK `(business_id,purchase_id,receipt_id)` a `purchase_receipts(business_id,purchase_id,id)` y `(business_id,purchase_id,purchase_item_id,product_id)` a `purchase_items(business_id,purchase_id,id,product_id)` aseguran la cadena completa.
- `product_cost_events` y `inventory_movements` apuntan al detalle mediante sus FK tipadas; el detalle no guarda FK inversa a ninguno de los ledgers. La cantidad aceptada positiva exige ambos efectos en la misma transacción.
- La diferencia debe apuntar al detalle de recepción y al mismo renglón de compra. Las FK deben asegurar `receipt_id`, `receipt_item_id` y `purchase_item_id` como una cadena única.
- Las sumas aceptadas/rechazadas, acumulado recibido y cierres de cantidad pendiente requieren locks del renglón y validación transaccional.

### 3.3 Devolución a proveedor

- `purchase_returns(business_id,branch_id)` → sucursal desde la que se entrega la mercadería.
- `purchase_returns(business_id,supplier_id,purchase_id)` → `purchases(business_id,supplier_id,id)`; proveedor y compra coinciden. FK separadas a compra y proveedor no garantizan que sean el mismo proveedor.
- El detalle debe referenciar un renglón físico de recepción aceptada y el renglón de compra que le dio origen. La cadena debe demostrar que la recepción pertenece a la compra de la devolución, y que producto/proveedor coinciden.
- La sucursal de devolución puede diferir de la sucursal de compra/recepción si la mercadería fue trasladada; el movimiento de salida debe validar saldo físico disponible en la sucursal de despacho.
- La suma devuelta por detalle de recepción no supera lo aceptado, menos devoluciones previas netas de reversos. Requiere bloqueo por detalle y producto/sucursal.
- Despachar físicamente no crea crédito financiero. El reconocimiento de nota de crédito o reintegro del proveedor es otro hecho y exige referencia/evidencia externa.

### 3.4 Obligaciones y pagos

- `payables(business_id,origin_branch_id,supplier_id,purchase_id)` → `purchases(business_id,branch_id,supplier_id,id)`; misma compra, sucursal original y proveedor. Solo si compra tiene efecto financiero.
- `supplier_payments(business_id,branch_id,supplier_id)` → proveedor y sucursal pagadora.
- Una obligación por compra: UNIQUE `(business_id,purchase_id)`; el documento no financiero no crea obligación.
- El pago puede aplicarse a obligaciones del mismo proveedor en distintas sucursales; conservar sucursal pagadora y sucursal de origen de cada obligación.
- La moneda del pago, obligación, crédito y aplicación debe coincidir con la moneda funcional snapshot del comercio.

### 3.5 Componentes y ledgers de caja/fondos

**Dirección canónica:** los movimientos de caja/fondos referencian el componente de pago. El componente no guarda `cash_movement_id` ni `fund_movement_id`. Se mantienen `cash_session_id` y `fund_account_id` como selección de destino cuando corresponda.

- Componente → pago: `(business_id,branch_id,supplier_payment_id)` a pago de esa sucursal.
- Componente → medio habilitado: `(business_id,branch_id,payment_method_id)` a `branch_payment_methods`.
- Componente efectivo: requiere sesión de la misma sucursal; `fund_account_id` NULL.
- Componente bancario/electrónico: requiere cuenta de fondos válida; sesión NULL.
- Componente pendiente de liquidación: no genera movimiento confirmado hasta el evento correspondiente; el estado pendiente debe ser explícito.
- `cash_movements` y `fund_movements` referencian `supplier_payment_component_id`; cada ledger aplica UNIQUE parcial por componente.
- La transacción impide que un mismo componente genere ambos efectos y verifica que el medio, la cuenta, la sucursal y el tipo de movimiento sean compatibles.
- El movimiento de fondos derivado de un componente conserva la sucursal pagadora aunque la cuenta de fondos tenga alcance comercio; la cuenta puede ser global, pero el origen no se pierde.

### 3.6 Aplicaciones a obligaciones: eliminar polimorfismo libre

La forma actual `application_source_type + application_source_id` no permite una FK normal al pago o al crédito. Sustituirla por referencias tipadas:
- `supplier_payment_id UUID NULL`.
- `supplier_credit_entry_id UUID NULL`.
- CHECK exige exactamente una de las dos referencias y coherencia con `application_source_type` si se conserva como discriminador.
- FK de pago: `(business_id,source_branch_id,supplier_payment_id,supplier_id,currency_code)` → `supplier_payments(business_id,branch_id,id,supplier_id,currency_code)`.
- FK de crédito: `(business_id,supplier_id,supplier_credit_entry_id,currency_code)` → `supplier_credit_ledger(business_id,supplier_id,id,currency_code)`.
- FK de obligación: `(business_id,payable_origin_branch_id,payable_id,supplier_id,currency_code)` → `payables(business_id,origin_branch_id,id,supplier_id,currency_code)`.
- El proveedor debe ser el mismo en fuente y obligación. La moneda debe coincidir.
- `reversal_of_application_id` referencia aplicación original del mismo comercio/proveedor; no se permite revertir una reversión ni superar acumulativamente el importe original.
- La fuente y la obligación se bloquean en orden determinista. La suma aplicada no supera el saldo de obligación, pago ni crédito.

### 3.7 Ledger de créditos de proveedor: fuentes tipadas y no duplicación

La combinación actual `source_type/source_id/source_line_id` es polimórfica y no asegura integridad referencial. Reemplazarla por referencias tipadas:
- `source_supplier_payment_id UUID NULL` para anticipo/excedente; FK `(business_id,origin_branch_id,source_supplier_payment_id,supplier_id,currency_code)` → `supplier_payments(business_id,branch_id,id,supplier_id,currency_code)`.
- `source_purchase_return_id UUID NULL` y, si aplica por línea, `source_purchase_return_item_id UUID NULL` para crédito reconocido por devolución; FK `(business_id,supplier_id,source_purchase_return_id)` → `purchase_returns(business_id,supplier_id,id)`, con trigger para verificar que el detalle pertenece a esa devolución.
- `external_document_reference TEXT NULL` para nota de crédito o documento externo del proveedor; es referencia documental externa, no FK a una entidad interna.
- `reversal_of_entry_id UUID NULL` FK autorreferente tenant/proveedor/moneda.
- CHECK por `entry_type` define qué fuente es obligatoria y qué combinación está permitida. Ajuste manual exige actor, permiso, motivo y evidencia.

**No duplicar la aplicación:** `payable_applications` es el registro canónico de aplicación de pagos y créditos a obligaciones. Se elimina `credit_applied` de los tipos de `supplier_credit_ledger`; el saldo disponible se deriva de los créditos originados/reconocidos menos aplicaciones de crédito en `payable_applications`, reintegros y reversiones válidas. No crear un segundo asiento de aplicación en el ledger. La referencia de `payable_applications.supplier_credit_entry_id` identifica el crédito consumido.

Para `refund_received`, el evento del ledger registra el reconocimiento del reintegro y `fund_movements` apunta a ese asiento como fuente financiera; el ledger no guarda una FK inversa al movimiento. Un reintegro real debe tener movimiento de fondos confirmado y conciliable.

**Pendiente externo:** `credit_note_received` debe conservar referencia del documento del proveedor, fecha, importe, moneda y evidencia. Si se requiere ciclo de vida/validación documental más rico, se evaluará una entidad tipada en una revisión posterior; no se inventa ahora una tabla ni se agrega al inventario de 193 sin aprobación.

### 3.8 Costos de adquisición

- `acquisition_cost_allocations` referencia recepción y, opcionalmente, un detalle que pertenezca a esa recepción.
- `expense_id` referencia gasto del mismo comercio; `supplier_id` identifica proveedor relacionado si corresponde.
- UNIQUE por idempotency key; FK autorreferente para reversión.
- La suma de asignaciones no supera importe capitalizable de fuente y no puede repetirse la misma fuente/recepción/detalle.
- La asignación no crea un segundo pago ni movimiento de caja. La política de capitalización sigue pendiente; por defecto no capitalizar gastos automáticamente.

## 4. Restricciones declarativas frente a transaccionales

| Dominio | Declarativas | Transacción/trigger |
|---|---|---|
| Compra | FK tenant/proveedor/sucursal, UNIQUE número/idempotencia, CHECK importes/estados | total de renglones y creación de payable única |
| Renglón compra | FK compra/producto/presentación/unidad, cantidades positivas | ampliación autorizada y acumulado recibido/cerrado |
| Recepción | FK compra y sucursal receptora, UNIQUE número/idempotencia | cadena recepción-renglón, aceptado/rechazado y stock/costo |
| Diferencia | FK a recepción/detalle/renglón, idempotencia | resolución y cierre de cantidades |
| Devolución proveedor | FK a compra/proveedor/sucursal, UNIQUE número/idempotencia | cantidad devuelta ≤ recibida y disponible |
| Payable | UNIQUE por compra, FK a compra/proveedor/sucursal | solo compra financial_effect=true; saldo derivado |
| Pago proveedor | FK proveedor/sucursal, UNIQUE número/idempotencia | componentes suman total y efecto único |
| Aplicación | FK tipadas a pago/crédito/obligación y mismo proveedor/moneda | no sobreaplicar ni sobrerrevertir |
| Ledger proveedor | FK fuente tipada/self-FK, CHECK tipo/signo | saldo no negativo, reconocimiento y reversos |
| Costos adquisición | FK recepción/ítem/gasto/proveedor, idempotencia | asignación acumulada y política de capitalización |

## 5. Hallazgos y acciones

### C-01 — Cadena de recepción no demostrable con columnas actuales
El detalle de recepción no incluye `purchase_id`; por tanto, las FK separadas a recepción y renglón no prueban que ambos pertenecen a la misma compra. Acción propuesta: incorporar `purchase_id` redundante al detalle con dos FK compuestas, o constraint trigger diferible equivalente.

### C-02 — Pago componente ↔ movimiento circular
Los componentes contienen `cash_movement_id/fund_movement_id` y los ledgers contienen `supplier_payment_component_id`. Acción: eliminar referencias inversas del componente; el ledger apunta al componente.

### C-03 — Aplicación de fuente polimórfica
`application_source_id` no puede validar pago o crédito con FK ordinaria. Acción: columnas tipadas de fuente con CHECK XOR.

### C-04 — Ledger proveedor de fuente polimórfica
`source_type/source_id/source_line_id` no impone existencia ni titular. Acción: columnas tipadas y referencia externa textual/evidencial para documento externo.

### C-05 — Doble registro de aplicación de crédito
`credit_applied` en supplier_credit_ledger y payable_applications duplican el mismo consumo. Acción: payable_applications es fuente canónica; eliminar el tipo de evento duplicado.

### C-06 — Proveedor y compra no necesariamente coinciden
FK independientes no garantizan que la devolución, obligación y compra apunten al mismo proveedor. Acción: claves candidatas compuestas y FK que incluyan supplier_id.

## 6. Casos de aceptación

1. Compra con proveedor de otro comercio: rechazo.
2. Payable con proveedor o sucursal distintos de la compra: rechazo.
3. Recepción de sucursal alternativa autorizada: permitida; sucursal ajena: rechazo.
4. Detalle de recepción con renglón de otra compra: rechazo.
5. Diferencia con detalle de otra recepción/renglón: rechazo.
6. Recepción concurrente que excede cantidad pendiente: una transacción rechazada/reintentada; nunca exceso aceptado.
7. Devolución con proveedor distinto al de la compra: rechazo.
8. Devolución mayor a cantidad aceptada o disponible en sucursal: rechazo.
9. Pago a proveedor de otro comercio: rechazo.
10. Componente de pago en sucursal distinta a la del pago: rechazo.
11. Componente efectivo sin sesión válida o componente bancario sin cuenta válida: rechazo.
12. El mismo componente genera dos movimientos o uno en cada ledger: rechazo.
13. Aplicar pago/crédito de proveedor A a obligación de proveedor B: rechazo.
14. Aplicación supera pago, crédito u obligación: rechazo, incluso concurrentemente.
15. Reintentar pago, recepción, devolución o aplicación no duplica efectos.
16. Reutilizar idempotency key con payload distinto: conflicto.
17. Nota de crédito externa sin referencia/evidencia requerida: rechazo o revisión.
18. Aplicación de crédito reduce obligación una sola vez y el saldo de crédito se concilia.
19. Asignar un gasto de adquisición dos veces a la misma recepción: rechazo.
20. Reversión no modifica asiento original y no puede superar el importe/cantidad original.

## 7. Pendientes antes del DDL

1. Aprobar la incorporación de `purchase_id` redundante en `purchase_receipt_items` o elegir constraint trigger diferible.
2. Cerrar los tipos de fuente y CHECK exactos de `supplier_credit_ledger`, incluyendo documentos externos de crédito.
3. Cerrar el contrato de reversión de pagos, aplicaciones, devoluciones y créditos de proveedor.
4. Completar constraints de suma de componentes, recepción, devolución, aplicación y costo capitalizable.
5. Sincronizar cambios de columnas/claves con matriz maestra e inventario RLS si se aprueban nuevas columnas; no se propone nueva entidad en esta revisión.
6. Completar predicados RLS y pruebas de aislamiento/concurrencia en PostgreSQL.

## 8. Conclusión

La cadena de compras y proveedores puede quedar tenant-safe con FK compuestas y claves candidatas; sin embargo, la integridad de recepción exige relacionar explícitamente el detalle con la compra de su renglón. Las fuentes polimórficas de aplicaciones/créditos y la duplicación del evento de aplicación requieren corrección antes del DDL.

Esta revisión es documental. No se creó DDL, migración, tabla PostgreSQL, API ni código de aplicación. No se modificó Natural Claus.


## Reconciliación documental posterior — 18 de diciembre de 2026

La comparación con `DICCIONARIO_FISICO_COMPRAS_PROVEEDORES_RECEPCIONES.md` vigente en `main` permite marcar como **resueltos documentalmente** los siguientes hallazgos iniciales:

- `purchase_receipt_items` incorpora `purchase_id` redundante y FK compuestas para demostrar coincidencia entre recepción, compra y renglón original.
- `supplier_payment_components` no almacena `cash_movement_id/fund_movement_id`; los ledgers de caja/fondos conservan la referencia fuente unidireccional.
- `payable_applications` es el registro canónico de aplicaciones. `supplier_credit_ledger` no incluye `credit_applied` como segundo asiento.
- `supplier_credit_ledger` utiliza referencias tipadas a pagos y devoluciones, con CHECK por tipo; no define `source_type/source_id/source_line_id` polimórficos.

La resolución es documental, no SQL. Permanecen pendientes los tipos/check definitivos de fuentes externas, la reversión de pagos/aplicaciones/devoluciones/créditos, constraints agregadas de recepción/devolución/componentes/aplicaciones/costos, RLS ejecutable y pruebas de concurrencia. Esta nota actualiza el estado sin eliminar el registro histórico de los hallazgos.


## 5. Disparadores y aprobación de compras/pagos

Las compras, discrepancias de recepción, devoluciones a proveedor, cancelaciones con efectos y reversiones de pagos se rigen por [MATRIZ_DISPARADORES_APROBACIONES_POR_OPERACION.md](MATRIZ_DISPARADORES_APROBACIONES_POR_OPERACION.md). La evaluación utiliza importe final en moneda funcional snapshot, cantidad/unidad base, valor de inventario al costo snapshot y estado de recepción/obligación. La devolución física no crea por sí sola un crédito financiero.

La aprobación se vincula al documento de compra, devolución, recepción/discrepancia, pago o aplicación tipada correspondiente. No se agrega una referencia polimórfica como fuente de integridad ni se duplica la aplicación en `supplier_credit_ledger`. Una reversión aprobada sigue generando compensación y preserva el original.


## 9. Reconciliación con auditoría de cobertura — 18 de diciembre de 2026

La auditoría de cobertura del lote 4 (AUDITORIA_COBERTURA_COMPRAS_PROVEEDORES_RECEPCIONES_PAGOS_2026-12-18.md) confirma 18 entidades nominales en matriz maestra, inventario RLS, matriz relacional y diccionario físico. No se agregaron entidades.

Se actualiza el estado de los pendientes históricos de §7:
- El punto 1 queda **resuelto documentalmente**: `purchase_receipt_items.purchase_id` redundante y sus FK compuestas ya están especificados en el diccionario.
- El punto 2 queda **resuelto en su estructura principal**: las fuentes internas del ledger son tipadas y la aplicación no se duplica; siguen pendientes la validación/catálogo definitivo de documentos externos y los CHECK exhaustivos por tipo.
- El punto 3 queda **resuelto documentalmente** para reversión tipada de pagos en `CONTRATOS_TIPADOS_REVERSOS_VENTA_Y_PAGO_PROVEEDOR.md` y en §§27–29 del diccionario; falta cerrar validación cruzada final con cajas/fondos y pruebas.
- Los puntos 4–6 permanecen abiertos: constraints agregadas, predicados RLS ejecutables y pruebas PostgreSQL.

La auditoría también corrigió la referencia a un índice sobre `purchase_receipt_discrepancies.resolution_status`, campo que no existe porque el estado se deriva de eventos, y completó el cotejo físico de aprobaciones en resoluciones, cierres, devoluciones y pagos.

El lote está revisado documentalmente; no se declara completo para DDL ni implementación.
