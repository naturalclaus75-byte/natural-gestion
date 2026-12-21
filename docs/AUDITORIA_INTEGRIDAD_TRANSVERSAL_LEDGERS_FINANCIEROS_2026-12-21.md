# Auditoría de integridad transversal de ledgers financieros — NaturalGestion

**Fecha:** 21 de diciembre de 2026.  
**Estado:** auditoría documental; no es DDL, migración ni prueba PostgreSQL.  
**Alcance:** ventas, cobros, obligaciones y créditos de clientes, compras, pagos y créditos de proveedores, caja, fondos, transferencias, gastos y compensaciones.

## 1. Dictamen ejecutivo

El modelo separa documento comercial, obligación, pago/cobro, componente, aplicación, crédito, movimiento de caja y movimiento de fondos. Los ledgers confirmados son append-only y los errores se corrigen mediante asientos compensatorios vinculados al original.

La integridad transversal está parcialmente cerrada en el plano documental, pero no es un modelo físico ejecutable. Se identifican tres bloqueantes nuevos:

1. La lectura conjunta de los diccionarios confirma que receivable_applications registra aplicaciones de cobros posteriores o componentes de cobro inicial, mientras customer_credit_ledger registra por separado la aplicación del crédito comercial. No se demuestra una duplicación del mismo asiento; sí falta cerrar la matriz de fuentes, CHECK por tipo, FK y conciliación del consumo de crédito.
2. La exclusión entre cash_movements y fund_movements para un mismo componente se describe como validación transaccional, pero no existe evidencia de constraint/procedimiento serializado ni pruebas concurrentes.
3. Debe completarse la matriz de componentes fuente tipados, índices únicos y etapas/direcciones para cobros iniciales y posteriores, pagos, gastos y reversiones. Las transferencias parciales no pueden usar una unicidad simplista por cabecera.

M06 permanece bloqueado.

## 2. Reglas coherentes ya documentadas

### 2.1 Fuente única del efecto monetario

- La cabecera de pago/cobro no crea un movimiento de caja/fondos adicional a los componentes.
- Cada componente produce cero o un efecto inmediato. Si produce efecto, es exactamente uno: cash_movements o fund_movements, nunca ambos.
- Los medios pendientes de liquidación no se presentan como fondos confirmados; deben permanecer identificados como pendientes y conciliables.
- Los ledgers de caja/fondos apuntan al componente fuente. El componente no conserva FK inversa al movimiento.
- Aplicar un cobro a una obligación reduce deuda, pero no crea otro movimiento de caja/fondos.
- Aplicar crédito reduce la obligación y consume crédito disponible; no representa recepción ni salida de dinero.
- Los movimientos manuales no sustituyen una operación fuente existente ni la duplican.

### 2.2 Separación de dominios

- La venta confirmada conserva su documento y snapshots; genera obligación nominativa cuando corresponde y efectos de inventario/costo, pero no implica cobro.
- Compra, recepción, obligación a proveedor, pago, aplicación y crédito son hechos separados.
- La devolución de venta genera crédito a favor, no egreso de caja. La recepción física afecta inventario separadamente.
- La devolución física a proveedor no crea por sí sola crédito financiero.
- expense_allocations y acquisition_cost_allocations son conceptos distintos; capitalizar un costo no crea un segundo pago ni movimiento de caja.
- Transferencias propias entre fondos/cajas no son ingresos ni gastos. Débito/crédito, despacho/recepción y tránsito deben quedar enlazados.

### 2.3 Inmutabilidad, ámbito y moneda

- Los hechos confirmados son append-only. Los saldos son derivados o proyecciones reconciliables, no importes editables.
- Cada asiento conserva business_id, sucursal cuando aplica, moneda snapshot, actor/servicio, instante servidor, idempotencia y correlación.
- Las FK de negocio deben probar tenant, sucursal, titular, documento y moneda cuando corresponda.
- La cuenta corriente del cliente y el crédito del proveedor son consolidados por titular dentro del comercio, sin perder la sucursal de origen/ejecución.
- En v1 no hay conversión implícita: obligaciones, pagos, componentes, aplicaciones y ledgers deben coincidir en moneda funcional snapshot.

## 3. Conciliación por cadena

### 3.1 Ventas y cobros iniciales

Los cobros iniciales se desglosan en sale_payment_components; los cobros posteriores usan receivable_payments + payment_components. Ambos tipos pueden ser fuentes tipadas de movimientos de caja/fondos. La separación es válida, pero antes del DDL debe demostrarse la cobertura completa de FK, claves candidatas, medio habilitado, sucursal, moneda e índices únicos para ambos tipos y sus reversos.

