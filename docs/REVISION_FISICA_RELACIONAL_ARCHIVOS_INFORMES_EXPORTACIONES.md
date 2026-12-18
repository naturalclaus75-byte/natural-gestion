# Revisión física relacional — archivos, informes, consultas y exportaciones

**Estado:** revisión documental de integridad relacional, seguridad y ciclo de vida; no es DDL ni implementación.  
**Base:** documentación vigente de `main`, matriz maestra de 193 entidades, diccionario físico de informes, matriz de relaciones, inventario RLS, políticas RLS, roles/permisos, arquitectura, reglas operativas y revisiones previas de auditoría y continuidad SaaS.  
**Alcance:** `stored_files`, `report_runs`, `report_exports`, `account_statement_exports`, importaciones que reutilizan archivos, objetos privados, permisos, cortes de datos, paginación, retención, backup/restauración y auditoría.

## 1. Dictamen ejecutivo

El diseño conceptual es consistente: los informes son consultas de solo lectura sobre fuentes autoritativas; los artefactos son privados; tenant y sucursales se autorizan antes de consultar/agregar; descarga revalida permisos; el estado de cuenta tiene snapshot especializado sin duplicar archivo; auditoría se registra en `audit_events`; no se crea un historial duplicado de exportaciones ni programación recurrente en v1.

No está cerrado para DDL. Faltan claves candidatas y FK compuestas completas entre ejecución, artefacto, archivo y snapshot; idempotencia y lease de workers; reglas inequívocas de alcance y reautorización; vínculo de archivo con su entidad propietaria; semántica real de revocación de URLs firmadas; y consistencia verificable entre base de datos y objetos.

**Resultado:** revisión documental completada con hallazgos bloqueantes antes del DDL. Se mantienen las **193 entidades**. No se agrega tabla de eventos de exportación, cola paralela ni tabla de programación recurrente.

## 2. Contrato relacional de archivos

### 2.1 stored_files: identidad, titularidad y objeto

`stored_files` sigue siendo el registro común de metadatos para archivos de importación, medios del catálogo, comprobantes, adjuntos y artefactos de informes. Cada fila identifica un tenant propietario; el objeto binario no se vuelve público por tener una ruta o UUID conocido.

