# Contrato de seguridad de la función constraint trigger — recepciones y devoluciones

**Fecha:** 18/12/2026  
**Estado:** decisión de arquitectura documental para pre-DDL. No contiene SQL ejecutable, no crea roles ni políticas y no autoriza una migración.  
**Alcance:** función de validación diferida de la cadena `purchase_receipt_items` / `purchase_return_items` → `inventory_movements` → `product_cost_events`, incluida la protección de `products.base_unit_id` y `products.tracks_stock`.

## 1. Decisión

Se adopta como diseño objetivo una **función de trigger `SECURITY DEFINER` de solo lectura, con privilegios mínimos y RLS activo**, porque la validación de integridad necesita consultar historia del mismo comercio que puede estar en sucursales distintas de la sucursal activa.

Esta excepción no convierte a la función en un procedimiento de negocio ni habilita lectura comercial consolidada. La función solo se ejecuta como consecuencia de los triggers diferibles ligados a las siete tablas definidas en la especificación de migración. No será una función invocable como API ni un mecanismo de consulta para usuarios comerciales.

La decisión queda condicionada a que las pruebas de rol real demuestren que:
- el rol invocador no puede verificar de forma completa la historia de otras sucursales por el alcance RLS;
- el rol técnico validador sí puede leer filas del tenant confiable en todas sus sucursales;
- no puede leer filas de otro tenant;
- no puede modificar ninguna tabla ni proyección.

Si el primer punto no se reproduce en PostgreSQL real, se debe preferir `SECURITY INVOKER` y eliminar la excepción. No se desactivará RLS ni se concederá `BYPASSRLS`.

## 2. Por qué no basta el invoker en este caso

La política general limita las tablas de ámbito B/H por tenant y sucursal. La función también debe impedir que se cambie `products.base_unit_id` o `tracks_stock` cuando existe historia en cualquier sucursal del mismo comercio. Un invoker autorizado en una sucursal podría no ver filas históricas de otra y obtener un falso negativo.

No se amplía el SELECT del rol runtime: hacerlo permitiría a consultas comerciales leer datos de sucursales fuera de su alcance. La elevación queda confinada al rol técnico no interactivo y a la función de validación.

PostgreSQL ejecuta una función `SECURITY DEFINER` con los privilegios de su propietario; los triggers ordinarios se ejecutan con el rol que encoló el evento. Por ello, la propiedad y la política RLS específica del validador son parte del límite de seguridad, no detalles administrativos.

## 3. Rol técnico propietario

Nombre lógico propuesto: `ng_integrity_validator`. El nombre físico definitivo se cotejará con la convención global de roles antes del DDL.

Requisitos obligatorios:
- `NOLOGIN`, sin contraseña ni credenciales de conexión.
- No `SUPERUSER`, no `BYPASSRLS`, no propietario de ninguna tabla protegida.
- No ser miembro heredable de roles de migración, administración, runtime comercial ni roles con DML.
- No conceder membresía del rol a runtime, workers comerciales ni usuarios.
- Recibir solo `USAGE` sobre el esquema estrictamente necesario y `SELECT` sobre las siete tablas consultadas por el algoritmo: `purchase_receipt_items`, `purchase_return_items`, `purchase_receipts`, `purchase_returns`, `inventory_movements`, `product_cost_events` y `products`.
- No recibir `INSERT`, `UPDATE`, `DELETE`, `TRUNCATE`, `REFERENCES`, propiedad de tablas ni privilegios para alterar políticas, triggers o funciones.
- Ser propietario únicamente de la función de trigger de validación y, si se separan por razones técnicas, de sus auxiliares estrictamente internos.

La identidad de migración conserva la propiedad de tablas y la capacidad de crear/alterar políticas, índices, constraints y triggers. No se usa como propietario de la función en runtime.

## 4. Política RLS exclusiva del validador

En las siete tablas, diseñar una política SELECT dirigida exclusivamente al rol técnico que permita consultar **todas las sucursales del tenant confiable de la transacción**, nunca todos los tenants.

