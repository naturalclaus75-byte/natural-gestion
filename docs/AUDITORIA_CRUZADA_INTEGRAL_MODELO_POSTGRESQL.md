# Auditoría cruzada integral del modelo PostgreSQL — NaturalGestion

**Fecha de revisión:** 17 de diciembre de 2026.  
**Estado:** auditoría documental ejecutada; hallazgos de coherencia corregidos en los documentos fuente.  
**Dictamen:** modelo documental más consistente, pero **todavía no autorizado para generar DDL definitivo**.  
**Alcance:** revisión cruzada de relevamiento, reglas operativas, arquitectura, modelo de datos, diccionario core, gobierno de identidad, diccionarios comerciales, Club, informes, auditoría/alertas, suscripciones SaaS, matriz maestra, inventario RLS, matriz de permisos y matriz de políticas RLS.

## 1. Resumen ejecutivo

La auditoría identificó y corrigió seis contradicciones o vacíos de modelado que afectaban la interpretación conjunta de los documentos:

1. La facturación SaaS aparecía como información del tenant en versiones antiguas de las matrices, aunque el diccionario nuevo la define como responsabilidad del plano de control de la plataforma.
2. El estado de businesses duplicaba estados contractuales de suscripción.
3. Las alertas admitían destinatarios de tipo grupo sin entidades físicas para definir grupos e integrantes.
4. Los avisos de suscripción podían duplicar el motor genérico de notificaciones y sus estados de entrega.
5. La auditoría común estaba descrita para tenants, pero no reflejaba de manera uniforme los eventos globales/de plataforma.
6. Una regla antigua de cobros decía que los anticipos requerían una política futura, pese a que el apartado posterior ya los había aprobado.

Se sincronizaron los documentos fuente y se verificó la correspondencia entre la matriz maestra y el inventario RLS: **193 entidades físicas** aparecen en ambos, sin entidades faltantes ni filas duplicadas. La propiedad business_settings.functional_currency_code que figura en la sección de moneda de la matriz es una configuración/columna, no una entidad independiente.

Esta verificación es documental. No se ejecutaron consultas contra una base PostgreSQL ni pruebas de RLS/SQL porque todavía no existe una implementación de NaturalGestion.

## 2. Hallazgos corregidos

### C-01 — Propiedad y ámbito de las suscripciones SaaS

**Problema:** coexistían filas antiguas que trataban plans como catálogo y subscriptions, pagos y eventos como tablas tenant-owned, con un diccionario posterior que separaba la facturación de la plataforma.

**Corrección aplicada:**
- subscription_plans formaliza el catálogo global y reemplaza el nombre legado plans; no deben existir dos catálogos equivalentes.
- Suscripciones, períodos, facturas, pagos, aplicaciones, ajustes y eventos se clasifican como G/H del plano de control de plataforma, asociados contractualmente a un comercio.
- Avisos, grants y jobs se clasifican como G/X.
- El tenant consulta una proyección/API filtrada y autorizada; no escribe ni accede directamente a las tablas de control.
- Los pagos SaaS no se mezclan con cajas, fondos, cuentas corrientes ni ledgers comerciales.

**Documentos corregidos:** matriz maestra, inventario físico/RLS, matriz de políticas RLS y diccionario SaaS.

### C-02 — Estado administrativo del comercio frente al estado contractual

**Problema:** businesses.status admitía trial, active, suspended y cancelled, duplicando los estados del ciclo de suscripción y creando dos fuentes de verdad.

**Corrección aplicada:**
- businesses.status queda limitado al ciclo de vida administrativo del registro: active o closed.
- Los estados active, grace_period, suspended_nonpayment, cancel_at_period_end, cancelled_read_only, retention_expired y closed pertenecen al ciclo contractual/retención SaaS según el diccionario de suscripciones.
- Suspender por impago o solicitar cancelación no cambia businesses.status, no revoca membresías por sí mismo y no borra datos.
- closed solo se aplica tras completar el procedimiento de baja definitiva y resolver obligaciones de conservación. La autorización comercial consulta el estado contractual autoritativo en el plano de control.

**Documentos corregidos:** diccionario core de identidad/tenant y modelo de datos inicial.

### C-03 — Destinatarios de alertas de tipo grupo

**Problema:** las asignaciones de escalamiento aceptaban destinos user, role y group, pero no existía un modelo físico de grupos ni de integrantes.

**Corrección aplicada:**
- Se incorporan notification_groups (T) y notification_group_memberships (T/H).
- Ambas entidades son tenant-safe; las membresías de grupo apuntan a membresías del mismo comercio mediante FK compuestas.
- Solo miembros activos y elegibles pueden resolverse como destinatarios.
- Los grupos no son roles, no conceden permisos y no amplían el alcance de sucursales.
- Se incorpora el permiso específico de administrar grupos e integrantes.

**Documentos corregidos:** matriz maestra, inventario RLS, diccionario de auditoría/alertas y matriz de roles/permisos.

**Pendiente técnico:** en el DDL deberán materializarse las referencias tipadas de security_alert_recipient_assignments a usuario, rol o grupo, con constraints/FK que impidan referencias polimórficas inválidas.

