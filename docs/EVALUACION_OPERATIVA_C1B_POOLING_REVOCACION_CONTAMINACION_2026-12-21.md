# Evaluación operativa C1b: pooling, identidad, revocación y contaminación — 21/12/2026

**Estado:** evaluación documental y diseño de pruebas. No selecciona proveedor, pooler ni modo de pooling. No crea roles, credenciales, DDL, SQL ejecutable ni fixture. No se ejecutó PostgreSQL ni PgBouncer.

## 1. Conclusión ejecutiva

C1b solo conserva su propiedad de seguridad si la identidad PostgreSQL autenticada sigue siendo exclusiva de la combinación (business_id, membership_id, branch_id) en cada conexión backend que ejecuta SQL.

- **Pooling de sesión:** compatible en principio si el backend se autentica como el principal individual, no existe usuario backend forzado compartido y la revocación cierra las sesiones asociadas.
- **Pooling de transacción:** no queda descartado por definición. Puede conservar identidad si cada conexión backend se autentica y se agrupa por usuario PostgreSQL individual, sin compartirla entre principals distintos. Debe demostrarse en la versión/configuración real.
- **Pooling de sentencia:** no se considera apto para C1b en esta etapa.
- **Credencial backend común:** incompatible. Si el pooler fuerza una única cuenta backend, PostgreSQL verá esa cuenta como session_user y no distinguirá membresías.
- **Revocación:** bloquear nuevos logins no invalida por sí solo las sesiones ya abiertas. Se necesita cierre de clientes del pooler, cierre de backends y revalidación de permisos.
- **Escala:** los principals crecen aproximadamente con membresías activas × sucursales habilitadas. Las conexiones deben tener límites globales y por identidad.

C1b sigue siendo candidato no aprobado. La compatibilidad con transaction pooling es una hipótesis verificable, no una garantía de cualquier proveedor.

## 2. Identidad que observa PostgreSQL

PostgreSQL define session_user normalmente como el usuario que inició la conexión. current_user puede cambiar por SET ROLE y durante SECURITY DEFINER. Por eso C1b usa session_user como identidad autenticada.

La garantía presupone:
1. Cada principal C1b tiene un login PostgreSQL distinto.
2. Runtime no puede ejecutar SET SESSION AUTHORIZATION para suplantar otro login.
3. Ningún principal es superusuario ni recibe privilegios equivalentes.
4. El pooler no sustituye el usuario cliente por un backend compartido.
5. Ninguna función privilegiada expone una vía para cambiar o falsificar identidad.

