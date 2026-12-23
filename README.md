# NaturalGestion

Plataforma de gestión comercial para dietéticas y comercios de productos naturales.

## Objetivo

Construir primero una aplicación de gestión comercial reducida y funcional para un solo comercio. NaturalClaus se utiliza como referencia funcional, pero este repositorio mantiene código, configuración, secretos y procesos completamente independientes. No se modifica el repositorio de NaturalClaus.

## Principios del MVP

- **Independencia:** no modificar ni depender del repositorio de NaturalClaus.
- **Alcance inicial:** un comercio y una sucursal.
- **Prioridad:** entregar funciones que puedan probarse, evitando ampliar la documentación antes de construir.
- **Simplicidad:** interfaz web adaptable a PC y teléfono.
- **Evolución gradual:** incorporar backend, usuarios, sucursales, Android y sincronización solo cuando el núcleo comercial esté probado.

## Alcance funcional

### Funciones incorporadas al MVP local
- Interfaz adaptable a PC y teléfono, con modo claro y modo oscuro (preferencia guardada en el navegador).
- Alta y edición de productos con código, costo, precio y stock mínimo.
- Consulta de existencias y ajuste manual de stock.
- Registro de compras por proveedor, con ingreso de stock y actualización del costo promedio ponderado.
- Historial de compras y exportación CSV.
- Registro de ventas con varios productos y descuento automático de existencias.
- Clientes con nombre, teléfono y búsqueda.
- Ventas asociadas a clientes, con importe recibido y saldo pendiente en cuenta corriente.
- Registro de cobros parciales y saldos a favor por pagos superiores a la deuda.
- Historial de movimientos de cuenta corriente y exportación CSV.
- Apertura y cierre de caja, con saldo inicial, efectivo teórico, importe contado y diferencia.
- Ingresos y egresos manuales de caja, con concepto y exportación CSV.
- Registro automático en caja de cobros en efectivo de ventas y de cuenta corriente; se exige caja abierta para esos cobros.
- Historial de sesiones y cierres de caja.
- Historial de ventas y exportación CSV.
- Informes por período: total vendido, cobrado al momento de la venta, saldo dejado a cuenta al vender, cantidad de operaciones, ticket promedio y unidades.
- Ranking de productos por cantidad e importe vendido y resumen de ventas por día.
- Consulta de saldos actuales de clientes, distinguiendo deuda y crédito a favor.
- Exportación CSV del informe del período.
- Respaldo y restauración de datos mediante archivo JSON, incluyendo clientes, cuentas corrientes y movimientos de caja.

### Próximas etapas
Pruebas de uso con datos ficticios y mejoras según resultados. Más adelante se evaluará backend y sincronización. Club de beneficios, SaaS y multiempresa quedan fuera del MVP inicial.

## Arquitectura de la primera entrega

La primera versión es una aplicación web estática (HTML, CSS y JavaScript) que guarda los datos en el almacenamiento local del navegador (`localStorage`). No requiere instalación de servidor ni servicios pagos. Esta modalidad permite validar los flujos comerciales, pero los datos quedan limitados al navegador y dispositivo utilizados; no hay sincronización ni respaldo automático en la nube. La aplicación ofrece exportación e importación manual de respaldos.

## Estado

**MVP local en evolución.** Ya existe una aplicación web en `index.html` con productos, stock, compras con costo promedio ponderado, ventas, clientes, cuenta corriente, cobros, caja con aperturas/movimientos/cierres, informes por período, historiales y respaldo/restauración local. Es una primera base funcional, todavía no una versión productiva: requiere pruebas de uso, validación de reglas comerciales y mejoras de seguridad/continuidad antes de guardar información crítica. El trabajo documental SaaS previo queda como referencia futura y no bloquea este MVP.