Condiciones:
1. El tenant se obtiene del contexto local de transacción establecido por la API confiable después de autenticar y autorizar la membresía.
2. La función compara el `business_id` de OLD/NEW y de cada fila afectada con ese tenant; ausencia, formato inválido o discrepancia produce error y aborta la transacción.
3. El predicado de política del validador limita por `business_id`; no incorpora `branch_id`, porque su finalidad interna es comprobar integridad transversal de sucursales.
4. La política no modifica las políticas del rol runtime. Una consulta directa de ese rol sigue limitada a las sucursales autorizadas.
5. La composición con políticas existentes debe resolverse expresamente: PostgreSQL combina políticas permisivas mediante OR y restrictivas mediante AND. No se debe asumir que agregar una política nueva produce por sí solo el alcance previsto.
6. Mantener RLS habilitado y forzado en las tablas tenant-scoped. El validador no es propietario ni tiene bypass, por lo que RLS debe seguir aplicándose.
7. No aceptar tenant ni sucursal como argumento libre de la función. Los valores se obtienen de la fila disparadora y del contexto confiable; se cotejan antes de cualquier lectura ampliada.

El contexto PostgreSQL no es una credencial criptográfica. Su confiabilidad depende de que solo la API autenticada pueda abrir conexiones runtime y establecer variables locales; los clientes web/Android no reciben conexión SQL. La API debe usar consultas parametrizadas y no permitir que datos del cliente establezcan o sustituyan el contexto.

## 5. Endurecimiento de la función

- Declarar explícitamente `SECURITY DEFINER`.
- Fijar un `search_path` cerrado: catálogo del sistema y esquema interno autorizado; `pg_temp` al final si se incluye. No incluir esquemas escribibles por roles no confiables.
- Calificar con esquema todos los objetos referenciados, incluso tablas, tipos, funciones y operadores cuando corresponda.
- No usar SQL dinámico, nombres de tabla/columna recibidos del cliente ni argumentos de tenant seleccionables por el invocador.
- No marcar la función `LEAKPROOF` ni paralela segura.
- No leer secretos, archivos, tablas de autenticación ni información comercial ajena al conjunto necesario para la integridad.
- No insertar, actualizar ni borrar filas; no recalcular proyecciones; no emitir efectos secundarios.
- No capturar y ocultar errores de permisos, RLS o contexto. Fallar cerrado con una excepción de integridad/seguridad que aborte la transacción.
- El trigger debe seguir siendo AFTER ROW, DEFERRABLE INITIALLY DEFERRED; la función solo consulta el estado final y retorna el valor requerido por el trigger.
- Revocar ejecución directa a PUBLIC y a roles runtime; el uso previsto es exclusivamente por el vínculo trigger creado por migración. No publicar una ruta RPC ni conceder EXECUTE como permiso comercial.
- La migración debe verificar propietario, configuración de función, ACL, políticas RLS y triggers desde catálogos PostgreSQL.

## 6. Separación de responsabilidades

| Actor | Responsabilidad | Prohibiciones |
|---|---|---|
| API/runtime autenticado | Establece contexto local de tenant/actor/sucursal; ejecuta servicio de dominio autorizado | No es propietario, no tiene BYPASSRLS, no modifica directamente ledgers |
| Servicio transaccional de dominio | Toma locks, valida reglas comerciales, escribe fuentes, movimientos, eventos y proyecciones en una transacción | No delega al trigger la autorización ni el cálculo de importes |
| `ng_integrity_validator` | Lee filas del tenant en todas sus sucursales para verificar consistencia al COMMIT | Sin login, sin DML, sin bypass, sin lectura de otro tenant |
| Rol de migración | Crea y altera objetos, políticas y triggers durante despliegue controlado | No disponible en runtime ni en clientes |
| Usuario comercial | Accede mediante API con permiso y alcance vigentes | No invoca función ni obtiene SELECT transversal |

## 7. Pruebas de seguridad bloqueantes

