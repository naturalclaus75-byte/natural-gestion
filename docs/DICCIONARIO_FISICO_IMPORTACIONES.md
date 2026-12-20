# Diccionario físico preliminar — importaciones

**Estado:** especificación física preliminar; no es DDL ni implementación.  
**Ámbito:** `import_runs`, `import_rows` y su relación con `stored_files`, entidades de negocio, workers y auditoría.  
**Fuentes:** `RELEVAMIENTO_IMPORTACIONES_INFORMES_CATALOGO_BACKUPS.md`, `MATRIZ_ENTIDADES_POSTGRESQL.md`, `MATRIZ_RELACIONES_CLAVES_FORANEAS_RESTRICCIONES.md`, `MATRIZ_POLITICAS_RLS.md`, `INVENTARIO_FISICO_Y_PERFILES_RLS.md`, `MODELO_DE_DATOS.md` y `CONTRATO_OUTBOX_TRANSACCIONAL_Y_ORQUESTACION_COMERCIAL_2026-12-19.md`.

## 1. Dictamen y alcance

Las dos entidades ya forman parte del inventario de 202 entidades; esta ficha no agrega entidades ni altera el conteo:

- `import_runs`: cabecera del lote, contexto, archivo, tipo, mapeo, estado y resumen.
- `import_rows`: resultado individual de cada fila de origen, su acción, estado, errores/advertencias y referencia al resultado de negocio.

El proceso soporta cuatro tipos iniciales: productos, clientes, proveedores y stock inicial por sucursal. Los archivos de entrada admitidos son XLSX y CSV. La importación requiere plantilla o mapeo, validación completa, vista previa y confirmación explícita. No se ejecutan cambios por el solo hecho de seleccionar o analizar un archivo.

La importación no es una segunda fuente de verdad: los cambios confirmados se escriben en las tablas y ledgers del dominio correspondiente. Las tablas de importación conservan la trazabilidad del lote y de cada fila, no duplican productos, clientes, proveedores, existencias ni movimientos.

## 2. `import_runs` — cabecera del lote

**Ámbito:** X/T.  
**Clave conceptual:** `id`; toda relación tenant-scoped debe incluir `business_id`.

Responsabilidades:

- Identificar un lote de importación y su tenant.
- Registrar actor solicitante, membresía, origen/dispositivo cuando corresponda y sucursal explícita para operaciones que la requieren.
- Declarar el tipo de importación y versión de plantilla/contrato de mapeo.
- Identificar el archivo por metadatos y huella criptográfica; referenciar `stored_files` cuando el archivo se conserve como objeto privado.
- Registrar el mapeo aprobado, opciones de interpretación y política de actualización confirmada.
- Controlar validación, vista previa, confirmación, ejecución, resultado y retención.
- Proveer correlación e idempotencia de solicitud para que reintentos técnicos no creen lotes ni efectos duplicados.

### 2.1 Campos funcionales candidatos

| Campo lógico | Requisito / regla |
|---|---|
| `id` | Identificador UUID del lote. |
| `business_id` | Obligatorio; tenant propietario. |
| `branch_id` | Nullable solo para importaciones de alcance comercio; obligatorio para stock inicial. Debe pertenecer al mismo tenant. |
| `import_type` | Catálogo cerrado inicial: `products`, `clients`, `suppliers`, `opening_stock`. |
| `status` | Estado controlado por transición; ver §5. |
| `source_file_id` | Referencia nullable a `stored_files` si el objeto se conserva. No obliga a retener el archivo indefinidamente. |
| `source_file_name` | Nombre saneado para presentación; no usarlo como ruta ni identidad. |
| `source_file_hash` | Huella del contenido recibido, algoritmo/versionado definidos por plataforma. |
| `source_file_size`, `source_mime_type` | Metadatos validados de tamaño y formato. |
| `source_sheet` | Hoja seleccionada cuando aplique a XLSX; no aplica a CSV. |
| `template_code`, `template_version` | Identifican el contrato de columnas/formato utilizado, si se descargó plantilla. |
| `mapping_snapshot` | Mapeo normalizado confirmado, sin guardar secretos ni contenido innecesario del archivo. Representación física pendiente. |
| `options_snapshot` | Opciones funcionales confirmadas: por ejemplo, modalidad de actualización o carga incremental/ajuste inicial. Esquema tipado pendiente. |
| `requested_by_user_id`, `requested_by_membership_id` | Actor y membresía validados en el tenant. No se aceptan como autoridad desde el cliente. |
| `device_registration_id` | Nullable para origen web; si existe, debe pertenecer al mismo tenant y actor/membresía. |
| `idempotency_key`, `request_hash` | Evitan duplicar el mismo envío y detectan reutilización conflictiva de clave con contenido/opciones distintos. |
| `requested_at`, `validated_at`, `confirmed_at`, `started_at`, `finished_at` | Instantes server-side; no confiar en el reloj del dispositivo. |
| `source_row_count`, `valid_row_count`, `warning_row_count`, `error_row_count`, `processed_row_count`, `skipped_row_count` | Resumen reconciliable con `import_rows`; no editable por el cliente. |
| `result_summary` | Resumen mínimo saneado, sin duplicar payloads sensibles ni datos de negocio completos. |
| `correlation_id` | Correlación técnica con workers y efectos del dominio. |

