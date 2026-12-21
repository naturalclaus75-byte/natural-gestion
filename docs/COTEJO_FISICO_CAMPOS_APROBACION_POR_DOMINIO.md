# Cotejo físico de aprobaciones por dominio: campos existentes y extensiones mínimas

**Fecha:** 18 de diciembre de 2026.  
**Estado:** revisión documental de compatibilidad. Especifica reutilización y cambios propuestos; no es DDL ni implementación.  
**Documentos rectores:** `REGISTRO_VERSIONADO_POLITICAS_SEGREGACION.md`, `MATRIZ_SEGREGACION_POR_PERMISO.md` y `MATRIZ_DISPARADORES_APROBACIONES_POR_OPERACION.md`.

## 1. Dictamen

No hace falta una tabla universal de aprobaciones ni duplicar `audit_events`. Los dominios ya contienen expedientes y eventos adecuados para conservar la decisión junto al efecto. El problema actual es la falta de uniformidad: algunos registran solicitante/aprobador/fecha, otros solo un actor, y casi ninguno conserva la versión de política, regla concreta, hash de los datos aprobados, vencimiento y consumo.

Se adopta una extensión común de **columnas lógicas sobre el registro tipado existente**, solo en operaciones que efectivamente requieran aprobación:

- Reutilizar el campo de solicitante/creador existente (`created_by_membership_id`, `requested_by_membership_id`, `actor_membership_id` o equivalente); no duplicarlo si ya identifica al solicitante.
- Reutilizar el aprobador existente (`approved_by_membership_id`, `authorized_by_membership_id` o `confirmed_by_membership_id`) solo cuando su semántica sea realmente la aprobación. No confundir aprobador con ejecutor/confirmador.
- Reutilizar la fecha existente (`approved_at`, `authorized_at`) si representa la aprobación previa. No inferirla de `confirmed_at`, `dispatched_at` ni `recorded_at`.
- Incorporar, cuando falten, la referencia a versión/regla, hash, vencimiento y consumo de la aprobación.
- No agregar una columna universal `approval_status`: el estado de la operación/expediente gobierna solicitud, aprobación, rechazo y ejecución. Los estados `pending`, `approved`, `rejected`, `expired`, `consumed` e `invalidated` de la autorización son transiciones lógicas; no deben contradecir el estado de dominio.
- La aprobación debe estar completa y vigente antes del efecto. El registro tipado y el efecto de ledger se confirman atómicamente.

## 2. Contrato común de evidencia

En cada entidad tipada que pueda requerir aprobación, incorporar solo si no existe un equivalente semántico:

| Campo lógico | Tipo propuesto | Regla |
|---|---|---|
| `approval_policy_version_id` | UUID NULL | Versión publicada evaluada; FK tenant-safe a `business_segregation_policy_versions(business_id,id)`. |
| `approval_policy_rule_id` | UUID NULL | Regla exacta evaluada; FK compuesta a `business_segregation_policy_rules(business_id,policy_version_id,id)`, con `approval_policy_version_id` coincidente. |
| `approval_payload_hash` | CHAR(64) NULL | SHA-256 hexadecimal minúsculo del payload canónico de los datos materiales aprobados. No almacenar un segundo snapshot completo. |
| `approval_expires_at` | TIMESTAMPTZ NULL | Vencimiento de la aprobación; generado por servidor. |
| `approval_consumed_at` | TIMESTAMPTZ NULL | Instante server-side de consumo junto al efecto. |

