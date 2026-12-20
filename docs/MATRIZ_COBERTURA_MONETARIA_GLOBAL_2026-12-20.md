# Matriz de cobertura monetaria global — 20/12/2026

**Estado:** consolidación documental de auditorías y diccionarios; no es DDL, migración, implementación ni certificación PostgreSQL.  
**Alcance:** cobertura física documentada de importes, monedas, snapshots, relaciones, controles de concurrencia, RLS y pruebas en los dominios comerciales y de plataforma.

## 1. Dictamen ejecutivo

El inventario monetario global **no está cerrado**. La documentación permite distinguir dominios con campos monetarios identificados de dominios descritos solo conceptualmente, pero no demuestra un esquema PostgreSQL ejecutable. La presencia de columnas en diccionarios no equivale a constraints materializadas ni a pruebas superadas.

La cobertura queda clasificada así:

- **Catálogo de monedas:** ficha preliminar; no candidato a DDL hasta cerrar fuente/versionado, PK, FK, inventario completo de referencias y semántica de escala.
- **Precios y catálogo:** cobertura física documental amplia para precios y snapshots; falta cierre de moneda/precisión de costos históricos y varias invariantes monetarias.
- **Ventas, cobros, cuentas por cobrar y crédito de clientes:** referencias monetarias identificadas en la auditoría global; requiere terminar el cotejo de claves, constraints agregadas, reversos y pruebas.
- **Compras, proveedores, obligaciones, pagos y créditos:** columnas monetarias identificadas; contrato documental sustancial, pero restricciones agregadas, reversos y decisiones de capitalización/valuación siguen pendientes.
- **Caja, fondos, arqueos, transferencias y liquidaciones:** columnas monetarias identificadas y separación de ledgers documentada; permanecen controles transaccionales, conciliación de estados y pruebas.
- **Gastos, pagos y asignaciones:** físicamente incompleto; no hay diccionario columna por columna integral.
- **Costos y capas de stock negativo:** magnitudes monetarias descritas, pero falta moneda histórica inequívoca y están abiertas fórmulas de varios eventos.
- **Suscripciones y facturación SaaS:** reglas conceptuales y separación de planos definidas; columnas SQL monetarias no verificadas.
- **RLS y permisos:** matrices conceptuales disponibles, sin políticas PostgreSQL desplegadas ni cobertura granular completa.

## 2. Criterio de clasificación

| Clase | Significado |
|---|---|
| A — Inventario físico documental amplio | El diccionario identifica campos monetarios/moneda y responsabilidades principales; faltan validaciones, constraints o pruebas para autorizar DDL. |
| B — Contrato documental parcial | Hay campos y reglas identificados, pero permanecen brechas importantes de columnas, claves, fórmulas o reversos. |
| C — Físicamente incompleto | No existe contrato columna por columna suficiente para cabecera, importes, moneda, estados y relaciones. |
| D — Conceptual, no físico | Se describe el requisito monetario, pero no se han demostrado nombres/tipos SQL. |
| E — Preliminar transversal | Catálogo, seguridad o política común que necesita formalización y cotejo antes de DDL. |

Ninguna clase equivale por sí sola a “lista para producción”. La clase A permite preparar un preflight técnico, no ejecutar DDL sin el cierre de restricciones y pruebas.

## 3. Matriz de dominios