Consultar:
- [Roadmap](docs/ROADMAP.md)
- [Matriz inicial de roles y permisos](docs/MATRIZ_ROLES_PERMISOS.md)
- [Matriz de permisos iniciales para plantillas de roles](docs/MATRIZ_PERMISOS_INICIALES_PLANTILLAS.md)
- [Matriz técnica de clasificación de permisos](docs/MATRIZ_TECNICA_CLASIFICACION_PERMISOS.md)
- [Matriz de segregación mínima por permiso](docs/MATRIZ_SEGREGACION_POR_PERMISO.md)
- [Matriz de disparadores y persistencia de aprobaciones por operación](docs/MATRIZ_DISPARADORES_APROBACIONES_POR_OPERACION.md)
- [Contratos tipados de cancelación de venta y reversión de pago a proveedor](docs/CONTRATOS_TIPADOS_REVERSOS_VENTA_Y_PAGO_PROVEEDOR.md)
- [Auditoría integral pre-DDL de entidades, permisos y reversos](docs/AUDITORIA_INTEGRAL_PRE_DDL_2026-12-18.md)
- [Plan de generación de migraciones PostgreSQL](docs/PLAN_GENERACION_MIGRACIONES_POSTGRESQL.md)
- [Auditoría de pendientes reales de diccionarios físicos](docs/AUDITORIA_PENDIENTES_REALES_DICCIONARIOS_FISICOS_2026-12-18.md)
- [Auditoría de cobertura de columnas — identidad y tenancy](docs/AUDITORIA_COBERTURA_COLUMNAS_IDENTIDAD_2026-12-18.md)
- [Auditoría de cobertura de columnas — catálogo, precios y costos](docs/AUDITORIA_COBERTURA_COLUMNAS_CATALOGO_PRECIOS_COSTOS_2026-12-18.md)
- [Auditoría de cobertura de columnas — inventario, conteos, reservas y transferencias](docs/AUDITORIA_COBERTURA_COLUMNAS_INVENTARIO_TRANSFERENCIAS_2026-12-18.md)
- [Auditoría de cobertura — compras, proveedores, recepciones, devoluciones y pagos](docs/AUDITORIA_COBERTURA_COMPRAS_PROVEEDORES_RECEPCIONES_PAGOS_2026-12-18.md)
- [Auditoría de claves candidatas, FK compuestas e índices — compras, inventario, costos y fondos](docs/AUDITORIA_CLAVES_CANDIDATAS_FK_E_INDICES_COMPRAS_2026-12-18.md)
- [Matriz de índices de soporte FK — compras, inventario, costos y fondos](docs/MATRIZ_INDICES_SOPORTE_FK_COMPRAS_INVENTARIO_COSTOS_FONDOS_2026-12-18.md)
- [Contratos de integridad agregada — compras, pagos y costos](docs/CONTRATOS_INTEGRIDAD_AGREGADA_COMPRAS_PAGOS_COSTOS.md)
- [Registro versionado de políticas de segregación](docs/REGISTRO_VERSIONADO_POLITICAS_SEGREGACION.md)
- [Diccionario físico de gobierno de identidad y sesiones](docs/DICCIONARIO_FISICO_GOBIERNO_IDENTIDAD_SESIONES.md)
- [Revisión física relacional de identidad y gobierno](docs/REVISION_FISICA_RELACIONAL_IDENTIDAD_TENANCY_GOBIERNO.md)
- [Inventario físico y perfiles RLS](docs/INVENTARIO_FISICO_Y_PERFILES_RLS.md)
- [Catálogo atómico de permisos](docs/CATALOGO_ATOMICO_PERMISOS.md)
- [Diccionario físico del núcleo de identidad y tenant](docs/DICCIONARIO_FISICO_CORE_IDENTIDAD_TENANCY.md)
- [Ficha física de configuración del comercio (`business_settings`)](docs/DICCIONARIO_FISICO_CONFIGURACION_COMERCIO.md)
- [Ficha física de configuración por sucursal (`branch_settings`)](docs/DICCIONARIO_FISICO_CONFIGURACION_SUCURSAL.md)
- [Diccionario físico de gobierno de identidad, titularidad, invitaciones y sesiones](docs/DICCIONARIO_FISICO_GOBIERNO_IDENTIDAD_SESIONES.md)
- [Identidad, titularidad y recuperación](docs/IDENTIDAD_TITULARIDAD_Y_RECUPERACION.md)
- [Seguridad, autenticación, sesiones y RLS](docs/SEGURIDAD_AUTENTICACION_SESIONES_RLS.md)
- [Matriz de políticas RLS](docs/MATRIZ_POLITICAS_RLS.md)
- [Inventario físico y perfiles RLS por entidad](docs/INVENTARIO_FISICO_Y_PERFILES_RLS.md)
- [Arquitectura inicial](docs/ARQUITECTURA.md)
- [Reglas de desarrollo](docs/REGLAS_DE_DESARROLLO.md)
- [Relevamiento funcional y técnico de referencia](docs/RELEVAMIENTO_FUNCIONAL.md)
- [Modelo de datos multiempresa y multisucursal](docs/MODELO_DE_DATOS.md)
- [Matriz maestra de entidades, relaciones e invariantes PostgreSQL](docs/MATRIZ_ENTIDADES_POSTGRESQL.md)
- [Matriz integral de relaciones, claves foráneas y restricciones](docs/MATRIZ_RELACIONES_CLAVES_FORANEAS_RESTRICCIONES.md)
- [Revisión física relacional de identidad, tenancy y gobierno](docs/REVISION_FISICA_RELACIONAL_IDENTIDAD_TENANCY_GOBIERNO.md)
- [Diccionario físico de catálogo, precios y costos](docs/DICCIONARIO_FISICO_CATALOGO_PRECIOS_COSTOS.md)
- [Revisión física relacional de costos y stock negativo](docs/REVISION_FISICA_RELACIONAL_COSTOS_Y_STOCK_NEGATIVO.md)
- [Diccionario físico de inventario y movimientos de stock](docs/DICCIONARIO_FISICO_INVENTARIO_MOVIMIENTOS.md)
- [Revisión física relacional de inventario y transferencias](docs/REVISION_FISICA_RELACIONAL_INVENTARIO_TRANSFERENCIAS.md)
- [Diccionario físico de compras, proveedores y recepciones](docs/DICCIONARIO_FISICO_COMPRAS_PROVEEDORES_RECEPCIONES.md)
- [Revisión física relacional de compras, pagos y créditos de proveedor](docs/REVISION_FISICA_RELACIONAL_COMPRAS_PAGOS_CREDITOS_PROVEEDOR.md)
- [Diccionario físico de ventas, clientes, cobros y cuentas corrientes](docs/DICCIONARIO_FISICO_VENTAS_CLIENTES_COBROS.md)
- [Revisión física relacional de ventas, cobros, aplicaciones y créditos](docs/REVISION_FISICA_RELACIONAL_VENTAS_COBROS_CREDITOS.md)
- [Diccionario físico de cajas, fondos, arqueos y liquidaciones](docs/DICCIONARIO_FISICO_CAJAS_FONDOS_ARQUEOS.md)
- [Revisión física relacional de cajas, fondos y liquidaciones](docs/REVISION_FISICA_RELACIONAL_CAJAS_FONDOS_LIQUIDACIONES.md)
- [Diccionario físico del Club de Beneficios](docs/DICCIONARIO_FISICO_CLUB_BENEFICIOS.md)
- [Revisión física relacional del Club de Beneficios](docs/REVISION_FISICA_RELACIONAL_CLUB_BENEFICIOS.md)
- [Contrato transaccional y RLS del Club de Beneficios](docs/CONTRATO_TRANSACCIONAL_RLS_CLUB_BENEFICIOS.md)
- [Diccionario físico de informes, consultas y exportaciones](docs/DICCIONARIO_FISICO_INFORMES_CONSULTAS_EXPORTACIONES.md)
- [Revisión física relacional de archivos, informes, consultas y exportaciones](docs/REVISION_FISICA_RELACIONAL_ARCHIVOS_INFORMES_EXPORTACIONES.md)
- [Revisión física relacional de pedidos, reservas, catálogo online, entregas y producción](docs/REVISION_FISICA_RELACIONAL_PEDIDOS_RESERVAS_CATALOGO_ENTREGAS_PRODUCCION.md)
- [Diccionario físico de pedidos, reservas, catálogo online, entregas, recetas, producción y combos](docs/DICCIONARIO_FISICO_PEDIDOS_RESERVAS_CATALOGO_ENTREGAS_PRODUCCION.md)
- [Revisión física relacional de sincronización, colas y operación offline](docs/REVISION_FISICA_RELACIONAL_SINCRONIZACION_OFFLINE_COLAS.md)
- [Diccionario físico de sincronización, dispositivos, colas y operación offline](docs/DICCIONARIO_FISICO_SINCRONIZACION_OFFLINE_COLAS.md)
- [Diccionario físico de auditoría, accesos sensibles y alertas de seguridad](docs/DICCIONARIO_FISICO_AUDITORIA_ALERTAS_SEGURIDAD.md)
- [Revisión física relacional de auditoría, seguridad, alertas y notificaciones](docs/REVISION_FISICA_RELACIONAL_AUDITORIA_SEGURIDAD_ALERTAS_NOTIFICACIONES.md)
- [Diccionario físico de suscripciones, facturación SaaS y continuidad operativa](docs/DICCIONARIO_FISICO_SUSCRIPCIONES_FACTURACION_SAAS_CONTINUIDAD.md)
- [Revisión física relacional de suscripciones SaaS, facturación y continuidad](docs/REVISION_FISICA_RELACIONAL_SUSCRIPCIONES_FACTURACION_CONTINUIDAD.md)
- [Segunda auditoría cruzada del modelo PostgreSQL](docs/SEGUNDA_AUDITORIA_MODELO_POSTGRESQL.md)
- [Auditoría cruzada integral del modelo PostgreSQL](docs/AUDITORIA_CRUZADA_INTEGRAL_MODELO_POSTGRESQL.md)
- [Reglas operativas propuestas](docs/REGLAS_OPERATIVAS.md)
- [Matriz de base de datos SQLite de referencia](docs/MATRIZ_BASE_DATOS_NATURAL_CLAUS.md)
- [Relevamiento de operaciones comerciales](docs/RELEVAMIENTO_OPERACIONES_COMERCIALES.md)
- [Relevamiento de importaciones, informes, catálogo y copias de seguridad](docs/RELEVAMIENTO_IMPORTACIONES_INFORMES_CATALOGO_BACKUPS.md)
- [Diccionario físico preliminar de importaciones](docs/DICCIONARIO_FISICO_IMPORTACIONES.md)
- [Diccionario físico preliminar de preferencias de notificación](docs/DICCIONARIO_FISICO_PREFERENCIAS_NOTIFICACION.md)


- [Auditoría cruzada integral de diccionarios físicos y matrices](docs/AUDITORIA_CRUZADA_INTEGRAL_DICCIONARIOS_MATRICES.md)
- [Auditoría de conciliación de locks en dominios restantes y notificaciones](docs/AUDITORIA_CONCILIACION_LOCKS_DOMINIOS_RESTANTES_NOTIFICACIONES_2026-12-21.md)


- [Contrato físico de reversión de devoluciones de ventas](docs/CONTRATO_FISICO_REVERSO_DEVOLUCIONES_VENTAS.md)
- [Contrato físico de reversión de canjes del Club](docs/CONTRATO_FISICO_REVERSO_CANJES_CLUB.md)


