# Diseño del constraint trigger diferible — recepciones, devoluciones, inventario y costos

**Fecha:** 18/12/2026  
**Estado:** diseño documental pre-DDL; no contiene SQL ejecutable ni acredita triggers, locks o backend implementados.  
**Alcance:** consistencia entre `purchase_receipts`, `purchase_receipt_items`, `purchase_returns`, `purchase_return_items`, `inventory_movements`, `product_cost_events`, `products` y las proyecciones de inventario/costo relacionadas.  
**Dependencias:** manifiesto FK/índices de la cadena, cierre documental de la cadena, diccionarios físicos de compras, inventario y catálogo/costos, contratos de integridad agregada.

## 1. Dictamen

Se adopta una defensa en dos capas, con responsabilidades separadas:

1. **Serialización antes de escribir:** el servicio transaccional de dominio adquiere los locks de fuente y de las proyecciones en un orden determinístico antes de insertar o confirmar cualquier efecto. El acceso de runtime no debe poder insertar directamente en los ledgers evitando ese protocolo.
2. **Constraint trigger diferible al COMMIT:** vuelve a consultar las filas persistidas en la transacción y valida el estado final completo. No depende del orden de INSERT y no usa los valores OLD/NEW como si fueran el estado final.

El constraint trigger **no se considera mecanismo suficiente de exclusión mutua**. Una validación diferida que solo lee puede observar un estado consistente en su snapshot y aun así participar en una carrera entre transacciones. Los índices UNIQUE impiden duplicados de una misma fuente, pero no demuestran por sí solos que cada fuente positiva tenga ambos ledgers ni que el saldo agregado no se sobreconsuma.

No se generará DDL hasta cerrar este diseño, la matriz de pruebas y las dependencias del modelo.

## 2. Semántica PostgreSQL que condiciona el diseño

- Un constraint trigger PostgreSQL es un trigger `AFTER ROW` sobre tabla, declarado `DEFERRABLE`; con `INITIALLY DEFERRED` su ejecución se difiere normalmente hasta el final de la transacción, salvo que la transacción cambie expresamente el modo de constraints.
- Se dispara por cada fila y por cada evento configurado. Una transacción que inserta un detalle, un movimiento y un evento puede encolar varias ejecuciones para la misma fuente. La función debe ser idempotente: todas las ejecuciones vuelven a resolver la misma clave de fuente y validar el mismo estado final.
- El trigger diferido no es un trigger de sentencia. La cobertura de cambios masivos se obtiene por los eventos de fila y por la resolución de las claves afectadas; no se presupone una ejecución única por tabla.
- La condición `WHEN`, si se usa, se evalúa al producirse el evento, no al momento diferido. Por eso no debe codificar una condición que dependa del estado final de la transacción. La función diferida debe resolver el estado actual desde las tablas.
- El registro `OLD`/ `NEW` identifica qué clave quedó afectada, pero puede haber sido actualizado o eliminado posteriormente dentro de la misma transacción. La función debe volver a consultar por ID y manejar explícitamente que la fila ya no exista.
- Un trigger diferido no convierte por sí mismo una lectura en bloqueo serializable ni elimina anomalías bajo `READ COMMITTED` o `REPEATABLE READ`. La concurrencia se resuelve con locks de dominio adquiridos antes de escribir y, donde corresponda, con constraints únicas y aislamiento/reintentos.

## 3. Tablas y eventos que deben cubrirse

La cobertura lógica debe incluir todas las tablas cuya modificación pueda cambiar una de las invariantes. La implementación podrá usar funciones compartidas, pero no podrá omitir una tabla por conveniencia.

| Tabla | Eventos que requieren validación | Claves que debe resolver |
|---|---|---|
| `purchase_receipt_items` | INSERT, UPDATE, DELETE | `business_id + receipt_item_id`; OLD y NEW si cambia la pertenencia |
| `purchase_return_items` | INSERT, UPDATE, DELETE | `business_id + return_item_id`; OLD y NEW si cambia la pertenencia |
| `purchase_receipts` | INSERT, UPDATE, DELETE | todos los detalles de la recepción; especialmente cambio de estado, sucursal, comercio o eliminación |
| `purchase_returns` | INSERT, UPDATE, DELETE | todos los detalles de la devolución; especialmente estado de despacho, sucursal, comercio o eliminación |
| `inventory_movements` | INSERT, UPDATE, DELETE | fuente tipada de recepción/devolución, OLD y NEW |
| `product_cost_events` | INSERT, UPDATE, DELETE | fuente tipada de recepción/devolución, movimiento correlacionado, OLD y NEW |
| `products` | UPDATE; DELETE si el esquema lo permite | comercio/producto y detalles históricos vinculados; al menos cambios de `base_unit_id` y `tracks_stock` |

