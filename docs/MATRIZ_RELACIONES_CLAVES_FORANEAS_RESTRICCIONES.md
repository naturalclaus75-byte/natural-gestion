# Matriz integral de relaciones, claves foráneas y restricciones — NaturalGestion

**Fecha:** 17 de diciembre de 2026.  
**Estado:** especificación relacional de cierre documental; requiere revisión técnica antes del DDL.  
**Base auditada originalmente:** matriz maestra de 193 entidades; tras los seis anclajes tipados de reversión, la fuente de cobros iniciales y el historial de cumplimiento de venta documentados el 18/12/2026, el inventario llegó a 201 entidades; el lote 3 incorporó después una entidad de eventos de discrepancia de transferencias, por lo que el total vigente es 202.  
**Alcance:** PK/FK, unicidad, restricciones declarativas, invariantes transaccionales, concurrencia, idempotencia, borrado y cobertura de entidades.  
**No es:** SQL ejecutable, migración, prueba PostgreSQL ni aprobación del DDL.

## 1. Dictamen y criterio de lectura

Esta matriz transforma las relaciones descriptivas existentes en un contrato relacional verificable. Se adopta el principio de integridad por construcción: toda relación comercial debe demostrar que sus extremos pertenecen al mismo comercio y, cuando corresponda, a la misma sucursal o al mismo titular. La autorización de negocio sigue siendo adicional: una FK válida no concede permiso.

La auditoría cruzada integral confirmó inicialmente 193 entidades idénticas entre matriz maestra e inventario RLS. La etapa posterior de reversos incorporó seis entidades, la fuente de cobros iniciales una y el historial de cumplimiento una adicional, elevando ambos inventarios a 201; el lote 3 agregó una entidad adicional y el total vigente es 202; esta matriz cubre sus relaciones por dominios y registra las reglas comunes aplicables. **No se inventan columnas, PK ni nombres de constraints que los diccionarios aún no definieron.** Cuando una relación está descrita funcionalmente pero faltan sus columnas concretas, se identifica como cierre físico obligatorio antes del DDL.

### 1.1 Convenciones

- PK técnica UUID, salvo catálogos globales controlados.
- Toda tabla tenant-scoped debe exponer UNIQUE (business_id,id) cuando sea destino de una FK tenant-safe, aunque id sea PK globalmente única.
- Toda entidad de sucursal debe permitir comprobar UNIQUE (business_id,branch_id) en la sucursal y referenciarla mediante FK compuesta.
- FK tenant-safe: (business_id,parent_id) REFERENCES parent(business_id,id).
- FK de sucursal: validar conjuntamente business_id y branch_id; nunca validar sucursal únicamente por UUID.
- En relaciones que identifican documento y sucursal, asegurar que ambos pertenecen al mismo tenant y sucursal cuando la operación lo exige.
- Fechas de vigencia con intervalos semiabiertos [valid_from,valid_to). Evitar solapamientos cuando la regla exige exclusividad.
- Claves idempotentes con ámbito explícito según el origen del comando: UNIQUE (business_id,idempotency_key) cuando la clave es global al tenant; si la clave la genera cada dispositivo, UNIQUE (business_id,device_registration_id,idempotency_key). El ámbito debe ser uniforme en endpoint, almacenamiento y reintento.
- Timestamps de contabilización, autorización, vencimiento y corte se generan o validan en servidor.

### 1.2 Clases de integridad

| Clase | Mecanismo preferido | Ejemplos |
|---|---|---|
| Referencial | PK, UNIQUE y FK compuesta | tenant/sucursal, documento-renglón, pago-aplicación |
| Dominio | NOT NULL, CHECK, catálogo controlado | estados, importes, moneda, modo |
| Unicidad condicional | UNIQUE parcial | titular vigente, sesión abierta, promesa activa |
| Temporal | EXCLUDE sobre rangos o serialización | precios, políticas, períodos |
| Agregada | transacción, locks y/o constraint trigger diferible | sumas de componentes, cantidades, saldos |
| Histórica | append-only, permisos y compensaciones | ledgers, auditoría, eventos, snapshots |
| Autorización | servicio confiable + RLS | sucursal permitida, excepción de crédito |

## 2. Reglas relacionales globales

### 2.1 Aislamiento por comercio y sucursal

1. Toda FK desde una tabla T/B/H/X tenant-scoped hacia otra entidad del comercio incluye business_id.
2. No se aceptan FK solo por product_id, client_id, supplier_id, sale_id, purchase_id, payment_id o branch_id cuando ambos extremos son tenant-scoped.
3. Una entidad B valida que la sucursal pertenece al mismo business_id. En transferencias con origen y destino se validan dos referencias distintas a branches, ambas del mismo tenant, y origin_branch_id <> destination_branch_id.
4. Las entidades compartidas T (productos, clientes, proveedores, listas, medios de pago y Club) no se duplican por sucursal. Los hechos B conservan sucursal de origen/ejecución.
5. Una FK válida no reemplaza la validación de membresía activa, permiso, alcance, estado SaaS ni modalidad online/offline.
6. Para entidades G/H del plano SaaS, business_id es referencia contractual a businesses; no transforma la fila en tenant-owned ni habilita RLS directo. La lectura tenant se realiza mediante servicio/proyección autorizada.
7. No crear tenant ficticio para eventos globales, recuperación de cuenta o auditoría de plataforma.

### 2.2 Identidad y membresías

- business_memberships relaciona users con businesses; UNIQUE por (business_id,user_id). La fila es estable durante la vida del tenant: un reingreso posterior a revocación se procesa como transición explícita auditada de esa misma membresía, sin restaurar roles ni alcances anteriores. No crear una segunda fila que contradiga la unicidad.
- Toda relación a una membresía conserva business_id y, cuando corresponda, user_id para asegurar que la identidad coincide.
- membership_roles, membership_branch_scopes, membership_branches, invitaciones, titularidad y grupos de notificación referencian membresías del mismo comercio.
- role_permissions referencia un rol del mismo comercio y un permiso del catálogo global. El permiso global no lleva business_id.
- La autoridad de propietario deriva del período vigente de titularidad, no de un rol ordinario.
- Los grupos de notificación son destinatarios, no roles; no conceden permisos ni alcance de sucursal.

### 2.3 Referencias polimórficas

Quedan prohibidas referencias polimórficas sin integridad física. Para campos equivalentes a subject_type + subject_id, recipient_type + recipient_id o source_type + source_id:

- Preferir FK tipadas en columnas separadas y CHECK que permita exactamente una referencia.
- Si corresponde, usar tabla puente por tipo de destino.
- Si la referencia debe seguir siendo polimórfica, validar existencia, tenant, tipo y estado dentro de la misma transacción; incorporar trigger de integridad cuando sea viable.
- No confiar solo en validación de API ni en UUID opacos.
- Auditoría puede referenciar recursos dados de baja lógicamente; esa referencia no debe bloquear la conservación del evento.

Casos explícitos: destinatarios usuario/rol/grupo de alertas; sujeto de auditoría; origen de movimientos de caja/fondos; adjuntos/archivos; eventos de integración. security_alert_recipient_assignments requiere FK tipadas o tabla de asignación normalizada, siempre tenant-safe. audit_events debe distinguir recurso tenant y recurso de plataforma sin FK cruzada ni tenant ficticio.

## 3. Matriz de relaciones por dominio

Las relaciones siguientes son obligatorias a nivel lógico. Las columnas exactas que no estén publicadas en los diccionarios se deben cerrar en el diseño físico; no se presumen existentes.

### 3.1 Identidad, comercios y autorización

| Entidad hija | Padre(s) | Cardinalidad / restricción |
|---|---|---|
| branches | businesses | N:1; FK tenant; UNIQUE comercio+id y comercio+código |
| business_memberships | businesses, users | N:1 con ambos; UNIQUE comercio+usuario |
| roles | businesses | N:1; UNIQUE comercio+código |
| role_permissions | roles, permissions | N:M; PK compuesta comercio+rol+permiso |
| membership_roles | business_memberships, roles | N:M temporal; una asignación vigente equivalente |
| membership_branch_scopes | business_memberships | 1:1 por ámbito; all_branches o selected_branches |
| membership_branches | business_memberships, branches | N:M; mismo tenant; solo selected_branches |
| business_ownership_periods | businesses, users, business_memberships | historial; usuario coincide con membresía; un titular vigente |
| business_invitations | businesses, membresía invitante, usuario opcional | N:1; token_hash único e idempotencia tenant |
| business_invitation_roles | invitación, rol | N:M; mismo comercio; no asigna Propietario |
| business_invitation_branches | invitación, sucursal | N:M; mismo comercio; solo alcance selected |
| ownership_transfer_requests | comercio, titulares y membresías | una solicitud abierta por comercio; identidades distintas |
| role_permission_events | rol/permiso y actor | historial append-only tenant-safe |
| membership_scope_events | membresía y sucursal cuando aplica | historial append-only |
| business_settings | businesses | clave compuesta comercio+clave |
| branch_settings | branches | comercio+sucursal+clave |

users, permissions, auth_sessions y registered_devices son globales. business_recovery_cases, business_recovery_case_evidence, business_recovery_case_events y business_recovery_case_notifications pertenecen al plano de plataforma y no se exponen por RLS comercial. registered_devices referencia identidad global; business_device_registrations vincula luego el dispositivo a comercio y membresía.

**Declarativas:** email normalizado único; códigos de sucursal/rol por comercio; token_hash único; CHECK de estados/vigencias; UNIQUE parcial para titular vigente y solicitud abierta.

**Transaccionales:** onboarding crea comercio, sucursal principal, membresía y titularidad atómicamente. Transferencia bloquea comercio y período vigente, comprueba que el titular no cambió, cierra período anterior y abre el nuevo. La unicidad parcial evita dos titulares, pero no garantiza por sí sola que siempre exista uno. Proteger además la última membresía administrativa operativa.

**Cierre físico de identidad y gobierno:** consultar [REVISION_FISICA_RELACIONAL_IDENTIDAD_TENANCY_GOBIERNO.md](REVISION_FISICA_RELACIONAL_IDENTIDAD_TENANCY_GOBIERNO.md). Para titularidad, transferencias, sesiones, dispositivos y actores membership, las FK deben probar coincidencia entre tenant, membresía e identidad mediante claves compuestas; las restricciones de alcance requieren garantía transaccional; y la contradicción del ciclo de vida de membresías queda resuelta documentalmente como una fila estable por usuario/comercio con reingreso explícito y auditado. La vinculación durable issuer+subject queda pendiente de elegir proveedor de identidad.

### 3.2 Catálogo, unidades, precios y costos

| Entidad hija | Padre(s) | Cardinalidad / restricción |
|---|---|---|
| categories | comercio, categoría padre opcional | árbol tenant; sin ciclos; padre del mismo comercio |
| units_of_measure | comercio, unit_definitions opcional | unidad tenant basada en definición global compatible |
| unit_conversions | unidades origen/destino | N:1 por extremo; dimensión compatible y factor > 0 |
| products | comercio, categoría opcional, unidad base | maestro T; SKU/barcode únicos parciales por comercio |
| product_branch_settings | producto, sucursal | UNIQUE comercio+sucursal+producto |
| product_presentations | producto, unidad/conversión | factor positivo; código único por producto |
| price_lists | comercio | 1:N versiones |
| price_list_versions | lista | UNIQUE lista+versión; vigencias sin solapamiento |
| product_prices | versión, producto, presentación | UNIQUE combinación efectiva |
| branch_product_prices | sucursal, producto, presentación y lista aplicable | excepción B; mismo tenant; vigencia sin solapamiento |
| price_history | producto/precio/versión y actor | eventos append-only |
| branch_price_history | excepción de sucursal y actor | eventos append-only B |
| costing_policies | comercio | una política vigente; método común al comercio |
| costing_policy_history | política y actor/autorización | historial append-only, no retroactivo |
| product_branch_cost_state | sucursal, producto | proyección única por sucursal+producto |
| product_cost_events | producto, sucursal y fuente económica tipada, incluido `sale_reversal_items` | ledger append-only; idempotencia y secuencia; reversión apunta al evento original |
| negative_stock_cost_layers | producto, sucursal, evento de costo de salida | capas provisionales ordenadas |
| negative_stock_cost_regularizations | producto, sucursal y recepción/evento entrante | idempotencia única |
| negative_stock_cost_regularization_items | regularización, capa provisional | N:M; regularizado no supera pendiente |

FK de productos aseguran categoría y unidad base del mismo comercio. `unit_definitions` es global; `units_of_measure` es tenant. Versiones publicadas y snapshots de precio/costo son inmutables. Para precios por rango temporal usar EXCLUDE por lista/producto/presentación/alcance o serialización equivalente.

**Cierre de claves candidatas e índices del dominio:**
- Categorías raíz: UNIQUE parcial `(business_id,name_normalized)` con `parent_id IS NULL AND deleted_at IS NULL`. Categorías hijas: UNIQUE parcial `(business_id,parent_id,name_normalized)` con `parent_id IS NOT NULL AND deleted_at IS NULL`. No incluir `parent_id` en la clave del índice de raíces porque sus NULL no colisionan en UNIQUE ordinario.
- Conversiones: impedir intervalos solapados por comercio, unidad origen, unidad destino y rango semiabierto; las conversiones inversas/ciclos incompatibles se validan bajo bloqueo transaccional.
- Versiones publicadas: exclusión temporal por comercio/lista/rango de vigencia, o serialización demostrable al publicar; el índice de secuencia `(business_id,price_list_id,version_number)` no sustituye el control de solapamiento.
- `product_branch_cost_state.last_cost_event_id`: FK compuesta `(business_id,branch_id,product_id,last_cost_event_id)` a la clave candidata `product_cost_events(business_id,branch_id,product_id,id)`.
- `products.image_file_id`: FK tenant-safe a `stored_files(business_id,id)` queda condicionada a que el diccionario de archivos formalice esa clave candidata y el propietario tipado.
- `product_prices.currency_code`, `branch_product_prices.currency_code` y los historiales de precio deben referenciar el catálogo global de monedas. La coincidencia con la moneda funcional de `business_settings` se verifica al publicar, en la misma transacción.

**Transaccionales:** publicar versión completa y cerrar anterior atómicamente; impedir dos precios efectivos para mismo alcance e instante; aplicar excepción solo al producto/lista válidos; registrar costo y movimiento de inventario en una transacción; bloquear por producto+sucursal al recalcular promedio; regularizar capas negativas en orden sin recalcular ventas históricas.

### 3.3 Inventario, reservas y transferencias

| Entidad hija | Padre(s) | Cardinalidad / restricción |
|---|---|---|
| inventory_balances | sucursal, producto, último movimiento | PK tenant/sucursal/producto; FK compuesta al movimiento del mismo tenant/sucursal/producto |
| inventory_movements | sucursal, producto, fuente tipada, incluido `sale_reversal_items` | ledger append-only; secuencia e idempotencia; compensación enlaza movimiento `sale_issue` original |
| inventory_adjustments | sucursal, actor/autorización | UNIQUE tenant/id/sucursal para FK de renglones; 1:N renglones; confirmación genera movimientos |
| inventory_adjustment_items | ajuste, sucursal, producto, unidad y movimiento resultante | UNIQUE tenant/ajuste/producto y clave candidata tenant/sucursal/id/producto; detalle debe coincidir con sucursal del ajuste |
| stock_counts | sucursal | 1:N; número único por sucursal |
| stock_count_items | conteo, producto | UNIQUE conteo+producto |
| stock_reservations | sucursal, pedido/venta cuando corresponda | estado y expiración |
| stock_reservation_items | reserva, renglón de pedido, producto y sucursal | UNIQUE tenant/reserva/renglón de pedido; no UNIQUE por producto |
| stock_reservation_events | reserva y renglón | historial append-only idempotente |
| stock_transfers | sucursal origen, sucursal destino | FK separadas a ambas sucursales; UNIQUE tenant/id/origen/destino y claves candidatas para despachos/recepciones |
| stock_transfer_items | transferencia, producto, unidad base | UNIQUE tenant/transferencia/producto y clave candidata tenant/transferencia/id/producto/unidad |
| stock_transfer_dispatches | transferencia y sucursal origen | 1:N despachos idempotentes; clave candidata tenant/id/transferencia/origen |
| stock_transfer_dispatch_items | despacho, renglón, movimiento/costo origen | conserva transferencia/origen/producto/unidad; FK compuestas; UNIQUE tenant/sucursal/producto/id; acumulado ≤ autorizado |
| stock_transfer_receipts | transferencia y sucursal destino | 1:N recepciones parciales; clave candidata tenant/id/transferencia/destino |
| stock_transfer_receipt_items | recepción, renglón despachado y sucursal destino | conserva transferencia/destino/producto/unidad; FK compuestas; UNIQUE tenant/sucursal/producto/id; recibido acumulado ≤ despachado |
| stock_transfer_discrepancies | transferencia/renglón/despacho/recepción | hecho inmutable de detección; UNIQUE tenant/id |
| stock_transfer_discrepancy_events | discrepancia, actor y fuente tipada de resolución | ledger append-only; secuencia/idempotencia; resolución y compensación tenant-safe |
| stock_transfer_charges | transferencia | gasto separado de mercadería |
| stock_transfer_charge_allocations | cargo, productos/renglones | prorrateo suma al total asignado |

Transferencias tienen dos sucursales y una pertenencia comercial. Validar cada extremo por separado; una sola branch_id no representa origen y destino. La cabecera ofrece claves candidatas tenant-safe para ambos extremos; cada despacho referencia exclusivamente la sucursal origen y cada recepción la sucursal destino. Los detalles de despacho/recepción conservan transferencia, producto, unidad y sucursal para que movimientos y eventos de costo puedan referenciarlos con FK compuestas exactas. Despacho reduce origen y crea tránsito atómicamente; recepción parcial aumenta destino solo por cantidad aceptada. Diferencias no sobrescriben despacho. El costo transferido conserva costo contable de origen.

Las diferencias se separan en dos niveles: `stock_transfer_discrepancies` es el hecho inmutable detectado; `stock_transfer_discrepancy_events` es el ledger append-only de resoluciones, reaperturas y compensaciones. La proyección del estado se deriva de los eventos. La resolución debe vincular una fuente tipada compatible: recepción tardía, ajuste autorizado o despacho de transferencia inversa para devolución a origen; no se permite un `source_id` polimórfico.

