# Conciliación física del catálogo de permisos y del rol reservado

**Estado:** decisión de diseño documental; no es DDL ejecutable ni implementación.
**Base revisada:** `DICCIONARIO_FISICO_CORE_IDENTIDAD_TENANCY.md`, `DICCIONARIO_FISICO_GOBIERNO_IDENTIDAD_SESIONES.md`, matrices de permisos y políticas RLS.
**Objetivo:** conciliar los metadatos de los 202 permisos concretos con el esquema existente, impedir estructuralmente que permisos de plataforma entren en roles tenant y precisar la protección del rol reservado del titular sin crear entidades innecesarias.

## 1. Resultado del cotejo

La tabla global `permissions` ya está definida con:

- `id UUID` como PK.
- `code TEXT` único e inmutable una vez utilizado.
- `domain TEXT`, `action TEXT`, `description TEXT`.
- `is_sensitive BOOLEAN NOT NULL`.
- `is_active BOOLEAN NOT NULL`.
- `created_at TIMESTAMPTZ NOT NULL`.

Por tanto, no deben duplicarse `description`, `is_active` ni `created_at`. Tampoco debe renombrarse ni reutilizarse `is_sensitive`: sensibilidad de datos y clasificación especial de una capacidad son dimensiones diferentes.

La clasificación técnica de permisos agrega cuatro atributos normativos: `is_special`, `is_delegable`, `scope_type` y `segregation_policy`. Ninguno está definido actualmente como columna en el diccionario core. Se incorporan como metadatos del catálogo global, no como grants.

## 2. Definición conciliada de `permissions`

Se conserva una sola tabla global `permissions`, con las columnas existentes y estas adiciones:

| Columna | Tipo propuesto | Nulo | Regla |
|---|---|---:|---|
| `catalog_scope` | TEXT | No | `tenant` o `platform`; separa el catálogo comercial del plano de control |
| `is_special` | BOOLEAN | No | Clasificación de gobierno; no equivale a `is_sensitive` |
| `is_delegable` | BOOLEAN | No | Indica si puede delegarse por el gobierno comercial ordinario, sujeto a autoridad del actor |
| `scope_type` | TEXT | No | `tenant`, `branch`, `self`, `contextual` o `platform` |
| `segregation_policy` | TEXT | No | Código estable de política; no texto libre ni regla interpretada por el cliente |
| `updated_at` | TIMESTAMPTZ | No | Última modificación administrativa, generada por servidor |

Restricciones propuestas:

1. `CHECK (catalog_scope IN ('tenant','platform'))`.
2. `CHECK (scope_type IN ('tenant','branch','self','contextual','platform'))`.
3. Coherencia bidireccional: `catalog_scope='platform'` si y solo si `scope_type='platform'`.
4. Los códigos `platform.*` pertenecen exclusivamente a `catalog_scope='platform'`; los demás códigos del catálogo comercial pertenecen a `catalog_scope='tenant'`. No se aceptan prefijos de plataforma alternativos ni excepciones manuales.
5. `segregation_policy` debe ser no vacío y corresponder a un código controlado. La FK a un registro versionado se definirá cuando se cierre la etapa de políticas de segregación; no se inventa aquí una entidad ni se deja una FK sin destino.
6. `is_sensitive` e `is_special` se mantienen independientes. Un permiso puede ser sensible sin ser especial, y especial sin exponer columnas sensibles.
7. El catálogo se modifica exclusivamente mediante migraciones/proceso de plataforma. Los comercios no crean, renombran, reclasifican ni reactivan códigos.

Se añade una clave candidata `UNIQUE (id, catalog_scope)` para permitir una FK compuesta desde la proyección tenant.

## 3. Separación física del catálogo de plataforma

**Decisión:** mantener una única tabla global `permissions` con discriminador obligatorio `catalog_scope`, y separación estructural en las relaciones tenant. No se crea una segunda tabla de catálogo.

En `role_permissions` se incorpora:

