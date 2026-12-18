# Especificación de migración PostgreSQL — FK y constraint trigger de recepciones/devoluciones

**Fecha:** 18/12/2026  
**Estado:** especificación de migración pre-SQL. No contiene DDL ejecutable, no es una migración numerada y no autoriza su aplicación.  
**Alcance:** integridad declarativa y diferida de la cadena `purchase_receipt_items` / `purchase_return_items` → `inventory_movements` → `product_cost_events`.  
**Dependencias normativas:** diccionarios físicos de compras/recepciones, inventario y costos; manifiesto FK/índices; diseño del constraint trigger; algoritmo PL/pgSQL; contrato de integridad agregada.

## 1. Resultado del cotejo físico

Los nombres y tipos que deben usarse en la futura migración quedan cotejados:

| Concepto | Objeto/campo confirmado |
|---|---|
| Estado de recepción | `purchase_receipts.status TEXT NOT NULL`; catálogo `draft`, `confirmed`, `cancelled` |
| Confirmación de recepción | `confirmed_at TIMESTAMPTZ`, `confirmed_by_membership_id UUID` |
| Cantidad aceptada | `purchase_receipt_items.quantity_accepted_base NUMERIC(24,9)` |
| Costo snapshot de recepción | `purchase_receipt_items.unit_cost_base_snapshot NUMERIC(20,6)` |
| Costo unitario del evento | `product_cost_events.unit_cost NUMERIC(20,6) NULL` |
| Importe del evento | `product_cost_events.value_delta NUMERIC(24,6) NOT NULL` |
| Cantidad del evento | `product_cost_events.quantity_delta NUMERIC(24,9) NOT NULL` |
| Cantidad del movimiento | `inventory_movements.quantity_delta_base NUMERIC(24,9) NOT NULL` |
| Unidad del detalle/movimiento | `base_unit_id UUID NOT NULL`; `product_cost_events` no tiene columna de unidad |
| Unidad canónica | `products.base_unit_id` |
| Devolución | `purchase_returns.status`: `draft`, `dispatched`, `cancelled`; despacho exige `dispatched_at` y `dispatched_by_membership_id` |
| Cantidad devuelta | `purchase_return_items.quantity_returned_base NUMERIC(24,9)` |
| Snapshot de origen de devolución | `purchase_return_items.unit_cost_origin_snapshot NUMERIC(20,6)` |

Para recepciones, comparar `product_cost_events.unit_cost` con `purchase_receipt_items.unit_cost_base_snapshot` como valores PostgreSQL `NUMERIC(20,6)`: comparación decimal exacta sobre la escala almacenada, no tolerancia de coma flotante. No derivar ni imponer dentro de esta migración una ecuación para `value_delta`: el diccionario declara el campo, pero los contratos cotejados no fijan la fórmula que debe validar este trigger. La valuación monetaria de devoluciones inventariables sigue pendiente; no igualar automáticamente `unit_cost` o `value_delta` al snapshot de origen.

## 2. Objetos afectados

### 2.1 Claves candidatas padre

Verificar y, si faltan, crear estas restricciones UNIQUE exactas:

1. `purchase_receipt_items (business_id,id)`.
2. `purchase_return_items (business_id,id)`.

Conservar todas las claves candidatas existentes de pertenencia a cabecera/compra/renglón/producto. No reemplazarlas por estas claves más cortas.

Verificar que ya estén definidas:

- `inventory_movements (business_id,branch_id,product_id,id)`;
- `products (business_id,id)`.

No crear una clave candidata duplicada si ya existe con la misma tupla exacta.

### 2.2 FK declarativas

Todas con `ON DELETE RESTRICT`; no usar cascadas para documentos confirmados ni ledgers:

