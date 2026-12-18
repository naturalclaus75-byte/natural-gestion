# Auditoría de cobertura física — compras, proveedores, recepciones, devoluciones y pagos

**Fecha:** 18 de diciembre de 2026.  
**Estado:** revisión documental del lote 4; no es DDL, migración, prueba PostgreSQL ni implementación.  
**Ámbito:** proveedores, documentos de compra, renglones, recepciones, diferencias, cierres de cantidades, devoluciones físicas, obligaciones, pagos, componentes, aplicaciones, créditos, reversiones y costos de adquisición.

## 1. Dictamen ejecutivo

El dominio contiene **18 entidades nominales**. Las 18 aparecen en la matriz maestra y en el inventario físico/RLS; también están relacionadas en la matriz de FK. El diccionario físico contiene apartados específicos para las 18 entidades, incluidas las dos entidades de reversión de pagos incorporadas posteriormente.

La cobertura nominal es completa (**18/18**), pero eso no equivale a cierre físico definitivo. Hay campos descritos en formato abreviado, restricciones agregadas que dependen de transacciones/locks y decisiones contables/comerciales pendientes. No se autoriza generar DDL por esta auditoría.

## 2. Cobertura nominal cruzada

| Entidad | Matriz maestra | Inventario RLS | Diccionario físico | Dictamen |
|---|---:|---:|---:|---|
| `suppliers` | Sí | Sí | §3 | Cubierta |
| `purchases` | Sí | Sí | §4 | Cubierta |
| `purchase_items` | Sí | Sí | §5 | Cubierta |
| `purchase_receipts` | Sí | Sí | §6 | Cubierta |
| `purchase_receipt_items` | Sí | Sí | §7 | Cubierta |
| `purchase_receipt_discrepancies` | Sí | Sí | §8 | Cubierta |
| `purchase_receipt_discrepancy_events` | Sí | Sí | §8.1 | Cubierta |
| `purchase_item_closures` | Sí | Sí | §9 | Cubierta |
| `purchase_returns` | Sí | Sí | §10 | Cubierta |
| `purchase_return_items` | Sí | Sí | §11 | Cubierta |
| `payables` | Sí | Sí | §12 | Cubierta |
| `supplier_payments` | Sí | Sí | §13 | Cubierta |
| `supplier_payment_components` | Sí | Sí | §14 | Cubierta |
| `payable_applications` | Sí | Sí | §15 | Cubierta |
| `supplier_credit_ledger` | Sí | Sí | §16 | Cubierta |
| `acquisition_cost_allocations` | Sí | Sí | §17 | Cubierta |
| `supplier_payment_reversals` | Sí | Sí | §29.1 | Cubierta |
| `supplier_payment_reversal_components` | Sí | Sí | §29.2 | Cubierta |

**Control de conteo:** La tabla enumera las 18 entidades del dominio, incluidas las dos entidades de reversión de pagos. No se agrega ninguna entidad nueva en este lote. El total global vigente continúa en **202 entidades**.

## 3. Correcciones realizadas al diccionario

1. **Índice sobre estado inexistente:** el índice anterior mencionaba `purchase_receipt_discrepancies.resolution_status`, pero la entidad no almacena ese campo; su estado actual se deriva de `purchase_receipt_discrepancy_events`. Se sustituyó por índices sobre fecha de detección y por índices de consulta del ledger de eventos. No se crea una proyección duplicada ni un índice parcial sobre un estado derivado.
2. **Aprobación de resoluciones:** `purchase_receipt_discrepancy_events` incorpora `approved_at`, separado de `occurred_at` y `recorded_at`.
3. **Cierre de cantidades:** `purchase_item_closures` incorpora `approved_at`; `closed_at` sigue siendo el instante del efecto, no la aprobación.
4. **Devolución física:** `purchase_returns` incorpora aprobador, fecha y evidencia versionada de aprobación. `dispatched_by_membership_id` sigue siendo el ejecutor.
5. **Pago a proveedor:** `supplier_payments` incorpora aprobador, fecha y evidencia versionada de aprobación. `confirmed_by_membership_id` sigue siendo el ejecutor/confirmador.
6. **Numeración documental:** se ordenaron los títulos añadidos para evitar números de sección duplicados.
7. **Reglas comunes:** se incorporó una tabla explícita que indica solicitante, aprobador, fecha y momento de consumo para los cinco expedientes que pueden requerir aprobación.

Los campos comunes son `approval_policy_version_id`, `approval_policy_rule_id`, `approval_payload_hash`, `approval_expires_at` y `approval_consumed_at`. Permanecen NULL cuando no se exige aprobación. Los umbrales y vencimientos no se inventan.

## 4. Contratos relacionales confirmados documentalmente