Los nombres anteriores son nombres lógicos de trabajo, no una aprobación de tipos PostgreSQL, nulabilidad definitiva ni DDL. Las claves candidatas y tuplas exactas deben cotejarse con las tablas maestras antes de migrar.

### 2.2 Archivo y privacidad

- `stored_files` conserva los metadatos y la referencia al objeto privado; no se copia el binario en cada fila.
- La referencia al archivo original puede ser nula cuando se decida no conservarlo. La huella, nombre saneado y metadatos mínimos permiten identificar qué se procesó sin imponer retención indefinida.
- Si se conserva el objeto, debe quedar vinculado al tenant, al lote y al propósito de importación; el acceso requiere autorización vigente.
- Eliminar un archivo vencido no elimina el lote ni los resultados/auditoría que deban conservarse.
- No guardar credenciales, tokens, rutas locales del dispositivo, secretos ni contenido completo de filas en logs técnicos.

## 3. `import_rows` — resultado por fila

**Ámbito:** X/T.  
**Clave conceptual:** `id`; pertenece obligatoriamente a un `import_runs` del mismo tenant.

Responsabilidades:

- Identificar la fila física de origen de manera estable dentro del archivo/lote.
- Conservar resultado de análisis y validación por fila.
- Registrar acción prevista y acción efectivamente aplicada.
- Registrar errores y advertencias estructurados y aptos para mostrar/descargar.
- Permitir reintentos técnicos idempotentes sin volver a aplicar el efecto del dominio.
- Vincular el resultado con el recurso creado/actualizado o con el movimiento generado, sin convertirse en dueño de ese recurso.

### 3.1 Campos funcionales candidatos

| Campo lógico | Requisito / regla |
|---|---|
| `id` | Identificador UUID de la fila procesada. |
| `business_id`, `import_run_id` | Tenant y lote propietario; FK compuesta tenant-safe. |
| `source_row_number` | Número de fila de origen, con convención documentada y estable; encabezados no se cuentan como datos. |
| `source_row_key` | Identidad determinista dentro del lote cuando exista; no usar el nombre del producto como clave universal. |
| `row_hash` | Huella canónica de los valores interpretados de la fila y del contrato de mapeo. |
| `row_status` | Estado controlado: pendiente, válida, con advertencias, con errores, procesando, aplicada, omitida o fallida; enum final pendiente. |
| `action_planned` | Crear, actualizar, sin cambios, generar movimiento de apertura u otra acción tipada admitida por el import type. |
| `action_applied` | Resultado realmente confirmado; nullable hasta ejecución. |
| `target_type`, `target_id` | Referencia informativa al recurso resultante. No constituye FK polimórfica ni concede acceso; la integridad se garantiza en la operación tipada del dominio. |
| `inventory_movement_id` | Candidato específico para el movimiento de stock inicial, solo si la revisión de claves del dominio confirma la FK compuesta. No se aplica a otros tipos. |
| `validation_issues` | Lista estructurada de códigos, severidad y mensajes saneados; formato/normalización pendientes. |
| `processed_at` | Instante server-side de resultado terminal. |
| `idempotency_key`, `effect_hash` | Identidad estable del efecto de esa fila y huella de los datos materiales confirmados. |
| `attempt_count`, `last_error_code` | Metadatos técnicos de reintento; no almacenar stack traces ni secretos visibles al usuario. |

