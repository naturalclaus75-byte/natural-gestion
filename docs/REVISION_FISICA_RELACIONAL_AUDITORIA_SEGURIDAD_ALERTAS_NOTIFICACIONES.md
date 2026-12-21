# Revisión física relacional — auditoría, seguridad, alertas y notificaciones

**Estado:** revisión documental; no es DDL ni implementación.  
**Base:** documentación vigente de main, matriz maestra de 193 entidades, inventario RLS, matriz relacional, diccionarios físicos y reglas/arquitectura.  
**Alcance:** auditoría, accesos sensibles, alertas, políticas/versiones, escalamiento, destinatarios, grupos, notificaciones, entregas, permisos, RLS y workers.

## 1. Dictamen ejecutivo

El diseño funcional es coherente: auditoría append-only; alertas derivadas; atención explícita; escalamiento separado de entrega; grupos sin facultades de autorización; resolución de destinatarios en servidor; notificaciones multicanal idempotentes. Puede conservarse sin agregar entidades.

No está cerrado para DDL: faltan contratos uniformes de claves candidatas, FK compuestas, unicidad por episodio/entrega, referencias tipadas de actor y destino, y separación física de ámbitos globales y tenant. La revisión mantiene las **193 entidades** y no crea tablas nuevas.

## 2. Contrato de audit_events

### 2.1 Ámbitos y claves
Se mantienen dos ámbitos excluyentes:
- Comercio: H/T, `business_id` obligatorio y `branch_id` nullable para eventos consolidados/no asignados a sucursal.
- Plataforma/global: G/H, sin tenant ficticio y con servicios/roles segregados.

El DDL debe impedir filas ambiguas mediante CHECK o estructura equivalente. Claves candidatas:
- PK `(id)`.
- UNIQUE `(business_id,id)` para referencias tenant-safe.
- UNIQUE `(business_id,event_sequence)` para secuencia tenant; secuencia independiente para plataforma.
- Idempotencia por ámbito + principal/emisor + clave de solicitud/operación. Misma clave con payload/hash distinto produce conflicto.

No usar timestamps como orden total de eventos concurrentes.

### 2.2 Actores
El actor debe ser único y verificable: usuario global, membresía tenant o principal de servicio/plataforma. Para actor humano, FK compuesta que demuestre correspondencia usuario-membresía-comercio. Para workers, identidad de servicio registrada y acotada por propósito/ámbito. No aceptar combinaciones contradictorias ni un `actor_id` polimórfico como única integridad.

El catálogo/principales de servicio y su FK exacta son decisión bloqueante si no existe ya una entidad global compatible. No agregar entidad sin revisar el modelo completo.

### 2.3 Recurso y correlación
Una referencia polimórfica a recurso puede ser metadato descriptivo, nunca la única integridad ni una autorización. Si se requiere integridad/navegación, usar FK concreta. Separar `event_id`, `correlation_id`, `idempotency_key` y `causation_id`; no son intercambiables.

### 2.4 Inmutabilidad y privacidad
INSERT solo por servicio confiable; UPDATE/DELETE denegados a runtime y usuarios comerciales. Correcciones mediante nuevo evento vinculado al original. Registrar identificadores, filtros y metadatos minimizados; nunca contraseñas, tokens, secretos, URL firmadas, tarjetas completas ni snapshots innecesarios.

La conservación indefinida acordada requiere revisión legal de minimización y privacidad. No habilitar purga automática incompatible con la decisión vigente.

## 3. Alertas e historial

### 3.1 security_alerts
- PK `(id)`; UNIQUE `(business_id,id)`.
- FK tenant-safe a regla/política/versiones y sucursal cuando aplique.
- Severidad inicial inmutable; reclasificaciones anexadas a `security_alert_events`.
- Origen único o conjunto de eventos con vínculos trazables; no depender de referencia polimórfica sin integridad.
- Deduplicación por regla/versión, tenant, alcance, tipo y ventana/episodio. No imponer unicidad permanente que impida un nuevo episodio tras resolución.
- La alerta crítica no se cierra por notificación, lectura, plazo, falta de destinatarios ni resolución de incidencia.

