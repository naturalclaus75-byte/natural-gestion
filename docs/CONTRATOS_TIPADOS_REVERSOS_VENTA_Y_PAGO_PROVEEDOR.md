# Contratos tipados de cancelación de venta y reversión de pago a proveedor

**Fecha:** 18 de diciembre de 2026.  
**Estado:** cierre de diseño físico documental. No es DDL ni implementación.  
**Objetivo:** resolver los dos anclajes bloqueantes sin editar documentos financieros confirmados, sin confundir una cancelación con una devolución y sin recurrir a referencias polimórficas.

## 1. Decisiones de modelado

Se incorporan ocho entidades tenant-scoped: `sale_reversals`, `sale_reversal_items`, `sale_reversal_refund_components`, `receivable_adjustments`, `supplier_payment_reversals`, `supplier_payment_reversal_components`, `sale_payment_components` y `sale_fulfillment_events`. El total pasa de 193 a 201 entidades. No se crea una tabla universal de aprobaciones ni un ledger paralelo de auditoría.

Las nuevas entidades son expedientes tipados y append-only al confirmar. Las tablas originales (`sales`, `receivables`, `supplier_payments`, componentes, aplicaciones y ledgers) conservan sus valores originales; el estado visible se deriva de los documentos originales y compensatorios válidos.

## 2. Cancelación de venta confirmada

### 2.1 Entidad `sale_reversals` — B/H

Una fila representa la reversión total de una venta confirmada. No es una devolución de mercadería ni una anulación de borrador.

Campos propuestos:
- `id UUID PK`, `business_id UUID NOT NULL`, `branch_id UUID NOT NULL`, `original_sale_id UUID NOT NULL`.
- `reversal_number BIGINT NOT NULL`, `status TEXT NOT NULL` (borrador, pendiente de aprobación, aprobada/confirmable, confirmada, rechazada o vencida según máquina de estados del dominio).
- `reason_code TEXT NOT NULL`, `reason TEXT NOT NULL`, `evidence_file_id UUID NULL`.
- `original_total_snapshot NUMERIC(24,6) NOT NULL`, `currency_code CHAR(3) NOT NULL`, `original_client_id UUID NULL`.
- `settlement_resolution TEXT NOT NULL`: `refund_to_customer`, `customer_credit` o `no_collection_to_reverse`; esta resolución se aplica al dinero efectivamente cobrado. Los créditos del cliente aplicados a la obligación se restauran siempre mediante reversión de su aplicación original, no se convierten en efectivo. No se permite elegir la resolución sin conciliar todos los cobros/aplicaciones vinculados a la venta.
- `requested_by_membership_id UUID NOT NULL`, `approved_by_membership_id UUID NULL`, `approved_at TIMESTAMPTZ NULL`, `executed_by_membership_id UUID NULL`, `executed_at TIMESTAMPTZ NULL`.
- Evidencia común de aprobación: `approval_policy_version_id UUID NULL`, `approval_policy_rule_id UUID NULL`, `approval_payload_hash CHAR(64) NULL`, `approval_expires_at TIMESTAMPTZ NULL`, `approval_consumed_at TIMESTAMPTZ NULL`.
- `idempotency_key TEXT NOT NULL`, `correlation_id UUID NOT NULL`, `created_at TIMESTAMPTZ NOT NULL`, `confirmed_at TIMESTAMPTZ NULL`.

Claves y relaciones:
- PK `id`; UNIQUE `(business_id,id)`, `(business_id,branch_id,id)`, `(business_id,branch_id,reversal_number)`, `(business_id,idempotency_key)`; índice UNIQUE parcial por `(business_id,original_sale_id)` solo para expedientes no terminales o confirmados que deban reservar la venta. Rechazados/caducados conservan historia sin bloquear una nueva solicitud.
- FK compuesta `(business_id,branch_id,original_sale_id)` a la venta y FK a membresías del mismo comercio.
- Solo una reversión confirmada por venta. Una solicitud rechazada/caducada no consume la unicidad de reversión efectiva; se conserva como expediente histórico.
- La reversión es integral: comprende el total de la venta y todos sus renglones. Correcciones parciales de mercadería o importe siguen el flujo de devolución/ajuste específico, no este documento.
- No se admite revertir una venta que ya tenga devolución confirmada, entrega/retirada acreditada, consumo/beneficio irreversible, ni efectos posteriores incompatibles. Si la mercadería ya fue entregada al cliente, corresponde `sale_returns`, no cancelación. Para ventas directas, la elegibilidad exige eventos `handover_not_completed` con evidencia para la totalidad de cada renglón y cero eventos `handover_confirmed`; la ausencia de eventos es estado desconocido y bloquea. Una venta vinculada a `delivery_sales` se considera entregada y no admite esta cancelación.
- La elegibilidad física debe derivarse de evidencia autoritativa de entrega/retirada y no de un checkbox libre. Si el flujo de venta no puede demostrar que la mercadería sigue bajo custodia del comercio, la reversión queda bloqueada para revisión y no se presume que el producto volvió al stock.

