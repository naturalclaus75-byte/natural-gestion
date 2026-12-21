# Cambio de prioridad — MVP funcional para un comercio (21/12/2026)

El proyecto cambia su orden de ejecución: se pausa el cierre documental de la arquitectura SaaS y se prioriza un producto pequeño que pueda utilizarse y probarse. NaturalClaus es únicamente referencia funcional; su repositorio y sus procesos no se modifican.

## Entrega inicial

- [x] Crear una primera aplicación web estática en `index.html`.
- [x] Implementar alta/edición/eliminación de productos.
- [x] Implementar consulta y ajuste manual de stock.
- [x] Implementar armado y confirmación de ventas con descuento de stock.
- [x] Implementar historial y exportación CSV.
- [x] Implementar respaldo y restauración manual JSON.
- [ ] Probar los flujos completos en navegador de escritorio y teléfono.
- [ ] Corregir errores detectados durante las pruebas.
- [x] Incorporar registro de compras por proveedor, actualización de stock y costo promedio ponderado.
- [x] Incorporar historial de compras y exportación CSV.
- [ ] Probar compras y costo promedio con casos reales de ejemplo.
- [x] Incorporar alta, edición y búsqueda de clientes.
- [x] Asociar ventas a clientes y registrar el importe recibido.
- [x] Registrar saldos pendientes, cobros parciales y créditos a favor.
- [x] Incorporar historial de cuenta corriente y exportación CSV.
- [ ] Probar el flujo completo de ventas, pagos parciales y saldo a favor en navegador.

## Límites conocidos de esta primera base

Los datos se guardan en `localStorage` del navegador. No hay servidor, inicio de sesión, sincronización entre dispositivos, respaldo automático, ni aislamiento multiusuario. No usar todavía como único registro de un comercio ni para datos críticos sin exportar respaldos. La implementación inicial es un prototipo funcional para validar operaciones, no una versión productiva.

El resto de este documento conserva el relevamiento y diseño SaaS previo como material de referencia futura; sus etapas no deben bloquear el desarrollo del MVP.

---

# Roadmap de NaturalGestion

Este roadmap refleja el estado documental real del proyecto. Las etapas son secuenciales: una tarea marcada como definida no significa que esté programada ni desplegada. No se migrarán datos reales ni se intervendrá Natural Claus durante el desarrollo.

**Estados:** [x] completado documentalmente; [~] avanzado, con trabajo de cierre pendiente; [ ] pendiente.

## Etapa 0 — Base del proyecto

- [x] Crear repositorio privado e independiente.
- [x] Definir principios, alcance y separación respecto de Natural Claus.
- [x] Recibir ZIP fuente de referencia y realizar auditoría estática inicial.
- [x] Incorporar inventario estructural de las 15 tablas y migraciones SQLite identificadas.
- [~] Documentar reglas comerciales y técnicas de referencia.
- [ ] Definir entornos de desarrollo, pruebas y producción.
- [ ] Establecer estrategia de ramas, revisiones de código y CI.

## Etapa 1 — Relevamiento de Natural Claus

- [x] Identificar módulos, tablas principales y operaciones transaccionales.
- [x] Documentar columnas, tipos, nulabilidad, valores por defecto, claves y relaciones lógicas SQLite.
- [x] Relevar productos, precios, compras, costos, gastos, stock, ventas, cobros, anulaciones y combos.
- [x] Relevar el Club de Beneficios y documentar discrepancias detectadas.
- [x] Identificar riesgos de integridad y oportunidades de mejora para NaturalGestion.
- [ ] Completar el relevamiento de índices de consulta y reglas de integridad.
- [ ] Completar importaciones, informes, catálogo y copias de seguridad de la aplicación de referencia.
- [ ] Separar explícitamente reglas comerciales reutilizables de particularidades propias de Android.
- [ ] Definir criterios de equivalencia funcional y pruebas de regresión frente a los flujos de referencia.

## Etapa 2 — Definición funcional y diseño SaaS

### 2.1 Reglas funcionales

- [~] Ventas, pedidos, clientes, precios, descuentos, impuestos y documentos internos.
- [~] Compras, proveedores, recepciones parciales, gastos, costos y devoluciones a proveedores.
- [~] Stock por sucursal, inventario, transferencias, stock negativo y trazabilidad de movimientos.
- [~] Cajas, sesiones, arqueos, diferencias y medios de pago.
- [~] Cobros, pagos múltiples, aplicaciones, anticipos, créditos a favor y cuentas corrientes.
- [~] Límites de crédito, vencimientos, mora, bloqueos y excepciones autorizadas.
- [~] Devoluciones de clientes y acreditación del importe para futuras compras.
- [~] Club de Beneficios: acumulación, lotes, vencimientos, canjes y reversión de puntos.
- [~] Promesas de pago, estados, vencimientos, modificaciones, cancelaciones y permisos.
- [~] Importaciones, informes, catálogo, reservas y notificaciones.
- [~] Auditoría de accesos, alertas y escalamiento.
- [~] Suscripciones, suspensión, cancelación y preservación de operaciones offline.
- [~] Operación Android offline, cola durable y reglas generales de sincronización (reglas funcionales confirmadas; contrato físico de dispositivos, cursores, operaciones y conflictos documentado; faltan DDL, implementación y pruebas).

Las marcas [~] indican que existe una definición funcional importante, pero aún deben completarse casos de uso, excepciones, permisos, invariantes o criterios de aceptación antes de considerar cerrada cada área.

### 2.2 Modelo de datos y seguridad

- [x] Definir el enfoque multiempresa, multiusuario y multisucursal.
- [x] Definir separación de datos compartidos del comercio y datos propios de cada sucursal.
- [~] Completar y aprobar el modelo lógico de entidades y relaciones.
- [~] Diccionario físico del núcleo de identidad y tenant (10 tablas base) y diccionario complementario de titularidad, invitaciones, transferencias, recuperación, sesiones, dispositivos e historial de asignaciones especificados en `docs/DICCIONARIO_FISICO_GOBIERNO_IDENTIDAD_SESIONES.md`; falta revisión final y DDL.
- [~] Diccionario físico preliminar de catálogo, unidades, presentaciones, precios y costos creado en `docs/DICCIONARIO_FISICO_CATALOGO_PRECIOS_COSTOS.md`; faltan revisión, DDL y pruebas.
- [~] Diccionario físico preliminar de inventario y movimientos creado en `docs/DICCIONARIO_FISICO_INVENTARIO_MOVIMIENTOS.md`; incluye saldos proyectados, ledger append-only, ajustes, conteos, transferencias parciales, tránsito, diferencias y conciliación de costos; faltan cierre de dependencias, DDL y pruebas.
- [~] Diccionario físico preliminar de compras, proveedores y recepciones creado en `docs/DICCIONARIO_FISICO_COMPRAS_PROVEEDORES_RECEPCIONES.md`; incluye obligaciones, pagos mixtos, aplicaciones, créditos, devoluciones y costos de adquisición; faltan cierre de políticas contables/RLS, DDL y pruebas.
- [~] Diccionario físico preliminar de ventas, clientes, cobros y cuentas corrientes creado en `docs/DICCIONARIO_FISICO_VENTAS_CLIENTES_COBROS.md`; incluye ventas, obligaciones, cobros mixtos, aplicaciones, créditos, devoluciones, límites, mora, excepciones, promesas y estados de cuenta; faltan cierre de integración con caja/Club, RLS, DDL y pruebas.
- [~] Diccionario físico preliminar de cajas, fondos, arqueos y liquidaciones creado en `docs/DICCIONARIO_FISICO_CAJAS_FONDOS_ARQUEOS.md`; incluye sesiones, ledgers de efectivo/fondos, arqueos, diferencias, transferencias, gastos, pagos y liquidaciones; faltan cierre de integración, RLS detallado, DDL y pruebas.
- [~] Diccionario físico preliminar del Club de Beneficios creado en `docs/DICCIONARIO_FISICO_CLUB_BENEFICIOS.md`; incluye membresías, reglas versionadas, ledger append-only, lotes FEFO, canjes, expiraciones, reversión por devoluciones, saldo negativo, concurrencia e idempotencia. Pendientes traducción de reglas a SQL/RLS, DDL y pruebas; fórmula y elegibilidad comercial cerradas documentalmente.
- [~] Diccionario físico preliminar de informes, consultas y exportaciones creado en `docs/DICCIONARIO_FISICO_INFORMES_CONSULTAS_EXPORTACIONES.md`; define catálogo versionado, filtros/cortes, agregaciones por sucursal y consolidadas, conciliación por dominio, ejecuciones, artefactos privados, permisos, RLS y auditoría. Pendientes catálogo final de informes/indicadores, umbrales de carga, retención de archivos, almacenamiento, DDL y pruebas.
- [~] Diccionario físico preliminar de auditoría, accesos sensibles y alertas de seguridad creado en `docs/DICCIONARIO_FISICO_AUDITORIA_ALERTAS_SEGURIDAD.md`; desarrolla eventos inmutables, lecturas sensibles, severidades, atención, políticas versionadas, escalamiento reiterado, destinatarios principales/respaldo, canales, incidencias sin destinatarios y alertas preventivas. Pendientes taxonomía final, plazos/umbrales, proveedores, retención legal, DDL, RLS ejecutable y pruebas.
- [~] Diccionario físico preliminar de `security_alert_prevention_events` creado en `docs/DICCIONARIO_FISICO_EVENTOS_PREVENCION_ALERTAS.md`; separa el ledger append-only del episodio/proyección `security_alert_preventions`. Pendientes FK tenant-safe verificadas, taxonomías, criterio de recurrencia, retención, DDL, RLS ejecutable y pruebas PostgreSQL.
- [~] Inventariar las entidades propuestas y asignarles ámbito y perfil RLS inicial (inventario actualizado con gobierno de identidad, catálogo/precios/costos e inventario/movimientos en `docs/INVENTARIO_FISICO_Y_PERFILES_RLS.md`); faltan predicados RLS, DDL, pruebas y cierre de permisos atómicos.
- [~] Definir roles, permisos, membresías y alcance por sucursal (matriz inicial creada; falta cerrar permisos atómicos, asignaciones y gobierno del propietario).
- [~] Especificar contexto seguro de tenant, RLS, autenticación y sesiones (reglas generales, matriz RLS y perfiles por entidad documentados; faltan DDL, proveedor y pruebas).
- [~] Definir identidad, titularidad, invitaciones, transferencias, recuperación, sesiones y dispositivos (diccionario físico complementario creado; faltan proveedor y parámetros operativos).
- [~] Formalizar invariantes de costeo, precisión, precios por sucursal, regularización del stock negativo, inventario físico/transferencias, recepciones de compra, ventas y devoluciones; falta cerrar integración contable, caja/Club, transiciones y pruebas de concurrencia.
- [~] Formalizar invariantes centrales de inventario (ledger, saldos derivados, reservas, conteos, tránsito, transferencias e idempotencia); faltan pruebas integrales y contratos físicos con compras/ventas.
- [~] Formalizar invariantes de obligaciones y cuenta corriente de proveedores, pagos mixtos, aplicaciones, créditos y devoluciones físicas; falta cerrar integración contable, caja/fondos y pruebas de concurrencia.
- [~] Formalizar invariantes del Club de Beneficios: reglas versionadas, fórmula comercial, acreditación server-side, canjes online, vencimientos FEFO y reversión compensatoria; contrato transaccional/RLS documentado en `docs/CONTRATO_TRANSACCIONAL_RLS_CLUB_BENEFICIOS.md`; faltan catálogo final de permisos, SQL/grants, constraints agregadas y pruebas PostgreSQL.

### 2.3 Plataforma y operación SaaS

- [~] Definir reglas principales de suscripción, período de gracia, suspensión, operación offline y cancelación; diccionario físico preliminar de facturación SaaS, aplicaciones, estados, retención de 90 días y continuidad/restauración documentado en `docs/DICCIONARIO_FISICO_SUSCRIPCIONES_FACTURACION_SAAS_CONTINUIDAD.md`; pendientes planes/precios, fiscalidad, proveedor de pagos, DDL, RLS ejecutable y pruebas.
- [ ] Definir planes, límites comerciales, alta de comercios, cobro de suscripciones y proveedor de pagos.
- [ ] Seleccionar proveedor y región de infraestructura, backend, base de datos y almacenamiento.
- [ ] Definir cifrado, gestión y rotación de claves, secretos, monitoreo y recuperación.
- [~] Definir política de backups: copias diarias, PITR de 7 días, retención diaria de 30 días y restauración selectiva por comercio.
- [ ] Definir RPO/RTO objetivo y consistencia entre base de datos y archivos.
- [ ] Definir personalización de marca por comercio.

- [x] Revisar físicamente archivos, informes, consultas, exportaciones, snapshots de estados de cuenta, almacenamiento privado, permisos, RLS, retención y restauración en `docs/REVISION_FISICA_RELACIONAL_ARCHIVOS_INFORMES_EXPORTACIONES.md`; 16 hallazgos, 34 casos de aceptación, 193 entidades sin cambios al cierre de esa revisión histórica. El total vigente posterior es 201. Pendientes de DDL, proveedor/cifrado/antimalware, watermarks, RLS SQL y pruebas.
- [x] Revisar físicamente pedidos, reservas, catálogo online, entregas parciales, conversión a ventas, cargos de envío, recetas, producción y combos en `docs/REVISION_FISICA_RELACIONAL_PEDIDOS_RESERVAS_CATALOGO_ENTREGAS_PRODUCCION.md`; 16 hallazgos y 32 casos de aceptación, sin agregar entidades en esa etapa (193); el total vigente posterior es 201.
- [x] Crear el diccionario físico preliminar de las 22 entidades de pedidos, reservas, catálogo público, entregas, cargos de envío, recetas, producción y combos en `docs/DICCIONARIO_FISICO_PEDIDOS_RESERVAS_CATALOGO_ENTREGAS_PRODUCCION.md`; especifica columnas, tipos, claves, constraints, índices, RLS/permisos, contratos transaccionales y 32 pruebas. Se adopta prorrateo proporcional de envío con residual en última entrega y stock de combos por componentes por defecto; falta validación técnica, DDL, RLS ejecutable, workers y pruebas PostgreSQL.
- [x] Revisar físicamente auditoría, accesos sensibles, alertas, políticas versionadas, destinatarios, grupos, notificaciones, entregas, permisos y RLS en `docs/REVISION_FISICA_RELACIONAL_AUDITORIA_SEGURIDAD_ALERTAS_NOTIFICACIONES.md`; 18 hallazgos, 34 casos de aceptación y 193 entidades sin cambios al cierre de esa etapa. El total vigente posterior es 201. Pendientes de DDL, catálogo de principales, columnas/FK exactas, RLS SQL, proveedores y pruebas.
- [x] Revisar físicamente sincronización, colas, dispositivos, cursores, operaciones, conflictos, revocaciones, consistencia y workers en `docs/REVISION_FISICA_RELACIONAL_SINCRONIZACION_OFFLINE_COLAS.md`; 20 hallazgos y 40 casos de aceptación, sin agregar entidades en esa etapa (193); el total vigente posterior es 201.
- [x] Crear diccionario físico preliminar de las cuatro entidades existentes de sincronización en `docs/DICCIONARIO_FISICO_SINCRONIZACION_OFFLINE_COLAS.md`; define columnas, constraints, índices, pull/push/ACK, idempotencia, conflictos, seguridad, observabilidad y recuperación. Pendientes DDL, librería SQLite/cifrado, parámetros operativos, workers y pruebas reales.

## 2.4 Cierre de especificación y aprobación técnica

- [ ] Resolver los pendientes funcionales y contradicciones detectadas en la documentación. El Club tiene cerrados fórmula comercial y contrato documental transaccional/RLS; aún faltan traducción ejecutable y pruebas.
- [ ] Completar casos de uso y criterios de aceptación por módulo.
- [ ] Definir algoritmos deterministas compartidos entre servidor y Android.
- [x] Especificar documentalmente el protocolo de sincronización: pull/push/ACK, cursor opaco, secuencia por dispositivo, idempotencia por tenant+dispositivo+clave, respuestas persistidas, dependencias, reintentos y conflictos por dominio en `docs/DICCIONARIO_FISICO_SINCRONIZACION_OFFLINE_COLAS.md`; faltan implementación y pruebas.
- [ ] Crear matriz de invariantes con pruebas positivas, negativas y de concurrencia.
- [x] Ejecutar auditoría cruzada integral del modelo en `docs/AUDITORIA_CRUZADA_INTEGRAL_MODELO_POSTGRESQL.md`; se corrigieron contradicciones de SaaS, estado del comercio, grupos de destinatarios, notificaciones y auditoría global.
- [x] Elaborar matriz integral de relaciones, FK, constraints e invariantes en `docs/MATRIZ_RELACIONES_CLAVES_FORANEAS_RESTRICCIONES.md`.
- [~] Revisar el contrato relacional de ventas, cobros, aplicaciones, créditos, devoluciones y promesas en `docs/REVISION_FISICA_RELACIONAL_VENTAS_COBROS_CREDITOS.md`; se precisaron claves candidatas/FK compuestas y se eliminó la referencia circular componente-movimiento en cobros de clientes. Pendientes reversión física de devoluciones, CHECK definitivos por evento, constraints agregadas, RLS SQL y pruebas.
- [x] Revisar compras, proveedores, recepciones, pagos y créditos de proveedor en `docs/REVISION_FISICA_RELACIONAL_COMPRAS_PAGOS_CREDITOS_PROVEEDOR.md`; se tipificaron las fuentes de aplicaciones/ledger, se eliminó la referencia circular de componentes y se incorporó `purchase_id` redundante con FK compuestas en el detalle de recepción. Pendiente cerrar documentos externos de crédito, constraints agregadas, RLS y pruebas.
- [x] Revisar cajas, fondos, arqueos y liquidaciones en `docs/REVISION_FISICA_RELACIONAL_CAJAS_FONDOS_LIQUIDACIONES.md`; se normalizaron las referencias unidireccionales de ledgers, fuentes de transferencias y alcance de cuentas. Pendientes eventos/etapas de transferencias caja-fondo, predicados RLS y pruebas.
- [x] Revisar inventario, transferencias, costos y stock negativo en `docs/REVISION_FISICA_RELACIONAL_INVENTARIO_TRANSFERENCIAS.md` y `docs/REVISION_FISICA_RELACIONAL_COSTOS_Y_STOCK_NEGATIVO.md`; se tipificaron fuentes de ledger y eventos de costo, y se eliminaron FK inversas a movimientos. Pendiente cerrar detalles redundantes/constraint triggers, reservas, RLS y pruebas.
- [x] Revisar identidad, tenancy y gobierno de acceso en `docs/REVISION_FISICA_RELACIONAL_IDENTIDAD_TENANCY_GOBIERNO.md`; se identificaron y documentaron FK de coincidencia usuario-membresía, vínculo sesión-dispositivo, ciclo de vida de membresías, restricciones de alcance, actores de recuperación e idempotencia. Pendientes proveedor/vínculo issuer+subject, parámetros operativos, cierre de constraints, RLS SQL y pruebas.
- [x] Revisar físicamente suscripciones SaaS, facturación, pagos/aplicaciones, avisos, grants offline, retención y restauración en `docs/REVISION_FISICA_RELACIONAL_SUSCRIPCIONES_FACTURACION_CONTINUIDAD.md`; quedan pendientes de arquitectura/contrato el proveedor de pagos, numeración fiscal, zona/anclaje mensual, moneda cruzada, evidencia temporal offline, RPO/RTO e infraestructura. No se creó DDL ni código.
- [x] Revisar el Club de Beneficios en `docs/REVISION_FISICA_RELACIONAL_CLUB_BENEFICIOS.md`; se precisaron claves candidatas, FK tenant-safe, fuentes tipadas, lotes, consumos, expiraciones, fórmula comercial y reversión. Pendientes DDL, RLS SQL/grants, constraints agregadas y pruebas.
- [~] Definir políticas RLS por entidad y operación (inventario de entidades y perfiles iniciales actualizado, incluidas las estructuras de gobierno de identidad; faltan predicados SQL, migraciones y pruebas con el rol runtime).
- [ ] Aprobar formalmente el alcance de la primera versión.

## Etapa 3 — Plataforma backend

- [ ] Crear esquema PostgreSQL y migraciones versionadas en entorno de desarrollo.
- [ ] Implementar autenticación, recuperación, sesiones, invitaciones, titularidad, membresías, roles y autorización.
- [ ] Implementar aislamiento multiempresa, contexto transaccional seguro y políticas RLS.
- [ ] Implementar API y validaciones transaccionales del lado servidor.
- [ ] Implementar auditoría, idempotencia y controles de concurrencia.
- [ ] Configurar almacenamiento privado de archivos y backups.
- [ ] Ejecutar pruebas automatizadas de integridad, seguridad, aislamiento y recuperación.

## Etapa 4 — Aplicación web

- [ ] Acceso, recuperación de cuenta y selección de comercio/sucursal.
- [ ] Usuarios, roles, permisos y configuración.
- [ ] Productos, categorías, unidades, precios y listas.
- [ ] Compras, recepciones, proveedores y stock.
- [ ] Ventas, pedidos, clientes, cobros y cuenta corriente.
- [ ] Cajas, gastos, transferencias e inventario.
- [ ] Club de Beneficios y promesas de pago.
- [ ] Informes, importaciones, catálogo y exportaciones (diccionario físico preliminar de informes ya creado; falta cerrar catálogo, indicadores, seguridad técnica y pruebas).
- [ ] Auditoría, alertas y administración de suscripción.