La suma de componentes debe igualar el importe cobrado. No debe existir movimiento adicional por cabecera. La cancelación de venta y el reintegro deben conciliar cobros y aplicaciones, limitarse al importe original y confirmarse atómicamente o mediante outbox recuperable e idempotente.

### 3.2 Cobros posteriores y créditos de clientes

Un cobro puede aplicarse a varias obligaciones del mismo cliente/comercio; una obligación puede recibir cobros parciales desde distintas sucursales. receivable_applications registra aplicación y reversión; los importes netos no pueden superar el cobro disponible ni el saldo de la obligación. El remanente no se convierte automáticamente en crédito.

**Hallazgo C-LEDGER-01 (precisado):** no se acredita duplicación de consumos entre receivable_applications y customer_credit_ledger: el primero registra aplicaciones de cobros y el segundo el consumo del crédito comercial. Sin embargo, el contrato de reversión de devoluciones menciona revertir una aplicación de crédito mediante ambos mecanismos, mientras la estructura documentada de receivable_applications solo tipa como fuentes receivable_payment y sale_payment_component. Debe aclararse si la reversión de crédito se registra exclusivamente como credit_application_reversed en customer_credit_ledger o si requiere además un asiento compensatorio relacionado en receivable_applications; si se conservan ambos, deben enlazarse inequívocamente y no duplicar el efecto sobre la deuda. También faltan CHECK por event_type, combinaciones de source_credit_entry_id / target_receivable_id / reversal_of_entry_id, moneda, elegibilidad y acumulados concurrentes. El saldo de crédito deriva de su ledger; el saldo de obligación debe incorporar aplicaciones de cobros y de crédito una sola vez.

### 3.3 Compras, pagos y créditos de proveedor

El contrato distingue compra con/sin efecto financiero, obligación, pago, componentes, aplicaciones y crédito. payable_applications es el registro canónico de aplicación; supplier_credit_ledger no debe duplicar el consumo con otro evento credit_applied. Las fuentes polimórficas fueron reemplazadas documentalmente por referencias tipadas.

La reversión de pago puede reconocer dinero recibido, crédito futuro del mismo proveedor o un pago que nunca se liquidó. Una porción no puede contabilizarse a la vez como reintegro monetario y crédito. Deben cerrarse CHECK por tipo, fuentes externas, constraints agregadas, índices y pruebas de que las aplicaciones revertidas corresponden a la parte del pago revertida.

### 3.4 Caja, fondos y transferencias

cash_movements registra efectivo físico y fund_movements cuentas de fondos. Cada movimiento tiene una fuente tipada. La transferencia entre cuentas genera débito y crédito vinculados; caja-fondo y transferencias físicas entre cajas distinguen despacho, tránsito, recepción/acreditación y resolución.

Brechas:
- La exclusión entre ambos ledgers para un componente necesita mecanismo concreto que resista carreras concurrentes.
- La unicidad de transferencias debe considerar fuente + lado/dirección + evento/etapa. La cabecera no basta cuando hay recepciones parciales.
- Los pendientes de liquidación deben separarse de saldos confirmados.
- Deben conciliarse efectivo, fondos, tránsito y diferencias sin convertir transferencias en ingresos/gastos.

### 3.5 Gastos y costos de adquisición

La auditoría de gastos previa confirma que el componente de pago es la fuente de caja/fondos y que la asignación no duplica el pago. Sin embargo, las cabeceras físicas de gastos, pagos y asignaciones siguen incompletas. La política de capitalización continúa diferida; no debe inferirse ni automatizarse.

## 4. Invariantes transversales obligatorios

1. Cada efecto monetario tiene una fuente tipada única.
2. Un componente no publica simultáneamente efectivo y fondos cuando el medio define un solo destino.
3. Componentes = total de cabecera; aplicaciones netas ≤ fuente disponible y obligación pendiente; crédito consumido ≤ crédito disponible.
4. Reversiones acumuladas por documento, componente, aplicación, crédito y movimiento ≤ original neto de compensaciones anteriores.
5. Mismo comando y payload devuelve resultado persistido; misma clave con payload distinto es conflicto.
6. Documento, componentes, aplicaciones, créditos, caja/fondos, proyecciones, auditoría y outbox se confirman juntos o mediante patrón recuperable sin efectos dobles.
7. Disponibilidad se revalida bajo locks en orden determinista.
8. Moneda funcional snapshot coincide a lo largo de cada cadena financiera.
9. Cada FK prueba comercio, sucursal, titular y documento; acceso consolidado no concede automáticamente permiso de operar en cada sucursal.
10. Los saldos proyectados son reconciliables y no fuentes alternativas de verdad.
11. Los originales confirmados no se editan ni eliminan; las compensaciones son asientos nuevos.
12. RLS y autorización server-side se aplican también a workers y procesos de sincronización.