| Dominio | Evidencia monetaria | Moneda gobernante / snapshot | Relaciones y controles pendientes | Clase |
|---|---|---|---|---|
| Catálogo global `currency_definitions` | `code` y metadatos de escala; tipos candidatos | Catálogo global ISO 4217; fuente/versionado no elegido | PK definitiva, UNIQUE real, FK desde configuración y referencias, baja lógica, RLS/grants de plataforma | E |
| Configuración de comercio | `functional_currency_code` | Una moneda funcional por comercio en v1; ARS inicial para comercios argentinos | FK a catálogo no formalizada; tipo físico de valor y defaults/catálogo de claves pendientes | B |
| Precios/listas/historiales | `currency_code`, precios y snapshots en diccionario de catálogo | Moneda funcional al publicar; historial inmutable | FK completas, validación transaccional al publicar, precisión y redondeo en límites definidos | A |
| Ventas/renglones | `currency_code`, escala e importes de cabecera; precios/costos snapshot en renglón | Cabecera de venta gobierna renglones | FK/UNIQUE, herencia, impuestos/descuentos, reversos y acumulados deben cotejarse con constraints | B |
| Cobros/aplicaciones/cuentas por cobrar | Importes y `currency_code` identificados en pagos, componentes, obligaciones y aplicaciones | Moneda del documento/obligación; componentes heredan moneda del padre cuando corresponde | Sumas, no sobreaplicación, reversos parciales concurrentes, vínculo tipado y conciliación con caja/fondos | B |
| Crédito cliente/devoluciones/reintegros | `amount_delta`, importes reconocidos y monedas identificadas | Crédito futuro separado de efectivo y puntos; snapshots de venta | Fuentes tipadas, igualdad de moneda, acumulados de reversión, separación de crédito y movimiento de caja | B |
| Compras/recepciones/proveedores | `purchases`, `payables`, `supplier_payments`, componentes, aplicaciones y ledger de crédito tienen campos monetarios explícitos | Moneda snapshot de compra/obligación/pago; una moneda funcional tenant | FK compuestas, proveedor y moneda comunes, sumas de componentes, aplicaciones y reversos concurrentes; capitalización y devolución valorizada pendientes | A |
| Caja/fondos/arqueos/transferencias/liquidaciones | Importes y monedas identificados en sesiones, ledgers, arqueos, transferencias y settlements | Moneda funcional; snapshots de sesión/cuenta/liquidación | Fuentes tipadas, exclusión de doble ledger, conciliación neta, parciales, estados, locks y triggers diferibles | A |
| Gastos/pagos/asignaciones | Solo componentes de pago tienen campos parciales explícitos; reglas de pagos parciales y asignación descritas | Moneda de cabecera del gasto no demostrada | Faltan columnas físicas de cabeceras, importes/impuestos, estados, FK, reversos y política de asignación/capitalización; component_sequence quedó como ordinal canónico | C |
| Costos/eventos/capas negativas | `unit_cost`, `value_delta`, costo provisional y valor original descritos | Moneda histórica no inequívoca | Agregar snapshot/referencia de moneda, definir precisión, signos, fórmulas, devoluciones, ajustes, transferencias y transición de método | B |
| Facturación SaaS | Precio, base, impuestos, total, pagos y aplicaciones descritos conceptualmente | Moneda contractual propia de plataforma, no inferida del tenant | Faltan columnas/tipos SQL, moneda, precisión, fiscalidad, proveedor, FK, idempotencia y RLS/grants de control | D |
| Asignaciones de costo de adquisición | `source_amount` y `allocated_amount` NUMERIC(24,6), `currency_code` CHAR(3) en contrato identificado | Moneda de fuente; snapshot repetido no se suma | FK fuente/gasto/recepción, topes acumulados, reversos y política de capitalización | B |

## 4. Reglas comunes ya confirmadas

1. En v1 cada comercio tiene una moneda funcional; no se permiten operaciones multimoneda tenant, conversiones ni diferencias de cambio.
2. Los documentos y componentes conservan importes y moneda snapshot; un cambio posterior de moneda funcional no reexpresa historia.
3. El redondeo comercial ARS a múltiplos de $0,50, con empates hacia arriba, se aplica a precios unitarios, renglones y totales en los límites documentados. No define redondeo interno de costos.
4. No existe una precisión `NUMERIC(p,s)` universal aprobada. La escala de moneda no determina por sí sola precisión intermedia ni escala de costos.
5. Los componentes de pago no crean una moneda distinta: deben conciliar con la cabecera que los gobierna.
6. Ledgers de caja y fondos son separados y deben referenciar una única fuente tipada; un componente no puede producir doble efecto.
7. El plano SaaS de plataforma es independiente de los ledgers del comercio. La moneda del tenant no determina la moneda contractual SaaS.
8. Los saldos de ledgers y obligaciones deben derivarse de hechos/aplicaciones compensatorias, no editarse como importes libres.

## 5. Matriz transversal de cierre técnico

| Eje | Estado documental | Condición para cierre |
|---|---|---|
| Columnas/tipos | Parcial por dominio; gastos y SaaS incompletos | Diccionario por entidad con nombre, tipo, precisión, nulabilidad, default y semántica |
| Moneda y snapshot | Política tenant general definida; costos y SaaS con brechas | Snapshot histórico inequívoco y herencia explícita en cada cadena |
| PK/UNIQUE/FK | Matriz relacional amplia, varias claves aún candidatas | Cotejo de cada relación con columnas reales, claves padre e índices hijos |
| CHECK/XOR | Reglas descritas en diccionarios | Constraints declarativas para invariantes de fila y triggers/servicios transaccionales para agregados |
| Sumas/acumulados | Reglas de componentes, aplicaciones y reversos documentadas | Bloqueos/serialización para impedir sobreaplicación, doble publicación y reversión excesiva |
| Reversos | Varios contratos tipados definidos | Completar fórmulas monetarias, límites acumulados y consistencia caja/fondos |
| Precisión/redondeo | Regla comercial ARS confirmada; costo no cerrado | Especificación por dominio, moneda y etapa de cálculo; pruebas de residuos y conciliación |
| RLS/grants | Matriz conceptual de ámbitos y permisos | Políticas por tabla/rol/operación, USING/WITH CHECK, privilegios y pruebas reales |
| Concurrencia/locks | Contratos parciales y jerarquía aún no certificada globalmente | Orden global sin inversión, dos sesiones reales, rollback, idempotencia y deadlock tests |
| Pruebas | Casos propuestos en auditorías | Fixtures reales y ejecución en PostgreSQL con resultados reproducibles |
| Evidencia ejecutable | Rama auditada contiene documentación y pruebas sintéticas; no se acreditan migraciones comerciales ejecutables | Identificar fuente autoritativa de migraciones/servicios y entorno PostgreSQL de prueba |