**Claves candidatas obligatorias:**
- `inventory_movements`: UNIQUE `(business_id,branch_id,product_id,id)`; `inventory_balances.last_movement_id` referencia esa clave junto con tenant/sucursal/producto.
- `stock_transfers`: UNIQUE `(business_id,id,origin_branch_id,destination_branch_id)`, más claves candidatas `(business_id,id,origin_branch_id)` y `(business_id,id,destination_branch_id)` para documentos hijos.
- `stock_transfer_items`: UNIQUE `(business_id,transfer_id,id,product_id,base_unit_id)`.
- `stock_transfer_dispatches` y `stock_transfer_receipts`: claves candidatas que incluyen tenant, transferencia y sucursal efectiva.
- Los detalles de despacho/recepción declaran tenant, transferencia, sucursal, producto y unidad; UNIQUE `(business_id,branch_id,product_id,id)` para la FK desde el ledger de movimientos/costos.
- `stock_transfer_discrepancies`: UNIQUE `(business_id,transfer_id,id,transfer_item_id,product_id)`; despacho/recepción opcionales referencian detalles de la misma transferencia y renglón.
- `stock_transfer_discrepancy_events`: UNIQUE `(business_id,discrepancy_id,event_sequence)` y `(business_id,discrepancy_id,id)`; la FK a discrepancia incluye tenant, transferencia, renglón y producto, y la reversión referencia evento original dentro de la misma discrepancia.

**Transaccionales:** reserva no supera disponible; movimientos y saldos se actualizan juntos; ajustes publican solo al aprobarse; conteo no altera saldo hasta conciliación; recepción no supera despacho; no duplicar tránsito, stock ni costo; bloquear saldos/renglones y revalidar antes de confirmar.

### 3.4 Compras, proveedores y recepción

**Cierre relacional de segunda pasada:** consultar `REVISION_FISICA_RELACIONAL_COMPRAS_PAGOS_CREDITOS_PROVEEDOR.md`. Se detallan claves candidatas y FK para compra/proveedor, recepción/renglón, devolución/proveedor, obligación/pago y aplicación/crédito. Las fuentes de aplicaciones y del ledger proveedor deben ser tipadas; no se admite FK polimórfica libre. El detalle de recepción requiere una clave redundante de compra o constraint trigger para probar que recepción y renglón pertenecen a la misma compra.


| Entidad hija | Padre(s) | Cardinalidad / restricción |
|---|---|---|
| suppliers | comercio | agenda T |
| purchases | sucursal, proveedor | N:1; número único por sucursal |
| purchase_items | compra, producto, presentación/unidad snapshot | cantidad solicitada/recibida/pendiente |
| purchase_receipts | compra, sucursal | recepciones parciales; idempotencia |
| purchase_receipt_items | recepción, renglón compra, producto | presentada/aceptada/rechazada |
| purchase_receipt_discrepancies | recepción/renglón | discrepancia inmutable al confirmar |
| purchase_receipt_discrepancy_events | discrepancia, actor/resolución | append-only |
| purchase_item_closures | renglón compra, autorización | cierra pendiente sin stock/deuda |
| purchase_returns | compra, sucursal, proveedor | devolución parcial/total |
| purchase_return_items | devolución, renglón recibido | salida limitada a cantidad aceptada/disponible |
| payables | compra/documento financiero | obligación por documento según política |
| supplier_payments | proveedor, sucursal pagadora, componentes | pago independiente |
| sale_payment_components | venta, medio habilitado, caja/fondo | cobro inicial; fuente de caja/fondos, incluso sin cliente |
| supplier_payment_components | pago, medio, caja/fondo | suma = total |
| supplier_payment_reversals | pago original, proveedor, sucursal y moneda | total/parcial; acumulado no supera pago ni componentes |
| supplier_payment_reversal_components | reversión y componente original | importe por componente; fuente de reintegro de fondos |
| payable_applications | pago/crédito/reversión, obligación | N:M; aplicación/reversión ≤ disponible y saldo |
| supplier_credit_ledger | proveedor, pago/devolución/reversión/ajuste | ledger append-only |
| acquisition_cost_allocations | recepción, producto/renglón y gasto/flete | asignación trazable, sin doble capitalización |

Compra, recepción física, obligación, pago, aplicación y crédito son hechos distintos. Compra no aumenta stock; solo cantidad aceptada en recepción. Devolución reduce stock y genera tratamiento financiero sin borrar compra original. FK a proveedor/producto/compra conservan business_id; documentos B conservan sucursal.

**Auditoría de segundo nivel — 18/12/2026:** `AUDITORIA_CLAVES_CANDIDATAS_FK_E_INDICES_COMPRAS_2026-12-18.md` detectó que `supplier_payments` debe declarar UNIQUE `(business_id,branch_id,id)` para respaldar la FK de sus componentes; `purchase_return_items` debe declarar UNIQUE `(business_id,return_id,id)` para que `supplier_credit_ledger` pruebe la pertenencia de un detalle a su devolución; y la igualdad de moneda del componente con el pago requiere FK compuesta adicional o constraint trigger diferible. La coincidencia de sucursal/producto entre detalles de recepción/devolución y los ledgers de inventario/costo debe resolverse explícitamente mediante claves redundantes controladas o triggers diferibles, no con una FK incompleta. La misma auditoría exige un inventario de índices del lado hijo para cada FK; PostgreSQL no los crea automáticamente. Estas correcciones son documentales y no habilitan DDL.

**Transaccionales:** recibido + cerrado no supera solicitado; devolución no supera aceptado y disponible; pago/componentes atómicos; suma exacta; aplicación no supera pago/crédito ni obligación; excedente explícito en ledger; costos de adquisición asignados una sola vez.

### 3.5 Ventas, clientes, cobros y crédito

**Cierre relacional de primera pasada:** consultar `REVISION_FISICA_RELACIONAL_VENTAS_COBROS_CREDITOS.md`. Ese documento especifica claves candidatas y tuplas FK para venta/obligación, cobro/componente, aplicación de cobro, ledger de crédito, devoluciones, promesas y autorizaciones. En particular, las aplicaciones validan comercio, cliente y ambas sucursales; el ledger de crédito conserva un titular y sus fuentes se validan con FK compuestas y CHECK por tipo de evento.


| Entidad hija | Padre(s) | Cardinalidad / restricción |
|---|---|---|
| clients | comercio | ficha única T |
| sales | sucursal, cliente opcional/consumidor final y actor | documento B; número por sucursal e idempotencia |
| sale_items | venta, producto/presentación y snapshots | UNIQUE venta+número de renglón |
| sale_item_tax_snapshots | venta/renglón, regla/tasa versionada | N:1 por componente |
| sale_discount_allocations | venta y renglón | suma exacta al descuento de cabecera |
| receivables | venta, cliente | obligación única según venta |
| receivable_payments | cliente, sucursal receptora, actor | cobro independiente idempotente |
| payment_components | cobro, medio habilitado, caja/fondo | componentes suman cobro |
| receivable_applications | cobro posterior o componente inicial de venta, obligación, reversión | N:M; aplicaciones compensatorias append-only |
| customer_credit_ledger | cliente, origen, cancelación de venta, aplicación/reversión | ledger append-only consolidado |
| sale_returns | venta, cliente, sucursal de gestión | parcial/total |
| sale_reversals | venta confirmada, cliente, sucursal | cancelación integral pre-entrega, una confirmada por venta |
| sale_reversal_items | reversión, renglón original, producto y movimiento/costo originales | detalle completo; fuente de inventario/costo compensatorio |
| sale_reversal_refund_components | reversión, cobro inicial o aplicación posterior | distribución de reintegro; fuente de caja/fondos |
| sale_return_items | devolución, renglón vendido | acumulado ≤ cantidad válida vendida |
| sale_return_receipts | devolución, sucursal receptora | recepción física; solo usable ingresa stock |
| business_credit_policies | comercio | versiones y vigencia |
| client_credit_settings | comercio, cliente | override; NULL hereda |
| credit_policy_events | política/override y actor | append-only |
| credit_authorizations | venta, usuario autorizante | excepción puntual e idempotente |
| payment_promises | cliente | máximo una activa por comercio+cliente |
| payment_promise_receivables | promesa, obligación | mismo cliente/comercio; sin efecto financiero |
| payment_promise_events | promesa y actor | append-only |
| account_statement_exports | cliente, report_runs y report_exports opcional | snapshot; no duplica artefacto |

**Restricciones financieras críticas:**

- Venta y obligación se crean consistentemente; vínculo único por comercio/venta si la regla es una obligación por venta.
- Un cobro puede aplicarse a muchas obligaciones y una obligación recibir muchas aplicaciones. Pago y obligación deben ser del mismo comercio y cliente compatible.
- Recibir dinero afecta caja/fondos una sola vez; aplicar reduce deuda, pero no crea segundo movimiento financiero.
- Anticipos y créditos por devolución solo se aplican a compras futuras del mismo cliente/comercio. No hay reembolso, transferencia entre clientes ni salida de caja.
- Aplicación parcial no excede crédito disponible, pago no aplicado ni obligación pendiente. Bloquear origen y destino antes de recalcular.
- Devolución no excede cantidad vendida neta de devoluciones previas. Ingreso a stock depende de recepción física confirmada, que puede ocurrir en otra sucursal.
- Puntos se revierten en ledger Club separado; no mezclar con crédito monetario.
- Promesa no crea cobro ni reduce deuda; cumplimiento depende de pagos reales aplicados a obligaciones asociadas. UNIQUE parcial para promesa activa.

### 3.6 Cajas, fondos, arqueos y liquidaciones

**Cierre relacional de tercera pasada:** consultar `REVISION_FISICA_RELACIONAL_CAJAS_FONDOS_LIQUIDACIONES.md`. Los movimientos apuntan a sus fuentes tipadas; se eliminaron las FK inversas redundantes de componentes, ajustes de arqueo y ajustes de liquidación. Las transferencias parciales deben referenciar eventos/etapas, y el alcance business/branch de cuentas se valida con CHECK conjunto y FK.


**Regla de integración con componentes:** los ledgers de efectivo/fondos contienen la FK fuente hacia el componente financiero. No duplicar la relación con FK inversa en la tabla componente. Cada fuente debe tener unicidad parcial por ledger y una validación transaccional común que impida que el mismo componente produzca ambos efectos. Ver la revisión relacional de ventas y el diccionario físico de cajas.


| Entidad hija | Padre(s) | Cardinalidad / restricción |
|---|---|---|
| cash_registers | sucursal | código único por sucursal |
| cash_sessions | caja, sucursal y usuario apertura | histórico; una no finalizada por caja |
| cash_session_events | sesión | append-only |
| cash_session_closures | sesión | snapshot inmutable |
| cash_movements | caja/sesión, fuente financiera tipada, cobros iniciales y componentes de reintegro/reversión | ledger append-only; fuente no duplica efecto |
| cash_counts | sesión | número único por sesión |
| cash_count_items | arqueo, medio/denominación | detalle; no modifica saldo |
| cash_count_adjustments | arqueo, aprobación y movimiento publicado | un ajuste aprobado genera un movimiento |
| internal_cash_transfers | caja origen y caja destino | distintas; alcance compatible |
| internal_cash_transfer_events | transferencia | append-only despacho/recepción |
| payment_methods | comercio | catálogo T |
| branch_payment_methods | sucursal, medio | N:M; único sucursal+medio |
| fund_accounts | comercio y alcance sucursal/global | cuentas financieras |
| fund_movements | cuenta, fuente tipada, cobros iniciales y componentes de reintegro/reversión | ledger append-only separado de efectivo |
| fund_transfers | cuenta origen/destino | mismo comercio; cuentas distintas |
| cash_fund_transfers | caja, cuenta fondos y sucursal | transferencia por etapas |
| settlements | cuenta/operador | liquidación independiente |
| settlement_items | liquidación y componentes origen | no incluir componente dos veces |
| settlement_adjustments | liquidación | ajustes separados |
| expenses | comercio/sucursal, fuente y clasificación | fuente financiera única |
| expense_payments | gasto, sucursal pagadora | pagos parciales |
| expense_payment_components | pago, medio, caja/fondo | suma exacta |
| expense_allocations | gasto, sucursal(es) o costo | prorrateo documentado |

cash_movements y fund_movements son libros distintos. Cada efecto económico tiene una única fuente de efectivo o fondos; aplicar un pago a cuenta corriente no vuelve a registrar ingreso. Transferencias requieren débito/crédito vinculados y etapas explícitas cuando hay tránsito.

**Transaccionales:** apertura exclusiva online; índice único parcial para sesión abierta/no finalizada; cierre offline pendiente bloquea otra apertura; arqueo no cambia saldo; ajuste aprobado crea movimiento único; sumas exactas; transferencias no crean ni destruyen saldo; liquidación no equivale a acreditación bancaria.

**Control de índices y claves candidatas:** las claves únicas del padre deben coincidir exactamente en columnas y orden con cada FK. Los índices de la tabla hija se especifican por separado y se justifican con consultas/EXPLAIN; una UNIQUE del padre no cubre la búsqueda por FK del hijo. El detalle de los faltantes del lote 4 se encuentra en `AUDITORIA_CLAVES_CANDIDATAS_FK_E_INDICES_COMPRAS_2026-12-18.md`.

### 3.7 Costos, capas y regularizaciones

**Cierre relacional complementario:** consultar `REVISION_FISICA_RELACIONAL_INVENTARIO_TRANSFERENCIAS.md` y `REVISION_FISICA_RELACIONAL_COSTOS_Y_STOCK_NEGATIVO.md`. El ledger de inventario y los eventos de costo usan FK tipadas a detalles fuente; se eliminan FK inversas redundantes. Las capas de stock negativo y regularizaciones se vinculan por comercio/sucursal/producto y fuentes de recepción tipadas; restan aprobación de constraints agregadas y pruebas.

### 3.8 Club de beneficios

**Cierre relacional de quinta pasada:** consultar `REVISION_FISICA_RELACIONAL_CLUB_BENEFICIOS.md`. El diccionario Club incorpora claves candidatas, membresía/cliente, ledger y fuentes tipadas, lotes, consumos, canjes y expiraciones. Permanecen bloqueantes la restauración de lotes al revertir canjes y la partición de acreditaciones que compensan saldo negativo.


| Entidad hija | Padre(s) | Cardinalidad / restricción |
|---|---|---|
| loyalty_program_events | loyalty_programs | historial append-only de versiones |
| loyalty_memberships | clients | una membresía por cliente/comercio |
| loyalty_membership_events | membresía | historial append-only |
| loyalty_point_lots | membresía y evento acreditación | lotes con vencimiento fijo |
| loyalty_point_ledger | membresía, sucursal, venta y reversión tipada | ledger append-only; reversión enlaza asiento `sale_earn` original |
| loyalty_lot_consumptions | lote y débito ledger | FEFO; no consumir por encima del saldo |
| loyalty_rewards | programa/comercio | catálogo T |
| loyalty_redemptions | socio, recompensa y sucursal | canje online idempotente |
| loyalty_redemption_events | canje | append-only |
| loyalty_point_expiration_runs | comercio/ventana | reanudable y única por ventana |

El socio apunta a cliente del mismo comercio. El ledger es fuente autoritativa; lotes/consumos explican disponibilidad y FEFO. Reversión puede producir saldo negativo; acreditaciones futuras compensan primero esa deuda. Puntos no son crédito monetario. Canjes offline fuera de v1.

### 3.9 Pedidos, catálogo, entregas, producción y combos

| Entidad hija | Padre(s) | Cardinalidad / restricción |
|---|---|---|
| catalog_settings | comercio | PK/UNIQUE business_id; configuración única por tenant |
| catalog_products | catálogo, producto | UNIQUE (business_id,product_id); publicación explícita |
| catalog_product_media | publicación, stored_files | FK compuestas; archivo y propietario del mismo tenant |
| web_orders | comercio, sucursal opcional, cliente opcional | UNIQUE (business_id,idempotency_key); pedido no es venta; sucursal NULL solo hasta asignación |
| web_order_items | pedido, producto/presentación/unidad | UNIQUE pedido+line_number; snapshots inmutables |
| web_order_events | pedido, actor humano o servicio tipado | append-only; actor tenant-safe; idempotencia por evento |
| order_partial_proposals | pedido y renglón | versión/grupo de propuesta; unicidad por renglón y respuesta |
| order_deliveries | pedido, sucursal, responsable | 1:N; ordinal/idempotencia por pedido; sucursal de cumplimiento |
| order_delivery_items | entrega, renglón pedido | UNIQUE entrega+renglón; acumulado entregado ≤ aceptado |
| delivery_sales | entrega, venta | UNIQUE (business_id,delivery_id); FK tenant+sucursal |
| order_shipping_charges | pedido/entrega | snapshot de tarifa y regla/version |
| order_shipping_allocations | cargo, entrega/venta | UNIQUE de asignación; suma exacta y no duplicada bajo bloqueo |
| recipes | comercio | versiones inmutables; UNIQUE comercio+código+versión |
| recipe_items | receta versión, producto/unidad | FK tenant-safe; cantidades positivas y factor snapshot |
| production_orders | sucursal, receta versión, producto resultante | ejecución de una sucursal; idempotencia |
| production_consumptions | orden, ingrediente, movimiento inventario | FK compuestas; consumo y movimiento únicos |
| production_outputs | orden, producto, movimiento inventario | FK compuestas; salida y movimiento únicos |
| combos | comercio | versiones inmutables; UNIQUE comercio+código+versión |
| combo_items | combo versión, producto/presentación | FK tenant-safe; cantidades, unidad y orden |

**Contratos obligatorios:** pedido público y aceptación no generan venta/cobro/stock por sí solos; la sucursal opcional solo es admisible antes de asignación y no amplía visibilidad RLS. Las fuentes de reserva deben ser FK tipadas (pedido o venta) con CHECK de exclusión, nunca source_type/source_id sin integridad. Las reservas se confirman bajo bloqueo de saldo y no son movimientos físicos. Entrega y venta deben coincidir en tenant y sucursal; UNIQUE por entrega impide conversión duplicada. Las cantidades acumuladas de propuestas, reservas, entregas y asignaciones requieren validación agregada transaccional. Producción consume y genera stock/costo atómicamente en una sucursal; el ledger de inventario referencia detalles tipados sin circularidad de inserción.

**Pendientes bloqueantes:** definir el algoritmo de asignación del cargo de envío entre entregas parciales y decidir si el combo tiene stock como producto terminado o si descuenta sus componentes. Ver [REVISION_FISICA_RELACIONAL_PEDIDOS_RESERVAS_CATALOGO_ENTREGAS_PRODUCCION.md](REVISION_FISICA_RELACIONAL_PEDIDOS_RESERVAS_CATALOGO_ENTREGAS_PRODUCCION.md).

### 3.10 SaaS, archivos, informes, notificaciones, auditoría y sincronización

