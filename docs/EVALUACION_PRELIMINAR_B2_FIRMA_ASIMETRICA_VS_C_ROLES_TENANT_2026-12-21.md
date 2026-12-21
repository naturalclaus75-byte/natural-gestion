# Evaluación preliminar B2 (firma asimétrica) vs. C (roles por tenant) — 21/12/2026

**Estado:** investigación documental y análisis arquitectónico preliminar. No es selección final, DDL, código ejecutable, prueba PostgreSQL ni aprobación M06.

## 1. Dictamen ejecutivo

1. B2 tiene una ventaja estructural frente a B1: PostgreSQL solo necesita una clave pública de verificación; la clave privada permanece en el emisor/API. Esto reduce la exposición de un secreto de emisión dentro de la base de datos, siempre que el verificador instalado sea confiable.
2. No se encontró evidencia suficiente para aprobar hoy una extensión asimétrica PostgreSQL como dependencia de producción. Las extensiones examinadas son candidatas de investigación, no componentes aprobados.
3. C puede ofrecer una frontera tenant más simple de razonar si cada comercio usa una identidad PostgreSQL autenticada y distinta, sin un login común capaz de asumir todos los roles. Pero C solo, tal como está planteado, no resuelve el alcance de sucursal ni la identidad/permiso funcional del actor.
4. Por tanto, no es correcto declarar que C sustituye íntegramente a B2 para el requisito vigente de aislamiento tenant + sucursal frente a SQL arbitrario.
5. Ninguna alternativa queda aprobada. Se debe diseñar un ensayo C tenant-only y, en paralelo, una evaluación de viabilidad B2. El requisito de sucursal queda como gate explícito, no como supuesto resuelto.

## 2. Evaluación de B2 — firma asimétrica

### 2.1 Propiedad de seguridad buscada

- La API firma un payload canónico con clave privada.
- PostgreSQL verifica con clave pública.
- La clave privada no se instala ni almacena en PostgreSQL.
- El runtime puede cambiar el sobre/GUC, pero no fabricar una firma válida para claims alterados.
- La clave pública no es secreta; su integridad, versión, ámbito, estado y acceso de administración sí deben protegerse.

Esto reduce el riesgo de que un rol runtime que logre leer datos ordinarios pueda extraer la clave que permite emitir contextos. No protege frente a una API comprometida, ni frente a un administrador DB capaz de sustituir el verificador, las claves públicas o las policies.

### 2.2 Candidatos encontrados; ninguno aprobado

**Candidato B2-ECDSA: `pg_ecdsa_verify`**

La documentación pública consultada describe una extensión Rust basada en pgrx, solo de verificación, con ECDSA secp256r1/secp256k1 y SHA-256. El paquete publica versiones hasta 1.2.4 (30/09/2025). La fuente actual 1.2.4 declara features PostgreSQL 13–18 y usa PG18 como predeterminada; el commit 6cca981b2019192945613096eebd89f62c0c5b23 actualizó a PG18. Sin embargo, el workflow CI inspeccionado continúa ejecutando pruebas en PG17, por lo que la compatibilidad PG18 declarada aún requiere reproducirse en CI/proveedor. La instalación documentada requiere toolchain Rust/pgrx y compilación/instalación de la extensión; no demuestra que un servicio PostgreSQL administrado permita instalarla.

Aspectos positivos:
- Interfaz orientada únicamente a verificación, sin necesidad funcional de firmar en DB.
- Clave pública en DB; clave privada fuera.
- Código Rust y pruebas/benchmarks declarados por el proyecto.

Brechas que impiden aprobarla:
- La compatibilidad declarada no cubre PostgreSQL 18/19; no se debe inferir compatibilidad.
- La documentación indica que el crate docs.rs no pudo compilar en la versión mostrada; las instrucciones remiten a compilar y probar localmente.
- La afirmación del autor sobre resistencia a canal lateral no equivale a una auditoría independiente.
- No se verificaron auditorías externas, proceso de divulgación de vulnerabilidades, SLA de parches, mantenimiento comercial, compatibilidad binaria ni disponibilidad del proveedor.
- La dependencia pgrx/Rust y la compilación nativa amplían la cadena de suministro y la carga de operación.
- La documentación del paquete indica que no se planean más funciones; debe verificarse qué significa para mantenimiento y respuesta de seguridad.

**Resultado:** candidato para inspección de código aislada, no para adoptar.