| Columna | Tipo propuesto | Nulo | Regla |
|---|---|---:|---|
| `permission_catalog_scope` | TEXT | No | Default `tenant`; CHECK fijo a `tenant` |

La FK simple actual `permission_id -> permissions(id)` se reemplaza por la FK compuesta:

- `FOREIGN KEY (permission_id, permission_catalog_scope) REFERENCES permissions(id, catalog_scope)`.
- El CHECK de `permission_catalog_scope` solo admite `tenant`.

Esto hace imposible asociar por FK un permiso `platform` a `role_permissions`, aun cuando alguien intente insertar su UUID. El servicio y RLS siguen validando tenant, estado activo, autoridad de delegación y ámbito; la FK no reemplaza esos controles.

## 4. Delegabilidad y permisos especiales

- `is_delegable=false` impide concesión por API comercial a roles ordinarios o personalizados.
- `is_special=true` exige la autoridad adicional de delegación especial definida en la política de seguridad, además de `is_delegable=true` cuando la concesión sea comercial delegada.
- Ningún permiso `platform` puede ser delegable por un comercio.
- La excepción de `titular_operativo` no es delegación tenant: es una proyección de sistema, versionada y ejecutada por onboarding/transferencia. Solo puede contener capacidades comerciales del titular; nunca `platform.*` ni `security.*`.
- La clasificación no concede permisos por sí sola. La autorización efectiva sigue dependiendo de la asignación vigente del rol, la membresía, el tenant, la sucursal, el sujeto propio y el recurso contextual.

## 5. Protección física de `titular_operativo`

El esquema actual `roles` solo distingue `is_system_template`; ese indicador identifica plantillas, pero no basta para proteger un rol reservado exclusivo del sistema.

Se propone ampliar `roles` con:

| Columna | Tipo propuesto | Nulo | Regla |
|---|---|---:|---|
| `system_role_key` | TEXT | Sí | NULL para roles comerciales ordinarios; valor reservado `titular_operativo` para el rol del titular |

Invariantes:

1. `system_role_key` solo admite NULL o `titular_operativo`; el rol reservado debe tener `is_system_template=true`.
2. Índice único parcial por `(business_id, system_role_key)` cuando no sea NULL: un único rol reservado por comercio.
3. El código interno del rol reservado es estable y no puede ser renombrado por un usuario tenant.
4. Se agrega a `membership_roles` un origen de asignación controlado (`tenant_admin` o `system_ownership`). El CHECK y un trigger/servicio transaccional impiden que `system_ownership` se use para roles ordinarios o que el rol reservado se asigne mediante `tenant_admin`.
5. El servicio comprueba que la membresía asignada coincide con `owner_membership_id` del período vigente en `business_ownership_periods`. La transferencia reemplaza la asignación dentro de la misma transacción que cambia la titularidad.
6. Se agrega a `role_permissions` un origen de concesión (`tenant_delegation` o `system_projection`). Solo el proceso de sistema puede usar `system_projection`, y únicamente para el rol reservado y permisos comerciales permitidos.
7. Un trigger/servicio impide editar, desactivar, borrar o reasignar manualmente el rol reservado y su composición. La modificación del conjunto inicial requiere migración/versionado de sistema, auditoría y transacción.
8. La autoridad de gobierno del Propietario sigue derivándose de `business_ownership_periods`; no se simula mediante `security.*` en el rol.

Los nombres de columnas de origen son propuestas físicas y deberán integrarse en el diccionario core y el de gobierno antes de generar DDL.

## 6. Qué queda cerrado y qué no

**Cerrado en esta etapa documental:**

- No duplicar `description`, `is_active` ni `created_at`.
- Mantener `is_sensitive` separado de `is_special`.
- Añadir metadatos explícitos `catalog_scope`, `is_special`, `is_delegable`, `scope_type`, `segregation_policy` y `updated_at`.
- Mantener un catálogo global único, con discriminación tenant/plataforma.
- Impedir por FK compuesta que `role_permissions` tenant apunte a permisos de plataforma.
- Proteger `titular_operativo` con clave de rol reservado y origen de asignación/concesión controlado.