**Plano de control G/H/G/X:**
- subscription_plans es catálogo global único; no duplicar plans.
- subscriptions referencia businesses y subscription_plans; una vigente por comercio y períodos sin solapamiento.
- subscription_periods referencia suscripción y versión de plan; snapshot de precio, moneda, límites y fechas.
- subscription_invoices referencia suscripción/período; número documental único por emisor.
- subscription_payments registra pagos SaaS; subscription_payment_applications relaciona pago/factura. Suma aplicada ≤ pago y saldo factura.
- subscription_events append-only; subscription_notices registra intención/planificación; grants y jobs son operativos/idempotentes.
- subscription_retention_events append-only; jobs de retención/backups no duplican motor común.
- subscription_adjustments, si se habilitan, referencian contrato/documento afectado.

**Plano tenant X/T:**
- import_runs referencia stored_files; import_rows pertenece a un run.
- stored_files pertenece a comercio y tiene objeto privado, hash, versión y referencias auditables.
- report_runs referencia actor/membresía y sucursales autorizadas; report_exports referencia ejecución y archivo privado.
- account_statement_exports referencia cliente y ejecución/exportación común; es snapshot de negocio, no segundo archivo.
- notifications referencia evento de origen y destinatario; notification_deliveries registra intentos por canal.
- notification_preferences referencia usuario/membresía; notification_groups y notification_group_memberships validan integrantes del mismo comercio.
- business_device_registrations vincula dispositivo global con comercio, usuario/membresía y alcance autorizado.
- device_sync_cursors y sync_operations se vinculan al dispositivo registrado y tenant; sync_conflicts referencia operación y recurso.
- audit_events distingue H/T tenant y G/H plataforma.
- security_alerts referencia origen/regla y versión de política; eventos, etapas, asignaciones, ejecuciones y destinatarios forman cadena tenant-safe.

**Destinatarios de alertas:** security_alert_recipient_assignments debe soportar exactamente un destino usuario, rol o grupo. Preferir FK separadas (membership_id, role_id, notification_group_id) con CHECK de exclusividad y FK compuestas, o tres tablas hijas tipadas. No mantener recipient_id sin FK. Los snapshots de escalation_recipients referencian ejecución y conservan usuario/canal efectivos aunque la asignación cambie.

**Auditoría:** subject/resource de audit_events no puede ser FK polimórfica libre. Definir catálogo de tipos de recurso y validación por servicio/trigger, o referencias tipadas para recursos críticos. La retención append-only prevalece sobre cascadas.

## 4. Constraints, índices y reglas de borrado

### 4.1 Restricciones declarativas mínimas

- NOT NULL para tenant, sucursal, actor de confirmación, claves idempotentes, importes, moneda y fechas esenciales.
- CHECK para importes/cantidades positivas cuando no representen reversos; cantidades acumuladas no negativas; valid_to > valid_from; origen distinto de destino; estados permitidos; exclusividad de referencias tipadas.
- UNIQUE tenant-scoped para códigos, números, identificadores externos y claves idempotentes.
- UNIQUE parcial para sucursal principal activa, titular vigente, promesa activa, sesión no finalizada, invitación/transferencia abierta y asignación vigente.
- Índices en FK y filtros reales: (business_id,branch_id,created_at), referencias de documento, cliente/proveedor, estado+vencimiento y secuencia de ledger. Orden final requiere EXPLAIN.
- EXCLUDE con rangos temporales para vigencias de precios/políticas/períodos; donde no aplique, locks y validación serializable.
- FK compuestas tenant-safe en todo vínculo de dominio. FK diferibles solo para dependencias circulares justificadas; no sustituyen integridad.
- Restricciones de sumas entre filas mediante función/trigger diferible o procedimiento transaccional; CHECK de fila no valida suma de hijos.

### 4.2 Política ON DELETE / ON UPDATE

| Tipo de relación | Política por defecto |
|---|---|
| Identidad, comercio, sucursal, cliente, proveedor, producto, rol y configuración con historia | RESTRICT; baja lógica |
| Documento confirmado y renglones/snapshots | RESTRICT; sin cascada destructiva |
| Ledger, auditoría, eventos, aplicaciones y reversos | RESTRICT; append-only |
| Borradores sin efecto y staging temporal | CASCADE solo si retención permite borrado físico |
| Archivos | RESTRICT mientras exista referencia; borrado controlado tras revisar retención |
| Catálogos globales referenciados | RESTRICT; despublicar/versionar |
| Suscripción/plano SaaS | RESTRICT; conservar historia contractual/legal |
| Puentes vigentes (roles, sucursales, grupos) | revocación lógica y evento histórico |

PK no se actualizan. business_id/branch_id de hechos confirmados son inmutables. No propagar ON UPDATE CASCADE en identificadores de negocio.

### 4.3 Cierre relacional de ventas y cobros

La primera revisión de dominio queda documentada en `REVISION_FISICA_RELACIONAL_VENTAS_COBROS_CREDITOS.md`. Sus claves candidatas y FK compuestas complementan las reglas generales de esta matriz. Se debe conservar la distinción entre constraints declarativas (pertenencia tenant/cliente/sucursal) e invariantes agregadas (sumas, sobreaplicación, acumulados de devolución y doble efecto caja/fondos).

## 5. Invariantes transaccionales y concurrencia

| Operación | Bloqueo/serialización mínima | Condición de confirmación |
|---|---|---|
| Alta de comercio | transacción onboarding | comercio, sucursal principal, membresía y titularidad completos |
| Transferencia titularidad | businesses + período vigente | compare-and-swap; cierre/apertura atómicos |
| Publicación precios | lista/producto/alcance | sin solapamiento; versión completa e inmutable |
| Promedio ponderado | producto+sucursal y cursor | orden de costo; recepción y stock atómicos |
| Regularización stock negativo | capas FIFO + recepción | cada unidad regularizada una vez |
| Reserva stock | saldo producto+sucursal | reservado ≤ disponible |
| Ajuste/conteo | conteo + saldo | solo aprobación publica movimiento |
| Transferencia stock | transferencia+renglones+saldos | despacho, tránsito y recepción sin duplicación |
| Recepción compra | renglón compra+saldo+cost state | aceptado ≤ solicitado pendiente; stock/costo atómicos |
| Devolución proveedor/cliente | renglón original+acumulado | acumulado ≤ cantidad elegible |
| Aplicación pago/crédito | pago/ledger y obligación | aplicación ≤ disponible de ambos extremos |
| Componentes multimedio | cabecera y componentes | suma exacta = total; efecto único |
| Caja | caja/sesión | una sesión no finalizada; cierre procesado antes de reabrir |
| Arqueo | sesión y snapshot saldo | conteo no cambia saldo; ajuste aprobado crea movimiento |
| Transferencia fondos | origen y destino | débito/crédito vinculados; tránsito explícito |
| Canje Club | membresía, lotes FEFO y ledger | saldo suficiente; lote no consumido dos veces |
| Vencimiento Club | lote y ventana | cada lote expira una vez |
| Promesa pago | cliente y promesa activa | una activa; cumplimiento con pagos reales aplicados |
| Entrega→venta | entrega | UNIQUE entrega; conversión idempotente |
| Producción | orden, stock componentes y producto final | consumo/salida atómicos misma sucursal |
| Sync offline | tenant+dispositivo+idempotency key+recurso | respuesta repetible; no última escritura gana |
| Exportación | ejecución, archivo y permiso vigente | descarga reautorizada; artefacto privado |
| Alertas/escalamiento | alerta+etapa+ordinal+canal | ejecución única; destinatarios snapshot |

### 5.1 Orden de locks

Definir orden global estable para evitar deadlocks. Propuesta: (1) comercio/contrato si afecta habilitación; (2) documentos raíz ordenados por UUID; (3) sucursal/caja; (4) producto/saldo ordenado por UUID; (5) ledgers/lotes; (6) aplicaciones/detalles. Si una operación afecta varias filas del mismo tipo, bloquearlas en orden determinista. Implementación debe documentar excepciones y reintentos ante deadlock/serialization failure.

### 5.2 Idempotencia

Cada comando reintentable tiene clave idempotente validada por tenant/dispositivo/operación. La entidad que recibe la clave conserva ámbito, tipo/versión de comando, actor/dispositivo, hash del payload canónico, estado, resultado y timestamps. Repetición con mismo ámbito+clave+payload devuelve resultado previo; misma clave con payload distinto produce conflicto explícito. No se crea segundo movimiento, pago, aplicación, despacho, canje, crédito, notificación ni exportación. Retención de claves ≥ ventana máxima de reintentos offline; los hechos financieros conservan además unicidad permanente.

### 5.3 Append-only y reversión

No se permite UPDATE/DELETE ordinario en inventory_movements, product_cost_events, ledgers de crédito/puntos, cash_movements, fund_movements, aplicaciones contabilizadas, eventos de titularidad, eventos de promesas, auditoría ni eventos históricos. Cambios de estado operativos generan evento. Reversión agrega movimiento compensatorio vinculado al original; nunca altera el original.

## 6. Proyecciones y reconciliación

Son proyecciones, no fuentes históricas autónomas:
- inventory_balances se reconstruye desde inventory_movements más reservas/eventos válidos.
- product_branch_cost_state se reconstruye desde política y product_cost_events, incluidas regularizaciones.
- Saldos de cuentas corrientes se reconstruyen desde obligaciones, pagos, aplicaciones y ledgers de crédito.
- Saldos de caja/fondos se reconstruyen desde sus ledgers y transferencias.
- Saldo Club se reconstruye desde loyalty_point_ledger, lotes y consumos.
- Estados de promesas/alertas/transferencias se derivan de eventos y transiciones válidas.
- Informes/exportaciones conservan corte y parámetros; no son fuente financiera.
- Suscripción se determina desde plano de control SaaS; proyección tenant no es autoritativa.

Cada proyección define clave natural, fuente, algoritmo/versionado, cursor, reconstrucción total, reconciliación incremental, tolerancia y alerta ante diferencias. Reparar proyección no reescribe ledgers ni documentos históricos.

## 7. Retención, borrado y restauración

1. No usar ON DELETE CASCADE desde comercios, sucursales, clientes, productos, documentos o suscripciones hacia hechos históricos.
2. Comercios/sucursales/clientes/proveedores/productos se desactivan o dan de baja lógicamente.
3. Documentos, pagos, aplicaciones, ledgers, auditoría y snapshots confirmados se conservan; correcciones por compensación.
4. Archivos privados tenant-scoped; objeto solo se elimina tras comprobar ausencia de referencias y vencimiento de retención.
5. Restauración tenant-level preserva FK, secuencias, idempotencia y referencias al plano de control; no reactiva permisos/suscripciones revocados.
6. Auditoría mantiene retención indefinida funcional, pendiente de compatibilización jurídica. Archivos, payloads técnicos y staging tienen retenciones separadas.
7. Retención SaaS de 90 días no autoriza borrar documentos/auditoría con obligación legal o contractual.

## 8. Riesgos priorizados

| Riesgo | Nivel | Control |
|---|---|---|
| FK solo UUID permiten cruces tenant | Crítico | FK compuestas y pruebas cruzadas |
| FK sucursal no valida tenant | Crítico | claves candidatas y FK compuestas |
| Aplicaciones sobrepasan pagos/créditos/deudas | Crítico | locks, unicidad, cálculo transaccional y concurrencia |
| Doble efecto caja/fondos | Crítico | fuente tipada única y conciliación |
| Recepciones/devoluciones/transferencias duplican stock | Crítico | acumulados bloqueados e idempotencia |
| Canje consume lotes dos veces | Alto | locks FEFO, ledger único y replay |
| Referencias polimórficas inválidas | Alto | FK tipadas/tabla puente |
| Estados históricos mutables | Alto | append-only y compensaciones |
| Proyección diverge del ledger | Alto | reconciliación y reconstrucción |
| RLS no refleja alcance | Crítico | pruebas separadas de integridad y autorización |
| Jobs/notificaciones duplicados | Alto | idempotencia por evento/destinatario/canal |
| Restauración reactiva permisos revocados | Crítico | reconciliación con plano de control |

## 9. Casos de aceptación relacional mínimos

Antes de aprobar DDL deben existir pruebas automatizadas para:

1. Rechazar venta con producto/cliente de otro comercio.
2. Rechazar movimiento con sucursal de otro comercio.
3. Rechazar transferencia con origen/destino ajeno o iguales.
4. Rechazar aplicación que cruza cliente, comercio, moneda funcional o titular de crédito.
5. Rechazar sobreaplicación concurrente del mismo pago, crédito u obligación.
6. Rechazar suma de componentes inferior/superior al total.
7. Rechazar recepción, devolución o despacho duplicado o acumulado superior al origen.
8. Rechazar dos sesiones abiertas concurrentes para una caja.
9. Rechazar doble consumo de lote Club y doble expiración.
10. Rechazar dos titularidades vigentes y transferencia con titular saliente obsoleto.
11. Rechazar destinatario de alerta con más de un tipo o destino ajeno.
12. Rechazar descarga por usuario sin permiso vigente o con sucursal revocada.
13. Repetir comando offline y obtener mismo resultado sin duplicar hechos.
14. Reutilizar clave idempotente con payload distinto y obtener conflicto.
15. Verificar que rol runtime no pueda UPDATE/DELETE de ledgers ni omitir RLS.
16. Restaurar tenant de prueba sin modificar datos, suscripciones o permisos de otro comercio.

## 10. Pendientes estructurales antes del DDL

- Inventario columna por columna de FK, con columna hija, clave candidata padre, tipo y nulabilidad.
- PK/UNIQUE completas para entidades cuyo diccionario solo declara id sin clave candidata tenant-safe.
- Referencias tipadas definitivas para alertas, auditoría, caja/fondos, archivos y fuentes de ledgers.
- Claves compuestas para operaciones entre sucursales: transferencias, pagos/aplicaciones, devoluciones recibidas en otra sucursal, fondos y liquidaciones.
- Clave exacta de cliente compatible en receivable_applications, customer_credit_ledger, promesas y devoluciones.
- Claves exactas de proveedor/obligación/crédito en payable_applications y supplier_credit_ledger.
- Moneda funcional y escala monetaria en documentos/componentes.
- Fórmulas/constraints diferibles para componentes, descuentos por mayores restos, impuestos y prorrateos.
- Secuencia monotónica por producto/sucursal y por ledger.
- Contrato físico de sync_operations: payload versionado, respuesta, estado terminal, secuencia y conflicto.
- Retención de claves idempotentes, payloads offline y archivos.
- Algoritmos/claves de reconciliación de proyecciones.
- Índices según consultas reales y EXPLAIN.
- Predicados RLS SQL por operación y rol runtime, separados de FK/constraints.
- Pruebas de concurrencia, aislamiento, deadlocks, reintentos y recuperación.

No se crea una tabla o columna nueva solo para resolver un vacío sin revisar diccionario y matriz maestra. Si se requiere tabla puente tipada, registrarla en matriz de entidades, inventario RLS y diccionario antes del DDL.

## 11. Cobertura documental

La cobertura se basa en las 202 entidades vigentes de la matriz maestra y sus perfiles RLS. Las familias cubiertas son:

- Identidad/tenant: users, businesses, branches, business_memberships, roles, permissions, role_permissions, membership_roles, membership_branch_scopes, membership_branches, business_ownership_periods, business_invitations, business_invitation_roles, business_invitation_branches, ownership_transfer_requests, business_recovery_cases/evidence/events/notifications, auth_sessions, registered_devices, role_permission_events, membership_scope_events, business_settings y branch_settings.
- Catálogo/costos: categories, unit_definitions, units_of_measure, unit_conversions, products, product_branch_settings, product_presentations, price_lists, price_list_versions, product_prices, branch_product_prices, price_history, branch_price_history, costing_policies, costing_policy_history, product_branch_cost_state, product_cost_events, negative_stock_cost_layers, negative_stock_cost_regularizations e items.
- Inventario: inventory_balances, inventory_movements, inventory_adjustments/items, stock_counts/items, stock_reservations/items/events, stock_transfers/items, stock_transfer_dispatches/items, stock_transfer_receipts/items, stock_transfer_discrepancies, stock_transfer_charges y allocations.
- Compras/ventas/cuentas: suppliers, purchases/items, purchase_receipts/items, discrepancies/events, purchase_item_closures, purchase_returns/items, clients, sales/items, sale_payment_components, sale_fulfillment_events, sale_returns/items, sale_reversals/items/refund_components, receivable_adjustments, sale_item_tax_snapshots, sale_discount_allocations, sale_return_receipts, business_credit_policies, client_credit_settings, credit_policy_events, credit_authorizations, payment_promises/receivables/events, account_statement_exports, receivables, receivable_payments, payment_components, receivable_applications, customer_credit_ledger, payables, supplier_payments/components, supplier_payment_reversals/components, payable_applications, supplier_credit_ledger, expenses, expense_payments, expense_allocations y acquisition_cost_allocations.
- Caja/fondos: cash_registers, cash_sessions/events/closures, cash_movements, cash_counts/items, cash_count_adjustments, internal_cash_transfers/events, payment_methods, branch_payment_methods, fund_accounts/movements, fund_transfers, cash_fund_transfers, settlements/items/adjustments y expense_payment_components.
- Club: loyalty_programs/events, loyalty_memberships/events, loyalty_point_lots, loyalty_point_ledger, loyalty_lot_consumptions, loyalty_rewards, loyalty_redemptions/events y loyalty_point_expiration_runs.
- Catálogo público/producción: catalog_settings, catalog_products/media, web_orders/items/events, order_partial_proposals, order_deliveries/items, delivery_sales, order_shipping_charges/allocations, recipes/items, production_orders/consumptions/outputs, combos y combo_items.
- Plataforma/operación: subscription_plans, subscriptions, subscription_periods, subscription_invoices, subscription_payments, subscription_payment_applications, subscription_events, subscription_notices, subscription_access_grants, subscription_retention_jobs/events, subscription_adjustments, subscription_backup_jobs, import_runs/rows, stored_files, report_runs/exports, notifications, notification_preferences/groups/group_memberships/deliveries, business_device_registrations, device_sync_cursors, sync_operations/conflicts, audit_events, security_alerts/events/policies/policy_versions/escalation_stages/recipient_assignments/escalation_runs/escalation_recipients/configuration_incidents/preventions/prevention_events.

**Fuentes contrastadas:** AUDITORIA_CRUZADA_INTEGRAL_MODELO_POSTGRESQL.md, MATRIZ_ENTIDADES_POSTGRESQL.md, INVENTARIO_FISICO_Y_PERFILES_RLS.md, MODELO_DE_DATOS.md, MATRIZ_ROLES_PERMISOS.md, MATRIZ_POLITICAS_RLS.md, REGLAS_OPERATIVAS.md, ARQUITECTURA.md, SEGURIDAD_AUTENTICACION_SESIONES_RLS.md y los diccionarios físicos de identidad/gobierno, catálogo/costos, inventario, compras, ventas/cobros, cajas/fondos, Club, informes, auditoría/alertas y suscripciones SaaS.