### 3.1 Reglas de cobertura por evento

- **INSERT de detalle:** validar que la cabecera existe y que el detalle pertenece a ella; si el documento termina confirmado, exigir la cadena física/costo correspondiente según elegibilidad.
- **UPDATE de detalle:** validar tanto la fuente OLD como la NEW. No permitir trasladar un detalle confirmado a otra cabecera, comercio, producto o unidad. En borrador solo se permiten cambios antes de confirmar y sin ledgers asociados.
- **DELETE de detalle:** solo es admisible antes de confirmar y sin movimiento/evento asociado. Si ya existe cualquier ledger, el borrado debe fallar; no se intenta reparar borrando el ledger.
- **INSERT de cabecera:** no produce efectos físicos por sí mismo; el trigger no debe exigir detalles si el documento permanece borrador.
- **UPDATE de cabecera:** resolver todos sus detalles actuales. Un cambio de borrador a confirmado activa las invariantes completas. Un cambio de sucursal o comercio después de confirmar se rechaza; no se “mueven” ledgers históricos cambiando la cabecera.
- **DELETE de cabecera:** solo borrador, sin detalles con efectos ni referencias históricas. Las FK RESTRICT son una segunda defensa.
- **INSERT de movimiento/evento:** validar que la fuente tipada existe y que el documento/detalle está en estado que permite ese efecto. Al COMMIT debe existir su contraparte correlacionada cuando la fuente requiera ambos ledgers.
- **UPDATE/DELETE de movimiento o evento:** los ledgers confirmados son append-only. El runtime no recibe permisos para modificarlos o borrarlos. Un guard trigger inmediato debe rechazar la mutación; la corrección es una compensación tipada. El constraint trigger también debe validar OLD y NEW si una operación privilegiada excepcional llegara a cambiar una fila.
- **UPDATE de producto:** no permitir cambiar `base_unit_id` si el producto ya tiene movimientos, eventos de costo, recepciones o devoluciones históricas. No permitir alternar `tracks_stock` de forma que cambie retroactivamente la interpretación de una fuente confirmada. El cambio, si se necesita, será una migración/operación de conversión explícita, fuera de este flujo.
- **DELETE de producto:** impedirlo cuando existan referencias históricas; baja lógica no elimina la historia.

### 3.2 Claves afectadas OLD/NEW

La función debe construir el conjunto de fuentes a revisar a partir de:
- la FK tipada de OLD, si la fila anterior existe y la tabla la posee;
- la FK tipada de NEW, si la fila nueva existe y la tabla la posee;
- todos los detalles actuales de una cabecera afectada;
- los detalles históricos vinculados a un producto afectado cuando el evento de producto sea relevante.

Las claves se deduplican dentro de la ejecución y se procesan en orden estable. La deduplicación es una optimización; la corrección no depende de que el trigger se ejecute una sola vez.

## 4. Invariantes a comprobar al COMMIT

### 4.1 Recepción positiva inventariable confirmada

Para un detalle de recepción confirmado, con `quantity_accepted_base > 0` y producto que controla stock:

1. La recepción existe, está confirmada y el detalle pertenece a ella.
2. El detalle conserva el mismo comercio, producto y unidad base que su cadena de compra/producto.
3. La sucursal esperada es `purchase_receipts.branch_id`. Se permite que sea distinta de la sucursal de compra cuando la recepción alternativa fue autorizada; el movimiento no puede usar otra sucursal.
4. Existe exactamente un movimiento `purchase_receipt` para `purchase_receipt_item_id`.
5. Existe exactamente un evento `purchase_receipt` para la misma fuente.
6. El evento referencia exactamente el movimiento anterior, no otro movimiento del mismo producto/sucursal.
7. `inventory_movements.quantity_delta_base = quantity_accepted_base > 0`.
8. `product_cost_events.quantity_delta = inventory_movements.quantity_delta_base` y es positivo.
9. Comercio, sucursal y producto coinciden entre cabecera/detalle, movimiento y evento. La unidad se valida mediante `purchase_receipt_items.base_unit_id = products.base_unit_id = inventory_movements.base_unit_id`; el evento de costo no tiene columna `base_unit_id`.
10. El snapshot de costo del evento corresponde al costo base capturado en la recepción y no a una lectura del costo promedio/proyectado posterior.