- [Cierre físico columna por columna del Club de Beneficios](docs/DICCIONARIO_FISICO_CLUB_BENEFICIOS.md) §20.
- [Revisión física relacional y estados del Club](docs/REVISION_FISICA_RELACIONAL_CLUB_BENEFICIOS.md) §10.


**Fórmula comercial del Club cerrada documentalmente:** puntos sobre la base neta elegible de la venta confirmada, una sola vez; los cobros parciales y aplicaciones de crédito no duplican acumulación; devoluciones revierten puntos proporcionalmente con snapshots y redondeo acumulado. Ver §21 de [Diccionario físico del Club](docs/DICCIONARIO_FISICO_CLUB_BENEFICIOS.md) y §30 de [Diccionario de ventas](docs/DICCIONARIO_FISICO_VENTAS_CLIENTES_COBROS.md).


### Gobierno técnico de permisos

- [Catálogo atómico de permisos](docs/CATALOGO_ATOMICO_PERMISOS.md)
- [Matriz técnica de clasificación de permisos](docs/MATRIZ_TECNICA_CLASIFICACION_PERMISOS.md)
- [Conciliación física del catálogo de permisos y rol reservado](docs/CONCILIACION_FISICA_CATALOGO_PERMISOS.md)

La conciliación evita duplicar columnas existentes, distingue sensibilidad de datos y clasificación especial, separa estructuralmente permisos de plataforma de los roles tenant y define la protección documental de `titular_operativo`. La política de segregación versionada, los permisos parametrizados de informes y el DDL/RLS ejecutable siguen pendientes.


### Gobierno técnico de permisos

- [Catálogo atómico de permisos](docs/CATALOGO_ATOMICO_PERMISOS.md)
- [Matriz técnica de clasificación de permisos](docs/MATRIZ_TECNICA_CLASIFICACION_PERMISOS.md)
- [Conciliación física del catálogo de permisos y rol reservado](docs/CONCILIACION_FISICA_CATALOGO_PERMISOS.md)

La conciliación evita duplicar columnas existentes, distingue sensibilidad de datos y clasificación especial, separa estructuralmente permisos de plataforma de los roles tenant y define la protección documental de `titular_operativo`. La política de segregación versionada, los permisos parametrizados de informes y el DDL/RLS ejecutable siguen pendientes.


### Políticas de segregación de funciones

- [Registro versionado de políticas de segregación](docs/REGISTRO_VERSIONADO_POLITICAS_SEGREGACION.md)

Define catálogo de controles, versiones inmutables por comercio, reglas por permiso/operación, umbrales, aprobación independiente, auditoría y prohibición de debilitar el mínimo de plataforma. Es una especificación, no una implementación. Los umbrales iniciales, la persistencia de aprobaciones por dominio y el caso de comercios unipersonales siguen pendientes.


**Segregación de funciones:** se documentó una clase mínima para cada uno de los 202 permisos del catálogo. Los umbrales por operación, las reglas completas por dominio y la persistencia de aprobaciones siguen pendientes. La matriz es una especificación, no una implementación.


**Disparadores de aprobación:** se especificaron reglas por dominio y el tratamiento de comercios unipersonales. Los importes, cantidades, volúmenes y ventanas anti-fraccionamiento iniciales aún requieren aprobación comercial. No existe todavía motor de aprobación ni implementación técnica.


**Cotejo físico de aprobaciones:** se identificaron los campos existentes y las extensiones mínimas por dominio. Se reutilizan expedientes tipados, se agrega evidencia de versión/regla/hash/vencimiento/consumo donde falta y se separa aprobación de ejecución. Se definieron ocho entidades tipadas para cobros iniciales, evidencia de cumplimiento, cancelación integral de venta y reversión total/parcial de pago a proveedor; el inventario pasa a 201 entidades. Se cotejaron sus FK con inventario, costos, cobros/créditos, pagos/aplicaciones, caja/fondos y Club. Se incorporó `sale_payment_components` para respaldar cobros de ventas mostrador sin cliente, sin crear clientes ficticios. Se agregó `sale_fulfillment_events` para conservar evidencia de entrega/no entrega por renglón en ventas directas; las entregas web usan `order_deliveries` y `delivery_sales` con prueba verificable. Los permisos de aprobación y la evidencia autoritativa de entrega/retirada ya están documentados; siguen pendientes los umbrales/valores comerciales y el cierre técnico. No hay DDL ni motor implementados.


**Permisos de reversión:** se separaron `sales.cancel` de `sales.cancel.approve` y `supplier_payments.reverse` de `supplier_payments.reverse.approve`. El catálogo y las matrices quedan con 202 códigos; los permisos de aprobación no conceden ejecución y no se incluyen en las plantillas iniciales. Sigue siendo especificación documental, sin grants ni RLS desplegados.


**Evidencia de entrega:** la cancelación integral de una venta solo procede con prueba de no entrega para todos sus renglones. La ausencia de registros no se interpreta como mercadería en custodia; las ventas web ya vinculadas a una entrega confirmada no se cancelan por este flujo. La especificación suma ocho entidades nuevas en esta etapa; total documental 201. No hay DDL ni implementación.


### Auditoría documental del lote 4 — compras y proveedores

Se cotejaron las 18 entidades de compras/proveedores entre matriz maestra, inventario físico/RLS, matriz de relaciones y diccionario. Se corrigió el índice de discrepancias para no referenciar un estado inexistente que se deriva de eventos; se completaron los campos físicos de aprobación en resoluciones, cierres, devoluciones y pagos; y se precisó el alcance de RLS por sucursal, cuenta corriente consolidada y reversión. Se formalizaron además las ecuaciones de acumulados, locks, reversión y prorrateo en [contratos de integridad agregada](docs/CONTRATOS_INTEGRIDAD_AGREGADA_COMPRAS_PAGOS_COSTOS.md). Persisten decisiones contables/comerciales, FK/constraints/servicios ejecutables, pruebas y RLS SQL. Ver [auditoría de cobertura del lote 4](docs/AUDITORIA_COBERTURA_COMPRAS_PROVEEDORES_RECEPCIONES_PAGOS_2026-12-18.md).

El inventario global vigente es de **202 entidades**. La cobertura 18/18 es nominal/documental y no implica que el esquema PostgreSQL, DDL, backend, API o módulos de NaturalGestion estén implementados.

### Cotejo de tuplas FK e índices

- [Cotejo de tuplas FK e índices de compras, inventario, costos y fondos](docs/COTEJO_TUPLAS_FK_INDICES_COMPRAS_INVENTARIO_COSTOS_FONDOS_2026-12-18.md): distingue relaciones verificadas de tuplas todavía abreviadas; la matriz inicial de índices no es aún un manifiesto final.

### Cierre explícito de FK de compras y recepciones

El diccionario físico de compras incorpora en §24 y §31 las tuplas de la cadena compra → renglón → recepción → detalle → diferencias/cierres/devoluciones. Se cotejaron las claves maestras tenant-safe, se corrigió el orden de la FK de presentación y se cerró documentalmente la integridad de sucursal mediante FK compuestas recepción → diferencia → evento. La recepción en sucursal alternativa autorizada respecto de la compra sigue permitida. El cierre continúa parcial: faltan la cadena con inventario/costos, los índices hijos definitivos y las pruebas PostgreSQL. Consultar la auditoría de cobertura del lote 4 y la matriz de relaciones.



### Cadena de recepciones/devoluciones, inventario y costos