### 2.2 Efectos compensatorios

La confirmación se realiza en una transacción lógica única o mediante outbox transaccional recuperable e idempotente:

1. **Venta e inventario:** insertar movimientos compensatorios positivos por cada renglón inventariable, con FK tipada a `sale_reversals` y al `sale_item` original. Solo se reincorpora cantidad que se demuestre físicamente bajo custodia del comercio y apta para stock. Se revierten los eventos de costo vinculados sin recalcular el costo histórico original. Si no se puede probar disponibilidad física, no se confirma esta reversión.
2. **Obligación de cliente:** insertar exactamente un `receivable_adjustments` por la obligación original, por el saldo bruto a cancelar, vinculado a `sale_reversals` y `receivables`. Es un asiento compensatorio append-only, no un UPDATE de `receivables`. Su importe se concilia contra obligación original, aplicaciones y reversiones ya existentes.
3. **Cobros/aplicaciones:** cada aplicación a la obligación se compensa con una fila nueva en `receivable_applications` usando `reversal_of_application_id` y la nueva FK `sale_reversal_id`. Si hubo dinero recibido, la resolución debe ser reintegro real mediante movimiento saliente de caja/fondos vinculado al componente original, o crédito explícito al cliente mediante `customer_credit_ledger` con fuente `sale_reversal_id`. No se puede borrar ni reescribir el cobro original. No se puede cancelar una venta dejando el mismo cobro aplicado a otra deuda sin una aplicación nueva, explícita y autorizada.
4. **Caja/fondos:** cada reintegro efectivamente entregado crea un movimiento compensatorio saliente en el ledger correspondiente, con referencia tipada a `sale_reversal_id` y al componente de cobro original; nunca se modifica el movimiento original. Si se elige crédito a favor, no se crea salida de caja.
5. **Club:** revertir puntos generados por la venta mediante los asientos/eventos compensatorios del Club, vinculados a la reversión. Si los puntos ya fueron consumidos, aplicar las reglas existentes de deuda/recuperación; no borrar lotes ni reescribir el ledger. Si el efecto Club no puede compensarse según sus reglas, la reversión queda bloqueada.
6. **Auditoría:** emitir eventos de auditoría para solicitud, aprobación, rechazo, expiración y confirmación, además del expediente tipado. `audit_events` complementa, nunca reemplaza, las relaciones de dominio.

### 2.3 `receivable_adjustments` — H/T

Asiento append-only de ajuste de obligación. En este alcance se crea para la cancelación integral de una venta; futuras clases de ajuste requieren ampliar el catálogo controlado, no aceptar tipos arbitrarios.

Campos:
- `id UUID PK`, `business_id UUID NOT NULL`, `client_id UUID NOT NULL`, `receivable_id UUID NOT NULL`, `sale_reversal_id UUID NOT NULL`.
- `adjustment_type TEXT NOT NULL` con valor inicial `sale_cancellation`; `amount NUMERIC(24,6) NOT NULL`, `currency_code CHAR(3) NOT NULL`, `occurred_at TIMESTAMPTZ NOT NULL`.
- `created_by_membership_id UUID NOT NULL`, `idempotency_key TEXT NOT NULL`, `correlation_id UUID NOT NULL`, `created_at TIMESTAMPTZ NOT NULL`.
- FK compuestas tenant-safe a cliente, obligación y reversión; UNIQUE `(business_id,sale_reversal_id)` y `(business_id,idempotency_key)`.
- El importe no puede superar el saldo cancelable de la obligación y debe conciliar con la reversión total y las aplicaciones compensadas. El saldo de la obligación se deriva incluyendo este asiento.
- La fila no mueve caja, no crea crédito disponible y no modifica el documento de venta.

### 2.4 Hash y actores

El hash canónico cubre tenant, sucursal, venta y renglones completos, importes/moneda, cliente, obligación, aplicaciones/cobros, componentes a reintegrar o acreditar, movimientos de stock/costo, estado de entrega/retirada y efectos Club. Se recalcula antes de ejecutar.

Solicitante, aprobador y ejecutor se registran por separado. Cuando la política exija segundo actor, deben ser membresías distintas. El consumo de la aprobación y todos los efectos compensatorios son atómicos. La misma clave/hash devuelve el resultado persistido; la misma clave con hash distinto es conflicto.

## 3. Reversión de pago a proveedor

