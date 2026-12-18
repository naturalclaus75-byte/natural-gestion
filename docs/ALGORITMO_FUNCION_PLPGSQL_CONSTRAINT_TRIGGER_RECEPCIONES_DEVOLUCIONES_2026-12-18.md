# Algoritmo de la función PL/pgSQL del constraint trigger — recepciones y devoluciones

**Fecha:** 18/12/2026  
**Estado:** especificación algorítmica pre-DDL. No es una función SQL ejecutable ni acredita implementación.  
**Dependencias:** `DISENO_CONSTRAINT_TRIGGER_DIFERIBLE_CADENA_RECEPCIONES_DEVOLUCIONES_INVENTARIO_COSTOS_2026-12-18.md`, manifiesto FK/índices y diccionarios físicos de compras, inventario y costos.

## 1. Objetivo y límite de responsabilidad

La función diferida valida, al final de la transacción, la integridad bilateral entre cada detalle fuente y sus efectos tipados:

- recepción: `purchase_receipt_items` ↔ `inventory_movements` ↔ `product_cost_events`;
- devolución: `purchase_return_items` ↔ `inventory_movements` ↔ `product_cost_events`.

Debe resolver el estado persistido final; OLD/NEW solo identifica las fuentes potencialmente afectadas. La función no crea, corrige ni elimina ledgers, no recalcula costos y no sustituye los locks previos del servicio.

El trigger tampoco debe reconstruir en cada invocación el saldo completo de inventario o el costo promedio. La atomicidad de las proyecciones se garantiza por el servicio transaccional bajo locks; su reconciliación integral corresponde a procesos específicos. La función sí puede comprobar que los efectos de la fuente son coherentes entre sí y con sus snapshots.

## 2. Modelo de invocación

Se recomienda una función común de validación con adaptadores de trigger por tabla, o una única función que discrimine `TG_TABLE_NAME`. La elección de empaquetado no cambia el algoritmo. Cada constraint trigger será AFTER ROW, DEFERRABLE INITIALLY DEFERRED y cubrirá los eventos definidos en el diseño principal.

La función no debe confiar en una condición WHEN calculada al momento del evento. Tampoco debe asumir que una invocación equivale a una fuente: habrá múltiples ejecuciones para una misma cadena y deben ser idempotentes.

### 2.1 Captura segura de OLD y NEW

En cada invocación:

1. Identificar tabla y operación con `TG_TABLE_NAME` y `TG_OP`.
2. Extraer únicamente los identificadores y tenant presentes en OLD y/o NEW.
3. No convertir el registro completo a JSON para inferir nombres de columnas: usar ramas explícitas por tabla y sus campos tipados.
4. Mantener ambos lados cuando cambie una FK de pertenencia. Nunca descartar OLD porque NEW exista.
5. Tratar un ID nulo o una fila ya inexistente como un candidato que debe resolverse, no como prueba automática de error.
6. Formar un conjunto temporal/lógico de claves `(business_id, source_kind, source_item_id)`, eliminar duplicados y procesarlo en orden estable.

La clave de negocio se conserva en cada paso. No se debe buscar un UUID sin `business_id`, ni aceptar que una coincidencia por ID de otro comercio satisfaga la fuente.

## 3. Resolución de fuentes por tabla disparadora

| Tabla que disparó | Fuente(s) que se agregan al conjunto afectado |
|---|---|
| `purchase_receipt_items` | OLD y NEW por `(business_id,id)`, como fuente `receipt`. |
| `purchase_return_items` | OLD y NEW por `(business_id,id)`, como fuente `return`. |
| `purchase_receipts` | Todos los detalles actuales de la cabecera; además, los detalles identificados por OLD/NEW si cambia tenant/ID en una operación excepcional. |
| `purchase_returns` | Todos los detalles actuales de la cabecera; además, detalles OLD/NEW identificables. |
| `inventory_movements` | Detalle de recepción indicado por `purchase_receipt_item_id` y/o detalle de devolución indicado por `purchase_return_item_id`, tanto en OLD como NEW. |
| `product_cost_events` | Detalle indicado por `purchase_receipt_item_id` y/o `purchase_return_item_id`, tanto en OLD como NEW. |
| `products` | Todos los detalles de recepción y devolución históricos del mismo `(business_id,product_id)`; el cambio estructural normalmente debe ser rechazado por la guarda inmediata, pero la validación diferida comprueba que no haya reinterpretación histórica. |