Reglas de integridad:
1. Los cinco campos son NULL si no se requirió aprobación.
2. Si se requirió y se aprobó, versión, regla, hash, aprobador y fecha de aprobación deben estar presentes. Si la regla define `approval_validity_seconds`, el vencimiento debe ser posterior a la aprobación; si no define plazo, `approval_expires_at` queda NULL. El consumo es NULL mientras el expediente siga pendiente y se completa al confirmar el efecto; nunca puede preceder a la aprobación.
3. Una autorización pendiente no puede producir ledger, stock, caja, crédito, puntos, obligación, entrega ni envío.
4. Una aprobación solo puede consumirse una vez. La unicidad/idempotencia existente se conserva y se complementa con control transaccional.
5. El hash incluye los datos que cambian el riesgo o efecto: tenant, sucursal(es), documento y líneas, importe/moneda, cantidad/unidad, contraparte, beneficiario/destino, medio/cuenta, puntos/lotes, contenido/destinatario, según el dominio. Excluye datos volátiles no materiales.
6. Antes de ejecutar, el servidor vuelve a calcular el hash y valida política vigente, regla, permiso, membresía, sucursal, exposición acumulada y vencimiento. Diferencia material invalida la aprobación.
7. Para las reglas que exigen separación, solicitante, aprobador y ejecutor deben ser actores distintos según la matriz. Tener varios roles no crea identidades distintas.
8. FK a versión y regla deben incluir `business_id`; la regla debe pertenecer a la versión referenciada. Requiere clave candidata `UNIQUE (business_id, policy_version_id, id)` en reglas si no existe ya.
9. Los índices FK se crean en columnas hijas cuando no estén cubiertas por PK/UNIQUE. Índices parciales por estado solo si se materializa estado pendiente; no duplicar estado derivado.

## 3. Cotejo por dominio

### 3.1 Ventas, devoluciones y crédito de clientes

| Registro actual | Campos ya disponibles | Dictamen y extensión |
|---|---|---|
| `credit_authorizations` | `branch_id`, cliente/venta, tipo, límite/exposición antes y después, deuda vencida, motivo, `authorized_by_membership_id`, `authorized_at`, idempotencia | Reutilizarlo. La solicitud se identifica con `sales.created_by_membership_id`; no duplicar solicitante en la autorización. Agregar `approval_policy_version_id`, `approval_policy_rule_id`, `approval_payload_hash`, `approval_expires_at`, `approval_consumed_at`. El consumo ocurre atómicamente al confirmar la venta. El importe, cliente, sucursal y snapshots de exposición ya son parte del hash. |
| `sale_returns` | `created_by_membership_id`, `confirmed_by_membership_id`, `confirmed_at`, motivo, importe reconocido | `confirmed_by` es ejecutor, no aprobador. Agregar `approved_by_membership_id`, `approved_at` y los cinco campos comunes. La aprobación se consume al confirmar crédito comercial; recepción física sigue separada. |
| Reversión de devolución | `document_kind`, `reversal_of_sale_return_id`, motivo y actor/instante de autorización ya adoptados | Reutilizar `sale_returns` como documento compensatorio. Normalizar actor/instante a `approved_by_membership_id/approved_at` y agregar los cinco campos comunes. El ejecutor queda en `confirmed_by_membership_id`. |
| Cancelación de venta confirmada | `sales` y reversos/devoluciones no definen aún un expediente inequívoco de cancelación total de venta | **Bloqueante documental:** distinguir cancelación técnica sin efectos de reversión económica/física. No reutilizar devolución de cliente como cancelación de venta ni aprobar un estado sin un efecto compensatorio tipado. Definir el registro tipado de reversión de venta antes del DDL; no se crea aquí una entidad nueva por decisión unilateral. |
| Cobros, aplicaciones y crédito a favor | `receivable_payments`, `receivable_applications`, `customer_credit_ledger` tienen actor, motivo, fecha, idempotencia y referencias tipadas; reversos append-only | Reutilizar la fila de aplicación/asiento compensatorio como evidencia del efecto. En ajustes manuales y `credit_reversed` que exijan aprobación, agregar aprobador/fecha y campos comunes. No duplicar aprobación en la cabecera del cobro y en cada aplicación si el disparador se evaluó para el documento completo; si la regla se evalúa por aplicación, anclarla a cada fila. |

### 3.2 Compras y proveedores

