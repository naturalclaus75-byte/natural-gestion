# Matriz consolidada de bloqueantes físicos y decisiones SaaS — pre-DDL

**Fecha:** 20/12/2026  
**Estado:** auditoría documental consolidada. No es DDL, migración, implementación, certificación de seguridad ni aprobación de M06.  
**Alcance:** plano comercial y de control SaaS, identidad, tenancy, autorización, integridad transaccional, pagos, notificaciones, sincronización offline, archivos, backups, observabilidad y despliegue.

## 1. Dictamen ejecutivo

La documentación funcional y relacional es extensa y contiene reglas, claves candidatas, perfiles RLS, contratos transaccionales y pruebas propuestas. Sin embargo, la evidencia del repositorio inspeccionado no acredita un backend productivo, migraciones PostgreSQL ejecutables, tablas desplegadas, políticas RLS activas, workers, webhooks ni un entorno PostgreSQL conectado para validar el modelo.

El modelo está en **preparación documental**, no en fase de construcción física aprobada. La matriz distingue:

- **VERIFICADO:** evidencia concreta inspeccionada dentro del alcance indicado; no implica despliegue productivo.
- **DOCUMENTADO_NO_MATERIALIZADO:** contrato o regla definidos, sin artefacto ejecutable demostrado.
- **PARCIAL:** existe parte de la especificación o evidencia, pero faltan elementos indispensables.
- **NO_VERIFICADO:** no hay evidencia suficiente en el repositorio inspeccionado.
- **DECISION_PENDIENTE:** falta una decisión de negocio, legal, proveedor u operación.
- **BLOQUEANTE:** condición que impide cerrar el diseño físico o avanzar de fase.

La presencia de un nombre en la matriz maestra no prueba que exista una tabla SQL.

## 2. Priorización

- **P0 — Seguridad, autoridad e integridad crítica:** no iniciar DDL de producción ni habilitar acceso multiempresa hasta cerrar y demostrar estos controles.
- **P1 — Integridad operativa y continuidad:** no habilitar operaciones comerciales, sincronización ni automatizaciones dependientes hasta demostrar atomicidad, idempotencia, recuperación y conciliación.
- **P2 — Operación, experiencia y elección de proveedores:** pueden avanzar como diseño, pero deben cerrarse antes de habilitar la capacidad afectada o declarar la plataforma lista para producción.

## 3. Matriz consolidada

