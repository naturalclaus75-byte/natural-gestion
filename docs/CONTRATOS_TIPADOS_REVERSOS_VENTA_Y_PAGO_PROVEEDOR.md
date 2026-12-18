# Contratos tipados de cancelación de venta y reversión de pago a proveedor

**Fecha:** 18 de diciembre de 2026.  
**Estado:** cierre de diseño físico documental. No es DDL ni implementación.  
**Objetivo:** resolver los dos anclajes bloqueantes sin editar documentos financieros confirmados, sin confundir una cancelación con una devolución y sin recurrir a referencias polimórficas.

## 1. Decisiones de modelado

Se incorporan cuatro entidades tenant-scoped al inventario: `sale_reversals`, `receivable_adjustments`, `supplier_payment_reversals` y `supplier_payment_reversal_components`. El total pasa de 193 a 197 entidades. No se crea una tabla universal de aprobaciones ni un ledger paralelo de auditoría.

Las nuevas entidades son expedientes tipados y append-only al confirmar. Las tablas originales (`sales`, `receivables`, `supplier_payments`, componentes, aplicaciones y ledgers) conservan sus valores originales; el estado visible se deriva de los documentos originales y compensatorios válidos.

## 2. Cancelación de venta confirmada

### 2.1 Entidad `sale_reversals` — B/H

Una fila representa la reversión total de una venta confirmada. No es una devolución de mercadería ni una anulación de borrador.

Campos propuestos:
- `id UUID PK`, `business_id UUID NOT NULL`, `branch_id UUID NOT NULL`, `original_sale_id UUID NOT NULL`.
- `reversal_number BIGINT NOT NULL`, `status TEXT NOT NULL` (borrador, pendiente de aprobación, aprobada/confirmable, confirmada, rechazada o vencida según máquina de estados del dominio).
- `reason_code TEXT NOT NULL`, `reason TEXT NOT NULL`, `evidence_file_id UUID NULL`.
- `original_total_snapshot NUMERIC(24,6) NOT NULL`, `currency_code CHAR(3) NOT NULL`, `original_client_id UUID NULL`.
- `settlement_resolution TEXT NOT NULL`: `refund_to_customer`, `customer_credit` o `no_collection_to_reverse`. No se permite elegir la resolución sin conciliar todos los cobros/aplicaciones vinculados a la venta.
- `requested_by_membership_id UUID NOT NULL`, `approved_by_membership_id UUID NULL`, `approved_at TIMESTAMPTZ NULL`, `executed_by_membership_id UUID NULL`, `executed_at TIMESTAMPTZ NULL`.
- Evidencia común de aprobación: `approval_policy_version_id UUID NULL`, `approval_policy_rule_id UUID NULL`, `approval_payload_hash CHAR(64) NULL`, `approval_expires_at TIMESTAMPTZ NULL`, `approval_consumed_at TIMESTAMPTZ NULL`.
- `idempotency_key TEXT NOT NULL`, `correlation_id UUID NOT NULL`, `created_at TIMESTAMPTZ NOT NULL`, `confirmed_at TIMESTAMPTZ NULL`.

Claves y relaciones:
- PK `id`; UNIQUE `(business_id,id)`, `(business_id,branch_id,id)`, `(business_id,branch_id,reversal_number)`, `(business_id,idempotency_key)`; índice UNIQUE parcial por `(business_id,original_sale_id)` solo para expedientes no terminales o confirmados que deban reservar la venta. Rechazados/caducados conservan historia sin bloquear una nueva solicitud.
- FK compuesta `(business_id,branch_id,original_sale_id)` a la venta y FK a membresías del mismo comercio.
- Solo una reversión confirmada por venta. Una solicitud rechazada/caducada no consume la unicidad de reversión efectiva; se conserva como expediente histórico.
- La reversión es integral: comprende el total de la venta y todos sus renglones. Correcciones parciales de mercadería o importe siguen el flujo de devolución/ajuste específico, no este documento.
- No se admite revertir una venta que ya tenga devolución confirmada, entrega/retirada acreditada, consumo/beneficio irreversible, ni efectos posteriores incompatibles. Si la mercadería ya fue entregada al cliente, corresponde `sale_returns`, no cancelación.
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
- UNIQUE `(business_id,id)`, `(business_id,branch_id,id)`, `(business_id,idempotency_key)`, `(business_id,branch_id,reversal_number)`.
- FK compuesta a pago original por comercio, sucursal pagadora, proveedor y moneda. La sucursal de reversión coincide con la sucursal pagadora original, salvo transferencia/reintegro intersucursal explícitamente modelado y autorizado.
- Reversión parcial permitida; la suma confirmada de reversión no supera el importe original ni el importe disponible de cada componente.
- No se revierte un pago ya revertido en su totalidad. No se permite revertir una reversión.
- La reversión no se considera efectiva hasta conciliar las aplicaciones, créditos y componentes de fondos afectados.

### 3.2 `supplier_payment_reversal_components` — B/H

Detalle que asigna el importe revertido a componentes concretos del pago original.