| Registro actual | Campos ya disponibles | Dictamen y extensión |
|---|---|---|
| `purchase_receipt_discrepancy_events` | `actor_membership_id`, `approved_by_membership_id`, fechas, motivo/evidencia, idempotencia y reversión | Reutilizar actor como solicitante y aprobador existente. Agregar `approved_at` (si no existe en versión física), más los cinco campos comunes. La regla/hash cubre diferencia, recepción, compra, producto, cantidad, unidad y resolución. |
| `purchase_item_closures` | `closed_by_membership_id`, `approved_by_membership_id`, `closed_at`, motivo e idempotencia | Reutilizar solicitante y aprobador. Agregar `approved_at` y los cinco campos comunes. `closed_at` es cierre, no fecha de aprobación. |
| `purchase_returns` | `created_by_membership_id`, `dispatched_by_membership_id`, `dispatched_at`, motivo, compra/proveedor y sucursal | `dispatched_by` es ejecutor. Agregar `approved_by_membership_id`, `approved_at` y los cinco campos comunes cuando se active el disparador. El hash incluye compra/recepción, líneas/cantidades/costo origen, sucursal y proveedor. |
| `supplier_payments` | `created_by_membership_id`, `confirmed_by_membership_id`, `confirmed_at`, total/moneda, proveedor/sucursal e idempotencia | `confirmed_by` es ejecutor. Agregar `approved_by_membership_id`, `approved_at` y los cinco campos comunes si se requiere aprobación por importe/destino/riesgo. Componentes y aplicaciones siguen sus FK tipadas; no duplicar la misma aprobación en cada componente. |
| Reversión de pago a proveedor | El pago tiene estado `reversed` y movimientos compensatorios, pero el contrato no identifica una fila/evento tipado inequívoco que contenga la solicitud y aprobación de la reversión | **Bloqueante documental:** definir anclaje tipado de reversión y sus referencias a pago/componentes/aplicaciones. No usar `audit_events` como único soporte ni editar el pago original. |

### 3.3 Caja, fondos y arqueos

| Registro actual | Campos ya disponibles | Dictamen y extensión |
|---|---|---|
| `cash_count_adjustments` | Solicitante, aprobador, `requested_at`, `approved_at`, estado, motivo, importe/moneda e idempotencia | Es el anclaje correcto. Agregar los cinco campos comunes. `cash_movements.created_by_membership_id` conserva al actor que publica el movimiento; no duplicar esa ejecución en el ajuste. |
| `cash_movements` manuales | `created_by_membership_id`, motivo, sesión/caja/sucursal, importe/moneda, idempotencia | Es un ledger append-only, no hay expediente separado para ingreso/retiro manual. Para operaciones con aprobación condicional, agregar `approved_by_membership_id`, `approved_at` y los cinco campos comunes directamente al movimiento. No crear un registro de aprobación sin efecto ni movimiento duplicado. |
| `internal_cash_transfers` y eventos | Cabecera conserva solicitante/despachador/receptor; `internal_cash_transfer_events` es append-only e incluye actor, evento y fecha | Reutilizar evento `approved` como evidencia de la transición. Ampliar ese evento con los cinco campos comunes y FK tenant-safe. No agregar aprobador redundante a la cabecera si el evento lo registra inequívocamente. |
| `fund_transfers` | `requested_by_membership_id`, `confirmed_by_membership_id`, `confirmed_at`, motivo e idempotencia | Confirmador no debe presumirse aprobador. Agregar `approved_by_membership_id`, `approved_at` y los cinco campos comunes para reglas que exijan aprobación previa; conservar confirmador como ejecutor. |
| `cash_fund_transfers` | `prepared_by`, `dispatched_by`, `confirmed_by`, timestamps, evidencia y motivo | Agregar `approved_by_membership_id`, `approved_at` y los cinco campos comunes cuando se active el disparador. Despacho y confirmación física continúan separados. |

### 3.4 Inventario, transferencias y costos