## Etapa 5 — Aplicación Android offline-first

- [ ] Implementar persistencia local segura.
- [ ] Implementar consulta de datos sincronizados y registro offline de ventas y cobros según el alcance aprobado.
- [ ] Implementar cola transaccional durable.
- [ ] Implementar sincronización idempotente, reintentos y confirmaciones del servidor.
- [ ] Implementar resolución explícita de conflictos y operaciones que requieren revisión.
- [ ] Aplicar controles de permisos, sucursal, caja, stock y estado de suscripción.
- [ ] Mostrar estado de sincronización, última conexión y operaciones pendientes.
- [ ] Probar conectividad intermitente, concurrencia entre dispositivos y uso prolongado sin conexión.

## Etapa 6 — Integración, pruebas y piloto controlado

- [ ] Preparar entornos y comercio de prueba.
- [ ] Importar datos de prueba y verificar cantidades, saldos, costos y totales.
- [ ] Ejecutar pruebas integrales web/Android y pruebas de regresión.
- [ ] Probar roles, permisos, aislamiento, auditoría y restauración de backups.
- [ ] Validar ventas, cobros, stock y sincronización online/offline.
- [ ] Probar concurrencia, reintentos, duplicados, fallos de red y recuperación.
- [ ] Ejecutar pruebas de aceptación con Natural Clau's como primer candidato, sin reemplazar su sistema actual.
- [ ] Corregir hallazgos y obtener aprobación para el piloto.
- [ ] Definir plan de salida, reversión y eventual migración antes de usar datos reales.

## Criterios para avanzar

Una etapa no se considera terminada por tener documentación o pantallas visibles. Debe contar con reglas aprobadas, implementación correspondiente, pruebas automatizadas y de aceptación, revisión de seguridad y evidencia de que los flujos afectados funcionan. No se habilitará el uso productivo ni la migración real mientras existan defectos críticos de integridad, aislamiento, seguridad o recuperación.

## Situación actual

NaturalGestion se encuentra en la **Etapa 2 — Definición funcional y diseño SaaS**. Hay numerosas reglas comerciales y operativas acordadas y documentadas, y el modelo lógico está avanzado. Aún no existe un esquema PostgreSQL productivo, DDL definitivo, backend, aplicación web ni aplicación Android de NaturalGestion. La matriz inicial de roles y permisos está documentada en `docs/MATRIZ_ROLES_PERMISOS.md`; identidad y titularidad en `docs/IDENTIDAD_TITULARIDAD_Y_RECUPERACION.md`; autenticación, sesiones y RLS en `docs/SEGURIDAD_AUTENTICACION_SESIONES_RLS.md`. El núcleo físico de identidad y tenant tiene una primera especificación en `docs/DICCIONARIO_FISICO_CORE_IDENTIDAD_TENANCY.md`. La revisión relacional de los principales dominios comerciales ya tiene documentos específicos. La revisión física relacional de identidad/gobierno ya está documentada; sus pendientes incluyen proveedor y vínculo issuer+subject, actores tipados de recuperación, constraints de alcance e idempotencia. La prioridad inmediata es cerrar los pendientes físicos restantes: columnas redundantes o constraint triggers para cadenas documentales, reversos financieros, eventos de transferencia caja-fondo, reglas de saldo del Club, reservas y demás entidades; y convertir los perfiles RLS en predicados ejecutables con pruebas de aislamiento, concurrencia e idempotencia. Solo después corresponde preparar y probar el DDL.


## Auditoría cruzada integral de diccionarios y matrices — 18 de diciembre de 2026

- [x] Contrastar la matriz maestra y el inventario RLS: 193 entidades en cada uno, conjuntos de nombres idénticos.
- [x] Auditar coherencia transversal de tenancy, FK compuestas, ledgers, pagos, inventario/costos, Club, SaaS, archivos, permisos, RLS y sincronización.
- [x] Conciliar hallazgos históricos de inventario, costos y compras ya resueltos en los diccionarios físicos vigentes; agregar notas a las revisiones específicas.
- [x] Incorporar la auditoría en `docs/AUDITORIA_CRUZADA_INTEGRAL_DICCIONARIOS_MATRICES.md` y actualizar la matriz relacional y README.
- [ ] Cerrar decisiones funcionales/físicas aún abiertas por dominio, predicados RLS SQL, constraints agregadas/diferibles, contratos de reversión y pruebas PostgreSQL.

Esta etapa está completada documentalmente. No habilita DDL ni implementación; el estado general continúa en Etapa 2 hasta cerrar los pendientes y aprobar las pruebas técnicas.


## Contrato físico de reversión de devoluciones — 18 de diciembre de 2026

- [x] Definir documentalmente reversión total/parcial de devoluciones, sin entidad nueva y con documento compensatorio.
- [x] Definir crédito revertido sin efectivo, compensación de inventario solo con mercadería disponible, costos y Club en ledgers separados, límites acumulados e idempotencia.
- [x] Vincular contrato al diccionario de ventas, revisión relacional y matriz transversal.
- [ ] Incorporar formalmente campos, claves y constraints al diccionario/inventario RLS; cerrar estados/permisos y ejecutar pruebas PostgreSQL.

La decisión está cerrada a nivel documental; no es DDL ni implementación. Los demás pendientes de ventas/cobros permanecen abiertos.


- [x] Incorporar campos y relaciones de reversión al diccionario de ventas y a la matriz relacional, manteniendo las 193 entidades.
- [x] Documentar el alcance RLS y el permiso específico de reversión; los predicados SQL y la matriz final de permisos siguen pendientes.
- [ ] Cerrar estados/permisos definitivos, constraints agregadas/diferibles y ejecutar pruebas PostgreSQL.


## Contrato físico de reversión de canjes del Club — 18 de diciembre de 2026

- [x] Cerrar documentalmente la elegibilidad de reversión según entrega: no entregado/cancelable, parcial, físico recuperado y beneficios digitales irreversibles tras emisión/activación/consumo.
- [x] Definir restauración por lote original: solo si sigue vigente, conservando vencimiento; los puntos vencidos no se reactivan ni se sustituyen con lotes posteriores.
- [x] Definir reversión append-only, límites acumulados, idempotencia, locks y atomicidad con inventario cuando corresponda, sin entidad nueva.
- [x] Integrar el contrato en diccionario/revisión Club, matriz relacional, inventario RLS, roles/permisos, políticas RLS y auditoría cruzada.
- [ ] Cerrar columnas/tipos/CHECK exactos para cantidades restauradas y no restaurables, FK compuestas y constraints agregadas/diferibles.
- [ ] Cerrar estados definitivos de entrega, predicados SQL/grants RLS y pruebas PostgreSQL de concurrencia, idempotencia y rollback.

La regla está cerrada documentalmente; no existe DDL, código ni funcionalidad implementada. La matriz maestra y el inventario RLS deben permanecer conciliados; el total vigente posterior es 201 entidades.


## Cierre documental de desglose del ledger y lotes del Club — 18 de diciembre de 2026

- [x] Definir columnas de desglose del ledger para crédito aplicado a deuda, creación de lotes, recuperación de lotes, deuda creada y restauración de lotes existentes.
- [x] Definir ecuaciones CHECK por tipo de asiento y creación de lote solo por el excedente no aplicado a deuda.
- [x] Definir recuperación de puntos por devolución desde lote original y creación de deuda por la parte no disponible, sin usar lotes posteriores.
- [x] Definir filas append-only de consumo, recuperación, restauración de canje y porción vencida no restaurable; esta última no genera asiento positivo.
- [x] Definir deuda y disponibilidad como magnitudes derivadas, con locks y validaciones agregadas.
- [ ] Completar todas las columnas/FK compuestas de las 11 entidades Club, estados de entrega y membresía suspendida.
- [ ] Cerrar predicados RLS/grants, constraints diferibles o procedimientos transaccionales y pruebas PostgreSQL de concurrencia, idempotencia y rollback.

El desglose y sus invariantes quedaron definidos documentalmente en esa etapa, con 193 entidades. Las adiciones posteriores elevan el inventario vigente a 201. No hay DDL, código ni funcionalidades implementadas.


## Cierre documental físico del Club — 18 de diciembre de 2026

- [x] Completar columnas, tipos, nulabilidad, claves candidatas, FK compuestas e índices de las 11 entidades del Club en el diccionario físico.
- [x] Cerrar estados de membresía activa/suspendida/inactiva y efectos sobre puntos, consulta, acumulación y canje.
- [x] Cerrar estados de canje/entrega y elegibilidad de reversión física/digital sin agregar entidad.
- [x] Desglosar permisos atómicos y perfiles RLS por entidad, sucursal y acceso consolidado.
- [x] Integrar el cierre en matriz FK, inventario RLS, matriz de roles/permisos, matriz RLS y auditoría cruzada.
- [ ] Aprobar fórmula comercial de acumulación: base elegible, pagos parciales, exclusiones y redondeo.
- [ ] Implementar predicados SQL/grants RLS y constraints agregadas o procedimientos transaccionales equivalentes.
- [ ] Ejecutar pruebas PostgreSQL de aislamiento, concurrencia, idempotencia, expiración y rollback.

El cierre fue documental y no autorizó DDL; en esa etapa el inventario era de 193 entidades. Las adiciones posteriores elevan el total vigente a 201. No existe backend/SQL funcional del Club.


## Fórmula comercial de acumulación del Club — cierre 18-12-2026

- [x] Definir base elegible: suma de bases netas por renglón después de descuentos y antes de impuestos; exclusiones versionadas.
- [x] Definir momento de acumulación: una sola vez al confirmar la venta, con socio y programa activos.
- [x] Definir cobros parciales, contado/crédito, medios mixtos, anticipos y créditos: no generan acumulaciones adicionales.
- [x] Definir tasa/unidad, mínimo y redondeo: configuración versionada; FLOOR una vez por venta.
- [x] Definir devolución parcial/total: snapshot de base elegible devuelta, HALF_UP acumulado y ajuste exacto final.
- [ ] Implementar SQL, unicidad, locks, RLS/grants y transacciones de venta/devolución.
- [ ] Ejecutar pruebas PostgreSQL de cobros repetidos, devolución parcial fragmentada, devolución total, concurrencia e idempotencia.

La fórmula comercial ya no es un pendiente de definición. El Club sigue sin DDL/implementación; la siguiente etapa requiere traducir el contrato a SQL y probarlo, después de cerrar el resto de predicados RLS y controles transaccionales.


### Cierre documental de seguridad y transacciones del Club — 18 de diciembre de 2026

- [x] Consolidar permisos por comando, lectura por tenant/sucursal y separación entre saldo compartido e historial consolidado.
- [x] Especificar atomicidad de acreditaciones, canjes, devoluciones, reversiones y expiraciones.
- [x] Definir orden determinista de locks, revalidación bajo bloqueo, claves idempotentes y recuperación post-commit.
- [x] Precisar invariantes declarativos y agregados, rollback integral y casos de aceptación.
- [ ] Cerrar catálogo definitivo de permisos y autoridades de concesión.
- [ ] Implementar políticas SQL/grants, DDL y procedimientos/triggers de validación agregada.
- [ ] Ejecutar pruebas PostgreSQL con rol runtime real y concurrencia.

El contrato documental está cerrado en `docs/CONTRATO_TRANSACCIONAL_RLS_CLUB_BENEFICIOS.md`; no se han implementado SQL ni funciones.


### Cierre documental del catálogo atómico de permisos — 18 de diciembre de 2026

- [x] Centralizar códigos de permisos para todos los dominios en `docs/CATALOGO_ATOMICO_PERMISOS.md`.
- [x] Definir unión de permisos cuando una membresía tiene varios roles; el alcance de sucursal se aplica independientemente.
- [x] Resolver v1 sin grants permanentes directos a membresías; concesión mediante roles.
- [x] Permitir roles personalizados tenant-scoped con delegación limitada por la autoridad del actor.
- [x] Mantener Propietario derivado de titularidad y usar el rol reservado de sistema `titular_operativo` para materializar su conjunto comercial.
- [x] Definir excepciones por operación, online, de uso único y auditadas; no son grants permanentes.
- [x] Elaborar la propuesta documental de distribución inicial de permisos para Administrador, Encargado, Vendedor/cajero, Operador de stock y Consulta en `docs/MATRIZ_PERMISOS_INICIALES_PLANTILLAS.md`; falta validación de flags, aprobación formal y materialización mediante asignaciones explícitas.
- [x] Elaborar clasificación documental exhaustiva de 202 códigos concretos con `is_special`, `is_delegable`, ámbito y controles de segregación en `docs/MATRIZ_TECNICA_CLASIFICACION_PERMISOS.md`.
- [ ] Conciliar clasificación con diccionario físico, aprobar políticas de segregación y materializar flags/ámbitos en `permissions` y catálogo de plataforma separado.
- [ ] Implementar servicios de delegación, evaluación efectiva, RLS/grants y pruebas anti-escalamiento.

El cierre es documental y no agrega entidades ni implementa autorización.


### Matriz inicial de permisos por plantillas — 18 de diciembre de 2026

- [x] Definir conjuntos iniciales de privilegio mínimo para Administrador, Encargado, Vendedor/cajero, Operador de stock y Consulta.
- [x] Excluir de las plantillas permisos especiales, de seguridad, restauración y plataforma; separar lectura sensible, exportación y aprobación.
- [x] Documentar alcance recomendado, módulos opcionales, reglas de composición y casos mínimos de aceptación.
- [ ] Validar códigos/flags `is_special`, `is_delegable`, ámbito y segregación para cada permiso.
- [ ] Aprobar formalmente la distribución y configurar asignaciones explícitas sin autoasignación.
- [ ] Implementar servicio de delegación/evaluación efectiva, RLS/grants y pruebas con rol runtime.

El avance es documental. No hay DDL, backend, API ni permisos efectivos configurados.


### Clasificación técnica del catálogo de permisos — 18 de diciembre de 2026

- [x] Clasificar 202 códigos concretos: especialidad, delegabilidad, ámbito `tenant`/`branch`/`self`/`contextual`/`platform` y control de segregación.
- [x] Separar permisos de plataforma y limitar recursos propios al sujeto autenticado.
- [x] Definir controles acumulativos para informes, columnas sensibles, archivos, operaciones compensatorias y aprobaciones.
- [ ] Conciliar la matriz con el diccionario físico de identidad/gobierno y cerrar representación de reportes parametrizados.
- [ ] Aprobar políticas versionadas de segregación y umbrales por operación.
- [ ] Materializar catálogo/flags, delegación y evaluación efectiva; completar RLS/grants y pruebas anti-escalamiento.

La clasificación es documental. No se creó DDL, seed, función ni autorización ejecutable.


### Conciliación de permisos con el modelo físico — 18 de diciembre de 2026

- [x] Verificar que `permissions` es catálogo global con código único y `role_permissions` proyección tenant-scoped.
- [x] Documentar restricciones para bloquear permisos `platform` y permisos no delegables en roles comerciales ordinarios.
- [x] Separar la autoridad de gobierno del Propietario (derivada de titularidad) de los permisos comerciales del rol reservado `titular_operativo`.
- [x] Incorporar requisitos de ámbito y metadatos al diccionario físico y al inventario RLS, sin agregar entidades.
- [ ] Cotejar si los campos propuestos ya existen en el diccionario completo; cerrar tipos, checks, índices y mecanismo de protección del rol reservado.
- [ ] Diseñar DDL y predicados RLS/grants; ejecutar pruebas PostgreSQL de delegación, roles múltiples, aislamiento y autoelevación.

Esta conciliación sigue siendo documental. No se creó ni modificó DDL, SQL, backend o autorización desplegada.


## Conciliación física del catálogo de permisos — completada documentalmente

- [x] Cotejar el diccionario existente: evitar duplicar `description`, `is_active` y `created_at`; mantener `is_sensitive` separado de `is_special`.
- [x] Definir metadatos adicionales del catálogo: `catalog_scope`, `is_special`, `is_delegable`, `scope_type`, `segregation_policy` y `updated_at`.
- [x] Elegir catálogo global único con separación `tenant/platform` y FK compuesta que impide asociar permisos de plataforma desde `role_permissions`.
- [x] Definir mecanismo documental de rol reservado mediante `system_role_key` y origen controlado de asignación/concesión.
- [x] Especificar el registro versionado de políticas y asignar clase mínima a los 202 permisos.
- [ ] Definir umbrales por operación/moneda/unidad y cerrar las reglas de aprobación por dominio.
- [ ] Cerrar representación de permisos parametrizados de informes sin comodines.
- [ ] Completar constraints, índices, triggers, grants y predicados RLS; luego generar DDL y ejecutar pruebas PostgreSQL.

Detalle: [Conciliación física del catálogo de permisos](CONCILIACION_FISICA_CATALOGO_PERMISOS.md). La etapa sigue siendo documental: no hay DDL, backend ni autorización desplegada.


## Políticas versionadas de segregación — especificación documental completada

- [x] Separar la clasificación global del permiso, la política efectiva versionada del comercio y la aprobación de una operación concreta.
- [x] Definir catálogo cerrado de clases de control y reglas de endurecimiento: un comercio nunca puede debilitar el mínimo de plataforma.
- [x] Especificar raíz tenant, versiones inmutables, reglas por permiso, vigencias, aprobación, hash de contenido y auditoría.
- [x] Definir evaluación de umbrales, moneda/unidad, actor distinto, invalidación por cambios, expiración, idempotencia y fail-closed.
- [x] Separar las políticas de segregación de las políticas de escalamiento de alertas.
- [x] Conciliar los 202 permisos y asignar su clase mínima en `docs/MATRIZ_SEGREGACION_POR_PERMISO.md` (propuesta documental; faltan reglas de dominio, umbrales y aprobación formal).
- [ ] Aprobar umbrales iniciales por operación, moneda y unidad.
- [ ] Cerrar persistencia de aprobaciones por dominio y el caso de comercios unipersonales.
- [ ] Incorporar entidades al inventario físico, cerrar constraints/RLS/grants y luego generar DDL y pruebas PostgreSQL.

Detalle: [Registro versionado de políticas de segregación](REGISTRO_VERSIONADO_POLITICAS_SEGREGACION.md). Especificación documental; no hay tablas, motor de aprobación ni SQL desplegados.


### Matriz explícita de segregación por permiso — 18 de diciembre de 2026
- [x] Cotejar los 202 códigos canónicos, sin faltantes, adicionales ni duplicados, y asignar clase mínima de control.
- [x] Reservar `second_actor_always` y `two_approvers` sin asignación actual cuando no existe fundamento para imponerlos universalmente.
- [ ] Definir disparadores/umbrales por operación, moneda y unidad; persistencia de aprobaciones por dominio y excepción unipersonal.
Detalle: `docs/MATRIZ_SEGREGACION_POR_PERMISO.md`. Avance documental; no hay motor ni autorización implementados.


### Disparadores y persistencia de aprobaciones — 18 de diciembre de 2026
- [x] Definir disparadores tipados y reglas por dominio para ventas/crédito, compras/pagos, caja/fondos, inventario/costos, Club, seguridad/datos, restauraciones, importaciones/sincronización y notificaciones.
- [x] Definir persistencia de aprobación en el expediente tipado de cada dominio, sin tabla universal con referencia polimórfica como única integridad.
- [x] Resolver el caso unipersonal: endurecimiento de política permitido con diff verificado y auditoría; operaciones que requieren segundo actor quedan bloqueadas si no existe otro actor elegible.
- [ ] Aprobar umbrales monetarios/cantidades/volúmenes, monedas/unidades y ventanas anti-fraccionamiento por operación.
- [ ] Cotejar campo por campo las aprobaciones ya existentes con el contrato lógico y cerrar FK/constraints/índices/triggers/RLS y pruebas PostgreSQL.
Detalle: `docs/MATRIZ_DISPARADORES_APROBACIONES_POR_OPERACION.md`. La especificación es documental; no hay motor de aprobación implementado.


### Cotejo físico de campos de aprobación — 18 de diciembre de 2026
- [x] Revisar los campos de solicitante, aprobador, ejecutor, fechas, motivos e idempotencia ya definidos en ventas/créditos, compras/proveedores, caja/fondos, inventario, costos, Club, informes y notificaciones.
- [x] Definir un contrato mínimo común de evidencia: versión de política, regla, hash canónico, vencimiento y consumo, con FK tenant-safe.
- [x] Reutilizar expedientes existentes y evitar tabla universal polimórfica; separar aprobador de ejecutor/confirmador.
- [x] Definir los anclajes tipados de cancelación integral de venta confirmada y reversión total/parcial de pago a proveedor; ocho entidades documentadas, sin DDL.
- [x] Cotejar FK concretas de inventario, costos, cobros/créditos, pagos/aplicaciones de proveedor, caja/fondos y Club; incorporar dos detalles fuente tipados para renglones y reintegros.
- [x] Incorporar permisos específicos al catálogo/clasificación (202 códigos conciliados) y cerrar evidencia autoritativa de entrega/retirada antes del DDL.
- [ ] Cotejar nombres/claves definitivas de report_exports, notification_deliveries, restauraciones e import jobs; cerrar constraints/FK/índices/RLS y pruebas.
Detalle: `docs/COTEJO_FISICO_CAMPOS_APROBACION_POR_DOMINIO.md` y `docs/CONTRATOS_TIPADOS_REVERSOS_VENTA_Y_PAGO_PROVEEDOR.md`. Sigue pendiente DDL e implementación.


