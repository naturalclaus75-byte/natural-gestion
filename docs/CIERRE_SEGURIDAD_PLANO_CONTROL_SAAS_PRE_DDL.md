# Cierre de seguridad del plano de control SaaS — pre-DDL

**Fecha:** 20/12/2026  
**Estado:** auditoría documental y contrato de seguridad propuesto; no es DDL, configuración PostgreSQL, implementación ni prueba ejecutada.  
**Alcance:** acceso a planes, suscripciones, períodos, facturas, pagos, aplicaciones, eventos, avisos, grants, retención y restauración del SaaS.

## 1. Dictamen

Las matrices existentes ya establecen que el plano de control es propiedad de la plataforma, que el `business_id` contractual no convierte las filas G/H en tablas tenant-owned y que el comercio debe consultar una proyección autorizada por API. También separan los procesos de pagos, soporte, retención y restauración del runtime comercial.

La brecha restante es de materialización de seguridad: las reglas están expresadas a nivel de dominio, pero no hay una matriz completa de roles de plataforma, grants PostgreSQL por tabla/operación, vistas/proyecciones autorizadas, límites de privilegios de workers ni pruebas ejecutadas con el rol real de runtime.

**Conclusión:** la frontera de seguridad está conceptualmente definida, pero no está lista para DDL ni producción. No se agregan entidades ni se cambia el conteo vigente de 202.

## 2. Interpretación de ámbitos G, H y X

No debe interpretarse `G/H plataforma asociada a tenant` como una tabla tenant-scoped ordinaria:

- **G:** catálogo y recursos globales de plataforma, sin `business_id` cuando realmente son globales.
- **G/H:** contrato, documentos y hechos históricos del plano de control. `business_id` identifica al comercio contratado, pero la propiedad, administración y escritura siguen siendo de plataforma.
- **G/X:** procesos técnicos de plataforma, grants, avisos lógicos y jobs. El tenant no consulta tablas operativas directamente.
- **T/X materializado:** notificaciones/entregas que se crean en el espacio del comercio por un servicio confiable. Su RLS tenant aplica después de validar el origen de plataforma y el destinatario.

La etiqueta H expresa inmutabilidad/historial, no concede SELECT tenant ni transforma la fila en un ledger comercial. Para G/H se necesita un perfil de acceso de plano de control distinto de las políticas H/T o H/B.

## 3. Matriz de acceso lógica requerida

Los nombres siguientes son perfiles funcionales propuestos, no nombres de roles PostgreSQL ya existentes.

| Perfil lógico | SELECT | INSERT | UPDATE | DELETE |
|---|---|---|---|---|
| Runtime comercial/API | Ningún acceso directo a tablas G/H o G/X. Consume endpoints/proyecciones limitadas al comercio y permiso. | Denegado en tablas de control. | Denegado. | Denegado. |
| Servicio de suscripciones | Solo filas/campos necesarios para evaluar contrato y emitir proyecciones/grants. | Alta y transición contractual por flujo autorizado. | Solo proyecciones mutables de estado mediante transición validada; eventos append-only. | Denegado para historia y documentos. |
| Servicio de facturación | Lectura contractual/documental necesaria. | Emisión de documentos y ajustes solo conforme a política aprobada. | Sin reescritura de facturas emitidas ni pagos confirmados. | Denegado. |
| Ingreso de webhooks | Sin acceso general; solo validación del endpoint/cuenta/ambiente y referencia esperada. | Registrar recepción/idempotencia mediante servicio aislado. | Solo estado de procesamiento técnico controlado; no reescribir hechos contabilizados. | Denegado. |
| Conciliación/pagos | Lectura mínima de pagos, aplicaciones, facturas y cuenta de proveedor asignada. | Confirmaciones y aplicaciones autorizadas, idempotentes y transaccionales. | Solo estados técnicos previos a contabilización; compensación para hechos confirmados. | Denegado. |
| Soporte JIT | Lectura excepcional del caso y alcance concedido, temporal y auditada. Sin privilegios de escritura financiera por defecto. | Solo acciones explícitamente autorizadas y registradas. | Sin alterar contratos, facturas o pagos por soporte ordinario. | Denegado. |
| Auditoría/seguridad plataforma | Lectura de eventos y metadatos necesarios; secretos y datos de tarjeta excluidos. | Eventos de auditoría por servicio. | Denegado sobre historia append-only. | Denegado. |
| Migración/administración de esquema | Acceso de mantenimiento durante despliegues controlados. No usar como rol de aplicación. | Según migración aprobada. | Según migración aprobada. | Solo migración revisada; nunca runtime. |
| Jobs de retención/backup/restore | Solo alcance asignado y manifiestos necesarios. | Jobs/eventos bajo claim/lease. | Progreso operacional controlado. | Purga solo por política aprobada, hold legal y lote auditado; nunca borrado general de hechos contractuales. |