## 12. Dictamen

La documentación permite establecer patrones de integridad tenant-safe y reglas críticas por dominio, pero aún no contiene todas las columnas FK ni claves candidatas necesarias para traducir cada relación a SQL sin decisiones adicionales. La etapa queda **avanzada documentalmente, no cerrada para DDL**.

El siguiente paso es una revisión columna por columna de los diccionarios físicos, empezando por ventas/cobros/créditos, compras/pagos, cajas/fondos, inventario/transferencias y Club; completar claves candidatas y referencias tipadas; sincronizar matriz e inventario RLS; y luego preparar constraints/migraciones. Solo después corresponde escribir y probar SQL en una base de pruebas.

No se creó DDL, backend, API, aplicación web/Android ni base de datos. No se modificó Natural Claus.


## 13. Revisión física de identidad y gobierno

La revisión específica de identidad, tenancy y gobierno documenta claves candidatas, FK tenant-safe, correspondencia usuario-membresía, ciclo de vida de membresías, titularidad, transferencias, invitaciones, sesiones, dispositivos, recuperación y RLS. Sus hallazgos ID-01 a ID-12 y pendientes bloqueantes se consideran parte de esta matriz antes del DDL. Esa revisión no agrega entidades propias; el inventario global vigente es de 202. Documento: [REVISION_FISICA_RELACIONAL_IDENTIDAD_TENANCY_GOBIERNO.md](REVISION_FISICA_RELACIONAL_IDENTIDAD_TENANCY_GOBIERNO.md).


## 14. Revisión física de suscripciones SaaS, facturación y continuidad

La revisión [REVISION_FISICA_RELACIONAL_SUSCRIPCIONES_FACTURACION_CONTINUIDAD.md](REVISION_FISICA_RELACIONAL_SUSCRIPCIONES_FACTURACION_CONTINUIDAD.md) cierra documentalmente las relaciones del plano de control. Se consideran obligatorios los siguientes contratos:

- `subscription_plans`: clave única por código y versión; una versión publicada es inmutable y cada período referencia la versión contratada.
- `subscriptions`: FK contractual a businesses; UNIQUE parcial por comercio para todos los estados no finalizados, no solo `active`.
- `subscription_periods`: FK compuesta a suscripción/comercio; intervalos semiabiertos sin solapamiento por comercio, incluso entre distintas suscripciones.
- `subscription_invoices`: FK compuesta a período, contrato y comercio; numeración única por emisor/serie/tipo/número; una factura base por período.
- `subscription_payments`: referencia externa única por proveedor/cuenta/ambiente; idempotencia y conciliación verificada.
- `subscription_payment_applications`: FK compuestas a pago y factura del mismo comercio; moneda compatible; importes positivos; sumas controladas con locks y validación transaccional.
- `subscription_events`: historial append-only, actor/principal tipado, secuencia e idempotencia; actualización de estado y evento en una transacción.
- `subscription_notices`: deduplicación por evento/tenant/tipo/destinatario/versión; notificaciones materializadas en X/T y entregas por canal sin duplicar estado de proveedor.
- `subscription_access_grants`: FK tenant-safe a dispositivo registrado, secuencia, firma y expiración ≤72 h.
- `subscription_retention_jobs/events`: claim/lease, exclusión de ejecuciones activas, lotes idempotentes y eventos append-only.
- `subscription_backup_jobs`: reutilizar motor de jobs de infraestructura si existe; no duplicarlo.

El plano G/H y G/X de plataforma no recibe RLS tenant genérica ni se expone directamente al runtime comercial. La proyección tenant es solo lectura y se obtiene mediante API/servicio autorizado. Los pagos SaaS no se registran en cajas, fondos, cuentas corrientes ni ledgers de comercios.

**Invariante crítico de continuidad:** el estado contractual, suspensión, cancelación y revocaciones provienen del plano de control independiente. Restaurar datos de un tenant no puede reactivar un contrato, membresía, permiso, dispositivo o grant revocado. La restauración se realiza en staging aislado, valida referencias y archivos y luego reconcilia el estado de control.

**Límite probatorio offline:** el reloj local, una firma del grant y una secuencia local no demuestran por sí solos tiempo absoluto. Si no existe evidencia temporal confiable que ubique una operación antes de la suspensión efectiva, debe quedar en revisión y no confirmarse automáticamente.

Los hallazgos SaaS-01 a SaaS-16, casos de aceptación y pendientes de arquitectura quedan registrados en el documento específico. La revisión SaaS original no creó DDL ni agregó entidades en su alcance; el inventario global vigente posterior es de 202 entidades.

## 15. Revisión física de auditoría, seguridad, alertas y notificaciones

La revisión [`REVISION_FISICA_RELACIONAL_AUDITORIA_SEGURIDAD_ALERTAS_NOTIFICACIONES.md`](`REVISION_FISICA_RELACIONAL_AUDITORIA_SEGURIDAD_ALERTAS_NOTIFICACIONES.md`) complementa la matriz con los hallazgos AUD-01 a AUD-18. Antes del DDL son obligatorios:

- Ámbitos excluyentes H/T y G/H de `audit_events`, claves tenant-safe y secuencia independiente/monotónica.
- Actores humanos y de servicio tipados; correspondencia usuario-membresía-comercio y principal de servicio registrado.
- Idempotencia de auditoría y referencias de recurso no polimórficas cuando se requiera integridad.
- FK compuestas alerta-historial-política-versión-etapa-ejecución-destinatario, siempre dentro del mismo tenant.
- Destinos de asignación tipados (usuario/membresía, rol o grupo), con exactamente uno; grupos no conceden permisos.
- Unicidad de ejecuciones por ordinal y de destinatarios/notificaciones/entregas por usuario y canal; claim/lease para workers.
- Proyección de alerta e historial atómicos; estados de entrega independientes de atención.
- Reutilización de `notifications`/`notification_deliveries` y de `report_runs`/`report_exports`; no duplicar colas ni exportaciones.

En la revisión de ese dominio no se agregaron entidades; el inventario global vigente es de 202. Las columnas, claves candidatas, constraints y predicados RLS siguen pendientes de aprobación antes de SQL ejecutable.

## 16. Cierre relacional de archivos, informes y exportaciones

La revisión [REVISION_FISICA_RELACIONAL_ARCHIVOS_INFORMES_EXPORTACIONES.md](REVISION_FISICA_RELACIONAL_ARCHIVOS_INFORMES_EXPORTACIONES.md) precisa las relaciones antes del DDL:

- `stored_files`: UNIQUE `(business_id,id)); unicidad del objeto físico por proveedor/bucket/key/versión. La referencia de propietario debe ser tipada o contar con FK concreta; un par polimórfico no es integridad suficiente.
- `report_runs`: UNIQUE `(business_id,id)) y `(business_id,idempotency_key)); FK tenant-safe a actor/membresía con correspondencia usuario-membresía-comercio.
- `report_exports`: FK `(business_id,report_run_id)` a ejecución y `(business_id,stored_file_id)` a archivo. Clave idempotente de exportación independiente.
- `account_statement_exports`: FK tenant-safe a cliente y run. Cuando exista exportación, una FK compuesta debe demostrar coincidencia de tenant **y del mismo report_run**; no alcanza con que el archivo sea del mismo comercio.
- El vínculo de un objeto a varios propietarios solo se admite si comparten tenant, sensibilidad, permisos y retención; no se comparte objeto entre tenants.
- Snapshot de sucursales se valida en servidor y permanece inmutable; no se agrega tabla puente en esta etapa.
- La paginación se liga a un corte lógico por snapshot DB o watermarks por dominio; no basta un timestamp.
- Claim/lease e idempotencia impiden que workers creen dos artefactos. Estados de run y export son independientes.
- La purga exige verificar todas las referencias y holds. Backup/restauración incluye manifiesto, hash, versión y reconciliación de objetos.
- Impresión exige permiso equivalente a exportación y columnas sensibles. Acceso a archivo revalida autorización; URL/object key no es permiso.

Esa revisión no agrega entidades propias; el inventario global vigente es de 202. Se reutilizan `stored_files`, `report_runs`, `report_exports`, `account_statement_exports` y `audit_events`.


## 8. Pedidos, reservas, catálogo público, entregas, recetas, producción y combos

El contrato físico detallado está en [DICCIONARIO_FISICO_PEDIDOS_RESERVAS_CATALOGO_ENTREGAS_PRODUCCION.md](DICCIONARIO_FISICO_PEDIDOS_RESERVAS_CATALOGO_ENTREGAS_PRODUCCION.md). Esta sección consolida las relaciones y restricciones esenciales; no agrega entidades propias; el inventario global vigente es de 202.

| Entidad hija | Padre(s) | Cardinalidad / integridad exigida |
|---|---|---|
| catalog_settings | businesses, business_memberships | 1:1 por comercio; slug público normalizado único |
| catalog_products | products | 1:1 opcional por producto publicado; UNIQUE tenant+producto |
| catalog_product_media | catalog_products, stored_files | N:1; archivo del mismo tenant y propietario tipado compatible |
| web_orders | branches, clients | N:1; cliente opcional; sucursal nullable al recibir, obligatoria antes de aceptar |
| web_order_items | web_orders, products, product_presentations, units_of_measure | N:1; renglón único por pedido y número; presentación debe pertenecer al producto |
| web_order_events | web_orders, branches, business_memberships | 1:N append-only; actor humano o servicio exactamente uno |
| order_partial_proposals | web_orders, web_order_items, business_memberships | 1:N por pedido/versión/renglón; propuesta no puede sobreofertar ni duplicar cantidad aceptada |
| stock_reservations | web_orders, branches, business_memberships | 1:N histórica; reserva activa por pedido/sucursal según contrato |
| stock_reservation_items | stock_reservations, web_order_items, products | 1:N; UNIQUE reserva+renglón, no reserva+producto |
| stock_reservation_events | stock_reservations, stock_reservation_items, business_memberships | 1:N append-only, idempotente; actor humano/servicio XOR |
| order_deliveries | web_orders, branches, business_memberships | 1:N; ordinal único; sucursal coincide con cumplimiento |
| order_delivery_items | order_deliveries, web_order_items, products | 1:N; cantidad entregada acumulada no supera aceptada |
| delivery_sales | order_deliveries, sales | puente 1:1 por entrega y por venta, con tenant+sucursal coincidentes |
| order_shipping_charges | web_orders, order_deliveries, branches | 1:N; cargo base único, snapshot de tarifa |
| order_shipping_allocations | order_shipping_charges, order_deliveries, sales | N:1 por cargo; asignación única por cargo+entrega, no supera remanente |
| recipes | products, units_of_measure, business_memberships | 1:N versiones por código; una publicada vigente |
| recipe_items | recipes, products, units_of_measure | 1:N; cantidades positivas; sin ciclos de recetas |
| production_orders | branches, recipes, products, business_memberships | 1:N por receta; una ejecución/lote idempotente por orden |
| production_consumptions | production_orders, recipe_items, products | 1:N; una por renglón de receta; movimiento de inventario tipado |
| production_outputs | production_orders, products | 1:N; salida usable + rechazada = producida; movimiento tipado |
| combos | products, business_memberships | 1:N versiones por código; producto marcado combo |
| combo_items | combos, products, product_presentations | 1:N; composición versionada, sin ciclos |

### 8.1 Restricciones cruzadas y transaccionales obligatorias

- FK compuestas `(business_id,id)` en toda relación tenant; incluir `branch_id` en las relaciones de operaciones que deben coincidir en sucursal.
- El renglón de pedido en propuesta, reserva y entrega debe pertenecer al pedido raíz correspondiente; usar FK compuesta redundante o constraint trigger diferible.
- `stock_reservation_items` identifica renglón del pedido, no solo producto: un pedido puede contener dos renglones del mismo producto. UNIQUE `(business_id,stock_reservation_id,web_order_item_id)`.
- No crear FK inversa en detalles de producción hacia `inventory_movements`: el ledger apunta a `production_consumption_id`/ `production_output_id`, evitando ciclo de inserción. UNIQUE parcial de fuente impide duplicación.
- La conversión de entrega a venta debe validar cantidades exactas y sucursal, y confirmar venta, movimientos/costos, consumo de reserva, relación `delivery_sales` y efectos financieros/outbox de forma atómica.
- Las asignaciones de envío se bloquean por cargo/pedido; suma asignada <= cargo; prorrateo por subtotal neto de mercadería y residual de redondeo en la última entrega. No duplicar el cargo completo en ventas parciales.
- Producción bloquea inventario de ingredientes y salida en orden determinista; consumos, salidas, movimientos y eventos de costo son indivisibles.
- Combo con `stock_mode=components` descuenta solo componentes; `finished_product` descuenta solo SKU terminado. Nunca ambos. Default documental: `components`.
- Las restricciones agregadas (cantidades acumuladas, saldos, prorrateos, ciclos) requieren transacción serializada/servicio y pruebas; CHECK por fila no es suficiente.


## 9. Integridad relacional de sincronización y dispositivos

El contrato físico completo está en [DICCIONARIO_FISICO_SINCRONIZACION_OFFLINE_COLAS.md](DICCIONARIO_FISICO_SINCRONIZACION_OFFLINE_COLAS.md). Se consolidan estas relaciones y restricciones para las cuatro entidades existentes:

| Entidad | Relaciones y restricciones obligatorias |
|---|---|
| business_device_registrations | FK a registered_devices, businesses y membresía; correspondencia obligatoria user_id↔membership_id↔business_id; UNIQUE tenant+device; revocación trazable |
| device_sync_cursors | FK compuesta a registro de dispositivo; UNIQUE tenant+dispositivo+stream; cursor opaco; ACK no supera secuencia entregada |
| sync_operations | FK compuestas a dispositivo, membresía y sucursal; UNIQUE tenant+dispositivo+idempotency_key; UNIQUE tenant+dispositivo+client_operation_id; UNIQUE tenant+dispositivo+local_sequence |
| sync_conflicts | FK compuesta tenant+sync_operation; UNIQUE tenant+operación+conflict_key; resolución con actor membership tenant-safe |

- El payload, hash, clave, secuencia, actor y dispositivo son inmutables. La respuesta final se persiste en la misma transacción que los efectos de dominio.
- Misma clave/hash devuelve resultado existente; misma clave con hash distinto es conflicto de protocolo. No ejecutar dos veces ante solicitudes concurrentes.
- Pull cursor y ACK son posiciones distintas. El servidor no avanza el cursor hasta recibir ACK tras aplicación local transaccional. Cursor expirado requiere snapshot, sin borrar outbox.
- La secuencia ordena solo un dispositivo; no crea orden global ni prueba tiempo absoluto.
- Dependencias entre comandos deben validarse; hijos de una operación no aceptada quedan bloqueados/revisión.
- Errores técnicos retryable no se confunden con rechazos de negocio. Workers usan claim/lease y la idempotencia del dominio sigue siendo obligatoria.
- Los comandos offline solo se aceptan para el allowlist vigente. No habilitar por inferencia compras, transferencias, ajustes, canjes, reservas, entregas o producción.


## 10. Reconciliación transversal posterior de diccionarios — 18 de diciembre de 2026

La auditoría [AUDITORIA_CRUZADA_INTEGRAL_DICCIONARIOS_MATRICES.md](AUDITORIA_CRUZADA_INTEGRAL_DICCIONARIOS_MATRICES.md) contrastó esta matriz con los 193 registros de la matriz maestra y el inventario RLS existentes en esa etapa, así como con los diccionarios y revisiones por dominio.

En aquella etapa se confirmó igualdad exacta de 193 nombres de entidad entre matriz maestra e inventario RLS; las seis entidades de reversión agregadas posteriormente, `sale_payment_components` y `sale_fulfillment_events` habían elevado el total de aquel corte a 201; el lote 3 añadió una entidad y el total vigente es 202. Se consolidan como contratos vigentes: referencias tipadas desde ledgers hacia sus detalles fuente; ausencia de FK inversas circulares desde componentes/documentos hacia movimientos; aplicaciones de crédito de proveedor registradas en `payable_applications` sin duplicar un asiento `credit_applied`; y FK redundante `purchase_id` en `purchase_receipt_items` para demostrar pertenencia del renglón a la compra de la recepción.

Las revisiones de inventario, costos y compras recibieron notas de reconciliación porque sus hallazgos iniciales de referencias polimórficas/componentes circulares ya estaban corregidos en los diccionarios vigentes. No deben tratarse como pendientes de diseño actuales. Continúan abiertos los cierres de tuplas FK, constraints agregadas/diferibles, reversos, RLS SQL y pruebas descritos en cada revisión específica y en la auditoría cruzada.

La auditoría original no agregaba entidades ni autorizaba DDL. La posterior etapa de reversos agrega seis entidades, la fuente de cobros iniciales una y el historial de cumplimiento una; ambos inventarios vigentes contienen 202. La igualdad de inventarios es documental; no equivale a comprobar tablas reales en PostgreSQL.


## 11. Contrato de reversión de devoluciones de ventas

El diseño transversal de la reversión total/parcial de devoluciones se especifica en [CONTRATO_FISICO_REVERSO_DEVOLUCIONES_VENTAS.md](CONTRATO_FISICO_REVERSO_DEVOLUCIONES_VENTAS.md). Se utiliza documento compensatorio en `sale_returns` y `sale_return_items`, con referencias al documento/renglón original; no se agrega entidad. El crédito monetario se compensa en `customer_credit_ledger` sin movimiento de caja, y los efectos de inventario/costo/Club se revierten únicamente cuando las validaciones de disponibilidad y trazabilidad lo permiten. La transacción es atómica y rechaza la reversión completa ante cualquier efecto no compensable.

Este contrato debe ser referencia obligatoria para el DDL de ventas, inventario, costos y Club. Los campos, claves y constraints agregadas todavía deben incorporarse y probarse; la documentación no implica implementación.


### 11.1 Relaciones y restricciones del reverso de devoluciones

Para el contrato [CONTRATO_FISICO_REVERSO_DEVOLUCIONES_VENTAS.md](CONTRATO_FISICO_REVERSO_DEVOLUCIONES_VENTAS.md) se agregan al diseño relacional las siguientes referencias sobre entidades existentes:

- `sale_returns(business_id,reversal_of_sale_return_id)` → `sale_returns(business_id,id)`; el padre debe ser devolución ordinaria confirmada del mismo cliente, venta y moneda. CHECK entre `document_kind` y nulabilidad de la referencia.
- `sale_return_items` conserva `sale_return_id` y `original_sale_item_id`; el nuevo `reversal_of_sale_return_item_id` debe pertenecer a la devolución indicada por la cabecera y al mismo renglón de venta original.
- `customer_credit_ledger.reversal_of_entry_id` → asiento de crédito original, tenant/cliente-safe; evento `credit_reversed` con signo negativo y fuente del documento compensatorio.
- `inventory_movements.reversal_of_movement_id` y `product_cost_events.reversal_of_event_id` apuntan al hecho original en mismo tenant/sucursal/producto, con límites acumulados.
- `loyalty_point_ledger.reversal_of_ledger_entry_id` apunta al asiento del mismo comercio/socio; lotes vencidos no se reactivan.

Las sumas de reversión son invariantes entre filas y exigen locks más constraint trigger diferible o procedimiento transaccional. La compensación monetaria, física, de costo y puntos debe confirmar atómicamente; no hay salida de caja. No se agrega entidad. La definición documental no reemplaza DDL ni pruebas.


## 12. Relaciones y restricciones del reverso de canjes del Club

El contrato [CONTRATO_FISICO_REVERSO_CANJES_CLUB.md](CONTRATO_FISICO_REVERSO_CANJES_CLUB.md) se aplica sobre entidades existentes, sin alta de tablas:

- El asiento compensatorio de `loyalty_point_ledger` referencia mediante `reversal_of_ledger_entry_id` al débito original de canje del mismo comercio, socio y membresía; `source_redemption_id` debe coincidir con el canje del débito.
- Cada fila compensatoria de `loyalty_lot_consumptions` referencia el consumo original y el mismo lote, socio y comercio. La suma restaurada/no restaurable por consumo no supera `points_consumed` original menos compensaciones previas.
- Solo la porción cuyo lote original permanece vigente puede aumentar puntos disponibles. La porción vencida queda trazada y no computa en saldo, no crea lote sustituto y no altera `expires_at`.
- La reversión de canje y sus eventos se vinculan al canje original en `loyalty_redemption_events`; los eventos y consumos originales son append-only.
- La elegibilidad de la reversión se limita a la porción de beneficio no entregada/cancelable o físicamente recuperada y aceptada. La restauración de puntos y el movimiento de inventario requerido confirman atómicamente.
- Locks por canje, membresía, asiento y lotes; idempotencia por comercio/operación; constraints agregadas mediante procedimiento transaccional o constraint trigger diferible. No basta CHECK por fila.
- Beneficios digitales emitidos/activados/consumidos no admiten reversión ordinaria. No se genera movimiento de caja ni crédito monetario.

Los nombres finales de columnas, tuplas FK y CHECK se incorporarán al cierre columna por columna previo al DDL. La matriz maestra vigente conserva 202 entidades.


## 13. Cierre físico de ledger, deuda y lotes del Club

El diccionario físico del Club define los siguientes campos y relaciones sobre las entidades ya inventariadas. No se agregan tablas.

### 13.1 Desglose obligatorio del ledger

En `loyalty_point_ledger`, junto a `points_delta BIGINT`, se incorporan como NOT NULL DEFAULT 0:

- `points_applied_to_debt BIGINT`: crédito que cancela deuda previa.
- `points_allocated_to_new_lots BIGINT`: crédito que crea nuevos lotes.
- `points_recovered_from_lots BIGINT`: débito que retira disponibilidad de lotes originales.
- `points_debt_created BIGINT`: débito no cubierto por disponibilidad; incrementa deuda.
- `points_restored_to_existing_lots BIGINT`: reversión de canje que repone disponibilidad en lotes consumidos originales.

Todos son no negativos. CHECK por `entry_type`:

| `entry_type` | Signo y ecuación | Componentes restantes |
|---|---|---|
| `sale_earn`, `manual_earn`, `manual_adjustment_credit` | `points_delta > 0 = points_applied_to_debt + points_allocated_to_new_lots` | recuperación, deuda creada y restauración = 0 |
| `sale_return_reversal`, `manual_adjustment_debit` | `-points_delta = points_recovered_from_lots + points_debt_created` | aplicación a deuda, nuevo lote y restauración = 0 |
| `redemption_reversal` | `points_delta > 0 = points_restored_to_existing_lots` | aplicación a deuda, nuevo lote, recuperación y deuda creada = 0 |
| `redemption_debit`, `expiration_debit` | `points_delta < 0`; detalle tipado debe igualar el débito | los cinco componentes = 0 |

El asiento de reversión referencia el original mediante FK autorreferente tenant/membresía-safe `(business_id,membership_id,reversal_of_ledger_entry_id)`. No se admite revertir una reversión ni enlazar un débito a otro socio.

### 13.2 Lotes y consumos

- `loyalty_point_lots.source_ledger_entry_id` referencia un asiento positivo ordinario del mismo comercio/membresía/cliente y con `points_allocated_to_new_lots > 0`; `points_original = points_allocated_to_new_lots). UNIQUE por asiento fuente.
- `loyalty_lot_consumptions` incorpora `record_kind`, `reverses_consumption_id`, `redemption_event_id`, `reason_code`, `occurred_at` y `recorded_at`. `points_consumed > 0` expresa siempre una magnitud positiva.
- Valores permitidos de `record_kind`: `redemption_consumption`, `return_recovery`, `redemption_restoration`, `redemption_nonrestorable`.
- FK compuestas: (a) lote al mismo comercio/membresía/cliente; (b) asiento al mismo comercio/membresía; (c) evento al canje del mismo comercio; (d) autorreferencia al consumo original del mismo comercio/membresía. Un trigger/procedimiento valida además que el consumo original y su compensación refieran al mismo `point_lot_id`.
- `redemption_consumption` exige `ledger_entry_id` de tipo `redemption_debit`; `return_recovery` exige asiento `sale_return_reversal` o `manual_adjustment_debit`; `redemption_restoration` exige asiento `redemption_reversal`, evento y consumo original; `redemption_nonrestorable` exige evento, consumo original, `reason_code='original_lot_expired'` y `ledger_entry_id IS NULL`.
- UNIQUE por `(business_id,ledger_entry_id,point_lot_id,record_kind)` cuando hay ledger; UNIQUE por `(business_id,redemption_event_id,reverses_consumption_id,record_kind)` para filas sin ledger. La porción no restaurable no genera asiento positivo de ledger.
- La disponibilidad por lote se deriva: puntos originales menos consumos de canje, recuperaciones por devoluciones/ajustes y expiraciones, más restauraciones de canje vigentes. Las filas no restaurables no afectan disponibilidad.

