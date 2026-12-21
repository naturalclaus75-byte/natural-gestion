# Plan de prototipo: contexto RLS firmado vs. roles por tenant

**Fecha:** 20/12/2026  
**Estado:** diseño de evaluación previo a implementación. No es DDL, código ejecutable, selección criptográfica final ni aprobación M06.

## 1. Objetivo y criterio de éxito

Demostrar, con PostgreSQL aislado y roles equivalentes al runtime, que una inyección SQL bajo la credencial común no puede cambiar el tenant ni el alcance de sucursal, obtener secretos de firma, emitir un contexto válido nuevo ni invocar funciones privilegiadas fuera de su ACL.

Se compararán dos alternativas:

- **B — contexto firmado:** la API emite un contexto autenticado; PostgreSQL verifica la firma y extrae los claims confiables.
- **C — identidad DB por tenant:** cada operación utiliza un principal DB cuyo alcance está limitado estructuralmente a un solo tenant.

La GUC simple queda excluida como única barrera. Puede seguir transportando el sobre firmado, pero sus valores no se consideran confiables hasta verificarlo.

## 2. Modelo de amenazas y límites

### Incluido

El atacante puede ejecutar SQL arbitrario en una conexión autenticada como el rol común de runtime. Puede leer y cambiar GUCs, ejecutar sentencias permitidas por sus GRANT, consultar tablas accesibles y llamar funciones a las que tenga EXECUTE.

El atacante no controla el proceso/host de la API, no puede leer memoria ni variables secretas del proceso, no puede acceder al sistema operativo, no controla el plano de despliegue y no puede modificar objetos protegidos por ACL administrativas.

### Fuera de la garantía

Un compromiso completo de API/host puede permitir robar credenciales o claves de firma y emitir operaciones autorizadas falsas. El diseño debe limitar impacto, detectar y facilitar rotación/revocación, pero no se afirmará que este mecanismo resiste ese compromiso.

Tampoco se considera que RLS sustituya la autorización de negocio, la integridad referencial, el control de sucursal, la validación de estado contractual ni los controles de aplicación.

## 3. Sobre de contexto candidato para B

El sobre debe ser una representación compacta, versionada y firmada de claims. Campos candidatos:

| Claim | Propósito | Regla |
|---|---|---|
| `v` | Versión del formato | Obligatorio; versiones desconocidas fallan cerrado |
| `iss` | Emisor autorizado | Comparación exacta con emisor configurado |
| `aud` | Audiencia/servicio destino | Evita reutilización en otro servicio |
| `kid` | Identificador de clave | Selecciona clave pública activa; no contiene secreto |
| `business_id` | Tenant autorizado | UUID obligatorio |
| `actor_type`, `actor_id` | Actor efectivo tipado | Debe corresponder a principal autenticado |
| `membership_id` | Membresía que habilita acceso | Validación de estado y tenant |
| `membership_version` | Versión de autorización | Invalida contextos tras cambios/revocaciones |
| `branch_scope` | Sucursales autorizadas | Lista canónica o scope acotado; nunca inferido del cliente |
| `iat`, `exp` | Emisión y vencimiento | Ventana corta; tolerancia de reloj explícita |
| `jti` | Identificador único | Correlación y posible revocación |
| `request_id` | Correlación de solicitud | Único por operación/transacción |
| `purpose` | Tipo de operación | API interactiva, worker o tarea técnica con audiencias distintas |

No se incluirán datos personales, permisos completos ni secretos si pueden resolverse desde tablas autoritativas. El sobre no reemplaza la consulta de membresía, estado ni revocación.

### Canonicalización y firma