Las búsquedas desde cabecera/producto deben limitarse por tenant y usar las FK/índices documentados. Si una cabecera se elimina en la misma transacción, se conservan los IDs de detalle capturados desde OLD cuando el evento se produjo; la ausencia final de cabecera/detalle se evalúa según las reglas de borrado de borradores y las referencias existentes.

### 3.1 Cambios de pertenencia OLD/NEW

Si un detalle cambia `receipt_id`, `return_id`, `business_id`, producto o unidad, se validan ambos lados. La política de mutabilidad normalmente hará que el cambio sea rechazado si el documento ya está confirmado o existe cualquier ledger. No se permite que el cambio de clave haga desaparecer del conjunto la fuente anterior.

Para movimiento/evento, una actualización privilegiada que cambie su FK fuente debe resolver la fuente OLD y la NEW. Aun cuando la guarda inmediata append-only deba impedir esa actualización, el validador diferido no puede asumir que nunca ocurrirá.

## 4. Algoritmo de validación de una fuente de recepción

Para cada `(business_id, purchase_receipt_item_id)`:

1. Consultar el detalle final en `purchase_receipt_items`.
2. Si el detalle ya no existe:
   - comprobar que no exista movimiento ni evento de costo tipado para esa clave;
   - si existe cualquiera de los dos, rechazar;
   - permitir que la ausencia sea compatible solo con borrado de borrador sin efectos y sin referencias históricas, sujeto a FK/RESTRICT.
3. Resolver `purchase_receipts` desde `receipt_id` y comprobar tenant y pertenencia. Resolver `products` desde `product_id`.
4. Verificar inmutabilidad/estado: un detalle con efectos debe pertenecer a una recepción confirmada según el estado/campo real que defina el diccionario de cabecera. No inventar un estado de recepción: el nombre y catálogo deben tomarse del diccionario vigente al escribir el DDL.
5. Comparar `purchase_receipt_items.base_unit_id` con `products.base_unit_id`. La unidad base histórica debe seguir siendo la del producto; un cambio estructural con historia se bloquea.
6. Evaluar cantidad:
   - `quantity_accepted_base = 0`: no puede existir movimiento ni evento para esa fuente.
   - `quantity_accepted_base < 0`: rechazo, además del CHECK local.
   - cantidad positiva y `tracks_stock=false`: debe existir cero movimiento y cero evento; el snapshot `unit_cost_base_snapshot` permanece en el detalle y no se actualizan proyecciones inventariables.
   - cantidad positiva y `tracks_stock=true`: debe existir exactamente un movimiento y exactamente un evento de costo.
7. Para la rama inventariable, resolver la cabecera y exigir que el movimiento tenga `movement_type='purchase_receipt'`, la FK `purchase_receipt_item_id` igual al detalle, y coincidan `business_id`, `branch_id` de la recepción, `product_id` y `base_unit_id`.
8. Exigir `inventory_movements.quantity_delta_base = purchase_receipt_items.quantity_accepted_base` y que ambos sean estrictamente positivos.
9. Resolver el evento de costo por su FK fuente tipada. Exigir `event_type='purchase_receipt'`, mismo tenant/sucursal/producto y `inventory_movement_id` igual al ID del movimiento resuelto.
10. Exigir `product_cost_events.quantity_delta = inventory_movements.quantity_delta_base` y valor positivo.
11. Comparar `product_cost_events.unit_cost` con `purchase_receipt_items.unit_cost_base_snapshot`. Ambos campos están definidos como `NUMERIC(20,6)`, por lo que la comparación se realiza sobre el valor decimal almacenado, sin tolerancia flotante ni conversión a binary float. No recalcular desde `product_branch_cost_state`, costo promedio posterior ni precio de lista. El campo `value_delta NUMERIC(24,6)` también existe, pero el diccionario no fija aquí una ecuación de importe para esta validación; no inferir `quantity_delta * unit_cost` dentro del trigger hasta que esa regla monetaria esté aprobada.
12. Si falta una contraparte, hay más de una, o alguna dimensión no coincide, emitir error de integridad y abortar el COMMIT.