### 3.1 Entidad `supplier_payment_reversals` — B/H

Una fila representa una reversión total o parcial de un pago confirmado. El pago original nunca cambia. La reversión puede corresponder a rechazo bancario, devolución del proveedor, error de medio o recuperación de fondos; el motivo y evidencia son obligatorios.

Campos:
- `id UUID PK`, `business_id UUID NOT NULL`, `branch_id UUID NOT NULL`, `supplier_id UUID NOT NULL`, `original_supplier_payment_id UUID NOT NULL`.
- `reversal_number BIGINT NOT NULL`, `status TEXT NOT NULL`, `reason_code TEXT NOT NULL`, `reason TEXT NOT NULL`, `evidence_file_id UUID NULL`.
- `amount NUMERIC(24,6) NOT NULL`, `currency_code CHAR(3) NOT NULL`, `reversal_date DATE NOT NULL`, `recorded_at TIMESTAMPTZ NOT NULL`.
- `requested_by_membership_id UUID NOT NULL`, `approved_by_membership_id UUID NULL`, `approved_at TIMESTAMPTZ NULL`, `executed_by_membership_id UUID NULL`, `executed_at TIMESTAMPTZ NULL`.
- Los cinco campos comunes de aprobación: versión, regla, hash SHA-256 canónico, vencimiento y consumo.
- `idempotency_key TEXT NOT NULL`, `correlation_id UUID NOT NULL`, `created_at TIMESTAMPTZ NOT NULL`, `confirmed_at TIMESTAMPTZ NULL`.

Claves y reglas:
- UNIQUE `(business_id,id)`, `(business_id,branch_id,id)`, `(business_id,branch_id,id,original_supplier_payment_id,supplier_id,currency_code)`, `(business_id,idempotency_key)`, `(business_id,branch_id,reversal_number)`.
- FK compuesta a pago original por comercio, sucursal pagadora, proveedor y moneda. La sucursal de reversión coincide con la sucursal pagadora original, salvo transferencia/reintegro intersucursal explícitamente modelado y autorizado.
- Reversión parcial permitida; la suma confirmada de reversión no supera el importe original ni el importe disponible de cada componente.
- No se revierte un pago ya revertido en su totalidad. No se permite revertir una reversión.
- La reversión no se considera efectiva hasta conciliar las aplicaciones, créditos y componentes de fondos afectados.

### 3.2 `supplier_payment_reversal_components` — B/H

Detalle que asigna el importe revertido a componentes concretos del pago original.

Campos:
- `id UUID PK`, `business_id UUID NOT NULL`, `branch_id UUID NOT NULL`, `supplier_payment_reversal_id UUID NOT NULL`, `original_supplier_payment_id UUID NOT NULL`, `original_supplier_payment_component_id UUID NOT NULL`, `supplier_id UUID NOT NULL`.
- `amount NUMERIC(24,6) NOT NULL`, `currency_code CHAR(3) NOT NULL`, `settlement_type TEXT NOT NULL` (`cash_refund` / `supplier_account_credit` / `payment_not_settled`), `returned_fund_account_id UUID NULL`, `returned_cash_session_id UUID NULL`, `idempotency_key TEXT NOT NULL`, `correlation_id UUID NOT NULL`, `created_at TIMESTAMPTZ NOT NULL`.
- FK compuestas: `(business_id,branch_id,supplier_payment_reversal_id,original_supplier_payment_id,supplier_id,currency_code)` a la reversión y `(business_id,branch_id,original_supplier_payment_id,original_supplier_payment_component_id)` al componente del mismo pago; FK a cuenta de fondos/sesión y membresías que correspondan. UNIQUE `(business_id,idempotency_key)` y `(business_id,supplier_payment_reversal_id,original_supplier_payment_component_id)`; el detalle conserva correlación.
- `settlement_type='cash_refund'` exige exactamente una cuenta de fondos o sesión de caja receptora válida; la entrada se registra solo al recibir efectivamente el dinero. `settlement_type='supplier_account_credit'` exige que ambos destinos de caja/fondos sean NULL y crea un crédito positivo a favor del comercio, disponible para futuras compras al mismo proveedor. `settlement_type='payment_not_settled'` exige ambos destinos NULL, evidencia verificable de rechazo/no liquidación y un componente electrónico cuyo movimiento de salida no esté confirmado; el movimiento pendiente se cierra como `reversed`, sin entrada de fondos ni crédito. Una misma porción no puede registrarse simultáneamente como dinero recibido y crédito de cuenta; la exclusión entre tablas se valida bajo bloqueo del componente en la misma transacción de dominio, con trigger diferible o control equivalente. El reintegro puede dividirse por componentes, pero el acumulado por componente original no supera su importe. La solicitud no acredita dinero ni crédito.
- Cada componente genera como máximo un efecto compensatorio de fondos por porción revertida; el ledger de caja/fondos referencia esta fila como fuente, sin FK inversa desde el detalle.