Claves y restricciones candidatas:
- PK `(id)).
- UNIQUE `(business_id,id)` para todas las FK tenant-safe.
- UNIQUE por proveedor + contenedor/bucket + object key + versión física, con semántica adecuada al versionado del proveedor.
- Referencia física opaca generada por servidor; el cliente nunca elige bucket, object key, ruta o versión.
- Metadatos de tipo lógico, MIME declarado/detectado, tamaño, hash criptográfico, versión, estado, fechas de creación/verificación/expiración, actor y propietario cuando corresponda.
- Vínculo propietario tipado o validado mediante FK concreta. `owner_type/owner_id` polimórfico puede ser metadato, no única integridad.

Un archivo puede ser referenciado por más de un registro solo si se define que comparten tenant, sensibilidad, retención y autorización. En otro caso, generar objeto lógico separado. Nunca compartir un objeto entre tenants.

### 2.2 Separación metadatos/objeto

RLS protege la fila de metadatos; el servicio de archivos autoriza el binario comprobando vínculo propietario, tenant, permiso, sucursal y vigencia. Leer metadatos no equivale a descargar.

Buckets privados. El object key namespaced por tenant es defensa adicional, no autorización. No devolver credenciales, rutas internas, tokens ni URLs permanentes. El backend emite URL firmada breve después de autorizar. Una URL firmada normalmente es una capacidad portadora válida hasta expirar; no prometer revocación instantánea si el proveedor no la soporta. Para revocación inmediata se requiere descarga proxificada por backend o mecanismo equivalente; si no, documentar la ventana residual máxima.

### 2.3 Validación de contenido

Antes de publicar/servir:
- Validar tamaño máximo y límites por tipo/uso.
- Detectar MIME por contenido; no confiar en extensión o cabecera del cliente.
- Rechazar formatos no permitidos, archivos corruptos, traversal y nombres peligrosos.
- Analizar archivos entrantes con el control antimalware seleccionado; pendiente/no analizado no es descargable ni procesable.
- Limitar descompresión, profundidad, entradas y tamaño expandido para evitar ZIP bombs.
- Servir con Content-Disposition y Content-Type seguros; evitar ejecución inline de contenido activo.
- Para CSV/XLSX, neutralizar inyección de fórmulas y contenido externo.
- Verificar hash/tamaño al terminar carga y generación; carga parcial nunca queda disponible.

Proveedor, cifrado, claves y antimalware son decisiones de infraestructura pendientes, no capacidades implementadas.

## 3. Contrato relacional de ejecuciones y exportaciones

### 3.1 report_runs

Cada ejecución representa una solicitud lógica de consulta, con o sin artefacto. Claves candidatas:
- PK `(id)`; UNIQUE `(business_id,id)).
- UNIQUE `(business_id,idempotency_key)), obligatoria para comandos reintentables.
- FK compuesta a membresía/actor que pruebe tenant y correspondencia entre `user_id` y `membership_id`; trabajos de sistema usan principal registrado, no usuario ficticio.
- Código y versión de informe congelados en la ejecución.

El snapshot conserva modo, sucursal de contexto y lista exacta de sucursales incluidas. Se valida en servidor contra tenant, membresía, permisos y sucursales al crear el trabajo. Se mantiene inmutable como evidencia; antes de cada página, impresión, exportación o descarga se reevalúa autorización vigente. El snapshot no concede acceso permanente tras revocación. Como la matriz no contiene entidad puente para sucursales por ejecución, no se agrega una tabla en esta revisión: se conserva snapshot estructurado, validado, versionado y con hash. Se reabrirá si pruebas requieren FK individual por sucursal.

Registrar filtros normalizados, período, zona horaria, moneda, columnas sensibles, orden/cursor, corte server-side, definición, actor, tenant, sucursales, resultado mínimo y correlación. No almacenar SQL arbitrario ni resultados completos innecesarios.

### 3.2 Consistencia de corte y paginación

Un timestamp no demuestra que varias fuentes/ledgers se hayan leído al mismo corte lógico. Para informes extensos o multifuente se requiere manifiesto de corte con watermarks/secuencias por dominio, o snapshot consistente de base de datos cuando el trabajo pueda completarse dentro de su alcance operativo. Todas las páginas reutilizan el manifiesto; no recomputan contra el estado actual.

El corte incluye hora server-side y watermarks disponibles de cada fuente. Si un dominio no permite reconstrucción temporal fiable, el informe lo declara y no afirma reproducibilidad exacta. Operaciones tardías/offline, correcciones y compensaciones siguen reglas temporales del dominio, no reloj del dispositivo.

### 3.3 report_exports

Cada fila representa un artefacto derivado de una ejecución:
- PK `(id)`; UNIQUE `(business_id,id)`.
- FK compuesta `(business_id,report_run_id)` a `report_runs`.
- FK compuesta `(business_id,stored_file_id)` a `stored_files`.
- Idempotencia propia, UNIQUE `(business_id,idempotency_key)).
- Si exportación-archivo es 1:1, UNIQUE `(business_id,stored_file_id)); variantes deben definirse expresamente.
- Formato, versión de plantilla/renderizador, hash, tamaño, estado y expiración/revocación.

Una ejecución puede producir más de un formato o una nueva exportación intencional. No imponer unicidad permanente por ejecución+formato que bloquee solicitudes legítimas: la clave distingue reintento técnico de nueva solicitud explícita.

Estado de `report_runs` y `report_exports` es independiente: la consulta puede completarse y fallar la generación del PDF. El artefacto queda `ready` solo al verificar objeto y metadatos. Fallos/cancelaciones no dejan objetos parciales accesibles.

### 3.4 account_statement_exports

Snapshot especializado de negocio, no otro motor de archivos:
- PK `(id)`; UNIQUE `(business_id,id)).
- FK compuesta tenant-safe a cliente y `report_runs`.
- Si referencia archivo, FK compuesta a `report_exports` del mismo tenant y restricción compuesta que pruebe que el artefacto pertenece al mismo `report_run` del snapshot.
- `report_export_id` nullable solo para consulta en pantalla sin artefacto.
- No duplicar objeto binario ni metadata del archivo.