- [Cierre documental de la cadena recepción/devolución → inventario → costos](docs/CIERRE_CADENA_RECEPCIONES_DEVOLUCIONES_INVENTARIO_COSTOS_2026-12-18.md): define FK tipadas unidireccionales, vínculo evento de costo → movimiento, validación diferible de sucursal/producto/unidad/cantidad e índices y pruebas requeridos. Es una decisión documental; no hay DDL, triggers ni backend implementados y M06 sigue bloqueado.



### Manifiesto físico de FK e índices — recepciones, devoluciones e inventario

- [Manifiesto FK/índices de la cadena de recepciones, devoluciones, inventario y costos](docs/MANIFIESTO_FK_INDICES_CADENA_RECEPCIONES_DEVOLUCIONES_INVENTARIO_COSTOS_2026-12-18.md): enumera cinco FK exactas, claves candidatas padre, índices UNIQUE parciales hijos y reglas de validación diferible. Es documentación pre-DDL; no hay migraciones ni triggers implementados y M06 sigue bloqueado.


### Diseño del constraint trigger diferible — 18/12/2026

- [Diseño del constraint trigger diferible para recepciones, devoluciones, inventario y costos](docs/DISENO_CONSTRAINT_TRIGGER_DIFERIBLE_CADENA_RECEPCIONES_DEVOLUCIONES_INVENTARIO_COSTOS_2026-12-18.md): define cobertura INSERT/UPDATE/DELETE, validación al COMMIT, política de inmutabilidad, serialización mediante locks previos, límites de PostgreSQL, compensaciones y 32 pruebas transaccionales/concurrentes. Es diseño pre-DDL: no hay funciones, triggers ni locks implementados; M06 continúa bloqueado.


### Cierre de pendientes del trigger — 18/12/2026

- Se concretó que tracks_stock=false conserva la recepción y su costo snapshot, pero no genera ledgers ni proyecciones de valuación de inventario; en v1 no admite devolución física sin control de stock.
- Se fijaron los estados de devolución draft/dispatched/cancelled y los requisitos del despacho final.
- Se fijaron las PK exactas de inventory_balances y product_branch_cost_state y el orden de locks, incluyendo el bloqueo previo de products.
- La valuación monetaria de devoluciones sigue pendiente como decisión separada. El diseño continúa siendo pre-DDL; M06 no se desbloquea.

### Algoritmo de la función PL/pgSQL del trigger diferible — 18/12/2026

- [Algoritmo de validación diferida para recepciones y devoluciones](docs/ALGORITMO_FUNCION_PLPGSQL_CONSTRAINT_TRIGGER_RECEPCIONES_DEVOLUCIONES_2026-12-18.md): detalla resolución OLD/NEW, fan-out de cabeceras/productos, validación bilateral de fuentes y ledgers, estado final y límites de concurrencia. Es especificación pre-DDL; no hay función, trigger ni migración implementados. M06 sigue bloqueado.


### Especificación de migración FK y trigger — recepciones/devoluciones

- [Especificación de migración PostgreSQL para FK y constraint trigger](docs/ESPECIFICACION_MIGRACION_FK_TRIGGER_RECEPCIONES_DEVOLUCIONES_2026-12-18.md): ordena claves candidatas, FK, índices parciales, CHECK/XOR, función diferida, triggers, RLS y pruebas. Coteja los campos físicos de recepción y costo. Es pre-SQL: no contiene migraciones ejecutables ni habilita M06.


### Seguridad del constraint trigger de recepciones/devoluciones

- [Contrato de seguridad de la función constraint trigger](docs/CONTRATO_SEGURIDAD_FUNCION_TRIGGER_INTEGRIDAD_RECEPCIONES_DEVOLUCIONES_2026-12-18.md): define la excepción SECURITY DEFINER de solo lectura, el rol técnico sin login, RLS tenant-only, separación del runtime y pruebas de aislamiento. Es diseño pre-DDL; no hay roles, políticas ni funciones implementados y M06 continúa bloqueado.

### Pruebas PostgreSQL sintéticas de RLS y trigger diferido

- [Harness RLS/constraint trigger](tests/postgresql/rls_integrity_harness/README.md): fixture aislada, scripts de instalación, pruebas positivas, rechazo diferido esperado, demostración del límite GUC y limpieza.
- [Plan de adaptación del harness a las siete tablas físicas](docs/PLAN_ADAPTACION_HARNESS_FISICO_RLS_RECEPCIONES_DEVOLUCIONES_2026-12-18.md): matriz por tabla, roles, pruebas de aislamiento/ACL/search_path y criterios de aceptación. Es plan pre-DDL; no se ejecutó.
- Los scripts no fueron ejecutados y no son migraciones ni DDL productivo.
- La GUC personalizada no es credencial: el patrón requiere que solo la API autenticada controle la conexión SQL; si se exige resistencia a SQL arbitrario/runtime comprometido, se debe rediseñar el contexto antes de DDL.
- M06 continúa bloqueado.


### Seguridad e integridad de recepciones y devoluciones

- [Plan de adaptación del harness a las siete tablas físicas](docs/PLAN_ADAPTACION_HARNESS_FISICO_RLS_RECEPCIONES_DEVOLUCIONES_2026-12-18.md)
- [Preflight de completitud física de la fixture RLS de siete tablas](docs/PREFLIGHT_COMPLETITUD_FISICA_FIXTURE_RLS_7_TABLAS_2026-12-18.md)
- [Harness sintético PostgreSQL de RLS e integridad](tests/postgresql/rls_integrity_harness/README.md)

El preflight determina que aún falta consolidar las definiciones físicas completas antes de generar la fixture real. No hay ejecución PostgreSQL ni DDL productivo; M06 permanece bloqueado.

- [Manifiesto de columnas, claves y brechas RLS de las siete tablas](docs/MANIFIESTO_COLUMNAS_CONSTRAINTS_7_TABLAS_RLS_2026-12-18.md)
- [Cotejo residual de FK e índices de las siete tablas](docs/COTEJO_FK_INDICES_RESIDUALES_7_TABLAS_2026-12-18.md)
- [Registro de fuentes tipadas de los ledgers de inventario y costos](docs/REGISTRO_FUENTES_TIPADAS_LEDGERS_INVENTARIO_COSTOS_2026-12-18.md): detalla cada fuente por movement_type/event_type, sus tuplas candidatas, índices y brechas de sucursal/producto/unidad. La actualización §9 cierra documentalmente las claves candidatas de venta, devolución de cliente, producción, regularización de stock negativo y política de costos; incorpora las fuentes de producción al ledger de costo y distingue índices UNIQUE parciales de índices no únicos. No hay DDL ni ejecución PostgreSQL.

### Auditoría cuantitativa de inventario y costos

- [Auditoría de invariantes cuantitativos de los ledgers](docs/AUDITORIA_INVARIANTES_CUANTITATIVOS_LEDGERS_COSTOS_2026-12-18.md): separa invariantes de cantidad/correlación de las decisiones monetarias aún pendientes. La fórmula de diferencia por capa es candidata y no una aprobación contable. No hay DDL ni ejecución PostgreSQL; M06 permanece bloqueado.

Nota de precisión cuantitativa: la auditoría distingue el movimiento físico total de venta de la partición de valuación entre `sale_issue` (porción cubierta) y `negative_stock_provisional` (porción descubierta). Las ecuaciones monetarias para recepción, venta y regularización son propuestas técnicas pendientes de aprobación contable, moneda snapshot y redondeo; no son DDL ni implementación.

### Auditoría cuantitativa de ajustes, transferencias y reversiones