### 3.2 security_alert_events
Historial append-only con FK compuesta a alerta/tenant, secuencia por alerta, idempotencia por transición y actor tipado. Proyección actual e historial se actualizan en una misma transacción; incluir reconciliación para detectar divergencias. UPDATE/DELETE ordinarios prohibidos.

### 3.3 Políticas y versiones
`security_alert_policies` es raíz lógica tenant-scoped; `security_alert_policy_versions` contiene versiones inmutables. UNIQUE por política/número de versión; etapas y asignaciones FK a una versión concreta. Publicar versión y su conjunto de etapas/asignaciones atómicamente. Alertas/ejecuciones conservan versión aplicada. Migrar alertas abiertas requiere operación explícita, autorizada y auditada.

## 4. Asignaciones y grupos

### 4.1 Destinos tipados
`security_alert_recipient_assignments` referencia etapa y versión de la misma combinación tenant. El destino debe ser exactamente uno: usuario/membresía, rol tenant o grupo tenant. No usar `target_id` polimórfico como única integridad. Preferir referencias tipadas con CHECK de exactamente una no nula, o tablas puente tipadas ya contempladas; evitar entidades nuevas innecesarias.

Cada asignación registra principal/respaldo, prioridad, vigencia y alcance. En cada ejecución se revalidan membresía activa, permiso requerido, canal y sucursal.

### 4.2 notification_groups y memberships
`notification_groups`: PK id, UNIQUE `(business_id,id)`, UNIQUE `(business_id,code)`. `notification_group_memberships`: FK compuestas al grupo y a membresía del mismo tenant; unicidad parcial de asignación vigente; revocaciones conservan historia.

Los grupos son listas de distribución, no roles. No conceden permisos, sucursales ni acceso a datos. Se vuelve a evaluar cada integrante al resolver destinatarios. Grupos inactivos no resuelven nuevas entregas; baja lógica no elimina historial ni snapshots.

## 5. Escalamiento y destinatarios efectivos

`security_alert_escalation_runs` referencia alerta, política/version y etapa de igual tenant. UNIQUE por alerta + versión + etapa + ordinal/clave idempotente; claim/lease para workers concurrentes o recuperados.

`security_alert_escalation_recipients` conserva snapshot y procedencia. UNIQUE por tenant + ejecución + usuario/membresía + canal. Coincidencias por usuario individual, rol y grupos producen una entrega por canal, preservando todas las procedencias.

Invariantes:
1. Mantener principales elegibles; respaldos cubren solo ausencias/no elegibilidad.
2. Fallo del proveedor no activa suplencia.
3. Etapa sin destinatarios: registrar y avanzar inmediatamente.
4. Última etapa vacía: abrir incidencia crítica de configuración, mantener alerta original abierta y reiterar máximo nivel sin destinatarios ficticios.
5. Restablecer destinatarios cierra solo la incidencia, no la alerta original.
6. Atención explícita autorizada detiene futuros escalonamientos y despachos aún no iniciados.
7. Tiempo de servidor, transacciones, locks/claim e idempotencia en cada transición.

## 6. Reutilización del motor de notificaciones

Se reutilizan `notifications`, `notification_deliveries`, `notification_preferences`, `notification_groups` y `notification_group_memberships`. No crear cola ni tablas paralelas para alertas o suscripciones.

### 6.1 Notificaciones
Una notificación es intención lógica tenant-scoped, con destinatario inequívoco y vínculo opcional a alerta/ejecución. No equivale a entrega ni atención. PK id, UNIQUE `(business_id,id)`, FK tenant-safe y UNIQUE idempotente por origen lógico + destinatario + tipo/versión. Debe permitir episodios y etapas legítimamente distintos. Plataforma/global conserva su ámbito propio.

