# Matriz de cobertura física del plano de control SaaS — pre-DDL

**Fecha:** 20/12/2026  
**Estado:** auditoría de cobertura documental; no es DDL, migración, implementación ni aprobación de M06.  
**Alcance:** entidades del plano de control SaaS y dependencias compartidas de pagos, notificaciones, outbox, dispositivos y retención.

## 1. Dictamen

La documentación permite identificar las entidades conceptuales y varias claves candidatas, pero no existe todavía una especificación física columna-por-columna apta para DDL. La matriz maestra enumera entidades y responsabilidades; los diccionarios y auditorías agregan semántica y restricciones, pero no prueban columnas SQL completas, tipos, nulabilidad, defaults, índices ejecutables ni políticas PostgreSQL materializadas.

Esta matriz separa cuatro niveles de evidencia:

- **Confirmado documentalmente:** responsabilidad, ámbito, regla o clave expresamente establecida.
- **Candidato lógico:** campo o relación necesaria para implementar la regla, aún no aprobado como columna/tipo SQL.
- **Dependencia a reutilizar:** entidad compartida ya descrita en otra familia; no duplicarla.
- **Bloqueante:** decisión comercial, legal, temporal, de seguridad o infraestructura que impide cerrar la ficha física.

No se asignan tipos PostgreSQL, precisiones, defaults ni nulabilidades por inferencia. Los nombres de campos entre backticks son identificadores lógicos citados por documentos; salvo indicación expresa, no acreditan que exista una columna física.

## 2. Fuentes cotejadas

- `MATRIZ_ENTIDADES_POSTGRESQL.md` (sección 10).
- `DICCIONARIO_FISICO_SUSCRIPCIONES_FACTURACION_SAAS.md`.
- `DICCIONARIO_FISICO_SUSCRIPCIONES_FACTURACION_SAAS_CONTINUIDAD.md` (secciones 1–13).
- `REVISION_FISICA_RELACIONAL_SUSCRIPCIONES_FACTURACION_CONTINUIDAD.md` (claves, relaciones, avisos, grants, retención y concurrencia).
- `AUDITORIA_FISICA_MONETARIA_SUSCRIPCIONES_SAAS_2026-12-20.md`.
- `AUDITORIA_CONCILIACION_INTEGRAL_SUSCRIPCIONES_FACTURACION_PAGOS_AVISOS_GRANTS_2026-12-20.md`.
- `MATRIZ_TRANSICIONES_CICLO_VIDA_SUSCRIPCIONES_SAAS_2026-12-20.md`.
- `CIERRE_SEGURIDAD_PLANO_CONTROL_SAAS_PRE_DDL.md`.
- `MATRIZ_POLITICAS_RLS.md` e `INVENTARIO_FISICO_Y_PERFILES_RLS.md`.
- `DICCIONARIO_FISICO_PREFERENCIAS_NOTIFICACION.md`, `DICCIONARIO_FISICO_MONEDAS.md` y `CONTRATO_OUTBOX_TRANSACCIONAL_Y_ORQUESTACION_COMERCIAL_2026-12-19.md`.

## 3. Cobertura por entidad

### 3.1 Catálogo de planes

| Entidad | Responsabilidad y ámbito | Campos lógicos respaldados | Claves/relaciones documentadas | Cobertura y bloqueos |
|---|---|---|---|---|
| `subscription_plans` | Catálogo global G, administrado por plataforma; versiones publicadas inmutables. | Código estable, nombre, descripción, versión, estado publicable, vigencia, precio, moneda, periodicidad, prestaciones, límites, reglas de alta/renovación/cambio. | PK `id`; UNIQUE `(plan_code,version)`; UNIQUE `(id,version)` si la referencia compuesta lo requiere. | **Parcial.** No están aprobados nombres SQL completos, tipos, nulabilidad, defaults, representación/versionado de prestaciones y límites, moneda/precio, vigencia ni catálogo definitivo de planes. No crear tabla paralela `plans`: resolver la denominación única en esta entidad. |

### 3.2 Contrato, períodos e historia