| Registro actual | Campos ya disponibles | Dictamen y extensión |
|---|---|---|
| `inventory_adjustments` | `created_by_membership_id`, `approved_by_membership_id`, `confirmed_by_membership_id`, `created_at`, `confirmed_at`, motivo e idempotencia | Reutilizar creador, aprobador y confirmador. Agregar `approved_at` y los cinco campos comunes. El hash incluye productos, unidades, cantidades, sucursal y costos snapshot. |
| Conciliación de `stock_counts` | Sesión/corte/recuentos; la conciliación genera ajuste | No duplicar aprobación en la sesión de conteo. La autorización se ancla al `inventory_adjustments` generado; la conciliación solo lo referencia mediante relación tipada existente. |
| `stock_transfers` | Solicitante, aprobador, despachador, `approved_at`, estado y correlación | Reutilizar todos los actores/fechas. Agregar los cinco campos comunes. Hash incluye origen/destino, productos, cantidades, unidades y costos snapshot. Recepción y discrepancia son eventos posteriores, no quedan aprobadas por la aprobación de despacho. |
| `product_cost_events` | `created_by_membership_id`, motivo, fuente tipada, reversión, secuencia e idempotencia | Para eventos de cambio sensible de costo, agregar `approved_by_membership_id`, `approved_at` y los cinco campos comunes. Eventos automáticos de compra/venta/transferencia no requieren un segundo aprobador por el solo hecho de crear un evento de costo; heredan la autorización del documento fuente cuando corresponda. |

### 3.5 Club de Beneficios

| Registro actual | Campos ya disponibles | Dictamen y extensión |
|---|---|---|
| `loyalty_point_ledger` | Actor, motivo, fecha, idempotencia, correlación, fuentes tipadas y snapshots de regla; no tiene autorizador explícito uniforme | Agregar `authorized_by_membership_id`, `authorized_at` y los cinco campos comunes para `manual_earn`, `manual_adjustment_credit/debit` y cualquier otro asiento que active regla. La acreditación no crea el asiento hasta aprobarse; el asiento conserva al solicitante/actor y al autorizador. |
| `loyalty_redemption_events` | `created_by_membership_id`, `authorized_by_membership_id`, motivo, fecha, idempotencia y vínculo al canje | Reutilizar aprobador existente; agregar los cinco campos comunes en eventos de reversión/cancelación que requieran aprobación. No exigir aprobación doble para canje ordinario por defecto. |
| `loyalty_redemptions` | Creador, estado, fecha de confirmación e idempotencia | No agregar aprobación general a la cabecera: canje ordinario no la exige. Si una excepción se aprueba, la evidencia queda en el evento específico correspondiente. |

### 3.6 Informes, exportaciones y WhatsApp

| Registro actual | Campos ya disponibles | Dictamen y extensión |
|---|---|---|
| `report_exports` | Artefacto vinculado a ejecución; permisos y revalidación de descarga. El diccionario debe cotejar solicitante/hash/snapshot | Cuando se active umbral de volumen/sensibilidad, conservar aprobación en el registro de exportación (no en `audit_events`): aprobador/fecha y los cinco campos comunes. El hash incluye ejecución, filtros, sucursales, columnas, destinatario y manifiesto del artefacto. |
| `notification_deliveries` WhatsApp | Canal, destinatario, proveedor, estado, intentos, fechas, error saneado e idempotencia | La regla funcional exige aprobación individual por mensaje, pero los campos actuales de entrega no la modelan. Agregar solicitante, `approved_by_membership_id`, `approved_at` y los cinco campos comunes a la entrega WhatsApp. Hash incluye contenido exacto/versionado y destinatario normalizado; reintento conserva hash y clave. Cambio de contenido/destinatario crea nueva entrega y exige aprobación nueva. |

### 3.7 Restauraciones, importaciones y sincronización

- Restauración: el expediente tenant-level debe conservar solicitante, aprobador y ejecutor distintos. Si el expediente/backup job actual no contiene esas relaciones, se debe ampliar ese registro técnico tipado antes del DDL; no usar la auditoría como expediente.
- Importaciones: anclar aprobación condicional al lote/import job existente, con hash del archivo, resumen de filas/efectos, solicitante, aprobador, versión/regla, vencimiento y consumo. No crear efectos parciales antes de aprobación.
- Sincronización offline: los reintentos con la misma clave/hash reutilizan la autorización ya consumida. Una clave con hash distinto es conflicto no aprobable; no crear una aprobación genérica para el worker.