- No firmar JSON arbitrario sin una regla inequívoca de canonicalización.
- Definir serialización determinista, codificación, tratamiento de nulos, orden, Unicode y representación de UUID/fechas.
- Rechazar claims duplicados, campos desconocidos críticos, formatos alternativos y tamaños excesivos.
- Primera candidata B1: HMAC-SHA-256 mediante `pgcrypto.hmac`. La API firma con una clave compartida y la función verificadora obtiene esa clave desde un almacén protegido por privilegios PostgreSQL. El rol runtime ordinario no puede leerla; solo invoca una función de verificación que devuelve contexto tipado o falla.
- La clave HMAC compartida debe existir tanto en la API como en el entorno verificador DB. La copia DB será legible únicamente por el propietario técnico mínimo de la función verificadora. El compromiso de un administrador/host de base de datos queda fuera de la garantía y debe declararse.
- PostgreSQL `pgcrypto` ofrece HMAC, pero su módulo PGP declara que no soporta firmas digitales. Por tanto, no se afirmará que `pgcrypto` verifica Ed25519/JWS asimétrico.
- Candidata B2: firma asimétrica solo si una extensión verificadora mantenida y permitida por el proveedor supera auditoría de código, compatibilidad, instalación, ACL, actualización y soporte operativo. `pgsodium` no se adopta como dependencia por defecto: Supabase desaconseja nuevos usos y anuncia su deprecación.
- No se implementará criptografía casera ni se supondrá soporte nativo sin verificarlo. La selección final de algoritmo, biblioteca y custodia queda pendiente.
- En B1, la rotación mantiene dos o más `kid` activos durante una ventana acotada; el emisor deja de firmar con la clave antigua, se verifica la nueva y se retira la anterior después de vencer los sobres permitidos. La revocación de emergencia invalida el `kid` inmediatamente.

## 4. Verificación dentro de PostgreSQL

El prototipo evaluará una única interfaz de verificación, conceptualmente `verified_context()`, que:

1. Lee el sobre de la transacción actual.
2. Valida tamaño, formato, versión y canonicalización.
3. Resuelve `kid` contra un registro de claves públicas protegido.
4. Verifica firma y audiencia.
5. Comprueba emisión/vencimiento usando reloj de servidor y política temporal explícita.
6. Comprueba revocación y versión vigente de membresía/actor contra fuentes autoritativas.
7. Devuelve claims tipados o error; nunca convierte error, NULL o campo ausente en acceso permisivo.
8. No devuelve material secreto ni permite que el rol runtime modifique el registro de claves, versiones o revocaciones.

Controles para cualquier función privilegiada:

- Propietario técnico NOLOGIN y sin propiedad de tablas de negocio.
- Sin SUPERUSER ni BYPASSRLS.
- `search_path` fijo y explícito; nombres de objetos calificados.
- Sin SQL dinámico salvo justificación y parametrización demostrable.
- EXECUTE concedido solo a los roles necesarios.
- Sin sobrecargas ambiguas ni objetos temporales capaces de alterar resolución.
- Funciones de verificación pequeñas, auditables y con errores fail-closed.
- La función no puede convertirse en un canal de lectura de claves, firma arbitraria ni escalada de privilegios.

Se comprobará expresamente si la extensión o biblioteca elegida requiere privilegios, acceso a archivos, funciones inseguras o una superficie de ataque incompatible con el modelo. Si la verificación no puede realizarse dentro de PostgreSQL sin exponer la clave privada o ampliar privilegios peligrosamente, B no supera el prototipo.

## 5. Revocación, membresías y cambios de permisos

La expiración por sí sola no resuelve revocación inmediata. Se evaluarán dos controles complementarios:

- **Versión autoritativa:** cada cambio relevante incrementa una versión de membresía/seguridad. El verificador compara la versión firmada con la versión vigente.
- **Revocación puntual:** registro de `jti` revocados para casos de incidente o invalidación excepcional.

La fuente autoritativa y su acceso deben estar protegidos. El rol runtime no puede insertar, modificar ni borrar versiones o revocaciones. Se medirá el costo de consulta/caché y se documentará la ventana máxima de revocación aceptable antes de producción.

Los cambios de rol, permisos, sucursales, bloqueo de usuario y revocación de membresía deben invalidar contextos anteriores según una política explícita. La emisión de un nuevo sobre requiere volver a resolver la autorización en la API.

## 6. Pool de conexiones, transacciones y workers

- Contexto establecido solo dentro de una transacción y limpiado al COMMIT/ROLLBACK.
- El sobre se vincula a una solicitud/transacción; no se reutiliza entre transacciones ni conexiones.
- Pruebas con pool transaccional, conexión reutilizada, rollback, timeout y cancelación.
- No usar variables persistentes de sesión como fuente de identidad.
- Workers reciben un contexto de servicio limitado, audiencia y propósito propios; no heredan contexto de usuario ni aceptan tenant arbitrario desde la cola.
- Cada job valida tenant, idempotencia, estado y permisos de servicio antes de operar.
- Tareas globales de plataforma usan identidad técnica separada y operaciones explícitamente acotadas; nunca un bypass genérico.
- Operaciones Android offline no reciben token de larga duración que permita acceso DB directo. La sincronización revalida en servidor; la evidencia offline se trata conforme a las reglas temporales ya definidas.