- La recepción puede ocurrir en sucursal distinta de la compra, dentro del mismo comercio y con permiso. `purchase_receipt_items.purchase_id` redundante permite demostrar que la recepción y el renglón pertenecen a la misma compra mediante FK compuestas.
- Las devoluciones físicas vinculan compra, proveedor, recepción aceptada, renglón original y producto. El despacho reduce stock y costo; no crea crédito financiero automáticamente.
- La obligación `payables` nace una sola vez al confirmar una compra con `financial_effect=true`. El documento sin efecto financiero no genera deuda.
- El pago es independiente de la compra y puede aplicarse a varias obligaciones del mismo proveedor. Se conserva sucursal pagadora y sucursal de origen de cada obligación; la cuenta corriente se consolida por comercio/proveedor.
- Los componentes de pago no guardan FK inversa a caja/fondos. Los ledgers apuntan a los componentes y evitan que una misma porción genere dos salidas.
- `payable_applications` es el registro canónico de aplicación. No se duplica el consumo del crédito en `supplier_credit_ledger`.
- Las fuentes de `payable_applications` y `supplier_credit_ledger` son tipadas; no se acepta `source_type/source_id` como FK polimórfica libre.
- La reversión de pago está tipada en cabecera y detalle. Cada detalle distingue reintegro real, crédito a favor para futuras compras o pago no liquidado; no se registra dinero entrante si no se recibió.
- `fund_movements.supplier_credit_entry_id` referencia el asiento que reconoce un reintegro recibido del proveedor; el ledger no guarda FK inversa.
- La recepción, movimiento de inventario y evento de costo deben confirmarse atómicamente. Los gastos de adquisición no se capitalizan por defecto.

## 5. Cobertura RLS y seguridad

Las 18 entidades figuran en el inventario físico con su ámbito T/B/H. La política general establece:

- Proveedores como agenda compartida por comercio; acceso por permiso.
- Compras, recepciones, devoluciones y sus detalles bajo tenant y alcance de sucursal.
- Obligaciones y créditos consolidados por proveedor/comercio, con sucursal de origen conservada y permiso consolidado explícito para operaciones cruzadas.
- Pagos y componentes bajo sucursal pagadora; reversiones conservan proveedor, moneda y sucursal del pago original.
- Ledgers, aplicaciones, recepciones y documentos confirmados append-only; sin UPDATE/DELETE ordinarios.
- Escrituras únicamente mediante servicios transaccionales de dominio; RLS no sustituye la validación de permisos, sucursal, proveedor ni saldos.

**Límite:** los perfiles están especificados, pero aún no existen predicados SQL, grants ni pruebas positivas/negativas con el rol runtime de PostgreSQL.

## 6. Pendientes que permanecen abiertos

### 6.1 Decisiones comerciales y contables

1. Definir si v1 incluye un pedido de compra separado del documento de compra confirmado.
2. Cerrar el catálogo de tipos de documento y cuáles generan efecto financiero.
3. Cerrar catálogos de motivos, diferencias y resoluciones de recepción.
4. Definir el tratamiento físico de mercadería dañada/rechazada que permanece en sucursal: cuarentena o stock no vendible, si corresponde.
5. Aprobar la valuación contable de devoluciones a proveedor bajo `last_cost` y `weighted_average`, conservando snapshots y sin reescribir historia.
6. Definir qué gastos pueden capitalizarse, cuándo y con qué método de prorrateo. Por defecto no se capitalizan.
7. Aprobar umbrales, reglas de segregación y vencimientos por operación; no se asignan valores arbitrarios.

### 6.2 Integridad agregada y transacciones

1. Cerrar triggers diferibles o servicios transaccionales para acumulado recibido/cerrado, sobrantes autorizados, cantidades devueltas y saldo físico disponible.
2. Formalizar la exclusividad de un efecto de caja/fondos por componente y la conciliación de pagos mixtos.
3. Completar las restricciones de aplicación/reversión concurrente para no superar saldo de obligación, pago ni crédito.
4. Cerrar la conciliación matemática de reversión por componente entre aplicaciones compensadas, crédito revertido, reintegro recibido, crédito nuevo o pago no liquidado.
5. Completar límites de capitalización por fuente, recepción y renglón, con prevención de doble asignación.
6. Cerrar referencias exactas de actores y evidencias privadas, así como claves candidatas e índices de soporte que aún dependan de los diccionarios maestros.
7. Definir proyecciones de deuda/crédito, reconstrucción y conciliación periódica desde documentos y ledgers.

### 6.3 Estado de especificación de invariantes

Se creó `CONTRATOS_INTEGRIDAD_AGREGADA_COMPRAS_PAGOS_COSTOS.md`, que formaliza las ecuaciones y bloqueos necesarios para recepciones/cierres, devoluciones, obligaciones, pagos, aplicaciones, crédito, reversión parcial y asignaciones de costos. También distingue la descomposición de la reversión por fuente original de su destino de restitución (dinero, crédito futuro o pago no liquidado). La regla de costos permite distribuir un gasto en varias asignaciones sin exceder el importe capitalizable; no se usa UNIQUE simple sobre `expense_id`.

