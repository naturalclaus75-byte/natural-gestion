# Especificación de autorización DB para C1b — membresía+sucursal — 21/12/2026

**Estado:** diseño lógico previo a DDL. No agrega tablas ni roles físicos, no define SQL ejecutable y no aprueba C1b. Depende de proveedor/pooler y de pruebas PostgreSQL reales.

## 1. Propósito

C1b propone que cada sesión de runtime tenga un principal fijo por (business_id, membership_id, branch_id). Esta especificación analiza cómo ese principal podría hacer cumplir permisos comerciales en PostgreSQL además de aislamiento tenant/sucursal.

El diseño debe resistir SQL arbitrario ejecutado bajo las credenciales de esa sesión, dentro del alcance de la base de datos. No protege frente a compromiso total del proceso/API que pueda obtener credenciales privilegiadas, ni frente a un administrador de base de datos hostil.

## 2. Modelo de identidad

El principal PostgreSQL se autentica mediante credencial individual y se vincula a un registro protegido con:
- nombre/identificador de principal DB;
- tenant (business_id);
- membresía (membership_id);
- sucursal fija (branch_id);
- estado activo/revocado;
- versión de credencial y fecha de rotación;
- fecha de alta y auditoría administrativa.

El vínculo es inmutable para una credencial: cambiar tenant, membresía o sucursal exige revocar el principal anterior y emitir otro. No se permite reutilizar una misma sesión para otro contexto.

La identidad se obtiene de session_user (o de una garantía equivalente demostrada por el proveedor). current_user, GUC, parámetros, headers y campos enviados por el cliente no son fuente de identidad.

### 2.1 Alternativas de registro

| Opción | Ventaja | Riesgo / gate |
|---|---|---|
| Registro protegido de principals DB (candidato) | Revocación, estado, mapping y auditoría explícitos | Requiere una entidad interna y un owner/servicio privilegiado protegido |
| Convención de nombre de rol | Menos objetos de mapping | Nombre limitado, parsing frágil, rotación y revocación menos expresivas; no debe codificar datos sensibles |
| Metadata/comentario de rol | No agrega tabla | Comentarios no son una interfaz de autorización robusta y requieren privilegios de catálogo |
| Roles compartidos por sucursal | Menos logins | No distinguen usuarios ni permisos individuales; insuficiente |

No se elige todavía la opción de registro. Si se agrega una entidad de principals, será infraestructura de autenticación/autorización, no una entidad comercial ni una tabla accesible a tenants. Debe incorporarse al inventario físico y a la matriz de seguridad antes del DDL.

## 3. Resolución de autorización por sentencia

La función conceptual principal_can(permission_code, row_scope) no acepta tenant, membresía o sucursal como argumentos autoritativos. Los deriva del principal autenticado y valida:

1. El principal existe, está activo y no está revocado.
2. El tenant está operativo y coincide con el principal.
3. La membresía existe, pertenece al tenant, está activa y corresponde al usuario autenticado.
4. La sucursal pertenece al tenant.
5. El alcance de la membresía permite esa sucursal:
   - all_branches: la sucursal fija está habilitada;
   - selected_branches: existe vínculo activo en membership_branches.
6. La asignación de rol está vigente en membership_roles.
7. Cada rol pertenece al mismo tenant.
8. El permiso existe, está activo y tiene catalog_scope='tenant'.
9. El permiso requerido está concedido por al menos un rol vigente, respetando la semántica de unión de roles múltiples.
10. Si el permiso es especial, se exige además la excepción/aprobación de dominio aplicable; la presencia del permiso no omite la regla de segundo actor.
11. El estado SaaS permite la operación de escritura; el principal comercial no puede alterar ni consultar grants internos de plataforma para auto-reactivarse.

La función devuelve únicamente una decisión booleana o código de denegación mínimo; nunca entrega al caller el conjunto de permisos de otra membresía.

## 4. Aplicación a RLS y grants

### 4.1 Predicados de fila

