# Auditoría de cotejo de dependencias compartidas del plano SaaS

**Fecha:** 20/12/2026  
**Estado:** auditoría documental del inventario; no es inspección de una base PostgreSQL conectada, DDL ni implementación.  
**Objetivo:** determinar qué subsistemas compartidos del modelo NaturalGestion pueden reutilizarse para suscripciones SaaS y cuáles todavía no tienen evidencia física suficiente.

## 1. Dictamen

El modelo documental ya contempla un motor común de notificaciones y un vínculo físico de dispositivos por comercio. En cambio, no se ha demostrado la existencia de una tabla outbox ejecutable, inbox durable para webhooks ni motor general de jobs. La matriz maestra enumera entidades conceptuales, pero el repositorio revisado no contiene migraciones ni DDL productivo que permitan afirmar que esas tablas existen en PostgreSQL.

Conclusión operativa: reutilizar el modelo de notificaciones y el registro de dispositivos; mantener outbox, inbox y jobs como contratos pendientes de verificación/implementación; no crear entidades duplicadas ni declarar una infraestructura inexistente.

## 2. Notificaciones: reutilización confirmada a nivel de modelo

### 2.1 Entidades compartidas

La matriz maestra y la revisión física de auditoría/alertas/notificaciones contemplan:

- `notifications`: notificación lógica, con destinatario inequívoco, origen y versión/idempotencia.
- `notification_deliveries`: intentos/resultados por canal, con reintentos, claim/lease e idempotencia.
- `notification_preferences`: preferencias por comercio/usuario/canal/tipo de evento.
- `notification_groups`: grupos de destinatarios autorizados.
- `notification_group_memberships`: historial de integrantes de grupos.

La revisión física de notificaciones establece explícitamente que alertas y avisos SaaS deben reutilizar estas entidades; no crear una segunda cola ni tablas paralelas de entrega.

### 2.2 Contrato de integración SaaS

1. `subscription_notices` conserva la intención/planificación contractual: evento de origen, tipo, versión de plantilla, fecha prevista, destinatario lógico y clave idempotente.
2. El servicio de plataforma resuelve destinatarios vigentes y autorizados; no se conserva como destinatario operativo una membresía revocada.
3. Para cada destinatario autorizado, el servicio materializa una notificación en el ámbito tenant que corresponda.
4. La notificación tenant conserva una referencia verificable al aviso de plataforma y al comercio, mediante relación tenant-safe o correlación opaca validada por el servicio.
5. `notification_deliveries` registra los canales y los intentos; un reintento no crea otra notificación lógica.
6. Preferencias no conceden permisos ni pueden suprimir avisos contractuales/legalmente obligatorios.
7. Un fallo de correo, push o mensajería no revierte una transición de vencimiento, gracia, suspensión o cancelación.

### 2.3 Pendiente físico

Aunque las entidades y responsabilidades están documentadas, no se ha cotejado DDL ejecutable que confirme columnas, tipos, nulabilidad, claves, constraints, índices, triggers, funciones de claim ni políticas RLS reales de estas tablas. La matriz de cobertura SaaS no debe interpretarse como validación física del motor común.

**Estado:** reutilización lógica aprobada en documentación; contrato físico/ejecutable pendiente.

## 3. Dispositivos: vínculo existente en el modelo, grant SaaS incompleto

### 3.1 Entidades compartidas

El modelo de identidad y sincronización distingue correctamente:

- `registered_devices`: dispositivo global asociado a una identidad.
- `business_device_registrations`: habilitación del dispositivo dentro de un comercio, con usuario, membresía, estado, alcance y revocación.
- `device_sync_cursors`, `sync_operations` y `sync_conflicts`: cursor, comandos idempotentes y conflictos de sincronización.

El diccionario de identidad y el de sincronización contienen una ficha detallada de `business_device_registrations`, incluyendo FK compuestas a dispositivo, usuario y membresía del mismo comercio, estado revocable, versión de credenciales e índices candidatos.

### 3.2 Integración requerida con grants