| ID | Prioridad / dominio | Dependencia o decisión | Evidencia actual | Estado | Impacto / riesgo | Evidencia requerida para cierre | Dependencia previa / autoridad |
|---|---|---|---|---|---|---|---|
| P0-01 | Identidad global | Proveedor de autenticación y vínculo issuer + subject | Diccionarios especifican usuarios, sesiones y vinculación externa; proveedor y flujo de múltiples proveedores no elegidos | DECISION_PENDIENTE / BLOQUEANTE | Colisión o apropiación de identidad si se usa email como prueba | Proveedor/issuer definido; vínculo único; alta, vinculación, desvinculación, recuperación y revocación probados | Autoridad de plataforma; no asumir proveedor |
| P0-02 | Tenancy | Contexto tenant derivado de identidad y membresía vigente | Contratos documentan tenant por transacción, membresía activa y FK tenant-safe | DOCUMENTADO_NO_MATERIALIZADO / BLOQUEANTE | Acceso cruzado entre comercios | API y contexto transaccional; pruebas negativas entre tenants; FKs compuestas; limpieza de pool | P0-01 y modelo físico aprobado |
| P0-03 | Roles DB | Principals separados para migración, runtime, workers y administración | Inventario RLS define runtime sin SUPERUSER/BYPASSRLS ni propiedad de tablas; no hay roles SQL ejecutables inspeccionados | DOCUMENTADO_NO_MATERIALIZADO / BLOQUEANTE | Bypass de RLS o privilegios excesivos | DDL de roles/grants; matriz efectiva; pruebas por principal; runtime no puede elevarse | Arquitectura de despliegue y DB |
| P0-04 | RLS | Políticas habilitadas y forzadas, con predicados tenant-safe | Perfiles por entidad documentados; no hay migraciones ni RLS real demostrado | DOCUMENTADO_NO_MATERIALIZADO / BLOQUEANTE | Fuga o modificación de datos de otro tenant | Migraciones, policies, FORCE ROW LEVEL SECURITY, pruebas con rol runtime real, tenant válido/ausente/ajeno | P0-02, P0-03 y claves físicas |
| P0-05 | Contexto de seguridad | GUC/contexto tenant no puede tratarse como credencial | Harness sintético incluye prueba de spoofing; documentación reconoce que GUC configurable no resiste SQL arbitrario con credenciales runtime | PARCIAL / BLOQUEANTE | Suplantación de tenant si el cliente ejecuta SQL arbitrario | API exclusiva sin credenciales DB en clientes; consultas parametrizadas; contexto server-side transaccional; pruebas adversariales | P0-02 y P0-03 |
| P0-06 | Autoridad de plataforma | Separación entre roles comerciales y principals platform/security | Matrices separan titularidad, roles comerciales y autoridad de plataforma; catálogo de principals/grants no materializado | PARCIAL / BLOQUEANTE | Elevación de privilegios o soporte con acceso permanente | Principals separados, JIT con motivo/alcance/vencimiento, auditoría de lectura/acción, pruebas de no autoelevación | P0-03 y P0-04 |
| P0-07 | Titularidad y recuperación | Gobierno de propietario, transferencias y recuperación excepcional | Diccionario complementario y revisión relacional describen períodos, transferencias y recuperación | DOCUMENTADO_NO_MATERIALIZADO / BLOQUEANTE | Pérdida de control del comercio o recuperación fraudulenta | Constraints/FK compuestas, doble control cuando corresponda, estados serializados, evidencia y concurrencia | P0-01 a P0-04 |
| P0-08 | Integridad financiera SaaS | Estado contractual autoritativo independiente de pagos/notificaciones | Contratos definen saldo exigible conciliado y prohíben reactivación por webhook aislado; no hay servicios ejecutables | DOCUMENTADO_NO_MATERIALIZADO / BLOQUEANTE | Reactivación o suspensión incorrecta | Servicio contractual; ledger/aplicaciones; conciliación; transiciones autorizadas; pruebas de pago tardío, duplicado y reverso | Modelo monetario y P1-07 |
| P0-09 | Integridad relacional | Inventario total, claves compuestas, FK, UNIQUE, CHECK y triggers | Matrices relacional/maestra extensas; conteos históricos varían por corte; no hay DDL final | PARCIAL / BLOQUEANTE | Referencias cruzadas, duplicados, huérfanos y estados imposibles | Inventario canónico versionado; cotejo entidad/columna; claves aprobadas; catálogo de constraints; migraciones revisadas | Cierre de diccionarios y conciliación |
| P1-01 | Transacciones comerciales | Atomicidad entre venta, inventario, caja, cobros, Club y ledgers | Contratos y revisiones describen invariantes y órdenes candidatos; no hay procedimientos ejecutables | DOCUMENTADO_NO_MATERIALIZADO / BLOQUEANTE | Operaciones parcialmente confirmadas | Servicios SQL/API transaccionales; rollback integral; invariantes agregadas; pruebas concurrentes y de fallos | P0-09 e interfaces entre dominios |
| P1-02 | Locks y concurrencia | Orden real de locks, FKs, triggers y reentrada | Preflight confirma ausencia de fuentes SQL ejecutables; no se puede demostrar ni descartar deadlocks reales | NO_VERIFICADO / BLOQUEANTE | Deadlocks, carreras, doble consumo o saldos inconsistentes | Procedimientos implementados; grafo real de locks; pruebas concurrentes repetibles y análisis PostgreSQL | P1-01; no inventar orden total |
| P1-03 | Idempotencia | Claves deterministas y respuestas persistidas para operaciones online/offline | Contratos de sync, pagos y dominio especifican deduplicación; no se verifican índices ni endpoints | DOCUMENTADO_NO_MATERIALIZADO / BLOQUEANTE | Duplicación de ventas, cobros, pagos, webhooks o movimientos | UNIQUE/constraints, resultados durables, reintentos y timeout post-commit probados | P0-09 y P1-01 |
| P1-04 | Outbox | Outbox común insertada en la transacción productora | Contrato lógico outbox; auditoría confirma que tabla y migración no están demostradas | DOCUMENTADO_NO_MATERIALIZADO / BLOQUEANTE para efectos externos | Eventos perdidos o publicación prematura/duplicada | DDL común, transacción atómica, claim/lease, token de propiedad, retry/dead-letter y consumidor idempotente | P1-01 y workers |
| P1-05 | Jobs/workers | Motor general con claim atómico, lease recuperable, reintentos | Reutilización recomendada, pero no hay motor común probado | NO_VERIFICADO / BLOQUEANTE para automatizaciones | Trabajos abandonados o doble ejecución | Inventario runtime; motor único o decisión de implementarlo; pruebas de caída, lease y recuperación | P1-04; evitar motores por módulo |
| P1-06 | Inbox/webhooks | Recepción durable y deduplicación antes de responder al proveedor | Auditoría no encuentra entidad genérica ni contrato físico confirmado | NO_VERIFICADO / BLOQUEANTE para pagos automatizados | Pérdida, replay o falsificación de eventos | Adaptador; firma y cuenta/ambiente; persistencia durable del ID externo; deduplicación y conciliación independiente | Proveedor de pagos/integración pendiente |
| P1-07 | Conciliación de pagos | Separar evento externo, pago recibido, aplicación y estado contractual | Contratos monetarios y SaaS describen entidades y reglas; proveedor, moneda y procedimientos no cerrados | PARCIAL / BLOQUEANTE para cobro automatizado | Doble imputación, moneda cruzada o activación por importe no aplicado | Política de moneda/cambio/comisiones; contingencia manual; reversos; aplicación idempotente; pruebas | Decisiones monetarias y P1-06 |
| P1-08 | Sincronización offline | Grants, dispositivos, secuencias, cursores, ACK, conflictos y revocación | Diccionario y revisión documentan protocolo; faltan DDL, backend, SQLite/cifrado y workers | DOCUMENTADO_NO_MATERIALIZADO / BLOQUEANTE | Pérdida/replay de comandos o aceptación posterior a suspensión | DDL, servicio sync, persistencia local cifrada, pruebas de replay, orden, revocación y cola preservada | P0-02, P0-04, P1-03 |
| P1-09 | Evidencia temporal offline | Acreditar anterioridad de operaciones respecto de suspensión/grant | Firma de grant da integridad/origen, no instante absoluto; no existe fuente temporal atestada definida | DECISION_PENDIENTE / BLOQUEANTE para aceptación automática dudosa | Reloj local manipulado; aceptación indebida | Decidir evidencia temporal confiable o mantener revisión individual cuando la anterioridad sea dudosa | Decisión de seguridad/plataforma |
| P1-10 | Backups y restauración | Backup diario, PITR 7 días, retención 30 días y restore tenant-level | Política funcional confirmada; implementación y pruebas no demostradas | DOCUMENTADO_NO_MATERIALIZADO / BLOQUEANTE para producción | Pérdida de datos o restore que afecte otros tenants | Procedimiento automatizado, simulacros, aislamiento tenant-level, reconciliación de archivos y auditoría | Infraestructura/proveedor pendiente |
| P1-11 | Archivos y adjuntos | Storage privado, cifrado, antimalware, cuarentena, retención y borrado | Revisiones definen metadatos y controles; proveedor, claves y escaneo no elegidos | PARCIAL / BLOQUEANTE para habilitar adjuntos | Exposición de evidencia o malware | Storage privado, ACL, KMS/rotación, cuarentena/scan, URLs temporales, legal hold y borrado verificable | P2-01 y P2-02 |
| P1-12 | Moneda y precisión | Moneda funcional, importes, redondeo y precisión homogéneos | Auditorías monetarias y precisión documentadas; monedas cruzadas y cambio siguen abiertos | PARCIAL / BLOQUEANTE para multi-moneda | Errores de conciliación y pérdida por redondeo | Catálogo de monedas; escala; redondeo; conversiones explícitas y pruebas límite | Decisión negocio/contabilidad |
| P2-01 | Infraestructura | Proveedor, región, backend, PostgreSQL y storage | No seleccionados ni desplegados en el alcance inspeccionado | DECISION_PENDIENTE | Impide dimensionar seguridad, disponibilidad y operación | Selección documentada con residencia, SLA, exportación y salida | Autoridad de plataforma |
| P2-02 | Cifrado y claves | Cifrado, KMS, custodia, rotación y recuperación | No almacenar secretos en claro está documentado; estrategia de claves no cerrada | DECISION_PENDIENTE / BLOQUEANTE para producción | Compromiso de datos o imposibilidad de recuperación | Threat model, KMS, separación/rotación de claves, backup de claves y pruebas | P2-01 |
| P2-03 | RPO/RTO | Objetivos medibles de pérdida y recuperación | No definidos; backup/PITR no equivalen a objetivos de servicio | DECISION_PENDIENTE | No se puede dimensionar ni aceptar recuperación | Definir objetivos por servicio y demostrar con simulacros | Autoridad negocio/operación |
| P2-04 | Observabilidad | Logs, métricas, trazas, alertas y correlación | Diccionarios describen eventos/políticas; stack y retención no materializados | PARCIAL | Incidentes no detectados o imposibles de investigar | Logs sin secretos, métricas, trazas, alertas, dashboards, retención y runbooks | P2-01 |
| P2-05 | Despliegue/migraciones | Entornos, ramas, CI, aprobación, rollback y locks | Roadmap mantiene entornos/CI pendientes; preflight no encontró implementación/migraciones | NO_VERIFICADO / BLOQUEANTE para ejecutar DDL | Cambios irreversibles o divergencia de esquemas | Entornos aislados; migraciones versionadas; CI; preflight; rollback/forward-fix; revisión | P0-09 y P2-01 |
| P2-06 | Retención/privacidad | Retención por categoría, legal hold, anonimización y borrado | Políticas parciales; plazos legales y clasificación final pendientes | PARCIAL / DECISION_PENDIENTE | Retención excesiva o eliminación indebida | Matriz dato-finalidad-plazo-base legal; exportación/borrado y auditoría | Revisión legal/privacidad |
| P2-07 | Casos comerciales | Ticketing externo o módulo propio | Contrato neutral y entidades candidatas; decisión expresamente diferida | DECISION_PENDIENTE | No bloquea diseño neutral; sí implementación específica | Decisión posterior; mapear integración o aprobar entidades y permisos propios | No reabrir sin decisión expresa |
| P2-08 | Catálogo de plataforma | Principals, equipos, planes, límites y políticas | Contratos parciales; catálogos y parámetros finales pendientes | PARCIAL | Operación de plataforma incompleta | Catálogos versionados, responsables, ciclo de vida y permisos | P0-06 y decisiones comerciales |