### 6.2 Entregas
`notification_deliveries` representa estado/intentona por canal. Requiere unicidad por notificación + canal + destinatario efectivo + clave lógica; reintentos identificables sin crear otra notificación. Claim/lease evita despachos simultáneos. Estados diferenciados: pendiente, en proceso, enviado/aceptado, entregado solo si proveedor confirma, fallido, reintento programado y cancelado antes de despacho.

Referencias externas saneadas; nunca secretos. Webhooks verificados e idempotentes; uno tardío no revierte estado terminal ni atiende alerta. Fallos de un canal no alteran otros canales. Preferencias solo visibles/modificables por su titular salvo permiso administrativo.

### 6.3 Plantillas y canales
Canales internos, correo y WhatsApp siguen siendo seleccionables, sujetos a configuración/verificación. Plantillas versionadas, localizables y de contenido mínimo. Mensajes externos no incluyen detalle sensible; el usuario autenticado consulta el panel con permisos vigentes. “Inmediato” significa iniciar despacho prioritario, no garantizar recepción instantánea.

## 7. Seguridad, permisos y RLS

Permisos atómicos separados: consultar auditoría; consultar accesos sensibles; exportar; consultar alertas; revisar; atender críticas; administrar políticas/versiones/etapas; administrar destinatarios/grupos; consultar/resolver incidencias; gestionar alertas preventivas.

Consultar auditoría no abre el dato subyacente. Consultar alerta no permite atender. Atender no permite administrar reglas. Administrar grupos no concede permisos.

Perfiles:
- `audit_events` tenant: SELECT con permiso/alcance, INSERT por servicio, UPDATE/DELETE prohibidos.
- `audit_events` plataforma: servicios y roles internos específicos; sin RLS tenant genérica.
- Alertas, políticas, asignaciones, grupos, historiales, ejecuciones e incidencias: tenant exacto y FK compuestas; API valida alcance de sucursal.
- Preferencias: propias, salvo administración explícita.
- Entregas: consulta por destinatario/relación autorizada; no revelar otros receptores.
- Workers: tenant, actor, política y destinatarios recuperados desde registros confiables, nunca payload arbitrario.
- Proveedores: sin acceso directo a tablas.

RLS debe definir SELECT/INSERT/UPDATE/DELETE y probarse con rol runtime real sin BYPASSRLS ni propiedad de tablas. RLS no sustituye autorización ni invariantes transaccionales.

## 8. Hallazgos priorizados

| ID | Hallazgo | Riesgo | Acción de cierre |
|---|---|---|---|
| AUD-01 | Ámbito tenant/global no tiene exclusión física completa | Crítico | CHECK/estructura excluyente y secuencias separadas |
| AUD-02 | Actor puede quedar polimórfico o contradictorio | Crítico | FK tipadas y correspondencia usuario-membresía-servicio |
| AUD-03 | Recurso polimórfico no garantiza integridad | Alto | Metadato descriptivo; FK concreta donde sea necesaria |
| AUD-04 | Secuencia e idempotencia no cerradas columna a columna | Alto | UNIQUE por ámbito/principal/clave y secuencia monotónica |
| AUD-05 | Deduplicación puede impedir nuevos episodios | Alto | Unicidad limitada a episodio/ventana/estado abierto |
| AUD-06 | Proyección e historial pueden divergir | Crítico | Transacción atómica y reconciliación |
| AUD-07 | FK política/versión/etapa incompletas | Alto | Claves candidatas y FK tenant-safe a versión concreta |
| AUD-08 | Destino user/role/group puede ser polimórfico | Crítico | Referencias tipadas y CHECK exactamente uno |
| AUD-09 | Snapshot de destinatarios sin unicidad completa | Alto | UNIQUE ejecución/usuario/canal y procedencias |
| AUD-10 | Grupos confundibles con roles/permisos | Crítico | Listas de distribución sin efecto de autorización |
| AUD-11 | Notificación y entrega pueden duplicarse | Alto | Idempotencia por origen/destinatario/versión y canal |
| AUD-12 | Workers/reintentos pueden despachar doble | Alto | Claim/lease en `notification_deliveries`, claves únicas e idempotencia; no requiere outbox genérica en v1 |
| AUD-13 | Webhooks tardíos pueden alterar estados | Alto | Firma, unicidad externa y transiciones monotónicas |
| AUD-14 | Consulta, atención y administración pueden mezclarse | Crítico | Permisos atómicos y pruebas negativas |
| AUD-15 | RLS tenant no basta para sucursal/destinatario | Crítico | RLS + autorización API + tests |
| AUD-16 | Consulta de auditoría puede recursar | Alto | Ruta de primer nivel sin autoauditar su inserción |
| AUD-17 | Retención indefinida y privacidad no conciliadas | Alto | Revisión legal/minimización; no purga automática |
| AUD-18 | Exclusiones de alertas pueden ocultar hechos | Alto | Excluir solo telemetría técnica acotada, versionada y auditada |

