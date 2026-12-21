# Contrato físico preliminar — casos comerciales SaaS

**Fecha:** 20/12/2026  
**Estado:** propuesta física de trabajo, no aprobada para DDL. No es migración, esquema materializado ni implementación.  
**Ámbito:** solicitudes de revisión de pagos de suscripción y atención interna de casos comerciales.  
**Compatibilidad:** neutral a la decisión pendiente entre ticketing externo y módulo propio.

## 1. Dictamen

El dominio de casos comerciales necesita conservar expediente, historial, conversación y evidencia sin reutilizar las alertas de seguridad. Se mantiene la decisión vigente:

- No reutilizar `security_alerts`, `security_alert_events` ni `security_alert_configuration_incidents` como casos de soporte.
- Reutilizar conceptualmente `audit_events`, `notifications` y `notification_deliveries`, sujetos a verificación física.
- No crear otra cola de notificaciones, outbox o motor de jobs.
- No crear tablas ni permisos productivos hasta resolver las decisiones y verificar el modelo físico compartido.
- Si se elige proveedor externo, este contrato sirve como modelo canónico de mapeo y control de integración; no obliga a duplicar en PostgreSQL cada entidad del proveedor.
- Si se elige módulo propio, los objetos de este documento son candidatos sujetos a revisión del inventario maestro y aprobación explícita.

Se propone un núcleo mínimo de cuatro entidades candidatas: caso, evento, mensaje y metadatos de adjuntos. No se aumenta por ahora el inventario maestro ni se fija que las cuatro deban existir si una alternativa externa cubre parte de la responsabilidad.

## 2. Límites de confianza y clasificación de datos

### 2.1 Tenancy y autoridad

Cada caso está asociado a un único comercio. `business_id` es obligatorio en el agregado comercial y en todos sus hijos. La identidad del comercio, la membresía, la suscripción y el pago se resuelven en servidor desde autenticación y referencias autoritativas; nunca se aceptan como verdad los valores enviados por Android/web.

El caso pertenece al dominio de atención de plataforma, aunque su expediente esté vinculado a un tenant. No se concede a los roles comerciales acceso SQL directo a tablas operativas internas. La consulta del comercio se realiza mediante una proyección/servicio que filtra campos, mensajes publicables y adjuntos autorizados. El mecanismo físico exacto de RLS y roles queda pendiente.

### 2.2 Clasificación candidata

| Dato | Clasificación | Acceso previsto |
|---|---|---|
| Identidad del caso, categoría de entrada, estado normalizado, fechas publicables | Tenant-scoped / public projection | Comercio titular con permiso de lectura aprobado |
| Suscripción/pago referenciado y datos de conciliación | Control-plane sensitive | Servicio de plataforma; proyección mínima |
| Triage, asignación, prioridad interna, investigación y señales de riesgo | Platform confidential | Personal de plataforma autorizado |
| Mensaje público | Tenant-visible | Comercio titular y plataforma autorizada |
| Nota interna | Platform confidential | Plataforma autorizada, JIT cuando corresponda |
| Metadatos/binario de adjuntos | Private evidence | Acceso temporal y auditado; no URL pública |
| Historial de dominio | Append-only | Vista filtrada según audiencia y permiso |
| Auditoría transversal | Audit restricted | Servicio y roles de auditoría; nunca sustituye el historial del caso |

No incluir contenido de notas internas en notificaciones, correo, push, logs, exports tenant ni mensajes de error.

## 3. Entidades candidatas

Los nombres son candidatos semánticos y no códigos aprobados. Tipos PostgreSQL indicados como orientación, sujetos a las convenciones finales del modelo.

### 3.1 `saas_support_cases` — agregado del caso

**Ámbito candidato:** T, con escritura exclusiva por servicio de plataforma. No conceder SELECT directo de la fila completa a roles tenant.