### 13.3 Eventos de reversión

`loyalty_redemption_events` registra `event_type`, `reversal_of_event_id`, `benefit_quantity_affected`, `points_affected`, `points_restored`, `points_not_restored`, `reason_code`, `idempotency_key`, actor, autorizador y timestamps. FK compuesta `(business_id,redemption_id)` a la cabecera del mismo comercio y FK autorreferente `(business_id,redemption_id,reversal_of_event_id)` al evento previo del mismo canje. CHECK de reversión: `points_affected = points_restored + points_not_restored`; para eventos no reversores, los tres campos de puntos son cero. La cabecera original `loyalty_redemptions` no se duplica para crear un reverso: los eventos describen cancelación, reversión parcial/total o rechazo.

### 13.4 Conciliación agregada

- Deuda pendiente por membresía = `SUM(points_debt_created) - SUM(points_applied_to_debt)`; nunca negativa.
- Crédito ordinario: `points_delta = points_applied_to_debt + points_allocated_to_new_lots; solo la porción asignada a lote crea `loyalty_point_lots`.
- Débito por devolución: `-points_delta = points_recovered_from_lots + points_debt_created`; la recuperación solo toca lote(s) originales vinculados a la acreditación revertida.
- En reversión de canje, `points_restored` del evento coincide con `points_delta` del asiento `redemption_reversal` y con la suma de filas `redemption_restoration`; `points_not_restored` coincide con las filas `redemption_nonrestorable` y no tiene asiento positivo.
- Reversión de canje: el asiento positivo es igual a `points_restored_to_existing_lots); la suma de restauración y no restaurable por consumo no supera el consumo original. Solo se restaura en lote original vigente.
- Saldo neto = puntos disponibles en lotes vigentes menos deuda pendiente. La conciliación con `SUM(points_delta)` descuenta expiraciones efectivas aún no contabilizadas por el worker; una vez insertado `expiration_debit`, no se descuentan de nuevo.
- Locks de membresía y lotes en orden determinista, idempotencia y validación transaccional serializan las operaciones. CHECK por fila no basta para los límites agregados; se exige constraint trigger diferible o procedimiento transaccional equivalente.


## Cierre de claves, relaciones e índices — Club de Beneficios (18-12-2026)

La sección 20 de `DICCIONARIO_FISICO_CLUB_BENEFICIOS.md` y la sección 10 de `REVISION_FISICA_RELACIONAL_CLUB_BENEFICIOS.md` son el contrato físico detallado. Se ratifican las siguientes FK compuestas tenant-safe, siempre con `business_id` en ambos lados:

- Programa/eventos: `loyalty_program_events(business_id,program_id)` → `loyalty_programs(business_id,id)`; actor → `business_memberships(business_id,id)`.
- Membresía/eventos: `loyalty_memberships(business_id,client_id)` → `clients(business_id,id)`; eventos → membresía y actor del mismo comercio.
- Ledger: membresía/cliente en pareja coherente; sucursal, actor, venta/renglón, devolución/renglón, canje, run, lote y asiento revertido con FK tipadas. La autorreferencia conserva `business_id,membership_id`.
- Lotes: FK a membresía/cliente y asiento fuente del mismo socio; UNIQUE por `source_ledger_entry_id`.
- Consumos: FK a lote, membresía/cliente, asiento y evento; autorreferencia al consumo original, mismo lote y socio. `redemption_nonrestorable` es el único tipo sin asiento.
- Canjes: FK a sucursal, membresía/cliente, recompensa opcional y actor. Eventos: FK a cabecera, sucursal, actores y evento anterior del mismo canje.
- Recompensas: código único dentro del comercio. Runs: clave única de ventana e idempotencia por comercio.

Índices mínimos y no redundantes: membresía por comercio/cliente y teléfono activo; ledger por comercio/membresía/fecha y referencias de origen; lotes por comercio/membresía/vencimiento/fecha/id para FEFO; consumos por lote, asiento, consumo revertido y membresía/fecha; canjes por sucursal/estado/fecha y socio/fecha; eventos por canje/fecha; recompensas por estado/vigencia; runs por estado/heartbeat y corte. Cada FK hija debe tener índice de soporte; si un índice existente cubre el prefijo, no se crea otro equivalente.

No se agregan entidades. Las restricciones de sumas y límites acumulados se implementan con locks y validación transaccional/constraint trigger diferible o procedimiento equivalente; no se simulan como CHECK por fila.


## Contrato de acumulación Club y snapshot de devolución — 18-12-2026

- `sale_items.taxable_base` es la base por renglón elegible: neta de descuentos de línea y descuento general asignado, antes de impuestos.
- `sale_return_items.eligible_base_reversed NUMERIC(24,6) NOT NULL DEFAULT 0` conserva la porción de esa base revertida; FK a renglón original y restricción agregada garantizan que no supere la base elegible vendida.
- Un asiento `sale_earn` por venta/membresía, con `source_sale_id`, `source_sale_item_id NULL`, snapshot de base y regla; unicidad parcial por venta y tipo.
- Cada `sale_return_reversal` referencia el asiento original y el renglón de devolución, conserva `eligible_base_snapshot` devuelta y tiene unicidad idempotente por efecto/renglón.
- La cantidad de puntos revertidos se calcula por diferencia del objetivo acumulado `ROUND_HALF_UP(puntos_originales × base_elegible_devuelta_acumulada / base_elegible_original)`; el total nunca excede puntos originales.
- Aplicaciones de cobro/crédito, anticipos, pagos parciales y medios mixtos no generan ledger Club. La confirmación de venta es el único evento de acumulación.
- Locks del asiento original y de los renglones fuente serializan devoluciones concurrentes; el cálculo acumulado y el ledger se confirman atómicamente.


## 13. Relaciones tipadas de cancelación de venta y reversión de pago a proveedor — 18 de diciembre de 2026

Esta sección cierra el cotejo físico con los ledgers existentes. Los expedientes y detalles de reversión son fuentes tipadas; los ledgers no guardan FK inversas desde componentes. Todas las relaciones son compuestas tenant-safe, y agregan sucursal, cliente/proveedor, producto y moneda cuando corresponda.

### 13.1 Venta cancelada

- `sale_reversals(business_id,branch_id,original_sale_id)` → `sales(business_id,branch_id,id)`. Clave candidata adicional `(business_id,client_id,id)` para vínculos nominativos del crédito y Club; venta anónima no admite crédito a favor.
- `sale_reversal_items` tiene dos FK independientes y tenant-safe: `(business_id,branch_id,sale_reversal_id,original_sale_id)` → cabecera `sale_reversals`, y `(business_id,branch_id,original_sale_id,original_sale_item_id,product_id)` → `sale_items` de la misma venta/sucursal/producto. UNIQUE por `(business_id,sale_reversal_id,original_sale_item_id)`; cada renglón original aparece exactamente una vez.
- `sale_reversal_items.original_inventory_movement_id` → `inventory_movements(business_id,branch_id,product_id,id)` del `sale_issue` original; `original_cost_event_id` → `product_cost_events(business_id,branch_id,product_id,id)` del evento de costo original. Ambos NULL solo si `tracks_stock_snapshot=false` o el dominio no genera ese evento por regla explícita.
- `inventory_movements.sale_reversal_item_id` → `sale_reversal_items(business_id,branch_id,id,product_id)`; además `reversal_of_movement_id` → movimiento original del mismo producto/sucursal. `movement_type='sale_reversal'` exige ambas referencias y signo positivo. UNIQUE parcial por detalle.
- `product_cost_events.sale_reversal_item_id` → detalle de reversión; `reversal_of_event_id` → evento `sale_issue` original del mismo producto/sucursal; `inventory_movement_id` → movimiento positivo compensatorio. UNIQUE parcial por detalle. La cantidad/valor compensa snapshot original, no recostea el pasado.
- `receivable_adjustments(business_id,client_id,receivable_id,sale_reversal_id)` → cliente, obligación original y cabecera de reversión del mismo comercio. UNIQUE por reversión. La obligación original no se edita.
- `receivable_applications.application_kind='reverse'` conserva `payment_id`, `receivable_id`, `client_id` y sucursales originales; `reversal_of_application_id` → aplicación original; `sale_reversal_id` → reversión que ordena la compensación. Importe positivo con signo derivado del tipo; locks impiden sobre-reversión.
- `customer_credit_ledger.source_sale_reversal_id` → reversión de venta del mismo `business_id/client_id`; `sale_cancellation_credit_issued` acredita el dinero cobrado convertido en crédito y `credit_application_reversed` restaura crédito previo aplicado, enlazando `reversal_of_entry_id` al asiento de aplicación y `source_credit_entry_id` al crédito original. Si se reintegra el dinero, no se crea crédito por esa porción.
- `sale_reversal_refund_components` admite exactamente una fuente tipada: `original_sale_payment_component_id` (cobro inicial) o `original_payment_id` + `original_application_id` + `original_payment_branch_id` (cobro posterior aplicado a la venta); `original_sale_id` valida pertenencia al expediente. El importe se limita al componente inicial no reintegrado o a la aplicación compensada, respectivamente. `cash_movements` o `fund_movements` apuntan a `sale_reversal_refund_component_id`, dirección `out`; no ambos. El reintegro se ejecuta en la sucursal de la venta en v1.
- `loyalty_point_ledger.source_sale_reversal_id` → reversión del mismo comercio/cliente/venta; `reversal_of_ledger_entry_id` → `sale_earn` original del mismo socio. Índice UNIQUE parcial impide dos reversiones de puntos por la misma cancelación/socio.

### 13.2 Pago a proveedor revertido

- `supplier_payment_reversals(business_id,branch_id,original_supplier_payment_id,supplier_id,currency_code)` → pago original, proveedor y moneda; la sucursal de reversión es la pagadora original en v1.
- `supplier_payment_reversal_components(business_id,branch_id,supplier_payment_reversal_id,original_supplier_payment_component_id)` → cabecera y componente del mismo pago/sucursal. UNIQUE por reversión/componente/modalidad e idempotencia; declara clave candidata `(business_id,branch_id,id,supplier_payment_reversal_id,supplier_id,currency_code)` para el ledger; suma acumulada de todas las modalidades por componente no supera el importe original. `settlement_type` distingue `cash_refund`, `supplier_account_credit` y `payment_not_settled`.
- `payable_applications.application_kind='reverse'` conserva proveedor, obligación, moneda y origen; `reversal_of_application_id` → aplicación original y `supplier_payment_reversal_id` → expediente compensatorio. No se informa una segunda fuente positiva; importe positivo con signo neto derivado del tipo.
- `supplier_credit_ledger.source_supplier_payment_reversal_id` → reversión del mismo comercio/proveedor/moneda; `source_supplier_payment_reversal_component_id` → detalle mediante FK compuesta `(business_id,origin_branch_id,source_supplier_payment_reversal_component_id,source_supplier_payment_reversal_id,supplier_id,currency_code)`, que exige coincidencia de cabecera, sucursal, proveedor y moneda. `entry_type='reversal'` usa `reversal_of_entry_id` para compensar crédito original; `entry_type='payment_reversal_credit_issued'` es positivo, no lleva `reversal_of_entry_id` y representa crédito a favor del comercio para futuras compras.
- `cash_movements` o `fund_movements` apuntan a `supplier_payment_reversal_component_id`, dirección `in`, solo cuando `settlement_type='cash_refund'` y el dinero se recibe efectivamente; no ambos. Con `settlement_type='supplier_account_credit'` no se crea movimiento de caja/fondos: se inserta `payment_reversal_credit_issued` positivo en `supplier_credit_ledger`, utilizable en futuras compras. Con `payment_not_settled`, el movimiento saliente pendiente se cierra como `reversed` y no se crea ingreso ni crédito. CHECK valida la modalidad local; UNIQUE parcial impide duplicados dentro de cada ledger. La exclusión cruzada entre crédito y caja/fondos se valida bajo bloqueo del componente en la transacción de dominio, con trigger diferible o control equivalente.

### 13.3 Restricciones comunes