La separación de funciones debe impedir que una sola credencial de runtime pueda administrar planes, confirmar pagos, modificar contratos y borrar auditoría.

## 4. Contrato de aislamiento PostgreSQL

Antes del DDL deben documentarse y probarse estos controles:

1. El rol de runtime comercial no es propietario de tablas, no tiene `BYPASSRLS`, no puede asumir roles privilegiados y no dispone de credenciales de migración.
2. Los privilegios SQL se conceden explícitamente por esquema, tabla, secuencia, función y vista; RLS no sustituye GRANT/REVOKE.
3. Las tablas G/H y G/X no reciben políticas tenant genéricas que interpreten `business_id` como autorización suficiente.
4. El acceso tenant se expone mediante API/proyección que deriva el tenant de la identidad autenticada y verifica membresía vigente, permiso específico y estado contractual server-side.
5. Si una vista o función privilegiada atraviesa RLS, se define propietario, `search_path` seguro, argumentos no confiables, validación de tenant y permisos de ejecución. No se concede EXECUTE público por defecto.
6. Las funciones SECURITY DEFINER, si se justifican, tienen propietario no interactivo, `search_path` fijo y mínimo privilegio; no aceptan un `business_id` del cliente como prueba de identidad.
7. Las credenciales de proveedor, tokens y secretos no se incluyen en proyecciones, logs, eventos ni respuestas de API.
8. Los servicios de webhooks validan firma, cuenta, ambiente, referencia, importe y moneda antes de registrar confirmación; duplicados y reintentos son idempotentes.
9. El soporte JIT tiene caso, aprobador, actor, alcance, vencimiento, motivo y auditoría de lectura/acción; no hereda permisos comerciales ni privilegios permanentes.
10. Backups y restauraciones usan credenciales de infraestructura separadas. El runtime comercial no puede leer backups, ejecutar SQL privilegiado ni restaurar datos.
11. La restauración tenant-level se realiza en staging aislado y reconcilia después estado contractual, membresías, permisos, dispositivos y revocaciones contra el plano de control autoritativo.
12. El acceso de plataforma a datos tenant no se deriva automáticamente de administrar facturación SaaS.

## 5. Proyecciones visibles al comercio

La API puede exponer, con permiso específico, solo la información contractual necesaria:

- plan y prestaciones publicables;
- estado contractual y fechas relevantes de período/gracia/suspensión/cancelación;
- facturas/documentos descargables del propio comercio;
- pagos y aplicaciones propios, con estados comprensibles;
- avisos contractuales y estado de exportación cuando corresponda.

No exponer al tenant: catálogo interno no publicado, configuración global de proveedor, referencias sensibles de cuenta, webhooks crudos, firmas, tokens, secretos, datos de otros comercios, auditoría interna de plataforma ni detalles de soporte.

La proyección no debe permitir mutaciones directas. Solicitudes de cambio de plan, cancelación o medio de pago son comandos de API sujetos a autorización y transición server-side; no actualizaciones genéricas de filas.

## 6. Pruebas de seguridad obligatorias

Las pruebas futuras deben ejecutarse con credenciales equivalentes a producción y cubrir:

1. Runtime comercial intenta SELECT directo a cada tabla G/H y G/X: denegado.
2. Runtime intenta INSERT/UPDATE/DELETE directo: denegado.
3. Comercio A solicita por API facturas, pagos, estado o grants de comercio B: respuesta sin datos y sin filtración lateral.
4. Usuario sin permiso de facturación consulta detalle SaaS: denegado aunque tenga permisos operativos.
5. Usuario con permiso de facturación no puede cambiar plan, confirmar pago ni reactivar su contrato por escritura directa.
6. Soporte sin concesión JIT no consulta documentos; concesión vencida o de otro caso no habilita acceso.
7. Rol de webhook no puede leer secretos ni modificar suscripción fuera del flujo de conciliación.
8. Evento webhook duplicado o con firma/cuenta/ambiente inválidos no duplica ni confirma pago.
9. Vista/función SECURITY DEFINER no permite inyección de tenant, escalamiento ni acceso mediante `search_path` manipulable.
10. Runtime no puede asumir rol de migración, propietario o BYPASSRLS.
11. Restaurar comercio A no modifica contrato, revocaciones, membresías ni datos de comercio B.
12. Restauración antigua de A no reactiva una suscripción, grant o dispositivo revocado.
13. Los logs y exportaciones no incluyen tokens, secretos ni datos completos de tarjetas.
14. Las lecturas privilegiadas de soporte y las acciones de plataforma generan auditoría inmutable.