| Entidad | Responsabilidad y ámbito | Campos lógicos respaldados | Claves/relaciones documentadas | Cobertura y bloqueos |
|---|---|---|---|---|
| `subscriptions` | Contrato autoritativo G/H de plataforma asociado a un comercio. | Comercio contractual, versión de plan, estado principal, fechas de alta/activación, referencia contractual, actor/origen de transición. La intención de cancelación es una dimensión separada del estado principal. | PK `id`; UNIQUE `(business_id,id)`; unicidad parcial por comercio para todos los estados operativos/no finalizados; referencia a versión publicada de plan. | **Parcial.** Falta decidir representación física de cancelación programada/retirada y renovación, zona horaria/corte contractual, período inicial y columnas exactas de auditoría. No usar `business_id` para conceder RLS tenant directo. |
| `subscription_periods` | Períodos mensuales G/H con snapshots contractuales. | Comercio/suscripción, plan y versión, inicio/fin semiabiertos, zona horaria aplicada, precio/moneda/periodicidad snapshot, prestaciones/límites snapshot, vencimiento, estado de facturación/pago y corte server-side. | UNIQUE `(subscription_id,id)`, `(business_id,id)`, `(subscription_id,period_number)`; FK a suscripción y versión exacta de plan; no solapamiento por comercio. | **Parcial.** No están cerrados nombres/tipos/defaults, periodo inicial, zona horaria ni anclaje mensual 29–31. La regla 29–31 sigue propuesta y no debe materializarse. El estado del período no debe fusionarse con estado de suscripción/factura/pago. |
| `subscription_events` | Historia contractual append-only G/H. | Suscripción/comercio, tipo y versión de evento, secuencia, clave idempotente, instante server-side, actor/servicio, transición y referencia de correlación. | PK `id`; UNIQUE tenant-safe; idempotencia única; secuencia por suscripción; correspondencia suscripción/comercio. | **Parcial.** Falta cerrar taxonomía/versionado, esquema de payload mínimo, claves físicas y retención. No es ledger monetario ni debe aceptar UPDATE/DELETE ordinario. |

### 3.3 Documentos y pagos de la plataforma

| Entidad | Responsabilidad y ámbito | Campos lógicos respaldados | Claves/relaciones documentadas | Cobertura y bloqueos |
|---|---|---|---|---|
| `subscription_invoices` | Documento de cargo emitido por la plataforma G/H. | Emisor, destinatario contractual, suscripción/período de origen, conceptos, base, impuestos si aplican, total, moneda, fechas, numeración/serie/tipo, estado documental y snapshots. | PK `id`; UNIQUE `(business_id,id)`; referencia compuesta al mismo comercio/suscripción/período; unicidad documental por emisor/serie/tipo/número cuando se defina el régimen. | **Bloqueada.** No están definidos emisor legal, jurisdicción, régimen, impuestos, numeración, documentos compensatorios, moneda de plataforma, precisión ni redondeo. Factura emitida inmutable; saldo de cobranza se deriva de aplicaciones/compensaciones y no altera el documento. |
| `subscription_payments` | Hecho de pago recibido por la plataforma G/H. | Importe/moneda, proveedor/canal, cuenta/ambiente, referencia externa, fecha, estados de recepción/autenticación/identificación/confirmación/conciliación, idempotencia y evidencia mínima. | PK `id`; UNIQUE `(business_id,id)`; referencia externa única por proveedor/cuenta/ambiente; clave idempotente; relación con comercio contractual. | **Bloqueada.** Proveedor, cuentas, ambientes, captura, métodos, webhooks, credenciales, comisión, conciliación manual, reembolso y contracargo no definidos. No almacenar secretos ni datos completos de tarjeta. |
| `subscription_payment_applications` | Aplicación parcial/total de pagos SaaS a facturas/cargos de plataforma G/H. | Pago, factura, importe aplicado, moneda, instante, actor/proceso, clave idempotente y referencia de compensación cuando corresponda. | PK `id`; UNIQUE `(business_id,id)`; UNIQUE tenant-scoped de idempotencia; FK compuestas a pago y factura del mismo comercio; misma moneda; límites agregados. | **Bloqueada.** Faltan columnas y tipos, escala, redondeo, locks, tratamiento del remanente y reglas de reverso. La suma aplicada no puede superar pago disponible ni saldo exigible. No convertir remanente automáticamente en crédito tenant. |
| `subscription_adjustments` | Ajustes compensatorios de plataforma, entidad opcional G/H. | Tipo, motivo, documento/contrato afectado, importe/moneda, autorización, actor, fecha y referencia externa/documental. | Referencia al documento/contrato afectado; idempotencia y unicidad por tipo/referencia cuando aplique. | **No habilitada.** No crear hasta aprobar catálogo de tipos, autorización, tratamiento fiscal, documento compensatorio y saldo remanente. No simular ajustes con importes negativos libres. |