### C-04 — Avisos SaaS y motor común de notificaciones

**Problema:** subscription_notices podía almacenar canal, intentos y estado de entrega en paralelo a notifications y notification_deliveries.

**Corrección aplicada:**
- subscription_notices (G/X) registra el evento/intención y la planificación del aviso de plataforma.
- Para cada destinatario autorizado, el servicio materializa una notificación tenant-scoped en notifications.
- notification_deliveries (X/T) conserva los intentos y resultados por canal.
- No se duplica el estado del proveedor ni la entrega en subscription_notices.

**Documentos corregidos:** matriz maestra, inventario RLS y diccionario SaaS.

### C-05 — Auditoría de eventos globales y de tenant

**Problema:** el diccionario de auditoría admitía eventos globales/de plataforma, pero la matriz e inventario describían audit_events solo como H/T.

**Corrección aplicada:**
- audit_events admite H/T para eventos de comercios y G/H para eventos globales/de plataforma.
- Cada ámbito utiliza roles y autorización separados.
- No se crea un tenant ficticio para registrar acciones de plataforma.
- El registro sigue siendo append-only; UPDATE/DELETE ordinarios están prohibidos.

**Documentos corregidos:** matriz maestra, inventario RLS, matriz de políticas RLS y diccionario de auditoría/alertas.

### C-06 — Regla obsoleta de anticipos de clientes

**Problema:** una frase antigua en cobros afirmaba que los anticipos y saldos a favor requerían una política futura, aunque el apartado 6.2 ya había confirmado su uso exclusivo para futuras compras del mismo cliente y comercio.

**Corrección aplicada:** la regla ahora remite al tratamiento confirmado: el excedente solo se acepta si se registra explícitamente como anticipo/crédito; no se absorbe ni se mezcla con el cobro original.

**Documento corregido:** reglas operativas.

### C-07 — Cobertura entre matriz maestra e inventario RLS

**Resultado:** tras separar combos de combo_items y completar los perfiles individuales de las entidades SaaS, la matriz y el inventario contienen 193 entidades cada uno. No se detectan entidades de la matriz sin perfil RLS ni entidades extra en el inventario. La única fila adicional con sintaxis de identificador en la matriz, business_settings.functional_currency_code, es una propiedad de configuración, no una tabla.

## 3. Controles de coherencia verificados

- Catálogo de planes sin duplicación conceptual: subscription_plans reemplaza el nombre legado plans.
- Pagos SaaS separados de pagos a proveedores y cobros de clientes.
- Suscripción por comercio, no por sucursal.
- Estado contractual único y validado server-side; la tolerancia offline de 72 horas no amplía el período contractual.
- Suspensión por impago después de siete días corridos de gracia; lectura/exportación según permisos, sin escrituras comerciales.
- Cancelación al fin del período abonado y retención de 90 días, sujetas a obligaciones legales.
- Avisos SaaS desacoplados de entrega multicanal.
- Auditoría de plataforma separada de auditoría tenant.
- Grupos de destinatarios tenant-safe y sin elevación de permisos.
- Club: ledger de puntos separado del crédito monetario del cliente.
- Informes: report_runs y report_exports comunes, con account_statement_exports como snapshot especializado; no se duplica archivo ni ledger de exportaciones.
- Cajas y fondos: ledgers distintos; un mismo efecto económico no se contabiliza dos veces.
- Compras/recepciones/pagos y ventas/cobros/aplicaciones mantienen hechos separados.
- Operaciones offline pendientes se conservan; no se descartan silenciosamente ni se aceptan por confiar en reloj local.
- Restauración tenant-level no debe alterar otros comercios ni reactivar suscripciones o permisos revocados.

## 4. Pendientes que permanecen abiertos antes del DDL

Estos puntos no son contradicciones nuevas; son cierres técnicos, comerciales o legales que todavía deben resolverse.

### 4.1 Integridad física y relaciones

- Convertir todas las relaciones descriptivas en FK compuestas tenant-safe, incluyendo referencias con dos sucursales (origen/destino).
- Definir PK, UNIQUE, CHECK, índices parciales, exclusión temporal y reglas de no solapamiento por entidad.
- Definir referencias tipadas para asignaciones de destinatarios usuario/rol/grupo.
- Confirmar dependencias y orden de creación/migración de todas las entidades.
- Formalizar restricciones de idempotencia, secuencias y concurrencia para cada operación financiera y de inventario.
- Resolver si las proyecciones de saldos/estados se materializan o se calculan; si se materializan, definir reconstrucción y reconciliación.

### 4.2 Roles y RLS ejecutable

- La matriz de roles define permisos por dominio, pero falta una asignación formal completa de cada permiso a roles plantilla y roles personalizados.
- La matriz RLS aún es conceptual: faltan predicados SQL concretos por tabla y operación SELECT/INSERT/UPDATE/DELETE.
- Deben definirse roles PostgreSQL reales, privilegios, procedimientos confiables, contexto transaccional de tenant y tratamiento de workers.
- Faltan pruebas con credenciales/roles de runtime reales, incluidas consultas directas, IDs manipulados y acceso entre sucursales/tenants.