### Anclajes tipados de reversión — 18 de diciembre de 2026
- [x] Definir cancelación integral de venta confirmada separada de devolución, con `sale_reversals` y `receivable_adjustments`.
- [x] Definir reversión total/parcial de pago a proveedor, con `supplier_payment_reversals` y `supplier_payment_reversal_components`.
- [x] Especificar compensación de inventario/costo, obligaciones, aplicaciones, créditos, caja/fondos y Club; aprobación, hash, consumo, idempotencia, índices y RLS.
- [x] Conciliar matriz maestra e inventario físico: 201 entidades.
- [x] Cotejar FK exactas con los ledgers de inventario, costo, cobros/créditos, pagos/proveedor, caja/fondos y Club; incorporar detalles fuente para los movimientos por renglón y reintegros.
- [x] Incorporar permisos específicos al catálogo y clasificación (202 códigos); cerrar evidencia autoritativa de entrega/retirada de ventas.
- [ ] Completar DDL, RLS ejecutable, servicios transaccionales y pruebas de concurrencia/rollback.

Detalle: [Contratos tipados de cancelación y reversión](CONTRATOS_TIPADOS_REVERSOS_VENTA_Y_PAGO_PROVEEDOR.md). Especificación documental; no hay tablas ni funciones implementadas.


### Cotejo de relaciones físicas de reversión y cobros iniciales — 18 de diciembre de 2026
- [x] Anclar movimiento de inventario y evento de costo al detalle `sale_reversal_items`, con FK al hecho original y al detalle compensatorio.
- [x] Incorporar `sale_payment_components` para cobros iniciales de ventas mostrador sin cliente y nominativas, con fuentes tipadas a caja/fondos y aplicaciones cuando corresponda.
- [x] Definir evidencia autoritativa de entrega/retiro para ventas directas (`sale_fulfillment_events`) y pedidos web (`order_deliveries` + `delivery_sales`); sin evidencia la cancelación queda bloqueada.
- [x] Anclar aplicaciones compensatorias de clientes/proveedores mediante tipo de aplicación, referencia al asiento original y expediente de reversión.
- [x] Anclar crédito de cliente/proveedor mediante FK fuente tipada y signo derivado del tipo de evento.
- [x] Anclar reintegros de cliente y proveedor a caja/fondos mediante detalles de componente, sin FK inversa y con exclusividad entre ambos ledgers.
- [x] Anclar reversión de puntos al asiento `sale_earn` original en el ledger del Club.
- [x] Conciliar matriz de FK, matriz maestra e inventario RLS: 201 entidades, nombres idénticos.
- [x] Incorporar `sales.cancel.approve` y `supplier_payments.reverse.approve` al catálogo y clasificación de segregación; 202 códigos, sin asignarlos por defecto a plantillas.
- [x] Cerrar evidencia autoritativa de entrega/retirada de ventas y su relación tipada con los documentos.
- [ ] Completar pruebas de integridad y estados de cumplimiento, incluidas entregas parciales y ventas directas sin evidencia.
- [x] Definir evidencia autoritativa de entrega/retirada y sus relaciones con ventas antes de permitir cancelación física.
- [ ] Generar DDL, RLS SQL, servicios transaccionales y pruebas PostgreSQL después de cerrar los bloqueantes.

Detalle: `docs/MATRIZ_RELACIONES_CLAVES_FORANEAS_RESTRICCIONES.md` §13 y `docs/CONTRATOS_TIPADOS_REVERSOS_VENTA_Y_PAGO_PROVEEDOR.md` §7. Avance documental, no implementación.

- [ ] Completar pruebas de conciliación de pagos iniciales vs. aplicaciones y movimientos de caja/fondos, incluidas ventas sin cliente y reintegros parciales.

### Auditoría integral pre-DDL — 18 de diciembre de 2026
- [x] Conciliar 201 entidades únicas entre matriz maestra e inventario RLS, sin diferencias.
- [x] Normalizar la matriz maestra: quitar alias duplicado de `subscription_plans` y ubicar `functional_currency_code` como campo de `business_settings`.
- [x] Conciliar 202 permisos únicos entre catálogo, matriz técnica y matriz de segregación.
- [x] Corregir el destino de reversos de pagos a proveedor: reintegro en dinero, crédito para futuras compras o pago no liquidado.
- [x] Corregir la regla de cantidades de eventos de entrega/no entrega para preservar historial append-only sin bloquear entregas posteriores.
- [x] Separar cancelación integral pre-entrega de devolución de mercadería entregada.
- [ ] Convertir el modelo documental en DDL, RLS SQL, servicios transaccionales y pruebas PostgreSQL; no iniciar hasta aprobar el diseño técnico y los pendientes de §5 del informe.

Detalle: [Auditoría integral pre-DDL](AUDITORIA_INTEGRAL_PRE_DDL_2026-12-18.md). Esta etapa fue documental; no hay migraciones ni backend implementados.

## Plan de generación de migraciones PostgreSQL — 18 de diciembre de 2026

- [x] Definir estrategia de migraciones versionadas, checksum, lock de despliegue, inmutabilidad y manifiesto de trazabilidad.
- [x] Definir principios de tenant safety, separación de privilegios, RLS fail-closed, append-only, atomicidad e idempotencia.
- [x] Ordenar los dominios por dependencias en lotes M00–M15, incluyendo identidad, permisos, catálogo, inventario, compras, ventas, caja/fondos, reversos, Club, pedidos, archivos, auditoría, SaaS y sincronización.
- [x] Establecer controles estructurales, de seguridad, concurrencia, recuperación y pruebas mínimas por lote.
- [x] Identificar bloqueantes previos al primer DDL: alcance v1, umbrales, permisos parametrizados de informes, proveedor de identidad, cadenas documentales, transferencias caja/fondos, invariantes agregadas del Club e inventario, decisiones SaaS/infraestructura, RLS ejecutable y cierre columna por columna.
- [ ] Cerrar o diferir formalmente los bloqueantes, aprobar alcance v1 y aprobar entorno PostgreSQL, esquemas, roles y extensiones.
- [ ] Crear rama de trabajo y Pull Request para el esqueleto de migraciones y entorno de pruebas.
- [ ] Implementar y validar cada lote con pruebas de instalación limpia, actualización, aislamiento, concurrencia, idempotencia, rollback y recuperación.

Detalle: [Plan de generación de migraciones PostgreSQL](PLAN_GENERACION_MIGRACIONES_POSTGRESQL.md). El plan está documentado; **no se generaron migraciones SQL ni se crearon tablas**. NaturalGestion continúa en Etapa 2 hasta cerrar los bloqueantes y aprobar el inicio de DDL.

## Matriz inicial de índices de soporte FK — 18 de diciembre de 2026

- [x] Desglosar por tabla hija las relaciones FK de compras, recepciones, devoluciones, pagos, crédito, inventario, transferencias, costos, caja y fondos.
- [x] Separar índices mínimos de soporte FK de índices operativos de búsqueda/ordenación.
- [x] Identificar cuándo un índice existente cubre una FK por prefijo y cuándo un índice parcial puede cumplir la unicidad de fuente.
- [x] Marcar explícitamente los casos en que faltan tuplas completas en el diccionario, sin inventar columnas.
- [ ] Cotejar cada tupla y predicado contra las definiciones completas de FK; emitir manifiesto final de índices.
- [ ] Validar consultas representativas con EXPLAIN (ANALYZE, BUFFERS) y fixtures de volumen realista.

Detalle: [Matriz de índices de soporte FK — compras, inventario, costos y fondos](MATRIZ_INDICES_SOPORTE_FK_COMPRAS_INVENTARIO_COSTOS_FONDOS_2026-12-18.md). Esta matriz es una primera especificación documental, no DDL ni índices creados.

## Auditoría de claves candidatas, FK compuestas e índices — 18 de diciembre de 2026

- [x] Cotejar claves candidatas y relaciones compuestas de compras/proveedores con inventario, costos y caja/fondos.
- [x] Detectar y documentar la clave candidata faltante de `supplier_payments` y la clave exacta de pertenencia de `purchase_return_items` requerida por el ledger de crédito.
- [x] Precisar que la moneda del componente de pago y la coincidencia sucursal/producto de fuentes inventario/costo requieren FK compuesta completa o trigger diferible.
- [x] Confirmar la dirección unidireccional de los ledgers de caja/fondos y la ausencia de doble salida por aplicación o reversión.
- [ ] Completar el inventario exhaustivo de índices del lado hijo para todas las FK de los dominios y validar planes con EXPLAIN.
- [ ] Implementar claves, FK, índices, triggers/servicios transaccionales y ejecutar pruebas PostgreSQL de concurrencia, rollback y RLS.

Detalle: [Auditoría de claves candidatas, FK compuestas e índices](AUDITORIA_CLAVES_CANDIDATAS_FK_E_INDICES_COMPRAS_2026-12-18.md). El cierre es documental; no se creó DDL ni backend y el plan M06 sigue bloqueado.

## Auditoría de pendientes reales de diccionarios físicos — 18 de diciembre de 2026

- [x] Diferenciar decisiones cerradas de pendientes verdaderos, sin repetir la conciliación ya realizada de 201 entidades y 202 permisos.
- [x] Corregir la nota histórica de Club §20.13: la fórmula de acumulación está cerrada en §21.
- [x] Marcar como cerrada la semántica de venta mostrador sin cliente conforme a §33 del diccionario de ventas.
- [x] Registrar pendientes reales por dominio y transversales en [AUDITORIA_PENDIENTES_REALES_DICCIONARIOS_FISICOS_2026-12-18.md](AUDITORIA_PENDIENTES_REALES_DICCIONARIOS_FISICOS_2026-12-18.md).
- [ ] Completar la matriz de cobertura columna por columna de las 201 entidades.
- [ ] Cerrar cada tupla FK hija→padre y clave candidata, con tenant/sucursal y nulabilidad.
- [ ] Cerrar matriz de invariantes agregadas y mecanismo de implementación (CHECK, UNIQUE, trigger diferible, lock o servicio).
- [ ] Conciliar proyecciones/ledgers y contratos outbox entre dominios.
- [ ] Convertir perfiles RLS documentales a políticas SQL y pruebas con rol runtime.
- [ ] Ejecutar pruebas PostgreSQL de concurrencia, idempotencia, aprobación, reversión y recuperación.

La conciliación de conteos no equivale a una auditoría de columnas. No repetirla como si fuera el trabajo pendiente. No se generó SQL ni se implementó backend.

### Lote 1 — cobertura de columnas de identidad y tenancy

- [x] Cotejar diccionario core, diccionario de gobierno, matriz maestra, matriz relacional e inventario RLS.
- [x] Corregir la ubicación contradictoria de la moneda funcional: no es columna de `businesses`; la matriz la sitúa en `business_settings`.
- [x] Corregir PK de `membership_branch_scopes` en la matriz maestra para incluir `business_id`.
- [x] Alinear la descripción de `permissions` con el catálogo global discriminado por `catalog_scope`.
- [x] Formalizar la FK compuesta que demuestra la coincidencia entre usuario titular y membresía.
- [x] Actualizar onboarding para registrar el período de titularidad ya especificado.
- [ ] Completar el diccionario físico de `business_settings` y `branch_settings`.
- [ ] Integrar en tablas principales las columnas de metadatos y orígenes de concesión/proyección del catálogo de permisos.
- [ ] Resolver identidad externa issuer+subject, actores tipados de recuperación e idempotencia de notificaciones/transferencias.
- [ ] Cerrar invariantes transaccionales de alcance y continuidad de titularidad; después, probarlas con PostgreSQL.

Evidencia: [AUDITORIA_COBERTURA_COLUMNAS_IDENTIDAD_2026-12-18.md](AUDITORIA_COBERTURA_COLUMNAS_IDENTIDAD_2026-12-18.md). El lote no declara cerradas las 201 entidades ni habilita DDL.

### Lote 2 — cobertura de columnas de catálogo, unidades, precios y costos

- [x] Verificar presencia de las 20 entidades del dominio en matriz maestra, inventario RLS y diccionario físico.
- [x] Corregir índice único de categorías raíz para no incluir `parent_id NULL` en la clave.
- [x] Precisar exclusión temporal de conversiones y versiones publicadas de listas.
- [x] Incorporar FK compuesta de `product_branch_cost_state.last_cost_event_id` a su evento del mismo tenant/sucursal/producto.
- [x] Documentar FK de moneda global y validación transaccional contra moneda funcional al publicar precios.
- [x] Registrar la FK pendiente de imagen de producto a archivo tenant-safe, condicionada al cierre del diccionario de archivos.
- [~] Cerrar catálogo/escala de moneda y configuración `business_settings`: ficha preliminar creada; faltan fuente autoritativa, PK, FK explícita y cierre de cambio de moneda funcional.
- [ ] Cerrar diccionario de archivos y FK propietaria de imagen.
- [ ] Resolver fórmula de precio sugerido, recargos, redondeo y selección de múltiples listas.
- [ ] Cerrar moneda snapshot y constraints agregadas de eventos/capas de costo.
- [ ] Ejecutar pruebas de índices, exclusiones, concurrencia, costeo y RLS.

Evidencia: [AUDITORIA_COBERTURA_COLUMNAS_CATALOGO_PRECIOS_COSTOS_2026-12-18.md](AUDITORIA_COBERTURA_COLUMNAS_CATALOGO_PRECIOS_COSTOS_2026-12-18.md). Cobertura nominal 20/20; cierre físico y pruebas aún parciales. No se generó SQL ni se implementó backend.

### Lote 3 — cobertura de columnas de inventario, conteos, reservas y transferencias

- [x] Cotejar las 19 entidades del dominio entre matriz maestra, diccionarios físicos e inventario RLS.
- [x] Incorporar la FK compuesta de `inventory_balances.last_movement_id` al ledger de movimientos.
- [x] Cerrar clave candidata de movimientos y sucursal/producto en renglones de ajuste.
- [x] Completar evidencia versionada de aprobación en ajustes y transferencias.
- [x] Precisar claves candidatas duales de origen/destino y claves tenant/sucursal/producto/unidad de despachos y recepciones.
- [x] Separar el hecho inmutable de discrepancia de su ledger append-only de resoluciones.
- [x] Alinear la unicidad de reservas con el renglón de pedido y el acceso RLS por sucursal de transferencia.
- [ ] Completar diccionario físico columna por columna de `stock_transfer_charges` y `stock_transfer_charge_allocations`.
- [ ] Cerrar catálogos de motivos, condiciones, discrepancias y resoluciones.
- [ ] Definir política operativa de congelamiento/corte de conteos y esquema versionado de alcance.
- [ ] Cerrar constraints agregadas de tránsito, recepciones parciales y resoluciones.
- [ ] Completar FK de recepción/venta/devolución/producción y atomicidad con costos.
- [ ] Definir retención/particionado, reconstrucción y pruebas de concurrencia/RLS.

Evidencia: [AUDITORIA_COBERTURA_COLUMNAS_INVENTARIO_TRANSFERENCIAS_2026-12-18.md](AUDITORIA_COBERTURA_COLUMNAS_INVENTARIO_TRANSFERENCIAS_2026-12-18.md). Cobertura nominal del lote 19/19. El inventario global de matriz maestra e inventario RLS queda actualizado en 202 entidades. Siguen pendientes el cierre de constraints y las pruebas. No se generó SQL ni se implementó backend.


### Lote 4 — cobertura física de compras, proveedores, recepciones, devoluciones y pagos

- [x] Cotejar las 18 entidades nominales entre matriz maestra, inventario físico/RLS, matriz de relaciones y diccionario.
- [x] Corregir el índice que referenciaba `resolution_status` inexistente; el estado de las discrepancias se deriva del ledger de eventos.
- [x] Completar `approved_at` y evidencia versionada en eventos de resolución y cierres de cantidades.
- [x] Incorporar aprobador, fecha y evidencia versionada en devoluciones a proveedor y pagos; distinguir aprobador de ejecutor/confirmador.
- [x] Precisar la política RLS documental para sucursal receptora, sucursal pagadora, cuenta corriente consolidada, aplicaciones intersucursal, crédito de proveedor y reversión.
- [x] Documentar la auditoría de cobertura nominal y los contratos relacionales ya definidos.
- [x] Formalizar ecuaciones de acumulados, locks, conciliación de pagos/reversiones y límite agregado de capitalización en `docs/CONTRATOS_INTEGRIDAD_AGREGADA_COMPRAS_PAGOS_COSTOS.md`.
- [x] Corregir la ambigüedad que prohibía distribuir un gasto entre varias recepciones por una posible UNIQUE simple sobre `expense_id`; el límite es agregado y transaccional.
- [ ] Cerrar catálogo de tipos de documento de compra y efecto financiero; decidir si v1 incluye pedido de compra separado.
- [ ] Cerrar motivos/resoluciones de diferencias y tratamiento de mercadería dañada/rechazada en sucursal.
- [ ] Aprobar valuación de devoluciones a proveedor, gastos elegibles, momento y método de capitalización/prorrateo.
- [ ] Definir fuente externa tipada para costos de adquisición cuando no exista `expense_id`; no usar FK polimórfica.
- [ ] Implementar FK/índices/constraints locales y triggers diferibles o servicios transaccionales con locks para recepciones, cierres, devoluciones, pagos mixtos, aplicaciones, créditos, reversos y asignaciones de costos.
- [ ] Completar correspondencia de componentes con caja/fondos, índices de soporte y reconstrucción/conciliación de proyecciones.
- [ ] Ejecutar pruebas de concurrencia, idempotencia, rollback, RLS y permisos consolidados con PostgreSQL real.

Evidencia: [AUDITORIA_COBERTURA_COMPRAS_PROVEEDORES_RECEPCIONES_PAGOS_2026-12-18.md](AUDITORIA_COBERTURA_COMPRAS_PROVEEDORES_RECEPCIONES_PAGOS_2026-12-18.md) y [CONTRATOS_INTEGRIDAD_AGREGADA_COMPRAS_PAGOS_COSTOS.md](CONTRATOS_INTEGRIDAD_AGREGADA_COMPRAS_PAGOS_COSTOS.md). Cobertura nominal 18/18; el total global permanece en 202 entidades. El lote queda revisado documentalmente, no habilitado para DDL ni implementación.

### Cotejo de tuplas FK e índices (18/12/2026)

- [x] Separar tuplas FK explícitas de relaciones descritas en forma abreviada.
- [ ] Completar columnas hijas/padre, orden, nullability y CHECK/XOR de todas las FK auditadas.
- [ ] Derivar el manifiesto final de índices de soporte desde las FK completas.
- [ ] Validar creación de constraints, planes EXPLAIN, concurrencia, rollback y RLS en PostgreSQL.

El cotejo documental no habilita M06 ni genera DDL.

### FK explícitas de compras y recepciones (18/12/2026)

- [x] Enumerar tuplas hija → padre para compra, renglones, recepción, detalles, diferencias, eventos, cierres y devoluciones en el diccionario físico.
- [x] Derivar los prefijos candidatos de índices hijos de esas relaciones.
- [x] Cotejar claves candidatas de producto, unidad, presentación y membresía con sus diccionarios maestros; corregir el orden de la FK de presentación.
- [x] Definir como ruta primaria la FK directa de diferencias al detalle de recepción, sin duplicar la referencia al renglón como FK.
- [x] Declarar UNIQUE (business_id,branch_id,id) en recepciones y diferencias; imponer por FK la igualdad de sucursal recepción/diferencia/evento.
- [x] Eliminar purchase_item_id redundante de diferencias y derivar renglón/producto desde el detalle recibido.
- [ ] Cerrar la cadena a movimientos de inventario/costo y derivar el manifiesto final de índices.
- [ ] Probar constraints, índices, concurrencia y RLS en PostgreSQL.

El apartado documental no equivale a constraints desplegadas ni habilita M06.



### Cadena recepción/devolución, inventario y costos — 18/12/2026

- [x] Inspeccionar campos fuente tipados existentes en movimientos y eventos de costo.
- [x] Definir relación unidireccional ledger → detalle fuente y evento de costo → movimiento, sin referencias circulares.
- [x] Definir trigger diferible para validar sucursal, producto, unidad base, signo, cantidad y existencia coordinada de movimiento/evento.
- [x] Identificar claves candidatas padre e índices hijos requeridos.
- [ ] Incorporar y cotejar las tuplas exactas en DDL/migraciones.
- [ ] Implementar trigger diferible, locks e idempotencia transaccional.
- [ ] Ejecutar pruebas PostgreSQL de integridad, concurrencia, rollback, RLS y EXPLAIN.

Especificación: [Cierre documental de la cadena recepción/devolución → inventario → costos](CIERRE_CADENA_RECEPCIONES_DEVOLUCIONES_INVENTARIO_COSTOS_2026-12-18.md). El avance es documental y no habilita M06.



### Manifiesto FK/índices de recepción, devolución e inventario — 18/12/2026