Campos:
- `id UUID PK`, `business_id UUID NOT NULL`, `branch_id UUID NOT NULL`, `supplier_payment_reversal_id UUID NOT NULL`, `original_supplier_payment_component_id UUID NOT NULL`.
- `amount NUMERIC(24,6) NOT NULL`, `currency_code CHAR(3) NOT NULL`, `returned_fund_account_id UUID NULL`, `returned_cash_session_id UUID NULL`, `idempotency_key TEXT NOT NULL`, `correlation_id UUID NOT NULL`, `created_at TIMESTAMPTZ NOT NULL`.
- FK compuestas a reversión, componente original, cuenta de fondos/sesión y membresías que correspondan. UNIQUE `(business_id,idempotency_key)` y `(business_id,supplier_payment_reversal_id,original_supplier_payment_component_id)`; el detalle conserva correlación.
- El medio de devolución debe ser compatible con el componente original y con el ledger receptor. Efectivo exige sesión válida de la sucursal; reintegro bancario/electrónico exige cuenta de fondos válida. No se presume que el dinero fue recibido por registrar la solicitud.
- Cada componente genera como máximo un efecto compensatorio de fondos por porción revertida; el ledger de caja/fondos referencia esta fila como fuente, sin FK inversa desde el detalle.

### 3.3 Compensación de obligaciones y créditos

- Por cada `payable_applications` del pago original, insertar aplicación compensatoria con `reversal_of_application_id` y nueva FK `supplier_payment_reversal_id`; el total revertido de aplicaciones debe corresponder a la parte del pago revertida.
- Los excedentes/anticipos que originaron `supplier_credit_ledger` se compensan con un asiento `reversal` cuyo `source_supplier_payment_reversal_id` referencia la reversión. No se modifica el asiento original ni se registra una segunda aplicación de crédito.
- La suma de aplicaciones compensadas, crédito revertido y porciones no aplicadas debe conciliar exactamente con el importe de la reversión. No se permite crear deuda duplicada ni crédito negativo por concurrencia.
- El movimiento de fondos entrante por reintegro referencia `supplier_payment_reversal_components`; el asiento de crédito solo se reconoce cuando el reintegro o la reversión financiera esté efectivamente acreditado conforme al medio.
- No se confunde la reversión de un pago con una nota de crédito comercial del proveedor ni con una devolución física de mercadería. Esos procesos conservan sus documentos y efectos propios.

### 3.4 Hash y actores

El hash cubre tenant, sucursal, proveedor, pago original, importe y moneda, componentes, aplicaciones, créditos excedentes, cuentas/canales receptores y evidencia del rechazo/reintegro. Se recalcula al ejecutar. Solicitante, aprobador y ejecutor son distintos cuando la política lo exige; aprobación, consumo y asientos compensatorios se confirman atómicamente.

## 4. FK, índices, RLS y permisos

- Todas las relaciones usan FK compuestas con `business_id`; no hay referencias polimórficas `source_type/source_id` para los expedientes nuevos.
- Claves candidatas mínimas: `sales(business_id,branch_id,id)`; `receivables(business_id,client_id,id)`; `sale_reversals(business_id,branch_id,id)`; `supplier_payments(business_id,branch_id,id,supplier_id,currency_code)`; `supplier_payment_reversals(business_id,branch_id,id,supplier_id,currency_code)`; `supplier_payment_reversal_components(business_id,branch_id,id)`.
- Índices: reversión por comercio/venta y estado; índice UNIQUE parcial de venta activa; ajustes por comercio/obligación/fecha; reversión de pago por comercio/proveedor/fecha y pago original; componentes por reversión y componente original; índices de soporte de cada FK.
- RLS habilitado y forzado, tenant + sucursal de origen/ejecución. Lectura consolidada requiere permiso explícito; INSERT solo por servicio de dominio; UPDATE/DELETE runtime denegados en expedientes confirmados y asientos.
- Permisos atómicos diferenciados: solicitar/consultar/ejecutar reversión de venta; solicitar/consultar/ejecutar reversión de pago a proveedor. No se reutiliza permiso de devolución ni de pago ordinario. La incorporación de códigos concretos al catálogo y su clasificación en la matriz de 200 permisos queda como tarea de conciliación previa al DDL; no se inventan códigos ni se habilitan grants por esta especificación.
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

- El estado de entrega/retirada de ventas debe ser fuente autoritativa y enlazarse con el expediente; si no existe, la cancelación queda bloqueada para esas ventas hasta completar esa relación.
- Deben cotejarse los nombres exactos de FK de `inventory_movements`, `product_cost_events`, `cash_movements`, `fund_movements`, `customer_credit_ledger`, `receivable_applications`, `payable_applications` y `loyalty_point_ledger` antes de escribir DDL.
- La matriz de permisos y sus 200 códigos requiere una revisión formal para incorporar las acciones específicas; esta etapa no altera todavía el catálogo ni las 200 clasificaciones.
- Los umbrales monetarios, reglas anti-fraccionamiento y vencimientos continúan sujetos a la definición comercial ya pendiente.
- Todo lo anterior es especificación documental. No existen tablas, columnas, triggers, RLS SQL, API ni funciones implementadas.