### 3.4 Avisos, grants y continuidad

| Entidad | Responsabilidad y ámbito | Campos lógicos respaldados | Claves/relaciones documentadas | Cobertura y bloqueos |
|---|---|---|---|---|
| `subscription_notices` | Intención/planificación de aviso G/X; no representa entrega por canal. | Comercio/evento/periodo/factura de origen, tipo, versión de plantilla, fecha prevista, destinatario lógico, estado de preparación e idempotencia. | UNIQUE por evento origen + tenant + tipo + destinatario lógico + versión. | **Parcial.** Deben cerrarse columnas, destinatario lógico y correlación con notificación común. El fallo de entrega no revierte vencimiento, suspensión ni cancelación. |
| `subscription_access_grants` | Grant offline emitido por plataforma G/X. | Comercio, dispositivo, usuario/membresía cuando corresponda, secuencia, emisión server-side, expiración máxima, versión de política, estado contractual observado, alcance permitido, firma verificable y revocación. | FK compuesta al dispositivo registrado del mismo comercio; UNIQUE `(business_id,device_id,grant_sequence)`; nonce/identificador único. | **Parcial/bloqueada por evidencia temporal.** Duración máxima 72 h desde confirmación válida server-side. La firma prueba origen/integridad, no fecha absoluta de una operación offline. No aceptar reloj local como evidencia; preservar cola y evaluar cada comando al sincronizar. |
| `subscription_retention_jobs` | Jobs G/X para evaluar ventana de retención/cierre. | Tipo/objetivo/ventana, estado de claim, lease, intentos, próxima ejecución, resultado y clave idempotente. | UNIQUE parcial por tenant + tipo + ventana/objetivo mientras exista ejecución activa; claim/lease. | **Dependiente.** Reutilizar motor general de jobs si existe. No se confirmó su esquema ni debe crearse motor duplicado. |
| `subscription_retention_events` | Evidencia append-only G/H de exportación, legal hold, conservación, anonimización y baja. | Expediente/tenant, tipo de evento, alcance, motivo/autoridad, actor/servicio, fecha server-side, secuencia, idempotencia y resultado. | UNIQUE por idempotency key y secuencia del expediente/tenant. | **Parcial.** Falta cerrar catálogo de eventos, vínculo con legal hold, retención legal, aprobación independiente y evidencia verificable de purga/cierre. |
| `subscription_backup_jobs` | Seguimiento técnico opcional G/X. | Referencia al motor común de jobs, alcance, punto temporal, tipo y resultado de backup/restauración. | Unicidad por alcance + punto temporal + tipo, solo si se mantiene entidad propia. | **No habilitada por defecto.** Reutilizar motor común; crear esta entidad solo si la auditoría demuestra una necesidad que el motor existente no cubre. |

## 4. Dependencias compartidas: reutilizar, no duplicar

| Dependencia | Evidencia documental | Regla para el plano SaaS | Estado de cotejo |
|---|---|---|---|
| `notifications` | La matriz maestra y la revisión relacional describen notificación lógica tenant-scoped. | Materializar una notificación por destinatario autorizado; conservar referencia verificable al aviso SaaS y al tenant mediante FK compuesta o correlación opaca validada por servicio. | **Entidad compartida documentada; columnas exactas y FK de origen pendientes de cotejo físico.** |
| `notification_deliveries` | La revisión relacional y el diccionario de preferencias la definen como intentos/resultados por canal. | Reintentos por canal sobre la misma notificación; idempotencia por notificación/destinatario/canal/secuencia de intento. No almacenar estado de proveedor en `subscription_notices`. | **Entidad compartida documentada; contrato físico completo pendiente.** |
| `notification_preferences` | Diccionario físico dedicado. | Preferencia no concede acceso ni suprime avisos contractuales/legalmente obligatorios. No agregar preferencias paralelas SaaS. | **Diccionario preliminar existente; catálogo de canales/eventos y defaults siguen pendientes.** |
| `outbox_events` | Contrato transaccional común la define como entidad lógica propuesta. | Insertar en la transacción productora; publicar post-commit; at-least-once; consumidor idempotente. No crear una outbox SaaS separada sin prueba de incompatibilidad. | **Concepto documentado; existencia física no demostrada.** |
| Inbox de eventos externos | Auditoría integral exige recepción durable, autenticación, idempotencia, hash y cuarentena de conflictos. | Antes de crear tabla, verificar si existe inbox genérico reutilizable. Clave natural incluye proveedor/cuenta/ambiente/ID externo; mismo ID y hash distinto es conflicto, nunca sobrescritura. | **Bloqueante: no hay evidencia documental de entidad genérica física ni decisión de reutilización.** |
| Dispositivos y vínculo comercio-dispositivo | Diccionario de identidad/sesiones y revisión relacional SaaS. | El grant debe referenciar dispositivo registrado y vínculo vigente del mismo comercio; revocación prevalece. | **Entidades compartidas documentadas; FK exacta y evidencia temporal pendientes.** |
| Motor de jobs | Retención y backup deben usar claim/lease e idempotencia. | Reutilizar motor general si existe; no crear jobs paralelos solo para SaaS. | **Existencia/capacidades físicas no demostradas en los documentos cotejados.** |

