# Registro versionado de políticas de segregación de funciones

**Estado:** especificación funcional y física documental; no es DDL ni lógica desplegada.
**Dependencias:** `MATRIZ_TECNICA_CLASIFICACION_PERMISOS.md`, `CATALOGO_ATOMICO_PERMISOS.md`, `CONCILIACION_FISICA_CATALOGO_PERMISOS.md`, diccionarios de identidad/gobierno y auditoría.
**Propósito:** definir políticas mínimas de control por operación, umbrales, aprobación independiente, publicación versionada y trazabilidad, sin convertir la pertenencia a un rol en autorización suficiente.

## 1. Separación de conceptos

Se mantienen cuatro capas independientes:

1. **Permiso atómico:** capacidad que habilita a iniciar o ejecutar una acción. No significa que la acción esté aprobada.
2. **Clasificación global del permiso:** `permissions.is_special`, `is_delegable`, `scope_type` y `segregation_policy`. Define el control mínimo asociado al código.
3. **Política efectiva versionada del comercio:** concreta los disparadores, umbrales y requisitos de aprobación para las operaciones que correspondan. Puede endurecer la base de plataforma, nunca rebajarla.
4. **Autorización de la operación:** decisión vinculada a una operación concreta, su contenido inmutable y sus actores. Se registra en el dominio correspondiente; no se infiere de que el usuario tenga un permiso.

La política de alertas `security_alert_policies`/`security_alert_policy_versions` es independiente: regula detección y escalamiento de alertas, no aprobación de operaciones.

## 2. Catálogo global de clases de control

Se propone un catálogo global y cerrado `segregation_policy_definitions`, administrado por migración/plataforma. Cada permiso referencia una clave estable mediante `permissions.segregation_policy`.

Claves iniciales:

| Código | Significado mínimo |
|---|---|
| `none` | No añade segregación genérica; siguen vigentes permisos, alcance, auditoría de dominio y controles transaccionales. |
| `audit_only` | Requiere evento de auditoría con actor, objeto, motivo cuando aplique y resultado. |
| `second_actor_conditional` | Requiere aprobación de otro actor cuando se cumple el disparador o umbral configurado. |
| `second_actor_always` | Requiere aprobación previa de un actor distinto para toda operación alcanzada. |
| `two_approvers` | Requiere dos aprobadores distintos del ejecutor y entre sí. |
| `platform_controlled` | Acción exclusiva de plano de control/plataforma; nunca delegable por un comercio. |

La tabla de definiciones debe describir por código: si admite umbral, base de cálculo permitida, número mínimo de aprobadores, prohibición de autoaprobación, ámbito de aprobación y si el comercio puede endurecer parámetros. Las claves publicadas no se renombran ni reutilizan con otro significado. Una modificación semántica crea nueva clave o versión compatible.

No se introduce una clase que permita omitir controles obligatorios. `none` no desactiva controles definidos por el dominio ni la ley.

## 3. Modelo de datos propuesto

Se proponen cuatro entidades nuevas para configuración y versionado. No reutilizan las entidades de alertas.

### 3.1 `segregation_policy_definitions` — catálogo global

Ámbito G. Columnas conceptuales:

- `id UUID PK`, `code TEXT UNIQUE`, `name`, `description`.
- `allows_threshold BOOLEAN`, `minimum_approvers SMALLINT`.
- `requires_distinct_executor BOOLEAN`, `tenant_may_tighten BOOLEAN`, `is_active BOOLEAN`.
- `created_at`, `updated_at`.

Solo plataforma/migración puede crear o modificar definiciones. Las definiciones inactivas siguen disponibles para interpretar versiones históricas.

### 3.2 `business_segregation_policies` — raíz lógica tenant

Ámbito T. Una política lógica por comercio en v1, identificada como política operativa predeterminada. Columnas conceptuales:

- `id UUID PK`, `business_id UUID NOT NULL`, `code TEXT NOT NULL`, `name TEXT`, `is_active BOOLEAN`.
- `created_at`, `created_by_membership_id`, `updated_at`.
- UNIQUE `(business_id,id)` y UNIQUE `(business_id,code)`.

No se permite al cliente crear perfiles alternativos en v1. La raíz sirve para encadenar versiones y mantener una referencia estable desde el comercio.