Snapshot inmutable: saldos, movimientos, período, corte, sucursales, cliente y versión de definición. Por contener datos financieros/personales, exige permiso de cuenta corriente y alcance vigente; el permiso general de informes no basta.

## 4. Trabajos, concurrencia y transiciones

`report_runs` y `report_exports` son fuente del estado; no se crea cola duplicada. La ejecución asíncrona necesita contrato de worker/claim, lease, heartbeat, intentos, próximo reintento, inicio/fin, error saneado y correlación.

Invariantes:
1. Un worker reclama atómicamente un trabajo pendiente o lease vencido.
2. Dos workers no procesan el mismo intento simultáneamente.
3. El worker recupera tenant, actor, definición, scope y parámetros desde registro confiable, nunca desde payload como autoridad.
4. Revalida permiso y suscripción antes de iniciar y antes de publicar.
5. Lease vencido recupera el mismo trabajo lógico con idempotencia, no crea otro artefacto.
6. Estados terminales no retroceden por callback tardío.
7. Cancelación impide nuevos pasos; si objeto ya publicado, se revoca descarga y activa limpieza segura.
8. Reintentos son acotados y observables; errores públicos no filtran SQL, stack traces, rutas ni datos.
9. Limpieza/reconciliación es idempotente y no borra archivos referenciados.

Umbrales de tamaño, filas, tiempo, concurrencia y reintentos se fijan mediante pruebas de carga.

## 5. Autorización, impresión y RLS

La autorización distingue: consultar informe; acceder a cada dimensión/columna sensible; consultar alcance individual/consolidado; imprimir/crear artefacto; descargar artefacto; consultar snapshot de estado de cuenta.

Imprimir desde navegador no puede eludir el permiso de exportación: requiere los mismos permisos de exportación y columnas sensibles. Descargar exige además permiso vigente y vínculo con ejecución/archivo.

Perfiles:
- `stored_files`: tenant propietario y acceso por relación/propósito; SELECT de metadatos no habilita todos los adjuntos del comercio.
- `report_runs`: tenant exacto; actor solicitante o permiso administrativo para consultar trabajos; workers por servicio restringido.
- `report_exports`: tenant exacto, vínculo a ejecución y autorización vigente del solicitante/descargador.
- `account_statement_exports`: tenant/cliente, sucursales y permiso sensible de cuenta corriente.
- Workers sin BYPASSRLS ni propiedad de tablas en runtime; funciones privilegiadas excepcionales requieren contrato de seguridad, search_path fijo y pruebas.
- Permisos y alcance se evalúan en API además de RLS. FK no reemplaza autorización.

El acceso se realiza por endpoint que autoriza la fila propietaria antes de servir o firmar URL. Si se usa URL firmada directa, la vigencia residual tras revocación debe ser explícita y mínima.

## 6. Auditoría y privacidad

Se reutiliza `audit_events`; no se crea `report_export_events`. Registrar con minimización:
- Solicitud permitida/denegada, informe/versión, actor/membresía, tenant, sucursales, filtros normalizados, período y corte.
- Generación iniciada/completada/fallida/cancelada, formato, tamaño/hash, worker y ejecución.
- Impresión, descarga, revocación y expiración, actor, recurso, alcance y resultado.
- Acceso a estado de cuenta y columnas sensibles.

No incluir contenido completo, secretos, tokens, URLs firmadas, nombres de archivo con PII ni datos personales innecesarios. El permiso de auditoría no abre archivo ni datos de origen. Retención indefinida de auditoría y temporal/configurable de archivos permanecen separadas.

Un artefacto descargado/impreso fuera del sistema no puede revocarse retroactivamente; controlar quién lo genera/descarga y advertirlo. Suspensión/cancelación bloquea nuevos accesos ordinarios salvo exportación propia permitida por política SaaS.

## 7. Retención, referencias y restauración

- `report_exports` conserva metadata e historial aunque expire el binario.
- `stored_files` elimina objeto solo tras comprobar todas las referencias, retención, hold legal, auditoría y dependencias de importación/catálogo/comprobantes.
- Expirar artefacto no elimina `report_runs`, snapshots necesarios ni `audit_events`.
- No borrar objeto compartido si otra referencia legítima permanece activa.
- Archivos de importación se conservan mientras sean necesarios para reconstruir validación/resultado y durante retención aprobada.
- Backup cubre metadata y objetos; manifiesto con tenant, IDs, object key/version, hash, tamaño y referencias.
- Restauración tenant-level aislada, verifica hashes y referencias, y no modifica otros tenants ni plano de control SaaS.
- No restaurar URLs firmadas ni tokens temporales; emitir nuevas autorizaciones.
- RPO/RTO, proveedor/región, cifrado y claves siguen abiertos en arquitectura.