- [x] Enumerar las cinco FK exactas y sus tuplas hija/padre.
- [x] Derivar cuatro índices UNIQUE parciales por fuente y un índice no único para la FK del evento al movimiento, con orden y predicado exactos.
- [x] Corregir la validación de unidad: product_cost_events no tiene base_unit_id; se deriva de products.base_unit_id.
- [ ] Generar DDL/migraciones y comprobar claves candidatas, FK e índices en PostgreSQL.
- [ ] Implementar y probar constraint trigger diferible, RLS, rollback, concurrencia y EXPLAIN.

Manifiesto: [MANIFIESTO_FK_INDICES_CADENA_RECEPCIONES_DEVOLUCIONES_INVENTARIO_COSTOS_2026-12-18.md](MANIFIESTO_FK_INDICES_CADENA_RECEPCIONES_DEVOLUCIONES_INVENTARIO_COSTOS_2026-12-18.md). M06 sigue bloqueado.


### Diseño del constraint trigger diferible — 18/12/2026

- [x] Documentar eventos INSERT/UPDATE/DELETE, resolución OLD/NEW y validación final al COMMIT.
- [x] Separar validación diferida de serialización concurrente; definir locks previos, orden determinístico, append-only y guardas de mutabilidad.
- [x] Especificar compensaciones y 32 pruebas transaccionales, de concurrencia, rollback, RLS e índices.
- [x] Cerrar política de productos no inventariables, estados de devolución y claves exactas de bloqueo de proyecciones; la valuación monetaria de devoluciones queda como decisión contable independiente.
- [ ] Generar DDL, implementar funciones/guardas/constraint triggers y ejecutar pruebas PostgreSQL con dos sesiones.
- [ ] Validar RLS, rollback, idempotencia, EXPLAIN y criterios de rendimiento antes de habilitar M06.

Diseño: [DISENO_CONSTRAINT_TRIGGER_DIFERIBLE_CADENA_RECEPCIONES_DEVOLUCIONES_INVENTARIO_COSTOS_2026-12-18.md](DISENO_CONSTRAINT_TRIGGER_DIFERIBLE_CADENA_RECEPCIONES_DEVOLUCIONES_INVENTARIO_COSTOS_2026-12-18.md). Avance exclusivamente documental; M06 permanece bloqueado.


### Cierre de dependencias del trigger diferible — 18/12/2026

- [x] Definir tratamiento de productos tracks_stock=false: conservar recepción/snapshot sin movimiento, evento de costo ni proyecciones de inventario; excluir devolución física v1.
- [x] Fijar catálogo y semántica de purchase_returns: draft, dispatched y cancelled; despacho irreversible con actor/fecha y aprobación previa condicional.
- [x] Fijar claves de lock: inventory_balances (business_id,branch_id,product_id) y product_branch_cost_state (business_id,branch_id,product_id), con bloqueo previo de products y orden global estable.
- [ ] Aprobar política monetaria de valuación de devoluciones inventariables; no se deduce del trigger de integridad física.
- [ ] Generar DDL y ejecutar pruebas PostgreSQL, RLS, rollback, concurrencia, idempotencia y EXPLAIN. M06 permanece bloqueado.

Detalle: DISENO_CONSTRAINT_TRIGGER_DIFERIBLE_CADENA_RECEPCIONES_DEVOLUCIONES_INVENTARIO_COSTOS_2026-12-18.md.

### Algoritmo de la función PL/pgSQL del trigger diferible — 18/12/2026

- [x] Desarrollar el algoritmo de resolución OLD/NEW, conjunto tenant-safe de fuentes, fan-out de cabeceras/productos y validación bilateral recepción/devolución.
- [x] Especificar tratamiento de borrados temporales, estado final, ramas no inventariables y límites de la validación diferida.
- [ ] Cotejar los nombres definitivos del campo/estado de recepción confirmada y del snapshot monetario del evento antes de escribir SQL.
- [ ] Traducir el algoritmo y las 32 pruebas documentadas a función/guardas/constraint triggers y pruebas PostgreSQL reales.
- [ ] Validar RLS, rollback, concurrencia en dos sesiones, EXPLAIN y umbrales de rendimiento. M06 permanece bloqueado.

Especificación: [ALGORITMO_FUNCION_PLPGSQL_CONSTRAINT_TRIGGER_RECEPCIONES_DEVOLUCIONES_2026-12-18.md](ALGORITMO_FUNCION_PLPGSQL_CONSTRAINT_TRIGGER_RECEPCIONES_DEVOLUCIONES_2026-12-18.md). Avance exclusivamente documental; no se generó SQL ni se implementó backend.


### Especificación de migración FK/trigger — 18/12/2026

- [x] Cotejar estado y metadatos de recepción confirmada contra el diccionario físico.
- [x] Cotejar `unit_cost_base_snapshot` del detalle y `unit_cost` del evento, ambos NUMERIC(20,6), con comparación decimal exacta.
- [x] Especificar orden de migración de claves candidatas, FK, índices parciales, CHECK/XOR, guardas y constraint triggers.
- [x] Documentar pruebas de integridad, idempotencia, rollback, concurrencia, RLS y verificación de catálogos.
- [ ] Definir la ecuación de `value_delta` antes de imponer validación monetaria del importe.
- [ ] Definir privilegios/RLS y contexto de ejecución de la función sin elevar permisos.
- [ ] Resolver fórmula monetaria de devolución inventariable y umbrales EXPLAIN/rendimiento.
- [ ] Generar SQL y ejecutar pruebas PostgreSQL reales; M06 permanece bloqueado.

Especificación: [ESPECIFICACION_MIGRACION_FK_TRIGGER_RECEPCIONES_DEVOLUCIONES_2026-12-18.md](ESPECIFICACION_MIGRACION_FK_TRIGGER_RECEPCIONES_DEVOLUCIONES_2026-12-18.md). No se generó DDL ni se aplicaron cambios a la base.


### Seguridad del constraint trigger de recepciones/devoluciones — 18/12/2026

Se cerró documentalmente el modelo objetivo de ejecución: función SECURITY DEFINER de solo lectura, propietaria de un rol técnico NOLOGIN sin BYPASSRLS ni propiedad de tablas, con SELECT limitado y política RLS tenant-only en las siete tablas de validación. La lectura transversal interna no amplía el alcance de sucursal del runtime. Se mantienen pendientes la definición física del rol, políticas/grants SQL, ACL, pruebas PostgreSQL y revisión independiente. No hay implementación y M06 permanece bloqueado. Ver `docs/CONTRATO_SEGURIDAD_FUNCION_TRIGGER_INTEGRIDAD_RECEPCIONES_DEVOLUCIONES_2026-12-18.md`.

### Harness sintético de RLS y constraint trigger — 18/12/2026

Se incorporó `tests/postgresql/rls_integrity_harness/` para probar en una base descartable el patrón de roles NOLOGIN, RLS/FORCE RLS, políticas permisivas/restrictivas, lectura tenant-wide del validador, aislamiento por sucursal del runtime, denegación DML y rechazo diferido. La fixture es sintética, no está ejecutada y no constituye prueba de las tablas físicas.

Se añadió además una demostración de que las GUC personalizadas pueden ser suplantadas por un rol con SQL arbitrario. El contexto GUC presupone conexión exclusiva de la API autenticada y ausencia de SQL arbitrario/inyección. Si se requiere resistencia a runtime comprometido, debe rediseñarse el mecanismo de contexto antes del DDL. M06 permanece bloqueado.


### Plan de adaptación del harness a las siete tablas físicas — 18/12/2026

- [x] Cotejar el contrato de seguridad, matriz RLS, algoritmo, diseño del trigger y especificación pre-SQL.
- [x] Definir matriz de cobertura para las siete tablas, roles y privilegios del validador.
- [x] Desglosar pruebas de aislamiento runtime, lectura tenant-wide interna, ACL, search_path, contexto inválido y rollback.
- [ ] Construir fixture PostgreSQL descartable con las siete tablas y definiciones físicas completas.
- [ ] Ejecutar pruebas de RLS/ACL/trigger en la versión PostgreSQL objetivo y conservar resultados verificables.
- [ ] Ejecutar T01–T32, concurrencia de dos sesiones, EXPLAIN y revisión independiente.

Detalle: [Plan de adaptación del harness a las siete tablas físicas](PLAN_ADAPTACION_HARNESS_FISICO_RLS_RECEPCIONES_DEVOLUCIONES_2026-12-18.md). El nuevo documento es un plan de pruebas pre-DDL; no se ejecutó PostgreSQL, no se generó SQL productivo y M06 continúa bloqueado.


### Preflight de completitud física de la fixture RLS — 18/12/2026

- [x] Revisar los diccionarios físicos de compras/recepciones, inventario y costos, inventario RLS, matriz de políticas y relaciones FK.
- [x] Determinar que la documentación disponible aún no constituye siete definiciones SQL completas y uniformes.
- [x] Enumerar cierres de columnas, constraints, índices, triggers, políticas RLS, ACL y dependencias antes de generar la fixture.
- [ ] Consolidar manifiesto columna por columna y constraint por constraint, con estado y fuente documental.
- [ ] Resolver discrepancias y completar definiciones canónicas en los diccionarios.
- [ ] Construir fixture fiel en PostgreSQL descartable y ejecutar pruebas con evidencia reproducible.

Dictamen: [Preflight de completitud física para la fixture RLS de siete tablas](PREFLIGHT_COMPLETITUD_FISICA_FIXTURE_RLS_7_TABLAS_2026-12-18.md). No se generó SQL ni se ejecutó PostgreSQL; M06 permanece bloqueado.


### Manifiesto de columnas y constraints de las siete tablas — 18/12/2026

- [x] Transcribir el inventario de columnas y tipos publicados para products, purchase_receipts, purchase_receipt_items, purchase_returns, purchase_return_items, inventory_movements y product_cost_events.
- [x] Separar claves candidatas, FK exactas, CHECK/XOR, índices hijos y reglas de dominio según su grado de cierre documental.
- [x] Identificar brechas por tabla en FK completas, índices de soporte, expresiones CHECK/XOR, defaults/acciones referenciales y RLS SQL/ACL.
- [ ] Completar todas las tuplas FK de cada tabla, incluidas sucursal, producto, unidad, membresía, dispositivo, política y reversión.
- [ ] Completar índices hijos de todas las FK y expresiones CHECK/XOR exhaustivas de los ledgers.
- [ ] Cerrar predicados RLS SQL y ACL del rol validador/función SECURITY DEFINER.
- [ ] Resolver decisiones monetarias pendientes y dependencias de catálogo.
- [ ] Construir fixture física completa y ejecutar pruebas en PostgreSQL descartable.

Manifiesto: [Columnas, claves y brechas RLS de siete tablas](MANIFIESTO_COLUMNAS_CONSTRAINTS_7_TABLAS_RLS_2026-12-18.md). Este avance es documental; no hay fixture física ni ejecución PostgreSQL. M06 permanece bloqueado.


### Cotejo residual de FK e índices de las siete tablas — 18/12/2026

- [x] Contrastar los siete diccionarios/tablas con la matriz relacional, matriz de índices y manifiesto específico de recepciones/devoluciones.
- [x] Enumerar por tabla las FK explícitas, relaciones solo descritas y dependencias sin tupla física completa.
- [x] Identificar los cinco índices hijos ya especificados en la cadena de recepción/devolución y separar los índices requeridos aún no cotejados.
- [x] Registrar reglas documentales de ON DELETE/ON UPDATE sin presentarlas como constraints desplegadas.
- [ ] Completar las tuplas compuestas de sucursal/producto/unidad/membresía/dispositivo para ambos ledgers.
- [ ] Cerrar las fuentes restantes de inventario y costo, las FK de políticas y archivos y las claves de reversión.
- [ ] Completar CHECK/XOR por movement_type/event_type y el manifiesto final de índices hijos.
- [ ] Cerrar RLS SQL/ACL, construir fixture fiel y ejecutar pruebas PostgreSQL.

Evidencia: [Cotejo residual de FK e índices — siete tablas](COTEJO_FK_INDICES_RESIDUALES_7_TABLAS_2026-12-18.md). El documento no cierra todavía el inventario total de FK ni habilita M06. No se generó DDL ni se ejecutó PostgreSQL.


### Fuentes tipadas de inventory_movements y product_cost_events — 18/12/2026

- [x] Contrastar cada `movement_type` con ventas/reversiones, devoluciones de clientes, ajustes, transferencias, producción y compras.
- [x] Contrastar cada `event_type` con ventas, devoluciones, ajustes, transferencias, regularizaciones de stock negativo, políticas de costo y reversos.
- [x] Identificar claves compuestas ya publicadas para ajustes, transferencias y reversos de venta.
- [x] Precisar la FK tenant-safe del dispositivo y distinguirla de la relación de membresía/actor.
- [x] Separar fuentes cerradas documentalmente de las que requieren claves candidatas, redundancia controlada o trigger diferible.
- [x] Formalizar claves candidatas tenant-safe de `sale_items` y `sale_return_receipts`.
- [x] Formalizar claves compuestas ledger-safe de `production_consumptions` y `production_outputs`.
- [x] Cerrar la ruta de regularización de stock negativo y el alcance por producto/sucursal de `costing_policy_history`.
- [x] Resolver cardinalidad e índices hijos de las fuentes de venta, devolución de cliente, producción, regularización y política; fijar RESTRICT para sus FK históricas.
- [ ] Completar CHECK/XOR exhaustivos de todos los tipos y fijar ON DELETE/UPDATE para las FK restantes constraint por constraint.
- [ ] Cerrar predicados RLS SQL/ACL, fixture fiel y pruebas PostgreSQL reproducibles.

Evidencia: [Registro de fuentes tipadas de los ledgers](REGISTRO_FUENTES_TIPADAS_LEDGERS_INVENTARIO_COSTOS_2026-12-18.md). Es un cotejo documental; no se generó DDL ni se ejecutó PostgreSQL. M06 permanece bloqueado.


### Matrices exhaustivas de fuentes y CHECK/XOR de los ledgers — 18/12/2026

- [x] Enumerar los once `movement_type` y su fuente tipada obligatoria, incluyendo el par de fuentes de `sale_reversal`.
- [x] Enumerar los trece `event_type` y su fuente tipada obligatoria, incluyendo las fuentes de producción y la excepción controlada de reversión de venta.
- [x] Separar `inventory_movement_id` del XOR de fuentes y definir cuándo la correlación física es obligatoria, nula o condicional.
- [x] Definir que la regularización de stock negativo es un ajuste de valuación sin segundo movimiento físico.
- [x] Definir que `negative_stock_provisional` solo representa la fracción de la venta no cubierta por stock.
- [ ] Convertir las matrices a expresiones CHECK SQL exhaustivas y constraint triggers, cotejando signo, cantidad y reversos parciales.
- [ ] Cerrar fórmula de `value_delta`, valuación de devolución inventariable y redondeo contable.
- [ ] Cerrar FK/índices restantes, RLS/ACL y ejecutar fixture fiel en PostgreSQL.

Evidencia: [Diccionario físico de inventario](DICCIONARIO_FISICO_INVENTARIO_MOVIMIENTOS.md) §21; [Diccionario físico de costos](DICCIONARIO_FISICO_CATALOGO_PRECIOS_COSTOS.md) §23; [Registro de fuentes tipadas](REGISTRO_FUENTES_TIPADAS_LEDGERS_INVENTARIO_COSTOS_2026-12-18.md) §11. La tabla de verdad es documental; no se generó SQL ni se ejecutó PostgreSQL. M06 permanece bloqueado.

### Auditoría cuantitativa de ledgers y costos — 18/12/2026

- [x] Cotejar convenciones NUMERIC, signos y cantidades de ambos ledgers.
- [x] Precisar que el movimiento físico conserva la salida total y que `sale_issue` / `negative_stock_provisional` particionan la cantidad valuada cubierta/no cubierta (`C + P = Q_s`), compartiendo el mismo movimiento.
- [x] Formalizar igualdades de cantidad para recepción, consumo de capas FIFO y regularización sin segundo movimiento físico.
- [x] Registrar fórmula algebraica candidata de diferencia por capa y sus límites.
- [x] Proponer ecuaciones monetarias candidatas para recepción, venta cubierta, venta provisional y regularización, con ejemplo algebraico de reconciliación.
- [x] Corregir la partición de cantidades de eventos de venta para impedir doble contabilización entre `sale_issue` y `negative_stock_provisional`.
- [ ] Aprobar redondeo de valuación interna, moneda snapshot y convención de signo/asignación de `value_delta` por evento.
- [ ] Aprobar valuación de devoluciones inventariables y reversos parciales.
- [ ] Cerrar transición de método `last_cost` / `weighted_average`, incluyendo stock negativo y capas abiertas.
- [ ] Resolver si transferencias entrantes pueden regularizar stock negativo.
- [ ] Traducir solo las invariantes aprobadas a CHECK/constraint triggers y probarlas en PostgreSQL real.

Evidencia: [Auditoría de invariantes cuantitativos de ledgers y costos](AUDITORIA_INVARIANTES_CUANTITATIVOS_LEDGERS_COSTOS_2026-12-18.md). Es especificación documental; no se generó DDL ni se ejecutó PostgreSQL. M06 permanece bloqueado.

### Auditoría cuantitativa de ajustes, transferencias y reversiones — 18/12/2026

- [x] Revisar cantidades y correlación de ajustes contra saldo revalidado y conteos aceptados.
- [x] Formalizar conservación de cantidades de transferencias parciales: despachado = recibido aceptado + diferencias resueltas + tránsito.
- [x] Separar tránsito de stock físico/disponible de ambas sucursales.
- [x] Precisar límites acumulados y locks para compensaciones físicas y de costo.
- [ ] Aprobar valuación monetaria de ajustes por motivo y diferencias de transferencia.
- [ ] Resolver si transferencias entrantes pueden consumir capas de stock negativo y cómo se valúan.
- [ ] Definir moneda, prorrateo, redondeo y residuo de reversiones parciales.
- [ ] Traducir únicamente reglas aprobadas a constraints/servicios transaccionales y ejecutar pruebas PostgreSQL reales.

Evidencia: [Auditoría cuantitativa de ajustes, transferencias y reversiones](docs/AUDITORIA_CUANTITATIVA_AJUSTES_TRANSFERENCIAS_REVERSOS_2026-12-18.md). Especificación documental; no se generó DDL, no se modificó PostgreSQL ni se ejecutó el harness. M06 permanece bloqueado.

### Auditoría monetaria de ajustes, transferencias y transición de costeo — 19/12/2026

- [x] Cotejar reglas de política `last_cost` y `weighted_average` con proyecciones por sucursal/producto.
- [x] Identificar candidatas algebraicas de transferencia simple y promedio ponderado en destino, limitadas a casos sin diferencias ni stock negativo.
- [x] Resolver contradicción documental: regularización de capas negativas por `transfer_in` continúa bloqueada, no aprobada.
- [ ] Aprobar costo de referencia por motivo de ajuste (sobrante, faltante, merma/daño y ajuste valuatorio).
- [ ] Definir el subledger/conciliación monetaria de tránsito y el tratamiento de diferencias.
- [ ] Definir costo vigente de destino bajo `last_cost` tras transferencia.
- [ ] Aprobar el algoritmo de transición global entre métodos, con barrera de secuencia, stock cero/negativo y capas abiertas.
- [ ] Incorporar moneda snapshot, precisión, redondeo, modo de empate y residuo a eventos/capas.
- [ ] Probar reconstrucción, concurrencia e idempotencia antes de DDL monetario.

Evidencia: [Auditoría monetaria de ajustes, transferencias y transición de costeo](docs/AUDITORIA_MONETARIA_AJUSTES_TRANSFERENCIAS_TRANSICION_COSTEO_2026-12-19.md). Especificación documental; no se generó DDL, no se modificó PostgreSQL ni se ejecutó el harness. M06 permanece bloqueado.


### Auditoría monetaria de devoluciones inventariables y reversiones parciales — 19/12/2026

- [x] Separar devolución comercial de cliente, recepción física aceptada y devolución física a proveedor.
- [x] Cotejar límites de cantidad contra recepción/venta original y compensaciones previas.
- [x] Confirmar que reversión integral de venta no se confunde con devolución posterior a entrega y conserva snapshots históricos.
- [x] Identificar la necesidad de lock del evento original y límite acumulado para reversiones parciales.
- [ ] Aprobar valuación de devolución a proveedor y relación entre snapshot de origen y value_delta.
- [ ] Aprobar valuación de devolución de cliente, incluidos costo histórico/vigente, sucursal receptora distinta y capas negativas.
- [ ] Aprobar moneda snapshot, escala, precisión, prorrateo, redondeo y residuo de reversos parciales.
- [ ] Incorporar y ejecutar pruebas PostgreSQL concurrentes de sobre-devolución, doble recepción, sobre-reversión, idempotencia y rollback.

Evidencia: [Auditoría monetaria de devoluciones y reversiones parciales](docs/AUDITORIA_MONETARIA_DEVOLUCIONES_REVERSOS_PARCIALES_2026-12-19.md). Especificación documental; no hay DDL ni ejecución PostgreSQL. M06 permanece bloqueado.


### Auditoría de conciliación integral de ledgers de inventario y costos — 19/12/2026

