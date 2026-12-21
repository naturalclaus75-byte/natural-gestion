# Decisión de arquitectura: contexto autenticado para PostgreSQL RLS

**Fecha:** 20/12/2026  
**Estado:** decisión adoptada: requisito de resistencia a SQL arbitrario bajo la credencial runtime común. Prototipo B obligatorio; comparación con C. No es DDL, código ejecutable ni aprobación M06.

## 1. Problema que debe resolverse

La matriz RLS y la especificación de autenticación proponen establecer el tenant/actor/sucursal mediante variables locales de transacción (SET LOCAL). Esto evita que el contexto persista al devolver la conexión al pool, pero una GUC personalizada no autentica su contenido: un principal que pueda ejecutar SQL arbitrario con el rol runtime puede sustituir el valor y consultar filas de otro tenant.

La limitación está demostrada en tests/postgresql/rls_integrity_harness/03_guc_spoof_boundary.sql. El resultado esperado de esa fixture no es un test aprobado: documenta una frontera de confianza.

Hay que separar tres amenazas:
- **Cliente web/Android malicioso:** no debe tener credenciales PostgreSQL ni conexión directa.
- **SQL arbitrario/inyección bajo la credencial runtime:** el atacante puede ejecutar sentencias en la sesión de la API, pero no controla el proceso ni sus secretos.
- **API/host runtime completamente comprometido:** el atacante controla el proceso y potencialmente sus credenciales/secretos. No se debe afirmar que RLS por sí sola resiste esta amenaza.

## 2. Alternativas

### A. GUC simple establecida por API

- API valida identidad, membresía, permisos y sucursales; luego ejecuta SET LOCAL.
- Policies comparan business_id/branch_id con el contexto.
- Ventaja: sencilla, de bajo costo y compatible con pool transaccional.
- Límite: no protege frente a SQL arbitrario ejecutado como runtime, porque ese rol puede cambiar la GUC.
- Condición de uso: aceptar explícitamente que la seguridad tenant depende de consultas parametrizadas, ausencia de SQL arbitrario y control exclusivo de la conexión por API.

### B. Contexto firmado y validado por PostgreSQL

- API emite un sobre de contexto firmado que incluye como mínimo tenant, actor/principal, sucursal o conjunto de sucursales, versión de membresía/permisos, instante de emisión/expiración, identificador de solicitud y nonce.
- La policy no confía en campos GUC separados. Verifica la firma del sobre y obtiene de él los claims; firma inválida, expiración, claim ausente o formato incorrecto falla cerrado.
- El mecanismo criptográfico, canonicalización, custodia/rotación de claves, revocación y verificación deben especificarse y probarse antes de SQL.
- Si se utiliza HMAC, el secreto compartido debe estar protegido contra lectura por runtime SQL ordinario; la función verificadora tendría privilegios mínimos, search_path cerrado y ACL restrictiva. La clave en proceso API implica que un runtime completamente comprometido puede firmar contexto nuevo.
- Ventaja: una inyección SQL que solo puede ejecutar sentencias con el rol runtime no puede ampliar tenant/sucursal modificando claims sin la clave.
- Límites: no protege frente a compromiso completo del proceso que posee la clave; requiere diseño criptográfico, funciones de verificación, rotación y pruebas. No debe inventarse un formato casero ni asumirse que una firma JWT estándar queda validada automáticamente por PostgreSQL.

### C. Identidad/rol PostgreSQL separado por tenant

- Cada conexión de negocio opera con un principal cuya autorización de base de datos queda limitada a un tenant; la API no puede elegir arbitrariamente otro rol mediante un parámetro del cliente.
- Ventaja: el límite tenant puede sobrevivir a SQL arbitrario bajo una credencial de un solo tenant.
- Costos/riesgos: gestión de roles/credenciales a escala, aprovisionamiento/revocación, pool y cachés por tenant, rotación, migraciones, workers y acceso consolidado. Un login común con membresía a todos los roles tenant no ofrece el aislamiento pretendido.
- La forma de obtener credenciales y de impedir que runtime asuma otro rol debe probarse; no basta con crear roles nominales.

