# Revisión física relacional — ventas, cobros, aplicaciones y créditos

**Fecha:** 18 de diciembre de 2026.  
**Estado:** revisión documental de cierre relacional del primer dominio; no es DDL ni prueba PostgreSQL.  
**Fuentes vigentes:** `DICCIONARIO_FISICO_VENTAS_CLIENTES_COBROS.md`, `DICCIONARIO_FISICO_CAJAS_FONDOS_ARQUEOS.md`, `DICCIONARIO_FISICO_INVENTARIO_MOVIMIENTOS.md`, `DICCIONARIO_FISICO_CLUB_BENEFICIOS.md`, matriz de 193 entidades, matriz relacional, modelo de datos y reglas operativas.

## 1. Dictamen

El diccionario de ventas contiene campos, tipos, nulabilidad y varias restricciones bien encaminadas. Sin embargo, algunas reglas que hoy están expresadas como “FK compuestas” no identifican la tupla exacta de columnas ni la clave candidata padre que PostgreSQL necesita. También hay referencias cruzadas que requieren asegurar que dos documentos relacionados comparten cliente, sucursal o renglón, no solo que ambos existen.

Se estableció el contrato de claves candidatas y relaciones descrito abajo. La regla general es que toda FK de negocio incluya `business_id`; cuando interviene una sucursal, debe incluir también la sucursal efectiva. Para relaciones financieras, debe incluirse el cliente y, cuando sea relevante, la moneda o el documento padre.

**Resultado:** primera pasada de ventas/cobros/créditos cerrada a nivel de contrato relacional documental, con pendientes explícitos para reversión, semántica de fuentes y validación de saldos agregados. No autoriza DDL definitivo.

## 2. Claves candidatas que deben existir

Las siguientes claves no implican que la PK deje de ser `id`. Son claves UNIQUE adicionales para que las FK compuestas validen pertenencia y compatibilidad.

| Tabla padre | Clave candidata requerida | Propósito |
|---|---|---|
| `branches` | `(business_id,id)` | Sucursal del comercio |
| `clients` | `(business_id,id)` | Cliente del comercio |
| `business_memberships` | `(business_id,id)` | Actor/membresía del comercio |
| `sales` | `(business_id,branch_id,id)` | Documento y sucursal |
| `sales` | `(business_id,branch_id,client_id,id)` | Documento, sucursal y cliente nominativo |
| `sale_items` | `(business_id,branch_id,sale_id,id)` | Renglón dentro de su venta/sucursal |
| `sale_items` | `(business_id,sale_id,line_number)` | Numeración de renglones |
| `receivables` | `(business_id,branch_id,id,client_id)` | Obligación, sucursal y cliente |
| `receivables` | `(business_id,client_id,id)` | Obligación consolidada del cliente |
| `receivable_payments` | `(business_id,branch_id,id,client_id)` | Cobro, sucursal receptora y cliente |
| `payment_components` | `(business_id,branch_id,id)` | Componente y sucursal receptora |
| `receivable_applications` | `(business_id,client_id,id)` | Aplicación y titular de cuenta |
| `customer_credit_ledger` | `(business_id,client_id,id)` | Asiento de crédito y titular |
| `sale_returns` | `(business_id,branch_id,id)` | Devolución y sucursal de gestión |
| `sale_returns` | `(business_id,id,original_sale_id)` | Devolución y venta original |
| `sale_return_items` | `(business_id,branch_id,id)` | Detalle y sucursal de gestión |
| `sale_return_items` | `(business_id,sale_return_id,original_sale_id,id)` | Renglón vinculado a devolución y venta |
| `payment_promises` | `(business_id,client_id,id)` | Promesa del cliente |
| `cash_sessions` | `(business_id,branch_id,cash_register_id,id)` | Sesión exacta de una caja/sucursal |
| `product_presentations` | `(business_id,product_id,id)` | Presentación perteneciente al producto |