Esto resuelve la ambigüedad documental de esas reglas, no su implementación. Continúan pendientes las decisiones de negocio/contables, la fuente externa tipada de costos cuando no exista `expense_id`, FK/índices definitivos, locks/servicios/triggers y pruebas reales.

### 6.4 Pruebas y operación

- Pruebas de concurrencia, deadlocks, idempotencia y reintentos con payload igual/distinto.
- Pruebas de aislamiento tenant y sucursal, incluido pago desde una sucursal aplicado a deuda de otra.
- Pruebas de reversión parcial repetida y exclusión entre reintegro monetario y crédito a favor.
- Pruebas de reconstrucción de saldos de proveedores y conciliación de caja/fondos.
- Predicados RLS, grants y pruebas con rol runtime real.
- Retención/particionado y observabilidad de ledgers y documentos.

## 7. Criterio de salida del lote

El lote queda **revisado y corregido documentalmente**, con las invariantes agregadas formalizadas en un contrato separado, pero no cerrado para DDL. Para considerarlo listo para migraciones se requiere resolver o diferir explícitamente cada pendiente de §6, verificar todas las FK contra claves candidatas reales, completar el cierre columna por columna y ejecutar pruebas PostgreSQL. El plan M06 sigue bloqueado hasta entonces.

No se creó SQL, migración, tabla, backend, API ni módulo de aplicación. Natural Claus no fue modificado.


## 8. Auditoría de segundo nivel de claves e índices — 18 de diciembre de 2026

La auditoría complementaria `AUDITORIA_CLAVES_CANDIDATAS_FK_E_INDICES_COMPRAS_2026-12-18.md` detectó que la cobertura nominal 18/18 no acredita que todas las FK sean construibles: se agregó la necesidad de claves candidatas exactas para `supplier_payments` y `purchase_return_items`; se dejó explícito el cierre de igualdad de moneda en componentes de pago y de sucursal/producto entre fuentes y ledgers de inventario/costo; y se exige inventario de índices del lado hijo para cada FK. La revisión mantiene la arquitectura de fuentes tipadas unidireccionales y confirma que los efectos de stock/costo, pagos/caja-fondos, aplicaciones/crédito y reversión no deben duplicarse. El lote continúa bloqueado para DDL hasta cerrar estos puntos y ejecutar pruebas PostgreSQL.

## 9. Cierre explícito de FK de la cadena de compras — 18/12/2026

Se amplió el diccionario físico con una subsección de tuplas hija → padre para compras, renglones, recepciones, detalles, diferencias, eventos de resolución, cierres y devoluciones. Se enumeraron también los índices hijos que deben derivarse de las FK elegidas.

El cierre no se declara total: siguen condicionadas las claves exactas de catálogos de producto/unidad/presentación y membresías; la relación de diferencia a detalle necesita elegir una única forma no redundante; falta declarar/confirmar algunas claves candidatas extendidas; y la coincidencia de sucursal entre recepción, diferencia y sus eventos exige FK extendida o constraint trigger diferible. La sucursal alternativa de recepción está permitida bajo autorización y no debe forzarse como igualdad con la sucursal de compra.

El nuevo apartado distingue FK declarativas de reglas de autorización, saldo físico, cantidades agregadas y contexto que debe validarse transaccionalmente. No se generó DDL ni se afirma que existan constraints desplegadas.

## 7. Cotejo de claves candidatas maestras — 18/12/2026

Se cotejaron las claves de catálogo y tenancy citadas por las FK de compras contra los diccionarios físicos fuente. Quedan confirmadas documentalmente:
- branches(business_id,id) mediante UNIQUE (business_id,id).
- business_memberships(business_id,id) mediante UNIQUE (business_id,id).
- suppliers(business_id,id) mediante UNIQUE (business_id,id).
- products(business_id,id) mediante UNIQUE (business_id,id).
- units_of_measure(business_id,id) mediante UNIQUE (business_id,id).
- product_presentations(business_id,product_id,id) mediante UNIQUE (business_id,product_id,id).

**Hallazgo:** la tupla de presentación que aparecía en §24.1 estaba invertida respecto de la UNIQUE maestra. La FK correcta es (business_id,product_id,presentation_id) → product_presentations(business_id,product_id,id). La tupla (business_id,presentation_id,product_id) no está respaldada por la clave candidata declarada.