## 7. Alternativa C: roles/credenciales por tenant

El prototipo C debe probar, no solo describir, que:

- Cada principal DB de tenant tiene permisos limitados a ese tenant.
- El login común de runtime no puede `SET ROLE`, asumir, autenticar ni derivar credenciales de otro tenant.
- No existe una membresía global del runtime a todos los roles que vuelva trivial el cambio de tenant.
- La API no selecciona el tenant a través de una entrada no confiable para escoger credenciales.
- Pools, cachés y conexiones quedan aislados por identidad DB y no mezclan transacciones.
- Workers, migraciones, informes consolidados y soporte técnico tienen caminos explícitos, auditados y mínimos.
- Aprovisionamiento, rotación, revocación, tenant nuevo, tenant suspendido y tenant eliminado son operables a escala.
- Los informes consolidados autorizados no se convierten en un rol omnipotente disponible al runtime ordinario.

Si el mecanismo requiere un login común capaz de asumir todos los roles tenant, C no cumple el objetivo. La existencia nominal de roles por tenant no demuestra aislamiento.

## 8. Matriz de pruebas obligatorias

| ID | Prueba | Resultado requerido |
|---|---|---|
| B01 | Contexto firmado válido de A | Solo filas y sucursales autorizadas de A |
| B02 | Cambiar GUCs de tenant/actor/sucursal sin cambiar firma | No cambia alcance; claims provienen del sobre validado |
| B03 | Alterar un byte/claim/firma | Rechazo fail-closed |
| B04 | Claims duplicados, formato alternativo o canonicalización ambigua | Rechazo |
| B05 | Token vencido, audiencia incorrecta o versión desconocida | Rechazo |
| B06 | Membresía revocada o versión desactualizada | Rechazo según SLA de revocación |
| B07 | Token válido de A y UUID conocido de B | No se accede a B |
| B08 | Intentar leer clave privada o material secreto desde runtime SQL | Imposible |
| B09 | Intentar invocar firma, modificar claves/revocaciones o elevar función | Denegado por ACL |
| B10 | Reutilizar conexión tras COMMIT/ROLLBACK | Sin contexto residual |
| B11 | Worker con tenant/scope manipulado | Rechazo |
| B12 | Pool con conexiones concurrentes de A y B | Sin contaminación cruzada |
| C01 | Rol tenant A consulta B | Denegado |
| C02 | Login runtime intenta asumir rol B | Denegado |
| C03 | Pool devuelve conexión de A a solicitud B | Sin acceso cruzado |
| C04 | Worker o informe consolidado | Acceso mínimo y explícitamente autorizado |
| X01 | Proceso API comprometido | Registrar fuera de garantía; comprobar rotación, revocación y detección |

Todos los casos se ejecutan con tablas representativas, RLS forzado, rol runtime no propietario, sin BYPASSRLS, grants reales y datos de dos o más tenants. La fixture sintética existente sirve como antecedente, no como evidencia suficiente.

## 9. Comparación y decisión final

B y C se puntuarán con evidencia en:

1. Resistencia demostrada a SQL arbitrario bajo runtime.
2. Imposibilidad de leer/usar secretos o asumir otros tenants.
3. Complejidad de implementación y revisión criptográfica.
4. Operación del pool y escalabilidad de tenants.
5. Revocación, rotación y respuesta a incidentes.
6. Compatibilidad con workers, sincronización offline e informes consolidados.
7. Rendimiento medido bajo carga representativa.
8. Observabilidad sin registrar tokens ni secretos.
9. Recuperación ante pérdida/rotación de claves o credenciales.

No se elegirá B solo por ser la primera en prototiparse. Si no cumple todos los P0, se descarta o rediseña. C tampoco se aprueba sin demostrar que runtime no puede asumir otros roles. Puede concluirse que ninguna alternativa satisface los criterios sin cambios arquitectónicos adicionales.

## 10. Entregables y gates

- [ ] Matriz de amenazas y supuestos revisada.
- [ ] Prototipo B con verificador y roles mínimos.
- [ ] Prototipo C con roles/credenciales aislados.
- [ ] Scripts reproducibles de pruebas negativas y evidencia de resultados.
- [ ] Medición de latencia y carga.
- [ ] Revisión de seguridad independiente del mecanismo criptográfico y ACL.
- [ ] Decisión ADR de mecanismo final con riesgos residuales explícitos.
- [ ] Actualización de matriz RLS, seguridad, diccionarios y roadmap.
- [ ] Aprobación M06 independiente y explícita.