## 3. Recomendación preliminar

Para un SaaS multiempresa con información comercial y financiera, recomiendo **no declarar suficiente la GUC simple si el objetivo incluye resistir SQL arbitrario/inyección bajo la credencial runtime**. Mantener la API como única puerta de entrada, pero estudiar primero el contexto firmado (B) como alternativa de menor complejidad operativa que credenciales por tenant; comparar con C mediante un prototipo de amenaza acotado.

Esta recomendación no equivale a aprobar B. Antes de elegir hay que especificar si el atacante puede ejecutar SQL arbitrario, si puede leer secretos del proceso, si puede ejecutar funciones concedidas, y qué impacto de compromiso de API se acepta.

## 4. Controles comunes obligatorios, cualquiera sea la alternativa

1. Web/Android nunca reciben credenciales PostgreSQL.
2. Runtime no es superusuario, dueño de tablas protegidas ni tiene BYPASSRLS; migraciones usan identidad separada.
3. RLS habilitado y forzado en tablas tenant-scoped; policies separadas por operación, con USING y WITH CHECK apropiados.
4. Tenant, actor, membresía, permiso y sucursal se resuelven desde información autoritativa; el cliente no elige claims.
5. Transacción y contexto limpios por solicitud; no se conserva estado al devolver conexiones al pool.
6. FK compuestas tenant-safe y validación de sucursal; RLS no sustituye integridad ni autorización de negocio.
7. Workers reciben contexto explícito, mínimo, acotado e idempotente; no heredan contexto de otra solicitud.
8. Funciones privilegiadas son excepciones documentadas, con propietario NOLOGIN mínimo, search_path fijo, ACL explícita y pruebas de no escape.
9. Tests positivos y negativos incluyen manipulación de contexto, tenant, sucursal, expiración, revocación, conexión reutilizada, workers y acceso a funciones.
10. La telemetría nunca registra tokens, claves, secretos ni sobres de contexto completos.

## 5. Pruebas de aceptación del prototipo

- Con contexto legítimo A, runtime ve únicamente A y las sucursales autorizadas.
- Cambiar GUCs de tenant/actor/sucursal sin firma válida no amplía el acceso.
- Alterar un claim firmado, cambiar el orden/canonicalización, omitir campos o usar firma incorrecta falla cerrado.
- Un contexto vencido o revocado no habilita operaciones.
- Un token de A no permite consultar B aunque el atacante conozca UUIDs.
- Reutilizar conexión tras COMMIT/ROLLBACK no conserva claims.
- SQL arbitrario con rol runtime no puede obtener la clave, crear un contexto firmado, asumir rol de otro tenant ni invocar funciones privilegiadas fuera de ACL.
- Funciones/triggers internos siguen limitados al tenant de la operación y no obtienen BYPASSRLS.
- Los resultados se repiten con roles reales y esquema físico representativo, no solo con la fixture sintética actual.

## 6. Decisión adoptada por el responsable del producto

**Decisión: SÍ.** El límite de seguridad de PostgreSQL debe resistir también a un atacante que consiga ejecutar SQL arbitrario/inyección SQL bajo la credencial común de runtime, siempre que no haya comprometido el proceso/host de la API.

- La GUC simple queda descartada como única barrera.
- Prototipar B1 (HMAC-SHA-256 con `pgcrypto`), considerar B2 asimétrica solo si hay extensión aceptable y comparar ambas posibilidades con C.
- La decisión no acepta A como única defensa; M06 sigue bloqueado hasta pruebas reproducibles.

La pregunta no es si los clientes reciben SQL (no lo reciben en ninguna alternativa); es qué sucede si una vulnerabilidad permite ejecutar SQL dentro de una conexión runtime ya autenticada.

## 7. Próxima etapa obligatoria: prototipo comparativo B vs. C