1. Los padres declaran las claves candidatas exactas indicadas; cada FK hija dispone de índice de soporte con el orden de columnas compatible.
2. Los CHECK por tipo obligan la combinación exacta de FK fuente; no se permite `source_type/source_id` polimórfico.
3. Índices UNIQUE parciales por detalle fuente impiden doble movimiento/evento, doble crédito, doble reversión de aplicación o doble reversión de puntos.
4. Las sumas acumuladas (cantidades, importes y puntos) se validan bajo locks deterministas y transacción atómica; un constraint trigger diferible puede reforzar las invariantes agregadas.
5. Aprobación, consumo, asiento compensatorio, movimiento de inventario/costo/caja/fondos/Club, proyecciones y outbox se confirman en una única transacción lógica idempotente.
6. RLS, permisos de sucursal y autorización de dominio son controles independientes; las FK impiden cruces de tenant, pero no conceden acceso.

El inventario maestro y RLS actualizado contiene 202 entidades. Esta matriz continúa siendo especificación documental; no hay DDL, políticas SQL ni pruebas PostgreSQL ejecutadas.


### 13.1.1 Cobros iniciales de venta

- `sale_payment_components(business_id,branch_id,sale_id,id)` → `sales(business_id,branch_id,id)`; FK a medio habilitado y, según medio, a `cash_sessions` o `fund_accounts`. UNIQUE por venta/secuencia e idempotencia.
- `cash_movements.sale_payment_component_id` y `fund_movements.sale_payment_component_id` → componente del mismo comercio/sucursal; CHECK/XOR por tipo de movimiento y UNIQUE parcial impiden doble efecto. El componente no almacena FK inversa.
- `receivable_applications.application_source_type='sale_payment_component'` exige `sale_payment_component_id`, `sale_id` y `payment_id NULL`; la fuente `receivable_payment` exige `payment_id` y componente inicial NULL. Una aplicación de componente inicial solo puede reducir la obligación de la misma venta. Las ventas anónimas no generan obligación ni aplicación; el cobro queda respaldado por el componente y el ledger de caja/fondos.
- `sale_reversal_refund_components.refund_source_type='sale_payment_component'` exige `original_sale_payment_component_id`; `refund_source_type='receivable_application'` exige `original_payment_branch_id`, `original_payment_id`, `original_sale_id` y `original_application_id`; el grupo `sale_payment_component` exige `original_sale_id` y `original_sale_payment_component_id`. Los dos grupos son mutuamente excluyentes. El importe reintegrado no supera la porción cobrada y atribuible a la venta; el medio de salida se elige explícitamente y el ledger de caja/fondos referencia al detalle.


### 13.1.2 Evidencia de entrega/retirada de ventas directas

- `sale_fulfillment_events(business_id,branch_id,sale_id,sale_item_id)` → `sales` y `sale_items` del mismo tenant/sucursal/venta. La FK al renglón exige clave candidata `(business_id,branch_id,sale_id,id)`; FK a `confirmed_by_membership_id` y `witness_membership_id` valida membresías del mismo comercio y `stored_files(business_id,id)` para evidencia privada; el archivo conserva clasificación y ACL propias.
- Índices UNIQUE `(business_id,idempotency_key)` y `(business_id,branch_id,sale_id,sale_item_id,event_sequence)`; índices de consulta por venta/renglón/tipo/fecha y soportes de FK. `quantity_base > 0`; un trigger diferible o servicio transaccional con locks limita la suma de `handover_confirmed` por renglón a `sale_items.quantity_base`. Los eventos `handover_not_completed` son intentos históricos no acumulables; para cancelar, al menos uno debe cubrir la cantidad completa del renglón y no puede existir ningún evento `handover_confirmed`.
- `handover_confirmed` exige evidencia verificable: firma en archivo privado con SHA-256, o prueba de transportista con referencia/archivo y hash. No almacenar OTP crudo. `handover_not_completed` exige solicitud de cancelación del receptor en archivo privado con SHA-256, constancia de transportista devuelta sin entregar o custodia atestiguada por dos membresías distintas; siempre motivo controlado y evidencia correlacionable.
- La cancelación integral de venta directa exige cobertura `handover_not_completed` por la cantidad completa de cada renglón y ausencia total de `handover_confirmed`. La falta de eventos o evidencia es estado desconocido y bloquea; cualquier entrega parcial bloquea la cancelación integral y dirige al flujo de devolución.
- Para ventas web, `order_deliveries.status='delivered'` exige fecha, responsable y método/evidencia verificados. `delivery_sales` es el puente tenant/sucursal entre entrega y venta; su existencia impide `sale_reversals`. La confirmación de entrega web es inmutable y sus pruebas quedan en `order_deliveries`, no duplicadas en eventos de venta.
- Los archivos de prueba son privados y se consultan mediante servicio autorizado; la evidencia no otorga permiso de cancelación. `sales.cancel` y `sales.cancel.approve` siguen sujetos a política, segregación y alcance.

El total vigente de la matriz maestra y el inventario RLS es **202 entidades**. La cobertura nominal del dominio de compras/proveedores comprende 18 entidades, incluidas las dos entidades tipadas de reversión de pagos; su auditoría está en `AUDITORIA_COBERTURA_COMPRAS_PROVEEDORES_RECEPCIONES_PAGOS_2026-12-18.md`. No hay DDL ni tablas implementadas.


## 21. Invariantes agregadas del dominio de compras y proveedores

Las invariantes multi-fila de recepción/cierre, devolución física, obligaciones, pagos mixtos, aplicaciones, crédito, reversión parcial y asignación de costos se especifican en [CONTRATOS_INTEGRIDAD_AGREGADA_COMPRAS_PAGOS_COSTOS.md](CONTRATOS_INTEGRIDAD_AGREGADA_COMPRAS_PAGOS_COSTOS.md). Este contrato distingue CHECK/UNIQUE/FK locales de los límites agregados que requieren locks, servicios transaccionales y, cuando corresponda, constraint triggers diferibles. No equivale a SQL ejecutable ni cierra las decisiones contables/comerciales pendientes.

## 22. Cotejo físico explícito de FK — cadena de compras

El diccionario `DICCIONARIO_FISICO_COMPRAS_PROVEEDORES_RECEPCIONES.md`, §24, ahora enumera columnas hijas → columnas padre para compra, renglones, recepción, detalle, diferencias, eventos, cierres y devoluciones, y deriva los índices hijos requeridos.

El cierre es parcial y condicionado: la recepción en sucursal alternativa a la compra se autoriza en servicio; una vez creada, la FK `(business_id,branch_id,receipt_id)` de diferencias a recepciones fuerza igualdad de sucursal, y la FK `(business_id,branch_id,discrepancy_id)` de eventos conserva esa sucursal. La clave padre `purchase_receipts(business_id,branch_id,id)` y `purchase_receipt_discrepancies(business_id,branch_id,id)` queda declarada en el diccionario físico. El vínculo a movimientos de inventario/costo todavía requiere validar sucursal, producto, unidad y cantidad. La matriz no autoriza DDL.

### 3.11 Cotejo de claves maestras de compras — 18/12/2026

Los diccionarios fuente confirman las claves candidatas tenant-safe siguientes: branches(business_id,id), business_memberships(business_id,id), suppliers(business_id,id), products(business_id,id) y units_of_measure(business_id,id), todas respaldadas por UNIQUE (business_id,id). Para presentaciones, la clave exacta es product_presentations(business_id,product_id,id), respaldada por UNIQUE (business_id,product_id,id).

Por lo tanto, la FK de purchase_items a presentación debe respetar el orden (business_id,product_id,presentation_id) → (business_id,product_id,id). La tupla con presentation_id antes de product_id no está soportada por la UNIQUE declarada.

Para diferencias de recepción, la FK primaria recomendada es (business_id,receipt_id,receipt_item_id) al detalle (business_id,receipt_id,id). Cualquier purchase_item_id redundante debe verificarse contra el detalle por constraint trigger diferible o servicio transaccional; no debe simularse una FK contra una clave candidata inexistente. Permanecen pendientes la coincidencia de sucursal de diferencia/recepción y la UNIQUE (business_id,branch_id,id) del padre de eventos, además de índices hijos finales.



## 13. Cierre de relaciones tipadas recepción/devolución → inventario → costo — 18/12/2026

La especificación normativa está en [CIERRE_CADENA_RECEPCIONES_DEVOLUCIONES_INVENTARIO_COSTOS_2026-12-18.md](CIERRE_CADENA_RECEPCIONES_DEVOLUCIONES_INVENTARIO_COSTOS_2026-12-18.md).

- inventory_movements.purchase_receipt_item_id → purchase_receipt_items y inventory_movements.purchase_return_item_id → purchase_return_items, con claves candidatas padre UNIQUE (business_id,id) en ambos detalles.
- product_cost_events.purchase_receipt_item_id y purchase_return_item_id referencian el mismo detalle fuente que su movimiento; inventory_movement_id referencia inventory_movements por (business_id,branch_id,product_id,id).
- Dirección única: ledger → detalle fuente y evento de costo → movimiento. Ningún documento/detalle mantiene FK inversa a los ledgers.
- Constraint trigger diferible al COMMIT compara la sucursal obtenida de la cabecera, producto, unidad, signo y cantidad normalizada; también exige existencia coordinada y unicidad lógica del movimiento/evento para cada fuente física aplicable.
- La FK del evento al movimiento garantiza el contexto tenant/sucursal/producto del par, pero no reemplaza la validación del detalle fuente ni de cantidad/unidad.

La matriz describe diseño requerido, no constraints creadas. M06 no se desbloquea hasta incorporar índices exactos y ejecutar las pruebas PostgreSQL.



## 14. Tuplas exactas de la cadena recepción/devolución → inventario → costos — 18/12/2026

El manifiesto físico completo y los predicados de nullability están en [MANIFIESTO_FK_INDICES_CADENA_RECEPCIONES_DEVOLUCIONES_INVENTARIO_COSTOS_2026-12-18.md](MANIFIESTO_FK_INDICES_CADENA_RECEPCIONES_DEVOLUCIONES_INVENTARIO_COSTOS_2026-12-18.md).

| FK | Hija → padre | Condición |
|---|---|---|
| FK-IM-PR | inventory_movements(business_id,purchase_receipt_item_id) → purchase_receipt_items(business_id,id) | purchase_receipt_item_id nullable; requerido para purchase_receipt. |
| FK-IM-RT | inventory_movements(business_id,purchase_return_item_id) → purchase_return_items(business_id,id) | purchase_return_item_id nullable; requerido para supplier_return_dispatch. |
| FK-PCE-PR | product_cost_events(business_id,purchase_receipt_item_id) → purchase_receipt_items(business_id,id) | purchase_receipt_item_id nullable; requerido para purchase_receipt. |
| FK-PCE-RT | product_cost_events(business_id,purchase_return_item_id) → purchase_return_items(business_id,id) | purchase_return_item_id nullable; requerido para supplier_return. |
| FK-PCE-IM | product_cost_events(business_id,branch_id,product_id,inventory_movement_id) → inventory_movements(business_id,branch_id,product_id,id) | inventory_movement_id nullable; requerido para efecto físico. |

Claves candidatas padre nuevas: UNIQUE (business_id,id) en purchase_receipt_items y purchase_return_items. Índices hijos UNIQUE parciales por cada fuente tipada, con predicados IS NOT NULL; y UNIQUE parcial en product_cost_events para la tupla al movimiento. El manifiesto enumera el orden completo y el predicado de cada uno.

product_cost_events no declara base_unit_id. La unidad se valida por products.base_unit_id = detalle.base_unit_id = inventory_movements.base_unit_id. Sucursal/producto/unidad/cantidad/signo y existencia coordinada se validan con constraint trigger diferible; las FK por sí solas no prueban esas invariantes.


## 15. Fuentes tipadas de ventas, devoluciones, producción y costos — 18/12/2026

Se incorporan las siguientes claves candidatas y relaciones compuestas al modelo relacional maestro. La definición detallada y los índices hijos constan en los diccionarios de ventas, pedidos/producción, inventario y costos, y en el registro de fuentes tipadas.

| Hija | Padre | Tupla / regla |
|---|---|---|
| `inventory_movements.sale_item_id` | `sale_items` | `(business_id,branch_id,product_id,sale_item_id)` → `(business_id,branch_id,product_id,id)` |
| `inventory_movements.sale_return_receipt_id` | `sale_return_receipts` | `(business_id,sale_return_receipt_id)` → `(business_id,id)`; trigger diferible deriva producto/unidad por la devolución y renglón original. |
| `inventory_movements.production_consumption_id` | `production_consumptions` | `(business_id,branch_id,product_id,production_consumption_id)` → `(business_id,branch_id,product_id,id)` |
| `inventory_movements.production_output_id` | `production_outputs` | `(business_id,branch_id,product_id,production_output_id)` → `(business_id,branch_id,product_id,id)` |
| `product_cost_events.sale_item_id` | `sale_items` | Tupla tenant/sucursal/producto anterior; UNIQUE parcial independiente por `event_type='sale_issue'` y `'negative_stock_provisional'`. |
| `product_cost_events.sale_return_receipt_id` | `sale_return_receipts` | `(business_id,sale_return_receipt_id)` → `(business_id,id)`; trigger diferible para datos derivados. |
| `product_cost_events.production_consumption_id` | `production_consumptions` | Tupla tenant/sucursal/producto anterior; UNIQUE parcial por fuente. |
| `product_cost_events.production_output_id` | `production_outputs` | Tupla tenant/sucursal/producto anterior; UNIQUE parcial por fuente. |
| `product_cost_events.negative_stock_cost_regularization_item_id` | `negative_stock_cost_regularization_items` | `(business_id,negative_stock_cost_regularization_item_id)` → `(business_id,id)`; trigger diferible recorre cabecera y capa. |
| `product_cost_events.costing_policy_history_id` | `costing_policy_history` | `(business_id,costing_policy_history_id)` → `(business_id,id)`; historial tenant-wide, relación no única y validación de alcance por servicio. |