El movimiento y el evento se buscan por su FK fuente tipada y tenant. No se acepta encontrar “algún movimiento” del mismo producto/sucursal: debe ser exactamente el movimiento de ese detalle.

## 5. Algoritmo de validación de una fuente de devolución

Para cada `(business_id, purchase_return_item_id)`:

1. Consultar el detalle final en `purchase_return_items`. Si no existe, cualquier ledger tipado restante provoca rechazo; la ausencia solo puede corresponder a borrador sin efectos y sin referencias.
2. Resolver `purchase_returns`, la compra y el detalle de recepción original indicado por `purchase_receipt_item_id`. Verificar que tenant, compra, proveedor y pertenencia coincidan según las FK tipadas y compuestas del diccionario.
3. Resolver el producto y comparar `purchase_return_items.base_unit_id`, unidad del detalle de recepción y `products.base_unit_id`.
4. Verificar que el estado final de la cabecera sea uno de los valores cerrados:
   - `draft`: no admite movimiento ni evento;
   - `cancelled`: no admite movimiento ni evento;
   - `dispatched`: exige `dispatched_at` y `dispatched_by_membership_id`, y se valida la cadena física.
   Cualquier otro valor es inválido. La aprobación previa solo se exige si la política vigente la requiere; no se inventa un estado `approved`.
5. Rechazar devolución física de producto `tracks_stock=false`.
6. Para cada detalle despachado, exigir exactamente un movimiento `movement_type='supplier_return_dispatch'` con `purchase_return_item_id` igual al detalle.
7. El movimiento debe coincidir con tenant, `purchase_returns.branch_id`, producto y unidad base; su `quantity_delta_base` debe ser exactamente `-quantity_returned_base` y estrictamente negativo.
8. Exigir exactamente un evento `event_type='supplier_return'` para la misma fuente, vinculado mediante `inventory_movement_id` al movimiento anterior.
9. Exigir `product_cost_events.quantity_delta = inventory_movements.quantity_delta_base < 0`.
10. Verificar que `unit_cost_origin_snapshot` del detalle fuente se conserva como evidencia de origen. No imponer que el valor monetario del evento sea igual a ese snapshot: la fórmula de valuación monetaria de devoluciones sigue pendiente de decisión independiente.
11. Comprobar el límite agregado de cantidad devuelta contra el detalle original de recepción, descontando devoluciones previas válidas. La comprobación transaccional autoritativa y la disponibilidad física se hacen en el servicio bajo locks de detalle original y saldo; el trigger diferido vuelve a verificar el estado final persistido como defensa, sin pretender sustituir esa serialización.
12. Rechazar efectos de salida asociados a una devolución no despachada, o despacho sin sus dos ledgers correlacionados.

El evento físico no genera ni exige automáticamente nota de crédito, crédito de proveedor ni reintegro. Esos efectos pertenecen a la cadena financiera separada.

## 6. Validación inversa desde los ledgers

La validación no termina recorriendo detalles. Para cada movimiento/evento afectado se debe comprobar el sentido inverso:

### 6.1 `inventory_movements`

- Si `movement_type='purchase_receipt'`, `purchase_receipt_item_id` debe estar informado y `purchase_return_item_id` debe estar nulo; resolver y validar la fuente recepción.
- Si `movement_type='supplier_return_dispatch'`, `purchase_return_item_id` debe estar informado y `purchase_receipt_item_id` debe estar nulo; resolver y validar la fuente devolución.
- Un movimiento con ambos campos, ninguno de los dos para estos tipos, o fuente que apunta a un documento inexistente/no elegible es inválido.
- Para tipos de movimiento ajenos a esta cadena, esta función no debe imponerles reglas ni bloquearlos por no tener estas FK.
- UPDATE/DELETE de un ledger confirmado se rechaza por guarda inmediata. Si un rol privilegiado lo logra, OLD y NEW activan la validación de ambas fuentes; la política append-only sigue siendo la regla.

### 6.2 `product_cost_events`