- [x] Definir controles de encadenamiento de movimientos y comparación con inventory_balances al mismo corte.
- [x] Formalizar correlación por fuente tipada entre documentos, movimientos y eventos de costo, incluida venta cubierta/provisional.
- [x] Separar secuencias de inventario y valuación; no usar timestamps como orden autoritativo.
- [x] Identificar la brecha de ancla tipada para saldo inicial y la necesidad de cotejar el ledger de reservas.
- [x] Separar controles estructurales de cantidad de la reconstrucción monetaria todavía bloqueada.
- [ ] Aprobar mecanismo auditable de saldo inicial/apertura/migración.
- [ ] Completar y cotejar ledger/transiciones de reservas y su reconstrucción al mismo corte.
- [ ] Aprobar ecuaciones monetarias, moneda snapshot, precisión y redondeo para reconstruir product_branch_cost_state.
- [ ] Definir si operaciones de costo sin movimiento requieren correlation_id común.
- [ ] Implementar consultas/servicios de conciliación y ejecutar pruebas PostgreSQL reales de rollback, concurrencia, idempotencia y reconstrucción.

Evidencia: [Auditoría de conciliación integral de ledgers de inventario y costos](docs/AUDITORIA_CONCILIACION_INTEGRAL_LEDGERS_INVENTARIO_COSTOS_2026-12-19.md). Solo especificación documental; M06 permanece bloqueado.
### Auditoría de saldos iniciales, aperturas y ledger de reservas — 19/12/2026

- [x] Cotejar el contrato de apertura contra `inventory_adjustments`, `inventory_adjustment_items` e `inventory_movements`.
- [x] Diferenciar migración inicial, apertura de sucursal, alta de producto con saldo, alta en cero, ajuste ordinario y conversión de unidad.
- [x] Recomendar apertura tipada mediante el flujo de ajuste existente, con subtipo inequívoco, baseline único y corte documentado; no permitir escritura directa de saldo.
- [x] Cotejar `stock_reservations`, `stock_reservation_items` y `stock_reservation_events`, incluyendo TTL, eventos, consumo, liberación, expiración e idempotencia.
- [x] Precisar ecuaciones de remanente, saldo reservado y disponibilidad, y distinguir acumuladores de proyecciones.
- [ ] Cerrar el subtipo físico/índice único de apertura y el procedimiento de migración histórica.
- [ ] Definir secuencia autoritativa, semántica final de evento y FK tipada de consumo a fulfillment/venta.
- [ ] Implementar consultas/servicios de reconstrucción y ejecutar pruebas PostgreSQL reales de apertura, concurrencia, expiración, consumo, rollback e idempotencia.

Evidencia: [Auditoría de saldos iniciales, aperturas y ledger de reservas](docs/AUDITORIA_SALDOS_APERTURA_Y_LEDGER_RESERVAS_2026-12-19.md). Los addenda de los diccionarios registran las precisiones pendientes. Especificación documental únicamente: no se generó DDL ni SQL productivo, no se modificó PostgreSQL ni se ejecutó el harness. M06 permanece bloqueado.
### Consultas de conciliación y matriz de pruebas de apertura/reservas — 19/12/2026

- [x] Traducir invariantes físicos a plantillas QI-01 a QI-05 para ecuación de movimiento, unicidad de secuencia, encadenamiento, proyección y elegibilidad de stock.
- [x] Definir controles QR-01 a QR-03 para acumuladores, vencimientos y comparación de proyecciones de reserva.
- [x] Identificar QR-04/QR-05 como bloqueadas hasta cerrar semántica, secuencia y cardinalidad del ledger de eventos.
- [x] Definir matriz OP-01..OP-09 y RS-01..RS-17 con idempotencia, concurrencia, rollback, RLS y conciliación.
- [ ] Cerrar DDL físico de apertura y ledger de reservas; cotejar cada plantilla con columnas, claves, constraints, RLS y snapshot final.
- [ ] Implementar fixture de tablas reales y ejecutar PostgreSQL, dos sesiones concurrentes, RLS/ACL, rollback y EXPLAIN.

Evidencia: [Plan de consultas de conciliación y matriz de pruebas de apertura y reservas](PLAN_CONSULTAS_CONCILIACION_Y_MATRIZ_PRUEBAS_APERTURA_RESERVAS_2026-12-19.md). Las consultas son plantillas de diseño, no SQL productivo ni evidencia de ejecución. No se modificó PostgreSQL ni se habilitó M06.
### Cotejo físico de contratos de apertura y consumo de reservas — 19/12/2026

- [x] Confirmar que apertura puede expresarse con `reason_code='opening_balance'` reservado en `inventory_adjustments`, conservando `movement_type='adjustment'` y FK fuente existente.
- [x] Cotejar `order_delivery_items` y `delivery_sales`; recomendar `order_delivery_item_id` como referencia tipada del consumo de reserva web.
- [x] Especificar propuesta de `event_sequence`, `compensates_event_id` y semántica de delta firmado de saldo reservado.
- [x] Ampliar matriz con pruebas de concurrencia de apertura, vínculo de consumo, compensación, renovación y expiración parcial.
- [ ] Aprobar clave única de apertura, manifiesto/corte de migración y tratamiento de productos con historia previa.
- [ ] Aprobar columnas/FK/índices de eventos de reserva, estados de cabecera y orden global de locks.
- [ ] Completar matriz RLS/ACL/triggers y ejecutar PostgreSQL real con dos sesiones concurrentes.

Evidencia: [Decisiones de contrato físico — apertura y consumo de reservas](DECISIONES_CONTRATO_APERTURA_Y_CONSUMO_RESERVAS_2026-12-19.md). Propuestas documentales, no DDL aprobado ni ejecutado. M06 sigue bloqueado.
### Máquina de estados de reservas y orden global de locks — 19/12/2026

- [x] Cotejar estados físicos existentes de reservas y entregas.
- [x] Definir transición agregada desde remanentes por detalle, consumo, liberación, expiración y renovación.
- [x] Definir reglas para cierre mixto, compensaciones y consumo ligado a entrega confirmada.
- [x] Alinear orden inicial de locks con el flujo existente: pedido/renglones → entrega/detalles → reserva/detalles → venta/puente → productos → balances → costos.
- [x] Agregar 14 pruebas de concurrencia y transición.
- [ ] Aprobar precedencia de estado terminal en cierres mixtos y momento exacto de consumo/conversión.
- [ ] Cotejar suborden de locks de ventas, cobros, caja, Club y outbox; consolidar matriz global transversal.
- [ ] Implementar y ejecutar pruebas PostgreSQL reales con sesiones concurrentes, RLS/ACL y rollback.

Evidencia: [Matriz de estados de reservas y orden global de bloqueos](MATRIZ_ESTADOS_RESERVAS_Y_ORDEN_GLOBAL_LOCKS_2026-12-19.md). Propuesta pre-DDL, no implementación. M06 permanece bloqueado.

### Auditoría transversal de locks — ventas, cobros, caja, Club y outbox — 19/12/2026

- [x] Cotejar los subcontratos de venta, crédito de cliente, cobros/aplicaciones, caja/fondos y Club.
- [x] Identificar dependencias y riesgos de inversión entre venta, inventario, caja, membresía y outbox.
- [x] Recomendar conversión transaccional única para entrega probatoria, venta, puente, consumo de reserva e inventario/costo.
- [x] Definir 12 pruebas LK-T01..LK-T12 para concurrencia, deadlocks, rollback, idempotencia y workers.
- [ ] Aprobar precedencia de locks cliente/crédito respecto de venta.
- [ ] Aprobar precedencia de sesión/caja/fondos respecto de componente de pago.
- [ ] Cerrar ubicación de Club en la jerarquía transversal.
- [ ] Definir contrato físico común de outbox, lease, deduplicación, orden y recuperación.
- [ ] Aprobar si `delivered` y conversión a venta son una sola transacción o requieren estado intermedio explícito.
- [ ] Incorporar la jerarquía global aprobada en todos los diccionarios y ejecutar pruebas PostgreSQL reales.

Evidencia: [Auditoría transversal de locks — ventas, cobros, caja, Club y outbox](AUDITORIA_ORDEN_LOCKS_VENTAS_COBROS_CAJA_CLUB_OUTBOX_2026-12-19.md). Es un análisis documental; no se ha demostrado un deadlock SQL real, no se generó DDL, no se modificó PostgreSQL ni se ejecutó harness. M06 permanece bloqueado.

### Contrato outbox y frontera de atomicidad — 19/12/2026

- [x] Separar ledgers internos atómicos de efectos externos asíncronos.
- [x] Definir evento outbox lógico versionado, idempotencia/hash, lease, reintentos, dead-letter y consumidor idempotente.
- [x] Definir 12 pruebas OB-01..OB-12.
- [x] Establecer jerarquía candidata por clases y prohibición de inversión/reentrada de locks.
- [ ] Inspeccionar procedimientos/funciones reales y locks implícitos de FK/índices.
- [ ] Resolver orden total entre cliente/crédito, pagos/obligaciones, caja/fondos, inventario/costos y Club.
- [ ] Aprobar esquema físico, retención, privacidad y operación del outbox.
- [ ] Ejecutar pruebas PostgreSQL de rollback, concurrencia, lease, timeout y proveedor externo.

Evidencia: [Contrato outbox transaccional y orquestación comercial](CONTRATO_OUTBOX_TRANSACCIONAL_Y_ORQUESTACION_COMERCIAL_2026-12-19.md). No se generó DDL ni tabla, no se modificó PostgreSQL y no se ejecutó harness. M06 continúa bloqueado.

### Preflight de fuentes ejecutables — 19/12/2026

- [x] Inspeccionar árbol de la rama main del repositorio.
- [x] Confirmar que la raíz visible contiene README, documentación y tests; no migraciones ni código de dominio ejecutable.
- [x] Delimitar el harness RLS existente como sintético y no representativo de ventas/cobros/caja/Club/reservas/outbox.
- [x] Registrar por qué no puede certificarse el orden real de locks ni ejecutarse pruebas concurrentes de dominio.
- [ ] Identificar/incorporar el repositorio autoritativo de migraciones, funciones PL/pgSQL y servicios.
- [ ] Mapear locks explícitos e implícitos desde fuentes reales.
- [ ] Ejecutar pruebas concurrentes representativas en PostgreSQL.

Evidencia: [Preflight de artefactos ejecutables y bloqueo de validación de locks](PREFLIGHT_ARTEFACTOS_EJECUTABLES_Y_BLOQUEO_VALIDACION_LOCKS_2026-12-19.md). La ausencia se refiere únicamente al árbol inspeccionado; no presupone que no exista código en otro entorno. M06 sigue bloqueado.

### Preflight de fuentes ejecutables — 19/12/2026

- [x] Inspeccionar árbol de la rama main del repositorio.
- [x] Confirmar que la raíz visible contiene README, documentación y tests; no migraciones ni código de dominio ejecutable.
- [x] Delimitar el harness RLS existente como sintético y no representativo de ventas/cobros/caja/Club/reservas/outbox.
- [x] Registrar por qué no puede certificarse el orden real de locks ni ejecutarse pruebas concurrentes de dominio.
- [ ] Identificar/incorporar el repositorio autoritativo de migraciones, funciones PL/pgSQL y servicios.
- [ ] Mapear locks explícitos e implícitos desde fuentes reales.
- [ ] Ejecutar pruebas concurrentes representativas en PostgreSQL.

Evidencia: [Preflight de artefactos ejecutables y bloqueo de validación de locks](PREFLIGHT_ARTEFACTOS_EJECUTABLES_Y_BLOQUEO_VALIDACION_LOCKS_2026-12-19.md). La ausencia se refiere únicamente al árbol inspeccionado; no presupone que no exista código en otro entorno. M06 sigue bloqueado.

### Compatibilidad del modelo inicial — 19/12/2026

- [x] Cotejar modelo de datos y arquitectura de la rama histórica `docs/modelo-datos-inicial` contra contratos actuales de main.
- [x] Identificar precisiones numéricas obsoletas, movimientos polimórficos, esquema simplificado de pagos/caja, Club sin lotes, reservas ausentes y mezcla de cola offline/outbox.
- [x] Registrar conceptos históricos compatibles y reglas que no deben copiarse.
- [x] Mantener intacta la rama histórica y documentar main como fuente normativa actual.
- [ ] Saneamiento del índice documental para marcar explícitamente los borradores históricos como no normativos.
- [ ] Mapear entidad por entidad el modelo inicial a los agregados físicos vigentes antes de DDL.

Evidencia: [Auditoría de compatibilidad del modelo inicial vs. contratos actuales](AUDITORIA_COMPATIBILIDAD_MODELO_INICIAL_VS_CONTRATOS_ACTUALES_2026-12-19.md). Es cotejo documental; no se generó DDL ni se migraron datos. M06 permanece bloqueado.


### Mapa entidad por entidad del modelo inicial — 19/12/2026

- [x] Inventariar las entidades explícitas del modelo histórico y cotejarlas contra los diccionarios físicos vigentes.
- [x] Clasificar correspondencias 1:1, divisiones, reemplazos, ampliaciones, entidades nuevas y equivalencias parciales/pendientes.
- [x] Identificar entidades que no deben migrarse literalmente: movimientos polimórficos, saldos/reservas, costos simples, pagos, Club, sincronización y auditoría.
- [x] Registrar capacidades actuales ausentes en el modelo inicial y bloqueos que impiden diseñar una migración segura.
- [ ] Resolver las correspondencias parciales de branding/archivos, reglas de precios, categorías/promociones del Club y contadores SaaS contra sus diccionarios maestros.
- [ ] Cerrar bloqueos de unidades/moneda/costos, apertura/reservas, RLS y locks con contratos y fuentes ejecutables.
- [ ] Elaborar plan de migración por dominio con IDs, huérfanos, snapshots, fechas y conciliaciones; no ejecutar migraciones todavía.

Evidencia: [Mapa de correspondencia entidad por entidad del modelo inicial vs. físico actual](MAPA_CORRESPONDENCIA_ENTIDADES_MODELO_INICIAL_VS_FISICO_ACTUAL_2026-12-19.md) y [auditoría de compatibilidad](AUDITORIA_COMPATIBILIDAD_MODELO_INICIAL_VS_CONTRATOS_ACTUALES_2026-12-19.md). Es un trabajo documental. No se generó DDL, no se migraron datos, no se modificó PostgreSQL ni se habilitó M06.


### Auditoría de cobertura cruzada del mapa, matrices y RLS — 19/12/2026

- [x] Cotejar mapa histórico contra matriz maestra, inventario RLS, matriz relacional y matriz de políticas.
- [x] Confirmar 202 como denominador vigente; conservar 193/200/201 como cortes históricos, no como totales actuales.
- [x] Identificar que el mapa histórico no es catálogo exhaustivo de las 202 entidades y que la matriz RLS sigue agrupada por dominio.
- [x] Construir y verificar el [manifiesto de cobertura de las 202 entidades](MANIFIESTO_COBERTURA_202_ENTIDADES_POSTGRESQL_2026-12-19.md): diccionario/sección, matriz maestra, RLS, relaciones/FK, PK/UNIQUE y estado de índices/constraints.
- [ ] Descomponer perfiles RLS agrupados en políticas por tabla, rol y operación antes del SQL.
- [ ] Cerrar correspondencias parciales del mapa antes de diseñar migraciones.

Evidencia: [Auditoría de cobertura cruzada](AUDITORIA_COBERTURA_CRUZADA_MAPA_MATRICES_RLS_2026-12-19.md). El conteo igual no demuestra cierre físico, implementación ni pruebas; M06 sigue bloqueado.


### Manifiesto de cobertura de las 202 entidades — 19/12/2026

- [x] Comparar automáticamente los 202 nombres de la matriz maestra contra el inventario RLS: coincidencia 202/202, sin duplicados.
- [x] Crear manifiesto individual con diccionario, línea maestra, perfil RLS, política, relaciones, PK/UNIQUE y estado.
- [x] Detectar 5 entidades sin referencia en diccionarios, 33 menciones agrupadas/contextuales, 10 sin mención relacional y 39 sin fila relacional propia.
- [x] Detectar que solo 13 entidades tienen fila individual en la matriz de políticas RLS; 189 siguen agrupadas.
- [~] `business_settings` y `branch_settings`: fichas preliminares en `docs/DICCIONARIO_FISICO_CONFIGURACION_COMERCIO.md` y `docs/DICCIONARIO_FISICO_CONFIGURACION_SUCURSAL.md`; se documentaron claves confirmadas, herencia, PK/FK lógica, validaciones, auditoría, RLS conceptual y pruebas. Pendientes representación canónica del valor, catálogo completo, FK de moneda y RLS por rol/operación.
- [~] `import_runs` y `import_rows`: diccionario físico preliminar en `docs/DICCIONARIO_FISICO_IMPORTACIONES.md`; pendientes FK exactas, tipos/constraints, permisos atómicos, política de atomicidad, retención, límites y pruebas PostgreSQL.
- [~] `notification_preferences`: diccionario físico preliminar en `docs/DICCIONARIO_FISICO_PREFERENCIAS_NOTIFICACION.md`; pendientes catálogos, defaults, consentimiento/obligatoriedad, relación exacta con membresías, permisos y pruebas PostgreSQL.
- [ ] Completar diccionario de `security_alert_prevention_events`.
- [~] `currency_definitions`: diccionario físico preliminar en `docs/DICCIONARIO_FISICO_MONEDAS.md`; pendientes fuente/versionado del catálogo, PK definitiva, FK de `business_settings`, inventario completo de `currency_code`, moneda snapshot de costos y precisión/redondeo por dominio.
- [ ] Definir sección física propia o alcance contextual suficiente para las 33 entidades agrupadas restantes.
- [~] Incorporar referencias relacionales de moneda: `product_prices`, `branch_product_prices` e historiales referencian el catálogo global; formalizar FK de `business_settings.functional_currency_code` y completar inventario de columnas monetarias. Revisar las 39 menciones contextuales restantes y justificar N/A cuando corresponda.
- [ ] Descomponer RLS para 202 entidades por tabla, operación y rol; completar USING/WITH CHECK, grants y pruebas.
- [ ] Completar manifiesto exhaustivo de índices, constraints, claves candidatas y ON DELETE/UPDATE; verificar contra DDL e introspección PostgreSQL cuando exista.

Evidencia: [Manifiesto de cobertura de las 202 entidades](MANIFIESTO_COBERTURA_202_ENTIDADES_POSTGRESQL_2026-12-19.md) y [auditoría cruzada](AUDITORIA_COBERTURA_CRUZADA_MAPA_MATRICES_RLS_2026-12-19.md). No se generó DDL, no se modificó PostgreSQL ni se ejecutaron pruebas. M06 permanece bloqueado.


### Ficha de configuración por sucursal — 19/12/2026

- [x] Confirmar herencia de `business_settings` y excepciones explícitas por sucursal.
- [x] Mantener `allow_negative_stock` exclusivamente a nivel comercio y evitar duplicar `product_branch_settings`.
- [x] Documentar PK compuesta, FK tenant-safe, reglas de mutabilidad, auditoría, RLS conceptual y 14 pruebas.
- [ ] Completar columnas/tipos del valor tras cerrar el diccionario físico de `business_settings` y el catálogo de claves sobrescribibles.
- [ ] Desglosar RLS por rol/operación y ejecutar pruebas PostgreSQL reales.

Evidencia: `docs/DICCIONARIO_FISICO_CONFIGURACION_SUCURSAL.md`. Avance documental parcial; no se generó DDL ni se modificó PostgreSQL. M06 sigue bloqueado.


### Fichas de configuración del comercio y sucursales — 19/12/2026

- [x] Identificar las claves funcionales confirmadas: `functional_currency_code` y `allow_negative_stock`.
- [x] Establecer `business_settings` como configuración tenant-scoped y `branch_settings` como excepciones explícitas; `allow_negative_stock` no admite override.
- [x] Documentar PK lógica, integridad tenant-safe, auditoría, concurrencia, RLS conceptual y pruebas de aceptación.
- [x] Proponer una representación canónica única de valor JSON escalar, expresamente pendiente de aprobación/cotejo antes de DDL.
- [ ] Cerrar FK y catálogo `currency_definitions`, tipo físico definitivo y defaults por país.
- [ ] Aprobar catálogo de claves y su ámbito; completar columnas/constraints compartidos en ambas fichas.
- [ ] Desglosar RLS por tabla/rol/operación y ejecutar pruebas PostgreSQL reales.

Evidencia: `docs/DICCIONARIO_FISICO_CONFIGURACION_COMERCIO.md` y `docs/DICCIONARIO_FISICO_CONFIGURACION_SUCURSAL.md`. Avance documental preliminar; no se generó DDL ni se modificó PostgreSQL. M06 sigue bloqueado.


### Inventario de referencias monetarias — 20/12/2026

- [x] Cotejar documentalmente las columnas monetarias explícitas en precios, ventas/cobros/créditos, devoluciones/reintegros y reversos de pagos a proveedores; distinguir moneda de cabecera, snapshots y requisitos conceptuales.
- [x] Registrar brechas de FK, catálogo y moneda histórica en eventos/capas de costo.
- [ ] Completar cotejo físico de compras/proveedores/pagos, caja/fondos/cuentas corrientes, gastos y facturación SaaS.
- [ ] Formalizar FK de `business_settings.functional_currency_code` y el inventario exacto de referencias `currency_code` con sus claves candidatas e índices.
- [ ] Resolver snapshot de moneda de `product_cost_events` y `negative_stock_cost_layers`, cambio de moneda funcional y pruebas de consistencia.