Las claves de tablas con `client_id` nullable pueden tener semántica de unicidad particular en PostgreSQL; la FK nominativa solo se usa cuando el cliente es NOT NULL. No usar una FK simple para fingir una igualdad que no está garantizada.

## 3. Relaciones físicas que deben quedar explícitas

### 3.1 Venta, renglones y snapshots

- `sales(business_id,branch_id)` → `branches(business_id,id)`.
- `sales(business_id,client_id)` → `clients(business_id,id)`, cuando `client_id` no sea NULL.
- `sales(business_id,created_by_membership_id)` y `confirmed_by_membership_id` → membresías del mismo comercio.
- `sales(business_id,branch_id,cash_register_id,cash_session_id)` → sesión que tenga exactamente esa caja y sucursal. Añadir CHECK que exija ambos campos NULL o ambos NOT NULL; la sesión debe estar abierta/confirmada al aceptar el efecto de caja. La FK no sustituye la validación temporal de estado.
- `sale_items(business_id,branch_id,sale_id)` → venta; `(business_id,product_id)` → producto; `(business_id,product_id,presentation_id)` → presentación del mismo producto; unidad base → catálogo de unidades.
- `sale_item_tax_snapshots` y `sale_discount_allocations` deben validar simultáneamente la venta y que `sale_item_id` pertenece a esa misma venta/sucursal. No basta una FK separada a venta y otra a renglón.
- `price_list_version_id` de cabecera y renglones debe referenciar una versión válida del comercio. Si el renglón repite la versión de cabecera, la igualdad debe ser FK compuesta o validación transaccional, no dos FK independientes.

### 3.2 Obligación y cobro

- `receivables(business_id,branch_id,client_id,sale_id)` → `sales(business_id,branch_id,client_id,id)`. La clave candidata de sales debe conservar ese orden. Esto impide que la obligación cambie el cliente o sucursal del documento original.
- La unicidad `UNIQUE(business_id,sale_id)` mantiene como máximo una obligación por venta.
- `receivables(business_id,client_id)` y `receivable_payments(business_id,client_id)` → `clients(business_id,id)`.
- `receivable_payments(business_id,branch_id,cash_register_id,cash_session_id)` → sesión exacta, con CHECK de nulidad conjunta de caja/sesión.
- El cobro no referencia obligatoriamente una venta: puede distribuirse entre varias obligaciones del mismo cliente/comercio. No introducir `sale_id` como relación exclusiva del cobro.

### 3.3 Componentes de cobro y efecto de caja/fondos

- `payment_components(business_id,branch_id,payment_id)` → `receivable_payments(business_id,branch_id,id)`.
- `payment_components(business_id,branch_id,payment_method_id)` → habilitación `branch_payment_methods` del mismo comercio/sucursal; el catálogo global del comercio se referencia además por `(business_id,payment_method_id)`.
- La suma de componentes debe ser exactamente igual a `receivable_payments.amount` dentro de la transacción de confirmación.
- Cada componente produce cero o un efecto financiero inmediato según el medio. Si produce efecto, debe ser exactamente uno: efectivo en `cash_movements` o fondos/clearing en `fund_movements`. Un medio pendiente puede no producir movimiento confirmado inmediato, pero debe quedar explícitamente en estado pendiente y conciliable.
- **Dirección canónica de la referencia:** el movimiento de caja/fondos referencia al componente de cobro. El componente no almacena `cash_movement_id` ni `fund_movement_id`. Esto elimina la FK circular y deja una sola relación autoritativa. El movimiento de fondos conserva la cuenta elegida.
- En cada ledger, índice único parcial por `(business_id,payment_component_id)` cuando la referencia no sea NULL. La exclusión de doble efecto entre los dos ledgers se valida dentro de una única transacción de dominio y, si se implementa, con constraint trigger que compruebe ambos libros.
- Para un movimiento de fondos originado en componente de cobro, `branch_id` no puede ser NULL aunque la cuenta de fondos tenga alcance comercio: se conserva la sucursal que originó el cobro. El alcance de la cuenta se valida por separado.
- Aplicar un cobro a una deuda nunca crea un segundo movimiento de caja/fondos.