### 4.3 Finanzas, costos y conciliación

- Formalizar ecuaciones de promedio ponderado móvil, capas de costo provisional y regularización de stock negativo.
- Cerrar el tratamiento de gastos imputables, fletes, devoluciones, notas de crédito, liquidaciones, comisiones, retenciones y diferencias de conciliación.
- Verificar que cada pago/cobro tenga un único efecto por caja/fondo y que sus aplicaciones no dupliquen saldos.
- Preparar pruebas concurrentes de sobreaplicación de pagos, créditos y puntos.

### 4.4 Sincronización offline

- Definir contrato técnico completo de sync_operations: secuencia, versión de payload, respuesta almacenada, reintentos, estados terminales, conflicto y resolución.
- Definir el algoritmo común servidor/Android para evaluar fecha de origen, grant firmado, suspensión efectiva y operaciones recibidas tarde.
- Definir versionado de catálogos/precios y política de datos obsoletos por dominio.
- Probar concurrencia de ventas offline, caja cerrada desde otro dispositivo y permisos revocados durante desconexión.

### 4.5 SaaS, pagos y fiscalidad

- Definir catálogo, precios, límites, descuentos, pruebas gratuitas si se ofrecen y prorrateos.
- Seleccionar proveedor de pagos, medios aceptados, moneda, comisiones, reembolsos, contracargos y conciliación.
- Definir calendario mensual para altas en días 29–31 y zona horaria contractual.
- Resolver facturación fiscal de la plataforma, jurisdicción, entidad emisora, impuestos y documentos correctivos con asesoramiento legal/contable.
- Determinar política de créditos/ajustes SaaS y pagos parciales.

### 4.6 Continuidad y obligaciones de conservación

- Definir proveedor, región, cifrado, gestión/rotación de claves, consistencia entre base y objetos, y pruebas de restauración.
- Fijar RPO/RTO cuantitativos.
- Completar la política legal de conservación/anonimización/eliminación tras 90 días y su interacción con auditoría indefinida y backups.
- Definir el proceso de restauración tenant-level y reconciliación del plano de control contractual.

### 4.7 Documentación y pruebas

- Completar casos de aceptación de cada diccionario con pruebas positivas, negativas, concurrencia, aislamiento e idempotencia.
- Cerrar el catálogo de permisos atómicos y la matriz de asignación a roles.
- Revisar todos los campos/tipos SQL definitivos y normalizar nombres y convenciones antes de migraciones.
- Mantener sincronizados README, roadmap, modelo, matrices e índices de diccionarios.

## 5. Dictamen

La auditoría corrigió inconsistencias documentales relevantes y mejoró la correspondencia entre entidades, perfiles de acceso y reglas de negocio. Sin embargo, el proyecto sigue en etapa de definición funcional/diseño SaaS.

**No se autoriza todavía el DDL definitivo.** Antes se debe cerrar la integridad referencial, el mapeo de permisos, las políticas RLS ejecutables, los contratos de sincronización y las pruebas de concurrencia/aislamiento. Los pendientes comerciales, fiscales y de infraestructura deben resolverse antes de producción, aunque algunos puedan parametrizarse para la primera migración.

No se creó código de aplicación, backend, DDL, migraciones ni base de datos. No se modificó Natural Claus.

## 6. Documentos auditados y relacionados

- MODELO_DE_DATOS.md
- MATRIZ_ENTIDADES_POSTGRESQL.md
- INVENTARIO_FISICO_Y_PERFILES_RLS.md
- MATRIZ_ROLES_PERMISOS.md
- MATRIZ_POLITICAS_RLS.md
- DICCIONARIO_FISICO_CORE_IDENTIDAD_TENANCY.md
- DICCIONARIO_FISICO_GOBIERNO_IDENTIDAD_SESIONES.md
- DICCIONARIO_FISICO_CATALOGO_PRECIOS_COSTOS.md
- DICCIONARIO_FISICO_INVENTARIO_MOVIMIENTOS.md
- DICCIONARIO_FISICO_COMPRAS_PROVEEDORES_RECEPCIONES.md
- DICCIONARIO_FISICO_VENTAS_CLIENTES_COBROS.md
- DICCIONARIO_FISICO_CAJAS_FONDOS_ARQUEOS.md
- DICCIONARIO_FISICO_CLUB_BENEFICIOS.md
- DICCIONARIO_FISICO_INFORMES_CONSULTAS_EXPORTACIONES.md
- DICCIONARIO_FISICO_AUDITORIA_ALERTAS_SEGURIDAD.md
- DICCIONARIO_FISICO_SUSCRIPCIONES_FACTURACION_SAAS_CONTINUIDAD.md
- REGLAS_OPERATIVAS.md
- ARQUITECTURA.md
- SEGURIDAD_AUTENTICACION_SESIONES_RLS.md
- ROADMAP.md

**Esta auditoría es documental.** La validación ejecutable deberá realizarse contra el DDL y una base de pruebas cuando se llegue a esa etapa.
