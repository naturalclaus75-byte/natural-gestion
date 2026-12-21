# Matriz neutral de requisitos para proveedores PostgreSQL y pooling — C1b — 21/12/2026

**Estado:** instrumento de evaluación previo a selección. No recomienda ni contrata proveedor. No supone que las características publicadas equivalgan a compatibilidad C1b. No crea DDL, credenciales ni infraestructura y no ejecuta pruebas.

## 1. Objetivo

Comparar proveedores administrados de PostgreSQL y sus rutas de conexión para determinar si pueden sostener un principal autenticado e inmutable por (business_id, membership_id, branch_id), sin contaminación entre usuarios, sucursales o tenants, y con revocación verificable.

La evaluación separa:
- motor PostgreSQL y versión;
- conexión directa;
- pooler administrado y modalidad;
- proxy/autenticación de identidad;
- servicios auxiliares y workers;
- controles operativos, soporte, costos y portabilidad.

Una etiqueta comercial como "pooling", "IAM auth", "serverless" o "compatible con PostgreSQL" no es evidencia suficiente para aprobar C1b.

## 2. Gates eliminatorios

Un proveedor/ruta queda **NO APTO para C1b** si no satisface cualquiera de estos gates:

| ID | Requisito obligatorio | Evidencia exigida |
|---|---|---|
| G-01 | Login PostgreSQL individual por principal C1b | Crear principals de prueba y consultar session_user desde backend real |
| G-02 | Backend no compartido entre principals diferentes | Diagrama/documentación del pooler y prueba de alternancia A/B/C/D |
| G-03 | No hay usuario backend forzado común | Configuración exportable y consulta session_user |
| G-04 | Runtime no puede suplantar otro login | Pruebas SET ROLE, SET SESSION AUTHORIZATION, GRANT, DDL y funciones |
| G-05 | RLS disponible y sin bypass para principals comerciales | Prueba de owner, superuser, BYPASSRLS, roles y grants |
| G-06 | Revocación de sesiones abiertas | Procedimiento soportado para frontend, backend y nuevas conexiones |
| G-07 | Autorización reevaluada ante revocación de membresía/rol/branch | Prueba de siguiente sentencia en conexión abierta |
| G-08 | Capacidad suficiente para la cardinalidad proyectada | Límites documentados de roles/logins, conexiones y pools; carga reproducible |
| G-09 | Aislamiento de workers y operaciones de plataforma | Identidades técnicas separadas, no accesibles desde runtime comercial |
| G-10 | Backup, PITR y restauración por tenant compatibles con el plano de control | Procedimiento, límites y prueba de que restaurar no revive contratos/credenciales revocados |
| G-11 | Versiones, extensiones y funciones necesarias soportadas | Matriz oficial de versión, región, extensiones y restricciones |
| G-12 | Acceso a evidencia y soporte de incidentes | Logs, métricas, auditoría y canal/SLA de soporte contratables |

Si el proveedor no revela cómo se autentica el backend o no permite observar session_user, el resultado es **no demostrado**, que para el gate equivale a no aprobar.

## 3. Matriz de comparación detallada

Calificar cada punto como **Cumple / Parcial / No cumple / No demostrado**, con URL, fecha de consulta, plan/región y observación. No asignar puntos a un dato desconocido.

### A. Identidad y autorización
- Principals/login PostgreSQL individuales a escala de membresía+sucursal.
- Nombre de usuario estable visible como session_user.
- Autenticación SCRAM/TLS o mecanismo equivalente soportado en backend.
- Compatibilidad con rotación individual sin identidad compartida.
- Capacidad de deshabilitar login y terminar sesiones ya abiertas.
- Restricciones para SET SESSION AUTHORIZATION, SET ROLE y privilegios administrativos.
- Capacidad de separar runtime, workers, migraciones, informes globales y soporte.

### B. Pooling y proxies
- Conexión directa disponible para migraciones y administración.
- Pooling de sesión disponible y comportamiento de identidad.
- Pooling de transacción disponible y aislamiento de backend por usuario.
- Pools separados por (database, user) u otra clave inequívoca documentada.
- Existencia de force_user, auth_user, usuarios de servicio o mecanismos equivalentes.
- Prepared statements, SET/RESET, temp tables, advisory locks, LISTEN/NOTIFY y cursores.
- Reacción a desconexión de cliente, backend, failover y reinicio del pooler.
- Límites por usuario, DB, pool, proxy, proyecto y región.
- Métricas de frontend/backend, conexiones pinned, idle, waiting, errores y saturación.

### C. Revocación y respuesta a incidentes
- Bloqueo de nuevas autenticaciones.
- Cierre de conexiones cliente en el proxy/pooler.
- Terminación de conexiones backend activas e idle.
- Invalidación de permisos y scope sin esperar reconexión.
- Propagación entre nodos, regiones, réplicas y poolers.
- Evidencia temporal para medir SLA de revocación.
- API administrativa para automatización y auditoría.
- Procedimiento de emergencia sin entregar privilegios al runtime.