**Prohibición vigente:** no generar DDL de producción ni migraciones de dominio hasta superar los gates y obtener aprobación M06. Este plan no selecciona proveedor, región, custodia definitiva de claves ni algoritmo criptográfico.


## 11. Diseño técnico candidato B1: HMAC verificado dentro de PostgreSQL

### 11.1 Hallazgo de compatibilidad

La documentación oficial de PostgreSQL describe `pgcrypto.hmac(data, key, type)` y documenta que el código PGP de `pgcrypto` no soporta firma digital. Por tanto, `pgcrypto` sí permite validar un MAC simétrico, pero no debe presentarse como verificador de firma asimétrica/JWS.

Referencias técnicas consultadas:
- PostgreSQL `pgcrypto`: https://www.postgresql.org/docs/current/pgcrypto.html
- Supabase `pgsodium` (estado de deprecación): https://supabase.com/docs/guides/database/extensions/pgsodium

Supabase indica que no recomienda nuevos usos de `pgsodium` y que prevé su deprecación. Como el proveedor PostgreSQL de NaturalGestion todavía no está elegido, no se puede asumir disponibilidad de extensiones de terceros.

### 11.2 Flujo candidato por transacción

1. La API autentica la sesión externa y resuelve tenant, membresía, actor, permisos y sucursal desde fuentes autoritativas.
2. Abre una transacción PostgreSQL.
3. Dentro de esa misma transacción obtiene del servidor `pg_backend_pid()` y el identificador de transacción vigente (`pg_current_xact_id()` o equivalente compatible con la versión objetivo). Esos valores no los elige el cliente.
4. La API construye un payload binario/textual con serialización estricta y determinista; incluye `v`, `iss`, `aud`, `kid`, `business_id`, actor tipado, `membership_id`, versión de membresía/autorización, alcance de sucursal, `purpose`, `iat`, `exp`, `jti`, `request_id`, backend PID y transaction ID.
5. La API calcula HMAC-SHA-256 sobre los bytes exactos del payload. No se firma una representación reconstruida de forma distinta entre API y DB.
6. La API coloca payload y MAC en una GUC local a la transacción. El token no se pasa en SQL literal, URL ni logs.
7. Las policies obtienen el contexto exclusivamente a través de una función verificadora. La función valida MAC, formato, claims obligatorios, emisor/audiencia, ventana temporal, PID y transaction ID actuales, membresía/versión y revocación.
8. La función devuelve un tipo cerrado con tenant/actor/scope o produce denegación. No existe fallback permisivo por NULL, token ausente, clave desconocida, error de parseo ni excepción.
9. La transacción termina; el contexto local deja de estar disponible. Una nueva transacción requiere un nuevo sobre firmado.

### 11.3 Vinculación a conexión y transacción

Incluir backend PID y transaction ID firmados impide reutilizar un sobre capturado en otra conexión o transacción: el verificador compara ambos valores con los que PostgreSQL informa para la operación actual. El prototipo debe comprobar compatibilidad con la versión PostgreSQL elegida, transaction pooling, reintentos, savepoints, rollback y drivers.

Esta vinculación reduce el replay entre transacciones; no convierte el contexto en autorización de negocio. Un atacante con SQL arbitrario dentro de la transacción legítima aún puede actuar dentro del tenant/sucursal y de los privilegios DB que ese contexto habilita. La API sigue siendo responsable de permisos funcionales y límites de operación.

### 11.4 Protección de la clave HMAC

