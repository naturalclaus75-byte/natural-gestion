# Contrato del verificador de contexto HMAC para RLS — pre-DDL

**Fecha:** 21/12/2026  
**Estado:** contrato lógico/técnico candidato para prototipo aislado. No contiene DDL ejecutable ni habilita migraciones o M06.

## 1. Propósito y alcance de seguridad

Definir el contrato mínimo entre API y PostgreSQL para que una GUC modificable no se convierta en fuente de autoridad. PostgreSQL solo confiará en tenant, actor, membresía y sucursal después de verificar un MAC válido y la vinculación del sobre a la conexión/transacción actual.

La garantía buscada cubre SQL arbitrario bajo el rol runtime común cuando el proceso/host API y el plano administrativo de PostgreSQL no están comprometidos. No protege frente a un administrador/host DB que pueda leer la clave compartida, ni frente a un compromiso completo de API que pueda emitir contextos legítimos falsos.

RLS garantiza aislamiento de filas por tenant/sucursal; no convierte una inyección SQL dentro de una transacción autorizada en una operación limitada a los permisos de negocio del usuario. La API sigue siendo responsable de autorización funcional y validación de dominio.

## 2. Secuencia obligatoria API–DB

1. La API valida la sesión externa, emisor, audiencia, firma, expiración y estado.
2. La API resuelve identidad, membresía activa, tenant, permiso y sucursal desde fuentes autoritativas. Ningún claim de tenant recibido del cliente se acepta sin resolverlo.
3. La API inicia una transacción PostgreSQL en una conexión fijada hasta COMMIT/ROLLBACK.
4. Dentro de esa transacción, obtiene pg_backend_pid() y el ID de transacción actual mediante la función compatible con la versión PostgreSQL elegida (candidata: pg_current_xact_id()). Se comprueba que el ID está asignado y permanece estable durante la transacción.
5. La API genera un payload versionado y canónico, limitado en tamaño, con los claims del apartado 3.
6. La API calcula HMAC-SHA-256 sobre un dominio de separación fijo más los bytes exactos del payload. La serialización y el algoritmo quedan fijados en una especificación de wire format versionada antes del prototipo.
7. La API establece payload y MAC en una GUC local a la transacción. No incluye secretos de firma; el sobre completo se trata como dato sensible tipo bearer y no se registra.
8. Las policies invocan el verificador. El verificador valida formato, MAC, key id, tiempo, PID, transaction ID, audiencia, emisor y estado de membresía/revocación.
9. Si todas las verificaciones son correctas, devuelve contexto tipado. Cualquier ausencia, error, expiración, inconsistencia, revocación o fallo de clave aborta la operación con denegación.
10. Al cerrar la transacción, la GUC local deja de estar disponible. Un retry abre una nueva transacción y requiere emitir un nuevo sobre.

## 3. Claims mínimos candidatos

| Claim | Tipo lógico | Condición |
|---|---|---|
| v | entero | Versión del wire format; desconocida = rechazo |
| iss | identificador | Emisor interno esperado |
| aud | identificador | Servicio/cluster DB destino exacto |
| kid | identificador opaco | Clave activa; validado antes y después del MAC |
| business_id | UUID | Tenant resuelto por API |
| actor_type | enum cerrado | Persona, servicio u otro principal tipado permitido |
| actor_id | UUID/ID tipado | Principal efectivo autenticado |
| membership_id | UUID | Membresía que vincula actor y tenant |
| membership_version | entero | Versión autoritativa de autorización |
| branch_scope | conjunto canónico de UUID o scope explícito | Sucursales autorizadas; no usar lista vacía como wildcard |
| purpose | enum cerrado | API interactiva, worker o tarea específica |
| iat, exp | instante | Emisión y vencimiento; ventana corta definida por medición |
| jti | identificador aleatorio | Correlación/revocación |
| request_id | UUID | Correlación de solicitud |
| backend_pid | entero | Valor devuelto por PostgreSQL en esta transacción |
| transaction_id | identificador xid de versión objetivo | Valor devuelto por PostgreSQL en esta transacción |

No se incluyen secretos, contraseñas, datos personales ni permisos extensos si pueden consultarse desde fuentes autoritativas. Los claims de sucursal se codifican de forma determinista; un scope global se expresa con un valor explícito y nunca por lista vacía o NULL.

## 4. Interfaz lógica del verificador

Nombre conceptual: app_private.current_verified_context().

Contrato de salida:
- business_id
- actor_type
- actor_id
- membership_id
- membership_version
- branch_scope
- purpose
- request_id

Reglas:
- La interfaz no recibe business_id, actor, branch_id, key_id ni permisos como argumentos independientes confiables. Lee un solo sobre local de transacción.
- No devuelve la clave, el MAC esperado, datos del registro de claves ni material de firma.
- No firma, no modifica tablas, no emite tokens y no realiza efectos secundarios.
- No devuelve NULL para representar falta de contexto; el error de verificación aborta la consulta.
- La policy debe consumir el contexto una vez por sentencia cuando sea posible, no recalcularlo por cada fila. La forma concreta se valida con EXPLAIN y pruebas de RLS en el prototipo.
- La volatilidad SQL se decidirá después de evaluar el uso de reloj, lecturas de estado y snapshot. No marcar IMMUTABLE una función que depende de GUC, tiempo, claves o estado de membresía.
- El formato de retorno será un tipo compuesto cerrado o campos tipados equivalentes; no usar JSON libre como contrato final de policy.