Evidencia: [Auditoría del inventario de referencias monetarias](AUDITORIA_INVENTARIO_REFERENCIAS_MONETARIAS_2026-12-20.md). El inventario es parcial, no exhaustivo. No se generó DDL ni se ejecutó SQL/PostgreSQL; M06 permanece bloqueado.


### Corrección del alcance de la auditoría monetaria — 20/12/2026

La revisión ampliada recuperó y cotejó `DICCIONARIO_FISICO_COMPRAS_PROVEEDORES_RECEPCIONES.md` y `DICCIONARIO_FISICO_CAJAS_FONDOS_ARQUEOS.md`, junto con sus revisiones relacionales. Compras/proveedores/pagos y caja/fondos/liquidaciones sí cuentan con columnas monetarias documentadas; no deben mantenerse como dominios sin diccionario. Pendientes de cobertura: diccionario integral de gastos, columnas físicas completas del SaaS de plataforma, constraints/FK monetarias y moneda histórica de eventos/capas de costo. Evidencia y detalle: `docs/AUDITORIA_INVENTARIO_REFERENCIAS_MONETARIAS_2026-12-20.md` §§9–10. Sin DDL ni ejecución PostgreSQL; M06 sigue bloqueado.


### Dominio de gastos — cierre de auditoría documental (20/12/2026)

- [Auditoría física de gastos, pagos y asignaciones](AUDITORIA_FISICA_GASTOS_PAGOS_ASIGNACIONES_2026-12-20.md): confirma que el modelo enumera gastos, pagos, componentes y asignaciones, pero falta el diccionario físico integral. Identifica la discrepancia component_sequence/component_number, brechas de moneda/cabecera/impuestos/reversos/FK/RLS y controles requeridos para no duplicar egresos.
- Mantener capitalización en cero/no automática hasta política explícita; no generar DDL a partir de campos inferidos.
- Próximo paso: obtener una fuente de diseño autoritativa y completar el diccionario físico columna por columna, luego revisar FK/constraints/RLS y pruebas. No se ejecutó PostgreSQL; M06 sigue bloqueado.


### Cotejo monetario de facturación SaaS — 20/12/2026

- [Auditoría física monetaria de suscripciones y facturación SaaS](AUDITORIA_FISICA_MONETARIA_SUSCRIPCIONES_SAAS_2026-12-20.md): confirma reglas de negocio y separación de planos, pero no hay columnas monetarias SQL completas y verificables para planes, períodos, facturas, pagos, aplicaciones y ajustes.
- Pendiente definir moneda propia del plano de control, precio/moneda snapshot, precisión, redondeo, fiscalidad, proveedor de pagos y constraints de aplicaciones.
- Próximo paso: cerrar el diccionario físico SaaS columna por columna con decisiones de negocio/fiscales y cotejarlo con matrices y catálogo de monedas. No DDL ni pruebas PostgreSQL; M06 permanece bloqueado.


### Consolidación de cobertura monetaria global — 20/12/2026

- [x] Cotejar auditorías y diccionarios de monedas, catálogo/precios/costos, ventas/cobros, compras/proveedores, caja/fondos, gastos y facturación SaaS.
- [x] Clasificar cada dominio por amplitud de evidencia física, moneda gobernante/snapshot y brechas de integridad.
- [x] Separar campos monetarios documentados de requisitos conceptuales y de constraints todavía no materializadas.
- [x] Identificar dominios con cobertura documental amplia (precios, compras/proveedores, caja/fondos) y dominios parciales/incompletos (ventas/cobros/crédito, costos, gastos y SaaS), sin equiparar cobertura a aprobación de DDL.
- [ ] Completar diccionarios físicos integrales de gastos y facturación SaaS.
- [ ] Cerrar moneda histórica, precisión, fórmulas y redondeo de costos, devoluciones, ajustes, transferencias y transiciones de costeo.
- [ ] Consolidar manifiesto exacto de columnas monetarias, FK, índices, constraints y snapshots por entidad.
- [ ] Completar RLS/grants por entidad/rol/operación y orden global de locks.
- [ ] Ejecutar pruebas PostgreSQL reales de aislamiento, sumas, reversos, concurrencia, idempotencia y conciliación.

Evidencia: [Matriz de cobertura monetaria global](MATRIZ_COBERTURA_MONETARIA_GLOBAL_2026-12-20.md) y [auditoría del inventario de referencias monetarias](AUDITORIA_INVENTARIO_REFERENCIAS_MONETARIAS_2026-12-20.md). El trabajo es documental; no se generó DDL ni se ejecutó SQL/PostgreSQL. Ningún dominio monetario queda certificado para despliegue y M06 permanece bloqueado.


### Ficha física preliminar de gastos — 20/12/2026

- [x] Crear `DICCIONARIO_FISICO_GASTOS.md` con alcance controlado y trazabilidad de campos demostrados.
- [x] Consolidar `expense_payment_components` y sus invariantes de suma, inmutabilidad y fuente única de caja/fondos.
- [x] Resolver `component_sequence` como ordinal canónico y corregir la referencia inconsistente `component_number`.
- [x] Documentar expresamente las columnas no verificadas de `expenses`, `expense_payments` y `expense_allocations`, sin inferirlas.
- [ ] Obtener/cotejar la fuente autoritativa de diseño para completar columnas, tipos, nulabilidad, defaults y claves de las tres entidades incompletas.
- [ ] Cerrar moneda de cabecera, FK/UNIQUE/índices, restricciones agregadas, reversos y RLS.
- [ ] Preparar y ejecutar pruebas PostgreSQL reales de pagos parciales, suma de componentes, doble ledger, concurrencia, rollback y aislamiento.

Evidencia: `docs/DICCIONARIO_FISICO_GASTOS.md` y `docs/AUDITORIA_FISICA_GASTOS_PAGOS_ASIGNACIONES_2026-12-20.md`. La ficha es documental y parcial; no se generó DDL ni se ejecutó PostgreSQL. M06 permanece bloqueado.


### Ficha física controlada de suscripciones y facturación SaaS — 20/12/2026

- [x] Crear `DICCIONARIO_FISICO_SUSCRIPCIONES_FACTURACION_SAAS.md` como inventario de alcance controlado por entidad.
- [x] Separar reglas funcionales de precio, moneda, impuestos, pagos y aplicaciones de columnas SQL monetarias demostradas.
- [x] Registrar explícitamente que no se verificaron nombres/tipos SQL monetarios, precisión, nulabilidad ni defaults para planes/versiones, períodos, facturas, pagos, aplicaciones y ajustes.
- [ ] Aprobar moneda contractual/facturación de la plataforma y catálogo de planes/precios/versiones.
- [ ] Definir entidad emisora, jurisdicción, régimen, impuestos, numeración y documentos correctivos con revisión legal/contable.
- [ ] Seleccionar proveedor de pagos y cerrar cuenta/ambiente, webhooks, conciliación, comisiones, reembolsos y contracargos.
- [ ] Completar columnas físicas a partir de una fuente autoritativa; cerrar precisión, redondeo, FK/UNIQUE/índices, constraints agregadas y RLS/grants.
- [ ] Preparar DDL y ejecutar pruebas reales en PostgreSQL aislado solo después de aprobar los bloqueantes.

Evidencia: `docs/DICCIONARIO_FISICO_SUSCRIPCIONES_FACTURACION_SAAS.md` y `docs/AUDITORIA_FISICA_MONETARIA_SUSCRIPCIONES_SAAS_2026-12-20.md`. Avance exclusivamente documental; no se generó DDL ni se ejecutó PostgreSQL. M06 permanece bloqueado.


### Seguridad del plano de control SaaS — 20/12/2026

- [x] Auditar la frontera entre entidades G/H y G/X de plataforma y el runtime comercial.
- [x] Definir perfiles funcionales separados para suscripciones, facturación, webhooks, conciliación, soporte JIT, auditoría e infraestructura.
- [x] Especificar el principio de no acceso SQL directo del tenant y consulta mediante API/proyección autorizada.
- [x] Documentar controles pre-DDL de GRANT/REVOKE, ownership, RLS/FORCE RLS, vistas/funciones privilegiadas y restauración.
- [ ] Definir los roles/principales reales de plataforma y su segregación formal.
- [ ] Diseñar grants por esquema/tabla/función/vista y proyecciones tenant autorizadas.
- [ ] Implementar pruebas negativas con roles equivalentes a producción en PostgreSQL aislado.
- [ ] Aprobar el contrato de seguridad y habilitarlo mediante migraciones revisadas.

Evidencia: `docs/CIERRE_SEGURIDAD_PLANO_CONTROL_SAAS_PRE_DDL.md`. Avance documental; no se crearon roles, grants, políticas RLS ni funciones. M06 permanece bloqueado.


## Ciclo de vida de suscripciones SaaS — 20/12/2026

- [x] Completar documentalmente la matriz de transiciones de alta, activación, renovación, gracia, suspensión, reactivación, cancelación, retención y cierre, con actores, precondiciones, efectos, eventos, idempotencia, concurrencia y pruebas de aceptación.
- [ ] Resolver decisiones contractuales/legales y monetarias abiertas: inicio exacto de gracia, anclaje mensual 29–31, moneda/precisión/fiscalidad, proveedor de pagos, conciliación, reembolsos/contracargos y evidencia temporal offline.
- [ ] Completar el modelo físico columna por columna, claves, restricciones, índices, grants/RLS y proyecciones del plano de control.
- [ ] Implementar servicios de suscripción, períodos, facturación, conciliación, webhooks, avisos, grants y retención.
- [ ] Ejecutar pruebas de transición, concurrencia, idempotencia, seguridad, sincronización offline y restauración en PostgreSQL aislado.

Evidencia: `docs/MATRIZ_TRANSICIONES_CICLO_VIDA_SUSCRIPCIONES_SAAS_2026-12-20.md`. El avance es documental; no hay DDL, PostgreSQL ni servicios implementados. M06 permanece bloqueado.


## Conciliación integral de suscripciones y facturación SaaS — 20/12/2026

- [x] Auditar consistencia cruzada entre estados contractuales, cancelación, períodos, facturas, pagos, aplicaciones, eventos, outbox, avisos, notificaciones, grants offline, retención y restauración.
- [x] Documentar etapas diferenciadas de pago, necesidad de inbox idempotente de eventos externos, saldo derivado de factura, separación cancelación/estado de acceso y cardinalidad aviso-notificación-entrega.
- [ ] Resolver moneda, precisión, redondeo, fiscalidad, proveedor/cuenta/ambiente, conciliación, reembolsos/contracargos y numeración.
- [ ] Aprobar regla contractual de período mensual, anclaje 29–31, vencimiento y zona horaria.
- [ ] Definir físicamente el inbox de eventos externos tras verificar si existe infraestructura genérica reutilizable.
- [ ] Cerrar correlación física entre grants, dispositivos y operaciones offline, incluida evidencia temporal y revisión de conflictos.
- [ ] Completar modelo físico, locks, constraints, grants/RLS y pruebas PostgreSQL del plano de control.

Evidencia: `docs/AUDITORIA_CONCILIACION_INTEGRAL_SUSCRIPCIONES_FACTURACION_PAGOS_AVISOS_GRANTS_2026-12-20.md`. Avance documental; no hay DDL, PostgreSQL ni servicios implementados. M06 permanece bloqueado.


## Cobertura física del plano de control SaaS — 20/12/2026

- [x] Crear matriz de cobertura por entidad para planes/versiones, suscripciones, períodos, eventos, facturas, pagos, aplicaciones, ajustes opcionales, avisos, grants y retención.
- [x] Conciliar dependencias compartidas de notificaciones, entregas, preferencias, outbox, inbox externo, dispositivos y motor de jobs, evitando proponer duplicados sin evidencia.
- [x] Separar campos lógicos respaldados, candidatos, dependencias reutilizables y bloqueantes comerciales/legales/técnicos.
- [ ] Completar inventario físico real de las dependencias compartidas y confirmar qué tablas/servicios existen efectivamente.
- [ ] Resolver bloqueantes B1–B5 y aprobar columnas, tipos, nulabilidad, defaults, claves, índices y políticas de acceso.
- [ ] Preparar DDL solo después del cierre; ejecutar migraciones y pruebas reales en PostgreSQL aislado.

Evidencia: `docs/MATRIZ_COBERTURA_FISICA_PLANO_CONTROL_SAAS_PRE_DDL_2026-12-20.md`. La matriz es documental; no crea ni acredita tablas, servicios o políticas ejecutables. M06 permanece bloqueado.


## Cotejo de dependencias compartidas del plano SaaS — 20/12/2026

- [x] Cotejar el contrato documental de notificaciones y entregas; confirmar reutilización de `notifications`, `notification_deliveries`, preferencias y grupos, sin colas paralelas.
- [x] Cotejar la relación entre grants offline y las entidades de dispositivos globales/tenant.
- [x] Identificar que `outbox_events` está especificada como contrato lógico, pero su tabla física no está demostrada.
- [x] Identificar que el inbox durable de webhooks y el motor general de jobs no tienen entidad física confirmada en el inventario revisado.
- [ ] Obtener esquema/migraciones y evidencia del backend/infraestructura real para cerrar las dependencias compartidas.
- [ ] Seleccionar proveedor de pagos y definir inbox durable; confirmar motor de jobs, workers, permisos y observabilidad.

Evidencia: `docs/AUDITORIA_COTEJO_DEPENDENCIAS_COMPARTIDAS_SAAS_2026-12-20.md`. Auditoría documental; no hay tablas ni servicios implementados ni PostgreSQL ejecutado. M06 permanece bloqueado.


## Decisión de proveedor de pagos SaaS diferida — 20/12/2026

- [x] Registrar que el responsable definirá el proveedor de cobros más adelante; no se selecciona proveedor ni se presupone uno.
- [x] Documentar un contrato neutral de adaptador para mantener desacoplados el dominio de suscripciones/facturación y el protocolo externo.
- [x] Separar lo que puede avanzar sin proveedor (reglas contractuales, períodos, documentos, conciliación interna y puerto lógico) de lo que sí lo requiere (SDK/API, webhooks reales, credenciales, sandbox y cobros productivos).
- [ ] Seleccionar proveedor y completar pruebas de integración cuando el responsable tome esa decisión.

Evidencia: `docs/CONTRATO_NEUTRAL_ADAPTADOR_PAGOS_SAAS_SIN_PROVEEDOR_2026-12-20.md`. La selección diferida no bloquea el diseño provider-neutral, pero los bloqueantes monetarios/fiscales y de seguridad siguen vigentes; M06 no queda habilitado.


## Núcleo contractual y períodos SaaS — especificación neutral — 20/12/2026

- [x] Consolidar atributos semánticos e invariantes de planes versionados, suscripciones, períodos, cargos, documentos, pagos y aplicaciones.
- [x] Separar formalmente estado de servicio, intención de cancelación, período, documento y cobranza.
- [x] Definir renovación como creación de un período nuevo y conservar snapshots históricos.
- [x] Mantener el diseño independiente del proveedor de pagos.
- [ ] Resolver zona horaria/corte, período inicial y anclaje calendario 29–31.
- [ ] Aprobar moneda, precisión, redondeo, fiscalidad, emisor y numeración.
- [ ] Cotejar el modelo con esquema/migraciones ejecutables y cerrar columnas, claves, constraints e índices.
- [ ] Materializar seguridad, servicios y pruebas PostgreSQL; M06 continúa bloqueado hasta aprobar todas las condiciones.

Evidencia: `docs/ESPECIFICACION_NEUTRAL_NUCLEO_CONTRACTUAL_Y_PERIODOS_SAAS_PRE_DDL_2026-12-20.md` y `docs/MATRIZ_COBERTURA_FISICA_PLANO_CONTROL_SAAS_PRE_DDL_2026-12-20.md`. Se trata de cierre documental, no de implementación ni ejecución de pruebas.


## Proyección comercial de suscripción y frontera de acceso — 20/12/2026

- [x] Definir lectura comercial mediante proyección de solo lectura, sin acceso SQL directo al plano de control G/H/GX.
- [x] Establecer resolución de tenant desde identidad y membresía server-side.
- [x] Separar permisos de lectura contractual, descarga documental, cancelación, cambio de plan y gestión de dispositivos/usuarios.
- [x] Excluir secretos, tokens, datos completos de instrumentos y payloads del proveedor.
- [x] Establecer que caché/proyección no autorizan escrituras ni sustituyen grants offline.
- [ ] Mapear capacidades a códigos del catálogo físico y contratos API definitivos.
- [ ] Definir TTL, invalidación, rate limits, observabilidad y disponibilidad.
- [ ] Materializar roles, GRANT/REVOKE, RLS/FORCE RLS, vistas/funciones y pruebas negativas PostgreSQL.
- [ ] Resolver política comercial de cambios de plan y prorrateo, así como retención documental/legal.

Evidencia: `docs/CONTRATO_PROYECCION_COMERCIAL_SUSCRIPCION_SAAS_Y_FRONTERA_ACCESO_PREIMPLEMENTACION_2026-12-20.md` y actualización de `docs/CIERRE_SEGURIDAD_PLANO_CONTROL_SAAS_PRE_DDL.md`. Avance documental; no hay endpoints ni controles ejecutables y M06 permanece bloqueado.


## Comandos contractuales SaaS y autorización — 20/12/2026

- [x] Cotejar permisos SaaS tenant existentes con el catálogo atómico y matriz de segregación.
- [x] Separar consultas/descargas/solicitudes tenant de ejecución contractual privilegiada.
- [x] Especificar solicitud y retiro de cancelación sin borrar historia ni regularizar deuda.
- [x] Limitar cambio de plan a solicitud hasta aprobar fecha efectiva y prorrateo.
- [x] Reservar renovación, conciliación, suspensión/reactivación y retención a servicios de plataforma segregados.
- [x] Registrar la brecha de catálogo para solicitar revisión formal de discrepancias de pago; no se inventó un permiso.
- [ ] Resolver permiso y flujo de revisión de pagos, prorrateo/cambios de plan y disparadores de segregación.
- [ ] Definir contratos API y materializar autorización/RLS/roles con pruebas.

Evidencia: `docs/MATRIZ_COMANDOS_CONTRACTUALES_SAAS_Y_AUTORIZACION_PREIMPLEMENTACION_2026-12-20.md` y referencia añadida a `docs/CATALOGO_ATOMICO_PERMISOS.md`. Cierre documental; no se implementaron comandos ni controles ejecutables. M06 permanece bloqueado.


## Solicitudes de revisión de pagos SaaS — 20/12/2026

- [x] Cerrar la brecha de permiso tenant con `subscription.payment_review.request_own`, limitado a pagos propios y ámbito `self`.
- [x] Definir presentación idempotente de casos, categorías cerradas, evidencia restringida e historial no destructivo.
- [x] Separar estado público del caso, notas internas, acceso JIT, conciliación y resolución privilegiada.
- [ ] Cotejar si el modelo de incidencias existente puede reutilizarse sin mezclar seguridad y soporte comercial.
- [ ] Definir canales, plazos de atención, escalamiento, retención de evidencia y política de adjuntos/antimalware.
- [ ] Materializar permisos, casos, proyecciones, almacenamiento privado, RLS/API y pruebas negativas.

Evidencia: `docs/CONTRATO_SOLICITUDES_REVISION_PAGOS_SAAS_Y_ATENCION_CASOS_PREIMPLEMENTACION_2026-12-20.md` y actualización del catálogo y clasificación técnica. Avance exclusivamente documental; no hay sistema de tickets ni permisos desplegados. M06 permanece bloqueado.


## Cotejo de incidencias de seguridad frente a casos comerciales SaaS — 20/12/2026

- [x] Determinar que `security_alerts` y `security_alert_configuration_incidents` no se reutilizan para reclamos de pagos.
- [x] Reutilizar conceptualmente `audit_events`, `notifications` y `notification_deliveries`, sin duplicar el motor de notificaciones.
- [x] Separar expediente comercial, historial, mensajes públicos/privados y adjuntos del ciclo de vida de alertas de seguridad.
- [ ] Confirmar si existe un sistema externo de tickets/casos que deba integrarse.
- [ ] Definir permisos de consulta/respuesta del comercio, asignación interna, SLA, escalamiento y retención.
- [ ] Verificar DDL, RLS, outbox, jobs, almacenamiento privado y antimalware antes de diseñar tablas o endpoints.

Evidencia: `docs/DECISION_REUTILIZACION_INCIDENCIAS_CASOS_COMERCIALES_SAAS_2026-12-20.md`. Decisión documental; no se crearon entidades ni se implementó un sistema de casos. M06 permanece bloqueado.


## Atención de casos comerciales SaaS — 20/12/2026

- [x] Cotejar que las alertas/incidencias de seguridad no deben reutilizarse como expedientes de reclamos comerciales.
- [x] Definir reutilización conceptual de auditoría y notificaciones compartidas, sujeta a verificación física.
- [x] Especificar workflow lógico de casos, estados, transiciones, triage y asignación separada.
- [x] Separar mensajes públicos, notas internas, adjuntos privados y proyección tenant.
- [x] Documentar idempotencia, concurrencia, notificación post-commit y matriz de fallos.
- [ ] Confirmar si existe un sistema externo de tickets y decidir integración o módulo propio.
- [ ] Aprobar permisos tenant para consulta, respuesta, adjuntos, descarga y reapertura.
- [ ] Definir principales/permisos de plataforma, equipos, prioridad, SLA, horario, escalamiento y reglas de cierre/reapertura.
- [ ] Aprobar retención, legal hold, almacenamiento privado, antimalware, cifrado y proveedor/región.
- [ ] Verificar DDL/RLS/outbox/jobs/notificaciones y ejecutar pruebas PostgreSQL reales antes de cualquier DDL productivo.