No se debe guardar una copia ilimitada de toda la fila de origen. Para diagnóstico, conservar solo los valores normalizados imprescindibles y permitidos, o una referencia temporal al archivo privado. Los errores deben señalar columna/fila/código y explicar la corrección sin revelar SQL ni información de otros tenants.

### 3.2 Acciones y coincidencias

- Productos: SKU exacto dentro del comercio; si no hay SKU, código de barras exacto; nombre normalizado solo advierte posibles coincidencias. Nunca fusionar automáticamente.
- Clientes y proveedores: identificadores externos pueden apoyar futuras actualizaciones; teléfono/email y homónimos señalan posibles duplicados, no autorizan fusiones automáticas.
- Productos nuevos se crean sin stock. La importación de productos no modifica existencias ni reescribe compras, ventas o precios históricos.
- Stock inicial: sucursal seleccionada expresamente; cada fila válida representa un producto y una cantidad convertida a unidad base. Productos inexistentes, unidades incompatibles y cantidades negativas se rechazan o se derivan a corrección; nunca se interpretan silenciosamente.
- La acción exacta por fila debe estar contenida en el mapeo/opciones confirmados y en los permisos del actor. No se admite que el archivo ordene acciones fuera del tipo de importación.

## 4. Relaciones e integridad

1. `import_runs` referencia `stored_files` mediante relación tenant-safe cuando `source_file_id` no sea nulo.
2. `import_rows` pertenece a `import_runs` mediante FK compuesta que garantice el mismo `business_id`.
3. Debe existir unicidad de fila dentro del lote, como mínimo sobre la identidad de origen elegida (`import_run_id` + `source_row_number`, o clave equivalente justificada).
4. La clave idempotente de solicitud debe ser única dentro del tenant y su reutilización con `request_hash` distinto debe producir conflicto, no sobrescritura.
5. El efecto de cada fila y su resultado terminal deben confirmarse en una misma transacción de dominio. Para stock inicial, el movimiento, la actualización de proyección y la fila aplicada deben quedar atómicos según el contrato de inventario.
6. No usar una FK genérica `target_type/target_id` como sustituto de las FK tipadas del dominio. Si se necesita referencia polimórfica para navegación, es solo informativa y debe validarse en backend.
7. Una fila no puede generar dos movimientos de apertura por reintento. La clave idempotente de fila debe propagarse al efecto de dominio o enlazarse a una restricción/registro idempotente comprobable.
8. No agregar tablas de staging por cada tipo de importación ni un segundo ledger de resultados: `import_rows` registra el proceso; las tablas de dominio conservan los hechos.

Las FK concretas hacia productos, clientes, proveedores e inventario deben cotejarse con sus claves candidatas y diccionarios físicos. La ficha no presume que una columna `id` aislada sea suficiente para asegurar tenant y sucursal.

## 5. Ciclo de vida y transiciones

El relevamiento propone estos estados funcionales: borrador, validando, listo para confirmar, procesando, completado, completado con observaciones, rechazado y cancelado. Se conservan como vocabulario funcional inicial; su enum/códigos definitivos y las transiciones autorizadas requieren contrato explícito.

Reglas mínimas:

- Un lote en borrador/validación no produce efectos de negocio.
- La vista previa es un resultado de validación, no una reserva de stock ni una confirmación de cambios.
- La confirmación debe ser explícita, autenticada, autorizada y vinculada al hash del archivo, mapeo y opciones mostradas en la vista previa.
- Si cambia el archivo, el mapeo, las opciones o los datos relevantes desde la vista previa, la confirmación anterior queda inválida y se debe validar nuevamente.
- Solo un worker/API confiable puede pasar un lote confirmado a procesamiento y actualizar sus contadores/estado.
- Cancelar no revierte efectos ya confirmados. La cancelación solo puede impedir trabajo aún no iniciado o pendiente, según un punto de corte transaccional definido.
- Los estados terminales no se reabren editando el lote. Una corrección requiere un nuevo lote o un flujo compensatorio tipado del dominio.
- Los reintentos recuperan el mismo lote y sus filas; no recrean efectos ya aplicados.
- Los estados de fila deben ser consistentes con el estado del lote y sus contadores.

**Pendiente de aprobación:** si la ejecución admite aplicar filas válidas cuando otras tienen errores, o si el lote debe ser todo-o-nada; si se procesa por transacción única o por bloques; y el tratamiento de cancelación durante un bloque. El relevamiento admite lote o bloques controlados, pero no define la semántica de atomicidad comercial. No inventar un comportamiento silencioso.