| Campo candidato | Tipo orientativo | Regla |
|---|---|---|
| `id` | UUID | PK opaca, generada server-side |
| `business_id` | UUID | NOT NULL; tenant dueño del caso |
| `case_sequence` | BIGINT | Secuencia estable por tenant o mecanismo equivalente |
| `origin_type` | TEXT | Catálogo cerrado y versionado; ej. revisión de pago |
| `origin_reference` | UUID/TEXT | Referencia resuelta por servicio; no autoriza por sí sola |
| `subscription_reference` | UUID/TEXT | Referencia al plano de control; FK exacta pendiente |
| `payment_reference` | UUID/TEXT | Referencia al pago del plano de control; FK exacta pendiente |
| `submitted_by_membership_id` | UUID | Membresía del mismo tenant |
| `category_code` | TEXT | Categoría cerrada/versionada |
| `status` | TEXT | Estado lógico canónico, CHECK/catálogo pendiente |
| `internal_priority` | TEXT | Nullable; no habilitar hasta aprobar taxonomía |
| `assigned_team_reference` | UUID/TEXT | Nullable; catálogo de equipos de plataforma pendiente |
| `assigned_principal_reference` | UUID/TEXT | Nullable; catálogo de principales de plataforma pendiente |
| `resolved_code` | TEXT | Nullable; resultado estructurado |
| `public_resolution_summary` | TEXT | Nullable; contenido apto para proyección tenant |
| `version` | BIGINT | NOT NULL, creciente para optimistic concurrency |
| `received_at` | TIMESTAMPTZ | Server-side |
| `triaged_at`, `resolved_at`, `closed_at` | TIMESTAMPTZ | Nullable; coherencia con estados |
| `created_at`, `updated_at` | TIMESTAMPTZ | Server-side |

**Restricciones candidatas:**
- PK `(id)`; UNIQUE `(business_id,id)`; UNIQUE `(business_id,case_sequence)`.
- FK `(business_id,submitted_by_membership_id)` a clave tenant-safe de `business_memberships`.
- FK a sucursal solo si el caso tiene una sucursal real de origen; no inventar `branch_id` para reclamos consolidados.
- No crear FK polimórfica libre para pago/suscripción. Resolver referencias del plano G/H mediante servicio confiable; definir relación tipada cuando se inspeccionen sus PK/UNIQUE reales.
- CHECK de estado y coherencia temporal; transición únicamente por servicio transaccional.
- UNIQUE idempotente por tenant + origen + clave de solicitud, con hash canónico; misma clave/hash devuelve caso existente, hash distinto produce conflicto.
- No borrar físicamente un caso con eventos, mensajes, evidencia o referencias legales.

### 3.2 `saas_support_case_events` — historial append-only

**Ámbito candidato:** H/T. Una fila por recepción, clasificación, asignación, cambio de estado, solicitud/respuesta, resolución, cierre, intento rechazado relevante o corrección.

| Campo candidato | Tipo orientativo | Regla |
|---|---|---|
| `id` | UUID | PK |
| `business_id`, `case_id` | UUID | NOT NULL; FK compuesta al caso |
| `event_sequence` | BIGINT | Secuencia creciente dentro del caso |
| `event_type` | TEXT | Catálogo cerrado/versionado |
| `from_status`, `to_status` | TEXT | Nullable según evento |
| `actor_kind` | TEXT | Tenant user, platform principal, service o integration |
| `actor_membership_id` | UUID | Nullable; actor tenant cuando aplique |
| `actor_reference` | UUID/TEXT | Referencia tipada a principal de plataforma/servicio; diseño bloqueado |
| `reason_code` | TEXT | Catálogo cerrado cuando aplique |
| `reason_summary` | TEXT | Nullable, saneado; no secretos |
| `correlation_id` | UUID | Correlación técnica |
| `causation_event_id` | UUID | Nullable; FK al evento del mismo caso |
| `idempotency_key` | TEXT | Unicidad por caso/emisor/operación |
| `payload_version` | INTEGER | Versión de esquema |
| `metadata` | JSONB | Allowlist minimizada, sin snapshots privados |
| `occurred_at` | TIMESTAMPTZ | Hora server-side; secuencia, no timestamp, ordena |
| `recorded_at` | TIMESTAMPTZ | Hora de persistencia server-side |

**Restricciones candidatas:**
- UNIQUE `(business_id,id)`, UNIQUE `(business_id,case_id,event_sequence)`.
- FK compuesta `(business_id,case_id)` a `saas_support_cases`.
- FK de `causation_event_id` tenant/caso-safe cuando se implemente.
- Actor exactamente uno de los tipos admitidos y validado por FK/relación tipada; no aceptar un `actor_id` polimórfico como única integridad.
- INSERT solo por servicios confiables; UPDATE/DELETE ordinarios denegados. Correcciones mediante evento nuevo.
- Actualización de proyección del caso y append del evento dentro de una única transacción.