### 3.3 `business_segregation_policy_versions` — versiones inmutables

Ámbito H/T. Cada modificación crea una versión completa nueva; nunca se sobrescribe una versión publicada.

Columnas conceptuales:

- `id UUID PK`, `business_id UUID NOT NULL`, `policy_id UUID NOT NULL`, `version_number INTEGER NOT NULL`.
- `status TEXT`: `draft`, `pending_approval`, `approved`, `scheduled`, `active`, `superseded`, `rejected`, `withdrawn`.
- `based_on_version_id UUID NULL`, `source_platform_release TEXT NOT NULL`.
- `effective_from TIMESTAMPTZ NULL`, `effective_to TIMESTAMPTZ NULL`.
- `created_by_membership_id UUID NOT NULL`, `approved_by_membership_id UUID NULL`, `approved_at TIMESTAMPTZ NULL`, `published_at TIMESTAMPTZ NULL`.
- `change_reason TEXT NOT NULL`, `content_hash TEXT NOT NULL`, `created_at TIMESTAMPTZ NOT NULL`.

Restricciones: UNIQUE `(business_id,policy_id,version_number)`; FK compuestas tenant-safe; una versión no puede aprobarse a sí misma; una versión activa debe tener vigencia válida y aprobación conforme a su clase de cambio. Las filas publicadas son inmutables. Corregir implica crear otra versión.

### 3.4 `business_segregation_policy_rules` — reglas por permiso/operación

Ámbito H/T, hijas de una versión concreta. Una regla identifica el permiso atómico afectado y su control mínimo efectivo.

Columnas conceptuales:

- `id UUID PK`, `business_id UUID NOT NULL`, `policy_version_id UUID NOT NULL`, `permission_id UUID NOT NULL`.
- `control_code TEXT NOT NULL`, FK a `segregation_policy_definitions(code)`.
- `trigger_basis TEXT NOT NULL`: `unconditional`, `amount`, `quantity`, `risk_level`.
- `threshold_value NUMERIC NULL`, `threshold_currency CHAR(3) NULL`.
- `required_approvers SMALLINT NOT NULL`, `approval_validity_seconds INTEGER NULL`.
- `aggregation_window_seconds INTEGER NULL`, `aggregation_key TEXT NULL`.
- `created_at TIMESTAMPTZ NOT NULL`.

La clave única de regla debe impedir duplicados para la misma versión y permiso. FK compuestas garantizan que la regla pertenece al comercio y que el permiso existe en el catálogo global. Las reglas publicadas son inmutables.

La política contiene el conjunto completo de reglas aplicables, no solo deltas. La ausencia de una regla no equivale a ausencia de control: el motor aplica el mínimo global derivado de la definición del permiso.

## 4. Umbrales y cálculo

- Los umbrales se evalúan en servidor sobre el importe/cantidad final de la operación, nunca sobre valores enviados como “total evaluado” por el cliente.
- El umbral monetario usa moneda explícita ISO 4217 y se compara solo con importes de esa moneda. No se comparan monedas distintas ni se convierte usando cotizaciones improvisadas. La conversión multi-moneda y su fuente oficial quedan pendientes de la política monetaria del producto.
- El disparador `amount` se activa cuando el importe elegible es **mayor o igual** al umbral.
- `quantity` requiere unidad y precisión definidas por el dominio; no se comparan unidades heterogéneas.
- `risk_level` solo admite niveles de una taxonomía cerrada del dominio/plataforma.
- Si una clase exige umbral y no existe uno válido para la moneda/unidad de la operación, el motor no degrada el control: bloquea la confirmación y devuelve configuración incompleta.
- La agregación anti-fraccionamiento solo se habilita con una clave de agrupación y ventana definidas por el dominio. No se suman operaciones no relacionadas ni se acepta una clave libre del cliente.
- No se fijan importes predeterminados arbitrarios. Los valores iniciales deben aprobarse por operación y por moneda antes de la puesta en marcha comercial.

## 5. Reglas de aprobación y segregación