Fuentes oficiales: [PostgreSQL System Information Functions](https://www.postgresql.org/docs/current/functions-info.html), [SET ROLE](https://www.postgresql.org/docs/17/sql-set-role.html), [SET SESSION AUTHORIZATION](https://www.postgresql.org/docs/18/sql-set-session-authorization.html).

## 3. Pooling: escenarios

### 3.1 Sesión

El backend queda asignado al cliente hasta que se desconecta. En principio, la identidad autenticada permanece fija durante esa sesión.

Condiciones:
- autenticación backend como login exclusivo de membresía+sucursal;
- sin usuario backend forzado común;
- reset de estado antes de reutilizar una conexión;
- cierre de conexiones frontend y backend al revocar;
- límites medidos de conexiones concurrentes y ociosas.

Riesgo: un pool por principal puede acumular conexiones ociosas. Min/max pool, lifetime, idle timeout y reconexión deben impedir multiplicar conexiones por la cardinalidad total de principals.

### 3.2 Transacción

En transaction pooling, el backend se asigna durante una transacción y vuelve al pool al terminar. La documentación de PgBouncer advierte que el backend puede reutilizarse después para otro cliente y que ciertas características de sesión no están disponibles.

**Caso potencialmente seguro:** el pooler autentica al backend con el mismo login PostgreSQL individual del cliente y mantiene pools separados por usuario backend. Un backend autenticado como A puede atender transacciones sucesivas de A, pero nunca B/C/D. session_user seguirá siendo A.

**Caso inseguro:** la configuración fuerza un usuario backend común o conecta siempre con una cuenta runtime compartida. session_user será ese usuario común. C1b no puede reconstruir la identidad de cada membresía. Se rechaza.

La prueba debe consultar session_user directamente en PostgreSQL en cada transacción. No basta con que los logs del pooler muestren el usuario cliente.

La aplicación tampoco puede depender de estado de sesión no soportado: SET/RESET no rastreados, tablas temporales persistentes, cursores hold, advisory locks de sesión o PREPARE/DEALLOCATE SQL. Las funciones RLS deben derivar identidad del principal autenticado y de datos autoritativos, no de GUCs falsificables.

Fuentes: [PgBouncer pooling modes](https://www.pgbouncer.org/features), [PgBouncer configuration](https://www.pgbouncer.org/config), [PgBouncer FAQ](https://www.pgbouncer.org/faq.html).

### 3.3 Usuario backend forzado

Si el pooler configura un usuario backend común, C1b no sirve por ese camino. No se reconstruye identidad mediante SET ROLE desde un rol miembro de múltiples principals, GUCs, application_name, parámetros del cliente o etiquetas del pool de aplicación.

Si el proveedor solo ofrece ese tipo de endpoint, C1b se descarta para ese endpoint.

## 4. Cardinalidad y capacidad

Definiciones para medir, no valores asumidos:
- M: membresías activas.
- B_m: sucursales habilitadas para cada membresía m.
- P = suma de B_m para todas las membresías: principals C1b activos.
- c_p: máximo de conexiones backend simultáneas por principal.
- C_max = suma de c_p: cota teórica si todos los pools alcanzan su máximo.

No debe asignarse un pool máximo alto a cada principal. Medir límites globales por base de datos, por usuario y por instancia de pooler. PgBouncer documenta max_user_connections y límites por base de datos; advierte que conexiones backend retenidas pueden impedir la disponibilidad inmediata de capacidad para otro pool.

Métricas:
- principals totales/activos por tenant;
- conexiones frontend, backend, idle, active y waiting;
- conexiones por usuario backend y por DB;
- latencia p50/p95/p99 de adquisición;
- tiempo de autenticación y reconexión;
- errores por límites;
- pools vacíos retenidos y tiempo de liberación;
- impacto de rotación masiva, failover y sincronización concurrente.

La prueba de carga debe cubrir comercios pequeños, medianos y grandes, múltiples sucursales, usuarios concurrentes y ráfagas. Los tamaños se derivarán de escenarios de negocio aprobados, no se inventan aquí.

## 5. Revocación: cuatro operaciones distintas

1. **Bloquear nuevas autenticaciones:** deshabilitar login/credencial y evitar nuevas conexiones.
2. **Cerrar clientes del pooler:** desconectar conexiones frontend del principal revocado.
3. **Cerrar conexiones backend:** terminar sesiones PostgreSQL existentes, incluidas las ociosas retenidas en el pool.
4. **Invalidar autorización:** cambios de membresía, rol, permiso, sucursal o estado SaaS deben denegar la siguiente sentencia protegida aunque la conexión siga abierta.

PostgreSQL documenta pg_terminate_backend para terminar una sesión por PID. Requiere privilegios adecuados y debe comprobarse la terminación efectiva, no solo el envío de la señal. No desconecta por sí sola el cliente del pooler ni impide reconexiones.

No otorgar pg_signal_backend, superusuario ni administración de roles al runtime comercial. La revocación privilegiada, si fuera necesaria, pertenece a un servicio técnico separado, acotado y auditado.

Fuente: [PostgreSQL System Administration Functions](https://www.postgresql.org/docs/current/functions-admin.html).

### 5.1 SLA

Antes de producción debe aprobarse un SLA desde el commit de revocación hasta:
- denegación de la siguiente sentencia protegida en toda conexión abierta;
- cierre de sesiones frontend/backend cuando corresponda;
- eliminación de credenciales en caches y pools;
- propagación a todas las instancias de pooler.

No se asigna un número arbitrario. Debe medirse el peor caso bajo carga, failover y desconexión temporal del pooler.

## 6. Prueba anti-contaminación

Crear una fixture nueva e independiente de la fixture GUC histórica, únicamente cuando exista PostgreSQL descartable y configuración real del pooler.

Identidades:
- A: tenant X, membresía A, sucursal 1.
- B: tenant X, membresía B, sucursal 1; permisos distintos de A.
- C: tenant X, membresía A, sucursal 2.
- D: tenant Y, membresía D, sucursal 3.
- Worker técnico separado.

Secuencia:
1. Conectar A y comprobar session_user=A.
2. Ejecutar y finalizar transacción A.
3. Conectar B y comprobar session_user=B; alternar A/B/C/D repetidamente.
4. Forzar reutilización del backend físico y comprobar que un backend autenticado como A nunca atiende B/C/D.
5. Probar SET ROLE, RESET ROLE, GUCs, SET SESSION AUTHORIZATION y funciones autorizadas; ningún intento cambia la identidad de autorización.
6. Repetir con rollback, timeout, cancelación, prepared statements soportados y reconexión.
7. Ejecutar desde varias instancias/procesos de API.
8. Revocar B con conexión activa y otra idle; comprobar bloqueo de nuevos logins, denegación, cierre frontend/backend y ausencia de reconexión.
9. Revocar permiso de A sin revocar login; la siguiente sentencia debe fallar dentro del SLA.
10. Cambiar scope de C y repetir.
11. Reiniciar/failover del pooler y comprobar que no se hereda identidad.
12. Registrar evidencia sin exponer secretos.

Cada resultado debe registrar principal solicitado, usuario autenticado en pooler, session_user backend, PID, tenant/membership/branch resueltos, decisión de autorización, timestamps de revocación, versión/configuración del pooler y resultado reproducible.

Cualquier sentencia de A ejecutada bajo session_user=B, o viceversa, es fallo crítico y descarta esa configuración.

## 7. Ciclo de vida de principals

- Alta de membresía+sucursal: emitir principal y credencial individual.
- Cambio de sucursal/membresía: crear principal nuevo; no mutar identidad ya emitida.
- Baja: revocar credencial, cerrar clientes y backends, inactivar mapping.
- Rotación: solapamiento acotado y controlado, sin compartir login entre identidades.
- Restauración tenant: reconstruir desde autoridad de control y no revivir credenciales revocadas.
- Incidente: revocación de emergencia propagada a todos los poolers/nodos.

Secretos fuera de tablas comerciales y del frontend; administración desde servicio técnico aislado y auditable.

## 8. Criterios de descarte

C1b no supera el gate si:
- solo se ofrece usuario backend compartido;
- el pooler no garantiza backend aislado por login;
- no se puede observar session_user real;
- un backend de A puede reasignarse a B;
- no se cierran sesiones dentro del SLA;
- no existen límites globales suficientes;
- runtime necesita privilegios administrativos para revocar;
- cardinalidad de roles/conexiones/secretos excede límites medidos;
- aparece una sola contaminación en alternancia o revocación.

## 9. Comparación con B2

| Criterio | C1b | B2 |
|---|---|---|
| Identidad DB | Login individual por membresía+sucursal | Principal DB común y contexto firmado |
| Dependencia del pooler | Alta; no puede colapsar usuarios backend | Menor para identidad; debe transportar/verificar contexto por transacción |
| Credenciales | Crecen con membresías × sucursales | Menos logins; gestión de claves y rotación |
| Revocación | Credencial, frontend, backend y autorización | Revocación de membresía/contexto y ventana de validez |
| Riesgo dominante | Usuario backend común, contaminación y sesiones abiertas | Verificador criptográfico, claims, canonicalización y revocación |
| Estado | Candidato no aprobado | Candidato no aprobado |

No hay base para declarar ganador sin pruebas equivalentes de SQL arbitrario, carga, latencia, revocación y operación en el proveedor real.

## 10. Gates C-POOL

- C-POOL-01: documentar identidad frontend/backend y usuario forzado.
- C-POOL-02: demostrar separación por login PostgreSQL.
- C-POOL-03: demostrar session_user correcto en cada transacción.
- C-POOL-04: alternancia A/B/C/D sin contaminación.
- C-POOL-05: revocar conexiones frontend y backend activas/idle.
- C-POOL-06: invalidar permisos y sucursal dentro del SLA.
- C-POOL-07: demostrar límites globales, por usuario y DB bajo carga.
- C-POOL-08: rotación/failover sin resucitar credenciales.
- C-POOL-09: runtime sin privilegios de administración.
- C-POOL-10: comparar resultados con B2 en el mismo entorno.

Estos gates complementan C-X1…C-X18 y P-A…P-L; no los reemplazan.

## 11. Decisión de esta etapa

C1b permanece candidato condicionado, no aprobado. Se descarta toda variante que use una credencial backend compartida entre membresías/sucursales. Transaction pooling queda como posibilidad experimental solo si autentica y separa backends por principal individual y supera la prueba anti-contaminación.

No se seleccionan proveedor, pooler, modo definitivo, SLA numérico ni límites porque dependen de opciones comerciales aún no elegidas. Próximo paso: matriz neutral de requisitos para evaluar proveedores; después, con proveedor y entorno descartable, ejecutar la fixture nueva.

## Fuentes oficiales
- PostgreSQL: [System Information Functions](https://www.postgresql.org/docs/current/functions-info.html)
- PostgreSQL: [SET ROLE](https://www.postgresql.org/docs/17/sql-set-role.html)
- PostgreSQL: [SET SESSION AUTHORIZATION](https://www.postgresql.org/docs/18/sql-set-session-authorization.html)
- PostgreSQL: [System Administration Functions](https://www.postgresql.org/docs/current/functions-admin.html)
- PgBouncer: [Features](https://www.pgbouncer.org/features)
- PgBouncer: [Configuration](https://www.pgbouncer.org/config)
- PgBouncer: [FAQ](https://www.pgbouncer.org/faq.html)