### 3.4 Aplicaciones de cobros

Las FK deben asegurar compatibilidad entre los tres titulares y los dos ámbitos:

- `(business_id,payment_branch_id,payment_id,client_id)` → cobro `(business_id,branch_id,id,client_id)`.
- `(business_id,receivable_branch_id,receivable_id,client_id)` → obligación `(business_id,branch_id,id,client_id)`.
- `(business_id,client_id)` → cliente.
- `(business_id,created_by_membership_id)` → membresía.
- `(business_id,client_id,reversal_of_application_id)` → aplicación original, mediante clave candidata autorreferente.
- CHECK `amount > 0`; la reversión es otro asiento positivo que se interpreta por la referencia al original y el tipo/transición de operación. No cambiar el importe del asiento original.
- El total aplicado neto no puede superar ni el cobro disponible ni el saldo pendiente de la obligación. Reversos acumulados tampoco pueden exceder el asiento original.

El importe de una aplicación no tiene columna de moneda porque v1 opera con una moneda funcional única por comercio. El trigger/servicio debe comprobar que cobro, obligación y contexto comercial corresponden a esa moneda. Si se habilita multimoneda en una versión futura, esta decisión debe revisarse antes de migrar.

### 3.5 Ledger de créditos a favor

El ledger conserva un solo titular: `(business_id,client_id)`. Las referencias deben usar claves compuestas que incluyan ese titular:

- `source_payment_id` → cobro mediante `(business_id,origin_branch_id,source_payment_id,client_id)` a `receivable_payments(business_id,branch_id,id,client_id)`.
- `source_return_id` → devolución mediante `(business_id,client_id,source_return_id)` a `sale_returns(business_id,client_id,id)`, solo si la devolución es nominativa.
- `source_sale_id` → venta mediante `(business_id,client_id,source_sale_id)` a `sales(business_id,client_id,id)` cuando el evento lo requiera.
- `target_receivable_id` → obligación mediante `(business_id,client_id,target_receivable_id)` a `receivables(business_id,client_id,id)`.
- `source_credit_entry_id` y `reversal_of_entry_id` → asiento anterior del mismo comercio/cliente.

Los campos anteriores son referencias alternativas, no una bolsa de FK independientes. Incorporar CHECK por `event_type` para restringir qué combinación de fuentes se admite; la coherencia entre devolución y venta original, y que la fuente sea un asiento de crédito elegible, se valida mediante constraint trigger/servicio transaccional.

Reglas de evento:
- `advance_created`: fuente de pago; aumenta crédito disponible.
- `payment_excess_credited`: fuente de pago; solo el excedente explícitamente separado del monto aplicado puede convertirse en crédito.
- `return_credit_issued`: fuente devolución nominativa; puede conservar también referencia a venta original para trazabilidad.
- `credit_applied`: fuente de crédito original y obligación destino.
- `credit_application_reversed`: referencia al asiento de aplicación revertido y al crédito original; aumenta nuevamente el disponible.
- `credit_reversed`: referencia al asiento compensado; requiere autorización y motivo.
- `adjustment_authorized`: requiere actor, motivo y autorización; no puede crear saldo por edición directa.

La unicidad idempotente y el bloqueo por cliente/crédito origen evitan doble acreditación o consumo. Un mismo importe no puede permanecer como remanente del pago y, a la vez, como crédito en el ledger.

### 3.6 Devoluciones y recepción física