## 6. Idempotencia, concurrencia y recuperación

- Clave de solicitud: tenant + clave aportada/generada por cliente confiable + hash de solicitud. La misma clave y mismo hash devuelve el mismo lote/resultado; misma clave con hash distinto se rechaza como conflicto.
- Clave de fila: tenant + lote + identidad estable de fila + versión del contrato/mapeo. El hash de efecto impide que el mismo identificador se reutilice para aplicar datos materiales diferentes.
- La idempotencia del lote no reemplaza la idempotencia de la operación de dominio. En stock inicial, el movimiento debe tener su propia protección contra duplicación.
- Claim/lease del worker, heartbeat, recuperación de leases vencidos y reintentos limitados deben seguir el contrato común de orquestación; no se crea un motor de jobs exclusivo para importaciones.
- Un worker recuperado consulta el resultado persistido antes de reejecutar el efecto. Nunca supone que una respuesta perdida significa que la transacción no se confirmó.
- El orden de procesamiento de filas debe ser determinista cuando existan dependencias o conflictos entre filas.
- Dos lotes concurrentes sobre el mismo producto/cliente/proveedor deben resolver colisiones con constraints/locks del dominio; no aplicar last-write-wins.
- Las filas con duplicados internos o coincidencias ambiguas se informan y requieren resolución según el relevamiento; no se fusionan automáticamente.
- La vista previa puede quedar obsoleta si cambian datos base (producto, precio, stock, permisos o sucursal). Antes de aplicar, revalidar las condiciones materiales y rechazar/solicitar nueva vista previa si el resultado ya no es válido.

## 7. Seguridad, permisos y RLS

- Tenant obligatorio en ambas tablas. RLS limita cada fila al comercio activo y a actores autorizados.
- Actor, membresía, dispositivo, sucursal y permisos se derivan/verifican desde contexto confiable del backend; no desde el archivo ni campos arbitrarios del cliente.
- Para stock inicial se requiere sucursal dentro del alcance de la membresía y permiso específico de ajuste/apertura de inventario. La sucursal queda fijada en la cabecera y se vuelve a validar al confirmar.
- El worker opera con contexto tenant-scoped recuperado del registro confiable. No acepta tenant, usuario, sucursal ni destino de negocio del payload como autoridad.
- Los payloads de archivo y fila se minimizan; los errores públicos se saneen y no revelan SQL, rutas internas, stack traces, secretos ni datos de otro comercio.
- No conceder al usuario acceso directo a tablas de importación o privilegios de worker. La API aplica permiso de importar por tipo/acción y permisos sensibles de cada campo o dominio.
- Lectura, descarga de errores, reintento, cancelación y confirmación deben tener permisos explícitos y auditables; el permiso de consulta no concede ejecución.
- Los archivos permanecen privados y la descarga de un reporte de errores requiere autorización vigente y tenant/propósito válido.
- Cambios de costo/precio mantienen autoría y auditoría del dominio. Importar no elude la segregación de funciones ni las aprobaciones especiales.
- RLS no reemplaza validaciones de dominio, alcance de sucursal, integridad de archivo ni autorización del worker.

La matriz RLS ya clasifica importaciones y filas como X/T: tenant y usuario autorizado, payload mínimo, ejecución por API/worker asociado al iniciador, retención condicionada y sin borrado prematuro.

## 8. Auditoría y retención

- Registrar solicitud, validación, confirmación, inicio, fin, cancelación, rechazo, reintentos relevantes y descarga de resultados en el mecanismo de auditoría común.
- No crear una tabla paralela de eventos de importación si `audit_events` y los estados actuales bastan.
- Conservar lote y resultados el tiempo necesario para trazabilidad, reclamos y obligaciones legales; la duración concreta debe alinearse con la política general de retención.
- El archivo original no se conserva indefinidamente por defecto. Si se conserva, aplica la política de `stored_files`; si se purga, se mantienen los metadatos y resultados sujetos a retención.
- La purga física requiere job autorizado, verificación de referencias y auditoría. No borrar movimientos, productos, clientes ni proveedores creados por una importación al vencer el archivo.
- Los mensajes y logs no deben retener valores personales/comerciales completos cuando un código de error y referencia de fila bastan.

## 9. Pruebas de aceptación requeridas