- La API conserva una copia en su mecanismo de secretos; no se define todavía proveedor ni custodia.
- La base de datos conserva una copia de verificación en una tabla/esquema privado. Solo el propietario NOLOGIN de la función verificadora puede leerla.
- El rol runtime no tiene SELECT, INSERT, UPDATE, DELETE, ownership ni privilegios de administración sobre esa tabla/esquema.
- La función verificadora es `SECURITY DEFINER` solo si resulta imprescindible para leer la clave; propietario NOLOGIN de privilegio mínimo, `search_path` fijo, objetos schema-qualified, sin SQL dinámico, sin DML y sin devolver la clave.
- La función solo devuelve claims tipados verificados; no devuelve MAC esperado, clave, material derivado ni una interfaz de firma.
- Runtime puede invocar la verificación, pero no puede calcular HMAC válido sobre un payload modificado sin conocer la clave.
- La comparación del MAC debe ser constant-time y de longitud fija. No asumir que la igualdad normal de bytea o un operador SQL evita filtraciones temporales.
- pgcrypto calcula HMAC, pero no documenta una primitiva de verificación con comparación constant-time. Identificar una primitiva revisada y soportada por el proveedor; si exige extensión externa, revisar código, mantenimiento, compatibilidad y privilegios. No crear un comparador casero en PL/pgSQL.
- Si no existe comparador constant-time mantenido y soportado, B1 se descarta aunque pgcrypto esté disponible.
- La clave almacenada en DB implica que administradores/host de DB son parte de la base de confianza. Si ese riesgo no es aceptable, B1 no sirve y habrá que evaluar una implementación asimétrica verificada en DB o C.
- Se probarán intentos de lectura indirecta, errores diferenciales, abuso de parámetros, búsqueda de objetos, objetos temporales y funciones homónimas.

### 11.5 Payload, parseo y replay

- El MAC se calcula sobre bytes exactos y un formato versionado. El parser debe rechazar campos requeridos ausentes, tipos inesperados, longitudes excesivas, claims duplicados y formatos ambiguos.
- `kid` solo permite seleccionar entre claves preconfiguradas activas; se valida también dentro del payload autenticado.
- El contexto se limita a una transacción y se vence en una ventana breve, cuyo valor se definirá mediante mediciones y pruebas; no se fija todavía un TTL productivo.
- `jti` y `request_id` aportan correlación y soporte de revocación; PID + transaction ID constituyen la defensa primaria contra replay entre transacciones.
- No se registran payload, MAC, clave ni token completo en logs, auditoría, trazas o mensajes de error.
- La API no debe reutilizar sobres ante retry de transacción; debe abrir una transacción nueva, resolver autorización y firmar otro sobre.

### 11.6 Límites de `pgcrypto` y decisión de dependencia

`pgcrypto` requiere que PostgreSQL se haya construido con OpenSSL. La disponibilidad real se comprobará en el proveedor elegido. No se declarará dependencia obligatoria hasta verificar versión, instalación, privilegios y soporte en entornos de desarrollo, CI, staging, producción y recuperación. La documentación oficial también advierte que la implementación de pgcrypto no resiste ataques de canal lateral (sección F.26.8.3). Por tanto, la comparación constant-time no cierra por sí sola el riesgo: debe revisarse la ruta HMAC concreta y su exposición temporal; si no se demuestra que satisface el modelo de amenaza, B1 se descarta. Referencia: https://www.postgresql.org/docs/current/pgcrypto.html.

B1 no se aprueba automáticamente por usar una extensión oficial: requiere prototipo, revisión de ACL y pruebas de aislamiento. Si el proveedor no permite `pgcrypto`, o si la clave DB no puede aislarse del rol runtime, B1 se descarta.

### 11.7 Puerta de aprobación específica B1

- [ ] Confirmar versión PostgreSQL y disponibilidad soportada de `pgcrypto`.
- [ ] Demostrar que runtime no puede leer la clave ni cambiar el registro de claves.
- [ ] Demostrar que el verificador no permite usarlo como oráculo para ampliar contexto o firmar payloads.
- [ ] Verificar que la comparación del MAC sea constant-time, de longitud fija y provista por una implementación mantenida/revisada.
- [ ] Revisar la advertencia de canal lateral de pgcrypto y demostrar que la ruta HMAC concreta es aceptable para el modelo de amenaza; el comparador constant-time aislado no basta.
- [ ] Probar token de A alterado a B, token expirado, `kid` revocado y token de otra transacción/conexión.
- [ ] Probar que el verificador no omite RLS ni habilita DML privilegiado.
- [ ] Revisar el modelo de amenaza con el riesgo explícito de administrador/host DB.
- [ ] Comparar B1 con B2 (si hay extensión asimétrica aceptable) y C.
- [ ] Aprobar la decisión final en ADR antes de DDL/M06.



## 12. Auditoría de la fixture GUC existente — 21/12/2026

La revisión estática de los siete archivos de `tests/postgresql/rls_integrity_harness/` quedó registrada en `docs/AUDITORIA_FIXTURE_RLS_GUC_Y_GATES_PROTOTIPO_2026-12-21.md`.