## 6. Clasificación de preparación para DDL

- **No habilitar DDL monetario productivo en esta etapa.**
- Precios/listas, compras/proveedores y caja/fondos pueden pasar a una etapa de *preflight de DDL* únicamente después de congelar los diccionarios y completar constraints, RLS, redondeo y pruebas. No están aprobados para despliegue.
- Ventas/cobros/crédito y costos requieren cierre adicional de reversos, sumas, moneda snapshot y concurrencia.
- Gastos no debe recibir DDL monetario hasta disponer del diccionario integral.
- SaaS no debe recibir DDL monetario hasta resolver moneda de plataforma, fiscalidad y columnas físicas.
- El catálogo global de monedas no debe materializarse hasta definir fuente oficial/versionado y FK exactas.
- M06 permanece bloqueado.

## 7. Secuencia de cierre recomendada

1. Completar diccionarios físicos de gastos y SaaS, sin inventar columnas.
2. Cerrar moneda histórica y política monetaria de costos, devoluciones, ajustes, transferencias y transición de costeo.
3. Consolidar el manifiesto exacto de todas las columnas monetarias y referencias de moneda, con tipo/escala y entidad gobernante.
4. Cotejar cada columna con PK/UNIQUE/FK/índices, constraints CHECK/XOR y reglas transaccionales.
5. Descomponer RLS por entidad, rol y operación; definir grants de plataforma separados.
6. Cerrar jerarquía de locks y controles de agregados/reversos.
7. Preparar fixtures representativos y ejecutar pruebas PostgreSQL reales, incluyendo concurrencia, aislamiento, rollback, idempotencia y conciliación.
8. Solo tras aprobación formal, generar migraciones en rama separada y revisar plan de despliegue/rollback.

## 8. Alcance y limitaciones de esta consolidación

- Se cotejaron las auditorías monetarias, diccionarios de monedas y catálogo/costos, matrices de entidades, relaciones y RLS, y revisiones de compras/proveedores, caja/fondos, gastos y SaaS.
- Esta matriz no sustituye los diccionarios por dominio ni el manifiesto de las 202 entidades.
- No prueba que los nombres/tipos documentados existan en PostgreSQL.
- No se ejecutó SQL, migración, harness ni prueba concurrente.
- No se modificó una base de datos ni se habilitó M06.

**Conclusión:** existe una base documental útil para continuar el cierre, pero la cobertura monetaria sigue siendo parcial y no hay dominios monetarios certificados para despliegue. La siguiente etapa es completar los contratos físicos faltantes y preparar un preflight trazable, no escribir DDL productivo.


## 9. Actualización del dominio de gastos — 20/12/2026

Se creó `DICCIONARIO_FISICO_GASTOS.md` como ficha de alcance controlado. Consolida únicamente campos demostrados de `expense_payment_components`, fija `component_sequence` como nombre canónico y registra las invariantes agregadas de pago/ledgers. No completa por inferencia las columnas de `expenses`, `expense_payments` ni `expense_allocations`. La clasificación del dominio mejora de ausencia de ficha a contrato parcial, pero sigue sin estar listo para DDL.


## 10. Ficha física controlada de facturación SaaS — 20/12/2026

Se creó `DICCIONARIO_FISICO_SUSCRIPCIONES_FACTURACION_SAAS.md` como inventario físico de alcance controlado. La clasificación SaaS permanece en clase D: el documento separa entidades y reglas funcionales de columnas SQL efectivamente demostradas, y confirma que no hay campos monetarios físicos con nombre/tipo verificados para planes/versiones, períodos, facturas, pagos, aplicaciones ni ajustes.

La ficha no resuelve moneda contractual de plataforma, precisión/redondeo, fiscalidad, proveedor de pagos, FK/constraints agregadas ni RLS/grants. No debe interpretarse como cierre del diccionario monetario ni como habilitación de DDL. M06 permanece bloqueado.