- Toda tabla T exige tenant exacto y permiso de acción de la membresía.
- Toda tabla B agrega igualdad exacta con el branch fijo del principal.
- H/T y H/B heredan el scope del evento fuente; no se deduce por el nombre de la tabla.
- T/B y T/H/B usan un discriminador físico inmutable y validado; no se permite que el caller lo cambie para ampliar visibilidad.
- Una tabla mixta de origen/destino no concede acceso a ambos extremos a cualquier principal. Debe separar filas por extremo o exponer solo metadata mínima común.
- Las filas G no usan un tenant ficticio; sus grants son mínimos y las entidades de plataforma permanecen fuera del runtime comercial.

### 4.2 Permisos por acción

Cada acción SQL que pueda producir efecto de negocio debe mapearse a un permiso canónico existente:
- SELECT: permiso de lectura correspondiente.
- INSERT: permiso de alta/creación o ejecución de flujo.
- UPDATE: permiso de modificación/transición específico; USING valida la fila anterior y WITH CHECK la fila resultante.
- DELETE: denegado por defecto; cuando exista, requiere permiso explícito y regla de retención/compensación.

El mapa tabla/acción→código debe ser cerrado y versionado. No se permite comodín, prefijos interpretados dinámicamente ni permiso de lectura implícito por tener permiso de escritura. Los permisos platform.* nunca se resuelven desde roles tenant.

### 4.3 Columnas sensibles

RLS es control de filas, no de columnas. Para costos, márgenes, datos personales, contacto, fondos, auditoría y otros campos sensibles:
- no conceder SELECT indiscriminado sobre la tabla base;
- usar grants por columna, vistas seguras o separación física de datos sensibles;
- las vistas deben impedir acceso directo a la tabla base y conservar el filtro de tenant/branch;
- no confiar en ocultar campos solo en frontend o API;
- probar SELECT explícito de columnas, SELECT *, JOIN, subconsulta, vista, función y exportación.

La viabilidad de permisos dinámicos por membresía para columnas es un gate de C1b. Si exige vistas por cada combinación de rol/permiso, comparar complejidad y costo con B2.

## 5. Funciones auxiliares y riesgo de SECURITY DEFINER

Una función de autorización que lee tablas protegidas puede necesitar un contexto de ejecución separado. No se aprueba una función genérica privilegiada por defecto.

Si se demuestra necesaria:
- owner NOLOGIN separado y sin acceso operativo fuera del propósito;
- SECURITY DEFINER solo en la función mínima, con search_path fijo y seguro;
- pg_temp al final y esquemas no confiables excluidos;
- revocar EXECUTE de PUBLIC y concederlo explícitamente;
- sin SQL dinámico basado en texto del caller;
- sin argumentos caller-controlled para tenant/membership/branch;
- no devolver datos ni enumerar permisos ajenos;
- evitar recursión de RLS mediante un repositorio de identidad de acceso controlado, sin crear bypass general;
- pruebas de SET ROLE, SET SESSION AUTHORIZATION, vistas, triggers, funciones anidadas, search_path, objetos temporales, errores y cambios de owner.

El uso de SECURITY DEFINER no debe ocultar una credencial BYPASSRLS disponible al runtime.

## 6. Revocación y sesiones abiertas

La autorización debe reevaluarse en cada sentencia sensible o mediante un mecanismo con invalidación demostrablemente inmediata. No se admite caché local sin límite.

Eventos que deben surtir efecto:
- suspensión/revocación de membresía;
- retiro de rol o permiso;
- cambio de alcance de sucursal;
- revocación del principal DB;
- suspensión contractual SaaS;
- desactivación de sucursal;
- compromiso/revocación de dispositivo o sesión de identidad.

La revocación de credencial impide nuevas conexiones, pero puede no cerrar sesiones ya abiertas. El prototipo debe probar la invalidación de sesiones existentes, cancelación de transacciones, conexiones idle, prepared statements y pool. Se debe fijar un SLA de revocación antes de producción.

## 7. Operación offline