1. El ejecutor y el aprobador deben ser personas/membresías activas distintas. Una misma persona con varios roles sigue siendo un solo actor.
2. Un aprobador debe tener permiso de aprobación específico, alcance de sucursal/tenant aplicable y autoridad vigente para esa clase de operación. Tener permiso de ejecución no implica permiso de aprobación.
3. En `two_approvers`, los dos aprobadores deben ser distintos entre sí y del ejecutor.
4. La aprobación es previa a confirmar/contabilizar el efecto. Una aprobación posterior no legitima retroactivamente una operación.
5. La aprobación queda vinculada a un snapshot/hash de los datos materiales. Si cambia importe, contraparte, sucursal, líneas, destino, moneda o cualquier campo relevante, se invalida y debe repetirse.
6. La aprobación tiene vencimiento y uso único. No puede reutilizarse para otra operación ni para una versión distinta del contenido.
7. La revocación de membresía, permiso, rol, alcance o sesión antes de la confirmación obliga a revalidar; una aprobación no conserva facultades revocadas.
8. Los procesos automáticos no se presentan como aprobadores humanos. Una excepción de emergencia debe tener flujo explícito, motivo, límites, caducidad y auditoría, sin desactivar los controles legales o de plataforma.
9. La operación no puede dividirse artificialmente para eludir el umbral; las reglas de agregación deben definirse por dominio y probarse.

## 6. Publicación, aprobación y cambios

- Toda versión comienza como borrador. Se valida completa, se compara con la versión vigente y se calcula su hash en servidor.
- El motor compara la versión propuesta con el mínimo de plataforma y la versión vigente. Un comercio puede endurecer controles, nunca reducir aprobadores, ampliar umbrales, eliminar segregación o cambiar un control obligatorio por uno inferior.
- Cambios que endurecen controles pueden aprobarse por un actor con autoridad de administración de políticas; si hay otro administrador activo disponible, se recomienda aprobación independiente. La excepción de comercio con una sola membresía debe quedar explícita y auditada.
- Un cambio que relaje el control vigente o la base de plataforma no puede publicarse por el comercio. Requiere cambio de política de plataforma, migración/versionado y aprobación de gobierno fuera del tenant.
- La publicación es atómica: versión, reglas completas, estado de la versión anterior y evento de auditoría quedan consistentes en una transacción.
- Se permite programar vigencia futura. El reloj de servidor determina activación; no se reescribe el pasado.
- Las operaciones iniciadas conservan la versión aplicada en su evaluación. Al confirmar, el servidor revalida vigencia, autorización y hash; no se acepta una aprobación creada contra una versión vencida salvo que la regla defina expresamente una ventana de transición.
- Rollback no modifica una versión histórica: crea una nueva versión cuyo contenido vuelve a un estado anterior, con nueva justificación, validación y aprobación.

## 7. Auditoría

Se reutiliza `audit_events` como libro común append-only. Se registran, como mínimo:

- creación y edición de borrador;
- comparación de cambios y resultado de validación;
- aprobación, rechazo, publicación, programación, activación, retiro y sustitución;
- intentos de debilitar la base de plataforma;
- cambio de umbral y regla;
- decisión del motor por operación: regla/versión aplicada, disparador evaluado, resultado, actores y motivo de denegación.

No se almacenan secretos ni copias completas de datos comerciales. El evento referencia IDs, versión, hash y valores de control necesarios. Los datos de aprobación operativa deben persistirse también en la entidad transaccional de cada dominio; `audit_events` no sustituye la integridad ni el estado de la operación.

## 8. RLS, grants e invariantes

- `segregation_policy_definitions`: G; lectura de runtime limitada a códigos/atributos necesarios; escritura solo plataforma/migración.
- Raíz, versiones y reglas tenant: T/H; aislamiento por `business_id`, FK compuestas, lectura y edición según permisos de seguridad/políticas; las versiones publicadas son solo lectura.
- El cliente nunca puede enviar `business_id`, `created_at`, `approved_at`, `published_at`, `effective_from` efectiva ni el estado final como autoridad.
- Ninguna operación comercial puede confirmarse si el motor no pudo resolver una política vigente y completa.
- El motor se ejecuta del lado servidor y no confía en UI, Android, reloj local, caché offline ni parámetros de cliente.
- La versión y regla aplicadas se guardan junto a la operación o su expediente de autorización.
- Los predicados RLS no reemplazan la evaluación de permisos, sucursal, segregación y aprobación previa.