Para cantidad aceptada cero, no debe existir movimiento ni evento físico de esta fuente. Los productos sin control de stock no generan un movimiento ficticio. El costo no inventariable se conserva como snapshot de adquisición y su eventual reconocimiento como gasto/asignación se procesa fuera de los ledgers de valuación de inventario.

### 4.2 Devolución positiva efectivamente despachada

Para un detalle de devolución con cantidad despachada positiva:

1. La devolución está efectivamente despachada/confirmada; un borrador, cancelación sin despacho o mera solicitud no genera salida física.
2. El detalle pertenece a la devolución y a la cadena de recepción fuente; comercio, proveedor, producto y unidad coinciden con esa cadena.
3. La sucursal esperada es `purchase_returns.branch_id`.
4. Existe exactamente un movimiento `supplier_return_dispatch` para `purchase_return_item_id`.
5. Existe exactamente un evento `supplier_return` para la misma fuente y vinculado al mismo movimiento.
6. `inventory_movements.quantity_delta_base = -quantity_returned_base`.
7. `product_cost_events.quantity_delta = inventory_movements.quantity_delta_base < 0`.
8. La unidad del movimiento coincide con `products.base_unit_id` y con la unidad base del detalle fuente. El evento no duplica una columna de unidad.
9. El costo snapshot respeta la política de devolución y el costo histórico de origen; no se sustituye por el costo actual.

La nota de crédito, el crédito a favor y el reintegro financiero no son parte de esta cadena física y no se derivan del trigger.

### 4.3 Correspondencia bilateral

Para estas dos clases de fuente no basta validar desde el detalle hacia los ledgers. También se valida desde cada movimiento/evento hacia su fuente:

- movimiento sin detalle fuente válido: rechazo;
- movimiento sin evento de costo correlacionado cuando la fuente exige ambos: rechazo;
- evento de costo sin movimiento físico correlacionado: rechazo;
- evento que apunta a otro movimiento, aunque coincidan producto y sucursal: rechazo;
- detalle positivo confirmado sin ambos efectos: rechazo;
- detalle cero/no inventariable/no despachado con efecto físico: rechazo;
- más de un movimiento o evento por detalle: rechazo por UNIQUE parcial y verificación de dominio.

Las cinco FK y los índices del manifiesto siguen siendo obligatorios. El trigger no reemplaza esas relaciones declarativas.

## 5. Política de mutabilidad y cambios posteriores

Se establece la siguiente política de base:

- Cabeceras y detalles de recepción/devolución son editables solo en borrador.
- Confirmación y despacho son transiciones de una sola vía para el documento original. No se vuelve a borrador ni se cambia la sucursal, producto, unidad o cantidades que explican un ledger confirmado.
- Detalles confirmados, movimientos y eventos de costo son inmutables. Correcciones mediante documento correctivo y compensaciones append-only.
- Productos y unidades referenciados históricamente no se eliminan. La unidad base y la condición de control de stock quedan congeladas una vez que existan efectos históricos.
- Cambios de catálogo que no alteren las invariantes (por ejemplo, descripción visible) no necesitan recorrer toda la cadena; cambios estructurales que sí las alteren se bloquean o pasan por un proceso explícito de migración.
- Las FK usan RESTRICT; no hay cascadas sobre documentos confirmados ni ledgers.
- El runtime no obtiene permisos directos de INSERT/UPDATE/DELETE en ledgers. Los efectos se realizan mediante servicios/procedimientos de dominio autorizados, con el protocolo de locks y la idempotencia correspondiente. RLS sigue siendo una capa adicional, no sustituto de integridad.

El trigger diferido debe seguir instalado como defensa ante errores de los servicios, cargas administrativas y regresiones de código, pero no debe habilitar un camino de escritura que eluda el protocolo de locks.

## 6. Protocolo de locks y prevención de carreras

### 6.1 Orden obligatorio

Para recepción/devolución, el servicio debe adquirir todos los locks requeridos antes de insertar o confirmar cualquier ledger. El orden lógico para este subdominio es:

