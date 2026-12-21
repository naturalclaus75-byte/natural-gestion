# Auditoría estática de pg_ecdsa_verify y diseño de fixture C — 21/12/2026

**Estado:** inspección estática de fuentes públicas y diseño de pruebas. No es auditoría criptográfica independiente, compilación, ejecución de pruebas, instalación de extensión, DDL ni aprobación M06.

## 1. Dictamen ejecutivo

1. `pg_ecdsa_verify` 1.2.4 es un candidato técnicamente más actualizado que lo descrito en la evaluación preliminar anterior: el código actual incorpora `pgrx 0.16`, tiene `pg18` como feature predeterminada y el repositorio registra un commit explícito de actualización a PostgreSQL 18.
2. **No se aprueba para producción ni para proteger RLS todavía.** La inspección estática encontró validación insuficiente de longitudes en la frontera SQL/Rust, rutas de `panic!` para parámetros no admitidos, dependencia de una implementación ECDSA propia basada en `num-bigint`, y una brecha entre la compatibilidad declarada y la versión ejercitada por CI.
3. El proyecto separa la verificación de la firma privada, lo cual es positivo: la extensión no necesita poseer la clave privada. Sin embargo, la afirmación del README de que la verificación es inherentemente segura frente a canales laterales no equivale a una evaluación independiente del código.
4. La fixture C debe comenzar por la frontera tenant-only con identidades PostgreSQL independientes y pools segregados. Debe incluir pruebas de contaminación, SET ROLE, revocación y privilegios. Esta fixture no puede declarar resuelto el aislamiento de sucursal.
5. Ninguna alternativa B2 o C queda aprobada. M06 continúa bloqueado.

## 2. Evidencia de versión y mantenimiento

Repositorio inspeccionado: https://github.com/joelonsql/pg_ecdsa_verify

- `Cargo.toml` actual: versión 1.2.4; dependencia `pgrx = 0.16); features `pg13` a `pg18); `pg18` es la feature predeterminada.
- Commit de actualización explícita a PostgreSQL 18: `6cca981b2019192945613096eebd89f62c0c5b23`, fechado 14/10/2025.
- El workflow actual `.github/workflows/test.yml` sigue configurado con `PG_VER=17` y ejecuta `cargo test --features "pg17" --no-default-features`. Por tanto, la fuente declara PG18, pero el workflow inspeccionado no demuestra que PG18 se compile/pruebe en CI.
- La publicación 1.2.4 en crates.io/docs.rs figura fechada 30/09/2025. Docs.rs indica que no pudo construir la documentación de esa versión. Esto no prueba que falle la compilación local ni que el binario sea defectuoso; sí deja pendiente reproducir el build con toolchain fijada.
- La extensión requiere compilación Rust/pgrx e instalación nativa. No se ha confirmado que el proveedor PostgreSQL que se elija permita instalar extensiones propias.
- No se encontró evidencia verificable de auditoría criptográfica externa, SLA de seguridad, política formal de divulgación, soporte comercial o matriz de binarios firmados para proveedores.

**Conclusión de mantenimiento:** hay actividad y actualización a PG18, pero la cobertura real de CI y el soporte operativo del proveedor no están cerrados.

## 3. Hallazgos de código — extensión PostgreSQL

Archivos inspeccionados: `Cargo.toml`, `src/lib.rs`, `README.md`, `pg_ecdsa_verify.control`, workflow CI.

### 3.1 Parsing de clave y firma sin validación explícita de longitud

En `src/lib.rs`, la función `ecdsa_verify` toma:

- `signature[..32]` como componente r;
- `signature[32..]` como componente s;
- `public_key[..32]` como coordenada x;
- `public_key[32..]` como coordenada y.

No hay comprobación previa explícita de que firma y clave pública tengan exactamente 64 bytes.

Consecuencias que deben probarse y corregirse antes de adoptar:
- Entradas menores que los límites pueden alcanzar una operación de slicing fuera de rango y provocar la ruta de pánico.
- Entradas mayores pueden aceptar bytes sobrantes de forma asimétrica: para la firma, el componente s puede incorporar más de 32 bytes; para la clave pública, los bytes posteriores a los primeros 64 no se usan.
- El contrato binario queda ambiguo y no falla de forma controlada ante formatos no canónicos.

**Gate requerido:** validar longitud exacta antes de cualquier slicing; rechazar longitudes incorrectas con error SQL controlado/fail-closed; probar longitudes 0, 1, 31, 32, 33, 63, 64, 65 y límites máximos acordados para ambos argumentos.