## 5. Privilegios y separación de responsabilidades

### Roles lógicos candidatos

| Rol | Login | Capacidades previstas |
|---|---|---|
| ng_runtime | Sí | Acceso normal a tablas mediante RLS; EXECUTE únicamente sobre el verificador y funciones de negocio aprobadas |
| ng_rls_verifier_owner | No | Propietario de la función verificadora; SELECT mínimo sobre registro de claves y estado de revocación/membresía |
| ng_rls_key_admin | No o acceso administrativo muy restringido | Alta, rotación, activación y revocación de claves; no se usa desde runtime |
| ng_migrator | Sí, solo pipeline | Migraciones DDL; credencial no disponible en runtime |
| ng_platform_ops | Separado | Operaciones globales de plataforma documentadas y auditadas; no es una vía genérica de acceso tenant |

Los nombres son etiquetas de diseño, no roles PostgreSQL creados.

### Controles del verificador

- ng_rls_verifier_owner será NOLOGIN, no superusuario, sin BYPASSRLS, no dueño de tablas comerciales y sin membresía heredable desde runtime.
- La función será SECURITY DEFINER solo si se necesita para leer el registro privado de claves; su propietario tendrá únicamente SELECT sobre las estructuras mínimas requeridas y EXECUTE sobre la función criptográfica.
- search_path fijo y mínimo; todas las referencias a tablas y funciones calificadas por esquema. No depender de public, objetos temporales ni resolución implícita.
- Sin SQL dinámico, DDL, DML, acceso a archivos, extensiones dinámicas ni parámetros que permitan escoger objetos.
- Revocar EXECUTE de PUBLIC y concederlo explícitamente a runtime y a los principals técnicos que lo necesiten.
- Runtime no tendrá privilegios sobre tablas/esquemas de claves, no podrá alterar funciones, cambiar propietarios, crear objetos en esquemas confiables ni asumir roles administrativos.
- Revisar privilegios heredados, PUBLIC, default privileges, CREATE en esquemas, TEMP, SET ROLE y funciones indirectas; no basta con revisar GRANT explícitos sobre la tabla.
- La función debe devolver error uniforme y seguro; no filtrar si un key id existe, qué clave falló ni el MAC esperado.
- La comparación entre MAC calculado y recibido debe ser de tiempo constante y de longitud fija. No se asumirá que la igualdad ordinaria de bytea, operadores SQL o una comparación PL/pgSQL son constant-time.
- pgcrypto expone el cálculo HMAC, no una primitiva documentada de verificación con comparación constant-time. El prototipo debe identificar y revisar una primitiva de comparación segura soportada por el proveedor; si requiere una extensión externa, se audita y se prueba. No escribir un comparador criptográfico casero en PL/pgSQL.
- La documentación oficial de PostgreSQL también advierte que la implementación de pgcrypto no resiste ataques de canal lateral. Por ello, agregar un comparador constant-time no basta para aprobar B1: debe revisarse específicamente el recorrido HMAC, sus bibliotecas y sus canales de observación bajo el modelo de amenaza. No asumir que la advertencia se limita a la comparación ni que HMAC queda automáticamente comprometido; tratar la idoneidad de la ruta concreta como un gate independiente. Referencia: https://www.postgresql.org/docs/current/pgcrypto.html, sección F.26.8.3.
- Si no existe una comparación constant-time mantenida y permitida por el proveedor, B1 no supera el gate y debe evaluarse B2 o C.

## 6. Registro de claves y revocación

Modelo lógico mínimo, pendiente de diccionario físico:
- kid: identificador único, no secreto.
- key_material: clave HMAC, nunca legible por runtime.
- status: preparada, activa, retirada o revocada.
- valid_from, valid_until: vigencia temporal.
- created_at, activated_at, retired_at: trazabilidad.
- key_version o secuencia de rotación.

El verificador solo acepta claves activas dentro de vigencia. La API firma con una clave activa. Durante rotación, se admite solapamiento acotado entre clave anterior y nueva; la anterior se retira cuando expiran los sobres válidos. Una revocación de emergencia debe bloquear el key id inmediatamente.

El estado de membresía debe poder comprobarse sin conceder acceso general al dominio de identidad. Se evaluará una proyección mínima de estado/versionado, consultable por el verificador con SELECT restringido, o una política equivalente de lectura mínima. El rol runtime no podrá alterar ni revocar membresías a través de esta estructura.

La copia DB de la clave HMAC hace que administradores/host de DB formen parte de la base de confianza. Si no se acepta ese límite, descartar B1 y no ocultar el riesgo bajo cifrado en reposo.