| Nombre lógico | Hija | Padre |
|---|---|---|
| FK-IM-PR | `inventory_movements(business_id,purchase_receipt_item_id)` | `purchase_receipt_items(business_id,id)` |
| FK-IM-RT | `inventory_movements(business_id,purchase_return_item_id)` | `purchase_return_items(business_id,id)` |
| FK-PCE-PR | `product_cost_events(business_id,purchase_receipt_item_id)` | `purchase_receipt_items(business_id,id)` |
| FK-PCE-RT | `product_cost_events(business_id,purchase_return_item_id)` | `purchase_return_items(business_id,id)` |
| FK-PCE-IM | `product_cost_events(business_id,branch_id,product_id,inventory_movement_id)` | `inventory_movements(business_id,branch_id,product_id,id)` |

Las columnas de fuente siguen NULLABLE porque las tablas contienen otros tipos de movimiento/evento. Los CHECK/XOR existentes o ampliados deben exigir la referencia tipada exacta según `movement_type` / `event_type`, sin restringir indebidamente otros dominios y enumerando todas las columnas fuente del esquema completo.

### 2.3 Índices hijos

Crear, si no existen con la misma tupla y predicado:

- UNIQUE `inventory_movements(business_id,purchase_receipt_item_id)` WHERE `purchase_receipt_item_id IS NOT NULL`.
- UNIQUE `inventory_movements(business_id,purchase_return_item_id)` WHERE `purchase_return_item_id IS NOT NULL`.
- UNIQUE `product_cost_events(business_id,purchase_receipt_item_id)` WHERE `purchase_receipt_item_id IS NOT NULL`.
- UNIQUE `product_cost_events(business_id,purchase_return_item_id)` WHERE `purchase_return_item_id IS NOT NULL`.
- INDEX no único `product_cost_events(business_id,branch_id,product_id,inventory_movement_id)` WHERE `inventory_movement_id IS NOT NULL`.

No imponer unicidad global sobre `product_cost_events.inventory_movement_id`: la documentación no define cardinalidad uno-a-uno para todos los tipos de evento. Para estas fuentes concretas, la unicidad por detalle y el trigger garantizan la correspondencia esperada.

## 3. Funciones y triggers

### 3.1 Función de validación

Implementar la función diferida según el algoritmo vinculado, con estas responsabilidades:

1. Capturar `TG_TABLE_NAME`, `TG_OP`, OLD y NEW con ramas explícitas por tabla.
2. Construir el conjunto deduplicado de fuentes afectadas, con clave `(business_id,source_kind,source_item_id)`.
3. Resolver OLD y NEW ambos cuando cambie una pertenencia.
4. Ejecutar validación final de recepción o devolución.
5. Validar en sentido inverso los movimientos y eventos afectados.
6. Para cambios de cabecera, recorrer sus detalles actuales y conservar los IDs anteriores capturados por OLD.
7. Para cambio estructural de `products.base_unit_id` o `tracks_stock`, aplicar la guarda de inmutabilidad y verificar historia relacionada.
8. Consultar el estado persistido final; no insertar, actualizar ni eliminar ledgers ni proyecciones.
9. Emitir excepción tipada de integridad y abortar la transacción ante divergencias.

La función no recalcula `inventory_balances`, `product_branch_cost_state`, promedios ni importes de valuación. No sustituye locks previos ni el servicio transaccional.

### 3.2 Tablas que deben disparar la validación

Constraint triggers AFTER ROW, DEFERRABLE INITIALLY DEFERRED, para INSERT/UPDATE/DELETE en:

- `purchase_receipt_items`;
- `purchase_return_items`;
- `purchase_receipts`;
- `purchase_returns`;
- `inventory_movements`;
- `product_cost_events`;
- `products` solo para cambios relevantes de `base_unit_id` o `tracks_stock`, con el filtrado seguro resuelto por el diseño de trigger.

PostgreSQL constraint triggers son AFTER ROW; no intentar declararlos BEFORE ni statement-level. La definición exacta de WHEN y la extracción de columnas debe respetar OLD/NEW y evitar que un evento de una tabla no relacionada dispare un recorrido histórico completo. Para el producto, los cambios descriptivos no deben recorrer todas las fuentes.