Conclusiones:
- La fixture actual es baseline sintético del patrón GUC simple, no prototipo B1/B2/C.
- `03_guc_spoof_boundary.sql` demuestra que el runtime puede cambiar la GUC y consultar filas del otro tenant; se conserva como prueba negativa de la alternativa descartada.
- Las pruebas positivas cubren solo dos tablas sintéticas, privilegios básicos, RLS por tenant/sucursal y un trigger diferido. No prueban contexto firmado, claves, MAC, revocación, replay, pool ni cobertura de dominio.
- El trigger `SECURITY DEFINER` de integridad es una función de dominio acotada, no el verificador de contexto. Sus garantías no deben confundirse.
- El runner exige una URL, pero no puede demostrar que el destino sea descartable; cualquier ejecución futura requiere base temporal dedicada y confirmación explícita.
- La revisión fue estática. No se ejecutó PostgreSQL y no se declara ningún test superado.

Siguiente secuencia obligatoria:
1. Resolver compatibilidad del proveedor PostgreSQL y disponibilidad de una comparación MAC constant-time mantenida, revisable y soportada; si no existe, descartar B1.
2. Definir wire format y parser estricto antes de escribir el verificador.
3. Diseñar una fixture nueva y separada de la baseline GUC, con roles, ACL, claves y escenarios de ataque específicos.
4. Ejecutar pruebas reproducibles con dos o más tenants, pool representativo y roles reales.
5. Comparar B1/B2/C con evidencia antes de extender a las 202 entidades.

No se modifica la fixture histórica en esta etapa. No se genera DDL productivo, no se ejecuta PostgreSQL y M06 permanece bloqueado.


### 11.8 Advertencia de canal lateral de pgcrypto — 21/12/2026

La documentación oficial de PostgreSQL declara en F.26.8.3 que la implementación de pgcrypto no resiste ataques de canal lateral. La advertencia ofrece como ejemplo una función de descifrado; no permite concluir sin análisis que la implementación HMAC específica tenga una vulnerabilidad explotable, pero impide asumir resistencia temporal del módulo como conjunto. B1 queda sujeto a revisión específica de código/implementación, biblioteca OpenSSL, camino de HMAC, comparación, observabilidad remota y modelo de amenaza. Si la evidencia no es suficiente, B1 se descarta; no se relaja el requisito de resistencia a SQL arbitrario. Fuente: https://www.postgresql.org/docs/current/pgcrypto.html.


## 13. Evaluación preliminar B2 vs. C — 21/12/2026

La evaluación documental completa quedó registrada en `docs/EVALUACION_PRELIMINAR_B2_FIRMA_ASIMETRICA_VS_C_ROLES_TENANT_2026-12-21.md`.

Dictamen:
- B2 reduce la exposición de secretos en DB porque el verificador solo necesita clave pública; sin embargo, las extensiones públicas examinadas no tienen evidencia suficiente para aprobarlas como dependencia productiva.
- `pg_ecdsa_verify` es candidato de investigación (verificación ECDSA, Rust/pgrx, compatibilidad declarada 13–17); requiere revisión de código, mantenimiento, seguridad independiente y soporte del proveedor. No se adopta.
- `pg_ed25519` no se adopta como candidato principal: evidencia pública de mantenimiento/adopción insuficiente y expone firma/creación de claves en DB, innecesarias para el verificador.
- C solo tiene sentido con login PostgreSQL autenticado independiente por tenant. Un login común con membresía a todos los roles permite cambiar de rol bajo SQL arbitrario y anula la frontera.
- C tenant-only no satisface el requisito actual de sucursal: una sesión de A podría consultar todas las sucursales de A. Mantener alcance de sucursal como gate separado.
- No hay decisión final. Se permite diseñar un prototipo C tenant-only aislado y revisar B2 en paralelo; ninguno puede extenderse a producción sin resolver sucursal, pooling, revocación y pruebas.

PostgreSQL documenta que owners, superusuarios y BYPASSRLS pueden eludir RLS; el prototipo debe usar roles no propietarios, sin BYPASSRLS y grants mínimos. También debe recordar que TRUNCATE/REFERENCES no quedan sujetos a policies RLS. Para cualquier SECURITY DEFINER, aplicar search_path seguro, referencias calificadas y ACL EXECUTE explícitas.

La revisión fue documental; no se instaló extensión, no se ejecutó PostgreSQL, no se creó DDL y M06 sigue bloqueado.


## 14. Auditoría estática B2 y diseño de fixture C — 21/12/2026