## 4. Dependencias repetidas y regla de reutilización

Resolver una sola vez como infraestructura común:

1. **Identidad/principals:** usuarios, sesiones, dispositivos, membresías, titulares y principals de plataforma. No crear identidades paralelas por módulo.
2. **Autorización/RLS:** catálogo global de permisos atómicos, asignación por rol, alcance por sucursal y controles de plataforma. Ningún rol comercial recibe autoridad de plataforma.
3. **Auditoría:** reutilizar ledger común con actor, tenant, alcance, motivo, correlación y clasificación. No crear auditorías independientes para soporte, pagos o suscripciones.
4. **Notificaciones:** reutilizar modelo de notificaciones, preferencias y entregas; los grupos de destinatarios no son colas de trabajo.
5. **Outbox:** una única outbox transaccional común si se materializa; nunca una por dominio.
6. **Jobs:** un motor común con claim/lease, reintento y recuperación demostrados; no asumir que ya existe.
7. **Idempotencia:** patrón común con claves específicas por operación y ámbito.
8. **Archivos:** servicio privado compartido con clasificación, permisos, escaneo, retención y auditoría; no guardar bytes en tablas operativas.
9. **Sincronización:** protocolo común por dispositivo/tenant; cada dominio define su política de conflicto.
10. **Conciliación:** separar entrada externa, hecho financiero, aplicación y proyección de acceso contractual.