### 3.3 Compensación de obligaciones y créditos

- Por cada `payable_applications` del pago original, insertar aplicación compensatoria con `reversal_of_application_id` y nueva FK `supplier_payment_reversal_id`; el total revertido de aplicaciones debe corresponder a la parte del pago revertida.
- Los excedentes/anticipos que originaron `supplier_credit_ledger` se compensan con un asiento negativo `reversal`, con `source_supplier_payment_reversal_id` y `reversal_of_entry_id` al asiento original. Si el proveedor devuelve el importe como crédito para compras futuras, se registra un asiento positivo `payment_reversal_credit_issued` vinculado al componente de reversión; si lo devuelve en dinero, se registra solo la entrada de caja/fondos. El crédito nuevo se aplica a futuras obligaciones mediante `payable_applications`, nunca mediante un segundo asiento de aplicación.
- La suma de aplicaciones compensadas, crédito revertido y porciones no aplicadas debe conciliar exactamente con el importe de la reversión. No se permite crear deuda duplicada ni crédito negativo por concurrencia.
- La entrada de caja/fondos por reintegro en dinero referencia `supplier_payment_reversal_components` y se registra al acreditarse. El crédito de proveedor para futuras compras se reconoce mediante `payment_reversal_credit_issued` cuando el proveedor lo confirma/documenta, sin movimiento de fondos. Un pago rechazado antes de liquidarse cierra el movimiento saliente pendiente como `reversed`, sin generar entrada ni crédito. Ninguna porción puede generar más de uno de estos destinos.
- No se confunde la reversión de un pago con una nota de crédito comercial del proveedor ni con una devolución física de mercadería. Esos procesos conservan sus documentos y efectos propios.

### 3.4 Hash y actores

El hash cubre tenant, sucursal, proveedor, pago original, importe y moneda, componentes, aplicaciones, créditos excedentes, cuentas/canales receptores y evidencia del rechazo/reintegro. Se recalcula al ejecutar. Solicitante, aprobador y ejecutor son distintos cuando la política lo exige; aprobación, consumo y asientos compensatorios se confirman atómicamente.

## 4. FK, índices, RLS y permisos

- Todas las relaciones usan FK compuestas con `business_id`; no hay referencias polimórficas `source_type/source_id` para los expedientes nuevos.
- Claves candidatas mínimas: `sales(business_id,branch_id,id)`; `receivables(business_id,client_id,id)`; `sale_reversals(business_id,branch_id,id,original_sale_id)`; `supplier_payments(business_id,branch_id,id,supplier_id,currency_code)`; `supplier_payment_reversals(business_id,branch_id,id,original_supplier_payment_id,supplier_id,currency_code)`; `supplier_payment_reversal_components(business_id,branch_id,id)`.
- Índices: reversión por comercio/venta y estado; índice UNIQUE parcial de venta activa; ajustes por comercio/obligación/fecha; reversión de pago por comercio/proveedor/fecha y pago original; componentes por reversión y componente original; índices de soporte de cada FK.
- RLS habilitado y forzado, tenant + sucursal de origen/ejecución. Lectura consolidada requiere permiso explícito; INSERT solo por servicio de dominio; UPDATE/DELETE runtime denegados en expedientes confirmados y asientos.
- Permisos atómicos diferenciados: `sales.read` consulta; `sales.cancel` solicita/ejecuta la cancelación; `sales.cancel.approve` aprueba cuando la política exige segundo actor. Para pagos a proveedor, `supplier_payments.reverse` solicita/ejecuta y `supplier_payments.reverse.approve` aprueba. `supplier_payments.register` no habilita reversión; `sales.returns.*` no habilita cancelación. Los dos permisos de aprobación son especiales, de alcance `branch`, con delegación especial explícita, no se incluyen en plantillas y nunca permiten ejecutar. El catálogo y matrices contienen 202 códigos; esta especificación no concede grants.
- Las extensiones de aprobación conservan FK tenant-safe a versión/regla y membresías del mismo comercio. Hash, vencimiento y consumo siguen el contrato común de aprobaciones.
- Registrar eventos de auditoría de solicitud, aprobación, rechazo, expiración, ejecución y conflicto. La auditoría no sustituye los expedientes ni los ledgers.

## 5. Concurrencia y pruebas de aceptación