1. cabecera de compra/devolución correspondiente, cuando aplique;
2. cabecera de recepción/devolución;
3. detalles fuente afectados, ordenados por `(business_id, id)`;
4. filas de producto necesarias para validar unidad y condición de stock, ordenadas por `(business_id, product_id)`;
5. saldos `inventory_balances`, ordenados por `(business_id, branch_id, product_id)`;
6. proyección/estado de costo del mismo conjunto de comercio/sucursal/producto, en el mismo orden;
7. registros de idempotencia y correlación que no se hayan reclamado antes, siguiendo el orden global del contrato de dominio.

Los locks de compra y proveedor se incorporan cuando el flujo los requiera según el orden global de `CONTRATOS_INTEGRIDAD_AGREGADA_COMPRAS_PAGOS_COSTOS.md`. No se debe invertir el orden entre recepción y devolución.

### 6.2 Modalidad de bloqueo

- Las filas existentes de cabecera y detalle se bloquean con modo de fila suficiente para impedir que otra transacción cambie estado/cantidades mientras se valida y crea el efecto; el servicio debe usar `SELECT ... FOR UPDATE` sobre las filas en orden estable.
- El saldo de inventario se bloquea por la clave primaria comercio/sucursal/producto. Si todavía no existe, su creación se resuelve con inserción idempotente y conflicto controlado; luego se bloquea/relee la fila resultante. No se confía en un lock de una fila inexistente.
- La proyección de costo se bloquea de igual forma si existe; si no existe, se crea de forma idempotente y se vuelve a leer bajo el lock.
- Para una operación con varios detalles, el servicio calcula el conjunto completo de claves y bloquea cada grupo ordenado antes de aplicar efectos. No bloquea un detalle, crea parte de los ledgers y luego descubre que necesita una clave anterior en el orden.
- Los servicios vuelven a calcular bajo lock: cantidad elegible, cantidad previamente recibida/devuelta/compensada, stock disponible según política, unidad, sucursal, costo snapshot y versión de política.
- Ante deadlock o serialization failure se revierte toda la transacción y se reintenta con la misma clave de idempotencia; no se reintenta solo la mitad del flujo.

### 6.3 Barrera frente a escritores que no respetan el servicio

La defensa principal es retirar DML directo a runtime sobre las tablas ledger y exponer solo procedimientos/servicios transaccionales controlados. Además:
- guard triggers inmediatos rechazan UPDATE/DELETE de hechos append-only;
- las FK/UNIQUE/CHECK impiden referencias inválidas y doble fuente;
- el constraint trigger diferido detecta estados incompletos o divergentes al COMMIT.

No se afirma que un trigger diferido que toma locks al final elimine por sí solo las carreras. Si se decide permitir DML directo, será obligatorio añadir un lock gate inmediato que bloquee la fila fuente antes de insertar cada ledger y demostrar con pruebas bajo el aislamiento elegido que no existe ventana de carrera. La alternativa preferida es no conceder ese DML.

### 6.4 Aislamiento y visibilidad

- La ruta inicial recomendada es transacción `READ COMMITTED` con locks explícitos adquiridos antes de leer acumulados y antes de escribir. Cada relectura posterior a una espera de lock debe ejecutarse como una nueva sentencia para obtener un snapshot actualizado.
- Si se utiliza `REPEATABLE READ` o `SERIALIZABLE`, se debe documentar y probar el tratamiento de snapshot obsoleto y reintentar íntegramente ante SQLSTATE de serialización. No se debe asumir que `FOR UPDATE` vuelve visible en una transacción un snapshot anterior.
- El trigger diferido vuelve a consultar el estado final dentro de la transacción. La garantía de que ninguna transacción concurrente pueda producir un estado incompatible descansa en que todos los escritores del dominio serialicen sobre las mismas filas de fuente/saldo antes de mutar.
- Los índices UNIQUE parciales son la última barrera frente a doble movimiento/evento por fuente; el conflicto aborta la transacción completa.

## 7. Reversiones y compensaciones

- Nunca se actualiza ni elimina el movimiento/evento original.
- La corrección se registra mediante documento correctivo tipado y nuevos efectos compensatorios, con referencia al movimiento/evento original y a su fuente correctiva.
- La compensación parcial bloquea el original y la clave de acumulado de compensaciones, relee la suma neta ya compensada y verifica que el nuevo importe/cantidad no exceda el remanente.
- Dos compensaciones concurrentes sobre el mismo original deben serializarse mediante el lock del original/clave estable de reversión; el índice único simple sobre `reversal_of_*` no se usa si la política admite varias compensaciones parciales.
- El trigger valida que la compensación conserve comercio, sucursal, producto, unidad, signo y correlación, y que el acumulado no supere el efecto original. La referencia a la fuente correctiva no reutiliza la FK única del detalle original.
- Una reversión física no crea por sí sola nota de crédito, asiento de crédito de proveedor ni reintegro.