- [x] Inspeccionar `pg_ecdsa_verify` 1.2.4: Cargo.toml, fuente Rust, README, archivo control y workflow CI.
- [x] Inspeccionar crate `ecdsa_verify` 1.1.x: aritmética ECDSA/BigInt, validaciones, pruebas y workflow.
- [x] Corregir la evaluación de compatibilidad: el código declara PG13–18, pero el workflow inspeccionado sigue probando PG17.
- [x] Identificar falta de validación explícita de longitudes, rutas panic para parámetros no admitidos y necesidad de revisión criptográfica independiente.
- [x] Diseñar alcance, roles conceptuales, secuencia y matriz de aceptación de fixture C tenant-only.
- [x] Mantener el aislamiento de sucursal como gate independiente; C tenant-only no lo resuelve.
- [ ] Obtener revisión criptográfica independiente y confirmar mantenimiento/soporte del proveedor para B2.
- [ ] Reproducir compilación y pruebas PG18; añadir pruebas de longitudes, errores, fuzzing y vectores oficiales.
- [ ] Confirmar proveedor/versión PostgreSQL y permiso de instalar extensiones nativas.
- [ ] Implementar fixture C en PostgreSQL descartable con dos o más tenants, roles reales y pool segregado.
- [ ] Ejecutar C-A…C-N y guardar logs/evidencia reproducible; no marcar PASS por diseño documental.
- [ ] Diseñar y aprobar una solución de scope sucursal compatible con el threat model.
- [ ] Comparar B2/C y emitir ADR con revisión de seguridad antes de DDL productivo/M06.

Evidencia: `docs/AUDITORIA_CODIGO_PG_ECDSA_VERIFY_Y_DISENO_FIXTURE_C_2026-12-21.md` y addendum de `docs/EVALUACION_PRELIMINAR_B2_FIRMA_ASIMETRICA_VS_C_ROLES_TENANT_2026-12-21.md`. Revisión estática y diseño documental; no se compiló ni ejecutó la extensión, no se ejecutó PostgreSQL y M06 continúa bloqueado.


## 15. Variante C1: principal autenticado por tenant+sucursal — 21/12/2026

- [x] Comparar C tenant-only con el requisito de sucursal del threat model.
- [x] Definir C1 como candidato: login PostgreSQL por par fijo `(business_id, branch_id)`, mapeado desde `session_user` y sin membresías cruzadas.
- [x] Descartar C0 tenant-only, C2 GUC branch libre, C3 filtro solo API y C4 membresía a varios roles branch como solución integral al requisito vigente.
- [x] Incorporar costos de cardinalidad de roles, pooling, usuarios multi-sucursal, informes consolidados y transferencias.
- [x] Definir pruebas C-O…C-W para acceso branch cruzado, manipulación GUC, cambio de rol, pool, consolidación y transferencias.
- [ ] Confirmar que el proveedor/pooler conserva identidad `session_user` distinta por principal y permite credenciales por sucursal.
- [ ] Diseñar modelo de mapeo protegido principal→tenant/sucursal y policies/grants por familia de entidad.
- [ ] Diseñar fan-out de informes consolidados con corte temporal y evidencia de sucursales.
- [ ] Diseñar workflow de transferencia entre sucursales sin rol runtime global ni función de acceso arbitrario.
- [ ] Implementar fixture C1 aislada y ejecutar C-O…C-W con PostgreSQL real.
- [ ] Comparar escala, costos, conexiones, revocación y recuperación frente a B2; emitir ADR antes de M06.

Evidencia: sección 7 de `docs/AUDITORIA_CODIGO_PG_ECDSA_VERIFY_Y_DISENO_FIXTURE_C_2026-12-21.md`. Diseño documental; no se crearon roles ni policies, no se ejecutó PostgreSQL y no se aprobó C1.


## 16. Revisión exhaustiva de scope por membresía+sucursal — 21/12/2026