1. Dos solicitudes simultáneas de cancelación de una misma venta no pueden confirmar más de una reversión.
2. Una venta con devolución confirmada, entrega/retirada acreditada o efectos Club no compensables no puede cancelarse por este flujo.
3. Una venta sin evidencia autoritativa de que la mercadería sigue bajo custodia no reincorpora stock ni se revierte.
4. La cancelación genera exactamente un ajuste de obligación y compensa todas las aplicaciones/cobros; una falla en cualquier efecto revierte la transacción completa.
5. Reembolso de dinero genera salida de caja/fondos; crédito a favor no genera salida. Nunca ambos por la misma porción.
6. Los puntos se compensan conforme al ledger del Club; no se borran lotes ni movimientos originales.
7. Repetir la misma clave/hash devuelve el resultado; misma clave con hash distinto es conflicto.
8. Dos reversiones parciales simultáneas de un pago bloquean el pago y sus componentes en orden determinista; el acumulado no supera total ni saldo de cada componente.
9. Cada aplicación de proveedor se revierte como máximo por su importe pendiente; no se revierte una aplicación ya compensada.
10. El crédito excedente se revierte una sola vez y el saldo del proveedor no se vuelve negativo.
11. El reintegro de fondos no se acredita por crear la solicitud; requiere movimiento confirmado y conciliable.
12. Un usuario sin alcance de la sucursal pagadora/origen o sin permiso específico no puede leer ni ejecutar la reversión.

## 6. Límites y pendientes previos al DDL

- El estado de entrega/retirada queda anclado en `sale_fulfillment_events` para ventas directas y en `order_deliveries` + `delivery_sales` para pedidos web; las condiciones de prueba y FK se detallan en §7.7. Sin evidencia autoritativa la cancelación permanece bloqueada.
- El cotejo documental de FK de inventario, costo, caja/fondos, cobros/créditos, aplicaciones de proveedor y Club está cerrado en §7 y en la matriz relacional. Antes del DDL resta traducir las claves candidatas, CHECK, índices, restricciones agregadas y políticas RLS a SQL ejecutable y validarlas en PostgreSQL.
- El catálogo, la matriz técnica y la matriz de segregación se conciliaron con 202 códigos únicos, sin faltantes, adicionales ni duplicados; incluye los permisos de aprobación de reversos, no asignados por defecto a plantillas.
- Los umbrales monetarios, reglas anti-fraccionamiento y vencimientos continúan sujetos a la definición comercial ya pendiente.
- Todo lo anterior es especificación documental. No existen tablas, columnas, triggers, RLS SQL, API ni funciones implementadas.


## 7. Cierre del cotejo de relaciones físicas con ledgers — 18 de diciembre de 2026

El cotejo de diccionarios identifica que los ledgers existentes exigen FK fuente tipadas y unidireccionales; por eso una cabecera de reversión no basta para identificar cada efecto por renglón/componente. Se agregan dos detalles de dominio, no un ledger nuevo:

### 7.1 `sale_reversal_items` — B/H

Un renglón por cada `sale_item` de la venta, inventariable o no, para acreditar cobertura integral del documento. Campos: `id`, `business_id`, `branch_id`, `sale_reversal_id`, `original_sale_id`, `original_sale_item_id`, `product_id`, `tracks_stock_snapshot`, `quantity_base`, `base_unit_id`, `unit_cost_snapshot`, `original_inventory_movement_id`, `original_cost_event_id`, `created_at`, `idempotency_key`, `correlation_id`. Claves candidatas UNIQUE `(business_id,branch_id,id)`, `(business_id,sale_reversal_id,original_sale_item_id)` y `(business_id,idempotency_key)`. FK compuestas garantizan misma venta, sucursal, producto, renglón, movimiento y evento de costo originales. Cantidad igual a la cantidad originalmente salida; solo se admite si existe evidencia de custodia/recepción física apta para inventario. El servicio genera como máximo un movimiento y un evento de costo compensatorios por detalle.

### 7.2 `sale_reversal_refund_components` — B/H

Detalle de reintegros monetarios de una cancelación cuyo `settlement_resolution='refund_to_customer'`. Campos: `id`, `business_id`, `branch_id` (sucursal de ejecución), `sale_reversal_id`, `original_sale_id`, `refund_source_type`, `original_payment_branch_id UUID NULL`, `original_payment_id UUID NULL`, `original_application_id UUID NULL`, `original_sale_payment_component_id UUID NULL`, `refund_sequence INTEGER NOT NULL`, `refund_payment_method_id`, `refund_fund_account_id`, `refund_cash_session_id`, `amount`, `currency_code`, `idempotency_key`, `correlation_id`, `created_at`. CHECK/XOR exige `original_sale_payment_component_id` para `sale_payment_component`, o `original_payment_id` + `original_application_id` + `original_payment_branch_id` para `receivable_application`; la sesión/cuenta usa la sucursal de ejecución. Cada cobro original puede distribuirse en uno o más componentes de reintegro. El importe por cobro no puede superar la suma de aplicaciones compensadas a la obligación de esa venta más cualquier importe no aplicado asignado explícitamente a la venta. El medio de reintegro se elige y autoriza de forma explícita; no se presume que deba coincidir con el medio original. El reembolso en efectivo exige sesión abierta de sucursal; reintegro electrónico/bancario exige cuenta de fondos válida. La solicitud no acredita el reintegro.