`subscription_access_grants` debe referenciar la registración tenant-device, no solamente un ID global de dispositivo. La autorización efectiva se valida contra:
- comercio asociado;
- dispositivo global activo;
- vínculo del dispositivo con el comercio vigente;
- usuario/membresía que corresponda;
- secuencia y versión de credenciales;
- estado contractual autoritativo y revocaciones.

El grant no debe duplicar la tabla de dispositivos ni convertirse en una credencial reutilizable. Su vigencia máxima sigue siendo 72 horas desde una confirmación server-side válida.

### 3.3 Pendiente probatorio

La firma del grant acredita origen e integridad, no el instante absoluto de creación de una operación offline. No hay una fuente temporal atestada definida. Si no se incorpora evidencia confiable, toda operación cuya anterioridad a una suspensión sea dudosa debe quedar en revisión; la cola se preserva y cada comando se decide individualmente al sincronizar.

**Estado:** reutilización del registro de dispositivos documentada; relación física completa grant-dispositivo y evidencia temporal pendientes.

## 4. Outbox: contrato común documentado, tabla física no demostrada

El contrato común describe `outbox_events` como entidad lógica propuesta, insertada en la misma transacción que el hecho de dominio. La publicación se realiza post-commit, con lease, reintentos, dead-letter, versionado, hash e idempotencia del consumidor.

La matriz maestra y los documentos revisados no acreditan una tabla `outbox_events` ya materializada ni migraciones que la creen.

Reglas:
- No crear una outbox específica de SaaS si la infraestructura común puede cubrir el caso.
- No ejecutar llamadas externas dentro de la transacción ni mantener locks durante I/O.
- No mover a outbox hechos internos que deban confirmarse atómicamente con su dominio.
- Garantía de red: at-least-once más deduplicación/idempotencia; no prometer exactly-once.
- El payload no debe contener secretos ni datos personales innecesarios.

**Estado:** contrato arquitectónico común; existencia física, workers y consumidores no demostrados.

## 5. Inbox de webhooks: requisito nuevo de conciliación sin entidad confirmada

La auditoría integral SaaS requiere una recepción durable de eventos externos para evitar pérdida entre recepción HTTP y procesamiento, soportar duplicados, reintentos, eventos fuera de orden y conflictos de hash.

No se encontró en el inventario maestro una entidad inequívoca de inbox de webhooks ni un diccionario físico que confirme un mecanismo genérico reutilizable.

Contrato mínimo pendiente de diseño:
- identificar proveedor, cuenta, ambiente e ID externo del evento;
- conservar hash canónico y metadatos de recepción;
- verificar firma, emisor, cuenta, ambiente, estructura y antigüedad según contrato antes de autorizar efectos;
- registrar durablemente antes de responder aceptación al proveedor;
- deduplicar por proveedor + cuenta + ambiente + ID externo;
- mismo ID y mismo hash: recuperar el resultado previo;
- mismo ID y hash distinto: conflicto/cuarentena y alerta, nunca sobrescritura;
- procesar de forma idempotente y tolerar eventos duplicados/fuera de orden;
- separar recepción, autenticación, identificación, confirmación, conciliación y aplicación del pago;
- minimizar payload y retenerlo según política legal/operativa; nunca guardar secretos o datos completos de tarjetas.

No se aprueba aquí el nombre de tabla, columnas, tipos ni DDL. Primero debe verificarse si el backend/proveedor elegido ofrece una inbox durable adecuada o si existe un componente común fuera de este repositorio.

**Estado:** bloqueante para facturación automatizada; no hay entidad física confirmada.

## 6. Motor de jobs: reutilización deseable, existencia no probada

La documentación de retención y backup recomienda claim/lease, idempotencia y reutilización de un motor general de jobs para evitar tablas especializadas duplicadas. Sin embargo, el inventario maestro revisado no demuestra un motor común con capacidades suficientes ni su DDL.

Antes de crear `subscription_retention_jobs` o `subscription_backup_jobs`, cotejar:
- tabla/servicio de jobs ya existente en la infraestructura real;
- claim atómico y lease recuperable;
- clave idempotente por objetivo/ventana;
- backoff, límite de intentos, dead-letter y reanudación;
- exclusión de ejecuciones simultáneas por tenant/objetivo;
- auditoría y métricas;
- ejecución segura con credenciales de plataforma de mínimo privilegio.