## 9. Casos mínimos de aceptación

1. Ejecutor y aprobador son la misma persona con dos roles: denegar.
2. Aprobador distinto pero sin permiso específico o fuera de sucursal: denegar.
3. Importe exactamente igual al umbral: exigir aprobación.
4. Importe inferior al umbral: aplicar el control inferior definido, sin saltar auditoría.
5. Umbral sin moneda/unidad válida: bloquear confirmación.
6. Cambio de importe o contraparte después de aprobar: invalidar aprobación.
7. Aprobación expirada, reutilizada o con hash distinto: denegar.
8. Dos aprobadores iguales entre sí o iguales al ejecutor: denegar.
9. Membresía/rol/alcance revocado antes de confirmar: revalidar y denegar si perdió autoridad.
10. Comercio intenta aumentar el umbral o quitar un aprobador respecto del mínimo: rechazar publicación.
11. Nueva versión programada: versión anterior rige hasta el instante server-side de activación.
12. Reversión de configuración: crea nueva versión, no modifica la anterior.
13. Reintento idempotente de publicación: devuelve el mismo resultado; no duplica versión/evento.
14. Concurrencia de dos publicaciones: solo una puede convertirse en versión siguiente activa.
15. Caída del motor o ausencia de configuración: fail closed; no confirmar operación protegida.

## 10. Pendientes explícitos antes del DDL

1. [x] Conciliar los 200 códigos con su clase mínima en `MATRIZ_SEGREGACION_POR_PERMISO.md`. Esta asignación es documental; falta validar las reglas concretas por dominio y sus disparadores.
2. Definir valores iniciales de umbrales por operación, moneda/unidad y ventanas anti-fraccionamiento con criterios comerciales aprobados; no inventar valores.
3. [~] Definir anclajes tipados y campos lógicos de aprobación por dominio en `MATRIZ_DISPARADORES_APROBACIONES_POR_OPERACION.md`; cotejar campos existentes, FK concretas y alteraciones exactas antes del DDL.
4. [x] Definir el tratamiento unipersonal: puede publicar cambios que solo endurezcan la política con autenticación reciente, diff y auditoría; no puede autoaprobar operaciones que exijan segundo actor. El flujo extraordinario de plataforma queda separado y pendiente solo si el producto lo requiere.
5. Definir tipos PostgreSQL, FK compuestas, índices, triggers, grants, RLS, aislamiento y estrategia de migración.
6. Ejecutar pruebas PostgreSQL de concurrencia, idempotencia, no autoaprobación, no debilitamiento y revocación concurrente.

**Límite:** esta entrega no crea tablas, SQL, triggers, políticas RLS, endpoints ni motor de aprobación. Es una especificación para revisión física y aprobación antes de implementar.

La asignación explícita de clase mínima a cada permiso se encuentra en [MATRIZ_SEGREGACION_POR_PERMISO.md](MATRIZ_SEGREGACION_POR_PERMISO.md). Las clases `second_actor_always` y `two_approvers` permanecen disponibles, pero no se asignan a códigos actuales sin fundamento funcional que justifique imponerlas universalmente.


## 11. Matriz operativa de disparadores y persistencia

La asignación de disparadores por dominio, métricas, transiciones que siempre requieren aprobación, reglas anti-fraccionamiento, anclajes tipados de persistencia y tratamiento unipersonal se desarrolla en [MATRIZ_DISPARADORES_APROBACIONES_POR_OPERACION.md](MATRIZ_DISPARADORES_APROBACIONES_POR_OPERACION.md). No fija umbrales comerciales numéricos y no crea DDL.


## 12. Anclaje físico de aprobaciones por dominio

La política y sus reglas se referencian desde los expedientes tipados existentes según [COTEJO_FISICO_CAMPOS_APROBACION_POR_DOMINIO.md](COTEJO_FISICO_CAMPOS_APROBACION_POR_DOMINIO.md). La referencia a versión y regla usa FK compuestas con `business_id`, y la regla debe pertenecer a la versión exacta. Se reutilizan solicitante/aprobador/fecha ya presentes; se agregan hash, vencimiento y consumo solo donde falten. No se crea una tabla universal de aprobaciones ni se duplica `audit_events`.
