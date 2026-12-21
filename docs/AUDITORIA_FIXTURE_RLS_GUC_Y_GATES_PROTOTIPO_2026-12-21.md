# Auditoría de la fixture PostgreSQL RLS/GUC y gates del prototipo — 21/12/2026

**Estado:** revisión estática de scripts y documentación. No se ejecutó PostgreSQL, no se modificó DDL y no se aprobó M06.

## 1. Alcance revisado

Se revisaron los siete archivos de `tests/postgresql/rls_integrity_harness/`:

- `00_setup.sql`
- `01_positive.sql`
- `02_expected_rejection.sql`
- `03_guc_spoof_boundary.sql`
- `04_expected_missing_context_rejection.sql`
- `90_cleanup.sql`
- `run.sh`

También se contrastaron con el contrato pre-DDL `docs/CONTRATO_VERIFICADOR_CONTEXTO_HMAC_RLS_PRE_DDL.md` y el plan comparativo `docs/PLAN_PROTOTIPO_CONTEXTO_RLS_FIRMADO_VS_ROLES_TENANT.md`.

## 2. Dictamen

La fixture es una **prueba sintética de referencia del patrón GUC simple**, no un prototipo del contexto autenticado adoptado. Su valor actual es demostrar el riesgo de confiar en una GUC que el rol runtime puede modificar y conservar pruebas básicas de RLS, privilegios y trigger diferido.

No demuestra resistencia a SQL arbitrario bajo el rol runtime común. No contiene sobre firmado, MAC, registro de claves, verificador, comparación constant-time, revocación, membresía versionada ni vinculación PID/transacción. No debe usarse como evidencia positiva de B1, B2 o C.

## 3. Hallazgos

### F-01 — La autoridad de tenant proviene directamente de una GUC modificable
**Severidad:** bloqueante para cualquier uso como diseño vigente.

Las policies y el trigger leen `ng_test.business_id` mediante `current_setting`. El script `03_guc_spoof_boundary.sql` cambia ese valor bajo `ng_rls_harness_runtime` y consulta el historial del otro tenant. La prueba es coherente con su propósito: demuestra que el contexto no está autenticado.

**Acción:** conservarla únicamente como prueba negativa de la alternativa descartada. No reutilizar este patrón como fuente de identidad o alcance.

### F-02 — La prueba positiva no valida un contexto autenticado
**Severidad:** bloqueante para afirmar que B1 está probado.

`01_positive.sql` verifica filtrado por tenant/sucursal con GUCs cargadas directamente, limpieza transaccional, lectura transversal del validador dentro del tenant y rechazo del cambio de unidad base ante historial. Esas aserciones pueden ser útiles como baseline, pero no demuestran integridad de claims ni resistencia a manipulación del contexto.

**Acción:** cuando exista un verificador, reemplazar la fuente de autoridad de las policies por su salida tipada. Mantener pruebas separadas para aislamiento de sucursal, tenant, ledger y trigger.

### F-03 — No hay superficie criptográfica ni de claves en la fixture
**Severidad:** bloqueante para B1.

No existen tablas de claves, ACL sobre secretos, parser canónico, HMAC, comparación MAC, key id, rotación, revocación, expiración ni pruebas de falsificación/replay.

**Acción:** no añadir una comparación improvisada en PL/pgSQL. Primero resolver la disponibilidad de una primitiva constant-time mantenida y permitida por el proveedor. Si no existe, descartar B1 y evaluar B2/C.

### F-04 — El validador de integridad no equivale al verificador de contexto
**Severidad:** alta.

La función `guard_product_base_unit()` es un trigger `SECURITY DEFINER` de propósito acotado: consulta historial y rechaza una modificación estructural. Su propietario técnico tiene SELECT sobre el historial y está sujeto a RLS/FORCE RLS en la fixture. Esto no implementa ni acredita la autenticación de tenant/actor/scope.

**Acción:** mantener separados el verificador de contexto y los validadores de invariantes de dominio. Revisar individualmente cada función privilegiada, su propietario, ACL, search_path, tablas consultadas y efectos.

### F-05 — La cobertura de amenazas es deliberadamente parcial
**Severidad:** alta.

La fixture usa dos tablas sintéticas y no reproduce el esquema físico de NaturalGestion. No cubre las 202 entidades, las siete tablas del diseño de integridad mencionado en su README, FK tenant-safe, permisos atómicos, funciones de negocio, workers, storage, colas ni concurrencia representativa.

**Acción:** no extrapolar resultados a tablas o módulos no incluidos. El futuro prototipo debe empezar con un conjunto mínimo representativo y ampliar su cobertura por dominio después de demostrar la frontera de identidad.

### F-06 — El runner no puede demostrar por sí mismo que la base es descartable
**Severidad:** alta, prevención operativa.

El README advierte que debe usarse una base descartable, pero `run.sh` solo exige `DATABASE_URL` y `psql`. La precondición es documental: el runner no identifica ni verifica que el destino sea descartable. El setup aborta si encuentra los roles de la fixture, pero eso no es una protección suficiente contra apuntar por error a otra base.

**Acción:** antes de cualquier ejecución futura, incorporar un mecanismo explícito de confirmación y una comprobación visible de identidad de la base. Aun así, la confirmación no sustituye la creación de una base temporal dedicada. No ejecutar este runner contra producción, staging compartido ni datos reales.