- Si `event_type='purchase_receipt'`, debe existir `purchase_receipt_item_id`, no `purchase_return_item_id`, y `inventory_movement_id` debe apuntar al movimiento de esa misma recepción.
- Si `event_type='supplier_return'`, debe existir `purchase_return_item_id`, no `purchase_receipt_item_id`, y `inventory_movement_id` debe apuntar al movimiento de esa misma devolución.
- El movimiento referenciado debe compartir tenant, sucursal y producto; la FK compuesta declarativa respalda esa relación y el trigger verifica que además sea el movimiento de la misma fuente.
- Un evento de costo de otro tipo queda fuera de estas dos ramas, sin perder las validaciones propias de su dominio.

## 7. Cabeceras, borrados y fan-out

### 7.1 Cabecera de recepción/devolución

Ante INSERT/UPDATE/DELETE de cabecera, enumerar detalles actuales e IDs de OLD/NEW. Para cada uno, ejecutar la validación de fuente correspondiente. Un borrado solo puede prosperar si la cabecera está en borrador, no existen efectos y las FK/RESTRICT permiten la operación.

Un cambio de sucursal, tenant, compra o proveedor que altere la interpretación de un documento con efectos se rechaza. No se migran movimientos cambiando la cabecera.

### 7.2 Producto

Ante UPDATE de `products`, comparar OLD y NEW para `base_unit_id` y `tracks_stock`. Si cambió alguno y existe cualquier recepción aceptada, devolución, movimiento o evento histórico del producto, rechazar. El fan-out valida las fuentes relacionadas para detectar incoherencias preexistentes, pero no convierte el cambio estructural en una conversión válida.

Los cambios descriptivos que no afectan la cadena no deben provocar un recorrido innecesario de toda la historia.

## 8. Estado final, transacciones con varias modificaciones y borrados temporales

El algoritmo siempre consulta tablas base al momento de ejecutarse. Casos esperados:

- INSERT de detalle, movimiento y evento en cualquier orden dentro de una transacción: acepta si al COMMIT la cadena está completa.
- INSERT seguido de UPDATE del mismo detalle dentro de la transacción: valida el valor final; si cambió una dimensión prohibida, rechaza.
- INSERT seguido de DELETE de detalle antes del COMMIT: acepta solo si no queda ningún ledger ni referencia y la operación era borrador eliminable.
- DELETE/UPDATE de movimiento o evento: la guarda inmediata debe rechazar; si se elude excepcionalmente, la validación final detecta fuente incompleta o divergente.
- Cambio de estado de cabecera: todos sus detalles se revisan, no solo el último detalle modificado.
- Una ejecución repetida para la misma fuente debe producir el mismo dictamen y no escribir datos.

La función no debe “reparar” estados parciales insertando el ledger que falte. Debe fallar de forma cerrada.

## 9. Locks, snapshots y concurrencia

La función diferida no adquiere al final locks para intentar sustituir el protocolo de servicio. El servicio debe haber adquirido, antes de escribir, las filas fuente, producto, `inventory_balances` y `product_branch_cost_state` en el orden exacto establecido en el diseño principal.

La función diferida:
- hace lecturas consistentes de las fuentes y ledgers finales;
- no toma locks de proyección inexistente;
- no usa una lectura final como mecanismo de exclusión mutua;
- no cambia el aislamiento transaccional;
- propaga errores de serialización/deadlock para rollback y reintento íntegro con la misma clave de idempotencia.

En READ COMMITTED, el protocolo del servicio debe releer en una sentencia nueva después de esperar locks. En REPEATABLE READ/SERIALIZABLE se aplica el tratamiento de snapshot y reintento ya definido en el contrato global.

## 10. Contrato de error y diagnóstico

Cada fallo debe identificar internamente el código de invariante, tipo de fuente y correlation_id. El error al cliente será estable y no expondrá SQL, nombres internos de tablas, claves de otro tenant ni datos sensibles.

La función no registra auditoría duplicada por cada invocación. El servicio/expediente de dominio conserva el diagnóstico de operación; la función aborta con una excepción de integridad. No debe capturar y ocultar excepciones ni convertir un fallo en NOTICE.

## 11. Descomposición sugerida de rutinas internas

