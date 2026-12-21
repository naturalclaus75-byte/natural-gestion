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
