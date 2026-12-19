# Ficha física de configuración por sucursal — `branch_settings`

**Fecha:** 19/12/2026  
**Estado:** especificación de alcance, integridad y comportamiento; cierre de columnas y tipos físicos condicionado a la ficha autoritativa de `business_settings`. No es DDL ni implementación.

## 1. Propósito y fuente normativa

`branch_settings` contiene únicamente excepciones de configuración expresamente habilitadas para una sucursal. No es una copia de `business_settings`, no define un segundo conjunto autónomo de parámetros y no convierte toda configuración comercial en configurable por sucursal.

La regla funcional vigente en `docs/MODELO_DE_DATOS.md` es:

- La sucursal hereda el valor del comercio cuando no existe una excepción explícita.
- Una excepción solo puede existir para una clave declarada como sobrescribible por sucursal.
- `allow_negative_stock` se define exclusivamente en `business_settings`, se aplica uniformemente a todas las sucursales y no admite override.
- La configuración de productos por sucursal pertenece a `product_branch_settings`; no debe duplicarse en esta tabla.

## 2. Identidad, ámbito y clave

| Atributo | Definición |
|---|---|
| Entidad | `branch_settings` |
| Ámbito | B — sucursal, siempre dentro de un tenant |
| Clave lógica | `(business_id, branch_id, key)` |
| PK declarada por la matriz maestra | `(business_id, branch_id, key)` |
| Padre | `branches`, mediante pertenencia compuesta tenant/sucursal |
| Cardinalidad | Una excepción vigente por clave y sucursal |
| Borrado | Sin borrado físico ordinario; eliminar una excepción significa volver a heredar, con auditoría |

La FK debe ser compuesta: `(business_id, branch_id) REFERENCES branches(business_id, id)`. No se admite una FK aislada a `branches.id` como sustituto de la garantía tenant-safe. La clave primaria declarada ya impide duplicar la misma clave dentro de la misma sucursal.

## 3. Contrato de resolución de valores

Para una clave `K` y una sucursal `S` del comercio `B`, la API resuelve:

1. Verificar que `K` exista en el catálogo de configuración y esté marcada como sobrescribible por sucursal.
2. Buscar una excepción vigente para `(B,S,K)`.
3. Si existe, validar y devolver su valor.
4. Si no existe, resolver el valor vigente de `business_settings` para `(B,K)`.
5. Si la clave no tiene valor comercial definido ni default documentado, devolver ausencia explícita; no inventar un valor ni convertir NULL en cero/false.

La precedencia es estrictamente sucursal → comercio → default documentado. Una excepción no debe alterar el valor general ni propagarse a otras sucursales. Cambiar el valor general no sobrescribe ni elimina excepciones existentes.

## 4. Catálogo de claves y prohibición de overrides

La autorización para sobrescribir no se infiere del nombre de la clave ni de que exista una fila. Debe provenir de un catálogo/contrato central de claves que indique, como mínimo, tipo de dato, ámbito permitido, validación, default y sensibilidad.

Reglas confirmadas:

- `allow_negative_stock`: solo comercio; prohibido en `branch_settings`.
- Configuración específica de producto/sucursal (habilitación, mínimo de advertencia, reposición y ubicación): usar `product_branch_settings`, no esta entidad.
- Cualquier otra clave: no habilitar override hasta cotejarla con el contrato físico de `business_settings` y aprobar expresamente su ámbito.

No se encontró en los documentos revisados un catálogo exhaustivo y autoritativo de claves sobrescribibles. Por ello esta ficha no inventa una lista de claves ni habilita overrides implícitos.

## 5. Columnas: cierre parcial y dependencia pendiente

La matriz maestra fija la clave compuesta `(business_id, branch_id, key)`. La ficha preliminar de `business_settings` está en `docs/DICCIONARIO_FISICO_CONFIGURACION_COMERCIO.md`; propone una representación canónica `value_json JSONB` escalar, pero aún no la aprueba ni cierra la FK concreta a `currency_definitions`. La representación de ambas entidades debe aprobarse conjuntamente. En consecuencia, se cierra el siguiente núcleo lógico, pero no se certifican nombres/tipos finales de columnas de payload:

| Campo lógico | Nulabilidad | Requisito |
|---|---:|---|
| `business_id` | NOT NULL | Tenant propietario; parte de PK y FK |
| `branch_id` | NOT NULL | Sucursal; parte de PK y FK |
| `key` | NOT NULL | Clave estable; parte de PK |
| Valor de configuración | NOT NULL para una excepción presente | Debe usar exactamente la representación y validación compatibles con `business_settings`; tipo SQL aún no aprobado |
| Metadatos de creación/actualización | Según convención compartida | Timestamps generados por servidor; no aceptar marcas del cliente |

**Bloqueo explícito:** antes de generar DDL, aprobar conjuntamente `value_json JSONB` (recomendación preliminar) o columnas tipadas, cerrar el catálogo tipado de claves y cotejar la FK de moneda. No se crea una estructura paralela incompatible.

Si el contrato final utiliza filas de valor tipado, debe existir una sola representación canónica por clave y validación server-side; no permitir valores ambiguos en varias columnas simultáneas. Si utiliza JSON, el esquema/validador por clave debe ser cerrado y versionado. La elección queda pendiente del cotejo mencionado.

## 6. Restricciones e índices

Cerrado documentalmente:

- PK compuesta `(business_id, branch_id, key)`.
- FK compuesta tenant-safe a `branches(business_id,id)`.
- No duplicados para la misma clave de la misma sucursal.
- Índice de acceso por la PK para resolver una clave concreta.
- Índice adicional por `(business_id, branch_id)` solo si las consultas de carga completa de configuración lo justifican; no se declara obligatorio sin plan de consultas.
- No se define CHECK de valores hasta disponer del catálogo tipado y de la representación física.
- No se permite una fila para claves de ámbito exclusivamente comercio.

No se requieren relaciones polimórficas ni FK a una tabla de configuración genérica.

## 7. Mutabilidad, auditoría y concurrencia

`branch_settings` es configuración mutable, no ledger comercial. Los cambios deben:

- Validarse en servidor contra tenant, sucursal, permiso y catálogo de claves.
- Registrar actor, instante, clave y valores anterior/nuevo en el mecanismo de auditoría común, con minimización de datos sensibles.
- Ejecutarse en una transacción; la escritura no puede cambiar `business_id`, `branch_id` ni `key` de una fila existente.
- Ser idempotentes cuando el endpoint admita reintentos.
- No modificar snapshots de ventas, pedidos, cobros ni otras operaciones históricas.
- Permitir retirar una excepción para volver a heredar el valor comercial, conservando evidencia de la modificación. No se borra físicamente la fila de auditoría.

La concurrencia de edición debe resolverse con control optimista (versión/ETag o equivalente) o serialización en el servicio; no se acepta “última escritura gana” silenciosa para cambios administrativos concurrentes. El mecanismo exacto se alinea con el contrato de auditoría/API, aún no implementado.

## 8. RLS, permisos y frontera de confianza

Perfil aplicable según `docs/INVENTARIO_FISICO_Y_PERFILES_RLS.md` y `docs/MATRIZ_POLITICAS_RLS.md`:

- SELECT: tenant activo y sucursal dentro del alcance autorizado del actor.
- INSERT/UPDATE: API/servicio con permiso de configuración, tenant derivado de identidad autenticada y sucursal validada como perteneciente al comercio.
- DELETE físico: denegado en runtime ordinario. Retirar override mediante operación controlada/auditable.
- Las claves de pertenencia no pueden alterarse mediante UPDATE.
- El cliente no decide el tenant ni obtiene acceso por enviar un `business_id` o `branch_id`.
- Las políticas SQL deben usar contexto autenticado fijado por backend; una GUC suministrada por el cliente no es credencial ni frontera de autenticación.
- La autorización debe comprobar tanto el permiso de configuración como el alcance de la sucursal. Tener acceso a una sucursal no concede por sí solo permiso para modificar settings.

La matriz RLS actual agrupa `business_settings` y `branch_settings` bajo “permiso de configuración”; el código atómico exacto y los predicados `USING/WITH CHECK` por rol/operación siguen pendientes. No se inventa aquí un código de permiso.

## 9. Pruebas de aceptación requeridas

| ID | Caso | Resultado esperado |
|---|---|---|
| BS-01 | Leer clave sin override | Devuelve valor efectivo de comercio |
| BS-02 | Crear override permitido | Solo cambia la sucursal objetivo |
| BS-03 | Leer clave con override | Devuelve valor de sucursal |
| BS-04 | Modificar valor general | No altera overrides existentes |
| BS-05 | Retirar override | Vuelve a heredar el valor comercial |
| BS-06 | Crear override de `allow_negative_stock` | Rechazo |
| BS-07 | Crear override para clave no catalogada | Rechazo |
| BS-08 | Referenciar sucursal de otro tenant | Rechazo por FK/servicio |
| BS-09 | Actor sin permiso de configuración | Rechazo |
| BS-10 | Actor con permiso pero sin alcance a la sucursal | Rechazo |
| BS-11 | Reintentar la misma modificación | Sin duplicar auditoría/efecto |
| BS-12 | Dos ediciones concurrentes incompatibles | Conflicto explícito; no sobrescritura silenciosa |
| BS-13 | Cambiar configuración después de una venta | Snapshot histórico permanece igual |
| BS-14 | Intentar cambiar tenant/sucursal/clave de una fila | Rechazo |

Estas pruebas son criterios documentales; no se ejecutaron en PostgreSQL.

## 10. Dependencias para el cierre físico completo

1. Aprobar y completar `business_settings`: representación de valores, defaults, catálogo de claves, FK de moneda, constraints, auditoría y RLS.
2. Definir el catálogo de claves con ámbito `business` o `branch_override`, tipo, validador, default, sensibilidad y compatibilidad.
3. Cotejar cada clave contra reglas funcionales y eliminar cualquier duplicación con `product_branch_settings`.
4. Fijar la representación física compartida del valor y entonces completar columnas, CHECK, índices y migración.
5. Desglosar RLS por tabla/rol/operación y ejecutar pruebas con roles runtime reales.

## 11. Dictamen

`branch_settings` deja de estar sin definición funcional/relacional: quedan documentados propósito, PK, FK tenant-safe, herencia, límites de override, mutabilidad, auditoría, RLS conceptual y 14 pruebas de aceptación. **No queda cerrada como diccionario físico completo** porque la representación del valor y el catálogo de claves dependen de cerrar primero `business_settings`. No se generó SQL/DDL, no se modificó PostgreSQL, no se ejecutó el harness ni se habilitó M06.