### 3.3 `saas_support_messages` — conversación pública e interna

**Ámbito candidato:** H/T. No incrustar cuerpos extensos en el historial de eventos ni en notificaciones.

| Campo candidato | Tipo orientativo | Regla |
|---|---|---|
| `id` | UUID | PK |
| `business_id`, `case_id` | UUID | NOT NULL; FK compuesta |
| `message_sequence` | BIGINT | Orden creciente por caso |
| `visibility` | TEXT | `customer_public` o `platform_internal`; inmutable |
| `author_kind` | TEXT | Tenant user, platform principal o service |
| `author_membership_id` | UUID | Nullable; FK tenant-safe |
| `author_reference` | UUID/TEXT | Nullable; principal plataforma/servicio pendiente |
| `body_text` | TEXT | NOT NULL, límites y saneamiento pendientes |
| `body_hash` | TEXT | Hash canónico para integridad/idempotencia |
| `correction_of_message_id` | UUID | Nullable; misma conversación/caso |
| `idempotency_key` | TEXT | Dedupe por caso/autor/operación |
| `created_at` | TIMESTAMPTZ | Server-side |
| `redacted_at` | TIMESTAMPTZ | Nullable; solo política aprobada, conserva evento de redacción |

**Restricciones candidatas:**
- FK compuesta al caso; UNIQUE por caso/secuencia y por clave idempotente/autor.
- Visibilidad no puede cambiar después de publicar. Correcciones como nuevo mensaje vinculado; no sobrescritura silenciosa.
- API tenant solo proyecta `customer_public`; notas `platform_internal` jamás se exponen por búsqueda, API, exportación o notificación.
- La consulta de mensajes internos exige permiso funcional de plataforma y JIT cuando corresponda.
- La redacción legal/privacidad no debe borrar silenciosamente el hecho histórico; definir tombstone, motivo, retención y acceso de auditoría antes del DDL.

### 3.4 `saas_support_attachments` — metadatos de evidencia

**Ámbito candidato:** H/T. Los bytes residen en storage privado separado; nunca en PostgreSQL ni en el outbox.

| Campo candidato | Tipo orientativo | Regla |
|---|---|---|
| `id` | UUID | PK opaca |
| `business_id`, `case_id` | UUID | NOT NULL; FK compuesta |
| `message_id` | UUID | Nullable; FK compuesta si el adjunto se incorpora a un mensaje |
| `visibility` | TEXT | Pública al comercio o interna; fija al registrar |
| `storage_object_reference` | TEXT | Identificador opaco; sin URL pública |
| `original_filename_safe` | TEXT | Nombre saneado, no ruta |
| `detected_mime_type` | TEXT | Resultado del análisis de contenido |
| `size_bytes` | BIGINT | Límite configurable pendiente |
| `sha256` | TEXT | Integridad del objeto |
| `scan_status` | TEXT | pending, clean, rejected, error |
| `scan_engine_version` | TEXT | Motor/versión |
| `uploaded_by_kind` | TEXT | Actor tipado |
| `uploaded_by_membership_id` | UUID | Nullable, FK tenant-safe |
| `uploaded_by_reference` | UUID/TEXT | Principal plataforma/servicio pendiente |
| `created_at`, `scanned_at` | TIMESTAMPTZ | Server-side |
| `revoked_at` | TIMESTAMPTZ | Nullable; invalida nuevas descargas |

**Restricciones candidatas:**
- FK compuesta al caso y, si aplica, al mensaje del mismo caso/tenant.
- No descargar hasta `scan_status=clean`, autorización actual y URL/operación temporal.
- No almacenar URL firmada ni credencial en la fila, auditoría, notificación o logs.
- Storage privado, cuarentena, antimalware, cifrado, claves, región, retención, legal hold y borrado aún no aprobados: bloquean habilitar adjuntos.
- MIME real y extensión se verifican; rechazar traversal, contenido ejecutable prohibido, discrepancia de MIME, tamaño excesivo y archivos no inspeccionables.
- El acceso y descarga se auditan; revocación/expiración deben invalidar accesos futuros.

## 4. Integridad relacional y límites entre planos