## 5. Invariantes físicos transversales que deberán traducirse a DDL/servicios

1. **Plano de control:** las filas G/H y G/X pertenecen a plataforma aunque incluyan `business_id`. El runtime comercial no recibe GRANT directo ni RLS tenant sobre ellas; consulta proyecciones/API autorizadas.
2. **Unicidad contractual:** una suscripción operativa por comercio; la cancelación programada es dimensión separada y no convierte una suscripción suspendida en activa.
3. **Períodos:** intervalos semiabiertos `[starts_at, ends_at)`; inicio menor que fin; sin solapamiento por comercio; snapshot de plan y precio inmutable.
4. **Factura:** documento emitido inmutable; estado documental separado del saldo de cobranza derivado y del estado contractual.
5. **Pago:** no reactiva por recepción, autenticación o identificación aisladas. Requiere pago confirmado, conciliado y aplicado suficientemente a deuda exigible.
6. **Aplicaciones:** mismo comercio y moneda; importes positivos; suma aplicada acotada por pago disponible y saldo exigible; concurrencia protegida por locks/transacción.
7. **Eventos externos:** inbox durable e idempotente; autenticar antes de confirmar; eventos duplicados no duplican efectos; hash divergente para misma clave se pone en conflicto/cuarentena.
8. **Avisos:** aviso lógico, notificación por destinatario y entrega por canal son capas distintas. Fallos externos no revierten transiciones contractuales.
9. **Offline:** grant máximo 72 h desde confirmación server-side; no prueba temporal absoluta; revocación no elimina cola local, pero cada operación se valida individualmente al sincronizar.
10. **Retención/restauración:** 90 días desde cancelación efectiva; legal hold prevalece; restaurar tenant no restaura contrato, pagos, revocaciones ni grants.
11. **Auditoría:** hechos contractuales append-only; efectos externos mediante outbox post-commit; garantía at-least-once más deduplicación, no exactly-once.

## 6. Bloqueantes agrupados por decisión necesaria

### B1 — Comercial y contractual
- Catálogo de planes, precios, límites, prestaciones, alta, prueba gratuita, promociones y prorrateo.
- Moneda contractual de plataforma y tratamiento de cambios.
- Período inicial, vencimiento y regla mensual 29–31.
- Zona horaria contractual y corte inequívoco.

### B2 — Legal, fiscal y documental
- Entidad legal emisora, jurisdicción, régimen e impuestos.
- Tipos de documentos, series/puntos, numeración y conservación.
- Política de notas de crédito/débito, reembolsos y documentos compensatorios.

### B3 — Proveedor y contabilidad de pagos
- Proveedor, cuenta y ambiente; captura frente a autorización.
- Medios aceptados, verificación de firma, eventos fuera de orden y conciliación manual.
- Precisión, escala, redondeo, prorrateos, comisiones, remanentes, reversos y contracargos.

### B4 — Infraestructura y evidencia
- Confirmar inbox/outbox y motor de jobs reutilizables.
- Definir almacenamiento de payload mínimo, hash, cuarentena, retención y observabilidad.
- Fuente temporal atestada para resolver operaciones offline ambiguas o proceso formal de revisión manual.
- Proveedor/región, cifrado, custodia/rotación de claves y RPO/RTO.