Se mantienen además las guardas inmediatas para impedir UPDATE/DELETE de ledgers append-only y cambios estructurales de producto con historia. La validación diferida es defensa final, no sustituto de esas guardas.

## 4. Reglas de validación a materializar

### 4.1 Recepción

- Solo una cabecera con `purchase_receipts.status='confirmed'` puede tener efectos de recepción.
- Para cantidad aceptada cero: cero movimiento y cero evento.
- Para cantidad aceptada positiva y `products.tracks_stock=false`: cero movimiento y cero evento; se conserva el snapshot del detalle.
- Para cantidad aceptada positiva y producto inventariable: exactamente un movimiento `purchase_receipt` positivo y exactamente un evento `purchase_receipt` correlacionado al mismo movimiento.
- Coincidencia de tenant, sucursal de recepción, producto y unidad base entre cabecera/detalle/producto/movimiento.
- `inventory_movements.quantity_delta_base = purchase_receipt_items.quantity_accepted_base > 0`.
- `product_cost_events.quantity_delta = inventory_movements.quantity_delta_base > 0`.
- `product_cost_events.unit_cost = purchase_receipt_items.unit_cost_base_snapshot` con igualdad NUMERIC exacta a escala 6.
- No validar una ecuación no aprobada para `value_delta`.

### 4.2 Devolución

- `draft` y `cancelled` no admiten movimiento ni evento.
- `dispatched` exige `dispatched_at` y `dispatched_by_membership_id`.
- Solo productos `tracks_stock=true` pueden tener devolución física v1.
- La salida debe tener movimiento `supplier_return_dispatch` con cantidad exactamente negativa de `quantity_returned_base`.
- Debe existir un evento `supplier_return` con la misma fuente y movimiento, y `quantity_delta` exactamente igual al movimiento negativo.
- El límite de cantidad elegible se contrasta con el detalle original de recepción; la serialización autoritativa ocurre en el servicio bajo locks del detalle original y saldo.
- La función no resuelve reintegro, nota de crédito ni crédito del proveedor.
- La función no decide la fórmula monetaria del evento de devolución.

### 4.3 Unidad

No agregar `base_unit_id` a `product_cost_events`. Validar:
`source_item.base_unit_id = products.base_unit_id = inventory_movements.base_unit_id`.
La unidad del evento queda determinada por el producto al que pertenece, tenant-safe.

## 5. Orden de despliegue propuesto

La migración futura debe separar pasos verificables, en el orden siguiente:

1. **Preflight:** comprobar versión PostgreSQL, tablas/columnas, constraints e índices actuales; detectar nombres duplicados o definiciones incompatibles. No modificar datos.
2. **Claves padre:** crear únicamente las UNIQUE candidatas faltantes en ambos detalles fuente y verificar las claves ya existentes.
3. **Índices hijos:** crear los cinco índices parciales requeridos; si se opta por `CONCURRENTLY` en una base con carga, aislarlo en una fase no transaccional documentada por el migrador. En entorno inicial vacío, usar el mecanismo transaccional estándar.
4. **FK:** crear las cinco FK con nombres estables, tuplas exactas y RESTRICT. Si hay datos previos, validar integridad antes; `NOT VALID` solo se considera como estrategia de transición y debe tener paso explícito de VALIDATE CONSTRAINT. No dejar FK sin validar al habilitar dominio.
5. **CHECK/XOR:** verificar o ampliar los CHECK de fuente exclusiva, cuidando todos los campos de origen y todos los tipos de movimiento/evento.
6. **Guardas inmediatas:** instalar o cotejar append-only de ledgers y bloqueo de cambios estructurales de producto con historia.
7. **Función y constraint triggers:** crear función de validación y triggers AFTER ROW DEFERRABLE INITIALLY DEFERRED en las siete tablas enumeradas, con cobertura OLD/NEW correcta.
8. **Pruebas:** ejecutar las 32 pruebas del diseño principal, incluyendo dos sesiones concurrentes, rollback, idempotencia, RLS y EXPLAIN. Agregar pruebas de exactitud NUMERIC para el costo unitario de recepción.
9. **Verificación final:** consultar catálogos PostgreSQL para confirmar constraints, predicados de índices, triggers, propiedades de diferibilidad, privilegios y ausencia de objetos duplicados.
10. **Habilitación:** no habilitar M06 ni conceder DML runtime a ledgers hasta aprobar todos los criterios de salida.