1. Definir un modelo de amenazas verificable y separar SQL arbitrario sin lectura de secretos de compromiso total del proceso API.
2. Especificar el sobre firmado: claims mínimos, serialización/canonicalización inequívoca, audiencia, versión, emisión/expiración, nonce/ID de solicitud y alcance de sucursales.
3. Evaluar algoritmos y bibliotecas mantenidas; no diseñar criptografía propia ni asumir validación JWT nativa en PostgreSQL.
4. Comparar custodia, rotación y revocación de claves sin decidir aún proveedor ni ubicación de secretos.
5. Diseñar verificación PostgreSQL con privilegios mínimos, `search_path` fijo, ACL restrictiva y sin exponer material secreto al rol runtime.
6. Evaluar pool transaccional, conexiones reutilizadas, workers, tareas programadas, operaciones offline y transacciones largas.
7. Para C, demostrar que el login runtime no puede asumir roles de otros tenants y cuantificar pool, credenciales, revocación, consolidación y operación.
8. Ejecutar los casos de aceptación de la sección 5 con esquema físico representativo y roles reales; registrar resultados reproducibles.
9. Comparar B y C por aislamiento probado, complejidad operativa, recuperación, rendimiento, rotación y respuesta ante incidentes.

**Gate:** no seleccionar implementación final, generar DDL ni habilitar M06 hasta que el prototipo pruebe que SQL arbitrario bajo runtime no puede cambiar de tenant/sucursal, leer secretos, firmar contexto nuevo ni invocar funciones privilegiadas fuera de ACL.

## 8. Límites de la decisión

No se eligió proveedor de identidad, proveedor de pagos, almacenamiento, infraestructura, región ni custodia definitiva de claves. La aprobación de B como primera alternativa de prototipo no cierra esas decisiones ni aprueba la implementación final. Este documento no contiene SQL ejecutable, no crea roles ni políticas y no habilita DDL/M06.


## 9. Hallazgo de viabilidad criptográfica — 21/12/2026

La revisión de documentación oficial de PostgreSQL confirma que `pgcrypto` ofrece `hmac(data, key, type)`, pero la sección de limitaciones del módulo PGP indica que no soporta firma digital. Por tanto, no debe suponerse que `pgcrypto` verifica Ed25519/JWS asimétrico.

La primera candidata concreta de prototipo será **B1: HMAC-SHA-256 con `pgcrypto`**, con clave compartida entre API y verificador DB. La copia DB solo será legible por el propietario NOLOGIN de una función verificadora de privilegio mínimo; runtime podrá invocar la función, pero no leer la clave ni modificar el registro de claves. El sobre se vinculará a backend PID y transaction ID obtenidos por PostgreSQL dentro de la transacción, para impedir replay entre conexiones/transacciones.

B1 introduce una dependencia de confianza explícita en los administradores/host de DB, que podrían acceder a la copia de clave. Si ese riesgo no se acepta, B1 se descarta y se evalúa una extensión asimétrica mantenida y soportada o la alternativa C. No se adopta `pgsodium` como dependencia por defecto: Supabase desaconseja nuevos usos y anuncia deprecación.

Fuentes consultadas:
- PostgreSQL `pgcrypto`: https://www.postgresql.org/docs/current/pgcrypto.html
- Supabase `pgsodium`: https://supabase.com/docs/guides/database/extensions/pgsodium

Esta conclusión no aprueba B1, no selecciona proveedor ni custodia de claves, no genera DDL y no habilita M06. El detalle está en `PLAN_PROTOTIPO_CONTEXTO_RLS_FIRMADO_VS_ROLES_TENANT.md` y `CONTRATO_VERIFICADOR_CONTEXTO_HMAC_RLS_PRE_DDL.md`.


## 10. Gate criptográfico adicional para B1

Aunque pgcrypto calcule HMAC, B1 no puede aprobarse usando una comparación cuyo tiempo dependa de los bytes coincidentes. Se exige una primitiva constant-time de longitud fija, mantenida y soportada por el proveedor. No se acepta una comparación casera en PL/pgSQL ni asumir que la igualdad bytea/SQL es constant-time. Si no se identifica y revisa esa primitiva, B1 se descarta y se continúa con B2 o C. M06 permanece bloqueado.