1. `business_id` acompaña todas las FK hijas para impedir cruces tenant. No confiar en FK simple de `case_id` sin tenant.
2. `business_memberships` es la fuente de pertenencia tenant. El permiso se comprueba en API/servicio; la FK no concede autorización.
3. Suscripción y pago pertenecen al plano de control G/H. El caso no puede modificar esos registros. No se aprueba todavía FK física desde caso tenant a entidades financieras: primero inspeccionar claves candidatas, ámbito y RLS de sus tablas.
4. No convertir un identificador opaco, correlación o referencia de proveedor en prueba de propiedad o autorización.
5. No usar `notification_groups` como equipo/cola de soporte ni como principal de plataforma.
6. No reutilizar `security_alert_events` para eventos del caso. `audit_events` registra acciones transversales; `saas_support_case_events` conserva secuencia del dominio. No duplicar un mismo hecho en ambos por defecto: definir taxonomía y correlación.
7. No agregar una outbox propia. El caso y su evento se confirman atómicamente; la notificación se solicita post-commit mediante outbox común solo cuando su existencia, DDL y worker se verifiquen. Hasta entonces no prometer despacho.
8. No crear inbox ni job de soporte sin verificar infraestructura externa/común. Webhooks de proveedor, si se elige ticketing, requieren recepción durable, autenticidad, idempotencia y reconciliación; la solución física sigue pendiente.
9. No conceder al proveedor externo acceso directo a PostgreSQL ni a la autoridad financiera/contractual de NaturalGestion.

## 5. Concurrencia y transacciones

### 5.1 Crear caso

- Derivar tenant, membresía, suscripción y pago desde contexto autenticado.
- Validar permiso exacto y estado de negocio.
- Canonicalizar payload permitido y calcular hash.
- Reclamar clave idempotente.
- Insertar caso, evento inicial y resultado idempotente en una única transacción.
- Insertar intención outbox solo si el mecanismo común está materializado y validado; no realizar I/O externo con transacción abierta.
- Commit. Un timeout posterior se recupera repitiendo la misma clave.

### 5.2 Transición/actualización

- Comando incluye versión esperada, no estado autoritativo.
- Bloquear o hacer compare-and-swap sobre caso; revalidar tenant, permiso, estado, asignación/JIT y guardas.
- Incrementar `version`, asignar secuencia, insertar evento y modificar proyección en una transacción.
- Dos comandos concurrentes con la misma versión: uno confirma; el otro recibe conflicto y debe releer.
- Asignación no cambia estado ni concede acceso. Reasignación debe reevaluar/revocar JIT previo.
- `awaiting_customer` y mensaje público se confirman atómicamente.
- `resolved` exige resultado y respuesta publicable.
- Cierre/reapertura no se implementan hasta aprobar política.

### 5.3 Mensaje y adjunto

- Mensaje y evento de mensaje se confirman juntos si el evento es necesario para la secuencia.
- Reintento con misma clave/hash devuelve el mismo resultado; misma clave/hash distinto es conflicto.
- Adjunto registra metadatos y referencia de objeto en estado pendiente; el escaneo se procesa fuera de transacción.
- El resultado del escaneo es evento auditable y cambio controlado de estado; solo clean puede habilitar lectura.
- Ningún worker mantiene locks de caso durante análisis antimalware o llamadas externas.

## 6. Auditoría y notificaciones compartidas

### Auditoría

Reutilizar `audit_events` para:
- lectura de contenido sensible;
- aprobación/ejecución/revocación JIT;
- exportación y descarga;
- cambios administrativos, asignación, resolución y acceso privilegiado;
- denegaciones relevantes y conflictos de idempotencia.

Mantener eventos de dominio en la entidad de historial. El actor de auditoría debe ser identidad tipada (usuario, membresía o principal de servicio), no un ID polimórfico sin integridad. Los eventos son append-only; no guardar cuerpo completo de mensaje ni binario.

### Notificaciones

Reutilizar `notifications` y `notification_deliveries`, sujetos a cotejo físico. Notificación solo contiene tipo, destinatario autorizado, referencia opaca, versión y texto mínimo publicable. El detalle se recupera mediante consulta autenticada que vuelve a evaluar permiso.

No incluir notas internas, adjuntos, referencias bancarias completas ni decisión de conciliación. Preferencias no conceden permisos y no silencian notificaciones obligatorias aprobadas. Un fallo de entrega no revierte el caso.