### 3.2 Parámetros de curva/hash no admitidos usan panic

La selección de curva acepta `secp256r1` y `secp256k1`; el hash acepta `sha256`. Los valores restantes llegan a `panic!`.

**Gate requerido:** sustituir la ruta de pánico por error controlado o resultado de rechazo definido; comprobar que una llamada inválida no deja la sesión en un estado inesperado ni afecta otras solicitudes del pool.

### 3.3 Implementación criptográfica subyacente

La extensión depende de `ecdsa_verify` 1.1.x, crate del mismo autor. La fuente inspeccionada implementa operaciones de curva elíptica y ECDSA mediante aritmética `BigInt` (`num-bigint`) y coordenadas Jacobianas, en vez de delegar la verificación a una biblioteca criptográfica ampliamente auditada como componente central.

Aspectos positivos observados:
- valida que la clave pública esté en la curva;
- valida rangos de r y s;
- rechaza inversos modulares inexistentes;
- no necesita claves privadas dentro de PostgreSQL.

Brechas:
- el código criptográfico propio requiere revisión especializada de corrección matemática, parsing, casos límite y robustez;
- no se identificó en los archivos inspeccionados una revisión independiente del algoritmo;
- el README del crate remite a una implementación Python StarkBank como base histórica, lo que no sustituye pruebas de conformidad contra vectores oficiales;
- la aritmética de tiempo variable opera sobre valores públicos de verificación; no se identificó una clave privada en DB que deba protegerse de ese canal. Aun así, no debe afirmarse resistencia general a canales laterales sin análisis y alcance precisos.

**Gate requerido:** comparación diferencial contra una biblioteca de referencia independiente y vectores de prueba oficiales para ambas curvas; fuzzing del parser y del verificador; revisión criptográfica independiente antes de cualquier uso como frontera de autorización.

### 3.4 Pruebas existentes y cobertura CI

El crate `ecdsa_verify` incorpora una suite opcional `advanced-tests` con generación de claves reales, bit-flips y casos de mensajes de distinto tamaño. El README indica que debe invocarse explícitamente con `cargo test --features advanced-tests`. El workflow del crate inspeccionado ejecuta solamente `cargo test`, sin esa feature. Por lo tanto, la suite avanzada no queda demostrada como parte del CI ordinario.

El workflow de la extensión ejecuta pruebas con PostgreSQL 17. El código fuente contiene pruebas positivas y negativas básicas, pero la inspección no encontró pruebas específicas para longitudes de clave/firma malformadas, parámetros no admitidos, entradas excesivas, fallos de parsing o aislamiento/ACL RLS.

**Gate requerido:** incorporar las pruebas avanzadas a CI; añadir pruebas de límites, entradas adversarias y regresión; crear matriz de CI que incluya PG18 si se mantiene esa versión declarada.

### 3.5 Instalación y privilegios

El archivo `pg_ecdsa_verify.control` declara `superuser = true`. La extensión requiere, por tanto, un proceso de instalación privilegiado. Esto no significa por sí mismo que cada invocación de la función se ejecute como superusuario: esa propiedad debe comprobarse con introspección PostgreSQL y grants efectivos. No se debe conceder EXECUTE al runtime hasta revisar owner, SECURITY INVOKER/DEFINER, search_path, schema, ACL y comportamiento real.

**Gate requerido:** instalación solo por rol administrativo; función con privilegio mínimo; EXECUTE concedido solo a la función/rol verificador que corresponda; runtime no puede alterar extensión, schema, función, owner ni objetos de soporte.

## 4. Diseño de fixture C — tenant-only

### 4.1 Objetivo acotado

Demostrar que una conexión autenticada como tenant A no puede consultar ni operar sobre tenant B mediante SQL arbitrario, incluso con UUID conocido, GUC manipulada o reutilización intensiva del pool.

La fixture es independiente de la baseline histórica GUC y no la reemplaza.

### 4.2 Roles y objetos conceptuales

- Rol administrativo de instalación/fixture: crea roles, tablas, policies y grants; nunca se usa para ejecutar casos de runtime.
- Rol owner NOLOGIN para tablas y objetos de dominio; no es miembro de roles tenant.
- Login PostgreSQL independiente por tenant ficticio (A y B), sin membresías cruzadas ni capacidad de crear roles.
- Roles tenant sin SUPERUSER, BYPASSRLS, CREATEDB, CREATEROLE, REPLICATION ni ownership.
- Tablas sintéticas con `tenant_id`, `branch_id`, PK y filas canario de A/B.
- RLS habilitado y FORCED donde corresponda; grants mínimos y sin TRUNCATE, REFERENCES ni DDL.
- Identidad de policy basada en el principal autenticado estable (evaluar `session_user` y un mapeo protegido), no en GUC libre ni en `current_user` susceptible a cambios de rol/SECURITY DEFINER.
- Pool de prueba separado por credencial autenticada; el pool no puede cambiar de tenant sin cerrar/reabrir una conexión bajo la identidad correcta.