## 8. Hallazgos priorizados

| ID | Hallazgo | Riesgo | Acción obligatoria |
|---|---|---|---|
| FILE-01 | stored_files sin claves candidatas tenant-safe completas | Crítico | PK id y UNIQUE (business_id,id) |
| FILE-02 | Vínculo archivo-propietario puede quedar polimórfico | Alto | FK concreta cuando se requiera integridad |
| FILE-03 | Object key/ruta puede confundirse con autorización | Crítico | Bucket privado, clave opaca, autorización por vínculo |
| FILE-04 | Objeto puede quedar referenciado por tenants/sensibilidades distintas | Crítico | Prohibir cross-tenant; compartir solo bajo regla explícita |
| FILE-05 | MIME/extensión/tamaño declarados no prueban contenido seguro | Alto | Validación, límites, análisis y protección de comprimidos |
| FILE-06 | URL firmada no es necesariamente revocable al instante | Alto | Proxy o TTL residual mínimo documentado |
| REP-01 | FK run/export/stored_file incompletas | Crítico | FK compuestas con business_id y claves candidatas |
| REP-02 | Estado de cuenta podría apuntar a exportación de otra ejecución | Crítico | FK compuesta que pruebe mismo tenant y report_run |
| REP-03 | Idempotencia no distingue reintento de nueva exportación | Alto | Claves únicas separadas por operación lógica |
| REP-04 | Lista de sucursales no tiene FK individual normalizada | Medio | Snapshot inmutable/hash y validación server-side; reevaluar puente solo si necesario |
| REP-05 | Reautorización no detalla todos los puntos de acceso | Crítico | Revalidar páginas, impresión, publicación y descarga |
| REP-06 | Impresión de navegador podría eludir permiso de exportación | Alto | Mismos permisos de exportación y columnas sensibles |
| REP-07 | Timestamp único no garantiza corte multifuente | Crítico | Manifiesto de watermarks o snapshot DB consistente |
| REP-08 | Paginación puede mezclar cortes | Alto | Cursor ligado a ejecución, orden estable y corte |
| REP-09 | Workers sin contrato completo de claim/lease | Alto | Claim atómico, lease, heartbeat, intentos y recuperación |
| REP-10 | Estado de ejecución y artefacto pueden confundirse | Alto | Ciclos separados; ready solo tras verificación |
| REP-11 | Purga puede eliminar archivo aún referenciado | Crítico | Comprobar referencias, holds y limpieza idempotente |
| REP-12 | Backup DB/storage puede quedar desincronizado | Crítico | Manifiesto/checksum y reconciliación/restauración aislada |
| REP-13 | RLS de metadatos puede exponer archivos fuera del propósito | Alto | SELECT condicionado por propietario/relación/sensibilidad |
| REP-14 | Archivo de importación puede purgarse antes de cerrar trazabilidad | Alto | Retención por estado, dependencias y obligación legal |
| REP-15 | Auditoría puede almacenar filtros/contenido excesivo | Alto | Normalizar/minimizar; nunca binario, token o URL firmada |
| REP-16 | Revocación no invalida copias ya descargadas | Medio | Advertir límite; bloquear accesos nuevos y auditar |

## 9. Casos de aceptación