Evidencia: `DECISION_REUTILIZACION_INCIDENCIAS_CASOS_COMERCIALES_SAAS_2026-12-20.md`, `CONTRATO_SOLICITUDES_REVISION_PAGOS_SAAS_Y_ATENCION_CASOS_PREIMPLEMENTACION_2026-12-20.md` y `CONTRATO_WORKFLOW_ASIGNACION_MENSAJES_Y_ESCALAMIENTO_CASOS_SAAS_PREIMPLEMENTACION_2026-12-20.md`. Avance documental exclusivamente; no hay sistema de tickets, API, DDL, storage ni servicios implementados. M06 continúa bloqueado.


## Cotejo de permisos para atención de casos comerciales — 20/12/2026

- [x] Verificar que `subscription.payment_review.request_own` cubre solo la presentación de una solicitud propia.
- [x] Confirmar que `subscription.read_own` no implica lectura de casos, mensajes ni adjuntos.
- [x] Detectar y corregir la ausencia de `subscription.payment_review.request_own` en la matriz de segregación.
- [x] Separar permisos funcionales de soporte, autorización de lectura y acceso privilegiado JIT.
- [ ] Aprobar permisos tenant para consulta, respuesta, carga/descarga de evidencia y eventual reapertura.
- [ ] Definir principales/roles y capacidades operativas de plataforma para triage, asignación, mensajes, resolución y cierre.
- [ ] Reconciliar exhaustivamente y automatizar el cotejo de los 203 códigos entre catálogo, matriz técnica y segregación.
- [ ] Verificar físicamente grants/RLS/API y ejecutar pruebas negativas antes de DDL productivo.

Evidencia: `MATRIZ_AUTORIZACION_CASOS_COMERCIALES_SAAS_PRE_DDL_2026-12-20.md`, `MATRIZ_SEGREGACION_POR_PERMISO.md` y `CONTRATO_WORKFLOW_ASIGNACION_MENSAJES_Y_ESCALAMIENTO_CASOS_SAAS_PREIMPLEMENTACION_2026-12-20.md`. Avance documental; no se agregaron códigos ni permisos desplegados. M06 continúa bloqueado.


## Evaluación de ticketing externo frente a módulo propio — 20/12/2026

- [x] Definir condiciones eliminatorias de seguridad, aislamiento multi-tenant, permisos, auditoría, idempotencia, adjuntos, retención, portabilidad y operación.
- [x] Definir frontera de autoridad si se integra ticketing externo: NaturalGestion conserva identidad, permisos y verdad financiera/contractual.
- [x] Definir método de evaluación con prueba de concepto y costo total, sin seleccionar proveedor por inferencia.
- [ ] Inventariar herramientas de tickets/casos ya utilizadas o contratadas fuera del repositorio.
- [ ] Evaluar documentación técnica, plan, contrato, seguridad, residencia, API, webhooks, exportación y costos del producto concreto.
- [ ] Ejecutar prueba de concepto con tenants ficticios y casos negativos antes de decidir integración.
- [ ] Si no existe alternativa que cumpla las condiciones, aprobar expresamente alcance, costo y operación de un módulo propio.

Evidencia: `MARCO_EVALUACION_TICKETING_EXTERNO_VS_MODULO_PROPIO_SAAS_PREIMPLEMENTACION_2026-12-20.md`. No se inspeccionaron cuentas externas ni se seleccionó proveedor. No se implementó módulo ni integración. M06 continúa bloqueado.

## Pruebas de aceptación y seguridad de casos comerciales — 20/12/2026

- [x] Diseñar matriz de 64 escenarios P0/P1 para aislamiento tenant, permisos, workflow, idempotencia, concurrencia, mensajes, notificaciones, adjuntos, JIT, auditoría, separación financiera, integración y recuperación.
- [x] Documentar precondiciones, resultados esperados, evidencia mínima y criterios de salida.
- [x] Distinguir el harness sintético de dos tablas de la futura suite específica de casos comerciales.
- [ ] Aprobar permisos tenant y principales/roles de plataforma para habilitar los casos bloqueados.
- [ ] Aprobar reglas de cierre/reapertura, SLA/escalamiento y política de adjuntos/retención.
- [ ] Aprobar modelo físico y RLS/API; crear fixture de casos comerciales basada en tablas reales.
- [ ] Ejecutar todos los P0 aplicables con rol runtime real y evidencia reproducible en PostgreSQL aislado.
- [ ] Resolver hallazgos críticos/altos y obtener revisión de seguridad antes del piloto.

Evidencia: `MATRIZ_PRUEBAS_ACEPTACION_SEGURIDAD_CASOS_COMERCIALES_SAAS_PRE_DDL_2026-12-20.md`. Los 64 escenarios son propuestas no ejecutadas; no representan PASS ni habilitan M06.

## Contrato físico preliminar de casos comerciales SaaS — 20/12/2026

- [x] Definir un contrato físico candidato neutral a la decisión ticketing externo vs módulo propio.
- [x] Separar caso, historial append-only, mensajes públicos/internos y metadatos de adjuntos como responsabilidades candidatas.
- [x] Documentar claves tenant-safe, referencias al plano de control sin FK supuestas, idempotencia, concurrencia y proyección tenant.
- [x] Definir reutilización conceptual de auditoría/notificaciones sin duplicar cola, outbox ni jobs.
- [ ] Resolver proveedor externo vs módulo propio antes de materializar el modelo.
- [ ] Aprobar permisos tenant y catálogo de principales/equipos/permisos de plataforma.
- [ ] Cotejar DDL real de identidad, pagos/suscripciones, auditoría, notificaciones, outbox y jobs.
- [ ] Aprobar almacenamiento, antimalware, cifrado, región, retención y legal hold antes de habilitar adjuntos.
- [ ] Revisar inventario maestro y aprobar cardinalidad/entidades definitivas.
- [ ] Diseñar DDL/RLS/API, crear harness específico y ejecutar pruebas PostgreSQL aisladas antes de M06.

Evidencia: `CONTRATO_FISICO_PRELIMINAR_CASOS_COMERCIALES_SAAS_PRE_DDL_2026-12-20.md`. Propuesta documental únicamente; no agrega entidades aprobadas, no crea DDL ni habilita M06.


## Matriz consolidada de bloqueantes físicos y decisiones SaaS — 20/12/2026

- [x] Consolidar bloqueantes P0/P1/P2 y estados de evidencia por dominio.
- [x] Separar decisiones funcionales cerradas de decisiones técnicas/proveedor aún abiertas.
- [x] Registrar dependencias compartidas, contradicciones de conteos y gates previos a M06.
- [ ] Reconciliar el conteo canónico de entidades contra el inventario maestro y sus cortes históricos.
- [ ] Cerrar identidad/issuer, principals PostgreSQL, contexto tenant, GRANT y RLS ejecutable.
- [ ] Cerrar integridad relacional, contratos transaccionales, idempotencia y orden real de locks.
- [ ] Verificar o materializar outbox, inbox y motor común de jobs; no duplicar componentes.
- [ ] Cerrar evidencia temporal offline, conciliación de pagos, storage, cifrado, backup/restore y observabilidad.
- [ ] Preparar entornos, migraciones versionadas, CI y harness integral con PostgreSQL real.
- [ ] Obtener revisión y aprobación explícita de M06 antes de generar DDL fuera de un entorno aislado.

Evidencia: `MATRIZ_CONSOLIDADA_BLOQUEANTES_FISICOS_Y_DECISIONES_SAAS_PRE_DDL_2026-12-20.md`. Estado documental; no se ejecutó SQL, no se crearon migraciones y M06 permanece bloqueado.


## Reconciliación del inventario maestro y relaciones — 20/12/2026

- [x] Comparar por nombre exacto la matriz maestra, inventario físico/RLS y manifiesto de 202 entidades.
- [x] Confirmar 202 entidades únicas idénticas, sin faltantes ni duplicados entre esos tres listados.
- [x] Integrar diez filas relacionales explícitas de alertas de seguridad y monedas.
- [x] Confirmar 163 entidades con fila relacional individual, 39 con mención contextual y ninguna sin referencia relacional.
- [x] Verificar fichas específicas posteriores para las cinco entidades antes listadas sin diccionario.
- [ ] Convertir las 39 menciones contextuales en filas propias cuando corresponda o justificar N/A.
- [ ] Cerrar columnas y claves candidatas de todas las FK, con índices de soporte, CHECK/XOR, EXCLUDE y reglas ON DELETE/UPDATE.
- [ ] Completar la matriz RLS entidad × operación × principal y sus pruebas.

Evidencia: `AUDITORIA_RECONCILIACION_INVENTARIO_RELACIONES_202_ENTIDADES_2026-12-20.md`. El total 200 citado en una revisión histórica de archivos/informes no es vigente: la secuencia documentada es 193 → 201 → 202. No se generó DDL, no se ejecutó PostgreSQL y M06 permanece bloqueado.


## Revisión relacional de identidad, tenancy y recuperación — 20/12/2026

- [x] Revisar la auditoría relacional de identidad, tenancy, sesiones, dispositivos y recuperación.
- [x] Incorporar nueve filas individuales a la matriz central, con N/A justificado para las tres entidades raíz y relaciones explícitas para las seis dependientes.
- [x] Actualizar el manifiesto de cobertura: 172 entidades con fila propia y 30 contextuales pendientes, sobre un inventario estable de 202.
- [ ] Resolver identidad externa issuer/subject y estrategia de autenticación antes del DDL.
- [ ] Cerrar actor tipado y metadatos de almacenamiento privado de expedientes de recuperación.
- [ ] Revisar los 30 nombres contextuales restantes por dominio, sin inventar FK ni declarar N/A por omisión.
- [ ] Completar índices de soporte, constraints, RLS/GRANT y pruebas PostgreSQL reales.

Evidencia: `REVISION_FISICA_RELACIONAL_IDENTIDAD_TENANCY_GOBIERNO.md` y sección 17 de `MATRIZ_RELACIONES_CLAVES_FORANEAS_RESTRICCIONES.md`. Avance documental únicamente; no se generó DDL ni se ejecutó PostgreSQL. M06 continúa bloqueado.


## Revisión relacional de catálogo, cumplimiento de venta, cuentas y Club — 20/12/2026

- [x] Revisar las relaciones de `unit_definitions`, `sale_fulfillment_events`, `receivable_adjustments` y `loyalty_programs` contra sus contratos de dominio.
- [x] Incorporar cuatro filas individuales a la matriz central, diferenciando raíz global, hecho de cumplimiento, asiento compensatorio y configuración tenant.
- [x] Actualizar cobertura a 176 entidades con fila propia y 26 contextuales pendientes.
- [ ] Cerrar clave física del catálogo global de unidades y sus dimensiones.
- [ ] Cerrar constraints de cantidad/evidencia de cumplimiento de venta y referencias a archivos privados.
- [ ] Cerrar tuplas, índices y límites agregados de ajustes de cuentas por reversión.
- [ ] Cerrar índices/constraints agregadas de Club, incluyendo acreditaciones que compensan saldo negativo y restauración de lotes por reversión de canje.
- [ ] Continuar con las 26 entidades contextuales restantes y completar RLS/GRANT y pruebas PostgreSQL reales.

Evidencia: `REVISION_FISICA_RELACIONAL_CLUB_BENEFICIOS.md`, `DICCIONARIO_FISICO_CLUB_BENEFICIOS.md`, secciones 13.1.2 y reversos de la matriz relacional, y sección 18 de dicha matriz. Avance documental; no se generó DDL ni se ejecutó PostgreSQL. M06 continúa bloqueado.


## Revisión relacional del plano de control SaaS y continuidad — 20/12/2026

- [x] Revisar las trece entidades de planes, contratos, períodos, facturas, pagos, aplicaciones, eventos, avisos, grants offline, retención, ajustes y backups.
- [x] Incorporar sus relaciones y claves candidatas en la sección 19 de la matriz central.
- [x] Mantener la separación G/H/G/X frente al runtime tenant y documentar reutilización condicional del motor común de jobs.
- [x] Actualizar cobertura a 189 entidades con fila propia y 13 contextuales pendientes.
- [ ] Resolver proveedor/cuenta/ambiente de pagos, conciliación y política de ajustes.
- [ ] Cerrar identidad externa, evidencia temporal offline y prueba de operaciones previas a suspensión.
- [ ] Definir RPO/RTO, proveedor/región, cifrado y custodia/recuperación de claves.
- [ ] Verificar motor de jobs, outbox, notificaciones y correlación entre avisos de plataforma y notificaciones tenant.
- [ ] Revisar las 13 entidades contextuales restantes; cerrar RLS/GRANT y ejecutar pruebas PostgreSQL reales.

Evidencia: `REVISION_FISICA_RELACIONAL_SUSCRIPCIONES_FACTURACION_CONTINUIDAD.md` y sección 19 de la matriz relacional. Avance documental; no se generó DDL ni se ejecutó PostgreSQL. M06 continúa bloqueado.


## Cierre nominal de las 202 entidades de la matriz relacional — 20/12/2026

- [x] Revisar las trece entidades contextuales restantes de importaciones, archivos, informes, notificaciones, auditoría y alertas.
- [x] Incorporar filas individuales en la sección 20 de la matriz central.
- [x] Verificar que las 202 entidades del inventario tengan fila relacional individual y que el listado contextual quede vacío.
- [ ] Cerrar columnas, tipos, PK/UNIQUE/FK y todos los índices de soporte contra diccionarios físicos.
- [ ] Cerrar CHECK/XOR, EXCLUDE, triggers diferibles, concurrencia, idempotencia y reglas ON DELETE/UPDATE.
- [ ] Completar matriz RLS entidad × operación × principal, grants efectivos y pruebas negativas con roles reales.
- [ ] Verificar storage privado, mensajería, antimalware, URLs firmadas, retención legal y consistencia DB/objetos.
- [ ] Ejecutar introspección y pruebas PostgreSQL reales en entorno aislado antes de solicitar aprobación M06.

Evidencia: `DICCIONARIO_FISICO_IMPORTACIONES.md`, `DICCIONARIO_FISICO_PREFERENCIAS_NOTIFICACION.md`, `REVISION_FISICA_RELACIONAL_ARCHIVOS_INFORMES_EXPORTACIONES.md`, `REVISION_FISICA_RELACIONAL_AUDITORIA_SEGURIDAD_ALERTAS_NOTIFICACIONES.md` y sección 20 de la matriz central. Cobertura nominal documental completa; no hay DDL ejecutable ni pruebas PostgreSQL. M06 continúa bloqueado.


## Auditoría de cobertura RLS de las 202 entidades — 20/12/2026

- [x] Comparar por nombre exacto la matriz RLS con las 202 entidades maestras.
- [x] Confirmar 13 filas individualizadas y enumerar las 189 entidades aún agrupadas por reglas generales/de familia.
- [x] Documentar brechas por SELECT, INSERT, UPDATE y DELETE sin inventar predicados ni grants.
- [ ] Completar matriz entidad × operación × principal para las 202 entidades.
- [ ] Definir `USING`, `WITH CHECK`, roles/grants, alcance de sucursal y funciones privilegiadas por tabla.
- [ ] Conciliar permisos atómicos de negocio con identidades técnicas de PostgreSQL y workers.
- [ ] Implementar y probar RLS efectivo con roles equivalentes a producción, sin BYPASSRLS ni propiedad de tablas.
- [ ] Ejecutar pruebas negativas de aislamiento, cambio de contexto, sucursal, privilegios y concurrencia antes de M06.

Evidencia: `AUDITORIA_COBERTURA_RLS_202_ENTIDADES_2026-12-20.md` y sección 6 de `MATRIZ_POLITICAS_RLS.md`. Estado documental; no se crearon policies SQL ni grants y no se ejecutó PostgreSQL. M06 permanece bloqueado.


## Individualización RLS del dominio de identidad — 20/12/2026

- [x] Desglosar SELECT/INSERT/UPDATE/DELETE para veinte entidades adicionales de identidad, roles, alcances, invitaciones, titularidad, recuperación, sesiones y dispositivos.
- [x] Diferenciar tablas tenant T/B/H de expedientes/sesiones/dispositivos G/X.
- [x] Actualizar la cobertura de 13 a 33 entidades individualizadas; 169 permanecen agrupadas.
- [ ] Traducir la intención a predicados SQL `USING` y `WITH CHECK` y roles/grants concretos.
- [ ] Resolver principales de plataforma/servicio y estrategia durable issuer/subject.
- [ ] Ejecutar pruebas positivas/negativas de recuperación, membresías, autoelevación, sesiones, dispositivos y contexto tenant con PostgreSQL real.

Evidencia: sección 7 de `MATRIZ_POLITICAS_RLS.md` y `AUDITORIA_COBERTURA_RLS_202_ENTIDADES_2026-12-20.md`. Especificación documental; no hay policies SQL ni grants desplegados. M06 continúa bloqueado.


## Individualización RLS de catálogo, precios y costos — 20/12/2026

- [x] Desglosar SELECT/INSERT/UPDATE/DELETE para diecinueve entidades de catálogo, unidades, precios e inventario de costos.
- [x] Diferenciar catálogo global, entidades tenant/sucursal, versiones publicadas y ledgers append-only.
- [x] Actualizar cobertura de 33 a 52 entidades individualizadas; 150 permanecen agrupadas.
- [ ] Traducir la intención a predicados SQL `USING`/`WITH CHECK`, roles y grants concretos.
- [ ] Cerrar permisos sensibles de costos/márgenes y alcance de sucursal.
- [ ] Ejecutar pruebas negativas de publicación, modificación de snapshots, costeo y aislamiento con PostgreSQL real.

Evidencia: sección 8 de `MATRIZ_POLITICAS_RLS.md` y `AUDITORIA_COBERTURA_RLS_202_ENTIDADES_2026-12-20.md`. Especificación documental; no hay policies SQL ni grants desplegados. M06 continúa bloqueado.


## Individualización RLS de inventario, reservas y transferencias — 20/12/2026

- [x] Desglosar SELECT/INSERT/UPDATE/DELETE para dieciocho entidades de inventario, conteos, reservas y transferencias.
- [x] Distinguir acceso por sucursal, permisos de origen/destino y eventos append-only.
- [x] Actualizar cobertura de 52 a 70 entidades individualizadas; 132 permanecen agrupadas.
- [ ] Traducir la intención a predicados SQL, roles/grants y funciones de dominio.
- [ ] Probar con concurrencia los ajustes, reservas, despachos, recepciones y resoluciones de diferencias.
- [ ] Ejecutar pruebas negativas de sucursal no autorizada y transferencias con origen/destino cruzados en PostgreSQL real.

Evidencia: sección 9 de `MATRIZ_POLITICAS_RLS.md` e inventario físico/perfiles RLS. Especificación documental; no hay policies SQL ni grants desplegados. M06 continúa bloqueado.


## Individualización RLS de cajas, fondos y conciliación — 20/12/2026

- [x] Desglosar SELECT/INSERT/UPDATE/DELETE para veinte entidades de caja, arqueos, transferencias internas, cuentas de fondos y conciliación.
- [x] Diferenciar cuentas business/branch y autorización sobre origen/destino.
- [x] Actualizar cobertura de 70 a 90 entidades individualizadas; 112 permanecen agrupadas.
- [ ] Traducir la intención a predicados SQL, roles/grants y funciones de dominio.
- [ ] Probar sesiones de caja, cierres, arqueos, transferencias y conciliación bajo concurrencia.
- [ ] Ejecutar pruebas negativas de acceso consolidado, sucursal y cuentas de fondos en PostgreSQL real.

Evidencia: sección 10 de `MATRIZ_POLITICAS_RLS.md` e inventario físico/perfiles RLS. Especificación documental; no hay policies SQL ni grants desplegados. M06 continúa bloqueado.


## Individualización RLS del Club de Beneficios — 20/12/2026

- [x] Desglosar SELECT/INSERT/UPDATE/DELETE para las once entidades del Club.
- [x] Diferenciar configuración tenant, historial append-only, ledger/lotes/consumos, canjes y workers de expiración.
- [x] Actualizar cobertura de 90 a 101 entidades individualizadas; 101 permanecen agrupadas.
- [ ] Traducir la intención a predicados SQL, roles/grants y funciones de dominio.
- [ ] Probar acreditaciones que compensan deuda, FEFO, reversión de canje, concurrencia e idempotencia con PostgreSQL real.
- [ ] Verificar que canjes offline se rechacen y que ventas offline solo acrediten puntos tras aceptación del servidor.

Evidencia: sección 11 de `MATRIZ_POLITICAS_RLS.md`, diccionario y revisión relacional del Club. Especificación documental; no hay policies SQL ni grants desplegados. M06 continúa bloqueado.


## Individualización RLS de catálogo público, pedidos, entregas y producción — 20/12/2026