Las migraciones aplicadas serán inmutables, numeradas según el registro global y ejecutadas por el migrador con credencial de despliegue, nunca por clientes. Esta especificación no reserva todavía un número de migración ni crea un archivo SQL.

## 6. Seguridad, RLS y privilegios

La migración debe conservar la separación entre integridad referencial y autorización:

- FK/UNIQUE/CHECK/trigger aseguran consistencia; no conceden acceso a filas.
- RLS se prueba por separado con rol runtime real, tenant y sucursal.
- Runtime no recibe DML directo sobre `inventory_movements` ni `product_cost_events`; las escrituras ocurren por servicio transaccional autorizado.
- La función debe poder leer todas las filas necesarias para verificar la cadena sin filtrar por un contexto de sucursal incompleto, pero no debe convertirse en vía de elevación de privilegios. Antes del SQL se debe fijar el modelo de ejecución de la función (invoker/definer), propietario, `search_path` fijo, privilegios mínimos y compatibilidad con RLS/FORCE ROW LEVEL SECURITY. No elegir SECURITY DEFINER ni desactivar RLS por inferencia.
- No conceder ejecución directa de rutinas internas a usuarios comerciales ni exponerlas como API.

## 7. Pruebas bloqueantes

Además de las 32 pruebas del diseño principal, cubrir expresamente:

1. `status='confirmed'` con `confirmed_at` y actor válidos; estado draft/cancelled con efectos: rechazo.
2. Recepción aceptada positiva inventariable con movimiento/evento completos: aceptación.
3. Recepción no inventariable y recepción aceptada cero sin ledgers: aceptación.
4. Movimiento/evento para producto no inventariable: rechazo.
5. Costo unitario del evento exactamente igual al snapshot `NUMERIC(20,6)`: aceptación.
6. Diferencia de una unidad en el último decimal almacenado del costo unitario: rechazo.
7. La función no impone ecuación inventada sobre `value_delta`.
8. Devolución draft/cancelled sin ledgers; dispatched con metadatos y ambos ledgers: aceptación/rechazo según cadena.
9. Devolución no inventariable: rechazo.
10. Movimiento/evento con tenant, sucursal, producto, unidad, cantidad, signo o fuente divergentes: rechazo.
11. UPDATE/DELETE privilegiado de ledger: rechazo por guarda; la validación diferida detecta fuente huérfana si se fuerza en fixture aislado.
12. INSERT de fuente, movimiento y evento en cualquier orden dentro de la misma transacción: el COMMIT acepta solo el estado completo.
13. Rollback total al fallar trigger o proyección.
14. Concurrencia de dos sesiones sobre el mismo detalle original de devolución: no sobreconsumo.
15. RLS y privilegios con rol runtime, sin bypass ni lectura cruzada.

## 8. Bloqueantes que permanecen fuera de esta migración

- Fórmula monetaria de valuación de devoluciones inventariables.
- Regla de cálculo/validación de `product_cost_events.value_delta` para la recepción, hasta formalizar la ecuación en el diccionario de costos.
- Umbrales de rendimiento, volumen representativo y límites EXPLAIN.
- Selección del modelo de ejecución de la función frente a RLS y privilegios, que debe resolverse antes de redactar SQL.
- Cualquier regla de corrección/compensación que requiera nuevas fuentes tipadas.