### B5 — Seguridad y operación
- Principales/roles reales de plataforma, separación de credenciales y GRANT/REVOKE.
- Proyecciones/API visibles al comercio y permisos específicos.
- RLS/FORCE RLS, ownership, funciones privilegiadas, soporte JIT y pruebas negativas con roles equivalentes a producción.
- Legal hold, retención de documentos/logs/webhooks y proceso de cierre.

## 7. Decisiones que no deben inferirse ni materializarse

- No asumir ARS como moneda contractual de la plataforma porque ARS sea valor predeterminado para comercios argentinos.
- No inventar `amount`, `currency_code`, `total_amount`, `tax_amount` ni tipos `NUMERIC(p,s)` como columnas aprobadas.
- No materializar la regla de anclaje 29–31 mientras siga propuesta.
- No crear `subscription_adjustments`, inbox, motor de jobs o backup jobs duplicados sin decisión y cotejo.
- No convertir saldo remanente de pago SaaS en crédito comercial del tenant.
- No permitir que el tenant consulte tablas G/H o G/X directamente por contener su `business_id`.
- No considerar firma del grant, secuencia local o reloj del dispositivo como prueba de tiempo absoluto.
- No crear DDL, migraciones o datos productivos hasta resolver bloqueantes y aprobar la matriz.

## 8. Secuencia de trabajo posterior

1. Completar inventario físico real de tablas compartidas `notifications`, `notification_deliveries`, outbox, inbox, dispositivos y jobs, distinguiendo matriz conceptual de DDL existente.
2. Completar ficha de columnas candidatas para cada entidad SaaS, con tipo/nulabilidad/default marcados como **no aprobados** hasta contar con decisión autoritativa.
3. Resolver decisiones B1–B5 con evidencia y aprobación del responsable correspondiente.
4. Conciliar PK/UNIQUE/FK/índices y restricciones agregadas con la matriz relacional.
5. Cerrar matriz de acceso por rol, operación, tabla, vista y función.
6. Preparar DDL en rama aislada, revisar migraciones y ejecutar PostgreSQL de prueba con roles no privilegiados.
7. Ejecutar pruebas positivas, negativas, concurrencia, idempotencia, restauración y recuperación; registrar resultados reproducibles.
8. Habilitar M06 solo después de aprobar todos los bloqueantes y las pruebas.

## 9. Estado de implementación

Esta entrega es una matriz de cobertura documental. No se crearon tablas, columnas, índices, constraints, funciones, roles, grants, políticas RLS, endpoints, workers ni webhooks. No se ejecutó PostgreSQL ni se modificó una base de datos. M06 continúa bloqueado.


## 10. Resultado del cotejo de dependencias compartidas — 20/12/2026

La auditoría complementaria [AUDITORIA_COTEJO_DEPENDENCIAS_COMPARTIDAS_SAAS_2026-12-20.md](AUDITORIA_COTEJO_DEPENDENCIAS_COMPARTIDAS_SAAS_2026-12-20.md) precisa el nivel de evidencia de las dependencias:

- Notificaciones: `notifications`, `notification_deliveries`, `notification_preferences`, `notification_groups` y `notification_group_memberships` se reutilizan a nivel de modelo; falta cotejar DDL, columnas, índices, claim/lease y RLS ejecutables.
- Dispositivos: `registered_devices` y `business_device_registrations` ya tienen diccionarios físicos detallados; falta cerrar la FK exacta del grant y la evidencia temporal de operaciones offline.
- Outbox: `outbox_events` es un contrato lógico común, no una tabla física demostrada.
- Inbox de webhooks: requisito de conciliación documentado, pero no hay entidad genérica física confirmada.
- Jobs: no se ha demostrado un motor general con claim/lease, idempotencia y recuperación; no crear jobs SaaS especializados hasta verificarlo.

La inspección del árbol de `main` encontró README, documentación y pruebas; no demuestra migraciones productivas ni una base PostgreSQL conectada. El cotejo se limita al repositorio/documentos inspeccionados y no excluye infraestructura externa en otro entorno.


## 11. Decisión registrada: proveedor de pagos diferido — 20/12/2026

El responsable del proyecto confirma que definirá el proveedor de cobros SaaS más adelante. La decisión queda **diferida**, no sustituida por una elección supuesta. El contrato provider-neutral está en `CONTRATO_NEUTRAL_ADAPTADOR_PAGOS_SAAS_SIN_PROVEEDOR_2026-12-20.md`.