## 5. Decisiones ya cerradas — no reabrir

- SaaS mensual por comercio; web y Android complementarios; varios usuarios, roles y sucursales por comercio desde el inicio.
- Impago: 7 días corridos de gracia con operación normal; después, solo lectura/exportación y sin nuevas operaciones.
- Reactivación únicamente tras pago confirmado, conciliado y aplicado conforme a política; un webhook aislado no cambia el estado contractual.
- Cancelación normal hasta el fin del período abonado; después, solo lectura/exportación. Retención de 90 días para exportación/recuperación, subordinada a obligaciones legales.
- Backups diarios, PITR de 7 días y retención de 30 días; restauración selectiva por comercio, autorizada y auditada, sin revertir estado contractual.
- Offline: gracia de 72 horas desde última confirmación server-side; luego se bloquean nuevas operaciones y se preserva la cola. Backend valida operaciones previas con evidencia disponible; no confía en reloj local.
- La aceptación dudosa de operaciones offline queda en revisión individual, no se aprueba automáticamente.
- Métodos de costeo/stock elegidos por comercio y aplicados coherentemente a todas sus sucursales.
- Créditos a favor conservados para futuras compras; pagos parciales y múltiples medios; nuevas ventas a crédito con deuda vencida requieren siempre autorización especial.
- Redondeo comercial según opción A: ajuste a terminaciones 00 y 50 centavos.
- Roles comerciales sin permisos platform.* ni security.*; permisos atómicos, alcance de sucursal independiente del rol y sin autoelevación.
- Casos de pagos no alteran automáticamente el estado contractual.
- Ticketing externo versus módulo propio se difiere expresamente; esta matriz mantiene neutralidad.