## 7. Bloqueantes antes de DDL

- Definir proveedor de identidad de plataforma y catálogo real de principales/roles de servicio.
- Aprobar segregación formal entre administración de planes, facturación, conciliación, soporte, auditoría y operaciones de infraestructura.
- Definir las tablas/vistas/API de proyección y el catálogo de permisos comerciales aplicable a consulta de suscripción y documentos.
- Definir GRANT/REVOKE, ownership, RLS/FORCE RLS, funciones, vistas, secuencias y credenciales de migración/runtime.
- Resolver si algún servicio usa SECURITY DEFINER y someterlo a revisión específica.
- Definir retención y acceso de logs/webhooks/documentos conforme a régimen legal y privacidad.
- Implementar pruebas negativas con roles reales en PostgreSQL aislado; no basta una prueba ejecutada como owner o superuser.

## 8. Estado

Este documento agrega un contrato de seguridad previo al DDL. No crea roles, grants, vistas, políticas RLS, funciones, endpoints ni workers. No se ejecutó PostgreSQL ni se realizaron pruebas. La matriz RLS y el inventario de perfiles siguen siendo especificaciones documentales. M06 permanece bloqueado.

## 9. Documentos relacionados

- `MATRIZ_POLITICAS_RLS.md` §§13–14.
- `INVENTARIO_FISICO_Y_PERFILES_RLS.md`.
- `MATRIZ_ENTIDADES_POSTGRESQL.md` §10.
- `REVISION_FISICA_RELACIONAL_SUSCRIPCIONES_FACTURACION_CONTINUIDAD.md`.
- `DICCIONARIO_FISICO_SUSCRIPCIONES_FACTURACION_SAAS.md`.


## 10. Contrato de proyección comercial y frontera de acceso — 20/12/2026

Se incorpora `CONTRATO_PROYECCION_COMERCIAL_SUSCRIPCION_SAAS_Y_FRONTERA_ACCESO_PREIMPLEMENTACION_2026-12-20.md` como complemento del cierre de seguridad.

- El comercio consulta su suscripción y documentos mediante una proyección de solo lectura construida por servicios autenticados; no recibe acceso SQL directo a G/H ni a procesos G/X.
- El tenant se deriva de identidad y membresía vigentes server-side; business_id, branch_id, rol o alcance enviados por el cliente no constituyen autoridad.
- Lectura contractual, descarga documental, cancelación, cambio de plan y gestión de usuarios/dispositivos son capacidades separadas.
- El resumen de pagos excluye credenciales, tokens, datos completos de instrumentos, payloads y referencias externas innecesarias.
- La proyección no autoriza operaciones, no reemplaza la fuente contractual ni extiende grants offline; caché atrasada no habilita escrituras.
- Soporte privilegiado permanece JIT, temporal y auditado.

El contrato no fija endpoints, códigos físicos de permisos, vistas, funciones, TTL ni URL de descarga. Se deben cotejar con el catálogo y esquema reales antes de materializar. No se crearon objetos PostgreSQL ni se ejecutaron pruebas; M06 sigue bloqueado.


## 11. Solicitudes comerciales de revisión de pagos — 20/12/2026

Se cierra documentalmente la brecha de autorización para que el comercio solicite revisión de una discrepancia de pago propio mediante el permiso tenant `subscription.payment_review.request_own`, de ámbito `self`. La capacidad se limita a presentar referencias/evidencia permitida y consultar posteriormente una proyección pública del caso; no habilita acceso JIT, lectura de notas internas, confirmación, conciliación, aplicación, reembolso ni reactivación.

El caso conserva historial append-only e idempotencia; los estados y decisiones internas pertenecen a soporte/plataforma. La clasificación propuesta es no especial, delegable con autoridad de delegación, auditoría obligatoria y sin segundo actor por defecto, dado que la presentación no modifica el contrato ni los pagos. Cualquier acción privilegiada posterior sigue el modelo de segregación de plataforma.

El contrato es documental. No se demostró ni creó un motor físico de casos, almacenamiento/escaneo de adjuntos, vistas/proyecciones, permisos SQL, API o interfaz. Los plazos de respuesta, canales, escalamiento y política de conservación de evidencia deben aprobarse antes de producción. M06 continúa bloqueado.