- [x] Desglosar SELECT/INSERT/UPDATE/DELETE para diecinueve entidades de catálogo público, pedidos web, entregas, recetas, combos y producción.
- [x] Separar proyección pública de acceso tenant directo y conservar snapshots/historiales.
- [x] Actualizar cobertura de 101 a 120 entidades individualizadas; 82 permanecen agrupadas.
- [ ] Traducir la intención a predicados SQL, roles/grants y funciones de dominio.
- [ ] Probar publicación pública, aceptación parcial, entrega, conversión a venta y producción con aislamiento de sucursal.
- [ ] Ejecutar pruebas negativas de acceso público a datos privados y de manipulación de snapshots en PostgreSQL real.

Evidencia: sección 12 de `MATRIZ_POLITICAS_RLS.md` e inventario físico/perfiles RLS. Especificación documental; no hay policies SQL ni grants desplegados. M06 continúa bloqueado.


## Individualización RLS de compras, ventas, recepciones y devoluciones — 20/12/2026

- [x] Desglosar SELECT/INSERT/UPDATE/DELETE para veintitrés entidades de proveedores, clientes, compras, recepciones, ventas, cobros iniciales, cumplimiento y reversiones.
- [x] Separar documentos confirmados, snapshots, eventos append-only y compensaciones financieras/físicas.
- [x] Actualizar cobertura de 120 a 143 entidades individualizadas; 59 permanecen agrupadas.
- [ ] Traducir la intención a predicados SQL, roles/grants y funciones de dominio.
- [ ] Probar autorización de venta/devolución/reversión, evidencia de entrega, cobro sin cliente y límites de stock/costo en PostgreSQL real.
- [ ] Ejecutar pruebas negativas de sucursal, doble reintegro y modificación de snapshots.

Evidencia: sección 13 de `MATRIZ_POLITICAS_RLS.md` e inventario físico/perfiles RLS. Especificación documental; no hay policies SQL ni grants desplegados. M06 continúa bloqueado.


## Individualización RLS de crédito, cuentas corrientes, pagos y gastos — 20/12/2026

- [x] Desglosar SELECT/INSERT/UPDATE/DELETE para veinticuatro entidades de crédito, promesas, cuentas por cobrar/pagar, cobros, pagos a proveedores, ledgers y gastos.
- [x] Separar autorización puntual, permisos de gestión y efectos financieros append-only.
- [x] Actualizar cobertura de 143 a 167 entidades individualizadas; 35 permanecen agrupadas.
- [ ] Traducir la intención a predicados SQL, roles/grants y funciones de dominio.
- [ ] Probar límites de crédito/mora, autorización especial, promesas, pagos parciales, aplicaciones cruzadas y reversos con PostgreSQL real.
- [ ] Ejecutar pruebas negativas de sucursal, cliente/proveedor cruzado y sobreaplicación concurrente.

Evidencia: sección 14 de `MATRIZ_POLITICAS_RLS.md` e inventario físico/perfiles RLS. Especificación documental; no hay policies SQL ni grants desplegados. M06 continúa bloqueado.


## Cierre nominal de filas RLS para las 202 entidades — 20/12/2026

- [x] Individualizar las 35 entidades restantes de SaaS, importaciones, archivos, informes, notificaciones, sincronización, alertas y moneda global.
- [x] Completar una fila por entidad con intención SELECT/INSERT/UPDATE/DELETE.
- [x] Verificar 202/202 entidades con fila individual y 0 agrupadas únicamente por familia.
- [ ] Traducir cada intención a policies SQL con `USING`/`WITH CHECK`, roles/grants y funciones privilegiadas.
- [ ] Verificar la existencia de tablas/columnas/índices contra DDL e introspección PostgreSQL.
- [ ] Ejecutar pruebas positivas/negativas con roles reales, concurrencia, contexto de tenant, workers, storage, sync y estado SaaS.
- [ ] Obtener revisión de seguridad y aprobación explícita de M06 antes de DDL productivo.

Evidencia: sección 15 de `MATRIZ_POLITICAS_RLS.md` y `AUDITORIA_COBERTURA_RLS_202_ENTIDADES_2026-12-20.md`. Cobertura nominal documental completa; no hay policies SQL ni grants desplegados. M06 continúa bloqueado.


## Decisión de arquitectura del contexto RLS — 20/12/2026

- [x] Revisar el límite de confianza de GUC/SET LOCAL y la demostración sintética de su modificación desde SQL arbitrario.
- [x] Documentar alternativas: GUC simple, contexto firmado validado por PostgreSQL y principal/credencial por tenant.
- [x] Definir controles comunes y pruebas de aceptación para un prototipo representativo.
- [ ] Resolver si la frontera RLS debe resistir SQL arbitrario/inyección bajo la credencial runtime común, sin compromiso completo del proceso API.
- [ ] Según decisión, prototipar y comparar el mecanismo elegido; validar ACL, funciones, pool, revocación, rotación y workers.
- [ ] Ejecutar pruebas con roles y esquema físico reales antes de M06.

Documento: DECISION_ARQUITECTURA_CONTEXTO_RLS_AUTENTICADO.md. No se generó SQL, no se crearon roles ni policies; M06 continúa bloqueado.


## Decisión adoptada sobre resistencia del contexto RLS — 20/12/2026

- [x] Adoptar como requisito que RLS resista SQL arbitrario/inyección bajo la credencial runtime común, si el proceso/host API no está comprometido.
- [x] Descartar GUC simple como única barrera cross-tenant.
- [x] Elegir contexto firmado validado por PostgreSQL (B) como primera alternativa a prototipar.
- [x] Exigir comparación técnica con roles/credenciales separados por tenant (C).
- [ ] Especificar claims, canonicalización, expiración, nonce, revocación y rotación.
- [ ] Diseñar custodia de claves y verificador PostgreSQL con privilegios mínimos, sin exponer secretos al runtime SQL ordinario.
- [ ] Probar pool, workers, operaciones offline, funciones privilegiadas y revocación con roles reales.
- [ ] Comparar B vs. C con evidencia de aislamiento, operación, rendimiento y recuperación.
- [ ] Aprobar mecanismo final y revisión de seguridad antes de DDL/M06.

Evidencia: `DECISION_ARQUITECTURA_CONTEXTO_RLS_AUTENTICADO.md`. Decisión de requisito y orden de prototipado; no es implementación final, no selecciona proveedor/custodia de claves, no genera DDL ni habilita M06.


## Plan de prototipo comparativo de contexto RLS — 20/12/2026

- [x] Documentar modelo de amenazas para SQL arbitrario bajo runtime y límites ante compromiso completo de API.
- [x] Definir claims candidatos, canonicalización, firma asimétrica como hipótesis a evaluar, verificación fail-closed, ACL y protección de claves.
- [x] Incorporar revocación/versionado, pool, transacciones, workers y operaciones offline al alcance de evaluación.
- [x] Definir pruebas negativas B01–B12, C01–C04 y escenario de compromiso API X01.
- [ ] Implementar prototipo aislado B y comprobar soporte criptográfico PostgreSQL seguro.
- [ ] Implementar prototipo aislado C y demostrar que runtime no puede asumir roles de otros tenants.
- [ ] Ejecutar pruebas reproducibles con RLS forzado, roles reales y datos multi-tenant.
- [ ] Medir rendimiento y comparar operación, revocación, rotación, recuperación y escalabilidad.
- [ ] Seleccionar mecanismo final mediante ADR y revisión de seguridad; mantener M06 bloqueado hasta aprobación expresa.

Evidencia: `PLAN_PROTOTIPO_CONTEXTO_RLS_FIRMADO_VS_ROLES_TENANT.md`. Plan documental; no se implementaron funciones, claves, roles ni DDL y no se ejecutó PostgreSQL.


## Viabilidad criptográfica del prototipo RLS — 21/12/2026

- [x] Verificar que `pgcrypto` proporciona HMAC y que su módulo PGP no soporta firma digital asimétrica.
- [x] Registrar B1 (HMAC-SHA-256) como primera candidata concreta, con clave inaccesible al rol runtime y función verificadora mínima.
- [x] Registrar vinculación del sobre a backend PID y transaction ID para impedir replay entre transacciones/conexiones.
- [x] Registrar que `pgsodium` no se adopta por defecto debido a la deprecación anunciada en Supabase.
- [ ] Confirmar compatibilidad/availability de `pgcrypto` en la versión y proveedor PostgreSQL finalmente elegidos.
- [ ] Prototipar almacén protegido de clave, ACL y función verificadora fail-closed.
- [ ] Ejecutar pruebas de alteración, replay, rotación, revocación, RLS y pool con roles reales.
- [ ] Decidir si el riesgo de clave compartida presente en DB es aceptable; si no, evaluar B2 o C.
- [ ] Comparar B1/B2/C y aprobar mecanismo final antes de DDL/M06.

Evidencia: `PLAN_PROTOTIPO_CONTEXTO_RLS_FIRMADO_VS_ROLES_TENANT.md` y `DECISION_ARQUITECTURA_CONTEXTO_RLS_AUTENTICADO.md`. Investigación documental; no se ejecutó PostgreSQL ni se implementó criptografía, funciones o roles.


## Contrato del verificador HMAC para RLS — 21/12/2026

- [x] Definir la secuencia API–DB dentro de una transacción y el sobre firmado con claims mínimos.
- [x] Definir vinculación a backend PID y transaction ID para impedir replay entre conexiones/transacciones.
- [x] Especificar la interfaz lógica de verificación, salida tipada y comportamiento fail-closed.
- [x] Separar roles lógicos runtime, propietario NOLOGIN del verificador, administración de claves, migraciones y operaciones de plataforma.
- [x] Documentar registro/rotación/revocación de claves, acceso mínimo a estado de membresía y controles de SECURITY DEFINER.
- [x] Definir 18 pruebas de aceptación específicas H01–H18 y criterios de descarte de B1.
- [ ] Convertir el contrato en prototipo aislado sin migraciones de dominio.
- [ ] Revisar si el propietario NOLOGIN y el modelo de clave DB cumplen el threat model y las restricciones del proveedor.
- [ ] Ejecutar las 18 pruebas con roles reales, dos o más tenants y pool representativo.
- [ ] Comparar B1 con B2 (si extensión asimétrica aceptable) y C; aprobar decisión final por ADR.

Evidencia: `CONTRATO_VERIFICADOR_CONTEXTO_HMAC_RLS_PRE_DDL.md`. Especificación lógica pre-DDL; no se crearon roles, tablas, funciones ni policies y no se ejecutó PostgreSQL. M06 continúa bloqueado.


## Requisito adicional de comparación constante para B1 — 21/12/2026

- [x] Identificar que pgcrypto proporciona cálculo HMAC, pero no documenta una primitiva de verificación MAC con comparación constant-time.
- [x] Agregar comparación constant-time y de longitud fija como gate obligatorio; no asumir seguridad temporal de la igualdad bytea/SQL.
- [ ] Identificar una implementación de comparación constant-time mantenida y permitida por el proveedor.
- [ ] Revisar su código/implementación y probar longitud, errores, tiempos y comportamiento bajo carga.
- [ ] Descartar B1 si no puede garantizarse comparación constant-time; evaluar B2 o C sin volver a GUC simple.

Evidencia: `CONTRATO_VERIFICADOR_CONTEXTO_HMAC_RLS_PRE_DDL.md` y `PLAN_PROTOTIPO_CONTEXTO_RLS_FIRMADO_VS_ROLES_TENANT.md`. Requisito documental; no se implementó comparador ni se ejecutó PostgreSQL.


## Auditoría estática de la fixture RLS/GUC — 21/12/2026

- [x] Revisar los siete archivos de la fixture PostgreSQL existente.
- [x] Confirmar que la fixture es baseline sintético de GUC simple y que la prueba de spoofing demuestra el cambio de tenant visible bajo SQL arbitrario.
- [x] Separar explícitamente el trigger diferido de integridad del futuro verificador autenticado de contexto.
- [x] Documentar las brechas de cobertura, ACL, superficie criptográfica, runner y ausencia de ejecución.
- [ ] Resolver el gate de comparación MAC constant-time mantenida y soportada por el proveedor antes de implementar B1.
- [ ] Revisar la advertencia oficial de canal lateral de pgcrypto y demostrar que la ruta HMAC concreta satisface el modelo de amenaza; el comparador constant-time aislado no basta.
- [ ] Definir wire format/parser estricto y diseñar una fixture nueva, separada de la baseline GUC.
- [ ] Probar verificador, claves, ACL, revocación, replay, pool y RLS con dos o más tenants y PostgreSQL real.
- [ ] Comparar B1/B2/C y mantener M06 bloqueado hasta evidencia y aprobación explícita.

Evidencia: `docs/AUDITORIA_FIXTURE_RLS_GUC_Y_GATES_PROTOTIPO_2026-12-21.md`, sección 12 y 11.8 de `docs/PLAN_PROTOTIPO_CONTEXTO_RLS_FIRMADO_VS_ROLES_TENANT.md`, y `docs/CONTRATO_VERIFICADOR_CONTEXTO_HMAC_RLS_PRE_DDL.md`. Revisión estática e investigación documental; no se ejecutó PostgreSQL ni se generó DDL productivo.


## Evaluación preliminar B2 vs. C — 21/12/2026

- [x] Evaluar candidatos públicos de verificación asimétrica PostgreSQL y documentar compatibilidad/mantenimiento no demostrados.
- [x] Evaluar modelo C con login autenticado independiente por tenant; descartar el patrón de runtime común miembro de todos los roles.
- [x] Identificar que C tenant-only no cubre el aislamiento de sucursal requerido.
- [x] Documentar matriz preliminar B2/C y nuevas pruebas de pooling, revocación, workers y alcance.
- [ ] Revisar código/cadena de suministro de `pg_ecdsa_verify` y confirmar compatibilidad con el PostgreSQL/proveedor que se elija.
- [ ] Diseñar fixture C tenant-only aislada y verificar que no exista cambio de rol ni contaminación de pool.
- [ ] Diseñar y probar la frontera de sucursal compatible con C, o demostrar un B2 soportado.
- [ ] Ejecutar pruebas con PostgreSQL real, dos o más tenants y sucursales, pool representativo y evidencia reproducible.
- [ ] Comparar rendimiento/costo operativo y emitir ADR antes de cualquier DDL productivo/M06.

Evidencia: `docs/EVALUACION_PRELIMINAR_B2_FIRMA_ASIMETRICA_VS_C_ROLES_TENANT_2026-12-21.md` y sección 13 de `docs/PLAN_PROTOTIPO_CONTEXTO_RLS_FIRMADO_VS_ROLES_TENANT.md`. Investigación documental; no se instaló extensión ni se ejecutó PostgreSQL.


## Auditoría de código B2 y diseño de fixture C — 21/12/2026

- [x] Inspeccionar estáticamente `pg_ecdsa_verify` 1.2.4 y su crate ECDSA subyacente.
- [x] Corregir el estado de compatibilidad: fuente PG13–18; CI de extensión aún configurado en PG17.
- [x] Documentar riesgos de parsing de clave/firma, rutas panic, aritmética criptográfica propia y cobertura CI incompleta.
- [x] Diseñar fixture C tenant-only, roles conceptuales, pruebas de pool, revocación, SET ROLE y manipulación GUC.
- [x] Mantener explícito que C tenant-only no satisface aislamiento de sucursal frente a SQL arbitrario.
- [ ] Obtener revisión criptográfica independiente o descartar B2-ECDSA.
- [ ] Reproducir build/test PG18 y añadir pruebas adversarias/fuzzing/vectores de referencia.
- [ ] Confirmar proveedor PostgreSQL y soporte para extensiones nativas.
- [ ] Implementar y ejecutar fixture C en entorno PostgreSQL descartable.
- [ ] Resolver aislamiento de sucursal y comparar costo/rendimiento B2/C.
- [ ] Emitir ADR y obtener revisión de seguridad antes de DDL productivo/M06.

Evidencia: `docs/AUDITORIA_CODIGO_PG_ECDSA_VERIFY_Y_DISENO_FIXTURE_C_2026-12-21.md`. Avance estático/documental; no se compiló código ni se ejecutó PostgreSQL. M06 continúa bloqueado.


## Diseño de aislamiento de sucursal para alternativa C — 21/12/2026

- [x] Confirmar que C tenant-only no satisface el requisito de aislamiento sucursal ante SQL arbitrario.
- [x] Definir C1 como candidato de principal/login fijo por tenant+sucursal, con `session_user` y pools segregados.
- [x] Descartar GUC branch libre, filtro solo API y membresías a múltiples roles de sucursal como garantías equivalentes.
- [x] Diseñar pruebas C-O…C-W para acceso cruzado, pool, revocación, consolidación y transferencias.
- [ ] Confirmar soporte de proveedor/pooler para múltiples identidades PostgreSQL por sucursal.
- [ ] Diseñar mapeo protegido de principal a tenant/sucursal y policies por familia.
- [ ] Resolver informes consolidados y transferencias entre sucursales sin principal runtime global.
- [ ] Implementar y ejecutar fixture C1 en PostgreSQL aislado.
- [ ] Comparar C1 con B2 y aprobar ADR/revisión de seguridad antes de M06.

Evidencia: sección 7 de `docs/AUDITORIA_CODIGO_PG_ECDSA_VERIFY_Y_DISENO_FIXTURE_C_2026-12-21.md`. Diseño documental; no se implementó ni ejecutó PostgreSQL. M06 continúa bloqueado.


## Identidad DB por membresía+sucursal y crosswalk de entidades — 21/12/2026

- [x] Auditar 202 entidades del diccionario y 202 políticas RLS.
- [x] Detectar/documentar 26 diferencias de clasificación entre ambos documentos.
- [x] Determinar que C1 tenant+sucursal no representa permisos diferentes por membresía.
- [x] Definir C1b como principal fijo por tenant+membresía+sucursal, sujeto a proveedor/pooler.
- [x] Definir reglas para T compartido con permisos, B branch-scoped, históricos heredados, integraciones y operaciones cruzadas.
- [x] Definir C-X1…C-X18 para probar membresías, sucursales, pool, revocación, workers, informes y offline.
- [x] Conciliar las 26 diferencias iniciales de scope; crosswalk final 202/202, cero diferencias documentales restantes.
- [ ] Resolver entidades H/T y X/T que contienen origen branch.
- [ ] Confirmar autenticación PostgreSQL por principal individual y preservar session_user.
- [ ] Definir policies/grants DB por permiso y revisar SECURITY DEFINER.
- [ ] Ejecutar fixture C1b en PostgreSQL aislado.
- [ ] Comparar C1b con B2 y aprobar ADR/revisión de seguridad antes de M06.

Evidencia: `docs/MATRIZ_SCOPE_SUCURSAL_IDENTIDAD_MEMBRESIA_RLS_2026-12-21.md`. Diseño documental; sin DDL, sin principals y sin pruebas ejecutadas.


## Autorización DB por permiso en C1b — 21/12/2026

- [x] Especificar principal fijo por tenant+membresía+sucursal y validación de permisos efectivos.
- [x] Definir separación de filas T/B/H/X, acciones SQL y columnas sensibles.
- [x] Documentar riesgo SECURITY DEFINER, grants PUBLIC, revocación de sesiones y pool.
- [x] Agregar casos P-A…P-L para autorización por membresía y permisos.
- [ ] Seleccionar proveedor/pooler y mecanismo de identidad individual.
- [ ] Elegir registro protegido de principals o alternativa segura.
- [ ] Definir mapa tabla/acción→permiso y estrategia de datos sensibles por columna.
- [ ] Ejecutar C-X1…C-X18 y P-A…P-L con PostgreSQL real.
- [ ] Comparar C1b con B2; revisión de seguridad y ADR antes de M06.

Evidencia: `ESPECIFICACION_AUTORIZACION_DB_C1B_MEMBRESIA_SUCURSAL_PRE_DDL_2026-12-21.md`. Sin DDL ni pruebas ejecutadas.


## Seguridad RLS: evaluación operativa C1b

Se agregó la evaluación documental `docs/EVALUACION_OPERATIVA_C1B_POOLING_REVOCACION_CONTAMINACION_2026-12-21.md`. El principal C1b debe mantenerse como usuario backend autenticado individual. Pooling de transacción solo es candidato si los backends permanecen separados por login; usuario backend forzado común queda descartado. La revocación debe cerrar sesiones existentes y denegar la siguiente sentencia dentro de un SLA aún pendiente. Gates C-POOL-01…C-POOL-10 agregados. Sin proveedor seleccionado ni prueba PostgreSQL ejecutada; C1b no aprobado y M06 bloqueado.

## Evaluación de proveedores PostgreSQL — C1b

Se creó `docs/MATRIZ_REQUISITOS_PROVEEDORES_POSTGRESQL_POOLING_C1B_2026-12-21.md`, con gates G-01…G-12, criterios de identidad/pooling/revocación/RLS/capacidad/continuidad/costos/portabilidad y preguntas estándar para proveedores. Neon, Supabase, AWS RDS Proxy y Google Cloud SQL aparecen únicamente como referencias documentales preliminares; no constituyen selección ni recomendación. La aprobación exige pruebas reales de session_user, alternancia de principals y revocación con sesiones abiertas. Sin proveedor elegido, sin DDL y sin PostgreSQL ejecutado. C1b/B2 siguen pendientes y M06 bloqueado.