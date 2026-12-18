# Plan de adaptación del harness a las siete tablas físicas — RLS y constraint trigger

**Fecha:** 18/12/2026  
**Estado:** plan de pruebas pre-DDL. No contiene SQL ejecutable, no crea políticas ni roles y no acredita ejecución PostgreSQL.  
**Base documental cotejada:** contrato de seguridad, matriz RLS, algoritmo PL/pgSQL, diseño del constraint trigger y especificación de migración vigentes al 18/12/2026.

## 1. Propósito y límite

El harness actual demuestra el patrón con dos tablas sintéticas. Este plan define cómo convertirlo en una fixture que use las siete tablas reales del dominio y sus columnas, relaciones y políticas documentadas:

1. `purchase_receipt_items`
2. `purchase_return_items`
3. `purchase_receipts`
4. `purchase_returns`
5. `inventory_movements`
6. `product_cost_events`
7. `products`

La adaptación debe validar dos planos distintos y no confundirlos:

- **RLS de runtime:** tenant y sucursal/alcance según la matriz vigente. No se amplía para facilitar la integridad.
- **RLS del validador:** SELECT tenant-wide exclusivamente sobre esas siete tablas, sin acceso cross-tenant, sin DML, sin login, sin BYPASSRLS y sin propiedad de tablas.

El plan no autoriza todavía la función productiva, el DDL ni M06. Las fórmulas monetarias pendientes de `value_delta` y de la devolución inventariable quedan fuera de estas pruebas de seguridad e integridad física.

## 2. Contrato de roles a verificar

| Identidad | Login | RLS | Privilegios en las siete tablas | Propiedad/bypass |
|---|---|---|---|---|
| Runtime comercial | Identidad de conexión controlada por API; nunca entregada al cliente | RLS habilitado y forzado | Grants de operación mínimos del servicio; no DML directo sobre ledgers append-only fuera de los flujos autorizados | No propietario, no SUPERUSER, no BYPASSRLS |
| `ng_integrity_validator` | NOLOGIN | RLS habilitado y forzado | SELECT únicamente en las siete tablas; ningún INSERT/UPDATE/DELETE/TRUNCATE | No propietario de tablas, no SUPERUSER, no BYPASSRLS, sin membresía heredable desde runtime |
| Migración | Identidad segregada de despliegue | Puede administrar objetos durante despliegue controlado | Solo privilegios de migración | Nunca disponible a runtime, workers comerciales ni clientes |

La función de trigger será SECURITY DEFINER, propiedad exclusiva del rol técnico, con `search_path` cerrado, referencias schema-qualified, sin SQL dinámico, sin argumentos libres de tenant/sucursal y sin efectos de escritura. La ACL debe impedir invocación directa por PUBLIC y runtime; el vínculo previsto es el trigger instalado por la migración.

No se debe concluir que revocar EXECUTE impide o permite la invocación del trigger sin comprobarlo en la versión PostgreSQL objetivo: la fixture física debe verificar el comportamiento real de CREATE TRIGGER, ACL y ejecución diferida en esa versión.

## 3. Matriz de cobertura de las siete tablas

| Tabla | Eventos del trigger | Lectura del validador | Comprobaciones esenciales |
|---|---|---|---|
| `purchase_receipt_items` | INSERT/UPDATE/DELETE | Tenant completo, todas las sucursales | Fuente de recepción, cantidad aceptada, snapshot de costo, unidad, relación con cabecera/producto y OLD/NEW |
| `purchase_return_items` | INSERT/UPDATE/DELETE | Tenant completo, todas las sucursales | Fuente de devolución, detalle de recepción original, cantidad elegible, unidad y snapshot de origen |
| `purchase_receipts` | INSERT/UPDATE/DELETE | Tenant completo, todas las sucursales | Fan-out de detalles, estado `confirmed`, sucursal receptora y metadatos de confirmación |
| `purchase_returns` | INSERT/UPDATE/DELETE | Tenant completo, todas las sucursales | Fan-out de detalles, estados `draft/dispatched/cancelled`, sucursal de despacho y actor/fecha |
| `inventory_movements` | INSERT/UPDATE/DELETE | Tenant completo, todas las sucursales | Fuente tipada exclusiva, signo/cantidad, tenant/sucursal/producto/unidad y correlación |
| `product_cost_events` | INSERT/UPDATE/DELETE | Tenant completo, todas las sucursales | Fuente tipada, vínculo al movimiento, tenant/sucursal/producto, cantidad y costo unitario de recepción |
| `products` | UPDATE relevante de `base_unit_id`/`tracks_stock`; filtrar cambios descriptivos | Tenant completo, todas las sucursales | Inmutabilidad estructural con historia; no recorrido histórico por cambios descriptivos |