## 9. Casos de aceptación

1. Rechazar evento tenant sin business_id y evento global con tenant ficticio.
2. Rechazar actor cuya membresía no corresponda a usuario/comercio.
3. Rechazar principal de servicio no registrado o fuera de propósito/ámbito.
4. Rechazar FK a sucursal, política, alerta, grupo o destinatario de otro tenant.
5. Rechazar UPDATE/DELETE de auditoría e historiales append-only con runtime.
6. Reintentar evento idempotente sin duplicar; clave igual y contenido distinto produce conflicto.
7. Eventos concurrentes mantienen secuencia autoritativa.
8. Consultar auditoría registra evento de primer nivel sin recursión.
9. Lecturas sensibles permitidas/denegadas generan auditoría minimizada.
10. Permiso de auditoría no habilita el documento subyacente.
11. Un episodio genera una alerta; nuevo episodio posterior genera otra.
12. Reclasificación añade historial sin alterar evento origen.
13. Proyección e historial se confirman o revierten juntos.
14. Versión publicada y etapas inmutables.
15. Asignación con cero o dos tipos de destino es rechazada.
16. Grupo ajeno, rol inactivo o membresía revocada no resuelven destinatarios.
17. Grupo nunca concede permisos ni sucursales.
18. Coincidencias por usuario generan una entrega por canal/ejecución.
19. Principal elegible se conserva; respaldo cubre solo ausencia/no elegibilidad.
20. Fallo de transporte no activa suplencia ni cambia atención.
21. Etapa vacía salta; última etapa vacía crea incidencia y mantiene alerta abierta.
22. Restablecer destinatarios cierra solo incidencia.
23. Atención previa al despacho cancela envíos futuros no iniciados.
24. Dos workers no reclaman ni envían el mismo intento.
25. Reintento no crea nueva notificación lógica.
26. Webhook duplicado/tardío no duplica ni revierte estado.
27. Fallo de canal no bloquea los demás.
28. Preferencias no revelan canales/direcciones de terceros.
29. Mensajes externos no contienen datos sensibles ni secretos.
30. Sin permiso no se puede consultar, revisar, atender, exportar ni administrar.
31. Alcance limitado no consulta otras sucursales.
32. Payload manipulado no cambia tenant, actor, destinatario ni política.
33. Replay/restauración no duplica eventos, alertas, notificaciones o entregas.
34. Reconciliación detecta divergencia sin sobrescribir historia.

## 10. Pendientes bloqueantes antes del DDL

- Catálogo de principales de servicio/plataforma y FK.
- Columnas exactas, PK/UNIQUE/FK compuestas de cada entidad.
- Representación física de destinos tipados.
- Algoritmo de secuencia/hash/verificación de auditoría y restauración.
- Reglas de deduplicación, ventanas y límites de volumen.
- Semántica exacta de estados/ordinales de entrega y webhooks.
- Plazos, etapas máximas, reintentos y límites por severidad.
- Proveedores, verificación/consentimiento, custodia de credenciales.
- Retención técnica y política legal de auditoría.
- Predicados RLS y pruebas con roles reales.
- Claim/lease, idempotencia y reconciliación de workers sobre `notification_deliveries`; la outbox genérica queda descartada para v1 conforme al contrato global.
- Pruebas de carga, concurrencia, recuperación y privacidad.