La identidad local del dispositivo no es autoridad DB. Cuando Android sincroniza:
- API autentica usuario/dispositivo y recupera el tenant/membresía/branch originales;
- revalida el estado actual de membresía, permiso, scope, idempotencia y suscripción;
- selecciona principal C1b exacto para el branch de la operación;
- nunca cambia una operación de branch para hacerla entrar en el scope actual;
- una revocación posterior a la creación se resuelve según la política temporal offline ya aprobada; no se acepta por reloj local.

Una operación offline no puede reutilizar el principal de otro usuario o sucursal.

## 8. Pruebas de autorización por permiso

Agregar a C-X1…C-X18:

| ID | Caso | Resultado |
|---|---|---|
| P-A | Dos membresías de la misma sucursal tienen permisos distintos | Cada principal obtiene solo sus capacidades |
| P-B | Membresía sin sales.read ejecuta SELECT directo de ventas | Denegado |
| P-C | Membresía con sales.read pero sin sales.create intenta INSERT/confirmación | Lectura permitida; escritura denegada |
| P-D | Membresía con permiso de lectura pero sin permiso sensible intenta leer columna de costo/contacto | Columna denegada |
| P-E | Rol A concede permiso y rol B no; unión de roles vigentes | Permitido según unión documentada |
| P-F | Se revoca el único rol que concedía el permiso con sesión abierta | Denegado dentro del SLA |
| P-G | Se revoca un permiso en un rol, pero otro rol vigente lo concede | Permanece permitido según semántica de unión |
| P-H | Permiso especial presente sin excepción/segundo actor requerido | Operación denegada |
| P-I | Principal tenant intenta usar permiso platform.* | Denegado por catálogo, FK/grants y policy |
| P-J | SQL arbitrario consulta role_permissions o mapeo de otro tenant | No puede leer ni modificar datos ajenos |
| P-K | Función de autorización se invoca con parámetros falsificados | No puede suplantar otra identidad |
| P-L | Runtime intenta ejecutar DDL, GRANT, TRUNCATE o crear función | Denegado |

Pruebas completas requieren PostgreSQL real y roles reales; no se consideran aprobadas por inspección estática.

## 9. Costo operativo y comparación con B2

C1b aumenta el número de principals y pools potenciales aproximadamente en función de membresías activas × sucursales autorizadas. Deben medirse:
- límite de roles/logins y conexiones del proveedor;
- tamaño del catálogo y costo de autenticación;
- pool por identidad y branch, comportamiento de PgBouncer/proxy;
- rotación de credenciales sin interrumpir operaciones;
- sesiones abiertas y revocación;
- informes consolidados y workers;
- onboarding/offboarding de usuarios y sucursales;
- restauración de tenant y reconstrucción de principals;
- sincronización offline y operaciones reintentadas.

B2 usa un principal DB común y necesita un verificador de contexto firmado robusto, pero evita una credencial por usuario+sucursal. No es automáticamente más seguro: depende de la calidad criptográfica, soporte del proveedor, implementación de verificación y resistencia a SQL arbitrario. La decisión requiere pruebas comparables de ataque, latencia, escalabilidad y operación.

## 10. Gates de salida

1. Confirmar proveedor, versión, pooler y autenticación por principal individual.
2. Definir y aprobar el registro de principals o alternativa verificable.
3. Definir catálogo cerrado tabla/acción→permiso, y estrategia de columnas sensibles.
4. Diseñar owner/funciones de autorización sin bypass general.
5. Demostrar revocación de sesiones abiertas y ausencia de contaminación de pool.
6. Resolver casos mixtos H/T, X/T, transferencias, fondos, archivos, alertas e informes.
7. Ejecutar C-X1…C-X18 y P-A…P-L en entorno descartable.
8. Comparar C1b con B2 mediante resultados reproducibles.
9. Revisión independiente de seguridad y ADR.
10. Solo entonces considerar DDL productivo y M06.

**Conclusión:** C1b es más completo que C1 porque distingue membresías y sucursales, pero aún no demuestra que el proveedor/pooler lo soporte de forma viable ni que pueda imponer todos los permisos y columnas sensibles sin complejidad excesiva. No se elige mecanismo ni se ejecuta SQL en esta etapa.