### F-07 — Las pruebas de permisos y RLS son locales a la fixture
**Severidad:** alta.

El setup comprueba algunas propiedades de roles, propiedad, EXECUTE y FORCE RLS. Es una buena base de prueba, pero no audita membresías de roles, privilegios heredados, ACL de PUBLIC, default privileges, objetos homónimos, extensiones, ni todas las vías indirectas de invocación de funciones privilegiadas.

**Acción:** ampliar las pruebas de ACL y resolución de nombres en el prototipo; verificar el estado efectivo con introspección PostgreSQL, no solo con el texto de los GRANT.

### F-08 — No hay evidencia de ejecución
**Severidad:** bloqueante para declarar cualquier prueba superada.

El README identifica los scripts como no ejecutados en este entorno. La revisión actual también fue estática. No se verificaron sintaxis, SQLSTATE reales, comportamiento de psql, versión PostgreSQL ni compatibilidad de pool.

**Acción:** mantener el estado «no ejecutado» hasta disponer de una base descartable compatible y conservar logs/resultados reproducibles.

## 4. Lo que sí queda respaldado por lectura estática

- El setup crea dos roles técnicos NOLOGIN, sin SUPERUSER, CREATEDB, CREATEROLE ni BYPASSRLS.
- Las dos tablas sintéticas habilitan y fuerzan RLS.
- El runtime recibe SELECT y UPDATE de una sola columna en products, y SELECT en inventory_history; no recibe DML sobre el historial.
- El trigger diferido rechaza el cambio de unidad base cuando encuentra historial del mismo producto dentro del tenant leído por la función.
- La prueba de contexto ausente ejecuta el UPDATE sin SET ROLE runtime, para que la fila llegue al trigger y se pruebe su rechazo fail-closed.
- El test de suplantación demuestra que cambiar la GUC permite cambiar el tenant visible. Este resultado es una demostración del defecto, no un resultado de aislamiento satisfactorio.

Estas son observaciones sobre el contenido de los scripts; no son resultados de ejecución.

## 5. Gates obligatorios antes del prototipo B1

1. Confirmar versión y proveedor PostgreSQL, extensiones permitidas y disponibilidad real de pgcrypto.
2. Identificar una implementación de comparación MAC constant-time, de longitud fija, mantenida, revisable y soportada por el proveedor. Si no existe, descartar B1.
3. Definir wire format binario/textual canónico, límites de tamaño y parser estricto; no firmar JSON ambiguo.
4. Demostrar aislamiento de la clave frente a runtime, incluyendo ACL efectivas, PUBLIC, herencia, funciones indirectas y acceso al esquema privado.
5. Definir propietario NOLOGIN mínimo y demostrar que el verificador no obtiene BYPASSRLS ni propiedad de tablas comerciales.
6. Vincular y probar el sobre a backend PID y transaction ID con la versión PostgreSQL y el pool elegidos.
7. Demostrar fail-closed ante GUC ausente, payload/MAC alterado, key id inválido/revocado, expiración, audiencia errónea, membresía revocada y scope de sucursal manipulado.
8. Probar que el verificador no es un oráculo de firma, no revela secretos y no produce efectos secundarios.
9. Ejecutar las pruebas con dos o más tenants, sucursales múltiples, roles equivalentes al runtime y evidencia reproducible.
10. Comparar B1, B2 y C; no degradar a GUC simple si B1 falla.

## 6. Próximo orden de trabajo

1. Mantener intacta la fixture histórica como baseline GUC.
2. Crear una especificación de prototipo aislado separada, con inventario de objetos, roles, ACL, escenarios de ataque y resultados esperados.
3. Resolver primero el gate de comparación constant-time y compatibilidad del proveedor; no escribir código criptográfico antes.
4. Solo después construir una fixture nueva, separada de la existente, para el mecanismo candidato que supere los gates.
5. Ejecutar y revisar resultados antes de extender el patrón a las 202 entidades o solicitar M06.

## 7. Estado de aprobación

- GUC simple como única barrera: **descartado**.
- Fixture actual: **baseline sintético no ejecutado**.
- B1 HMAC: **candidato no implementado; gate constant-time pendiente**.
- B2 asimétrico: **alternativa pendiente de soporte y revisión**.
- C roles/credenciales por tenant: **alternativa pendiente de prototipo**.
- DDL productivo y M06: **bloqueados**.


### F-09 — Advertencia de canal lateral documentada por pgcrypto
**Severidad:** gate bloqueante adicional para B1.

La documentación oficial de PostgreSQL indica que la implementación de pgcrypto no resiste ataques de canal lateral (sección F.26.8.3). La página documenta HMAC como función disponible, pero no certifica que su recorrido concreto tenga propiedades temporales aceptables. El ejemplo de descifrado no demuestra por sí solo una vulnerabilidad en HMAC; sí impide asumir resistencia temporal del módulo sin revisión específica.

**Acción:** no considerar suficiente un comparador constant-time externo. Revisar el camino HMAC concreto, biblioteca criptográfica, comparación, exposición temporal observable por el atacante y compatibilidad con el modelo de amenaza. Si no hay evidencia técnica suficiente, descartar B1 y evaluar B2/C. Fuente: https://www.postgresql.org/docs/current/pgcrypto.html (F.26.8.3).