## 4. Índices, FK y constraints derivados

1. Versiones: asegurar clave candidata `UNIQUE (business_id,id)` en `business_segregation_policy_versions`.
2. Reglas: asegurar `UNIQUE (business_id,policy_version_id,id)`; FK de regla a versión con `(business_id,policy_version_id)`.
3. En cada entidad extendida: FK `(business_id,approval_policy_version_id)` a versión; FK `(business_id,approval_policy_version_id,approval_policy_rule_id)` a regla. La segunda FK garantiza que regla y versión coinciden.
4. FK a solicitante/aprobador/ejecutor deben apuntar a membresías del mismo comercio; si ya existen, reutilizarlas y verificar estado vigente en el servicio/trigger.
5. CHECK condicional: todos los campos de evidencia presentes cuando hay aprobador; todos NULL cuando no hay aprobación requerida. Los campos de actor/fecha de ejecución no sustituyen aprobación.
6. Índices B-tree para las FK nuevas solo si no quedan cubiertas por índice existente. Para revisión operativa, índices parciales sobre expedientes pendientes por comercio/sucursal/fecha, solo donde exista un estado pendiente real.
7. No indexar hash por defecto ni guardar hash como secreto. No incluir payload sensible completo en auditoría.
8. La política publicada es inmutable; las FK conservan la versión histórica exacta aunque cambie la política vigente.
9. Todas las escrituras de aprobación, consumo y efecto se realizan en una transacción del dominio con locks deterministas. Los triggers de integridad no deben reemplazar las validaciones de permiso/alcance del servicio.

## 5. Pendientes bloqueantes antes del DDL

1. El anclaje tipado de cancelación/reversión de venta confirmada y reversión de pago a proveedor queda definido en `CONTRATOS_TIPADOS_REVERSOS_VENTA_Y_PAGO_PROVEEDOR.md`; las seis entidades de reversión, `sale_payment_components` para cobros iniciales y `sale_fulfillment_events` para evidencia de cumplimiento, junto con sus FK a ledgers, quedan conciliadas en diccionarios, matriz relacional e inventario. Los campos de aprobación residen en las cabeceras de reversión; los detalles heredan autorización del expediente.
2. Cotejar los nombres exactos y claves candidatas de `report_exports`, `notification_deliveries`, expedientes de restauración e import jobs en sus diccionarios antes de fijar las columnas físicas.
3. Confirmar si el motor de aprobación permite un solo aprobador en v1 para todas las reglas actuales; ningún permiso actual exige dos aprobadores humanos universales.
4. Aprobar umbrales/monedas/unidades/ventanas anti-fraccionamiento. Una regla condicional incompleta no se publica.
5. Aplicar estas extensiones a los diccionarios e inventario físico, cerrar constraints, FK, índices, triggers, grants, RLS y pruebas de concurrencia/rollback.

**Límite:** el cotejo y las extensiones son especificación documental. No crea tablas, columnas reales, migraciones, funciones, triggers, RLS ni motor de aprobación desplegado.


## 6. Cierre de los dos anclajes bloqueantes — 18 de diciembre de 2026

El diseño tipado queda definido en [CONTRATOS_TIPADOS_REVERSOS_VENTA_Y_PAGO_PROVEEDOR.md](CONTRATOS_TIPADOS_REVERSOS_VENTA_Y_PAGO_PROVEEDOR.md): `sale_reversals` y `receivable_adjustments` para cancelación integral de venta; `supplier_payment_reversals` y `supplier_payment_reversal_components` para reversión total/parcial de pago a proveedor. Los cuatro expedientes incluyen evidencia de aprobación común cuando corresponda, separación solicitante/aprobador/ejecutor, hash, vencimiento, consumo e idempotencia.

La cancelación de venta queda diferenciada de devolución: solo procede si existe evidencia autoritativa de que la mercadería sigue bajo custodia del comercio y no hubo efectos incompatibles. Si no puede demostrarse, el flujo queda bloqueado; la devolución del cliente es el proceso correcto cuando el producto ya fue entregado. La reversión de pago compensa aplicaciones, créditos y fondos sin editar el pago original.