- [x] Comparar las 202 filas del diccionario de entidades con las 202 filas de la matriz RLS.
- [x] Detectar 26 diferencias de clasificación entre ambos documentos; documentarlas sin sustitución mecánica.
- [x] Confirmar que C1 (principal tenant+sucursal compartido por usuarios) no distingue permisos de membresías diferentes.
- [x] Definir C1b como candidato de principal fijo por `(business_id, membership_id, branch_id)`.
- [x] Establecer que las entidades T requieren autorización por membresía aunque sean compartidas entre sucursales.
- [x] Establecer que B/H/B hereda sucursal y que los eventos históricos no se vuelven tenant-wide por ser ledger.
- [x] Definir tratamiento de operaciones entre sucursales sin principal runtime global.
- [x] Enumerar pruebas C-X1…C-X18 y gates de pooling, revocación, SECURITY DEFINER, offline y suscripción.
- [x] Conciliar semánticamente las 26 diferencias entre diccionario y RLS; comparación posterior: 202/202 coincidencias, cero diferencias restantes.
- [ ] Confirmar proveedor, pooler, identidad de sesión y soporte para principals individuales por membresía+sucursal.
- [ ] Definir granularidad de permisos DB y su conciliación con el catálogo de permisos.
- [ ] Resolver físicamente las entidades H/T y X/T con atributo o fuente de sucursal.
- [ ] Diseñar prototipo C1b y ejecutar C-X1…C-X18 en PostgreSQL descartable.
- [ ] Comparar C1b con B2, emitir ADR y revisión de seguridad antes de M06.

Evidencia: `docs/MATRIZ_SCOPE_SUCURSAL_IDENTIDAD_MEMBRESIA_RLS_2026-12-21.md`. Revisión documental estática; no hay DDL ni pruebas PostgreSQL ejecutadas. C1b no está aprobado.


## 17. Autorización DB por permiso para C1b — 21/12/2026

- [x] Analizar el vínculo de principal PostgreSQL con tenant, membresía y sucursal.
- [x] Definir la evaluación conceptual de membresía activa, alcance, roles vigentes, permiso canónico y estado SaaS.
- [x] Identificar el problema de permisos dinámicos por columna: RLS no filtra columnas.
- [x] Definir gates para grants, vistas seguras, SECURITY DEFINER, revocación de sesiones y operaciones offline.
- [x] Agregar pruebas P-A…P-L para permisos por usuario, lectura/escritura, columnas sensibles, roles múltiples y escalamiento.
- [ ] Elegir mecanismo de registro de principals DB, sujeto a proveedor y revisión.
- [ ] Definir mapa cerrado tabla/acción→permiso y estrategia de columnas sensibles.
- [ ] Demostrar revocación inmediata de sesiones abiertas y compatibilidad de pool.
- [ ] Ejecutar C-X1…C-X18 y P-A…P-L en PostgreSQL descartable.
- [ ] Comparar C1b con B2 y emitir ADR/revisión de seguridad antes de M06.

Evidencia: `ESPECIFICACION_AUTORIZACION_DB_C1B_MEMBRESIA_SUCURSAL_PRE_DDL_2026-12-21.md`. Diseño lógico; no hay SQL ejecutable, tabla de principals, roles ni policies creadas.


## Evaluación operativa C1b: pooling y revocación — 21/12/2026

Se incorporó [EVALUACION_OPERATIVA_C1B_POOLING_REVOCACION_CONTAMINACION_2026-12-21.md](EVALUACION_OPERATIVA_C1B_POOLING_REVOCACION_CONTAMINACION_2026-12-21.md). C1b requiere que session_user identifique un login exclusivo por membresía+sucursal en cada backend. Session pooling es compatible en principio si conserva ese login. Transaction pooling solo queda como hipótesis si autentica y separa backends por usuario individual; cualquier usuario backend forzado/compartido invalida C1b. Se agregaron gates C-POOL-01…C-POOL-10 para alternancia sin contaminación, revocación de conexiones abiertas, límites de capacidad, rotación y failover. No se seleccionó proveedor/pooler, no se fijó SLA numérico y no se ejecutó PostgreSQL/PgBouncer. C1b sigue sin aprobación y M06 permanece bloqueado.

## Matriz neutral de proveedores PostgreSQL y pooling — 21/12/2026

Se agregó `docs/MATRIZ_REQUISITOS_PROVEEDORES_POSTGRESQL_POOLING_C1B_2026-12-21.md`. Define 12 gates eliminatorios G-01…G-12 para identidad backend individual, ausencia de usuario compartido, no suplantación, RLS, revocación de sesiones abiertas, capacidad, aislamiento de workers, continuidad, extensiones y soporte. Incluye matriz funcional/comercial, método documental y técnico, plantilla de preguntas al proveedor y evidencia pública preliminar de Neon, Supabase, AWS RDS Proxy y Google Cloud SQL. Los servicios se mantienen como referencias, no shortlist ni selección. La evidencia pública no aprueba C1b; las pruebas de session_user, contaminación y revocación siguen pendientes. No se ejecutó PostgreSQL ni se creó DDL; M06 bloqueado.