1. Rechazar FK de run, export, file o snapshot que cruce tenant.
2. Rechazar actor/membresía cuya relación usuario-comercio no coincida.
3. Rechazar archivo sin propietario/propósito válido o tenant distinto del registro que lo referencia.
4. Rechazar object key duplicada donde el ámbito físico requiera unicidad.
5. Rechazar descarga de bucket público, URL vencida o archivo revocado.
6. Conocer UUID/object key no permite consultar metadata ni binario.
7. MIME/extensión falsificados, archivo corrupto, traversal y ZIP bomb no se procesan ni sirven.
8. Carga parcial no queda disponible y objeto temporal se limpia idempotentemente.
9. Archivo de importación no se elimina mientras sea necesario para trazabilidad/retención.
10. Run fija definición, actor, filtros, corte y sucursales; cliente no los altera.
11. Clave repetida devuelve mismo trabajo; misma clave con contenido distinto produce conflicto.
12. Nueva solicitud intencional crea otra exportación sin sobrescribir anterior.
13. Dos workers no reclaman el mismo trabajo ni publican el mismo artefacto dos veces.
14. Worker recuperado tras lease vencido continúa el mismo trabajo lógico.
15. Fallo de PDF no convierte en fallida una consulta ya completada.
16. Exportación queda lista solo tras verificar hash/tamaño y disponibilidad del objeto.
17. Snapshot de estado de cuenta no referencia exportación de otra ejecución.
18. Estado de cuenta solo pantalla no crea exportación ficticia.
19. Sucursal fuera del alcance se rechaza aunque se envíe UUID en filtro/cursor.
20. Revocación de permiso/membresía bloquea nuevas páginas, impresión y descargas.
21. Impresión no elude permisos de exportación ni columnas sensibles.
22. Usuario sin permiso de costo/margen no obtiene columnas en pantalla, PDF, XLSX, CSV, API ni caché.
23. Consolidado incluye solo sucursales autorizadas y conserva origen.
24. Páginas de una ejecución usan mismo corte lógico.
25. Evento tardío/offline no altera silenciosamente informe ya emitido.
26. Repetir página no duplica filas ni cambia orden/corte.
27. URL firmada expira dentro del TTL aprobado; proxy garantiza revocación inmediata cuando sea requisito.
28. Auditoría registra solicitud, generación, impresión y descarga sin secretos ni contenido completo.
29. Artefacto expirado conserva metadata/auditoría pero no se descarga.
30. Purga no elimina archivos con otras referencias, holds legales o importaciones auditables.
31. Restauración aislada verifica hash/tamaño y correspondencia entre filas y objetos.
32. Restaurar tenant no modifica archivos, metadata ni datos de otro tenant.
33. Restauración no reactiva URLs, permisos ni grants revocados.
34. No se accede al archivo por referencia alternativa que omita vínculo propietario.

## 10. Pendientes bloqueantes antes del DDL

1. Cerrar columnas, PK/UNIQUE y FK compuestas de `stored_files`, `report_runs`, `report_exports` y `account_statement_exports`.
2. Definir vínculo propietario tipado sin tabla genérica de referencias que debilite integridad.
3. Elegir proveedor/región storage, versionado, cifrado, custodia/rotación de claves y URLs/proxy.
4. Definir antimalware, límites por tipo/tamaño, ZIP y contenido activo.
5. Aprobar snapshot de alcance y manifiesto de cortes/watermarks por dominio.
6. Definir claim/lease/heartbeat/reintentos y límites por pruebas de carga.
7. Aprobar idempotencia y reexportación intencional.
8. Definir TTL de URL firmada y límite residual tras revocación.
9. Cerrar retención de artefactos, archivos fuente y holds legales.
10. Definir manifiesto de backup/restauración de objetos y reconciliación.
11. Completar predicados RLS y pruebas con rol runtime real, sin BYPASSRLS.
12. Aprobar permisos de impresión/exportación/descarga y columnas sensibles.
13. Ejecutar pruebas de consistencia, concurrencia, aislamiento, inyección, recuperación y carga antes de SQL.

## 11. Impacto y conclusión

- Entidades existentes: **193; sin cambios**.
- Entidades nuevas: **ninguna**.
- Se reutilizan `stored_files`, `report_runs`, `report_exports`, `account_statement_exports` y `audit_events`.
- No se crea `report_export_events`, `report_schedules`, cola paralela ni tabla de archivos paralela.
- Catálogo de informes permanece versionado en código/configuración controlada para v1.
- Estado de cuenta sigue siendo snapshot especializado y el artefacto es archivo común.

La revisión queda completada documentalmente, con hallazgos bloqueantes previos al DDL. No se creó SQL ejecutable, migración, backend, worker, almacenamiento, proveedor de archivos ni funcionalidad web/Android. No se ejecutaron pruebas PostgreSQL ni de storage. No se modificó Natural Claus.