### 7.3 FK concretas por ledger

- **Inventario:** ampliar `inventory_movements` con `sale_reversal_item_id` y `movement_type='sale_reversal'`; FK a `sale_reversal_items(business_id,branch_id,id)`, producto/sucursal consistentes. Cada fila referencia además `reversal_of_movement_id` al movimiento `sale_issue` original del mismo producto/sucursal. CHECK XOR: la fuente `sale_reversal_item_id` es obligatoria para `sale_reversal`; la referencia autorreferente identifica el movimiento compensado. Índice UNIQUE parcial por detalle. No usar solo `movement_type='reversal'` genérico.
- **Costo:** ampliar `product_cost_events` con `sale_reversal_item_id`; `event_type='reversal'` conserva `reversal_of_event_id` al evento de costo original y FK tipada al detalle de reversión. La FK `inventory_movement_id` apunta al movimiento compensatorio. La cantidad y valor se revierten usando snapshots del evento original; no recalcular el costo histórico ni duplicar valor.
- **Cobros de clientes:** ampliar `receivable_applications` con `application_source_type`, `sale_payment_component_id`, `sale_id`, `application_kind` y `sale_reversal_id`. La fila compensatoria conserva exactamente la fuente original (componente inicial de venta o cobro posterior), obligación/cliente/sucursales y `reversal_of_application_id`; el signo neto deriva de `application_kind='reverse'` con importe positivo. No se crea una aplicación positiva que aumente otra vez la deuda. La aplicación neta y la suma revertida se controlan bajo locks. Ampliar `customer_credit_ledger` con `source_sale_reversal_id`. El dinero cobrado que se resuelve como crédito genera `sale_cancellation_credit_issued`; si se reintegra, no genera crédito. Todo evento `credit_applied` original contra la obligación cancelada se compensa con `credit_application_reversed`, enlazado mediante `reversal_of_entry_id` al asiento de aplicación y `source_credit_entry_id` al crédito original, además de `source_sale_reversal_id`. Así se restaura el crédito previamente aplicado sin duplicarlo ni generar efectivo. No se mezcla con `return_credit_issued`, reservado a devoluciones.
- **Caja/fondos del cliente:** ampliar ambos ledgers con FK fuente `sale_reversal_refund_component_id`. El reembolso genera un movimiento saliente del fondo/caja del comercio, solo al ejecutar el reintegro. CHECK de fuente y UNIQUE parcial impiden doble efecto entre caja y fondos o reintentos.
- **Pagos a proveedores:** ampliar `payable_applications` con `supplier_payment_reversal_id`; la fila compensatoria referencia la aplicación original, conserva proveedor, obligación, fuente de pago/crédito original y moneda, y se vincula a la reversión. Agregar el discriminador controlado `payment_reversal` y CHECK/XOR para que la nueva fuente de reversión sea obligatoria solo en la compensación; no se acepta combinación de fuentes incompatible.
- **Créditos de proveedor:** ampliar `supplier_credit_ledger` con `source_supplier_payment_reversal_id`; asiento `entry_type='reversal'` referencia la reversión y `reversal_of_entry_id` al asiento de crédito original, mismo proveedor/moneda. No se crea asiento si el importe revertido del pago estaba aplicado íntegramente a obligaciones: en ese caso se compensa la aplicación. La suma de aplicación compensada, crédito revertido y parte no aplicada debe igualar el importe revertido.
- **Caja/fondos de proveedor:** ampliar ambos ledgers con FK fuente `supplier_payment_reversal_component_id`. El movimiento entrante se confirma únicamente cuando el dinero vuelve efectivamente a la cuenta/caja; no basta el rechazo o la solicitud. Fuente única y exclusión transaccional caja/fondos.
- **Club:** ampliar `loyalty_point_ledger` con `source_sale_reversal_id`; la reversión enlaza además `reversal_of_ledger_entry_id` al asiento `sale_earn` original del mismo socio/venta. La reversión integral compensa el asiento una sola vez; puntos ya gastados siguen la deuda negativa y recuperaciones del ledger. No se reactiva un lote vencido ni se crea un lote sustituto. Si el socio no estaba adherido o la venta no generó puntos, no se inserta asiento artificial.