- [Auditoría cuantitativa de ajustes, transferencias y reversiones](docs/AUDITORIA_CUANTITATIVA_AJUSTES_TRANSFERENCIAS_REVERSOS_2026-12-18.md): fija relaciones de cantidad para ajustes revalidados, transferencias parciales y compensaciones; separa tránsito de stock de sucursal y mantiene abiertos los criterios monetarios no aprobados.
- La revisión es documental. No hay DDL, cambios en PostgreSQL ni ejecución del harness. M06 continúa bloqueado.

### Auditoría monetaria de ajustes, transferencias y transición de costeo

- [Auditoría monetaria de ajustes, transferencias y transición de costeo](docs/AUDITORIA_MONETARIA_AJUSTES_TRANSFERENCIAS_TRANSICION_COSTEO_2026-12-19.md): coteja costo de origen, tránsito, promedio ponderado, ajustes por motivo y transición entre métodos. Las ecuaciones de transferencia simple son candidatas acotadas, no reglas aprobadas.
- La regularización de capas negativas mediante transferencia entrante permanece bloqueada. La transición de método, la valuación de ajustes, moneda snapshot y redondeo siguen pendientes. No hay DDL ni pruebas PostgreSQL ejecutadas; M06 continúa bloqueado.


### Auditoría monetaria de devoluciones inventariables y reversiones parciales

- [Auditoría monetaria de devoluciones y reversiones parciales](docs/AUDITORIA_MONETARIA_DEVOLUCIONES_REVERSOS_PARCIALES_2026-12-19.md): separa devolución comercial, recepción física aceptada, devolución a proveedor, reversión integral y compensación parcial. Cierra invariantes de cantidad y correlación, pero mantiene sin aprobar la valuación de devoluciones, el prorrateo/residuo de reversos parciales, moneda snapshot y redondeo.
- La candidata de prorrateo no es una regla aprobada. No se generó DDL ni se ejecutó PostgreSQL/harness; M06 continúa bloqueado.


### Auditoría de conciliación integral de ledgers de inventario y costos

- [Auditoría de conciliación integral de ledgers de inventario y costos](docs/AUDITORIA_CONCILIACION_INTEGRAL_LEDGERS_INVENTARIO_COSTOS_2026-12-19.md): establece controles de reconstrucción física, correlación fuente/movimiento/evento, conciliación de reservas y límites actuales de reconstrucción monetaria.
- Se detecta que falta definir un ancla tipada de saldo inicial y completar el cotejo del ledger de reservas. La conciliación monetaria no puede certificarse hasta cerrar fórmulas, moneda, redondeo y transición de costeo. No hay DDL ni pruebas PostgreSQL ejecutadas; M06 sigue bloqueado.
### Auditoría de saldos iniciales, aperturas y ledger de reservas — 19/12/2026

- [Auditoría de saldos iniciales, aperturas y ledger de reservas](docs/AUDITORIA_SALDOS_APERTURA_Y_LEDGER_RESERVAS_2026-12-19.md): distingue baseline de migración/apertura de ajustes ordinarios y coteja la reconstrucción append-only de reservas, consumo, liberación, expiración e idempotencia.
- Se recomienda reutilizar el flujo tipado de ajustes para la apertura, sujeto a subtipo inequívoco y unicidad por producto/sucursal. El ledger de reservas requiere secuencia autoritativa, semántica cuantitativa de eventos y vínculo tipado de consumo con fulfillment/venta.
- Es documentación pre-DDL. No se generó SQL productivo, no se modificó PostgreSQL ni se ejecutaron pruebas/harness; M06 continúa bloqueado.
### Consultas de conciliación y matriz de pruebas — apertura y reservas (19/12/2026)

- [Plan de consultas de conciliación y matriz de pruebas de apertura y reservas](docs/PLAN_CONSULTAS_CONCILIACION_Y_MATRIZ_PRUEBAS_APERTURA_RESERVAS_2026-12-19.md): contiene controles de movimientos/proyecciones (QI), controles actuales de reservas (QR) y matriz de pruebas transaccionales, concurrentes, RLS, rollback e idempotencia.
- QR-04/QR-05 permanecen bloqueadas por la secuencia y semántica aún no cerradas del ledger de eventos. Las consultas son plantillas pre-DDL, no scripts productivos ejecutados. PostgreSQL no fue modificado y M06 sigue bloqueado.
### Decisiones de contrato físico — apertura y consumo de reservas (19/12/2026)

- [Decisiones de contrato físico — apertura y consumo de reservas](docs/DECISIONES_CONTRATO_APERTURA_Y_CONSUMO_RESERVAS_2026-12-19.md): propone reutilizar `reason_code='opening_balance'` reservado dentro de ajustes y enlazar consumo de reserva web con `order_delivery_item_id`, derivando la venta desde `delivery_sales`. Define secuencia y compensación de eventos.
- Los diccionarios, auditoría y matriz de pruebas incorporan el cotejo. La clave única de apertura, manifiesto de migración, estados mixtos de reservas y locks globales siguen pendientes. No se generó DDL ni se ejecutaron pruebas PostgreSQL; M06 permanece bloqueado.
### Máquina de estados de reservas y orden global de bloqueos (19/12/2026)

- [Matriz de estados de reservas y orden global de bloqueos](docs/MATRIZ_ESTADOS_RESERVAS_Y_ORDEN_GLOBAL_LOCKS_2026-12-19.md): deriva estados de cabecera desde remanentes por detalle, define consumo/liberación/expiración/renovación y propone orden de locks coherente con entregas.
- La precedencia de estados terminales mixtos y el suborden de ventas/cobros/caja/Club/outbox siguen pendientes de aprobación y cotejo. Se agregaron 14 escenarios concurrentes; ninguno fue ejecutado. No hay DDL productivo ni cambios en PostgreSQL; M06 sigue bloqueado.

- [Auditoría transversal de locks — ventas, cobros, caja, Club y outbox](docs/AUDITORIA_ORDEN_LOCKS_VENTAS_COBROS_CAJA_CLUB_OUTBOX_2026-12-19.md) — análisis documental pre-DDL; el orden global aún no está certificado y M06 continúa bloqueado.

- [Contrato outbox transaccional y orquestación comercial](docs/CONTRATO_OUTBOX_TRANSACCIONAL_Y_ORQUESTACION_COMERCIAL_2026-12-19.md) — frontera de atomicidad, publicación al menos una vez, workers idempotentes y jerarquía candidata de locks; pendiente validación SQL y pruebas.

- [Preflight de artefactos ejecutables y bloqueo de validación de locks](docs/PREFLIGHT_ARTEFACTOS_EJECUTABLES_Y_BLOQUEO_VALIDACION_LOCKS_2026-12-19.md) — no se encontraron migraciones ni procedimientos comerciales en el árbol inspeccionado; la validación real de locks requiere las fuentes autoritativas.

- [Auditoría de compatibilidad del modelo inicial vs. contratos actuales](docs/AUDITORIA_COMPATIBILIDAD_MODELO_INICIAL_VS_CONTRATOS_ACTUALES_2026-12-19.md) — identifica decisiones históricas obsoletas y conceptos reutilizables; la rama histórica permanece intacta.


### Correspondencia del modelo histórico

- [Mapa entidad por entidad: modelo inicial vs. modelo físico actual](docs/MAPA_CORRESPONDENCIA_ENTIDADES_MODELO_INICIAL_VS_FISICO_ACTUAL_2026-12-19.md)
- [Auditoría de compatibilidad del modelo inicial vs. contratos actuales](docs/AUDITORIA_COMPATIBILIDAD_MODELO_INICIAL_VS_CONTRATOS_ACTUALES_2026-12-19.md)