## 6. Decisiones abiertas — no inventar

- Proveedor de autenticación y política de vinculación de identidades externas.
- Proveedor de pagos, medios aceptados, moneda, comisiones, reembolsos, contracargos y conciliación.
- Recepción durable de webhooks y elección de inbox común/proveedor.
- Proveedor y región de infraestructura, backend, PostgreSQL y almacenamiento.
- Cifrado, KMS, custodia/rotación/recuperación de claves.
- RPO/RTO y objetivos de disponibilidad.
- Fuente temporal atestada para disputas de operaciones offline.
- Política de moneda cruzada y tipo de cambio.
- Numeración fiscal y definiciones legales/fiscales.
- Ciclos de facturación en días 29–31.
- Retención legal final por categoría de dato.
- Ticketing externo versus módulo propio.

Una decisión pendiente no se transforma en valor por defecto silencioso. Si una función puede operar sin resolverla, debe permanecer deshabilitada o en revisión hasta la decisión.

## 7. Discrepancias documentales y reconciliación propuesta

| Tema | Evidencia observada | Riesgo de lectura | Reconciliación propuesta |
|---|---|---|---|
| Conteo de entidades | Revisiones históricas citan 193, 201 y 202 en distintos cortes | Presentar un número antiguo como total actual | El total válido debe provenir de un inventario maestro versionado y reconciliado; cada auditoría conserva su corte |
| “Diccionario físico” | Documentos contienen columnas, tipos y restricciones propuestas, pero no migraciones ejecutables | Confundir especificación con tabla desplegada | Denominarlo especificación/diccionario físico documental hasta cotejar DDL y catálogo PostgreSQL |
| RLS | Perfiles y predicados descritos, sin policies ejecutadas | Declarar aislamiento probado | Mantener estado documental hasta migración y pruebas con principals reales |
| Outbox/notificaciones/jobs | Notificaciones modeladas; outbox/jobs son contratos sin existencia física demostrada | Duplicar componentes o prometer entregas inexistentes | Reutilizar solo tras cotejar DDL/worker; no duplicar; mantener capacidades no probadas deshabilitadas |
| Auditoría y soporte | Casos comerciales proponen eventos/mensajes y reutilización de auditoría/notificaciones | Duplicar ledger o exponer datos internos al tenant | Caso como agregado separado, proyección tenant-safe y auditoría común; revisar FK/permisos antes de DDL |
| Pagos y suscripción | Pago recibido, conciliación, aplicación y acceso contractual son etapas distintas | Activar comercio por evento externo | Estado contractual autoritativo; exigir conciliación y aplicación verificadas |
| RLS por sucursal | Tenant y sucursal no son equivalentes; sucursal depende de alcance confiable | Filtrar solo por tenant o confiar en sucursal enviada por cliente | API valida permiso y alcance; RLS de sucursal solo con contexto confiable server-side |