Para diferencias de recepción se recomienda una única FK directa al detalle (business_id,receipt_id,receipt_item_id) → purchase_receipt_items(business_id,receipt_id,id). El renglón/producto se deriva del detalle; si se conserva purchase_item_id redundante, su igualdad se valida por trigger diferible/servicio transaccional, no por una FK no respaldada.

**Estado:** claves maestras cotejadas; no equivale a cierre de todas las FK de cadena. Siguen pendientes la coincidencia de sucursal entre diferencia y recepción, la clave padre (business_id,branch_id,id) de diferencias para eventos, la decisión final sobre columnas redundantes, el inventario definitivo de índices hijos y las invariantes agregadas. No se autoriza DDL ni se afirma implementación PostgreSQL.

## 8. Cierre de sucursal en diferencias y eventos — 18/12/2026

Se eliminó la ambigüedad de sucursal de la cadena de diferencias con claves y FK compuestas explícitas:

- `purchase_receipts` declara UNIQUE `(business_id,branch_id,id)`.
- `purchase_receipt_discrepancies` declara UNIQUE `(business_id,branch_id,id)`.
- La diferencia referencia la recepción por `(business_id,branch_id,receipt_id)` → `purchase_receipts(business_id,branch_id,id)`; no puede declarar una sucursal distinta de la recepción.
- La diferencia referencia el detalle por `(business_id,receipt_id,receipt_item_id)` → `purchase_receipt_items(business_id,receipt_id,id)`.
- Los eventos referencian la diferencia por `(business_id,branch_id,discrepancy_id)` → `purchase_receipt_discrepancies(business_id,branch_id,id)`; no pueden registrarse desde otra sucursal.
- Se retira `purchase_item_id` redundante de la diferencia; el renglón/producto se deriva del detalle de recepción.

La recepción en una sucursal alternativa a la sucursal de compra sigue permitida si se autoriza por servicio. La integridad exige igualdad entre recepción, diferencia y evento, no entre compra y recepción.

Pruebas documentales obligatorias antes de DDL:
1. Aceptar recepción en sucursal alternativa autorizada respecto de la compra.
2. Rechazar diferencia que use una sucursal distinta de la recepción.
3. Rechazar detalle de recepción perteneciente a otra recepción.
4. Rechazar evento de diferencia con sucursal distinta de la diferencia.
5. Rechazar cruce de comercio en cualquiera de las tres relaciones.
6. Verificar que los índices hijos cubran exactamente las tuplas y orden declarados.

El cierre es de diseño documental. No hay constraints desplegadas ni se habilita M06; siguen pendientes la cadena de inventario/costos, el manifiesto total de índices y pruebas PostgreSQL.



## 10. Cierre de la cadena física recepción/devolución → inventario → costos — 18/12/2026

Se documentó la decisión de diseño en [CIERRE_CADENA_RECEPCIONES_DEVOLUCIONES_INVENTARIO_COSTOS_2026-12-18.md](CIERRE_CADENA_RECEPCIONES_DEVOLUCIONES_INVENTARIO_COSTOS_2026-12-18.md). La inspección confirmó que los campos fuente tipados ya existen en ambos ledgers; la brecha era demostrar la igualdad de sucursal derivada de cabecera, producto, unidad base y cantidad, además de la existencia coordinada de movimiento y evento.

La solución acordada documentalmente conserva FK tipadas unidireccionales, agrega claves candidatas UNIQUE (business_id,id) a los detalles de recepción y devolución, mantiene FK del evento de costo al movimiento por tenant/sucursal/producto y define constraint trigger diferible para contexto y cantidades. No se crean enlaces inversos ni referencias polimórficas. Se listaron los índices hijos requeridos y las pruebas bloqueantes.

Este cierre es de diseño, no de ejecución. Las pruebas PostgreSQL, RLS, triggers e índices físicos siguen pendientes; M06 continúa bloqueado.



## 11. Precisión de tuplas e índices de cadena física — 18/12/2026

El manifiesto exacto se encuentra en [MANIFIESTO_FK_INDICES_CADENA_RECEPCIONES_DEVOLUCIONES_INVENTARIO_COSTOS_2026-12-18.md](MANIFIESTO_FK_INDICES_CADENA_RECEPCIONES_DEVOLUCIONES_INVENTARIO_COSTOS_2026-12-18.md). Quedaron enumeradas las cuatro FK tipadas hacia detalles fuente y la FK de evento de costo a movimiento, con las cinco tuplas hijas: cuatro índices UNIQUE parciales por fuente y un índice no único para la FK del evento al movimiento.

Se aclara que product_cost_events no tiene base_unit_id: la unidad se deriva de products.base_unit_id y se valida contra el detalle y el movimiento. No se agrega columna inexistente ni se atribuye a una FK una garantía de unidad/cantidad que no proporciona. La igualdad de sucursal, producto, unidad, signo y cantidad y la existencia coordinada permanecen a cargo del trigger diferible.
