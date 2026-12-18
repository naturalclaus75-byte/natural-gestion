# Auditoría integral pre-DDL — 18 de diciembre de 2026

**Estado:** auditoría documental de inventarios y permisos completada; revisión focalizada de los contratos de cancelación/reversión cerrada con correcciones. No se generó DDL ni se implementó backend.

## 1. Alcance revisado

- Matriz maestra de entidades PostgreSQL.
- Inventario físico y perfiles RLS.
- Matriz integral de relaciones, claves foráneas y restricciones.
- Diccionarios físicos de ventas/clientes/cobros, compras/proveedores/recepciones, caja/fondos, inventario/costos, Club y pedidos/entregas.
- Catálogo atómico de permisos, clasificación técnica, matriz de segregación, roles y plantillas.
- Contrato tipado de cancelación de venta y reversión de pago a proveedor.
- Roadmap y README.

## 2. Conciliaciones verificadas

### 2.1 Entidades y RLS

- Matriz maestra: **202 entidades únicas** (actualización posterior al cotejo inicial: se incorpora `stock_transfer_discrepancy_events`).
- Inventario físico/RLS: **202 entidades únicas**.
- Diferencias entre conjuntos: **cero faltantes, cero adicionales y cero duplicados**. La última pasada también normalizó dos filas que no eran entidades: un alias duplicado de `subscription_plans` y el campo `business_settings.functional_currency_code`, que quedó descrito dentro de `business_settings`.
- Las ocho incorporaciones recientes aparecen en ambos inventarios:
  - `sale_payment_components`
  - `sale_fulfillment_events`
  - `sale_reversals`
  - `sale_reversal_items`
  - `sale_reversal_refund_components`
  - `receivable_adjustments`
  - `supplier_payment_reversals`
  - `supplier_payment_reversal_components`

Las ocho se encuentran descritas como entidades tenant-scoped y sujetas a RLS. Las entidades con alcance de sucursal conservan ese control adicional; las escrituras de expedientes/ledgers confirmados se reservan a servicios de dominio y no se habilita UPDATE/DELETE de hechos confirmados.

### 2.2 Permisos

- Catálogo: **202 códigos únicos** (184 filas de tabla y 18 códigos explícitos de suscripción/plataforma).
- Matriz técnica: **202 códigos únicos**.
- Matriz de segregación: **202 códigos únicos**.
- Diferencias entre conjuntos: **cero faltantes, cero adicionales y cero duplicados**.
- Distribución de clases mínimas: `none` 105; `platform_controlled` 11; `second_actor_conditional` 86.
- Los permisos `sales.cancel.approve` y `supplier_payments.reverse.approve` permanecen separados de ejecución y fuera de las plantillas iniciales.

## 3. Hallazgos corregidos

### 3.1 Crédito del proveedor por reversión de pago

El diseño distinguía la devolución de dinero de la reversión de anticipos/excedentes originales, pero no explicitaba el caso ya definido de conservar un reintegro como crédito para compras futuras. Se completó el contrato con tres destinos mutuamente excluyentes por componente:

- `cash_refund`: dinero efectivamente recibido; genera entrada en caja/fondos.
- `supplier_account_credit`: crédito positivo `payment_reversal_credit_issued` en `supplier_credit_ledger`, disponible para futuras compras al mismo proveedor; no genera movimiento de caja/fondos.
- `payment_not_settled`: rechazo/no liquidación acreditado; el movimiento electrónico de salida que seguía pendiente se cierra como `reversed`; no genera ingreso ni crédito.

El crédito original por anticipo/excedente, si existía y debe compensarse, conserva un asiento negativo `reversal` enlazado al crédito original. Si el proveedor vuelve a reconocer ese importe como crédito futuro, se crea un nuevo asiento positivo `payment_reversal_credit_issued` ligado al detalle de reversión. La aplicación posterior del crédito se registra exclusivamente en `payable_applications`.

Se añadieron la FK tipada al detalle de reversión, la clave candidata compuesta, la unicidad idempotente del asiento positivo y la exclusión transaccional entre crédito y movimientos de caja/fondos. La exclusión entre tablas requiere bloqueo del componente y validación transaccional/trigger diferible; no se atribuye falsamente a un CHECK por fila.

### 3.2 Evidencia de entrega/no entrega

La regla anterior sumaba cantidades de todos los eventos por renglón. Eso podía impedir registrar una entrega posterior a un intento fallido, aunque el historial debía ser append-only.

La regla quedó separada:
- Solo la suma de `handover_confirmed` se limita a la cantidad original del renglón.
- `handover_not_completed` documenta intentos fallidos históricos y no se acumula como si fueran cantidades entregadas.
- Para cancelar integralmente una venta directa, cada renglón debe tener al menos un evento probado `handover_not_completed` que cubra toda su cantidad y no puede existir ningún `handover_confirmed`.
- Una entrega parcial o total bloquea la cancelación integral y conduce al flujo de devolución.

### 3.3 Coherencia documental

- Se corrigieron referencias históricas a 200 permisos y se aclaró el conteo histórico de 200 entidades en el diccionario de ventas: el total vigente en esta actualización es 202.
- Se actualizaron tareas del Roadmap que seguían marcando como pendientes el catálogo de 202 permisos y la evidencia autoritativa de entrega.
- En los documentos de reversión y cumplimiento revisados no quedan referencias a `recipient_otp` ni `verification_challenge`.

## 4. Separación de procesos confirmada

- `sale_reversals`: cancelación integral de venta confirmada, únicamente cuando la mercadería no fue entregada/retirada y existe evidencia suficiente.
- `sale_returns`: devolución de mercadería ya entregada, parcial o total, con su propio circuito de inventario, costo, crédito y Club.
- Una venta con puente `delivery_sales` se considera entregada y no admite cancelación integral.
- La ausencia de evidencia de entrega no se interpreta como prueba de no entrega.
- Los pagos originales, ventas, obligaciones, aplicaciones y ledgers confirmados no se editan ni eliminan; se compensan con documentos/asientos tipados.

## 5. Límites de alcance y pendientes antes del DDL

1. La cancelación parcial del remanente después de una entrega parcial queda fuera de v1. La entrega parcial bloquea la cancelación integral y se resuelve por el flujo de devolución correspondiente.
2. Los umbrales monetarios, cantidades, ventanas anti-fraccionamiento y vencimientos de aprobaciones continúan sujetos a definición por operación; no se inventan valores.
3. La exclusión entre ledgers distintos, los acumulados de cantidades/importes, los locks y las restricciones diferibles deberán materializarse y probarse en PostgreSQL.
4. Siguen pendientes el DDL completo, índices de soporte, constraints/CHECK/FK definitivas, triggers o servicios de conciliación, predicados/grants RLS, servicios transaccionales, outbox, pruebas de concurrencia, idempotencia, rollback y recuperación.
5. La presente auditoría no valida una implementación ejecutable: todos los resultados son cotejos documentales.

## 6. Resultado

**El cotejo documental vigente comprende 202 entidades y 202 permisos.** Los hallazgos de consistencia detectados en los contratos de reversión y entrega quedaron corregidos en los diccionarios y en la matriz relacional.

**No se autoriza ni se afirma la existencia de migraciones SQL, tablas, API, backend o pantallas.** La siguiente etapa técnica, cuando corresponda, será convertir el modelo ya cotejado en DDL y pruebas automatizadas, manteniendo explícitos los límites y pendientes anteriores.