Pendiente antes de DDL: cotejo de las FK concretas de ledgers afectados, incorporación de permisos atómicos al catálogo y clasificación de permisos, y definición de umbrales comerciales. El diseño no crea tablas ni implementación real.


## 7. Cotejo de aprobación y relaciones con ledgers — cierre de etapa

La aprobación se conserva en las cabeceras `sale_reversals` y `supplier_payment_reversals`; `sale_reversal_items`, `sale_reversal_refund_components` y `supplier_payment_reversal_components` no duplican aprobador ni evidencia: son detalles fuente subordinados al expediente aprobado. La ejecución valida que el hash de cabecera y detalles siga coincidiendo con el payload aprobado, y consume la autorización en la misma transacción que los asientos.

Las FK concretas a inventario, costos, aplicaciones, créditos, caja/fondos y Club quedan en `MATRIZ_RELACIONES_CLAVES_FORANEAS_RESTRICCIONES.md` §13. El total vigente de matriz maestra e inventario RLS es 201 entidades. Los permisos específicos y la evidencia autoritativa de entrega/retirada ya están documentados. Siguen pendientes umbrales/valores comerciales y DDL/RLS SQL/pruebas; este cierre no implementa funcionalidad.


## 8. Permisos de aprobación separados

La cancelación de venta usa `sales.cancel` para solicitar/ejecutar y `sales.cancel.approve` para aprobar cuando la política exige segundo actor. La reversión de pago a proveedor usa `supplier_payments.reverse` para solicitar/ejecutar y `supplier_payments.reverse.approve` para aprobar. Los permisos de aprobación son especiales, delegables solo con autoridad especial explícita, de alcance `branch` y clasificados `second_actor_conditional`; no están en plantillas iniciales. El aprobador debe ser distinto del solicitante y ejecutor. La matriz técnica y de segregación cubre 202 códigos sin faltantes ni duplicados. No se conceden grants por esta actualización.


## 9. Evidencia de cumplimiento y condición de reversión

La cancelación de venta ya no depende de una inferencia por ausencia de movimientos. Las ventas directas requieren `sale_fulfillment_events` con evidencia `handover_not_completed` completa por renglón y sin `handover_confirmed`; las ventas web se acreditan mediante `order_deliveries` con firma o prueba de transportista, archivo privado/hash y su puente `delivery_sales`. La falta de prueba es estado desconocido y bloquea la cancelación. El expediente `sale_reversals` incorpora en su hash la evaluación de estos hechos. El inventario maestra/RLS asciende a 201 entidades.


## 4. Alineación de aprobación WhatsApp con publicación recuperable — 21/12/2026

La aprobación individual por mensaje es una precondición de despacho, no una tarea posterior ni una simple auditoría. El worker de `notification_deliveries` debe validar antes de enviar:

- solicitante y destinatario normalizado exacto;
- contenido exacto y versión de plantilla, representados por `approval_payload_hash`;
- aprobador autorizado, fecha y versión/regla de política;
- vigencia y no consumo previo de la aprobación;
- consentimiento, destino verificado, canal habilitado y autorización vigente del destinatario.

El consumo de la aprobación y la transición que habilita el despacho deben ser atómicos. La llamada externa se realiza fuera de la transacción de dominio. El reintento conserva clave idempotente, hash y destinatario; no permite modificar el contenido aprobado. Cualquier cambio material exige una nueva entrega y aprobación. Activar WhatsApp, una plantilla, grupo, alerta o automatización nunca constituye aprobación.

La extensión lógica de campos de §3.6 se interpreta junto con los cinco campos comunes de §2; no crea una tabla universal de aprobaciones ni una outbox genérica. Si la política exige separación de funciones, solicitante y aprobador deben ser actores distintos. Los detalles físicos exactos, índices, RLS y pruebas continúan pendientes; no hay DDL ni implementación.