No se modifican decisiones funcionales cerradas; esta reconciliación propone convención documental y de evidencia.

## 8. Grafo de dependencias y gates

Secuencia de preparación, sin fechas ni autorización implícita:

    A. Inventario canónico y conciliación de entidades
             |
             v
    B. Identidad, principals y modelo de tenancy
             |
             v
    C. Claves, FK, constraints y ámbito por entidad
             |
             v
    D. Roles DB, GRANT, contexto server-side y RLS
             |
             +------------------------------+
             |                              |
             v                              v
    E. Contratos transaccionales       F. Outbox / inbox / jobs
       y orden real de locks             e integraciones
             |                              |
             +---------------+--------------+
                             |
                             v
    G. Sync offline, idempotencia y autoridad contractual
                             |
                             v
    H. Storage, backup/restore, cifrado y observabilidad
                             |
                             v
    I. Migraciones versionadas + CI + harness integral
                             |
                             v
    J. Revisión técnica y aprobación explícita de M06
                             |
                             v
    K. DDL solo en entorno de desarrollo aislado

### Gates obligatorios antes de M06

**Gate 1 — Inventario:** catálogo canónico de entidades/columnas con conteo reconciliado; ninguna entidad candidata de soporte agregada sin decisión y revisión.

**Gate 2 — Integridad:** PK, UNIQUE, FK compuestas tenant-safe, CHECK, nulabilidad, índices, triggers y reglas append-only aprobados por dominio.

**Gate 3 — Seguridad:** issuer/proveedor, principals DB, roles/grants, contexto tenant server-side, RLS habilitado y forzado, pruebas negativas entre tenants y sucursales.

**Gate 4 — Transacciones:** límites atómicos, orden real de locks, idempotencia y concurrencia documentados desde procedimientos ejecutables; pruebas de rollback, reintento y doble operación.

**Gate 5 — Plataforma:** outbox/inbox/jobs materializados o adaptadores explícitos; webhooks autenticados, durables y deduplicados; conciliación financiera y autoridad contractual independientes.

**Gate 6 — Offline:** grants, dispositivos, secuencias, ACK, revocaciones, evidencia temporal y conflictos probados; cola preservada ante suspensión.

**Gate 7 — Continuidad/datos:** backup/PITR, restauración tenant-level, storage privado, cifrado, claves, retención y consistencia DB/archivos probados.