La política tenant-wide del validador se debe agregar como política SELECT dirigida solo a ese rol y componerse con las políticas actuales. PostgreSQL combina políticas permisivas con OR y restrictivas con AND: se debe probar el resultado efectivo de todas las políticas aplicables, no inferirlo a partir de una política aislada.

El detalle de sucursal de runtime debe seguir la matriz RLS y la autorización server-side. La prueba no debe sustituir las reglas de alcance por una política genérica inventada para esta fixture. Para `products`, aplicar exactamente el perfil que resulte del cotejo físico vigente; no asumir que comparte la misma clasificación de sucursal que los ledgers B/H.

## 4. Fixture física y datos mínimos

La fixture debe crear un esquema aislado y reproducible con los siete objetos y las claves candidatas/FK que exige la especificación de migración. No debe importar datos comerciales ni apuntar a producción, staging compartido o una base con información real.

Conjunto mínimo de datos:
- tenant A con sucursales A1 y A2;
- tenant B con sucursal B1;
- un producto inventariable de A con historia en A2 y lectura runtime limitada a A1;
- un producto inventariable de A sin historia, para la rama positiva;
- un producto de A con `tracks_stock=false`;
- recepción confirmada y detalle fuente elegible;
- devolución en borrador y otra despachada, solo si la fixture física puede representar una cadena válida completa;
- movimiento y evento correlacionados a su fuente, con cantidades y tipos válidos;
- filas homónimas de otro tenant para comprobar que UUID conocidos no abren acceso.

Los UUID y valores serán determinísticos de fixture. La carga debe respetar todos los CHECK, FK, claves candidatas y columnas NOT NULL reales. No se deben inventar columnas auxiliares en las tablas del dominio para facilitar la prueba.

## 5. Casos de seguridad obligatorios

### 5.1 Aislamiento runtime

1. Runtime A1 no lee historia de A2.
2. Runtime A1 no lee filas de tenant B aunque conozca UUID.
3. Manipular `business_id` o `branch_id` de payload no altera el contexto autenticado.
4. Runtime no puede leer ni escribir fuera de su alcance mediante joins, subconsultas o consultas por UUID.
5. El contexto tenant/actor/sucursal desaparece al terminar la transacción y no contamina la siguiente solicitud del pool.

### 5.2 Lectura transversal del validador

6. El trigger disparado por runtime A1 detecta historia de A2 del mismo tenant y rechaza el cambio estructural.
7. El validador puede consultar A1 y A2, pero no B1.
8. La ausencia de tenant, cadena vacía, UUID mal formado o tenant distinto de OLD/NEW aborta la transacción.
9. Si OLD y NEW contienen distintos tenants, la función no selecciona silenciosamente uno: rechaza la operación.
10. La política del validador no permite ampliar SELECT sobre tablas ajenas a las siete del contrato.

### 5.3 Privilegios y ejecución

11. El validador no puede INSERT/UPDATE/DELETE/TRUNCATE en ninguna de las siete tablas.
12. El validador no es propietario de tablas ni tiene BYPASSRLS; RLS y FORCE RLS permanecen activos.
13. Runtime no puede asumir el rol validador ni heredar sus privilegios.
14. PUBLIC y runtime no pueden invocar directamente la función; el trigger sí debe ejecutar la función según el comportamiento real de la versión PostgreSQL objetivo.
15. Runtime no puede crear, reemplazar, deshabilitar ni alterar función, trigger, política o rol.
16. La función conserva propietario, SECURITY DEFINER, search_path y ACL exactos después de instalar el trigger.

### 5.4 Aislamiento de ejecución

17. Un objeto homónimo en un esquema no confiable no altera la resolución de la función.
18. Una tabla temporal homónima no secuestra las lecturas de la función.
19. Una excepción RLS/permisos/contexto no se captura ni se transforma en aceptación.
20. Un error diferido al COMMIT revierte todos los cambios de la operación.
21. Dos transacciones con tenants/sucursales distintos no comparten contexto ni visibilidad.
22. La prueba de suplantación GUC sigue separada y rotulada como demostración del límite de confianza, nunca como prueba positiva.

