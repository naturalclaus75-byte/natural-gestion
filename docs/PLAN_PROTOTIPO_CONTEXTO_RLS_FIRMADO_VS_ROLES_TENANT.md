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
- Evaluar firma asimétrica: la API conserva la clave privada y PostgreSQL verifica con clave pública. Esto evita que el rol runtime necesite un secreto HMAC compartido.
- La selección del algoritmo y biblioteca queda pendiente de comprobar compatibilidad, mantenimiento, soporte PostgreSQL, rendimiento y revisión criptográfica. No se implementará criptografía casera ni se supondrá soporte nativo sin verificarlo.
- La clave privada nunca se almacena en tablas accesibles desde PostgreSQL ni se entrega al cliente. Las claves públicas y su estado se gestionan en un registro protegido.
- La rotación admite solapamiento temporal de claves públicas activas; la retirada de una clave invalida los sobres firmados con ella una vez transcurrida la ventana de transición.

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