1. **Invoker limitado:** con runtime autorizado solo en sucursal A, confirmar que una consulta directa a datos de B permanece denegada.
2. **Validación transversal:** una modificación estructural de producto en A debe detectar historia en B del mismo tenant y rechazarla.
3. **Aislamiento tenant:** una fila o referencia de otro comercio nunca resulta visible al validador; una discrepancia de tenant produce error.
4. **RLS forzado:** confirmar `relrowsecurity` y `relforcerowsecurity` activos y que el rol propietario de la función no es propietario de las tablas ni tiene BYPASSRLS.
5. **Sin DML:** intentar que el validador ejecute INSERT/UPDATE/DELETE/TRUNCATE sobre cada tabla y comprobar denegación por privilegios.
6. **Sin invocación directa:** runtime no puede ejecutar la función como RPC/SELECT; solo el trigger asociado la activa.
7. **Contexto inválido:** tenant ausente, vacío, mal formado, revocado o distinto de OLD/NEW debe abortar sin ampliar visibilidad.
8. **Contexto entre transacciones:** reutilización del pool no conserva tenant, actor ni sucursal de una operación anterior.
9. **Search path:** objetos homónimos en esquemas no confiables y tablas temporales no alteran la resolución de objetos de la función.
10. **Políticas compuestas:** probar el resultado efectivo de políticas permisivas y restrictivas para runtime y validador; no basta inspeccionar una sola política.
11. **Atomicidad diferida:** si la validación falla al COMMIT, se revierten todos los cambios de la operación.
12. **Sin elevación lateral:** ejecutar simultáneamente operaciones de tenants distintos y sucursales distintas; no hay filtración de contexto, resultados ni bloqueos indebidos.
13. **Privilegios de migración:** runtime no puede crear, deshabilitar, reemplazar ni alterar triggers, funciones, políticas o roles.

## 8. Criterio de aprobación

El diseño de privilegios se considera cerrado documentalmente cuando:
- se apruebe el nombre físico y la propiedad del rol técnico;
- se defina el predicado RLS tenant-only para ese rol y se concilie con la composición real de políticas;
- se cotejen grants mínimos y ACL de la función;
- el algoritmo se mantenga estrictamente de solo lectura;
- se conviertan las pruebas anteriores en scripts SQL reproducibles y se ejecuten con roles PostgreSQL reales;
- una revisión independiente confirme que no hay bypass, DML ni acceso cross-tenant.

Hasta entonces, la decisión es una arquitectura propuesta, no un control implementado. No se genera DDL, no se crean roles, no se cambian políticas y M06 permanece bloqueado.

## 9. Referencias técnicas

- PostgreSQL, Row Security Policies: https://www.postgresql.org/docs/current/ddl-rowsecurity.html
- PostgreSQL, CREATE FUNCTION y seguridad de SECURITY DEFINER: https://www.postgresql.org/docs/current/sql-createfunction.html
- PostgreSQL, Trigger Behavior y rol de ejecución: https://www.postgresql.org/docs/current/trigger-definition.html
- PostgreSQL, CREATE TRIGGER y diferibilidad: https://www.postgresql.org/docs/current/sql-createtrigger.html
- PostgreSQL, SET y alcance transaccional de SET LOCAL: https://www.postgresql.org/docs/current/sql-set.html
- PostgreSQL, parámetros personalizados de dos partes: https://www.postgresql.org/docs/current/runtime-config-custom.html

## 10. Límite de confianza del contexto GUC y harness de pruebas

El uso de `SET LOCAL` resuelve el aislamiento temporal del contexto en conexiones reutilizadas, pero **no convierte una GUC personalizada en una credencial ni en una frontera de seguridad frente a SQL arbitrario**. Un rol PostgreSQL que puede ejecutar sentencias puede cambiar `app.business_id` (o el nombre de GUC que se adopte) y hacer que una política basada en esa variable evalúe otro tenant.

El modelo de contexto descrito aquí es válido únicamente bajo el supuesto explícito de que:
- web/Android no reciben credenciales PostgreSQL ni conexión SQL directa;
- solo la API autenticada abre conexiones runtime y establece el contexto después de resolver membresía, tenant, permisos y sucursal desde fuentes autoritativas;
- no hay endpoint SQL arbitrario ni inyección SQL;
- las credenciales runtime están protegidas, rotadas y auditadas.

Esto protege contra omisiones de filtros en consultas normales, pero no contra un runtime comprometido o con capacidad de emitir SQL arbitrario. Si el modelo de amenaza exige resistir ese escenario, no se aprobará la política basada solo en GUC: deberá diseñarse un contexto autenticado criptográficamente o un esquema de roles/credenciales por tenant y probarse antes del DDL.

Se incorpora un harness sintético en `tests/postgresql/rls_integrity_harness/`. Incluye una demostración deliberada de suplantación de GUC; el resultado de esa demostración es un límite conocido, no una prueba aprobada. Los scripts todavía no fueron ejecutados. La fixture no sustituye pruebas con las siete tablas físicas ni habilita M06.