### D. PostgreSQL, RLS y extensiones
- Versión mayor/menor y política de upgrades.
- RLS, FORCE ROW LEVEL SECURITY y restricciones de roles/owners.
- Roles NOLOGIN, grants por columna, vistas y SECURITY DEFINER seguro.
- Extensiones candidatas B2, versiones, disponibilidad por plan/región y permisos.
- Acceso a parámetros y catálogos requeridos.
- Compatibilidad con migraciones, pg_dump/restore, logical replication y herramientas.
- Restricciones sobre funciones de administración, terminación de sesiones y catálogos.

### E. Disponibilidad, continuidad y ubicación
- Regiones disponibles y ubicación efectiva de datos, backups y logs.
- Alta disponibilidad, failover y comportamiento de conexiones.
- Backups automáticos, PITR, retención, exportación y restauración.
- RPO/RTO contractuales y límites reales; no inferirlos de la etiqueta HA.
- Restauración selectiva de tenant o procedimiento de exportar/restaurar aislado.
- Cifrado en tránsito/en reposo y opciones de gestión de claves.
- Incidentes, historial de disponibilidad y status page.

### F. Capacidad y crecimiento
- Máximo de conexiones PostgreSQL por compute/tamaño.
- Máximo de clientes frontend y conexiones backend del pooler.
- Límites de roles/login y usuarios de autenticación.
- Coste por principal, secreto, conexión, pooler, proxy y operación administrativa.
- Escala vertical/horizontal y límites de CPU, RAM, IOPS, almacenamiento.
- Comportamiento al alcanzar límites: espera, cola, rechazo o degradación.
- Capacidad de aislar noisy neighbors y limitar por tenant.

### G. Costos y condiciones comerciales
- Precio base de instancia/compute.
- Almacenamiento, IOPS, backups, PITR y transferencia.
- Pooler/proxy dedicado y límites incluidos.
- Coste de autenticación/secret manager/rotación.
- Egress, soporte, alta disponibilidad y réplicas.
- Coste mensual estimado en tres escenarios de carga, con supuestos explícitos.
- Moneda, impuestos, facturación, forma de pago y variación de precios.
- Política de cambios de plan, límites y terminación de cuenta.

### H. Portabilidad y salida
- Acceso PostgreSQL estándar y herramientas de exportación.
- Extensiones propietarias y dependencias de APIs externas.
- Tiempo/costo estimado de migración a PostgreSQL autogestionado u otro proveedor.
- Exportación completa sin bloqueo contractual.
- Restauración de backup fuera del proveedor.
- Propiedad de dominio, certificados, claves y secretos.
- Plan de salida probado, no solo cláusula comercial.

## 4. Método de evaluación

### 4.1 Fase documental
Solicitar documentación oficial y respuesta escrita del proveedor. Registrar fecha, plan, región, versión, endpoint y modo exacto. Cada requisito debe citar URL o respuesta contractual.

### 4.2 Fase técnica
En un proyecto de prueba aislado:
1. Crear principals sintéticos A/B/C/D con tenants, membresías y sucursales diferentes.
2. Conectar por cada endpoint y modalidad que se pretenda usar.
3. Consultar session_user/current_user desde PostgreSQL.
4. Alternar transacciones y forzar reutilización de backend.
5. Probar revocación de conexión activa/idle y de permiso con sesión abierta.
6. Ejecutar intentos de suplantación y escalada.
7. Medir concurrencia, latencia, límites, failover y rotación.
8. Repetir con workers y credenciales técnicas separadas.
9. Guardar configuración, logs y resultados reproducibles sin secretos.

No usar datos reales de comercios ni producción.

### 4.3 Resultado
- **Apto C1b:** todos los gates eliminatorios aprobados y pruebas reproducibles.
- **Apto condicionado:** solo si el gap es explícito, mitigable y aceptado antes de producción; ningún gate de identidad/contaminación/revocación puede quedar condicionado.
- **No apto:** falla un gate eliminatorio.
- **No demostrado:** falta evidencia; no se trata como cumplimiento.

La comparación de costos y prestaciones se hace solo entre opciones que superen los gates de seguridad.

## 5. Evidencia pública preliminar: no equivale a aprobación