Fuentes:
- https://docs.rs/crate/pg_ecdsa_verify/1.2.2
- https://crates.io/crates/pg_ecdsa_verify
- https://github.com/joelonsql/pg_ecdsa_verify

**Candidato B2-Ed25519: `pg_ed25519`**

El repositorio consultado ofrece Ed25519 en C basado en SUPERCOP ref10 y funciones de creación de claves, firma y verificación. La página pública muestra solo dos commits, dos estrellas y ninguna bifurcación en el momento de la revisión; su instalación requiere compilar e instalar el módulo nativo.

Riesgos:
- Actividad y adopción públicas insuficientes para tratarlo como dependencia crítica.
- Expone funciones de firma y creación de claves en la propia DB, innecesarias para el caso de uso y que aumentan la superficie que habría que bloquear por ACL.
- No se encontró matriz de compatibilidad PostgreSQL/proveedor, auditoría independiente, política de mantenimiento ni garantías de soporte.
- El código nativo C exige revisión de memoria, parsing, errores y actualización de dependencias.

**Resultado:** no usar como base de producción. Puede permanecer en la lista de investigación, pero no es la primera opción de prototipo.

Fuente: https://github.com/cardano-community/pg_ed25519

### 2.3 Requisitos mínimos para que B2 avance

- Extensión de verificación solamente, o demostrar que cualquier función de firma/creación de claves queda inaccesible incluso por rutas indirectas.
- Compatibilidad confirmada con la versión PostgreSQL y el servicio administrado realmente elegido.
- Código fuente fijado a release/commit, SBOM, hashes de artefactos, licencia, proceso de actualización y respuesta a CVE.
- Revisión criptográfica independiente de algoritmo, parsing, validación de claves y comportamiento de errores.
- Pruebas de firmas inválidas, curvas/algoritmos no permitidos, claves revocadas, formato ambiguo, tamaños excesivos, fallos y concurrencia.
- Claves públicas en registro protegido: runtime sin INSERT/UPDATE/DELETE/ownership; rotación y revocación administrativas auditadas.
- El verificador no puede ser un oráculo de firma, modificar claves ni ampliar claims.
- Wire format determinista y validado antes de la verificación; dominio de separación, issuer, audience, purpose, tenant, actor, membership version, branch scope, iat/exp, jti, PID y transaction ID.
- La función y las policies deben fallar cerrado y superar pruebas de pool/replay.
- La extensión no puede exigir SUPERUSER/BYPASSRLS ni introducir un rol de ejecución privilegiado accesible al runtime.

## 3. Evaluación de C — roles/credenciales por tenant

### 3.1 Variante C que sí tiene valor de seguridad

La variante que merece prototipo no es “un rol por tenant más un runtime común con membresía a todos”. Debe ser:

- Un principal/login PostgreSQL distinto por tenant (o un mecanismo equivalente de autenticación por tenant).
- El login de A no es miembro de B, no puede hacer SET ROLE a B y no puede leer credenciales de B.
- La API obtiene/usa credenciales según una resolución de tenant confiable del lado servidor; la solicitud del cliente no puede elegir libremente una credencial.
- Pools separados por identidad autenticada, o una arquitectura que garantice que una conexión autenticada para A nunca se reutiliza para B.
- El rol de tenant no es propietario de tablas, no es superuser ni BYPASSRLS y tiene grants mínimos; RLS continúa habilitado y forzado donde corresponda.
- La identidad original autenticada debe ser la fuente de la policy (evaluar `session_user` o un mapeo protegido). No basar la frontera en `current_user` si se permiten cambios de rol o funciones SECURITY DEFINER.
- El login de tenant no puede modificar roles, grants, políticas, esquema, funciones, claves ni plano de control.

PostgreSQL documenta que los propietarios de tablas normalmente eluden RLS, igual que superusuarios y roles BYPASSRLS; FORCE ROW LEVEL SECURITY no neutraliza superusuario/BYPASSRLS. Por eso los logins tenant no deben ser propietarios ni tener bypass. También documenta que las policies se aplican a operaciones normales de filas, pero TRUNCATE y REFERENCES no están cubiertos por RLS: los GRANT deben excluirlos si no son imprescindibles.

### 3.2 Ventajas

- La identidad del tenant proviene de la autenticación PostgreSQL, no de una GUC modificable.
- No se necesita almacenar clave privada ni implementar una firma dentro de PostgreSQL para separar tenants.
- La revisión del aislamiento puede apoyarse en roles, membresías, ACL y RLS nativos.
- La inyección SQL bajo la conexión de A permanece en el ámbito de A si la credencial no puede asumir B.