Sin fijar todavía nombres SQL definitivos, la implementación puede separarse en:

1. adaptador de trigger: extrae OLD/NEW según `TG_TABLE_NAME` y `TG_OP`;
2. colector de fuentes afectadas: produce claves tenant-safe y deduplica;
3. validador de recepción: ejecuta §4;
4. validador de devolución: ejecuta §5;
5. validador inverso de movimiento/evento: ejecuta §6;
6. validador de cabecera/producto: aplica §7;
7. emisor de error tipado: informa código estable y aborta.

Las rutinas internas deben ser privadas al esquema de dominio y no concederse a roles runtime como API de escritura. La división en varias funciones es una decisión de mantenimiento; todas las validaciones deben ejecutarse en la misma transacción.

## 12. Decisiones que no se deben inventar durante el DDL

El cotejo físico confirmó que la cabecera usa `purchase_receipts.status='confirmed'`, con `confirmed_at` y `confirmed_by_membership_id`; el snapshot está en `purchase_receipt_items.unit_cost_base_snapshot NUMERIC(20,6)` y el costo unitario del evento en `product_cost_events.unit_cost NUMERIC(20,6)`. La comparación de esos dos campos es decimal exacta a escala seis, sin tolerancia de punto flotante. `product_cost_events.value_delta NUMERIC(24,6)` está documentado, pero su ecuación de validación para recepción no está definida en los contratos inspeccionados y no se debe inferir.

La fórmula monetaria de valuación de devolución inventariable sigue pendiente. El trigger solo valida que el evento negativo corresponde a la cantidad, fuente y movimiento correctos; no decide el importe de valuación.

La fórmula monetaria de `value_delta` para esta validación y la valuación monetaria de devoluciones inventariables siguen fuera de alcance. Los umbrales de EXPLAIN, volumen representativo y latencia siguen pendientes. También permanecen obligatorias las 32 pruebas del diseño principal y las pruebas reales con dos sesiones PostgreSQL.

## 13. Criterio de aceptación

El algoritmo queda listo para pasar a especificación de migración cuando:

- todas las ramas OLD/NEW y fan-out por tabla estén cotejadas contra los campos definitivos;
- se confirme el estado/campo real de recepción y el campo monetario del evento;
- se revise el alcance de UPDATE/DELETE privilegiados y las guardas inmediatas;
- cada búsqueda tenga índice de soporte;
- se traduzcan las 32 pruebas a casos PostgreSQL ejecutables;
- se demuestre rollback total, idempotencia, RLS y ausencia de doble efecto/sobreconsumo en dos sesiones.

**Estado actual:** algoritmo documental. No se generó SQL ejecutable, función PL/pgSQL, trigger, migración ni pruebas PostgreSQL. M06 permanece bloqueado.


## 13. Contrato de ejecución y seguridad — 18/12/2026

La función de trigger se diseña como `SECURITY DEFINER` de solo lectura, con propietario técnico lógico `ng_integrity_validator`, sujeto al contrato específico de seguridad. Esta excepción permite verificar historia de todas las sucursales del tenant confiable sin ampliar la lectura del rol runtime, que permanece limitado por sucursal.

El propietario será NOLOGIN, sin SUPERUSER/BYPASSRLS, no propietario de tablas protegidas, sin membresía heredable desde runtime y con SELECT únicamente sobre las siete tablas consultadas. Una política RLS exclusiva del validador limita la lectura a business_id del contexto local confiable; RLS continúa habilitado y forzado. La función no modifica tablas ni proyecciones.

La implementación deberá fijar search_path, calificar objetos, evitar SQL dinámico, validar tenant de OLD/NEW y rechazar contexto ausente o inconsistente. No habrá invocación API/RPC ni EXECUTE comercial. La selección es condicional: si pruebas reales demuestran que SECURITY INVOKER alcanza para validar la historia completa sin ampliar el RLS runtime, se prefiere invoker.

Ver [Contrato de seguridad de la función constraint trigger](CONTRATO_SEGURIDAD_FUNCION_TRIGGER_INTEGRIDAD_RECEPCIONES_DEVOLUCIONES_2026-12-18.md). No se genera código SQL ni se implementa función alguna; M06 sigue bloqueado.