## 8. Contrato de error y atomicidad

Si falla cualquier validación diferida, la transacción completa debe abortar. No puede quedar confirmado:
- documento o transición de estado sin su cadena requerida;
- movimiento sin evento de costo correlacionado;
- evento de costo sin movimiento;
- proyección de inventario/costo sin sus ledgers fuente;
- consumo de idempotencia sin efecto de dominio;
- efecto parcial de una recepción/devolución con múltiples detalles.

El cliente recibe un error de dominio estable, sin filtrar SQL, nombres internos de tablas ni datos de otro comercio. El servicio registra diagnóstico técnico y correlation_id en auditoría. Un reintento con la misma clave y mismo hash devuelve el resultado persistido si la operación ya confirmó; misma clave con hash distinto es conflicto.

## 9. Matriz de pruebas transaccionales bloqueantes

| ID | Preparación / transacción | Resultado esperado |
|---|---|---|
| T01 | Insertar detalle/ledger en cualquier orden dentro de una transacción y completar ambos ledgers antes del COMMIT | Acepta; demuestra que la validación es diferible y no depende del orden |
| T02 | Confirmar recepción positiva inventariable sin movimiento | COMMIT rechazado |
| T03 | Confirmar recepción positiva inventariable sin evento de costo | COMMIT rechazado |
| T04 | Insertar movimiento de recepción sin evento correlacionado | COMMIT rechazado |
| T05 | Insertar evento de recepción sin movimiento correlacionado | COMMIT rechazado |
| T06 | Movimiento/evento con fuente distinta, otro movimiento, sucursal, producto o unidad divergente | COMMIT rechazado |
| T07 | Cantidad o signo no coincide exactamente en recepción o devolución | COMMIT rechazado |
| T08 | Detalle cero, producto tracks_stock=false o recepción no confirmada con ledger físico | COMMIT rechazado si hay ledger; la recepción no inventariable sin ledger es válida |
| T09 | Devolución draft/cancelled con salida física, o devolución de producto tracks_stock=false | COMMIT rechazado |
| T10 | Actualizar/eliminar detalle o cabecera confirmados | Rechazo inmediato; ningún ledger se altera |
| T11 | Intentar UPDATE/DELETE de movimiento/evento confirmado desde runtime | Rechazo inmediato |
| T12 | Cambiar unidad base o tracks_stock de producto con historia | Rechazo o proceso explícito de migración; nunca reinterpretación silenciosa |
| T13 | Tenant cruzado, FK ausente, DELETE de padre referenciado | Rechazo por FK/RESTRICT |
| T14 | Dos transacciones intentan confirmar dos veces el mismo detalle | Una confirma; la otra espera y luego devuelve idempotencia/conflicto o falla por UNIQUE sin duplicar efecto |
| T15 | Dos devoluciones concurrentes intentan consumir la misma cantidad elegible/stock | Se serializan; el acumulado neto no supera el límite |
| T16 | Dos compensaciones parciales concurrentes sobre el mismo movimiento/evento | Se serializan; acumulado compensado no supera original |
| T17 | Dos recepciones/devoluciones afectan varios productos en orden inverso de entrada | El servicio adquiere locks en orden canónico; no deadlock sistemático; reintento total si ocurre |
| T18 | Fallo al insertar evento, actualizar saldo/proyección o ejecutar validación diferida | Rollback de toda la operación, incluidos documento, ledger, proyecciones e idempotencia |
| T19 | Forzar READ COMMITTED y concurrencia con espera de lock | La relectura posterior al lock ve el estado confirmado y valida acumulados |
| T20 | Ejecutar bajo REPEATABLE READ/SERIALIZABLE | Conflicto de serialización/reintento íntegro donde corresponda; nunca sobreconsumo |
| T21 | INSERT seguido de UPDATE/DELETE del mismo registro dentro de la transacción | La función usa estado final; borrado de una fila temporal no deja falso positivo ni oculta un efecto requerido |
| T22 | Modificar cabecera o producto que afecta varios detalles | Se valida todo el conjunto afectado o se rechaza el cambio estructural |
| T23 | Reintentar misma idempotency key y mismo hash, luego misma clave con hash distinto | Primer reintento devuelve resultado; segundo devuelve conflicto |
| T24 | Ejecutar RLS positiva/negativa con roles runtime reales | RLS bloquea acceso ajeno; la integridad trigger/FK se prueba separadamente |
| T25 | EXPLAIN (ANALYZE, BUFFERS) de búsquedas por fuente y consultas del trigger en volumen representativo | Usa índices previstos; latencia/locks dentro de umbrales aprobados |