Estos puntos no autorizan a inventar campos ni a debilitar la validación física de fuente, sucursal, producto, unidad, cantidad y signo.

## 9. Criterio de salida

La migración solo puede pasar a SQL cuando:
- el inventario real de constraints/índices confirme las claves padre y no haya duplicados incompatibles;
- se cierre el modelo de privilegios/RLS de la función;
- las reglas de fuente, estado y exactitud NUMERIC estén revisadas contra todos los diccionarios;
- se acuerde la política de `value_delta` si se pretende validarla;
- las 32 pruebas estén convertidas a scripts reproducibles y se ejecuten con PostgreSQL real;
- la prueba de concurrencia use dos conexiones/sesiones y demuestre ausencia de doble efecto/sobreconsumo.

**Estado actual:** especificación de migración documental. No se generó DDL, archivo SQL, función, trigger ni migración ejecutable. No se aplicó ningún cambio de base de datos. M06 permanece bloqueado.


## 10. Modelo de ejecución y privilegios resuelto documentalmente — 18/12/2026

La decisión de arquitectura y sus condiciones están desarrolladas en [Contrato de seguridad de la función constraint trigger](CONTRATO_SEGURIDAD_FUNCION_TRIGGER_INTEGRIDAD_RECEPCIONES_DEVOLUCIONES_2026-12-18.md).

Se adopta como diseño objetivo una función `SECURITY DEFINER` **solo de lectura**, propiedad de un rol técnico lógico `ng_integrity_validator` (`NOLOGIN`, sin `BYPASSRLS`, no propietario de tablas protegidas, sin DML y sin membresía heredable desde runtime). La razón es que el validador necesita comprobar historia del mismo tenant en sucursales distintas, sin ampliar el SELECT del usuario runtime. El rol tendrá una política RLS específica tenant-only en las siete tablas consultadas; RLS seguirá habilitado y forzado.

La función tendrá `search_path` cerrado, referencias schema-qualified, sin SQL dinámico, sin argumentos de tenant controlables, sin efectos secundarios y sin endpoint/RPC. La política del validador no concede lectura directa al runtime. Se debe probar la composición de políticas permisivas/restrictivas y el contexto local de transacción.

Esta decisión reemplaza la selección pendiente de invoker/definer del §6 y el punto correspondiente del §8, pero no autoriza SQL. Si las pruebas con PostgreSQL real demuestran que SECURITY INVOKER puede validar toda la historia requerida sin ampliar RLS runtime, deberá preferirse invoker y eliminar la excepción. No se desactiva RLS ni se concede BYPASSRLS.

El cierre documental no equivale al cierre de seguridad ejecutable: siguen bloqueando el DDL los grants reales, el nombre/propiedad física del rol, las políticas efectivas, las pruebas negativas/positivas y la revisión independiente. M06 permanece bloqueado.

## 11. Harness previo a la prueba con tablas físicas

Se agrega la fixture `tests/postgresql/rls_integrity_harness/` para verificar el patrón de ejecución en una base descartable: roles NOLOGIN, RLS/FORCE RLS, composición de políticas permisivas/restrictivas, lectura transversal por el validador, runtime limitado, DML denegado y constraint trigger diferido.

El harness usa tablas sintéticas mínimas, no sustituye las siete tablas físicas ni las pruebas funcionales del diseño. Su script `03_guc_spoof_boundary.sql` demuestra que una GUC personalizada puede ser modificada por un rol con SQL arbitrario. Por eso, la matriz GUC presupone conexión SQL exclusiva de la API autenticada; no protege frente a runtime comprometido o SQL arbitrario. Si se exige esa protección, el mecanismo de contexto debe rediseñarse antes del DDL.

Los scripts se entregan sin afirmar ejecución: requieren PostgreSQL descartable y permisos administrativos. La prueba negativa debe fallar exactamente con el mensaje esperado; cualquier otro error cuenta como fallo. M06 permanece bloqueado.