- `sale_returns(business_id,original_sale_id)` → venta original; `branch_id` de la devolución identifica sucursal de gestión y puede diferir de la sucursal de venta.
- El `client_id` de la devolución debe ser exactamente igual al de la venta original, incluyendo NULL. Una FK compuesta convencional no resuelve correctamente ambos casos con nullable; usar constraint trigger diferible o validación transaccional obligatoria con prueba negativa.
- `sale_return_items(business_id,branch_id,sale_return_id)` → cabecera de devolución; `(business_id,original_sale_id,original_sale_item_id)` → renglón de la venta indicada. Una FK adicional debe asegurar que la venta del detalle es la venta original de la cabecera.
- `sale_return_receipts(business_id,sale_return_id,sale_return_item_id)` → detalle de esa misma devolución. `branch_id` identifica la sucursal receptora y debe pertenecer al comercio.
- Las cantidades acumuladas confirmadas por devolución no superan cantidad vendida neta de reversiones; las cantidades recibidas no superan lo devuelto pendiente de recepción. Estas son invariantes agregadas, no CHECK de una sola fila.
- El crédito monetario se registra una sola vez al confirmar la devolución aprobada; la recepción física solo controla inventario. No se genera egreso de caja.
- La reversión de devolución necesita una referencia inequívoca al documento/asiento original y una compensación de crédito, inventario y puntos. El diccionario aún no define una entidad/campo de reversión suficientemente explícito: debe cerrarse antes del DDL.

### 3.7 Autorizaciones y promesas

- `credit_authorizations(business_id,branch_id,client_id,sale_id)` debe apuntar a `sales(business_id,branch_id,client_id,id)`; autorización consumible una sola vez.
- `payment_promises(business_id,client_id)` → cliente; UNIQUE parcial `(business_id,client_id)` donde status=active.
- `payment_promise_receivables(business_id,promise_id,client_id)` → promesa y `(business_id,receivable_id,client_id)` → obligación. La asociación nunca genera movimiento financiero.
- El cálculo de cumplimiento suma aplicaciones netas reales a obligaciones asociadas, cada porción una sola vez. El índice único de promesa activa no reemplaza la serialización al crear/transicionar.

## 4. Restricciones de fila, agregadas y temporales

| Tabla/relación | Declarativa | Requiere transacción/trigger |
|---|---|---|
| sales | importes >= 0; idempotencia y numeración única | suma/conciliación de renglones, snapshots y efectos de confirmación |
| sale_items | cantidad > 0; línea única | totales, descuentos mayores restos, impuesto/base |
| receivables | una por venta; fechas/plazo válidos | saldo pendiente y vencido derivado |
| receivable_payments | amount > 0; número/idempotencia | componentes suman cabecera |
| payment_components | amount > 0; FK a medio habilitado | suma exacta y un solo efecto financiero |
| receivable_applications | amount > 0; FK tenant/cliente/sucursal | no sobreaplicar pago ni obligación; no sobrerrevertir |
| customer_credit_ledger | signo y tipo; FK tenant/cliente | no sobregiro; evento de fuente correcto; no duplicar importe |
| sale_returns | número/idempotencia; FK venta | cliente NULL-safe igual a venta; acumulado no supera venta |
| sale_return_items | cantidad > 0; FK al renglón original | acumulado devuelto neto |
| sale_return_receipts | cantidad > 0; FK al detalle | acumulado recibido y efecto stock único |
| payment_promises | importe > 0; UNIQUE parcial activa | cumplimiento al 100% y corte horario |
| credit_authorizations | idempotencia; FK venta/cliente | permiso, consumo único y exposición consolidada |

## 5. Hallazgos cruzados con caja/fondos

### V-01 — FK circular componente ↔ movimiento

**Hallazgo:** `payment_components` declara `cash_movement_id/fund_movement_id`, mientras `cash_movements/fund_movements` ya declaran `payment_component_id` como fuente. Esto duplica la relación y puede crear un ciclo de creación/migración.

**Resolución documental:** la referencia canónica queda en el ledger de caja/fondos hacia el componente. Se eliminan las columnas inversas de `payment_components`; el movimiento conserva el enlace y su cuenta. Se exige unicidad parcial por componente y control transaccional para impedir que el mismo componente genere ambos efectos.

### V-02 — Caja y sesión

**Hallazgo:** ventas y cobros tienen `cash_register_id` y `cash_session_id` opcionales, pero faltaba expresar nulidad conjunta y correspondencia exacta entre caja, sesión, sucursal y comercio.