## 11. Impacto y conclusión

- Entidades existentes: **193; sin cambios**.
- Entidades nuevas: **ninguna**.
- Se reutilizan las estructuras actuales de auditoría, alertas, notificaciones, entregas, preferencias y grupos.
- Exportación de auditoría reutiliza `report_runs`/`report_exports`; no se duplica.
- No se crea una cola paralela ni se modifica el plano de control SaaS.

La revisión queda completada documentalmente, con hallazgos bloqueantes previos al DDL. No se creó SQL ejecutable, migración, backend, API, worker, integración de correo/WhatsApp ni funcionalidad web/Android. No se ejecutaron pruebas PostgreSQL. No se modificó Natural Claus.


## 9. Aprobación de accesos sensibles, exportaciones y mensajes

Los disparadores de acceso sensible, exportación, impresión, descarga, cambios de seguridad y notificaciones se rigen por [MATRIZ_DISPARADORES_APROBACIONES_POR_OPERACION.md](MATRIZ_DISPARADORES_APROBACIONES_POR_OPERACION.md). La lectura rutinaria autorizada requiere evento de acceso, no doble aprobación indiscriminada; el segundo actor se activa solo por el disparador de riesgo/volumen definido. El permiso de auditoría nunca concede acceso al recurso subyacente.

Todo aviso o mensaje por WhatsApp requiere aprobación individual previa sobre el contenido y destinatario exactos, con vista previa/hash, autorizador, fecha, resultado e idempotencia; no hay envíos automáticos aunque el canal esté activado. Cambiar texto o destinatario invalida la aprobación. Activar un canal, plantilla o grupo no autoriza envíos futuros. Los reintentos del mismo mensaje aprobado conservan la misma clave y contenido.


## 12. Reutilización acotada para casos comerciales SaaS — 20/12/2026

El subsistema `security_alerts` / `security_alert_configuration_incidents` permanece exclusivo de seguridad y configuración crítica; no representa casos de soporte ni reclamos de pagos. Se reutilizan solo componentes transversales: `audit_events`, `notifications` y `notification_deliveries`, sin duplicar notificaciones/entregas. Los casos comerciales requieren agregado, historial y confidencialidad separados; no se agregan entidades al modelo de seguridad. Véase `DECISION_REUTILIZACION_INCIDENCIAS_CASOS_COMERCIALES_SAAS_2026-12-20.md`.


## 13. Alineación con el contrato global de publicación recuperable — 21/12/2026

Esta sección actualiza las expresiones históricas de AUD-12 y de §10 que mencionaban una outbox como parte del cierre. Prevalece el [CONTRATO_GLOBAL_ORDEN_LOCKS_PUBLICACION_EVENTOS_2026-12-21.md](CONTRATO_GLOBAL_ORDEN_LOCKS_PUBLICACION_EVENTOS_2026-12-21.md):

- **No se incorpora outbox genérica en v1.** Tampoco se crea cola paralela para alertas, notificaciones o avisos SaaS.
- La fila `notifications` se inserta en la transacción de dominio que genera la intención de notificar, con idempotencia por origen lógico, destinatario y tipo/versión/episodio.
- `notification_deliveries` administra por separado cada canal, con unicidad lógica, claim/lease, reintentos y resultado monotónico. La llamada al proveedor ocurre fuera de la transacción de dominio.
- `audit_events` no es cola; `sync_operations` es ingreso de comandos; `subscription_notices` planifica avisos de plataforma y se materializa por servicio confiable en el tenant.
- Si un proveedor no admite clave idempotente, el límite de entrega exactamente-una-vez debe declararse y cubrirse con reconciliación; no se promete una garantía que el proveedor no ofrece.
- Los pendientes de columnas/FK/índices/RLS/lease/backoff/retención y pruebas continúan abiertos en M06-B27.

Esta precisión no cambia el inventario de entidades ni cierra AUD-11/AUD-12: exige su implementación y pruebas sobre las entidades existentes. No se creó DDL ni se ejecutó PostgreSQL.