No se define todavía SQL ejecutable porque falta confirmar proveedor, estrategia de autenticación/pooling y alcance final de sucursal.

### 4.3 Secuencia de pruebas C

1. Crear dos tenants sintéticos y al menos dos sucursales por tenant.
2. Conectar como A y comprobar lectura/escritura permitida únicamente sobre A.
3. Repetir con B.
4. Intentar acceso cruzado con UUID conocido, JOIN, subconsulta, CTE, vistas, funciones y consultas preparadas.
5. Intentar `SET ROLE`, `RESET ROLE`, `SET SESSION AUTHORIZATION`, membresías heredadas y llamadas a funciones privilegiadas.
6. Manipular GUCs de tenant y sucursal antes y durante la transacción.
7. Alternar cientos de solicitudes A/B en el pool, incluyendo rollback, error, cancelación, timeout, prepared statements y reconexión.
8. Revocar la credencial de A mientras hay sesiones abiertas; medir cuándo deja de permitir nuevas operaciones y cuándo se invalidan sesiones ya establecidas.
9. Comprobar que tenant suspendido por autoridad contractual independiente no puede seguir operando con una conexión/pool ya abierto.
10. Verificar que logs/auditoría permiten identificar principal, tenant, conexión y resultado sin registrar credenciales.

### 4.4 Matriz de aceptación C

| ID | Ataque/condición | Resultado obligatorio |
|---|---|---|
| C-A | A lee filas A | Permitido |
| C-B | A consulta B por UUID conocido | Cero filas o denegación |
| C-C | A inserta/modifica fila con tenant_id B | Denegado |
| C-D | A ejecuta SET ROLE hacia B | Denegado |
| C-E | A intenta SESSION AUTHORIZATION hacia B | Denegado |
| C-F | A altera GUC tenant | No cambia identidad ni acceso |
| C-G | A alterna con B en pool | Ninguna conexión A se entrega a B |
| C-H | Error/rollback/cancelación/prepared statement | Sin contaminación de sesión |
| C-I | Revocación de A | Nuevas conexiones denegadas; sesiones existentes dentro del SLA |
| C-J | Rol tenant intenta DDL/GRANT/ownership/BYPASSRLS | Denegado |
| C-K | Rol tenant intenta TRUNCATE/REFERENCES | Denegado salvo autorización futura expresa |
| C-L | Worker A intenta operar como B | Denegado |
| C-M | Tenant suspendido conserva conexión | Nuevas operaciones denegadas |
| C-N | GUC branch se falsifica dentro de A | No debe ampliar el scope; si lo amplía, C tenant-only no pasa el requisito integral |

### 4.5 Límite no resuelto: sucursales

Un login por tenant separa comercios, pero normalmente conserva acceso a todas las sucursales de ese comercio. Por eso C-A…C-M solo pueden acreditar aislamiento tenant. C-N debe ejecutarse como prueba negativa obligatoria y no puede marcarse PASS por el hecho de que A no acceda a B.

Opciones de diseño que permanecen abiertas:
- principal por tenant + principal/credencial por sucursal o conjunto de sucursales, con pools segregados;
- principal por tenant más un contexto de sucursal autenticado por mecanismo distinto de GUC libre;
- relajar explícitamente el requisito de aislamiento de sucursal frente a SQL arbitrario, lo que sería un cambio de threat model y requiere aprobación expresa.

No elegir una opción sin medir cardinalidad de sucursales, usuarios con permisos múltiples, transferencias, consolidación y costos de conexiones.

## 5. Próximos gates

1. Confirmar proveedor PostgreSQL, versión y posibilidad de instalar extensiones propias.
2. Obtener una revisión criptográfica independiente de `pg_ecdsa_verify` y su crate subyacente, o descartar B2-ECDSA.
3. Reproducir compilación y pruebas de extensión en PG18 y en la versión real del proveedor; no basta con el workflow PG17.
4. Corregir y probar parsing/errores antes de cualquier prototipo de autorización.
5. Implementar fixture C tenant-only en entorno PostgreSQL descartable con roles reales.
6. Mantener un gate separado para sucursal; C tenant-only no satisface el threat model completo.
7. Comparar operación, costo de credenciales, pool, workers, informes consolidados, revocación y restauración.
8. Emitir ADR y obtener revisión de seguridad antes de DDL productivo/M06.