No se aprueba una FK opcional desde `notifications` a `saas_support_cases` sin revisar el esquema físico y el diseño de referencias tipadas existente. Evitar una relación polimórfica que pretenda ser integridad.

## 7. RLS, GRANT y proyecciones

No se aprueban todavía predicados SQL. Requisitos para el futuro diseño:

- Roles tenant no reciben SELECT directo de tablas operativas completas.
- Proyección tenant devuelve solo campos del caso propio y mensajes públicos; toda consulta deriva tenant desde sesión autenticada y membresía activa.
- RLS y API verifican tenant, sucursal cuando aplique, alcance y permiso; no basta filtrar por `business_id` si se requiere `self`.
- Personal de plataforma utiliza principales/roles separados, no membresías tenant ficticias.
- JIT controla acceso sensible; la asignación no es grant.
- RLS debe probarse con roles reales NOLOGIN/runtime sin propiedad de tablas ni BYPASSRLS; incluir rutas de lectura, búsqueda, conteos, exportación y adjuntos.
- La GUC personalizada no es credencial contra SQL arbitrario. El cliente no tendrá credenciales PostgreSQL ni endpoint SQL libre; API controla contexto. Si la amenaza incluye runtime comprometido/SQL arbitrario, se requiere frontera de autenticación más fuerte.
- Vistas, funciones SECURITY DEFINER, propietarios, search_path, grants y políticas restrictivas deben auditarse como parte del diseño físico; no asumir que una vista segura por defecto es suficiente.

## 8. Decisiones y bloqueantes antes de DDL

| Bloqueante | Estado | Consecuencia |
|---|---|---|
| Ticketing externo vs módulo propio | Pendiente de definición del usuario/organización | No materializar cuatro tablas por anticipado |
| Permisos tenant de lectura, respuesta, carga/descarga y reapertura | Pendientes | No definir grants ni endpoints tenant |
| Principales, equipos y permisos de plataforma | Pendientes | Actor, asignación, FK y JIT no finalizables |
| Catálogos de categoría, resultado, prioridad y estado terminal | Parcial; workflow base sí documentado | CHECK/catálogos finales pendientes |
| Cierre, reapertura, SLA, horarios y escalamiento | Pendientes | No automatizar transiciones ni jobs |
| Retención, legal hold, privacidad y redacción | Pendientes | No fijar particionado, purga ni borrado |
| Storage, antimalware, cifrado, claves, proveedor y región | Pendientes | Adjuntos deshabilitados |
| DDL real de auditoría/notificaciones | No demostrado | No asumir columnas/FK/índices/claim/RLS |
| Outbox, inbox y motor jobs | No demostrados | Sin promesa de notificación o webhook durable |
| FK físicas a suscripción/pago del plano G/H | No cotejadas para este agregado | Referencias solo server-side hasta revisar claves |
| Contexto tenant/actor confiable frente a SQL arbitrario | Pendiente | RLS productivo no aprobable |
| DDL/migraciones/backend autoritativos | No presentes en árbol inspeccionado | No se puede validar ni ejecutar |

## 9. Secuencia de implementación cuando se autorice

1. Resolver ticketing y elegir autoridad por dato.
2. Aprobar matriz de permisos tenant y catálogo de principales/roles de plataforma.
3. Cerrar equipos/asignación, workflow terminal, SLA/escalamiento y política de evidencia.
4. Verificar físicamente identidad/membresías, `audit_events`, notificaciones, outbox/jobs y tablas del plano de control.
5. Conciliar inventario maestro: confirmar si cuatro entidades candidatas son necesarias o si integración externa reduce el modelo.
6. Diseñar claves PK/UNIQUE/FK tenant-safe, constraints, índices, RLS, GRANT/REVOKE y proyecciones.
7. Preparar migraciones versionadas y harness específico en base descartable.
8. Ejecutar pruebas P0/P1 con principales reales, concurrencia, rollback, idempotencia, no filtración, JIT, adjuntos y recuperación.
9. Revisión de seguridad independiente y aprobación explícita antes del piloto.

## 10. Estado y no-regresión

Este contrato es una propuesta física de trabajo. No agrega entidades al inventario aprobado, no genera DDL, no cambia el catálogo de permisos, no crea endpoints, no modifica RLS, no conecta proveedor externo, no habilita storage ni crea outbox/inbox/jobs. No se ejecutó PostgreSQL. M06 permanece bloqueado.