El mapa coteja cada entidad del borrador histórico con los diccionarios actuales, clasifica divisiones/reemplazos y señala entidades nuevas y bloqueos de migración. Las equivalencias parciales no son decisiones de esquema. El modelo histórico sigue siendo referencia conceptual no normativa; no se generó DDL ni se migraron datos. M06 continúa bloqueado.


### Auditoría de cobertura de matrices y RLS

- [Auditoría de cobertura cruzada del mapa, matriz maestra, relaciones y RLS](docs/AUDITORIA_COBERTURA_CRUZADA_MAPA_MATRICES_RLS_2026-12-19.md) — confirma 202 entidades como corte vigente y documenta brechas de cobertura por columna, FK, constraints y políticas SQL. No implica implementación ni habilita M06.


### Manifiesto de cobertura de las 202 entidades

- [Manifiesto de cobertura entidad por entidad](docs/MANIFIESTO_COBERTURA_202_ENTIDADES_POSTGRESQL_2026-12-19.md) — 202/202 entidades cotejadas con el inventario RLS; identifica 5 entidades sin referencia en diccionarios, 33 agrupadas/contextuales, 10 sin mención relacional y 189 sin política RLS individual.
- [Auditoría de cobertura cruzada](docs/AUDITORIA_COBERTURA_CRUZADA_MAPA_MATRICES_RLS_2026-12-19.md) — resumen de brechas y acciones pendientes.

El manifiesto es documental: no certifica DDL, índices desplegados, constraints ejecutadas ni pruebas PostgreSQL. M06 permanece bloqueado.


### Eventos de prevención de alertas de seguridad

- [Diccionario físico preliminar de eventos de prevención](docs/DICCIONARIO_FISICO_EVENTOS_PREVENCION_ALERTAS.md): separa el episodio/proyección `security_alert_preventions` del ledger append-only `security_alert_prevention_events`; propone secuencia e idempotencia por tenant, transiciones, RLS y 16 pruebas. La FK compuesta, las taxonomías y la regla episodio nuevo/reapertura siguen pendientes. No es DDL ni implementación; M06 permanece bloqueado.


### Catálogo global de monedas y moneda funcional

- [Diccionario físico preliminar de monedas](docs/DICCIONARIO_FISICO_MONEDAS.md): define alcance global de `currency_definitions`, moneda funcional por comercio, relaciones candidatas, escalas, precisión interna, redondeo y snapshots históricos. Se mantienen pendientes la fuente/versionado del catálogo, PK definitiva, FK de configuración, inventario completo de columnas monetarias, moneda histórica en eventos de costo y procedimiento de cambio de moneda. No es DDL ni implementación.


### Auditoría del inventario de referencias monetarias — 20/12/2026

- [Auditoría del inventario de referencias monetarias](docs/AUDITORIA_INVENTARIO_REFERENCIAS_MONETARIAS_2026-12-20.md)
- [Auditoría física de gastos, pagos y asignaciones](docs/AUDITORIA_FISICA_GASTOS_PAGOS_ASIGNACIONES_2026-12-20.md)
- [Brecha de autorización: cancelación de gastos y reversión de pagos](docs/BRECHA_AUTORIZACION_CANCELACION_REVERSOS_GASTOS_2026-12-20.md)
- [Auditoría de seguridad de ámbitos y RLS del dominio de gastos](docs/AUDITORIA_SEGURIDAD_AMBITOS_RLS_GASTOS_2026-12-20.md): delimita el permiso tenant `expenses.allocate` frente a destinos branch, separa gasto T/B de pagos B/H y asignaciones H/T, y agrega 18 pruebas negativas/positivas pendientes. No modifica permisos ni políticas ejecutables; M06 continúa bloqueado.
- [Auditoría física monetaria de suscripciones y facturación SaaS](docs/AUDITORIA_FISICA_MONETARIA_SUSCRIPCIONES_SAAS_2026-12-20.md): identifica columnas monetarias expresamente documentadas, moneda gobernante, snapshots y brechas de FK. La cobertura es parcial: compras/caja/fondos/gastos requieren cotejo físico adicional; `product_cost_events` y `negative_stock_cost_layers` siguen sin moneda histórica inequívoca. No se generó DDL ni se ejecutó PostgreSQL; M06 permanece bloqueado.


**Ampliación del cotejo (20/12/2026):** la auditoría monetaria se amplió con los diccionarios físicos existentes de compras/proveedores/recepciones y cajas/fondos/arqueos, además de sus revisiones relacionales. Esos dominios sí tienen campos monetarios identificados; el pendiente de cobertura se concentra ahora en el diccionario integral de gastos, el esquema físico detallado SaaS y el cierre de constraints/FK. Ver la sección 9–10 de la auditoría.


### Cierre documental del dominio de gastos — 20/12/2026

Se cotejaron gastos, pagos parciales, componentes multimedio y asignaciones con las matrices, caja/fondos y compras/proveedores. El dominio está parcialmente modelado, pero falta el diccionario físico integral y la definición columna-por-columna de las cabeceras, moneda, impuestos, reversos y asignaciones. Se documentaron las brechas y pruebas requeridas en [Auditoría física de gastos, pagos y asignaciones](docs/AUDITORIA_FISICA_GASTOS_PAGOS_ASIGNACIONES_2026-12-20.md). La capitalización de gastos permanece deshabilitada por defecto hasta política explícita. No hay DDL ni pruebas PostgreSQL ejecutadas; M06 continúa bloqueado.


### Auditoría monetaria SaaS — 20/12/2026

La separación del plano de control de plataforma respecto de las finanzas tenant está definida, pero falta el inventario columna-por-columna de importes, monedas, precisión y redondeo en planes/versiones, períodos, facturas, pagos, aplicaciones y ajustes. La moneda funcional del comercio no se extrapola a la facturación de la plataforma. Ver [auditoría física monetaria SaaS](docs/AUDITORIA_FISICA_MONETARIA_SUSCRIPCIONES_SAAS_2026-12-20.md). Sin DDL ni ejecución PostgreSQL; M06 continúa bloqueado.


## Cobertura monetaria global — 20/12/2026

Se consolidó el cotejo de monedas, importes y snapshots entre catálogo/precios, ventas/cobros, costos, compras/proveedores, caja/fondos, gastos y facturación SaaS. La cobertura sigue siendo documental y parcial: compras y caja/fondos tienen campos monetarios identificados, mientras que gastos y facturación SaaS requieren completar sus diccionarios físicos; costos conserva bloqueos de moneda histórica y fórmulas. Ningún dominio queda autorizado para DDL productivo.

- [Matriz de cobertura monetaria global](docs/MATRIZ_COBERTURA_MONETARIA_GLOBAL_2026-12-20.md)
- [Auditoría cruzada monetaria: entidades, relaciones, RLS y permisos](docs/AUDITORIA_CRUCE_MONETARIO_ENTIDADES_RELACIONES_PERMISOS_2026-12-20.md)
- [Auditoría del inventario de referencias monetarias](docs/AUDITORIA_INVENTARIO_REFERENCIAS_MONETARIAS_2026-12-20.md)

No se generó DDL, no se ejecutó SQL/PostgreSQL y M06 permanece bloqueado.


### Diccionario físico preliminar de gastos — 20/12/2026

Se creó [DICCIONARIO_FISICO_GASTOS.md](docs/DICCIONARIO_FISICO_GASTOS.md) como ficha de alcance controlado. Identifica los campos conocidos de expense_payment_components, fija component_sequence como ordinal canónico y documenta invariantes de pagos/ledgers. No inventa columnas de expenses, expense_payments ni expense_allocations: el dominio continúa incompleto y no habilita DDL.