**Resolución documental:** ambos campos son NULL juntos o NOT NULL juntos. Cuando existen, FK compuesta a la sesión que pertenece a esa caja/sucursal/comercio. La sesión debe estar confirmada y abierta en el momento del efecto; una FK no expresa ese estado temporal.

### V-03 — Identidad del cliente en relaciones financieras

**Hallazgo:** varias reglas decían “mismo cliente” sin definir la tupla de FK.

**Resolución documental:** claves candidatas compuestas incluyen business_id y client_id para pagos, obligaciones, aplicaciones, promesas y ledger de crédito. Las devoluciones requieren comparación NULL-safe porque ventas de mostrador pueden no tener cliente.

### V-04 — Reversión de devoluciones

**Hallazgo:** se describen estados anulada/revertida y compensaciones, pero falta una referencia física inequívoca y un contrato uniforme que permita limitar reversiones parciales/acumuladas.

**Pendiente:** definir campo/entidad de reversión y sus claves, incluyendo crédito monetario, recepción/stock y reversión Club. No crear una tabla adicional sin sincronizar las 193 entidades y el inventario RLS.

## 6. Casos de aceptación relacional específicos

1. Crear obligación con cliente distinto del cliente de la venta: rechazo por FK compuesta.
2. Crear obligación en sucursal distinta de la venta original: rechazo.
3. Aplicar cobro de un cliente a obligación de otro cliente: rechazo por FK compuesta.
4. Aplicar cobro de un comercio a obligación de otro: rechazo.
5. Aplicar un cobro originado en sucursal A a obligación de sucursal B del mismo comercio: permitido solo con permisos sobre ambos alcances.
6. Asociar componente de cobro a pago de otra sucursal: rechazo.
7. Registrar caja/sesión de sucursales diferentes o solo uno de los dos campos: rechazo.
8. Generar dos movimientos de caja/fondos para el mismo componente: rechazo.
9. Generar movimiento de caja y de fondos simultáneos para el mismo componente: rechazo.
10. Reintentar la misma aplicación o crédito con la misma clave: mismo resultado, sin duplicar asiento.
11. Reutilizar clave idempotente con payload distinto: conflicto.
12. Dos aplicaciones concurrentes no pueden exceder el saldo disponible del cobro ni la deuda.
13. Dos créditos concurrentes no pueden consumir dos veces el mismo saldo a favor.
14. Devolver más unidades de las vendidas netas de reversiones: rechazo.
15. Recibir físicamente más unidades que las devueltas pendientes: rechazo.
16. Devolver una venta nominativa asignando otro cliente: rechazo.
17. Devolver una venta mostrador asignándole cliente: rechazo.
18. Vincular renglón de devolución a otra venta o a otra devolución: rechazo.
19. Revertir más importe/cantidad que el asiento/documento original: rechazo.
20. Dos promesas activas simultáneas del mismo cliente/comercio: rechazo.

## 7. Pendientes que bloquean el DDL de este dominio

1. Definir el mecanismo definitivo de reversión de `sale_returns` y de sus efectos compensatorios.
2. Cerrar los CHECK por tipo de evento en `customer_credit_ledger`, incluidos los casos de ajuste y reversión.
3. Precisar las claves candidatas y el orden de columnas final contra los nombres exactos de cada tabla del diccionario de caja/fondos.
4. Definir si las FK circulares de fuente en los ledgers se resuelven con FK diferible o con procedimiento de creación en dos pasos; la referencia inversa en componentes ya se elimina.
5. Formalizar constraints diferibles/triggers para sumas de componentes, aplicaciones, créditos, devoluciones y recepciones.
6. Completar prueba de concurrencia PostgreSQL con aislamiento, locks, deadlocks y reintentos.
7. Completar predicados RLS por tabla/operación y pruebas independientes de FK.

## 8. Conclusión de etapa