### 9.1 Pruebas de carrera con dos sesiones

Las pruebas T14–T20 deben ejecutarse con dos conexiones PostgreSQL reales, barreras coordinadas y registro del orden de locks. Como mínimo:
- ambas sesiones intentan insertar el movimiento para el mismo detalle;
- ambas intentan insertar el evento para el mismo detalle;
- dos detalles distintos del mismo producto/sucursal compiten por el mismo saldo;
- dos devoluciones diferentes compiten por el saldo elegible de una misma recepción;
- una sesión intenta modificar la cabecera mientras otra confirma el detalle;
- una sesión intenta cambiar la unidad base del producto mientras otra confirma una recepción;
- se fuerza un error después del primer ledger y antes del segundo.

No se considera suficiente una prueba unitaria secuencial ni una simulación en memoria.

## 10. Criterios de aceptación y pendientes explícitos

El diseño de trigger se considera cerrado cuando:
- cada tabla y evento de §3 está mapeado a una función/evento concreto;
- la resolución OLD/NEW y la fan-out de cabeceras/productos está especificada;
- la política de mutabilidad y guardas inmediatas está reflejada en permisos y servicios;
- el orden de locks coincide con el contrato global de dominio;
- se elige y prueba el aislamiento transaccional;
- las pruebas de dos sesiones demuestran ausencia de doble efecto y sobreconsumo;
- la función diferida valida todas las invariantes de §4 al COMMIT;
- las pruebas de rollback, idempotencia, RLS y EXPLAIN pasan.

Cierre de dependencias del modelo:
1. Productos no inventariables: resuelto en §12.1. La recepción conserva el snapshot, pero no genera ledgers ni proyecciones de valuación de inventario; no se inventa un evento contable.
2. Estados de devolución: resuelto en §12.2. El catálogo es draft/dispatched/cancelled; dispatched es la transición física final.
3. Claves de lock de proyecciones: resuelto en §12.3. Se usan las PK exactas de inventory_balances y product_branch_cost_state, con bloqueo previo de products.
4. Umbrales de rendimiento y volumen representativo para EXPLAIN: siguen pendientes de aprobación antes de declarar aceptación.

Permanece además, como decisión contable separada, la fórmula monetaria de valuación de devoluciones inventariables (§12.4). Esta fórmula no cambia la comprobación física de fuente, signo, cantidad y correlación, pero debe quedar aprobada antes de cerrar el dominio de costos.

Hasta generar DDL y superar las pruebas PostgreSQL reales, RLS, rollback, concurrencia e inspección de planes, **M06 permanece bloqueado**.

## 11. Estado de implementación

Este documento define el comportamiento requerido, no una implementación. No se creó SQL, migración, función PL/pgSQL, trigger, índice, constraint ni prueba PostgreSQL. Tampoco se modificó backend. El manifiesto FK/índices conserva su alcance documental y sigue siendo requisito previo para generar DDL.

## 12. Cierre de tres dependencias físicas — 18/12/2026

Esta sección concreta las reglas que quedaban abiertas en §§4, 6 y 10, cotejadas con los diccionarios físicos vigentes. Prevalece ante cualquier formulación anterior más genérica.

### 12.1 Productos sin control de stock

El campo products.tracks_stock es la condición de elegibilidad para la cadena física de inventario/costo:
- Si tracks_stock=true, una recepción confirmada con quantity_accepted_base > 0 exige exactamente un inventory_movement purchase_receipt y un product_cost_event purchase_receipt correlacionados. Una devolución física despachada exige exactamente un movimiento supplier_return_dispatch y un evento supplier_return correlacionados.
- Si tracks_stock=false, la recepción puede documentar la cantidad aceptada y conservar su unit_cost_base_snapshot, pero no genera inventory_movements, product_cost_events ni actualizaciones de inventory_balances o product_branch_cost_state. El costo de adquisición permanece como snapshot del documento; cualquier reconocimiento como gasto o asignación capitalizable se tramita por el dominio financiero/de gastos, sin inventar un evento de valuación de inventario.
- En v1 no se admite purchase_return físico para un producto tracks_stock=false: no existe saldo físico controlado que permita verificar existencia, reservas ni despacho. Una devolución comercial/financiera sin salida de inventario debe resolverse mediante el flujo financiero/documental correspondiente, no simulando una salida física.
- Para cantidad aceptada igual a cero no se genera movimiento ni evento de costo, cualquiera sea tracks_stock.
- El cambio tracks_stock de un producto queda bloqueado cuando existan recepciones aceptadas, devoluciones, movimientos o eventos históricos. Una conversión futura requiere operación/migración explícita que reconstruya saldos y valuación; no se permite reinterpretación retroactiva.