Si el motor existente cumple, usarlo. Si no existe o no cubre la semántica requerida, diseñar un único motor general de jobs; no construir uno separado para cada módulo.

**Estado:** no confirmado; requiere decisión de infraestructura y evidencia del entorno de ejecución.

## 7. Evidencia del repositorio y límites de esta auditoría

En la raíz de `main` se observan `README.md`, `docs/` y `tests/`. La documentación y el harness RLS sintético no prueban que existan migraciones productivas, tablas PostgreSQL, servicios, workers, webhooks ni aplicación desplegable. El harness citado no sustituye pruebas de flujos SaaS ni ejecución de PostgreSQL real.

La conclusión se limita al árbol y documentos inspeccionados. No permite afirmar que no exista infraestructura externa o en otro repositorio/entorno.

## 8. Acciones siguientes

1. Obtener evidencia del backend/infraestructura que alojará NaturalGestion: migraciones, esquema real, workers y jobs existentes.
2. Cotejar el esquema físico común de `notifications`, `notification_deliveries` y dispositivos antes de diseñar la FK/correlación SaaS.
3. Resolver si existe outbox general y formalizar su contrato físico si se confirma.
4. Definir proveedor de pagos y mecanismo de recepción durable de webhooks; después diseñar inbox sin duplicar capacidades.
5. Confirmar motor de jobs o diseñar uno general, con permisos y observabilidad.
6. Cerrar grants offline con el registro de dispositivos y política explícita de operaciones temporalmente ambiguas.
7. Actualizar la matriz de cobertura SaaS y roadmap con evidencia concreta; recién entonces preparar DDL y pruebas.

## 9. Estado de implementación

No se crearon tablas, migraciones, workers, endpoints, webhooks, colas ni políticas SQL. No se ejecutó PostgreSQL. Esta auditoría es documental y no habilita M06.

## 10. Aplicación al contrato físico preliminar de casos comerciales — 20/12/2026

El documento `CONTRATO_FISICO_PRELIMINAR_CASOS_COMERCIALES_SAAS_PRE_DDL_2026-12-20.md` utiliza las dependencias compartidas únicamente como contratos conceptuales. `audit_events`, `notifications` y `notification_deliveries` no se consideran físicamente disponibles hasta cotejar DDL, columnas, FK, índices, RLS, grants y workers. No se propone outbox/inbox/job paralelo.

La referencia de membresía puede apoyarse conceptualmente en `business_memberships`, pero la identidad de principales de plataforma no está resuelta. Las referencias a suscripción/pago permanecen sin FK hasta cotejar claves del plano G/H. No se agregan entidades al inventario maestro ni se ejecuta DDL.


## 11. Consolidación transversal de bloqueantes — 20/12/2026

La matriz `MATRIZ_CONSOLIDADA_BLOQUEANTES_FISICOS_Y_DECISIONES_SAAS_PRE_DDL_2026-12-20.md` incorpora este cotejo como evidencia para los dominios de notificaciones, dispositivos, outbox, inbox de webhooks y jobs, y lo cruza con identidad, RLS, transacciones, pagos, storage, backups y despliegue.

Se ratifican estas reglas:

- Notificaciones y dispositivos están especificados a nivel de modelo; su disponibilidad física/ejecutable debe demostrarse con DDL, claves, índices, RLS/grants y servicios.
- Outbox común, inbox durable y motor general de jobs no se declaran existentes por estar documentados como contratos.
- No crear outbox, inbox, cola de asignación o motor de jobs específico por módulo sin cotejar primero la infraestructura compartida.
- La recepción de webhook y la conciliación de pagos no modifican por sí solas el estado contractual.
- Las dependencias P0 de identidad, principals, tenancy y RLS anteceden a la habilitación de trabajadores y procesos tenant-scoped.
- M06 continúa bloqueado por falta de artefactos ejecutables y pruebas con PostgreSQL real.

Esta referencia no altera las decisiones cerradas ni selecciona proveedor, inbox, motor de jobs o infraestructura.