El dominio de ventas, cobros, aplicaciones y créditos tiene ahora un contrato relacional explícito para las relaciones principales entre comercio, sucursal, cliente, documento, pago y ledger. Quedan pendientes de cierre antes del DDL las reversiones de devoluciones, algunos CHECK de eventos y las constraints agregadas. El siguiente dominio a revisar es compras, proveedores, recepciones, pagos y créditos de proveedor.

Esta revisión es documental: no se creó DDL, migración, tabla PostgreSQL, API ni código de aplicación. No se modificó Natural Claus.


## Reconciliación V-04 — Contrato de reversión de devoluciones definido documentalmente

El hallazgo V-04 queda **resuelto en el plano de diseño documental** mediante [CONTRATO_FISICO_REVERSO_DEVOLUCIONES_VENTAS.md](CONTRATO_FISICO_REVERSO_DEVOLUCIONES_VENTAS.md). El contrato define documento compensatorio total/parcial en `sale_returns`, vínculo a renglones originales, límites acumulados, crédito negativo enlazado al asiento original, compensación física/costo y reversión independiente del Club. No incorpora entidades nuevas.

La reversión no devuelve efectivo: el crédito de la devolución es para futuras compras y solo se revierte si está disponible o si sus aplicaciones pueden deshacerse válidamente. No se revierte stock si el bien no está físicamente disponible; no se reactivan lotes de puntos vencidos. Si no pueden compensarse todos los efectos requeridos, la transacción se rechaza íntegramente.

Quedan pendientes la incorporación formal de columnas a los diccionarios/matrices, el catálogo de estados/permisos, DDL, triggers/constraints agregadas y pruebas PostgreSQL de concurrencia/idempotencia. Por ello V-04 no está implementado ni habilita DDL.


## 12. Integración de base elegible de Club en devoluciones — 18-12-2026

Se incorpora a `sale_return_items` el snapshot `eligible_base_reversed NUMERIC(24,6) NOT NULL DEFAULT 0`. FK existentes a venta y renglón original permiten validar pertenencia; CHECK no negativo y restricción agregada bajo lock impiden que la suma neta de bases elegibles devueltas supere `sale_items.taxable_base`. El último tramo de devolución de un renglón absorbe residuo de precisión y deja la suma exactamente igual a la base original.

El ledger Club registra un `sale_return_reversal` por renglón devuelto con `source_sale_id`, `source_sale_return_item_id`, `reversal_of_ledger_entry_id` al único asiento `sale_earn` original y `eligible_base_snapshot` igual al snapshot de base elegible devuelta. La clave idempotente es única por comercio/renglón de devolución/efecto Club. Los puntos a revertir se determinan por diferencia entre objetivo acumulado HALF_UP y reversión previa, bajo lock del asiento original. No se crea asiento Club si la venta no generó puntos.

Cobros, aplicaciones de pago y aplicaciones de crédito no son fuentes de puntos; solo venta confirmada y devolución confirmada generan los efectos definidos. El resto de ventas/cobros no cambia.


## 9. Disparadores y expediente de aprobación

Las cancelaciones de ventas confirmadas, confirmaciones de devoluciones con impacto económico/físico, reversiones y excepciones de crédito se rigen por [MATRIZ_DISPARADORES_APROBACIONES_POR_OPERACION.md](MATRIZ_DISPARADORES_APROBACIONES_POR_OPERACION.md). La exposición de crédito se evalúa después de la operación e incluye obligaciones relacionadas y deuda vencida luego del plazo de gracia vigente; no se usa únicamente el importe aislado de la venta.

La autorización de crédito continúa en `credit_authorizations`, vinculada a venta/cliente/sucursal y consumible una sola vez. Las demás aprobaciones deben quedar vinculadas a la venta, devolución, cobro, aplicación o asiento de crédito concreto con FK tenant-safe y snapshot/hash; `audit_events` registra el hecho, pero no sustituye la integridad del dominio. No se permite aprobación posterior ni autoaprobación cuando el disparador exige segundo actor.