### 3.3 Costos y límites

- Cada tenant requiere aprovisionamiento, rotación, revocación y auditoría de una identidad DB.
- Los pools no pueden mezclar sesiones entre tenants. El costo de conexiones, caché, pooler, límites por rol y tenants simultáneos debe medirse.
- Un runtime común que pueda asumir todos los roles invalida la separación: el atacante SQL podría cambiar a B. No conceder membresía global para resolver la operación diaria.
- Los workers, informes consolidados, migraciones, soporte y tareas globales necesitan identidades separadas y operaciones acotadas; no debe existir un “super-tenant runtime” disponible para tráfico normal.
- Un compromiso total del proceso API puede permitir usar credenciales de muchos tenants; queda fuera de la garantía inicial y requiere límites, detección, rotación y revocación.
- RLS sigue siendo necesario como defensa adicional y para sucursal, pero sus límites y privilegios deben probarse.

### 3.4 Brecha crítica: C tenant-only no resuelve sucursal

El modelo de amenaza vigente exige que SQL arbitrario bajo runtime no pueda cambiar ni tenant ni alcance de sucursal. Un login por tenant impide cambiar de tenant, pero normalmente puede consultar todas las sucursales de ese tenant. Si el alcance de sucursal sigue llegando por GUC simple, el atacante puede falsificarlo.

Opciones a evaluar, sin decidir todavía:
1. C + principal por tenant/scope de sucursal, con pools y credenciales separados por ámbito; puede multiplicar identidades y complicar usuarios con acceso a varias sucursales.
2. C para frontera tenant + contexto de sucursal autenticado mediante mecanismo separado; debe probarse que el mecanismo no reintroduce el problema de GUC falsificable ni depende de extensión no soportada.
3. C con acceso DB a todas las sucursales del tenant y control de sucursal solo en API: **no satisface** el requisito de aislamiento sucursal frente a SQL arbitrario y debe marcarse como relajación explícita del threat model, nunca como equivalente.

No elegir una de estas opciones sin dimensionar cardinalidad, operaciones entre sucursales e informes consolidados.

## 4. Comparación preliminar

| Criterio | B2 firma asimétrica | C roles por tenant |
|---|---|---|
| Secreto de emisión en DB | No; solo clave pública | No requiere clave de firma |
| Aislamiento tenant ante SQL arbitrario | Sí, si verificador y ACL son correctos | Sí, si la sesión autenticada es exclusiva por tenant y no puede asumir otros roles |
| Aislamiento sucursal | Puede transportar y verificar scope firmado | No queda resuelto por tenant-only |
| Extensión PostgreSQL | Necesaria para verificación dentro de DB, salvo capacidad nativa futura demostrada | No necesariamente |
| Dependencia de proveedor | Alta si no permite extensiones | Menor, pero depende de autenticación/pooling/roles disponibles |
| Complejidad de claves | PKI, rotación y revocación de claves públicas/privadas | Secretos/credenciales por tenant y rotación operativa |
| Pooling | Debe vincular sobre a transacción y probar pooler | Pool separado por login; prohibido reutilizar sesión entre tenants |
| Escala de tenants | Registro de claves y verificador común | Número de roles, credenciales, pools y conexiones |
| Workers/global reporting | Contextos de servicio firmados y acotados | Roles técnicos separados; evitar rol global accesible al runtime |
| Riesgo principal | Extensión/verificador/validación de firma | Credencial cruzada, pool contamination, grants/membresías globales |
| Estado | No aprobado | No aprobado; tenant-only insuficiente para sucursal |

## 5. Pruebas nuevas obligatorias para C