- No bloquea completar el dominio contractual, períodos, facturas como documentos internos, aplicaciones abstractas, estados de cobranza, reglas de conciliación ni interfaz lógica del adaptador.
- Sí bloquea SDK/API/webhooks reales, cuentas/ambientes, credenciales, pruebas sandbox, conciliación automática específica y cobros productivos.
- La moneda contractual de plataforma, precisión, redondeo, fiscalidad, emisor y numeración siguen siendo bloqueantes independientes; diferir proveedor no resuelve esas decisiones.
- No crear inbox específico del proveedor ni columnas con semántica propietaria hasta elegirlo y cotejar infraestructura común.


## 12. Especificación neutral del núcleo contractual y períodos — 20/12/2026

Se incorpora `ESPECIFICACION_NEUTRAL_NUCLEO_CONTRACTUAL_Y_PERIODOS_SAAS_PRE_DDL_2026-12-20.md` como contrato lógico consolidado para planes versionados, suscripciones, períodos, cargos, documentos, pagos y aplicaciones.

- Distingue estado principal de servicio, intención de cancelación, período, documento, cobranza y pago.
- Define atributos semánticos candidatos e invariantes sin convertirlos en nombres o tipos SQL aprobados.
- Reitera snapshots inmutables, períodos semiabiertos, renovación por nuevo período, idempotencia y atomicidad de eventos/proyección.
- Mantiene bloqueados calendario 29–31, zona horaria/corte, período inicial, política monetaria y fiscal, claves/DDL reales, seguridad materializada y pruebas PostgreSQL.
- El proveedor de pagos continúa diferido y no bloquea el diseño neutral.

La especificación no crea ni acredita estructura ejecutable. No modifica la aprobación de M06, que permanece bloqueado.


## 13. Contrato de proyección comercial y frontera de acceso — 20/12/2026

Se añade como documento relacionado `CONTRATO_PROYECCION_COMERCIAL_SUSCRIPCION_SAAS_Y_FRONTERA_ACCESO_PREIMPLEMENTACION_2026-12-20.md`.

La cobertura lógica ahora incluye la salida de lectura para el comercio, además de las entidades internas del plano de control:
- resumen contractual y estado de acceso;
- prestaciones/límites efectivos según snapshot;
- documentos y cobranza, condicionados a política monetaria/fiscal aprobada;
- estado de pago normalizado, sin secretos ni datos sensibles del proveedor;
- avisos dirigidos al destinatario autorizado;
- comandos separados y autorizados para cancelación, cambio de plan y descarga.

La proyección es solo lectura, tenant-scoped y server-side. No habilita acceso SQL tenant a G/H/GX, no es fuente autoritativa y no sustituye grants offline. Quedan pendientes mapeo al catálogo físico de permisos, contratos API, TTL/invalidez de caché, materialización de RLS/roles y pruebas negativas con roles runtime.

Este agregado es especificación; no acredita vistas, endpoints, funciones ni controles ejecutables. M06 permanece bloqueado.


## 14. Solicitud de revisión de pagos desde el comercio — 20/12/2026

Se incorpora al alcance lógico la capacidad tenant `subscription.payment_review.request_own`, ámbito `self`, para presentar un caso sobre un pago propio. La resolución, conciliación, acceso JIT y decisiones contractuales permanecen en el plano de plataforma. El caso tiene historial, idempotencia, adjuntos restringidos y proyección pública separada de notas internas.

No se confirma infraestructura física de tickets/casos ni almacenamiento/antimalware de adjuntos. Se requiere cotejar si el subsistema de incidencias de seguridad puede reutilizarse sin mezclar dominios, confidencialidad o permisos; no crear tabla paralela hasta ese cotejo. M06 sigue bloqueado.


## 15. Separación del subsistema de incidencias de seguridad y casos comerciales — 20/12/2026

El cotejo confirma que `security_alerts` y `security_alert_configuration_incidents` no sirven como expedientes de reclamos de pago: su semántica es alerta de seguridad y falta crítica de destinatarios. Se reutilizan conceptualmente `audit_events`, `notifications` y `notification_deliveries`, sujetos a validación de DDL/RLS/servicios; no se duplican colas ni entregas. Los casos comerciales necesitan dominio e historial separados. Los nombres de entidades candidatos no son tablas aprobadas ni se altera el conteo físico. Véase `DECISION_REUTILIZACION_INCIDENCIAS_CASOS_COMERCIALES_SAAS_2026-12-20.md`. M06 continúa bloqueado.