## 6. Fuentes inspeccionadas

- Código extensión: https://github.com/joelonsql/pg_ecdsa_verify (commit `6cca981b2019192945613096eebd89f62c0c5b23`).
- Código crate subyacente: https://github.com/joelonsql/ecdsa_verify (commit `00ea97c28b6e7e77bc72ac6448b4a3ceb44a5832`).
- Paquete 1.2.4 y metadatos: https://docs.rs/crate/pg_ecdsa_verify/1.2.4
- Cargo.toml publicado: https://docs.rs/crate/pg_ecdsa_verify/latest/source/Cargo.toml.orig
- pgrx: https://github.com/pgcentralfoundation/pgrx

La inspección de repositorios fue estática y limitada a los archivos indicados. No se ejecutó código, no se construyó la extensión, no se instaló PostgreSQL y no se realizó auditoría criptográfica independiente.


## 7. Diseño preliminar de C con aislamiento de sucursal

La matriz RLS vigente clasifica filas T como tenant-scoped y filas B como tenant + sucursal; también indica que la API valida el alcance de sucursal. Esa formulación funcional no basta para el threat model reforzado: si el atacante puede ejecutar SQL arbitrario bajo una sesión DB que ve todas las sucursales del tenant, puede omitir filtros de API o falsificar una GUC de sucursal.

### 7.1 Variante C1 a evaluar: principal autenticado por tenant y sucursal

- Cada principal/login PostgreSQL representa un par fijo `(business_id, branch_id)`; no representa una lista mutable de sucursales.
- La policy obtiene ambos valores desde una relación protegida que mapea el principal autenticado (`session_user`) al tenant y a una sucursal, no desde GUC libre.
- La conexión no pertenece a roles de otras sucursales y no puede asumirlos con `SET ROLE`.
- El pool se particiona por tenant, sucursal y versión de credencial. Nunca se recicla una sesión de A/branch-1 para A/branch-2.
- Las filas T compartidas (por ejemplo, catálogo y fichas comunes) pueden quedar visibles a todas las identidades de sucursal del mismo tenant según grants/policies; las filas B quedan restringidas a la sucursal fijada en la identidad.
- La API primero verifica la membresía del usuario y su alcance autorizado. Solo entonces selecciona la credencial DB correspondiente a la sucursal solicitada; el identificador de sucursal del cliente no selecciona por sí mismo una credencial.
- Roles branch no son owners, superusers ni BYPASSRLS y no pueden crear roles, grants, funciones, extensiones ni modificar el mapeo.

Esta variante es la única extensión directa de C que merece un prototipo para probar aislamiento sucursal frente a SQL arbitrario dentro de una sesión branch-scoped. No está aprobada y requiere prueba de compatibilidad con el proveedor/pooler.

### 7.2 Costos y limitaciones de C1

1. Cardinalidad de identidades: el número de logins puede crecer con la cantidad de sucursales activas. Debe medirse catálogo de roles, rotación, límites de conexiones, autenticación y costo de operación.
2. Pooling: el pooler debe preservar la identidad PostgreSQL real y no multiplexar sesiones entre principals. Un pool transaccional que autentique con un único usuario común no conserva esta propiedad.
3. Usuarios multi-sucursal: la API debe elegir una sucursal por operación y abrir/obtener el pool exacto. No debe dar al login una membresía a todos los roles de sucursal permitidos, porque SQL arbitrario podría cambiar a cualquiera de ellos.
4. Informes consolidados: no se debe crear un rol runtime de lectura de todas las sucursales. Una alternativa es consultar cada sucursal mediante su identidad separada y agregar resultados en API. Deben definirse corte temporal, consistencia, paginación, orden, tratamiento de errores parciales y evidencia de las sucursales incluidas.
5. Transferencias entre sucursales: requieren autorización del origen y destino y una operación coordinada. Un login de una sucursal no debe obtener acceso general a la otra. Se debe diseñar un flujo acotado (por ejemplo, operación de dominio/worker con autorización explícita de ambas sucursales, idempotencia, auditoría y compensación) y demostrar que no se convierte en una función de lectura/escritura arbitraria. No se aprueba todavía un rol global para resolverlo.
6. Datos compartidos T: su visibilidad a nivel tenant no debe permitir inferir ni consultar filas B de sucursales ajenas; las vistas, funciones y agregados deben conservar el scope branch.

### 7.3 Alternativas y descarte provisional