| ID | Prueba | Resultado esperado |
|---|---|---|
| IMP-01 | Lote de otro tenant | SELECT/UPDATE/worker no accede ni modifica el lote. |
| IMP-02 | Fila con `business_id` distinto del lote | FK compuesta rechaza la asociación. |
| IMP-03 | Archivo con formato/MIME/extensión incoherentes o tamaño fuera del límite | Rechazo seguro antes de procesar. |
| IMP-04 | Archivo con encabezados/mapeo incompleto | No habilita confirmación; informa columna/fila. |
| IMP-05 | Vista previa y posterior modificación del archivo | Hash distinto invalida la confirmación anterior. |
| IMP-06 | Misma clave de solicitud y mismo hash | Devuelve el mismo lote/resultado sin duplicar. |
| IMP-07 | Misma clave de solicitud y hash distinto | Conflicto explícito; no sobrescribe lote. |
| IMP-08 | Reintento de worker tras commit y pérdida de respuesta | Reconoce efecto confirmado; no duplica. |
| IMP-09 | Fila de stock inicial repetida | No genera un segundo movimiento ni cambia saldo dos veces. |
| IMP-10 | Usuario sin permiso de costo/precio | No puede importar ni modificar esos campos aunque figuren en archivo. |
| IMP-11 | Stock inicial con sucursal ajena al alcance | Denegación, incluso con UUID conocido. |
| IMP-12 | Duplicados o coincidencias ambiguas | Se advierten y no se fusionan automáticamente. |
| IMP-13 | Archivo purgado por retención | Lote y resultados retenidos siguen consultables según permisos. |
| IMP-14 | Cancelación concurrente con worker | Punto de corte inequívoco; no se declara cancelado si ya se confirmaron efectos no compensados. |
| IMP-15 | Dos lotes concurrentes sobre mismo recurso | Constraints/locks de dominio preservan integridad; sin last-write-wins. |
| IMP-16 | Exportación/descarga de errores | Solo actor/rol autorizado, tenant correcto y enlace no público. |
| IMP-17 | Valores importados con fórmulas/HTML/CSV malicioso | No se ejecutan en exportaciones ni vistas; se muestran como datos escapados. |
| IMP-18 | Fila válida y otra inválida en un lote | El comportamiento coincide con la política de atomicidad aprobada; hasta entonces no se habilita ejecución productiva. |

## 10. Pendientes antes del DDL

1. Cotejar claves candidatas y FK compuestas de `businesses`, `branches`, `users`, `business_memberships`, `stored_files`, productos, clientes, proveedores e inventario.
2. Aprobar tipos PostgreSQL, nulabilidad, longitudes, JSON/JSONB y catálogos cerrados; no se decide aún la representación de `mapping_snapshot`, `options_snapshot` ni `validation_issues`.
3. Definir plantillas versionadas y el contrato exacto de cada tipo de importación.
4. Definir permisos atómicos por tipo, acción y campos sensibles; cotejar el catálogo vigente sin inventar códigos.
5. Aprobar política de atomicidad: todo-o-nada o aplicación parcial, tamaño de bloque, transacción y cancelación.
6. Definir límites de tamaño, hojas, filas, columnas, encoding, locale decimal/fecha, formatos MIME y análisis antimalware.
7. Definir retención de metadatos, resultados, errores y archivo original, con eliminación coordinada de objetos.
8. Definir algoritmo/versión de hash, claves de idempotencia y contrato de concurrencia de workers.
9. Cerrar la relación tipada entre `import_rows` y los efectos de apertura de inventario, incluyendo la interacción con la unicidad de apertura por producto/sucursal.
10. Añadir pruebas PostgreSQL reales de RLS, FK, constraints, locks, idempotencia y recuperación antes de certificar el diseño.

## 11. Dictamen

El contrato lógico de las dos entidades queda organizado y alineado con el relevamiento: lote como cabecera, fila como resultado, archivo privado reutilizado, efectos confirmados en los dominios existentes y auditoría común. Las cuatro importaciones iniciales y las reglas de vista previa, no fusión automática, stock inicial por sucursal e idempotencia ya estaban definidas funcionalmente.

La especificación física sigue **parcial**: faltan claves candidatas/FK exactas, columnas/tipos definitivos, permisos atómicos, política de atomicidad, límites/antimalware, retención y pruebas reales. No se genera DDL, no se modifica PostgreSQL, no se implementan workers ni se habilita M06.