## 16. Cobertura lógica de atención de casos comerciales — 20/12/2026

Se incorpora el contrato `CONTRATO_WORKFLOW_ASIGNACION_MENSAJES_Y_ESCALAMIENTO_CASOS_SAAS_PREIMPLEMENTACION_2026-12-20.md` como especificación del dominio de atención, sin aprobar entidades físicas.

Cobertura lógica pendiente de materialización:
- caso y estado actual con versión de concurrencia;
- eventos append-only para transición, triage, asignación, reasignación, publicación, resolución y cierre;
- clasificación y asignación interna separadas del estado;
- mensajes públicos y notas privadas con visibilidad explícita;
- adjuntos privados con cuarentena/antimalware;
- proyección tenant de solo lectura, limitada al caso propio y mensajes publicables;
- integración de avisos mediante notificaciones/outbox compartidos, si su implementación física se verifica.

No se crea una cola de soporte ni una tabla de entregas paralela. Los grupos de notificación no son asignación ni autorización. Los candidatos semánticos existentes no fijan cardinalidad, columnas, PK/FK, índices ni RLS.

Bloqueantes específicos: confirmar ticketing externo; mapear permisos tenant para lectura/respuesta/adjuntos/descarga/reapertura; cerrar principales y permisos de plataforma; definir regla de cierre/reapertura, SLA/equipos/prioridad, retención y almacenamiento seguro; verificar DDL/RLS/outbox/jobs/notificaciones y ejecutar pruebas PostgreSQL reales. No se aprueba DDL ni M06.

## 17. Cobertura de aceptación de casos comerciales — 20/12/2026

La matriz `MATRIZ_PRUEBAS_ACEPTACION_SEGURIDAD_CASOS_COMERCIALES_SAAS_PRE_DDL_2026-12-20.md` define 64 escenarios propuestos para cubrir aislamiento, permisos, workflow, concurrencia, mensajes públicos/privados, notificaciones, adjuntos, JIT, auditoría, separación financiera, integración y recuperación. No existe todavía modelo físico aprobado para ejecutarlos. El harness RLS existente de dos tablas es sintético y no sustituye esta suite. No se crearon entidades ni se aprobaron predicados RLS por esta matriz.

## 18. Contrato físico preliminar de casos comerciales — 20/12/2026

Se documentó una propuesta neutral a proveedor en `CONTRATO_FISICO_PRELIMINAR_CASOS_COMERCIALES_SAAS_PRE_DDL_2026-12-20.md`. Incluye cuatro entidades candidatas, relaciones tenant-safe, referencias no resueltas al plano G/H, auditoría/notificaciones compartidas, concurrencia, proyección tenant y bloqueantes de RLS/roles/storage/outbox. No se agregaron entidades al inventario aprobado ni se generó DDL; el cotejo físico productivo continúa pendiente.


## 19. Matriz consolidada de bloqueantes y decisiones — 20/12/2026

La consolidación transversal se encuentra en `MATRIZ_CONSOLIDADA_BLOQUEANTES_FISICOS_Y_DECISIONES_SAAS_PRE_DDL_2026-12-20.md`. Esa matriz amplía el alcance del plano de control a identidad, tenancy, principals, RLS, integridad relacional, transacciones, locks, idempotencia, outbox/inbox/jobs, conciliación, offline, storage, backups, cifrado, observabilidad y despliegue.

Criterio de lectura: los diccionarios y matrices son evidencia de diseño documental; no prueban tablas, políticas, workers ni servicios desplegados. Se distinguen prioridades P0 (seguridad/autoridad), P1 (integridad/continuidad) y P2 (operación/proveedores). Los bloqueantes de pagos, autenticación, infraestructura, claves, RPO/RTO y evidencia temporal offline permanecen pendientes; no se inventan proveedores ni parámetros.

La nueva matriz conserva las decisiones funcionales cerradas, mantiene diferida la decisión ticketing externo vs módulo propio y propone gates verificables antes de M06. No sustituye el inventario maestro ni aprueba entidades candidatas. No se generó DDL ni se ejecutó PostgreSQL.