## 7. Vinculación transaccional y pool

- El token incluye backend PID y transaction ID obtenidos de PostgreSQL después de BEGIN.
- El verificador compara esos campos con los valores actuales del backend/tx. Un token capturado de otra conexión o transacción falla.
- Probar transaction pooling: la conexión debe permanecer asignada durante toda la transacción y el token se establece después de iniciar la transacción.
- No reutilizar token después de COMMIT, ROLLBACK, retry, timeout, cancelación o reconexión.
- Probar savepoints, rollback parcial y transacciones largas; un savepoint no debe cambiar la identidad de la transacción principal.
- Las tareas worker emiten sobres con purpose/audience propios y tenant acotado; nunca aceptan un tenant arbitrario desde payload de cola.
- El contexto no se almacena como GUC de sesión persistente.

## 8. Integridad de sucursal y políticas

- El verificador devuelve el scope firmado, no toma sucursal de una segunda GUC no autenticada.
- Para filas tenant-level sin branch_id, la policy valida tenant y la regla de acceso de esa entidad.
- Para filas branch-level, branch_id debe pertenecer al scope firmado.
- Una lista vacía no significa todas las sucursales; el wildcard se representa mediante un claim explícito que solo API puede emitir tras validar all_branches.
- Las operaciones origen/destino (transferencias) deben comprobar ambos alcances y conservar validación de dominio.
- RLS no reemplaza FK compuestas tenant-safe, CHECK, reglas transaccionales ni permisos atómicos de negocio.

## 9. Pruebas de aceptación específicas

| ID | Ataque/condición | Resultado requerido |
|---|---|---|
| H01 | GUC tenant/actor/branch modificadas sin cambiar MAC | El contexto no cambia; rechazo o se mantiene el contexto autenticado |
| H02 | Alterar payload, MAC o kid | Denegación |
| H03 | Token de otro tenant capturado en otra conexión | Denegación por PID |
| H04 | Token de otra transacción en mismo backend | Denegación por transaction ID |
| H05 | Token A de misma transacción alterado para B | Denegación por MAC |
| H06 | Token vencido, emisor/audiencia incorrectos | Denegación |
| H07 | Membresía revocada o versión antigua | Denegación |
| H08 | Clave retirada/revocada | Denegación |
| H09 | SELECT directo a tabla de claves desde runtime | Permission denied |
| H10 | Intento de UPDATE/INSERT/DELETE de claves desde runtime | Permission denied |
| H11 | Runtime invoca verificador con datos elegidos | Solo puede validar un sobre válido; nunca obtiene clave ni firma |
| H12 | Invocar funciones homónimas/objetos temporales/search_path manipulado | Sin desvío de resolución |
| H13 | Reutilización de conexión después de COMMIT/ROLLBACK | Sin contexto residual |
| H14 | Contexto de worker usado como API o viceversa | Denegación por purpose/audience |
| H15 | Acceso a sucursal no incluida en scope | Denegación |
| H16 | Filas de tenant A consultadas con UUID conocidos de B | Cero filas visibles / operación denegada |
| H17 | Falta GUC, parseo inválido, error de clave o NULL | Fail-closed |
| H18 | Intento de usar verificador para DML o acceso lateral | Denegación; función sin efectos secundarios |

Las pruebas deben ejecutarse con dos o más tenants, RLS habilitado y forzado, roles reales, sin BYPASSRLS, sin propiedad de tablas por runtime, datos representativos y conexión/pool equivalentes al diseño final.

## 10. Criterios para descartar B1

B1 se descarta si ocurre cualquiera de estos casos:
- el proveedor no soporta una versión compatible de pgcrypto;
- el secreto DB no puede aislarse de runtime mediante ACL verificables;
- la función verificadora necesita privilegios globales/BYPASSRLS excesivos;
- no puede vincularse de forma confiable a backend y transacción con el pool previsto;
- el modelo de amenaza no acepta que administradores/host DB puedan acceder a la clave compartida;
- pruebas negativas muestran lectura indirecta de clave, falsificación, replay cross-tenant o escape de función;
- no se puede disponer de comparación MAC constant-time mantenida, revisable y permitida por el proveedor;
- no se puede demostrar, mediante revisión técnica específica, que la ruta HMAC elegida ofrece propiedades temporales aceptables para el modelo de amenaza, considerando la advertencia de canal lateral de pgcrypto;
- el costo de verificación por sentencia resulta inaceptable y no puede optimizarse sin debilitar el control.

Si B1 se descarta, no se degrada automáticamente a GUC simple: se evalúa B2 con extensión asimétrica aceptable o C, y se mantiene bloqueado M06.

## 11. Decisiones que este contrato no toma

No elige proveedor de PostgreSQL, proveedor de identidad, algoritmo definitivo, extensión externa, ubicación/custodia de secretos, región, infraestructura ni estrategia final de roles por tenant. Tampoco aprueba DDL, migraciones, políticas ejecutables o despliegue. Todos esos puntos requieren evidencia y aprobación separada.