## 5. Pruebas de aceptación pendientes

| ID | Prueba | Resultado esperado |
|---|---|---|
| FL-01 | Componente efectivo | Un cash_movement y ningún fund_movement |
| FL-02 | Componente bancario/electrónico inmediato | Un fund_movement y ningún cash_movement |
| FL-03 | Medio pendiente | Sin saldo confirmado prematuro |
| FL-04 | Dos transacciones intentan publicar ambos ledgers | Una sola ruta gana; sin duplicación |
| FL-05 | Componentes no suman cabecera | Rechazo atómico |
| FL-06 | Cobro aplicado a varias obligaciones | Sin exceder cobro ni deuda |
| FL-07 | Aplicación de crédito cliente | Un solo consumo económico y vínculo reconciliable |
| FL-08 | Excedente convertido en crédito | Deja de estar disponible como remanente del cobro |
| FL-09 | Consumo concurrente del mismo crédito | Sin doble consumo ni saldo negativo |
| FL-10 | Aplicación de crédito proveedor | Payable y crédito se reducen una sola vez |
| FL-11 | Reversión parcial de pago proveedor | Compensa solo la parte afectada |
| FL-12 | Pago no liquidado revertido | Cierra pendiente sin entrada ni crédito ficticio |
| FL-13 | Reintegro vs crédito proveedor | Una porción no aparece en ambas resoluciones |
| FL-14 | Transferencia entre cuentas | Débito/crédito iguales y atómicos o recuperables |
| FL-15 | Transferencia caja-fondo | Etapas y tránsito conciliados sin movimientos manuales duplicados |
| FL-16 | Recepción parcial de transferencia | Un movimiento por evento; recibido ≤ despachado |
| FL-17 | Reversión de devolución cliente | Solo crédito disponible y mercadería restituible; sin caja |
| FL-18 | Reintento con misma clave/payload | Mismo resultado, sin duplicar ledgers/outbox |
| FL-19 | Misma clave con payload distinto | Conflicto |
| FL-20 | Reversiones concurrentes | Acumulado no supera original |
| FL-21 | FK a otro tenant/titular/sucursal/moneda | Rechazo |
| FL-22 | Fallo entre documento, ledger y outbox | Rollback o recuperación sin doble efecto |
| FL-23 | Alterar/eliminar asiento confirmado | Rechazo |
| FL-24 | Reconciliar saldos derivados | Coincidencia por comercio, sucursal, cuenta, moneda y corte |

## 6. Bloqueantes nuevos

- **M06-B23 — Ledger de crédito de cliente:** cerrar CHECK por tipo de evento, combinaciones de fuentes/destino, elegibilidad de source_credit_entry_id, reversión, moneda y acumulados concurrentes; separar el saldo de crédito de las aplicaciones de cobros registradas en receivable_applications.
- **M06-B24 — Exclusión entre ledgers:** formalizar y probar el mecanismo que impide publicar simultáneamente cash_movements y fund_movements para un componente, incluyendo concurrencia y reintentos.
- **M06-B25 — Fuentes y etapas:** conciliar FK/UNIQUE/índices de componentes de cobros iniciales/posteriores, pagos, gastos y reversos; transferencias deben distinguir fuente, etapa y dirección.

Estos bloqueantes afinan M06-B04, B15, B16 y B18; no los sustituyen.

## 7. Próximos cierres

1. Resolver C-LEDGER-01 sin crear entidades innecesarias: fijar fuente autoritativa, vínculo y proyecciones.
2. Construir matriz de cada fuente tipada de cash_movements y fund_movements, con tipo, dirección, unicidad, etapa y moneda.
3. Integrar los contratos de reversión en diccionarios y matrices sin alterar originales ni inventar columnas.
4. Completar constraints, índices, RLS/GRANT y pruebas PostgreSQL aisladas.

## 8. Límites

No se generó SQL/DDL, migración, tabla, servicio, API ni código de aplicación. No se ejecutó PostgreSQL ni se realizaron pruebas. Los nombres y reglas son contratos documentales, no evidencia de objetos desplegados. No se modificó NaturalClaus. M06 permanece bloqueado.