### 7.4 Integridad y unicidad

- Los movimientos de caja/fondos apuntan al componente fuente; ningún componente guarda FK inversa al ledger. Para cada nuevo tipo de fuente se añade FK compuesta tenant-safe, sucursal cuando aplique, CHECK de exclusividad por tipo y UNIQUE parcial por fuente. Una misma porción no puede generar cash y fund movement simultáneamente.
- `sale_reversal_items` se deriva de todos los renglones de la venta, inventariables o no, y exige igualdad de cantidad, producto, unidad, sucursal y snapshots con el original. Solo los renglones inventariables generan movimiento y evento de costo; el total de detalles debe cubrir exactamente todos los renglones originales.
- Los componentes de reembolso no pueden superar el saldo de cada componente original; se bloquean los componentes en orden determinista y el acumulado de reembolsos confirmados no puede superar el cobro neto atribuible a la venta.
- Todas las FK incluyen `business_id`; B/H incluye `branch_id` donde la relación sea de misma sucursal. Las claves candidatas de las tablas padre deben estar declaradas antes de referenciarlas. Índices de soporte en todas las FK hijas.
- Los ledgers permanecen append-only. La fuente del asiento compensatorio es siempre un documento/detalle tipado; no se agregan `source_type/source_id` polimórficos ni referencias inversas desde los componentes.
- Las transacciones de dominio bloquean en orden determinista el documento padre, renglones/componentes originales, obligaciones, créditos, balances de inventario y sesión/cuenta de fondos. Aprobación, consumo, asientos, actualización de proyecciones y outbox se confirman atómicamente.

### 7.5 Estado del cotejo

Queda definido el contrato de relaciones para los ledgers enumerados. Antes de DDL todavía deben formalizarse las claves candidatas y columnas exactas en cada diccionario, los códigos de permisos específicos y la fuente autoritativa de evidencia de entrega/retirada. El total documental de entidades es **201**, con matriz maestra e inventario físico a conciliar. No se ha ejecutado SQL ni creado tabla alguna.


**Restricción de sucursal del reintegro al cliente:** en v1 el reintegro se ejecuta en la sucursal de la venta cancelada, con autorización de alcance sobre la sucursal original. El componente de cobro original conserva `original_payment_branch_id` y puede provenir de otra sucursal del mismo comercio; la cuenta/sesión de salida pertenece a la sucursal de ejecución. No se presume que la sucursal de cobro y la de reintegro sean iguales.


La atribución de un reintegro a un cobro se calcula desde las aplicaciones originales que se revierten contra la obligación de la venta cancelada; si el mismo cobro cubrió otras obligaciones, solo se considera la porción de esa venta. Todo remanente no aplicado debe estar asignado explícitamente al expediente antes de poder reintegrarse. No se prorratea silenciosamente entre medios de pago.


### 7.6 Anclaje de cobros iniciales de venta sin cliente

El cotejo detecta que `sales` permite `client_id NULL` y cobro al contado, mientras que `payment_components` pertenece a `receivable_payments`, cuyo `client_id` es obligatorio. Por lo tanto, el cobro inicial de una venta mostrador sin cliente no tenía fuente tipada para caja/fondos ni para un reintegro de cancelación. No se debe forzar un cliente ficticio ni usar `source_type/source_id`.

Se incorpora la entidad `sale_payment_components` (B/H), detalle de cada medio recibido al confirmar la venta, aplicable tanto a venta anónima como nominativa. Campos: `id`, `business_id`, `branch_id`, `sale_id`, `component_sequence`, `payment_method_id`, snapshots del medio, `amount`, `currency_code`, `cash_session_id NULL`, `fund_account_id NULL`, `external_reference NULL`, `idempotency_key`, `correlation_id`, `created_at`. CHECK `amount > 0`; FK compuestas a venta, medio habilitado, caja/sesión o cuenta de fondos; efectivo exige sesión de la sucursal y fondos exige cuenta compatible; nunca ambos. UNIQUE por comercio/idempotencia y por venta/secuencia de componente. La suma de componentes es el importe aceptado como pago al confirmar; el ledger puede reflejarlo como confirmado o pendiente de liquidación. Una reversión no reintegra componentes pendientes: debe esperarse su confirmación o acreditarse la anulación externa del pago antes de cancelar. Una venta anónima no puede dejar saldo financiado: debe estar íntegramente cobrada; una venta nominativa aplica el pago inicial a su obligación.