| Servicio/documentación | Hecho documentado | Lo que aún debe probarse para C1b |
|---|---|---|
| Neon PgBouncer | Pools separados por combinación usuario+DB; transaction pooling; límites agregados del compute | Escala de principals reales; session_user en backend en cada transacción; revocación frontend/backend; límites por pool al crecer usuarios |
| Supabase | Pooler compartido Supavisor con sesión/transacción; pooler dedicado PgBouncer en transacción; límites separados cliente/backend y conexiones directas | Cómo cada endpoint autentica y conserva login backend por principal; gestión de cientos/miles de logins; terminación de conexiones ya abiertas; límites exactos por rol y plan |
| AWS RDS Proxy | Pooling, autenticación de cliente con IAM o credenciales; conexión backend con Secrets Manager o IAM end-to-end; métricas de pinning | Identidad PostgreSQL efectiva backend por principal; límites de cuentas/secretos y cuotas; terminación por principal y efecto sobre conexiones abiertas; costo de IAM/secretos |
| Google Cloud SQL PostgreSQL | Pool de aplicación recomendado y límites de conexiones/instancia; cuotas por proyecto/instancia | Pooler administrado y modalidad concreta si se usa; si requiere PgBouncer autogestionado, quién lo opera; revocación de sesiones y backend identity a través de esa capa |

**Advertencia AWS:** la documentación de RDS Proxy indica un límite de hasta 200 secretos asociados por proxy cuando se autentica con secretos. Esto no debe interpretarse como límite universal de 200 usuarios PostgreSQL: el camino end-to-end IAM tiene un esquema distinto y requiere investigación específica. Se debe confirmar por escrito el límite aplicable a la arquitectura y región elegidas.

**Advertencia Google Cloud:** la guía consultada muestra pools en el lado de la aplicación y límites del servicio Cloud SQL. No se asume que Cloud SQL incluya un pooler administrado equivalente a PgBouncer; debe evaluarse si se opera una capa propia y sumar su costo/alta disponibilidad.

Fuentes oficiales consultadas:
- Neon, connection pooling: https://neon.com/docs/connect/connection-pooling
- Neon, choosing connection method: https://neon.com/docs/connect/choose-connection
- Supabase, pooling and limits: https://supabase.com/docs/guides/database/connecting-to-postgres/pooling-and-limits
- Supabase, connection methods: https://supabase.com/docs/guides/database/connecting-to-postgres
- AWS, RDS Proxy: https://docs.aws.amazon.com/AmazonRDS/latest/UserGuide/rds-proxy.html
- AWS, connecting to RDS Proxy: https://docs.aws.amazon.com/AmazonRDS/latest/UserGuide/rds-proxy-connecting.html
- Google Cloud SQL, manage connections: https://docs.cloud.google.com/sql/docs/postgres/manage-connections
- Google Cloud SQL, quotas: https://docs.cloud.google.com/sql/docs/postgres/quotas

## 6. Plantilla de respuesta del proveedor

Solicitar respuesta escrita, no solo comercial:

1. ¿Puede cada conexión backend PostgreSQL autenticarse con un login distinto por membresía+sucursal?
2. En cada modalidad de pooling, ¿qué valor devuelve SELECT session_user dentro de PostgreSQL?
3. ¿Se separan los pools por usuario PostgreSQL backend? ¿Existe configuración equivalente a force_user/auth_user?
4. ¿Puede un backend autenticado como usuario A ser asignado a una transacción de usuario B?
5. ¿Cómo se terminan conexiones frontend y backend de un usuario revocado, incluso si están idle?
6. ¿Qué API/documentación permite bloquear login, desconectar sesiones y verificar resultado?
7. ¿Cuántos roles/login PostgreSQL y credenciales se soportan por proyecto/instancia?
8. ¿Qué límites aplican a pools, usuarios, conexiones backend y clientes frontend?
9. ¿Qué funciones de PostgreSQL, RLS, grants por columna, SECURITY DEFINER y extensiones están restringidas?
10. ¿Qué pasa con identidad y sesiones durante failover, reinicio de pooler y restauración?
11. ¿Qué logs/métricas permiten probar aislamiento y medir revocación?
12. ¿Qué compromisos de soporte/SLA aplican a fallos de identidad, pooler y revocación?

## 7. Decisión y próximos pasos

No se selecciona proveedor ni se asigna puntuación comercial todavía. La evidencia pública sirve para descartar supuestos, no para certificar la propiedad de seguridad.

Orden de trabajo:
1. Mantener Neon, Supabase, AWS RDS Proxy y Google Cloud SQL como referencias de evaluación, no como shortlist definitiva.
2. Completar la matriz con planes/regiones y respuestas escritas solo cuando se definan requisitos de escala/costo.
3. Elegir dos opciones finalistas únicamente si superan documentalmente G-01…G-12.
4. Ejecutar la fixture C1b anti-contaminación y revocación contra endpoints reales de prueba.
5. Comparar C1b con B2 bajo el mismo threat model y carga.
6. Emitir ADR de selección o rechazo antes de M06.

**Estado final:** C1b no aprobado; B2 no aprobado; no hay proveedor elegido; no hay prueba PostgreSQL ejecutada; M06 sigue bloqueado.