- C-A: login de tenant A consulta filas A; B permanece invisible.
- C-B: login A intenta consultar B usando UUID conocido; denegado.
- C-C: login A intenta SET ROLE B, SET SESSION AUTHORIZATION B, usar membresías heredadas o ejecutar función que cambie identidad; denegado.
- C-D: login A intenta leer secretos/credenciales de B; no existen en tablas accesibles.
- C-E: pooler recibe solicitudes alternadas A/B y nunca devuelve una conexión autenticada como A a B.
- C-F: reconexión, timeout, cancelación, rollback, prepared statements y transacción abortada no contaminan identidad.
- C-G: revocación de credencial A bloquea nuevas conexiones; sesiones existentes se invalidan dentro del SLA definido.
- C-H: tenant suspendido no puede operar aunque conserve conexión/pool; validar contra autoridad contractual independiente.
- C-I: worker de A no puede cambiar a B ni tomar jobs ajenos.
- C-J: informe consolidado usa identidad técnica segregada, aprobación explícita y auditoría; el rol no está disponible al runtime ordinario.
- C-K: grants no conceden TRUNCATE, REFERENCES, DDL, ownership, BYPASSRLS, SUPERUSER ni administración de roles.
- C-L: el scope de sucursal se manipula en GUC y parámetros SQL; debe rechazarse o demostrarse que no se otorga acceso cruzado.

## 6. Decisión de evaluación y orden de trabajo

1. No aprobar ninguna extensión B2 con la evidencia pública actual.
2. Preparar un prototipo C aislado que demuestre exclusivamente la frontera tenant con login independiente por tenant y pool segregado.
3. En paralelo, revisar en profundidad el código y cadena de suministro de `pg_ecdsa_verify` como candidato B2, sin instalarlo en un entorno productivo.
4. No usar `pg_ed25519` como candidato principal por la escasa evidencia pública de mantenimiento/adopción y porque expone firma/creación de claves en DB.
5. Diseñar una prueba separada para sucursal. C tenant-only no puede recibir aprobación integral hasta que esa frontera esté resuelta.
6. Comparar rendimiento, cantidad de conexiones, costo de credenciales, aprovisionamiento, rotación, revocación, workers y restauración.
7. Mantener la alternativa GUC simple descartada y M06 bloqueado.

## 7. Referencias técnicas

- PostgreSQL 18 — Row Security Policies: https://www.postgresql.org/docs/18/ddl-rowsecurity.html
- PostgreSQL 19/current — CREATE FUNCTION y seguridad SECURITY DEFINER: https://www.postgresql.org/docs/current/sql-createfunction.html
- PostgreSQL — seguridad de extensiones y search_path: https://www.postgresql.org/docs/current/extend-extensions.html
- pg_ecdsa_verify: https://docs.rs/crate/pg_ecdsa_verify/1.2.2
- pg_ed25519: https://github.com/cardano-community/pg_ed25519

Las afirmaciones de compatibilidad, mantenimiento y funciones de extensiones reflejan las páginas consultadas al 21/12/2026. Deben reconfirmarse contra releases, proveedor y versión PostgreSQL concretos antes de cualquier adopción.


## Addendum de inspección estática del código B2-ECDSA — 21/12/2026

La revisión directa de `pg_ecdsa_verify` 1.2.4 y de su dependencia `ecdsa_verify` 1.1.x actualiza y precisa la evaluación anterior. La compatibilidad declarada ahora incluye PostgreSQL 18, pero el workflow de la extensión inspeccionado sigue probando PostgreSQL 17.

Hallazgos que impiden aprobar el candidato:
- La función SQL/Rust corta clave pública y firma en slices fijos sin validar previamente que ambas tengan exactamente 64 bytes. Entradas cortas pueden alcanzar una ruta de pánico; entradas largas pueden recibir tratamiento no canónico.
- Los nombres de curva/hash no admitidos usan `panic!` en lugar de un rechazo controlado.
- El crate subyacente implementa operaciones ECDSA/curva elíptica propias con `num-bigint`; requiere revisión especializada y comparación diferencial con bibliotecas de referencia.
- Existe una suite opcional `advanced-tests` con generación de claves y bit-flips, pero el workflow del crate inspeccionado ejecuta `cargo test` sin activar esa feature.
- El workflow de la extensión inspeccionado prueba PG17, no PG18.
- El archivo control declara `superuser = true` para instalar la extensión; los grants/owner/SECURITY INVOKER/DEFINER de la función deben verificarse en PostgreSQL real antes de conceder ejecución.

Estos son hallazgos de revisión estática, no vulnerabilidades explotables demostradas ni resultados de pruebas ejecutadas. Se exige validar longitudes, errores, fuzzing, vectores oficiales, CI PG18 y revisión criptográfica independiente.

**Dictamen actualizado:** B2-ECDSA sigue siendo candidato de investigación y queda no aprobado. El detalle reproducible está en `docs/AUDITORIA_CODIGO_PG_ECDSA_VERIFY_Y_DISENO_FIXTURE_C_2026-12-21.md`.