**Gate 8 — Ingeniería:** entornos separados, migraciones versionadas, CI, preflight de locks, rollback/forward-fix, harness con esquema real y evidencias reproducibles.

**Gate 9 — Aprobación:** revisión integral de seguridad y datos; decisión explícita de habilitar M06. La documentación por sí sola no satisface ningún gate de ejecución.

## 9. Orden de trabajo recomendado

1. Reconciliar inventario maestro y claves/columnas candidatas; emitir una versión única de cobertura.
2. Cerrar identidad, principals, issuer/subject, autoridad de plataforma y contexto tenant.
3. Convertir perfiles RLS en matriz ejecutable de policies/grants, con amenazas y pruebas.
4. Cerrar integridad relacional y dependencias entre dominios, sin generar DDL aún.
5. Preparar contratos de transacciones e idempotencia desde procedimientos de referencia; definir pruebas de locks.
6. Verificar si existen componentes comunes reales para notificaciones, outbox, inbox y jobs; construir solo lo que falte.
7. Cerrar decisiones de infraestructura, storage, claves, backups y recuperación.
8. Recién entonces preparar migraciones y harness PostgreSQL real para revisión.

## 10. Límites

- Consolidación documental del repositorio naturalclaus75-byte/natural-gestion en main.
- No se inspeccionó una instancia PostgreSQL conectada ni un entorno desplegado.
- No se ejecutaron SQL, migraciones, workers, servicios, pruebas de concurrencia ni restauraciones.
- El harness RLS sintético no prueba el modelo completo ni sustituye pruebas con esquema real.
- No se certifica cumplimiento legal, fiscal, seguridad ni disponibilidad.
- No se seleccionan proveedores ni se resuelven decisiones expresamente diferidas.
- M06 permanece bloqueado; no se generó DDL ni se modificó base de datos alguna.

## 11. Fuentes internas cotejadas

- ROADMAP.md
- MATRIZ_ENTIDADES_POSTGRESQL.md
- MATRIZ_RELACIONES_CLAVES_FORANEAS_RESTRICCIONES.md
- INVENTARIO_FISICO_Y_PERFILES_RLS.md
- DICCIONARIO_FISICO_CORE_IDENTIDAD_TENANCY.md
- DICCIONARIO_FISICO_GOBIERNO_IDENTIDAD_SESIONES.md
- SEGURIDAD_AUTENTICACION_SESIONES_RLS.md
- DICCIONARIO_FISICO_AUDITORIA_ALERTAS_SEGURIDAD.md
- DICCIONARIO_FISICO_PREFERENCIAS_NOTIFICACION.md
- DICCIONARIO_FISICO_SINCRONIZACION_OFFLINE_COLAS.md
- DICCIONARIO_FISICO_SUSCRIPCIONES_FACTURACION_SAAS_CONTINUIDAD.md
- AUDITORIA_COTEJO_DEPENDENCIAS_COMPARTIDAS_SAAS_2026-12-20.md
- AUDITORIA_CONCILIACION_INTEGRAL_SUSCRIPCIONES_FACTURACION_PAGOS_AVISOS_GRANTS_2026-12-20.md
- AUDITORIA_FISICA_MONETARIA_SUSCRIPCIONES_SAAS_2026-12-20.md
- CONTRATO_OUTBOX_TRANSACCIONAL_Y_ORQUESTACION_COMERCIAL_2026-12-19.md
- PREFLIGHT_ARTEFACTOS_EJECUTABLES_Y_BLOQUEO_VALIDACION_LOCKS_2026-12-19.md
- MATRIZ_COBERTURA_FISICA_PLANO_CONTROL_SAAS_PRE_DDL_2026-12-20.md
- CONTRATO_FISICO_PRELIMINAR_CASOS_COMERCIALES_SAAS_PRE_DDL_2026-12-20.md

**Conclusión:** cerrar evidencia y contratos P0/P1 antes de crear tablas. Ninguna dependencia compartida debe declararse existente, validada o desplegada sin evidencia técnica.