`cash_movements` y `fund_movements` incorporan `sale_payment_component_id` como fuente tipada de entrada; el componente no guarda FK inversa. Para una venta nominativa, `receivable_applications` incorpora `application_source_type='sale_payment_component'`, `sale_payment_component_id` y `sale_id`; CHECK/XOR separa esta fuente de `payment_id` de cobro posterior. Cada componente inicial se aplica una vez a la obligación de la misma venta. Para cobros posteriores se mantiene `application_source_type='receivable_payment'` con `payment_id`.

`sale_reversal_refund_components` admite exactamente una fuente de origen: `original_sale_payment_component_id` para el cobro inicial de la venta, o `original_payment_id` + `original_application_id` + `original_payment_branch_id` para un cobro posterior aplicado a la obligación de esa venta. El importe no supera el componente inicial no reintegrado o la aplicación compensada correspondiente. El medio de salida se selecciona explícitamente; caja/fondos referencian al detalle como fuente saliente. Así se soporta el reintegro de ventas anónimas sin cliente ficticio y de ventas nominativas con pagos iniciales o posteriores, sin ambigüedad de atribución. Si el movimiento de fondos de origen sigue `pending`, la cancelación queda bloqueada hasta que se confirme o se acredite su anulación externa; no se genera una salida de fondos por un ingreso aún no recibido.


### 7.7 Evidencia autoritativa de entrega y retiro

Se incorpora `sale_fulfillment_events` (H/B), historial append-only de hechos de cumplimiento por renglón de venta directa. No reemplaza `order_deliveries`: las ventas creadas desde pedidos web se vinculan por `delivery_sales` a una entrega que solo puede convertirse en venta cuando está confirmada como entregada.

Campos: `id`, `business_id`, `branch_id`, `sale_id`, `sale_item_id`, `event_sequence`, `event_type` (`handover_confirmed`/`handover_not_completed`), `fulfillment_mode` (`counter`/`pickup`/`delivery`), `quantity_base`, `evidence_method`, `evidence_file_id`, `evidence_sha256`, `external_reference`, `recipient_name_snapshot`, `confirmed_by_membership_id`, `witness_membership_id`, `reason_code`, `reason`, `confirmed_at`, `idempotency_key`, `correlation_id`, `created_at`.

FK compuestas: `(business_id,branch_id,sale_id)` a `sales`; `(business_id,branch_id,sale_id,sale_item_id)` a `sale_items`; membresías del mismo comercio; archivo privado en `stored_files` cuando aplique. UNIQUE `(business_id,idempotency_key)` y `(business_id,branch_id,sale_id,sale_item_id,event_sequence)`. Índices por venta/renglón/tipo/fecha y soportes de FK. `quantity_base > 0`. La suma de `handover_confirmed` por renglón no puede superar `sale_items.quantity_base`; `handover_not_completed` documenta un intento fallido y no se suma con otros intentos como si fueran entregas acumulativas. Para habilitar cancelación integral, debe existir al menos un evento `handover_not_completed` con cantidad igual a la cantidad completa del renglón y no debe existir ningún `handover_confirmed`.

Evidencia permitida:
- `handover_confirmed`: `recipient_signature` (archivo privado + SHA-256) o `carrier_proof` (referencia externa o archivo privado + SHA-256). Un simple checkbox o la hora de venta no acreditan entrega.
- `handover_not_completed`: `recipient_cancelled_before_handover` (solicitud del receptor conservada como archivo privado + SHA-256), `carrier_returned_undelivered` (referencia/archivo del transportista), o `two_staff_custody_confirmation` (dos membresías distintas, sucursal y timestamp servidor; no es autoatestación de una sola persona). Siempre requiere motivo controlado y evidencia correlacionable.

La confirmación de un evento es inmutable. Si luego se entrega, se agrega un evento `handover_confirmed`; no se edita el evento anterior. Los eventos `handover_not_completed` representan intentos, no cantidades acumulables de entrega. Para cancelar una venta directa, cada renglón debe tener al menos un evento `handover_not_completed` que cubra la cantidad completa del renglón y no debe existir ningún evento `handover_confirmed`. Cualquier cantidad entregada, aunque sea parcial, bloquea la cancelación integral y dirige al flujo de devolución; el tratamiento de cancelación parcial de remanentes queda fuera de v1. Si falta cobertura probatoria, el estado es desconocido y la reversión se bloquea.

Para pedidos web, `order_deliveries.status='delivered'` exige `delivered_at`, `confirmed_by_membership_id`, `delivery_confirmation_method` y evidencia verificable. Métodos: `recipient_signature` o `carrier_proof`, con los mismos requisitos de archivo/hash/referencia. `delivery_sales` vincula esa entrega con la venta. La existencia del vínculo implica que la entrega fue confirmada; la cancelación integral por `sale_reversals` queda prohibida. Si una entrega web no llegó a despacharse, aún no existe venta y se resuelve en el ciclo del pedido/entrega.