**Pendiente antes del DDL:**

1. [x] Especificar el registro versionado de políticas y mapear los 202 permisos a clases mínimas en `REGISTRO_VERSIONADO_POLITICAS_SEGREGACION.md` y `MATRIZ_SEGREGACION_POR_PERMISO.md`. Permanecen pendientes los umbrales, reglas por dominio y contrato de aprobaciones.
2. Cerrar la representación de permisos parametrizados de informes mediante códigos concretos o relación cerrada permiso-recurso.
3. Definir la matriz completa de CHECK, índices, triggers, grants y predicados RLS, incluyendo comportamiento de migraciones y concurrencia.
4. Convertir estas decisiones en DDL y pruebas PostgreSQL solo después de cerrar las políticas RLS generales pendientes.

**Límite de esta entrega:** no se creó SQL ejecutable, migración, backend, API, seed ni autorización desplegada. Esta conciliación es especificación física para la siguiente revisión.


## 7. Registro versionado de políticas de segregación

Se cierra la especificación en [REGISTRO_VERSIONADO_POLITICAS_SEGREGACION.md](REGISTRO_VERSIONADO_POLITICAS_SEGREGACION.md). La columna `permissions.segregation_policy` referencia un catálogo global y cerrado de clases de control. Las reglas efectivas se configuran en versiones tenant, con umbrales y aprobaciones por permiso/operación. Los comercios pueden endurecer la base de plataforma, nunca debilitarla. Las versiones publicadas son inmutables y cada operación conserva la versión evaluada.

Se distingue expresamente este mecanismo de `security_alert_policy_versions`, que gobierna escalamiento de alertas y no aprobación transaccional. Se reutiliza `audit_events` para trazabilidad, pero cada dominio debe conservar la autorización operativa vinculada a su transacción.

La definición documental y la asignación de clase mínima a los 202 permisos están cerradas como propuesta; permanecen pendientes los valores iniciales por operación/moneda, las reglas completas por dominio, el contrato de aprobaciones por dominio y la decisión de segundo autorizador para comercios unipersonales. No hay DDL ni motor desplegado.


La asignación de clase mínima para cada código está documentada en [MATRIZ_SEGREGACION_POR_PERMISO.md](MATRIZ_SEGREGACION_POR_PERMISO.md).

La clase mínima por permiso y su activación concreta se documentan en [MATRIZ_SEGREGACION_POR_PERMISO.md](MATRIZ_SEGREGACION_POR_PERMISO.md) y [MATRIZ_DISPARADORES_APROBACIONES_POR_OPERACION.md](MATRIZ_DISPARADORES_APROBACIONES_POR_OPERACION.md). Los umbrales comerciales y el cotejo final de campos de aprobación permanecen pendientes.


## 8. Permisos separados de aprobación para reversos

Se incorporan dos códigos al catálogo comercial:

- `sales.cancel.approve`: autoriza aprobar la cancelación de una venta cuando la política exige segundo actor; no permite solicitar ni ejecutar la cancelación.
- `supplier_payments.reverse.approve`: autoriza aprobar una reversión de pago a proveedor cuando la política exige segundo actor; no permite solicitar ni ejecutar la reversión.

Se reutilizan `sales.cancel` y `supplier_payments.reverse` para la capacidad de solicitar/ejecutar el efecto compensatorio. La aprobación queda en permisos distintos, con `is_special=true`, alcance `branch` y segregación `second_actor_conditional`. Se delegan únicamente mediante autoridad especial explícita; no se incluyen por defecto en plantillas. El actor aprobador debe ser distinto del solicitante y del ejecutor. La aprobación no concede ejecución, ni la ejecución concede aprobación.

El catálogo y la matriz técnica quedan con 202 códigos concretos. No se agrega entidad ni se cambia la estructura física de `permissions`; solo se amplía el catálogo de códigos y su clasificación documental. No es seed SQL ni autorización desplegada.