El constraint trigger debe validar la ausencia de ambos ledgers y de sus efectos en proyecciones para fuentes no inventariables. La validación de integridad de adquisición/gasto no se delega a este trigger.

### 12.2 Estados definitivos de devolución

El diccionario físico define purchase_returns.status con el catálogo cerrado draft, dispatched y cancelled. No existe un estado persistedente approved ni un estado confirmed para esta entidad:
- draft: editable; no produce movimiento ni evento. Puede cancelarse antes del despacho.
- dispatched: transición física final e irreversible del documento original. dispatched_at y dispatched_by_membership_id deben estar informados; se exige aprobación previa únicamente cuando la política vigente la requiera, y su consumo es atómico con el despacho. Cada detalle elegible de producto con tracks_stock=true genera los dos ledgers correlacionados.
- cancelled: solo se alcanza desde draft; no puede contener movimiento ni evento de salida.
- No se permite dispatched → draft, dispatched → cancelled ni cambiar sucursal, producto, unidad o cantidad después del despacho. Los errores se corrigen con documentos y efectos compensatorios append-only.

Por lo tanto, la condición exacta del trigger es status='dispatched' junto con los datos obligatorios de despacho, no un estado genérico 'confirmed'. Un estado de aprobación no se agrega al catálogo; la aprobación es metadato/expediente previo y condicional.

### 12.3 Claves exactas de bloqueo de proyecciones

Los diccionarios físicos definen dos proyecciones independientes con la misma clave compuesta:
- inventory_balances: PRIMARY KEY (business_id, branch_id, product_id). Se bloquea por esa tupla antes de calcular disponibilidad, cantidad física, reservas y movement_sequence.
- product_branch_cost_state: PRIMARY KEY (business_id, branch_id, product_id). Se bloquea por esa tupla antes de calcular current_unit_cost, inventory_value_positive, provisional_negative_value y valuation_sequence.

El orden obligatorio, alineado con CONTRATOS_INTEGRIDAD_AGREGADA_COMPRAS_PAGOS_COSTOS.md §9, queda así: (1) comercio/política y proveedor cuando aplique; (2) purchases y purchase_items, ordenados por sus claves tenant-safe; (3) cabecera purchase_receipts o purchase_returns y sus detalles, ordenados por (business_id,id); para cada devolución se bloquea también el purchase_receipt_items original que limita la cantidad elegible, en orden (business_id,id), antes de pasar a products; (4) filas products necesarias para congelar/verificar base_unit_id y tracks_stock, ordenadas por (business_id,product_id); (5) inventory_balances por (business_id,branch_id,product_id); (6) product_branch_cost_state por la misma tupla; (7) restantes agregados financieros/idempotencia según el contrato global.

Los dos saldos/proyecciones solo se bloquean para tracks_stock=true. Si la fila no existe, el servicio debe crearla mediante la rutina idempotente de inicialización con los valores iniciales definidos por el diccionario y luego releerla/bloquearla en una sentencia posterior. Nunca se presume que FOR UPDATE bloquea una fila inexistente. En READ COMMITTED, la relectura posterior a una espera de lock usa una sentencia nueva para obtener snapshot actualizado.

Para operaciones multproducto, el conjunto completo se ordena por (business_id,branch_id,product_id) dentro de cada clase de lock antes de adquirir el primer lock de esa clase. La fila products se bloquea antes de las proyecciones con un modo de fila que entre en conflicto con las actualizaciones estructurales (por ejemplo, FOR SHARE); las operaciones que cambian base_unit_id o tracks_stock deben tomar un lock de escritura incompatible. Así se impide que una modificación concurrente cambie la elegibilidad mientras se confirma el documento.

### 12.4 Alcance de la validación de costo en devoluciones