### Diccionario físico controlado de suscripciones y facturación SaaS — 20/12/2026

Se creó [DICCIONARIO_FISICO_SUSCRIPCIONES_FACTURACION_SAAS.md](docs/DICCIONARIO_FISICO_SUSCRIPCIONES_FACTURACION_SAAS.md) como ficha documental de alcance controlado. Distingue reglas funcionales de columnas SQL verificadas y no inventa nombres, tipos, precisión ni defaults monetarios. Siguen pendientes moneda contractual de plataforma, fiscalidad, proveedor de pagos, columnas físicas completas, FK/constraints y RLS/grants. No habilita DDL ni M06.


### Seguridad del plano de control SaaS — 20/12/2026

Se documentó [CIERRE_SEGURIDAD_PLANO_CONTROL_SAAS_PRE_DDL.md](docs/CIERRE_SEGURIDAD_PLANO_CONTROL_SAAS_PRE_DDL.md), que separa los perfiles funcionales de plataforma, el runtime comercial y las proyecciones tenant. Define controles pendientes de GRANT/REVOKE, ownership, RLS/FORCE RLS, vistas/funciones privilegiadas, soporte JIT y pruebas negativas. No crea roles ni políticas ejecutables; M06 sigue bloqueado.


### Ciclo de vida de suscripciones SaaS — 20/12/2026

- [Matriz de transiciones del ciclo de vida de suscripciones](docs/MATRIZ_TRANSICIONES_CICLO_VIDA_SUSCRIPCIONES_SAAS_2026-12-20.md): documenta alta, activación, renovación, gracia, suspensión, reactivación, cancelación, retención y cierre; define autoridad, validaciones, efectos de acceso, pagos conciliados, idempotencia, concurrencia, eventos y pruebas requeridas.
- La matriz es especificación pre-DDL. No implementa suscripciones, pagos, workers, API, webhooks ni grants offline; las decisiones monetarias/fiscales y de proveedor pendientes siguen abiertas. M06 permanece bloqueado.


### Auditoría integral de conciliación del ciclo SaaS — 20/12/2026

- [Auditoría de conciliación integral de suscripciones, facturación, pagos, avisos y grants](docs/AUDITORIA_CONCILIACION_INTEGRAL_SUSCRIPCIONES_FACTURACION_PAGOS_AVISOS_GRANTS_2026-12-20.md): separa estado principal e intención de cancelación; ordena las etapas del pago desde el evento recibido hasta su aplicación y regularización; define requisitos del inbox idempotente, saldo derivado de factura, cardinalidad aviso/notificación/entrega y límites probatorios offline.
- La matriz de transiciones y el diccionario de continuidad incorporan esta conciliación. Se mantienen pendientes decisiones monetarias/fiscales, proveedor de pagos, anclaje mensual 29–31, evidencia temporal, modelo físico y seguridad ejecutable. No hay DDL ni pruebas PostgreSQL; M06 continúa bloqueado.


### Cobertura física del plano de control SaaS — 20/12/2026

- [Matriz de cobertura física del plano de control SaaS](docs/MATRIZ_COBERTURA_FISICA_PLANO_CONTROL_SAAS_PRE_DDL_2026-12-20.md): coteja entidades contractuales y dependencias compartidas, diferencia campos lógicos respaldados de candidatos y registra bloqueantes antes del DDL.
- La matriz no acredita columnas SQL, tablas ejecutables ni implementación. No se creó DDL ni se ejecutaron pruebas PostgreSQL; M06 permanece bloqueado.


### Cotejo de dependencias compartidas del plano SaaS — 20/12/2026

- [Auditoría de dependencias compartidas SaaS](docs/AUDITORIA_COTEJO_DEPENDENCIAS_COMPARTIDAS_SAAS_2026-12-20.md): confirma la reutilización documental del motor de notificaciones y del vínculo de dispositivos; identifica outbox, inbox de webhooks y motor de jobs como dependencias sin evidencia física suficiente.
- No se crearon tablas ni servicios ni se ejecutó PostgreSQL. La auditoría no habilita M06.


### Proveedor de pagos SaaS diferido — 20/12/2026

El proveedor de cobros de suscripciones será definido más adelante. Mientras tanto, se documentó un [contrato neutral de adaptador de pagos](docs/CONTRATO_NEUTRAL_ADAPTADOR_PAGOS_SAAS_SIN_PROVEEDOR_2026-12-20.md), que permite avanzar con el dominio interno sin incorporar SDK, API, webhooks ni credenciales de un proveedor no elegido. La integración real y los bloqueantes monetarios/fiscales continúan pendientes; M06 sigue bloqueado.


### Cierre relacional del dominio de gastos — 21/12/2026

- [Auditoría de cierre relacional de gastos](docs/AUDITORIA_CIERRE_RELACIONAL_GASTOS_2026-12-21.md): identifica relaciones confirmadas y brechas de FK/índices de gastos, pagos, componentes, asignaciones, caja/fondos y capitalización.
- Se normalizó en la matriz maestra `component_sequence` como ordinal canónico de `expense_payment_components`.
- Las cabeceras físicas de gastos, pagos y asignaciones continúan incompletas. No se generó DDL ni se ejecutaron pruebas PostgreSQL; M06 permanece bloqueado.


### Matriz de cierre monetario SaaS — 21/12/2026

- [Matriz de cierre monetario SaaS pre-DDL](docs/MATRIZ_CIERRE_MONETARIO_SAAS_PRE_DDL_2026-12-21.md): consolida responsabilidades de plan, período, factura, pago y aplicación; separa moneda contractual de plataforma de la moneda funcional tenant; fija invariantes y 15 pruebas de aceptación pendientes.
- Se mantiene `subscription_plans` como nombre canónico, `subscription_adjustments` sin habilitar y el adaptador de pagos neutral al proveedor. Moneda de plataforma, precisión/redondeo, fiscalidad/emisor/numeración y columnas físicas siguen pendientes.
- No se generó DDL ni se ejecutó PostgreSQL; M06 permanece bloqueado.


### Cierre relacional del plano SaaS — 21/12/2026

- [Auditoría de cierre relacional SaaS](docs/AUDITORIA_CIERRE_RELACIONAL_SAAS_2026-12-21.md): coteja planes/versiones, suscripciones, períodos, facturas, pagos, aplicaciones y eventos; distingue relaciones candidatas de columnas/FK/índices físicamente demostrados.
- Se incorporó el dictamen a la [matriz de relaciones, claves foráneas y restricciones](docs/MATRIZ_RELACIONES_CLAVES_FORANEAS_RESTRICCIONES.md). Las restricciones tenant-safe, temporales y agregadas siguen pendientes de materialización y prueba.
- No se generó DDL ni se ejecutó PostgreSQL; M06 continúa bloqueado.

### Matriz consolidada de bloqueantes M06 — 21/12/2026

- [Matriz consolidada de bloqueantes para M06](docs/MATRIZ_BLOQUEANTES_M06_PRE_DDL_2026-12-21.md): reúne brechas de columnas, relaciones, moneda, precisión, fiscalidad, pagos, roles, RLS, transacciones, DDL, pruebas y operación.
- Se mantienen expresamente diferidas las decisiones de proveedor de pagos, moneda contractual/fiscalidad SaaS, ajustes, reversos/cancelaciones de gastos, capitalización y evidencia temporal offline. M06 permanece bloqueado hasta cerrar y verificar sus criterios de salida.


### Conciliación cruzada de moneda y seguridad — 21/12/2026