## 6. Casos funcionales que deben coexistir con RLS

La adaptación física debe conservar la semántica ya aprobada:

- Recepción confirmada con cantidad positiva y `tracks_stock=true`: exactamente un movimiento y un evento correlacionados.
- Cantidad aceptada cero: ningún movimiento ni evento.
- `tracks_stock=false`: snapshot permitido; ningún movimiento, evento ni actualización de proyecciones.
- Devolución `draft`/`cancelled`: ningún ledger.
- Devolución `dispatched`: actor/fecha obligatorios y ledgers negativos correlacionados.
- Unidad base coherente entre fuente, producto y movimiento; no agregar `base_unit_id` a `product_cost_events`.
- Costo unitario de recepción comparado como NUMERIC(20,6) exacto.
- No validar ecuaciones no aprobadas para `value_delta) ni fijar la valuación monetaria de devoluciones.

La fixture de seguridad no sustituye los 32 casos T01–T32 del diseño funcional ni las pruebas de dos sesiones para locks, sobreconsumo, rollback, idempotencia y proyecciones.

## 7. Orden de construcción y aceptación

1. **Preflight físico:** verificar versión PostgreSQL, columnas, tipos, constraints, índices, RLS/FORCE RLS y políticas existentes. No modificar datos.
2. **Fixture de siete tablas:** construir exclusivamente en esquema/base descartable; usar definiciones cotejadas, no versiones abreviadas.
3. **Roles y ACL:** crear roles NOLOGIN y runtime de prueba; comprobar membresías, propietario, grants y ausencia de bypass.
4. **Políticas efectivas:** instalar políticas de fixture y evaluar la composición permisiva/restrictiva para cada rol y tabla.
5. **Función y triggers:** instalar la función de solo lectura y los triggers diferibles de prueba; inspeccionar catálogos antes de ejecutar casos.
6. **Pruebas de seguridad:** ejecutar §5 y conservar logs completos, SQLSTATE y resultado por caso.
7. **Pruebas de dominio:** ejecutar los 32 casos y pruebas concurrentes del diseño; separar fallos de RLS, FK, trigger, lock y regla de negocio.
8. **Limpieza:** destruir solo los objetos de fixture, comprobar que no queden roles/esquemas de prueba.
9. **Revisión independiente:** revisar scripts, logs, catálogos y resultados antes de considerar la excepción de seguridad aprobada.

Criterios mínimos: ningún cross-tenant; runtime conserva su alcance; validador ve todas las sucursales solo dentro del tenant confiable; cero DML del validador; no hay invocación directa; contexto inválido falla cerrado; rollback completo; y todas las políticas efectivas coinciden con la matriz.

## 8. Bloqueantes que permanecen

- No hay conexión PostgreSQL en el entorno actual; los scripts existentes y este plan no se han ejecutado.
- La fixture sintética actual solo cubre dos tablas y no valida las siete definiciones físicas.
- El contexto GUC presupone conexión SQL controlada exclusivamente por API autenticada y ausencia de SQL arbitrario/inyección. Si el modelo de amenaza exige resistir runtime comprometido, se debe rediseñar el contexto antes del DDL.
- Falta confirmar en PostgreSQL real la ACL efectiva de la función de trigger y el comportamiento de ejecución diferida.
- La fórmula de `value_delta`, la valuación monetaria de devoluciones y los umbrales EXPLAIN/rendimiento siguen pendientes.
- M06 continúa bloqueado. No se generó DDL productivo, migración, función ni política SQL.

## 9. Documentos normativos relacionados

- `CONTRATO_SEGURIDAD_FUNCION_TRIGGER_INTEGRIDAD_RECEPCIONES_DEVOLUCIONES_2026-12-18.md`
- `MATRIZ_POLITICAS_RLS.md`
- `ALGORITMO_FUNCION_PLPGSQL_CONSTRAINT_TRIGGER_RECEPCIONES_DEVOLUCIONES_2026-12-18.md`
- `DISENO_CONSTRAINT_TRIGGER_DIFERIBLE_CADENA_RECEPCIONES_DEVOLUCIONES_INVENTARIO_COSTOS_2026-12-18.md`
- `ESPECIFICACION_MIGRACION_FK_TRIGGER_RECEPCIONES_DEVOLUCIONES_2026-12-18.md`
- `tests/postgresql/rls_integrity_harness/README.md`