El trigger de esta cadena valida la fuente, movimiento, signo, magnitud, sucursal, producto, unidad implícita y vínculo bilateral. No fija por sí mismo la fórmula de valuación monetaria de la devolución: el diccionario de costos indica que el evento aplica el método vigente y conserva unit_cost_origin_snapshot, pero la política de valuación de devoluciones continúa siendo una decisión independiente pendiente. No debe forzarse unit_cost del evento a ser igual al snapshot de origen si el método aprobado determina otra valuación. Esta dependencia permanece explícitamente fuera del cierre de los tres puntos de esta sección.

### 12.5 Pruebas adicionales bloqueantes

| ID | Caso | Resultado esperado |
|---|---|---|
| T26 | Recepción positiva de producto tracks_stock=false | Acepta detalle y snapshot; no crea movimiento, evento ni proyección de inventario/costo |
| T27 | Intento de insertar movimiento/evento para producto tracks_stock=false | Rechazo al COMMIT |
| T28 | Intento de despachar devolución física de producto tracks_stock=false | Rechazo; no hay salida ni ledger |
| T29 | purchase_returns draft/cancelled con ledgers o dispatched sin actor/fecha requeridos | Rechazo al COMMIT |
| T30 | Transición dispatched → draft/cancelled o edición de cantidades/sucursal después del despacho | Rechazo inmediato |
| T31 | Dos transacciones compiten entre cambiar tracks_stock/base_unit_id y confirmar recepción | Serialización por lock de products; no cambia la elegibilidad durante la confirmación |
| T32 | Dos transacciones actualizan el mismo inventory_balances o product_branch_cost_state | Serialización por PK exacta; secuencias y proyecciones no divergen |

Con este cierre quedan concretados los tres puntos señalados: elegibilidad de productos no inventariables, estados de devolución y claves de bloqueo. La valuación monetaria específica de devoluciones permanece como pendiente independiente ya registrada en el diccionario de costos; no se presenta como resuelta.

## 13. Algoritmo detallado de la función PL/pgSQL — 18/12/2026

El recorrido operativo de OLD/NEW, la resolución tenant-safe de fuentes afectadas, el fan-out por cabecera/producto, la validación de recepción y devolución, la comprobación inversa desde movimientos/eventos y el tratamiento de borrados dentro de la misma transacción se especifican en [ALGORITMO_FUNCION_PLPGSQL_CONSTRAINT_TRIGGER_RECEPCIONES_DEVOLUCIONES_2026-12-18.md](ALGORITMO_FUNCION_PLPGSQL_CONSTRAINT_TRIGGER_RECEPCIONES_DEVOLUCIONES_2026-12-18.md).

El algoritmo no introduce DML correctivo ni locks tardíos: consulta el estado final, valida ambas direcciones y aborta ante cualquier divergencia. Se explicitan además los puntos que deben cotejarse antes del SQL ejecutable: campo/estado exacto de recepción confirmada, columna monetaria real del evento y precisión de comparación. La fórmula monetaria de devolución continúa fuera de alcance.

Este agregado es especificación algorítmica pre-DDL. No existe función PL/pgSQL, trigger, migración ni prueba PostgreSQL implementada; M06 permanece bloqueado.


## 14. Especificación de migración pre-SQL — 18/12/2026

El cotejo físico confirmó los campos exactos: recepción `status='confirmed'`, `confirmed_at`, `confirmed_by_membership_id`; costo snapshot de recepción `purchase_receipt_items.unit_cost_base_snapshot NUMERIC(20,6)`; costo unitario de evento `product_cost_events.unit_cost NUMERIC(20,6)`. La comparación de costo unitario es decimal exacta a escala 6. `value_delta NUMERIC(24,6)` existe, pero no se inventa una ecuación de validación.

La secuencia de claves candidatas, cinco FK, cinco índices hijos, CHECK/XOR, guardas, función diferida, triggers por tabla, pruebas, RLS y verificación de catálogos queda desarrollada en [ESPECIFICACION_MIGRACION_FK_TRIGGER_RECEPCIONES_DEVOLUCIONES_2026-12-18.md](ESPECIFICACION_MIGRACION_FK_TRIGGER_RECEPCIONES_DEVOLUCIONES_2026-12-18.md).

La especificación no es SQL ejecutable. Permanecen pendientes la fórmula monetaria de devolución, la ecuación de `value_delta`, el modelo de ejecución de la función frente a RLS/privilegios y los umbrales de rendimiento. M06 continúa bloqueado.