- [Auditoría de conciliación cruzada de moneda y seguridad](docs/AUDITORIA_CONCILIACION_CRUZADA_MONEDA_SEGURIDAD_2026-12-21.md): coteja moneda funcional tenant, catálogo global, documentos financieros, gastos, caja/fondos, moneda contractual SaaS y materialización de avisos G/X a notificaciones X/T.
- Se confirmó documentalmente que el ARS predeterminado de un comercio argentino no determina la moneda contractual de NaturalGestion. Se añadieron a la matriz M06 dos controles específicos: FK/cobertura completa del catálogo monetario y seguridad del puente SaaS-notificaciones/revisión self de pagos.
- Las FK, servicios, proyecciones, RLS/GRANT y pruebas siguen pendientes. No se generó DDL ni se ejecutó PostgreSQL; M06 continúa bloqueado.


### Integridad transversal de ledgers financieros — 21/12/2026

- [Auditoría de integridad transversal de ledgers financieros](docs/AUDITORIA_INTEGRIDAD_TRANSVERSAL_LEDGERS_FINANCIEROS_2026-12-21.md): coteja ventas/cobros, cuentas corrientes, créditos, compras/pagos, caja/fondos, transferencias, gastos y compensaciones.
- Se precisó que receivable_applications registra aplicaciones de cobros y customer_credit_ledger registra consumos de crédito comercial: no se demuestra duplicación, pero faltan CHECK/FK y límites agregados completos para este último. También falta formalizar la exclusión concurrente entre movimientos de caja y fondos y cerrar la cobertura de fuentes/etapas tipadas.
- Se añadieron M06-B23 a M06-B25 a la matriz de bloqueantes. No se generó DDL ni se ejecutó PostgreSQL; M06 permanece bloqueado.


### Matriz de fuentes tipadas de caja y fondos — 21/12/2026

- [Matriz de fuentes tipadas de caja y fondos](docs/MATRIZ_FUENTES_TIPADAS_CAJA_FONDOS_PRE_DDL_2026-12-21.md): enumera las fuentes de ambos ledgers, su dirección, etapa, unicidad y controles de transferencias/liquidaciones.
- Se precisó que un crédito comercial de proveedor no es dinero recibido y no debe generar movimiento de fondos; un pago no liquidado tampoco genera entrada ni crédito ficticio. Las recepciones parciales de caja-fondo requieren fuente de evento tipada antes de habilitarse.
- La matriz complementa M06-B25. No se generó DDL ni se ejecutó PostgreSQL; M06 permanece bloqueado.


### Conciliación de ledgers de crédito — 21/12/2026

La matriz de fuentes tipadas distingue el crédito comercial de clientes y proveedores de las aplicaciones de cobros/pagos y de los movimientos de caja/fondos. Para clientes, receivable_applications registra aplicaciones de cobros y customer_credit_ledger registra consumo de crédito; para proveedores, payable_applications es la fuente única de aplicación. El saldo comercial no se confunde con dinero recibido. Permanecen pendientes CHECK/FK, índices, acumulados y pruebas PostgreSQL; M06 sigue bloqueado.


### Orden de locks y atomicidad financiera — 21/12/2026

- [Auditoría de orden de locks y outbox financiero](docs/AUDITORIA_ORDEN_LOCKS_OUTBOX_FINANZAS_2026-12-21.md): compara el orden de bloqueos de compras y reversos de devoluciones, y separa la outbox local Android de una eventual outbox transaccional server-side.
- Se requiere una precedencia global de locks y definir el mecanismo de publicación recuperable de eventos, sin crear entidades duplicadas. Se precisaron M06-B15 a B18; no se generó DDL ni se ejecutó PostgreSQL.


**Aclaración de reversión de créditos:** no se demuestra doble contabilización entre aplicaciones de cobros y consumo de crédito. Queda pendiente aclarar si la reversión de un crédito aplicado se representa solo en customer_credit_ledger o también requiere un asiento relacionado en receivable_applications, cuyo discriminador actual solo tipa fuentes de cobro.


Se incorporaron M06-B26 (orden global de locks) y M06-B27 (outbox transaccional server-side) a la matriz de bloqueantes. Ambos siguen pendientes de diseño reconciliado y pruebas PostgreSQL.


### Contrato global de locks y publicación recuperable — 21/12/2026

- [Contrato global de orden de locks y publicación de eventos](docs/CONTRATO_GLOBAL_ORDEN_LOCKS_PUBLICACION_EVENTOS_2026-12-21.md): define precedencia única para documentos, maestros, inventario, costo, obligaciones/crédito, caja/fondos y Club.
- Se alinearon los contratos de compras, reversión de devoluciones, Club, sincronización offline, ventas/cobros y caja/fondos.
- Para v1, sync_operations se reserva a comandos entrantes; audit_events a auditoría; notifications y notification_deliveries a notificaciones recuperables. No se agrega una outbox genérica. Otras integraciones externas quedan diferidas.
- M06-B26 y B27 siguen pendientes de pruebas PostgreSQL y cierre físico/operativo; no se generó DDL.


## Compras en kg, stock en gramos y precios por presentación

- Las compras se ingresan en kilogramos y con costo por kg. El sistema convierte la cantidad a gramos para actualizar el inventario.
- El stock y las ventas se administran en gramos.
- Cada producto conserva tres precios de referencia editables: kg, 500 g y 100 g.
- En Configuración de precios se definen la utilidad porcentual general y el recargo adicional para 100 g.
- Los precios sugeridos se calculan sobre el costo promedio por kg y se redondean al múltiplo de $50 más cercano, sin centavos.
- Se pueden sobrescribir manualmente los tres precios. Los cambios de costo actualizan las sugerencias, pero no reemplazan precios marcados como manuales.
- Para una venta por gramos se aplica el precio de 100 g proporcionalmente: por ejemplo, 250 g equivalen a 2,5 veces el precio de 100 g.
- La primera carga después de esta actualización adapta los datos locales anteriores a gramos y conserva los importes históricos de las ventas.


### Configuración general y corrección de stock

- El menú **Configuración** centraliza los parámetros manuales para sugerir precios: utilidad para kg/500 g, utilidad para 100 g y recargo adicional para 100 g.
- Los precios sugeridos se redondean al múltiplo de $50 más cercano. Los precios definidos manualmente por producto se conservan.
- La migración inicial evita volver a convertir cantidades cuando los datos existentes ya muestran evidencia de estar expresados en gramos.
- Si una versión anterior dejó el stock multiplicado por 1.000, Configuración incluye una corrección manual que divide por 1.000 el stock y los mínimos. Requiere confirmación y no altera los movimientos históricos.

## Movimientos de stock

- El historial registra entradas por compras, salidas por ventas, ajustes manuales, stock inicial cargado al crear productos y correcciones del inventario.
- Cada movimiento conserva fecha, producto, tipo, variación en gramos, stock anterior, stock resultante, detalle y referencia cuando corresponde.
- Se puede filtrar por producto, tipo y período, y exportar el resultado completo a CSV.
- Los movimientos nuevos se incluyen en los respaldos JSON. Los respaldos anteriores se restauran sin errores, pero no contienen movimientos históricos previos a esta función; no se inventan registros retroactivos.

## Ventas: importe recibido y cuenta corriente

- El historial de ventas muestra por operación el total, el importe recibido, el saldo pendiente y el medio de pago.
- Si una venta queda parcialmente pagada, el saldo pendiente se registra en la cuenta corriente del cliente. Para dejar un saldo pendiente, es obligatorio seleccionar un cliente.
- Los informes muestran el detalle individual de cada venta y un resumen diario, distinguiendo total vendido, importe recibido y saldo a cuenta. El medio de pago se informa por operación.
- Los CSV de ventas e informes incluyen esos mismos importes y el medio de pago.