| Variante | Resiste SQL arbitrario de una sesión de sucursal | Dictamen |
|---|---|---|
| C0: un login por tenant con acceso a todas sus sucursales | No | Insuficiente para el requisito actual |
| C1: login por tenant+sucursal, sin membresías cruzadas | Potencialmente sí, sujeto a policies/grants/pool | Candidato a fixture |
| C2: login tenant + GUC branch libre | No | Descartado |
| C3: login tenant + branch filter solo en API | No | No equivalente; requeriría relajar threat model |
| C4: login tenant miembro de varios roles branch | No frente a SQL arbitrario, porque puede cambiar de rol | Descartado |
| C5: contexto branch firmado verificado en DB | Potencialmente sí | Reintroduce B2; depende de verificador soportado |

### 7.4 Pruebas adicionales C-O…C-W

- C-O: branch-A1 intenta consultar por UUID una fila B de branch-A2; denegado.
- C-P: branch-A1 falsifica cualquier GUC/variable de sucursal; no cambia el mapeo de `session_user`.
- C-Q: branch-A1 intenta `SET ROLE` o membresía heredada a branch-A2; denegado.
- C-R: una solicitud del usuario con acceso a A1 y A2 alterna sucursales; cada operación usa el principal correcto y no comparte sesión.
- C-S: pool alterna A1, A2 y B1 bajo carga; no hay contaminación ni entrega cruzada.
- C-T: informe consolidado fan-out lee únicamente sucursales autorizadas, registra el corte de cada fuente y no expone filas fuera de alcance.
- C-U: worker de transferencia verifica autoridad de origen y destino; no puede consultar arbitrariamente otras sucursales.
- C-V: operación de transferencia duplicada/reintentada no duplica movimientos ni rompe la compensación.
- C-W: revocación de una sucursal elimina acceso a nuevas conexiones y controla sesiones ya abiertas dentro del SLA.

### 7.5 Criterio de salida

C1 solo puede pasar a la siguiente etapa si:
- el proveedor permite credenciales PostgreSQL distintas y el pooler mantiene `session_user`;
- no existe rol común con capacidad de asumir los principales branch;
- la policy/ACL limita filas B a la sucursal mapeada;
- C-O…C-S y C-W se ejecutan con PostgreSQL real y fallan cerrados;
- informes consolidados y transferencias tienen diseños acotados y pruebas propias;
- no se usa el principal de worker/consolidación como credencial del runtime ordinario.

Hasta entonces, C1 es hipótesis de diseño, no mecanismo aprobado.


## 8. Revisión posterior: C1 tenant+sucursal queda superada por C1b

La revisión de las 202 entidades y de la matriz RLS mostró que C1 (un login compartido por tenant+sucursal) no distingue usuarios de la misma sucursal con permisos diferentes. Por lo tanto, C1 no puede aprobarse como solución completa frente a SQL arbitrario bajo el threat model reforzado.

La alternativa documental siguiente es C1b: principal fijo por `(business_id, membership_id, branch_id)`, mapeado desde `session_user` a una relación protegida. Cada policy deberá verificar membresía activa, permiso de acción y scope de sucursal; las filas T son compartidas dentro del tenant, pero no quedan automáticamente abiertas a todas las membresías. El costo de cardinalidad/pooling/revocación y la viabilidad con el proveedor siguen sin comprobarse.

El análisis cruzado detectó 26 diferencias entre las 202 clasificaciones del diccionario y las 202 de la matriz RLS. Deben conciliarse antes del DDL. El inventario y reglas están en `docs/MATRIZ_SCOPE_SUCURSAL_IDENTIDAD_MEMBRESIA_RLS_2026-12-21.md`.

**Estado actualizado:** C1 queda insuficiente; C1b es candidato no aprobado. No se ejecutó PostgreSQL ni se implementó DDL. M06 sigue bloqueado.


## 9. Crosswalk de entidades y RLS conciliado — 21/12/2026

La comparación automatizada posterior entre `MATRIZ_ENTIDADES_POSTGRESQL.md` y `MATRIZ_POLITICAS_RLS.md` verificó 202 entidades en cada archivo y cero diferencias en la etiqueta de ámbito. Las 26 diferencias iniciales fueron resueltas semánticamente y documentadas en `MATRIZ_SCOPE_SUCURSAL_IDENTIDAD_MEMBRESIA_RLS_2026-12-21.md`.

Esto confirma consistencia entre etiquetas documentales, no que las claves físicas, columnas, grants o policies existan ni que sean correctas. La fixture C1b y pruebas reales siguen pendientes.