Claves candidatas padre: `sale_items(business_id,branch_id,product_id,id)`, `sale_return_receipts(business_id,id)`, `production_consumptions(business_id,branch_id,product_id,id)`, `production_outputs(business_id,branch_id,product_id,id)`, `negative_stock_cost_regularization_items(business_id,id)` y `costing_policy_history(business_id,id)), todas UNIQUE.

Índices hijos: UNIQUE parciales con el orden exacto de cada FK fuente cuando la cardinalidad es uno a uno; para `costing_policy_history_id`, índice no único. Las fuentes históricas usan RESTRICT en DELETE y UPDATE. No se agregan FK inversas ni redundancias de branch/product a detalles que se resuelven por trigger diferible.

Los CHECK/XOR exhaustivos, los índices de las FK no listadas aquí, RLS/ACL y el catálogo físico de constraints siguen pendientes. Esta matriz describe el contrato requerido, no una base ya desplegada.

### 15.1 Índice de soporte de FK con múltiples tipos de evento

Para `product_cost_events.sale_item_id`, la FK abarca tanto `sale_issue` como `negative_stock_provisional`. Se requiere índice B-tree no único `(business_id,branch_id,product_id,sale_item_id) WHERE sale_item_id IS NOT NULL` para cubrir todas las filas referenciantes, más dos índices UNIQUE parciales por `event_type` para imponer un efecto máximo de cada tipo. Los índices parciales separados no sustituyen el índice general de soporte de FK.


### Catálogo global de monedas — referencias y límites

- `currency_definitions.code` es clave candidata global UNIQUE y destino de referencias de moneda; el catálogo tiene ámbito G y no lleva `business_id`.
- `business_settings.functional_currency_code` debe incorporar FK a `currency_definitions(code)`; la FK queda pendiente de formalización en la matriz y en el diccionario físico de configuración del comercio.
- `product_prices.currency_code`, `branch_product_prices.currency_code` y los historiales de precio referencian `currency_definitions(code)`; la coincidencia con la moneda funcional se valida al publicar la versión, dentro de la transacción.
- Los documentos comerciales/financieros conservan `currency_code` y snapshots; en v1 el valor debe coincidir con la moneda funcional vigente al confirmar. Completar el inventario de columnas y sus FK por entidad antes de DDL, sin inferir relaciones no cotejadas.
- `product_cost_events` y `negative_stock_cost_layers` carecen de referencia histórica inequívoca de moneda según las auditorías monetarias; no interpretar esos valores con la moneda funcional actual hasta cerrar el snapshot histórico.
- El catálogo global no fija por sí solo NUMERIC(p,s), precisión intermedia ni redondeo de valuación. El redondeo comercial ARS a $0,50 no se aplica automáticamente a costos internos.


## 16. Reconciliación relacional explícita de alertas de seguridad y monedas — 20/12/2026

Esta sección convierte en filas relacionales explícitas las entidades que el manifiesto de cobertura del 19/12 marcaba sin fila propia. Se basa en REVISION_FISICA_RELACIONAL_AUDITORIA_SEGURIDAD_ALERTAS_NOTIFICACIONES.md, DICCIONARIO_FISICO_AUDITORIA_ALERTAS_SEGURIDAD.md, DICCIONARIO_FISICO_EVENTOS_PREVENCION_ALERTAS.md y DICCIONARIO_FISICO_MONEDAS.md.

Las columnas y claves indicadas son candidatas cuando así lo señala el diccionario. La inclusión de una fila cierra la omisión documental de relaciones, no certifica que todas las columnas, constraints o índices estén aprobados ni que exista DDL.

| Entidad | Padre(s) / referencia(s) | Cardinalidad / integridad requerida |
|---|---|---|
| `security_alert_events` | `security_alerts`; actor tipado | N:1 con alerta del mismo `business_id`; FK compuesta tenant-safe; secuencia única por alerta; idempotencia por transición; append-only. Proyección e historial se actualizan en la misma transacción. |
| `security_alert_policies` | `businesses` | N:1 con comercio; raíz lógica tenant-scoped; clave candidata `UNIQUE(business_id,id)`; código/severidad y unicidad funcional por comercio a cerrar. |
| `security_alert_policy_versions` | `security_alert_policies` | 1:N; FK compuesta al padre del mismo comercio; `UNIQUE(business_id,policy_id,version_number)` candidato; versión inmutable una vez publicada. |
| `security_alert_escalation_stages` | `security_alert_policy_versions` | 1:N; FK compuesta a versión de la misma política/comercio; orden único por versión; etapas y transiciones publicadas atómicamente con la versión. |
| `security_alert_escalation_runs` | `security_alerts`, `security_alert_policy_versions`, `security_alert_escalation_stages` | N:1 con cada referencia, todas del mismo tenant y combinación política/versión/etapa; unicidad por alerta + versión + etapa + ordinal/clave idempotente; claim/lease para workers. |
| `security_alert_escalation_recipients` | `security_alert_escalation_runs`, usuario/membresía efectiva y procedencia de asignación | N:1 con ejecución; snapshot tenant-safe de usuario/membresía, canal, alcance y procedencia; UNIQUE por ejecución + usuario/membresía + canal; preservar procedencias sin duplicar entrega. |
| `security_alert_configuration_incidents` | `security_alerts`, `security_alert_policy_versions`, `security_alert_escalation_stages` | Incidencia por falta de destinatarios efectivos en etapa final; FK compuestas tenant-safe; unicidad parcial de incidente activo por alerta/etapa; resolverla no cierra la alerta original. |
| `security_alert_preventions` | `businesses`, `security_alert_policy_versions`, `security_alert_escalation_stages` | Episodio preventivo tenant-scoped; referencias de política/versión/etapa deben corresponder al mismo comercio; conservar episodios y correlación de recurrencia; no reemplaza alertas críticas. |
| `security_alert_prevention_events` | `security_alert_preventions`; actor/origen tipado | N:1 con episodio del mismo `business_id`; FK candidata `(business_id,prevention_id)`; UNIQUE `(business_id,prevention_id,event_sequence)` e idempotencia tenant-scoped; append-only. Secuencia y proyección del padre se actualizan atómicamente. |
| `currency_definitions` | Catálogo global referenciado por `business_settings`, precios, historiales y documentos monetarios | Entidad G, sin `business_id`; UNIQUE global por `code` es clave candidata confirmada. `business_settings.functional_currency_code` y columnas `currency_code` identificadas en catálogo/precios/historiales deben referenciar el código global. La FK exacta debe formalizarse en los diccionarios fuente. |

### 16.1 Restricciones cruzadas de alertas

1. Toda FK entre alerta, política, versión, etapa, ejecución, destinatario e incidencia debe incluir `business_id` y probar que las referencias pertenecen a la misma combinación lógica.
2. Las versiones y sus etapas/asignaciones se publican como conjunto consistente; una versión publicada no se modifica.
3. `security_alert_recipient_assignments` —ya contemplada en la matriz— debe referenciar etapa/versión coherentes y exactamente un destino tipado (membresía/usuario, rol o grupo); no usar `target_id` polimórfico como única integridad.
4. `security_alert_escalation_runs` debe impedir doble ejecución de una etapa/ordinal, incluso tras expiración de lease o recuperación de worker.
5. `security_alert_escalation_recipients` conserva snapshot y procedencia; cambios posteriores de grupo, rol o membresía no reescriben ejecuciones pasadas.
6. La incidencia de configuración y la prevención son agregados separados: resolver uno no atiende ni cierra la alerta crítica.
7. `security_alert_prevention_events` no usa `trigger_reference` como FK polimórfica libre. Si se requiere integridad del disparador, usar referencias tipadas o validación auditable de servicio.
8. `audit_events`, `notifications` y `notification_deliveries` se reutilizan; no crear ledgers ni colas paralelas para alertas.

### 16.2 Restricciones cruzadas de monedas

1. `currency_definitions.code` es global y no hereda RLS tenant.
2. La FK de `business_settings.functional_currency_code` debe apuntar al catálogo global; la selección de una moneda habilitada se valida en servidor.
3. Precios, excepciones e historiales conservan código de moneda; su coincidencia con la moneda funcional se valida al publicar la versión, no con un CHECK de fila aislado.
4. Los documentos confirmados conservan `currency_code` como snapshot. En v1 debe coincidir con la moneda funcional vigente al confirmar.
5. La elección entre PK natural `code` y PK UUID + UNIQUE(`code`) sigue pendiente; no fijar ambas claves sin justificarlo.
6. No inferir la moneda histórica de `product_cost_events` ni `negative_stock_cost_layers` desde la configuración actual del comercio.

**Estado:** 10 entidades reciben fila relacional explícita en esta sección. Persisten pendientes de columnas exactas, claves candidatas completas, índices hijos, constraints, RLS/GRANT y pruebas PostgreSQL. No se genera DDL ni se habilita M06.


## 17. Relaciones explícitas de identidad, tenancy, recuperación y sesiones — 20/12/2026

Esta sección convierte nueve entidades que tenían únicamente mención contextual en filas individuales, utilizando como fuente principal `REVISION_FISICA_RELACIONAL_IDENTIDAD_TENANCY_GOBIERNO.md`. Se distingue entre raíces sin FK salientes y entidades dependientes. Las filas N/A no significan ausencia de relaciones entrantes.

| Entidad | Padre(s) / referencia(s) | Cardinalidad / integridad requerida |
|---|---|---|
| `users` | N/A saliente; raíz global de identidad | Entidad G sin padre relacional. Clave `id`; UNIQUE(`email_normalized`). Referenciada por membresías, sesiones, dispositivos y actores humanos. La vinculación durable `provider_issuer + provider_subject` sigue bloqueada hasta elegir estrategia/proveedor; no vincular por coincidencia de email. |
| `businesses` | N/A saliente; raíz del tenant | Entidad raíz T con PK `id`; referenciada por sucursales, membresías, configuración, hechos comerciales y referencias contractuales del plano SaaS. Su estado administrativo es independiente del estado de suscripción. No crear tenant ficticio para registros globales/plataforma. |
| `permissions` | N/A saliente; catálogo global | Entidad G con UNIQUE(`code`); referenciada por `role_permissions`. Lectura global mínima y escritura solo plataforma/migración. No lleva `business_id`. |
| `business_recovery_cases` | `businesses`, `users` (solicitante/revisores tipados) | Expediente G/X de plataforma con referencia contractual al comercio; no RLS comercial. PK `id`; referencias humanas a `users`; acceso solo a revisores asignados/servicio segregado y cada lectura sensible auditada. |
| `business_recovery_case_evidence` | `business_recovery_cases`, metadatos de objeto privado de plataforma | 1:N por expediente; FK al caso; objeto privado sin URL pública. La referencia de almacenamiento debe usar metadatos de plataforma y no una ruta/URL libre. Acceso mínimo y auditado. |
| `business_recovery_case_events` | `business_recovery_cases`, actor humano o principal de servicio tipado | 1:N append-only; FK al expediente. Sustituir `actor_type + actor_id` polimórfico por referencias tipadas con XOR o principal de plataforma referenciable; no UUID actor libre. Idempotencia por operación/evento. |
| `business_recovery_case_notifications` | `business_recovery_cases`, evento de expediente y destinatario lógico | 1:N; FK al expediente; UNIQUE/idempotencia por caso + evento + canal + destinatario. Envío por servicio de plataforma; destinatario minimizado; reintentos no duplican aviso lógico. |
| `auth_sessions` | `users`, `registered_devices` opcional | N:1 a usuario; si `device_id` no es NULL, FK compuesta (`user_id,device_id`) → `registered_devices(user_id,id)`. Índices por usuario/estado/expiración; tokens no se guardan en claro. Una sesión global no implica autorización tenant. |
| `registered_devices` | `users` | N:1 a usuario; PK `id`; UNIQUE(`user_id,id`) y UNIQUE(`user_id,device_public_id`). La revocación global invalida sesiones/vínculos; la revocación de vínculo tenant no revoca el dispositivo en otros comercios. |

### 17.1 Restricciones transversales

1. `business_memberships(business_id,user_id)` es la relación autorizante; la existencia de `users` no concede acceso al tenant.
2. Toda FK a membresía que deba identificar al mismo usuario utiliza la clave candidata compuesta (`business_id,id,user_id`), no dos FK independientes.
3. Recuperación de comercio pertenece al plano G/X. Una decisión aprobada no reactiva membresías, sesiones ni titularidad: habilita un procedimiento separado y auditado.
4. `business_recovery_case_events` y notificaciones conservan historia; UPDATE/DELETE ordinarios denegados.
5. Sesiones y dispositivos globales son visibles al usuario propietario y a seguridad autorizada; los registros de dispositivo por comercio siguen siendo entidades separadas tenant-scoped.
6. No se cierra aquí la identidad externa issuer/subject, el proveedor de autenticación, la política de refresh tokens ni la eliminación/anonimización legal.
7. Las restricciones e índices descritos son contratos candidatos. No se han generado DDL ni ejecutado pruebas PostgreSQL.

**Resultado de cobertura:** nueve entidades con fila relacional individual añadida. La cobertura nominal pasa de 163 a 172 entidades con fila propia; quedan 30 menciones contextuales para revisar por dominio.


## 18. Relaciones explícitas de unidades, cumplimiento de venta, ajustes de cuentas y Club — 20/12/2026

Esta pasada integra cuatro entidades que estaban mencionadas en las matrices/diccionarios de dominio, pero no tenían fila relacional individual. Las relaciones se apoyan en los contratos de catálogo/unidades, ventas y reversos, y Club de Beneficios.

| Entidad | Padre(s) / referencia(s) | Cardinalidad / integridad requerida |
|---|---|---|
| `unit_definitions` | N/A saliente; catálogo global referenciado por `units_of_measure` | Raíz G de definiciones/unidades canónicas. No lleva `business_id`; la FK entrante desde `units_of_measure` es opcional cuando la unidad tenant se basa en una definición global compatible. La clave destino y el catálogo de dimensiones/unidades deben cerrarse en el diccionario antes del DDL; no inferir columnas ni permitir que el catálogo global se edite desde tenant. |
| `sale_fulfillment_events` | `sales`, `sale_items`, membresías confirmantes/testigos, `stored_files` | N:1 con venta y renglón del mismo tenant/sucursal; FK compuesta de renglón exige clave candidata `(business_id,branch_id,sale_id,id)`. Actores referencian membresías del mismo comercio; evidencia referencia metadatos privados `stored_files(business_id,id)`. UNIQUE por idempotencia y por venta/renglón/secuencia. Cantidad confirmada acumulada no supera cantidad vendida; intento no completado no acumula entrega. Evidencia verificable y archivo privado; eventos append-only. |
| `receivable_adjustments` | `clients`, `receivables`, `sale_reversals` | Asiento compensatorio H/T asociado a cliente, obligación original y cabecera de reversión del mismo comercio. FK compuesta candidata `(business_id,client_id,receivable_id,sale_reversal_id)`; UNIQUE por reversión para evitar duplicar el ajuste. La obligación original no se edita: se agrega compensación append-only, validando que cliente/obligación/reversión correspondan y que el importe no exceda lo reversible. |
| `loyalty_programs` | `businesses` | N:1; configuración única por comercio, clave candidata `UNIQUE(business_id,id)` y UNIQUE(`business_id`) si se mantiene el modelo de un programa por comercio. Los eventos referencian programa del mismo tenant; reglas/versiones publicadas son inmutables, vigencias excluyentes y desactivación no elimina socios, lotes ni ledger. Programa compartido entre sucursales. |

### 18.1 Límites de cierre

1. Para `unit_definitions`, la clave física exacta y el catálogo autoritativo de unidades/dimensiones siguen pendientes; la fila no inventa una PK ni columnas.
2. Para `sale_fulfillment_events`, la evidencia y los actores requieren metadatos de archivo/ACL y claves candidatas publicadas en diccionarios; la suma de cantidades exige trigger diferible o servicio transaccional con locks.
3. `receivable_adjustments` debe conservar la fuente tipada de reversión y la obligación/cliente coherentes; no sustituye ni modifica el ledger comercial original.
4. `loyalty_programs` no se duplica por sucursal; la unicidad de un programa por comercio debe ser declarativa y los cambios de reglas se versionan con eventos append-only.
5. Índices hijos, tipos, CHECK/XOR, reglas ON DELETE/UPDATE, RLS/GRANT y pruebas reales siguen pendientes.

**Resultado de cobertura:** cuatro entidades con fila individual añadida. La cobertura nominal pasa de 172 a 176 entidades con fila propia; quedan 26 menciones contextuales para revisar.


## 19. Relaciones explícitas del plano de control SaaS y continuidad — 20/12/2026

Esta sección integra las trece entidades del ciclo contractual, facturación SaaS, acceso offline y continuidad descritas en `REVISION_FISICA_RELACIONAL_SUSCRIPCIONES_FACTURACION_CONTINUIDAD.md`. Las relaciones del plano G/H/G/X no se convierten en tablas tenant-owned ni habilitan acceso RLS directo.

| Entidad | Padre(s) / referencia(s) | Cardinalidad / integridad requerida |
|---|---|---|
| `subscription_plans` | N/A saliente; catálogo global de planes/versiones | Raíz G de plataforma; UNIQUE(`plan_code,version`) y, si se usa snapshot compuesto, UNIQUE(`id,version`). Versiones publicadas inmutables; escritura solo plataforma/migración. No lleva tenant ficticio. |
| `subscriptions` | `businesses`, versión publicada de `subscription_plans` | N:1 contractual con comercio y plan/version exactos; UNIQUE(`business_id,id`). UNIQUE parcial por comercio para estados contractuales no finalizados; una suscripción operativa por comercio. El estado autoritativo es del plano de control, no RLS comercial. |
| `subscription_periods` | `subscriptions`, versión exacta de plan | 1:N por contrato; UNIQUE(`subscription_id,period_number`) y claves candidatas tenant-safe. FK compuesta demuestra coincidencia contrato/comercio/plan. Intervalos semiabiertos sin solapamiento para el mismo comercio, incluso entre contratos históricos. |
| `subscription_invoices` | `businesses`, `subscriptions`, `subscription_periods` | N:1 con comercio, contrato y período; tupla compuesta demuestra que el período pertenece a la suscripción y tenant. UNIQUE de numeración por emisor/serie/tipo/número y una factura base por período/tipo; documentos emitidos inmutables y correcciones compensatorias. |
| `subscription_payments` | `businesses`, contrato/cuenta de proveedor o referencia manual autorizada | N:1 contractual; UNIQUE por proveedor + cuenta + ambiente + referencia externa cuando aplique, y clave idempotente. Validar firma, cuenta, ambiente, importe, moneda y estado; no mezclar con ledgers comerciales del tenant. |
| `subscription_payment_applications` | `subscription_payments`, `subscription_invoices` | N:M mediante aplicaciones; FK compuestas con `business_id` demuestran mismo comercio. UNIQUE idempotente; importe positivo, misma moneda en v1 y sumas no superiores a pago confirmado/saldo exigible. Locks deterministas y compensaciones append-only para reversiones. |
| `subscription_events` | `subscriptions`, actor humano/principal de servicio tipado | 1:N append-only; FK prueba que comercio coincide con contrato; secuencia única por suscripción e idempotencia por transición. Proyección de estado y evento se escriben en la misma transacción. |
| `subscription_notices` | `subscription_events`, contrato/comercio y destinatario lógico | Aviso lógico por evento/tenant/tipo/destinatario/versión; UNIQUE idempotente. Se materializa por servicio confiable en `notifications`; no expone tabla G/X al tenant. Resolver destinatarios contra membresías/permisos vigentes. |
| `subscription_access_grants` | `businesses`, `subscriptions`, `business_device_registrations` | Grant de plano G/X vinculado a tenant/contrato y dispositivo registrado en el mismo tenant. FK compuesta debe demostrar tenant-dispositivo-membresía; secuencia única por dispositivo y expiración ≤72 h desde confirmación server-side. No permite extensión local ni altera estado contractual. |
| `subscription_retention_jobs` | `businesses`/contrato y motor común de jobs si existe | Trabajo G/X por tenant + tipo + ventana/objetivo; UNIQUE parcial de ejecución activa. Claim/lease, heartbeat, recuperación y lotes idempotentes. Reutilizar motor común; no asumir que existe una tabla física de jobs. |
| `subscription_retention_events` | `subscription_retention_jobs`, expediente/contrato de retención | 1:N append-only; secuencia e idempotencia por expediente/tenant. Conserva corte, política/version, actor/worker, autorización, hold legal, alcance y resultado. No borrar por vencimiento sin evaluar hold. |
| `subscription_adjustments` | `businesses`, contrato/factura afectada y documento correctivo cuando aplique | Ajuste G/H sujeto a aprobación del mecanismo contractual; UNIQUE por referencia/tipo/idempotencia. No reescribe snapshots ni usa importes negativos libres; si no se habilita, no se materializa. |
| `subscription_backup_jobs` | `businesses`/tenant y job de infraestructura común si se conserva | Entidad opcional G/X; no duplicar motor general de jobs. Si se conserva, FK/correlación a ejecución real de infraestructura, alcance + punto temporal + tipo únicos e idempotencia. No almacena credenciales ni secretos. |

### 19.1 Fronteras y restricciones comunes del plano SaaS

1. `business_id` en entidades G/H es referencia contractual; no otorga propiedad tenant ni SELECT/INSERT/UPDATE/DELETE directo desde runtime comercial.
2. Planes, contratos, períodos, facturas, pagos, aplicaciones y eventos permanecen bajo servicio/roles de plataforma segregados. `subscription_notices`, grants y jobs son G/X.
3. Las notificaciones tenant se materializan mediante servicio confiable y correlación verificable; RLS tenant no consulta avisos de plataforma.
4. No permitir solapamiento de períodos entre contratos del mismo comercio ni dos contratos operativos simultáneos.
5. Pagos iniciados/pendientes no reactivan; solo pagos confirmados, conciliados y aplicados según política permiten transición autorizada.
6. Restaurar datos del tenant no restaura el estado contractual ni reactiva membresías, dispositivos o grants revocados.
7. Las operaciones offline no se aceptan automáticamente por reloj local; evidencia temporal insuficiente ante suspensión queda en revisión.
8. RPO/RTO, proveedor/región, cifrado/custodia de claves, cuenta de pago y políticas de avisos siguen pendientes; no se eligen aquí.
9. Índices hijos, columnas exactas, tipos, CHECK/EXCLUDE, reglas ON DELETE/UPDATE, RLS/GRANT y pruebas PostgreSQL reales continúan pendientes.

**Resultado de cobertura:** trece entidades con fila individual añadida. La cobertura nominal pasa de 176 a 189 entidades con fila propia; quedan 13 menciones contextuales para revisar.


## 20. Relaciones explícitas de importaciones, archivos, informes, notificaciones, auditoría y alertas — 20/12/2026

Esta sección completa las trece entidades contextuales restantes, usando los diccionarios de importaciones y preferencias, y las revisiones relacionales de archivos/informes y auditoría/alertas/notificaciones. Las referencias polimórficas se tratan como metadatos, nunca como integridad suficiente.

| Entidad | Padre(s) / referencia(s) | Cardinalidad / integridad requerida |
|---|---|---|
| `import_runs` | `businesses`, actor/membresía, `stored_files` opcional, `branches` opcional | Cabecera X/T de lote; FK tenant-safe a comercio; actor debe probar usuario/membresía del mismo tenant; sucursal nullable solo para tipos de alcance comercio y obligatoria para stock inicial; archivo privado opcional con FK (`business_id,source_file_id`) → `stored_files(business_id,id)`. UNIQUE tenant/id y clave idempotente; el lote conserva tipo, mapeo, estado y resultado, no duplica datos de negocio. |
| `import_rows` | `import_runs`; destino de negocio tipado por tipo de importación | 1:N por lote; FK compuesta tenant-safe al run; UNIQUE por run + número de fila/clave de origen y clave idempotente de efecto. La referencia a producto/cliente/proveedor/movimiento debe ser tipada y compatible con `import_type`; no usar `target_type/target_id` como única FK. Los efectos de negocio se confirman una sola vez y el detalle conserva resultado/error saneado. |
| `stored_files` | `businesses`; propietarios tipados cuando corresponda | Registro común X/T de metadatos de objeto privado. PK `id`; UNIQUE(`business_id,id`); UNIQUE por proveedor + bucket/contenedor + object key + versión física. Tenant propietario obligatorio; referencia de propietario debe ser FK concreta o validación de servicio/trigger, nunca par polimórfico como única integridad. No compartir objeto entre tenants; metadatos no autorizan descarga. |
| `report_runs` | `businesses`, actor/membresía; sucursales autorizadas como snapshot | Ejecución lógica de consulta; UNIQUE(`business_id,id`) y UNIQUE(`business_id,idempotency_key`). FK compuesta a actor/membresía que pruebe correspondencia usuario-tenant. Snapshot inmutable de definición/versión, filtros, corte, zona horaria y sucursales autorizadas; no crear puente de sucursales por ejecución sin necesidad probada. Reautorizar antes de cada página, impresión, publicación y descarga. |
| `report_exports` | `report_runs`, `stored_files` | 1:N por ejecución; FK compuestas (`business_id,report_run_id`) y (`business_id,stored_file_id`). UNIQUE tenant/id e idempotencia propia. Si archivo 1:1, UNIQUE tenant/stored_file_id; variantes de exportación deben quedar explícitas. El estado del artefacto es independiente del estado de la consulta. |
| `notifications` | Evento de origen tipado/correlacionado; destinatario inequívoco; tenant cuando corresponda | Intención lógica X/T, no entrega ni atención. UNIQUE(`business_id,id`) para ámbito tenant e idempotencia por origen lógico + destinatario + tipo/versión. Referencia a alerta/ejecución/aviso debe ser tipada o validada por servicio; ámbito global/plataforma separado, sin tenant ficticio. |
| `notification_preferences` | `businesses`, `users`; membresía validada por servicio | Configuración T con PK/UNIQUE(`business_id,user_id,channel,event_type`). `user_id` referencia identidad global; verificar que el usuario tiene o tuvo relación válida con el comercio. No inventar FK directa a membresía porque puede haber historia/reingreso y la PK vigente no contiene membership_id. No tiene FK directa a notificaciones ni entregas; se consulta al resolver canales. |
| `notification_groups` | `businesses` | Grupo/lista de distribución T; UNIQUE(`business_id,id`) y UNIQUE(`business_id,code`). No es rol, no concede permisos ni sucursales. Baja lógica conserva asignaciones/historial; grupos inactivos no resuelven nuevas entregas. |
| `notification_group_memberships` | `notification_groups`, `business_memberships` | N:M tenant-safe; FK compuestas a grupo y membresía del mismo comercio; unicidad parcial de asignación vigente. Revocación conserva historia y no concede acceso; la elegibilidad se revalida al resolver cada destinatario. |
| `notification_deliveries` | `notifications`, destinatario/canal efectivo | 1:N por notificación; FK compuesta tenant-safe a notificación; UNIQUE por notificación + canal + destinatario efectivo + clave lógica/secuencia de intento. Claim/lease evita despachos simultáneos; webhook verificado/idempotente; estado de entrega no modifica atención ni estado de alerta. |
| `audit_events` | `businesses`/ámbito global, `branches` opcional, actor humano o principal de servicio tipado | Ledger append-only H/T o G/H con ámbitos excluyentes; UNIQUE tenant/id y tenant/secuencia para ámbito comercial, secuencia global separada. Actor humano debe probar correspondencia usuario-membresía-comercio; worker debe ser principal registrado. Recurso polimórfico solo metadato descriptivo, no FK ni autorización. INSERT por servicio; UPDATE/DELETE ordinarios denegados. |
| `security_alerts` | `businesses`, política/versión, sucursal opcional y origen tipado | Alerta tenant-scoped; UNIQUE(`business_id,id`); FK compuestas a política/versión/sucursal del mismo tenant y origen tipado cuando exista. Severidad inicial inmutable; deduplicación limitada a regla/versión/tenant/alcance/tipo/ventana/episodio, permitiendo nuevos episodios tras resolución. La notificación o lectura no atiende ni cierra alerta. |
| `security_alert_recipient_assignments` | Etapa/versión de política; exactamente uno entre membresía/usuario, rol o grupo | Asignación tenant-safe a etapa y versión coherentes. Destino tipado mediante FK separadas y CHECK XOR, o tablas puente tipadas; nunca `target_id` polimórfico como única integridad. Registrar prioridad, principal/respaldo, vigencia y alcance; revalidar membresía, permiso, canal y sucursal al ejecutar. |

### 20.1 Reglas transversales de archivos, notificaciones y seguridad

1. La identidad de archivo y su object key no son autorización. Los objetos son privados; el servicio valida propietario, tenant, sensibilidad, permiso y vigencia antes de servir.
2. Las FK entre importación, archivo, ejecución de informe y exportación incluyen `business_id`; no se permiten referencias cruzadas entre tenants.
3. `import_rows` conserva trazabilidad, no una segunda fuente de verdad; el destino se referencia de forma tipada según el tipo de lote.
4. `report_runs` y `report_exports` reutilizan el flujo común de trabajo; no se crea cola, historial de exportación ni scheduler duplicado.
5. `notifications` y `notification_deliveries` son ciclos distintos; reintentar canal no crea otra notificación lógica.
6. `notification_groups` son listas de distribución, no roles ni permisos. Preferencias no reemplazan consentimiento ni avisos obligatorios.
7. `audit_events` distingue tenant y plataforma; la retención append-only prevalece sobre cascadas y la referencia a recurso no puede ser polimórfica libre como única integridad.
8. `security_alert_recipient_assignments` requiere exactamente un destino tipado; la resolución de grupos/roles/membresías ocurre en servidor y no confiere acceso.
9. Proveedores de storage/mensajería, cifrado/custodia, antimalware, revocación de URL firmada y política legal de retención continúan pendientes.
10. Índices hijos, columnas exactas, tipos, CHECK/XOR, reglas ON DELETE/UPDATE, RLS/GRANT y pruebas PostgreSQL reales continúan pendientes.

**Resultado de cobertura:** trece entidades con fila individual añadida. La cobertura nominal alcanza 202 entidades con fila propia sobre el inventario de 202; no quedan entidades solo contextuales. Esto cierra la cobertura nominal documental, no la certificación física ni la ejecución.


## 23. Auditoría de cierre relacional de gastos — 21/12/2026

La auditoría [AUDITORIA_CIERRE_RELACIONAL_GASTOS_2026-12-21.md](AUDITORIA_CIERRE_RELACIONAL_GASTOS_2026-12-21.md) coteja las relaciones conceptuales del dominio con los diccionarios físicos de gastos, caja/fondos y compras.

Dictamen: la dirección de las relaciones está documentada, pero no hay tuplas FK completas ni claves candidatas verificadas para las cabeceras de `expenses`, `expense_payments` y `expense_allocations`. `expense_payment_components` tiene campos parciales y su ordinal canónico es `component_sequence`; caja/fondos debe seguir referenciando al componente como fuente, sin FK inversa. `acquisition_cost_allocations` conserva su contrato separado y no debe confundirse con `expense_allocations`.

La auditoría enumera las relaciones pendientes, las invariantes tenant-safe, las exclusiones entre ledgers, las restricciones agregadas y las pruebas transaccionales requeridas. No inventa columnas ni declara constraints existentes. El dominio sigue físicamente incompleto y M06 permanece bloqueado.


## 24. Auditoría de cierre relacional SaaS — 21/12/2026

La auditoría [AUDITORIA_CIERRE_RELACIONAL_SAAS_2026-12-21.md](AUDITORIA_CIERRE_RELACIONAL_SAAS_2026-12-21.md) coteja las relaciones de planes/versiones, suscripciones, períodos, facturas, pagos, aplicaciones y eventos contractuales.

Dictamen: las relaciones y claves candidatas están descritas como requisitos de diseño, pero no hay evidencia de columnas físicas completas, FK/UNIQUE/índices materializados ni DDL ejecutable. Se requiere demostrar coincidencia tenant-safe en contrato/período/factura/pago/aplicación, evitar solapamientos de períodos y contratos operativos, y proteger los acumulados de aplicaciones bajo concurrencia. Las restricciones agregadas no se resuelven con FK ni CHECK de fila aislado.

La auditoría también delimita G/H frente a G/X, exige proyección/API para acceso tenant, mantiene pendientes GRANT/RLS ejecutables y registra pruebas relacionales/transaccionales sin ejecutar. No inventa columnas ni habilita M06.


## 25. Conciliación cruzada de moneda y seguridad — 21/12/2026

La auditoría [AUDITORIA_CONCILIACION_CRUZADA_MONEDA_SEGURIDAD_2026-12-21.md](AUDITORIA_CONCILIACION_CRUZADA_MONEDA_SEGURIDAD_2026-12-21.md) coteja moneda funcional tenant, catálogo global de monedas, gastos, ledgers de caja/fondos, moneda contractual SaaS y el puente de avisos de plataforma a notificaciones tenant.

Dictamen: no hay contradicción entre ARS predeterminado para comercios argentinos y la moneda contractual SaaS pendiente; son dominios separados. La FK de `business_settings.functional_currency_code` y las FK de todas las columnas monetarias tenant al catálogo `currency_definitions` deben formalizarse en diccionarios fuente. Los documentos tenant conservan moneda snapshot y en v1 coinciden con moneda funcional vigente al confirmar; el SaaS no hereda ese valor. Gastos/pagos/componentes/asignaciones no admiten conversión implícita y las cabeceras físicas de gasto/pago siguen incompletas.

En seguridad, `subscription_notices` G/X solo se materializa por servicio confiable en `notifications` X/T, con idempotencia y destinatario revalidado. El permiso `subscription.payment_review.request_own` queda limitado a solicitud self y proyección pública; no habilita acceso directo G/H/G/X ni acciones de conciliación o reembolso. Materialización, grants, proyecciones, RLS/GRANT y pruebas siguen pendientes. No se habilita M06.


## 26. Auditoría de integridad transversal de ledgers financieros — 21/12/2026

La auditoría [AUDITORIA_INTEGRIDAD_TRANSVERSAL_LEDGERS_FINANCIEROS_2026-12-21.md](AUDITORIA_INTEGRIDAD_TRANSVERSAL_LEDGERS_FINANCIEROS_2026-12-21.md) coteja ventas, cobros, obligaciones, créditos de clientes, compras, pagos, créditos de proveedor, caja, fondos, transferencias, gastos y compensaciones.

Dictamen: el modelo separa documento, obligación, pago/cobro, componente, aplicación, crédito y movimiento de fondos; los ledgers confirmados son append-only y los errores se compensan. La lectura de diccionarios distingue receivable_applications (aplicaciones de cobros) de customer_credit_ledger (aplicaciones del crédito comercial); no se demuestra duplicación del mismo asiento. Deben cerrarse CHECK por tipo, FK fuente/destino, moneda, elegibilidad del crédito y acumulados concurrentes. También falta formalizar y probar la exclusión concurrente entre cash_movements y fund_movements para un mismo componente.

Se requiere cerrar la cobertura de fuentes tipadas de cobros iniciales/posteriores, pagos a proveedor, gastos y reversos; en transferencias la unicidad debe distinguir fuente, lado/dirección y etapa, incluyendo recepciones parciales. Las sumas de componentes, aplicaciones, créditos y compensaciones exigen transacciones/locks y pruebas agregadas; no quedan demostradas por FK o CHECK de fila aislado. Se agregan M06-B23 a M06-B25. No hay DDL, ejecución PostgreSQL ni pruebas; M06 continúa bloqueado.


## 27. Matriz de fuentes tipadas de caja y fondos — 21/12/2026

La [matriz de fuentes tipadas de caja y fondos](MATRIZ_FUENTES_TIPADAS_CAJA_FONDOS_PRE_DDL_2026-12-21.md) enumera las fuentes previstas de cash_movements y fund_movements, su hecho origen, dirección/etapa, unicidad y controles especiales para componentes, transferencias y liquidaciones.

Se confirma que cash_movements referencia eventos de transferencias físicas para distinguir despacho y recepciones parciales; fund_transfers requiere dos lados únicos por dirección; cash_fund_transfers utiliza cabecera más tipo/dirección/etapa y no puede habilitar recepciones parciales repetibles sin fuente de evento tipada. settlement_items conserva la inclusión única de componentes y settlement/adjustment son fuentes de movimientos de fondos diferenciadas.

Hallazgo añadido: supplier_credit_entry_id en fund_movements debe quedar limitado a un asiento que represente dinero efectivamente recibido. Un crédito comercial a favor para futuras compras no es entrada de caja/fondos; un pago no liquidado tampoco crea entrada ni crédito ficticio. La exclusión debe validarse por tipo y bajo concurrencia. La matriz complementa M06-B25; no habilita DDL ni M06.


## 28. Conciliación de fuentes de crédito de clientes y proveedores — 21/12/2026

La sección 10 de [MATRIZ_FUENTES_TIPADAS_CAJA_FONDOS_PRE_DDL_2026-12-21.md](MATRIZ_FUENTES_TIPADAS_CAJA_FONDOS_PRE_DDL_2026-12-21.md) coteja los eventos de customer_credit_ledger y supplier_credit_ledger con las aplicaciones de obligaciones y los ledgers de caja/fondos.

Se precisa que receivable_applications registra aplicaciones de cobros (cobro posterior o componente inicial), mientras customer_credit_ledger registra el consumo del crédito comercial mediante credit_applied. No se demuestra duplicación del consumo. Sin embargo, el contrato de reversión de devoluciones menciona ambos mecanismos para revertir una aplicación de crédito, pero el discriminador de receivable_applications solo tipa fuentes de cobro. Debe aclararse si la reversión del crédito es exclusiva del ledger o si existe un asiento compensatorio vinculado en receivable_applications; si ambos, deben conciliarse sin doble efecto sobre la obligación. Para proveedores, payable_applications es la única fuente de aplicación del crédito y supplier_credit_ledger no contiene un evento credit_applied duplicado.

Se requiere cerrar CHECK/XOR y FK por evento, signos, fuentes obligatorias/prohibidas, titular, moneda, elegibilidad y acumulados. supplier_credit_entry_id en fund_movements solo puede apuntar a un reintegro monetario efectivamente recibido; nunca a crédito comercial para compras futuras. No se habilita DDL ni M06.


## 29. Orden de locks y atomicidad de operaciones financieras — 21/12/2026

La [auditoría de orden de locks y outbox financiero](AUDITORIA_ORDEN_LOCKS_OUTBOX_FINANZAS_2026-12-21.md) coteja el orden propuesto en el contrato de integridad agregada de compras con la secuencia del contrato de reversión de devoluciones y el modelo de comandos offline.

Dictamen: los contratos establecen locks deterministas e idempotencia, pero aún no hay una precedencia global única conciliada para venta/devolución, inventario/costo, obligaciones/créditos, pagos, caja/fondos y Club. La secuencia de reversión de devoluciones coloca crédito/aplicaciones antes de inventario/costo, mientras el orden de compras ubica inventario/costo antes de obligaciones/pagos; se requiere una matriz global y pruebas de deadlocks antes de implementar.

La outbox durable de Android es local. No demuestra una outbox transaccional del servidor: el inventario no acredita tabla/contrato/worker server-side, aunque varios documentos mencionan publicación recuperable. Se debe decidir si se reutiliza un registro existente o se incorpora un mecanismo físico, conciliado con matriz maestra, sincronización, auditoría y notificaciones. No se crea entidad ni se cambia el orden de locks en esta etapa. Se refinan M06-B15 a B18; M06 sigue bloqueado.


La auditoría específica registra además M06-B26 (precedencia global de locks) y M06-B27 (outbox transaccional server-side). Estos controles refinan los requisitos transaccionales generales; no constituyen evidencia de ejecución ni de una tabla outbox existente.


## 30. Contrato global de orden de locks y publicación recuperable — 21/12/2026

Se establece como referencia transversal [CONTRATO_GLOBAL_ORDEN_LOCKS_PUBLICACION_EVENTOS_2026-12-21.md](CONTRATO_GLOBAL_ORDEN_LOCKS_PUBLICACION_EVENTOS_2026-12-21.md). La precedencia es: (0) idempotencia/ingreso; (1) contexto tenant y políticas; (2) documentos fuente/destino y detalles por rango fijo; (3) maestros comerciales; (4) inventario; (5) costo; (6) obligaciones/aplicaciones/crédito; (7) caja/fondos; (8) Club; (9) auditoría, notificaciones y resultado terminal. Se bloquean solo clases necesarias, siempre en ese orden y con claves estables.

Los contratos de compras, reversión de devoluciones, Club, sincronización offline, ventas/cobros y caja/fondos se alinean con esa precedencia. No se considera cerrada la implementación hasta ejecutar pruebas cruzadas de concurrencia, deadlocks, reintentos, filas inexistentes y workers.

Para v1, sync_operations es ingreso idempotente; audit_events es auditoría; notifications y notification_deliveries son el mecanismo recuperable para notificaciones. No se agrega outbox genérica. Las integraciones externas no definidas quedan diferidas; no deben reutilizarse entidades con semántica distinta. M06-B26 y B27 permanecen como bloqueantes de ejecución/cierre.


## 31. Alineación de la revisión de notificaciones con publicación recuperable — 21/12/2026

La mención histórica a una outbox transaccional server-side en §29 y en auditorías previas queda superada por §30 y por el contrato global: **v1 no incorpora una outbox genérica**. Para notificaciones, `notifications` se inserta junto con el hecho de dominio; `notification_deliveries` mantiene claim/lease, idempotencia, reintentos y resultado por canal. `audit_events` no es cola; `sync_operations` no es publicación saliente; `subscription_notices` se materializa mediante servicio confiable.

El cierre sigue requiriendo especificación física completa y pruebas de crash/recovery, concurrencia, webhooks duplicados/tardíos, aislamiento tenant/plataforma y RLS. No se declara entrega exactamente-una-vez si el proveedor no ofrece idempotencia externa. M06-B27 permanece abierto. Este addendum no agrega entidades ni modifica el conteo vigente.
