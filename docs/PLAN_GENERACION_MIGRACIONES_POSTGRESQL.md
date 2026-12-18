# Plan de generación de migraciones PostgreSQL — NaturalGestion

**Fecha:** 18 de diciembre de 2026  
**Estado:** plan técnico documental; no contiene SQL ejecutable ni crea objetos de base de datos.  
**Base:** auditoría integral pre-DDL, matriz maestra de 202 entidades, inventario RLS, matriz de relaciones/FK, diccionarios físicos y contratos transaccionales vigentes en main.

## 1. Objetivo y límites

Convertir el modelo documental aprobado en migraciones PostgreSQL versionadas, reproducibles y verificables, sin introducir cambios de negocio implícitos ni comprometer la separación multiempresa/multisucursal.

Este plan **no autoriza todavía la escritura de migraciones**. Antes de iniciar la primera migración deben cerrarse los bloqueantes de la sección 4 y aprobarse el alcance de v1. La implementación se hará en una rama de trabajo y se integrará mediante Pull Request; main debe permanecer estable.

Quedan expresamente fuera de este plan:
- Modificar Natural Claus Android, sus repositorios, secretos, firmas o pipelines.
- Migrar datos reales de Natural Claus o de comercios.
- Crear backend, API, web o Android como parte de la preparación documental.
- Inventar umbrales de aprobación, proveedores, regiones, parámetros operativos o decisiones comerciales todavía no acordadas.

## 2. Principios no negociables

1. **Migraciones inmutables y ordenadas:** una migración aplicada no se edita; toda corrección posterior se agrega como nueva migración.
2. **Una fuente de verdad:** cada entidad, columna, clave, estado y permiso debe rastrearse hasta su diccionario/matriz aprobados. No duplicar entidades ni crear tablas genéricas polimórficas.
3. **Tenant safety por construcción:** FK compuestas y claves candidatas deben impedir cruces de comercio/sucursal; RLS y autorización de dominio se implementan y prueban como capas independientes.
4. **Separación de privilegios:** credencial de migración distinta del rol runtime. Runtime sin SUPERUSER, BYPASSRLS ni propiedad de tablas protegidas.
5. **Históricos append-only:** ledgers, auditoría, hechos confirmados y snapshots se corrigen mediante asientos/documentos compensatorios tipados, no UPDATE/DELETE comercial.
6. **Atomicidad e idempotencia:** efecto de dominio, consumo de autorización, resultado idempotente y outbox deben confirmarse en una misma transacción lógica.
7. **Fail closed:** contexto ausente, inválido, revocado o ambiguo no concede filas ni permite escrituras.
8. **Compatibilidad y recuperación:** cada lote debe tener precondiciones, verificación posterior, estrategia de rollback o reparación y evidencia de prueba.
9. **Sin datos reales en pruebas iniciales:** usar fixtures sintéticos y reproducibles.
10. **No confundir DDL con aplicación:** crear tablas no significa que los flujos, servicios o pantallas estén implementados.

## 3. Estrategia de migraciones

### 3.1 Convención y registro

- Usar archivos SQL numerados de forma monótona y con nombre descriptivo, por ejemplo 0001_extensions_and_schema.sql.
- Registrar cada versión aplicada en una tabla de control de migraciones administrada por el proceso de despliegue, fuera del esquema de negocio o en un esquema técnico restringido.
- Guardar checksum del archivo, fecha de aplicación, versión de PostgreSQL y resultado de validación.
- Rechazar checksum distinto para una versión ya aplicada.
- Ejecutar cada migración con credencial de despliegue; nunca desde el cliente web/Android.
- El proceso debe adquirir un lock de despliegue para impedir dos migradores concurrentes.
- Separar cambios transaccionales de operaciones que PostgreSQL no permita ejecutar dentro de una transacción; documentar explícitamente cada excepción.
- Mantener un manifiesto que relacione versión SQL, documentos fuente, entidades/columnas afectadas, pruebas y riesgo.

### 3.2 Convención de esquemas

La separación entre plano de plataforma, datos tenant, datos de sucursal y operación técnica debe reflejarse en esquemas o fronteras equivalentes aprobadas en la arquitectura. No se fijan aquí nombres definitivos de esquemas: deben cotejarse con ARQUITECTURA.md, el diccionario core y los contratos de SaaS antes de la primera migración.

No se deben colocar tablas tenant dentro de un esquema global solo para simplificar permisos. Las funciones privilegiadas deben tener propietario restringido y search_path fijo.

### 3.3 Tamaño de lote

- Preferir migraciones pequeñas y temáticamente atómicas.
- No mezclar en una misma migración catálogo global, RLS, datos semilla y lógica transaccional de varios dominios.
- Crear primero tablas/columnas y claves candidatas; después FK e índices dependientes; luego restricciones agregadas/triggers; por último grants y políticas RLS.
- Para índices grandes en entornos con datos, evaluar CREATE INDEX CONCURRENTLY en una migración no transaccional y validar su estado antes de continuar.
- En la primera instalación vacía se puede ejecutar el mismo manifiesto desde cero; no mantener una ruta distinta que genere un esquema divergente.

## 4. Bloqueantes antes de escribir el primer SQL

Estos puntos deben cerrarse documentalmente o mediante una decisión técnica aprobada; no se resolverán por suposición durante la escritura de DDL.

1. **Alcance v1 y decisiones comerciales:** aprobar alcance inicial y completar los umbrales monetarios, cantidades, ventanas anti-fraccionamiento y vencimientos por operación que activen aprobaciones. No asignar valores arbitrarios.
2. **Catálogo de informes:** cerrar la representación física de permisos parametrizados por recurso/indicador, evitando comodines y acceso indirecto.
3. **Identidad y proveedor de autenticación:** cerrar issuer/subject, proveedor, unicidad, recuperación y actores tipados que aún figuran como pendientes en la revisión relacional.
4. **Cadenas documentales de compras y recepciones:** la FK redundante `purchase_receipt_items.purchase_id` ya quedó especificada con claves compuestas. Las invariantes agregadas de recepción, cierres, devoluciones, pagos, aplicaciones, crédito, reversiones y costos están formalizadas en `CONTRATOS_INTEGRIDAD_AGREGADA_COMPRAS_PAGOS_COSTOS.md`; siguen pendientes la decisión de tipos de documento, fuentes externas tipadas de costos, decisiones contables, implementación de FK/constraints/locks/triggers y pruebas PostgreSQL. Ver también `AUDITORIA_COBERTURA_COMPRAS_PROVEEDORES_RECEPCIONES_PAGOS_2026-12-18.md`. La auditoría de segundo nivel `AUDITORIA_CLAVES_CANDIDATAS_FK_E_INDICES_COMPRAS_2026-12-18.md` agrega bloqueos concretos: falta UNIQUE `(business_id,branch_id,id)` en `supplier_payments` para la FK de componentes; falta UNIQUE `(business_id,return_id,id)` en `purchase_return_items` para la pertenencia del detalle de devolución desde el ledger de crédito; debe cerrarse la validación de moneda componente/pago y la coincidencia sucursal/producto de fuentes inventario/costo; se creó una matriz inicial de índices por tabla hija y FK (`MATRIZ_INDICES_SOPORTE_FK_COMPRAS_INVENTARIO_COSTOS_FONDOS_2026-12-18.md`), pero falta cotejar cada tupla completa, cerrar predicados parciales, generar el manifiesto exacto y validar con EXPLAIN.
5. **Transferencias caja/fondos:** cerrar eventos y estados intermedios, referencias de origen/destino, conciliación y reversión.
6. **Club:** confirmar todas las reglas agregadas de disponibilidad, lotes, vencimientos, consumo y reversión que requieren locks y constraints diferibles.
7. **Reservas e inventario:** cerrar las invariantes agregadas de reservas, stock disponible, transferencias y movimientos concurrentes.
8. **SaaS e infraestructura:** proveedor de pagos, numeración fiscal, anclaje de ciclo mensual, moneda cruzada, evidencia temporal offline, RPO/RTO, proveedor/región, cifrado y custodia de claves. Lo que no sea imprescindible para el primer esquema debe quedar explícitamente diferido, no simulado.
9. **RLS ejecutable:** convertir perfiles y matrices en predicados SQL, grants, roles y pruebas negativas/positivas para todas las entidades. La matriz documental por sí sola no habilita el despliegue.
10. **Cierre de columnas y claves:** cada una de las 202 entidades debe tener diccionario físico completo, PK, UNIQUE candidatas, FK, nulabilidad, defaults, CHECK, índices, política de mutabilidad y perfil RLS sin referencias abiertas.

La auditoría del 18/12/2026 cotejó inicialmente 201 entidades y 202 permisos; el lote 3 incorporó una entidad adicional y el inventario vigente contiene 202 entidades. El contrato `CONTRATOS_INTEGRIDAD_AGREGADA_COMPRAS_PAGOS_COSTOS.md` precisa invariantes de compras y proveedores, pero no declara resueltos los bloqueantes ni habilita DDL.

## 5. Orden propuesto por dependencias

El orden es lógico; la numeración final de archivos se definirá al comenzar la implementación y después de cerrar la sección 4.

| Lote | Contenido | Dependencias y condición de salida |
|---|---|---|
| M00 | Extensiones aprobadas, esquemas, roles de base, registro/checksum de migraciones y utilidades mínimas | Decisión de esquemas, versión PostgreSQL y política de despliegue cerradas |
| M01 | Catálogos globales y plano de plataforma: monedas, unidades/catálogos controlados, permisos y planes | Catálogos y alcance de plataforma aprobados; sin seeds tenant implícitos |
| M02 | Identidad global, autenticación referenciada, comercios, sucursales, membresías y titularidad | Contrato issuer/subject y ciclo de vida de identidad cerrado |
| M03 | Roles, permisos, asignaciones, scopes, políticas versionadas y expedientes de aprobación | Catálogo de 202 permisos, plantillas, segregación, umbrales y persistencia cerrados |
| M04 | Configuración del comercio, catálogo de productos, categorías, unidades, presentaciones, precios y costos | Moneda funcional, precisión, snapshots y reglas de costo cerrados |
| M05 | Inventario, saldos proyectados, movimientos, conteos, reservas, transferencias y eventos de costo | FK, locks, stock negativo, reservas y valuación intersucursal cerrados |
| M06 | Proveedores, compras, recepciones, obligaciones, pagos, aplicaciones y crédito de proveedor | Cadenas documentales, componentes de pago, crédito y reversos cerrados |
| M07 | Clientes, ventas, renglones, cobros iniciales/posteriores, aplicaciones, créditos y promesas | Fuentes tipadas, ventas anónimas, límites de crédito y cuenta corriente cerrados |
| M08 | Cajas, sesiones, movimientos de efectivo/fondos, arqueos, transferencias y liquidaciones | Estados de conciliación y fuentes de caja/fondos cerrados |
| M09 | Devoluciones, cancelaciones integrales, reversos de pago, ajustes y evidencias de entrega | Contratos tipados, aprobaciones, pruebas y separación cancelación/devolución cerrados |
| M10 | Club: programas, membresías, lotes, ledger, canjes, consumos, expiraciones y reversos | Fórmula comercial, FEFO, locks y consistencia con ventas/devoluciones cerrados |
| M11 | Pedidos, reservas online, entregas, catálogo público, recetas, producción y combos | Dependencias de stock, entrega, permisos y alcance v1 cerrados |
| M12 | Archivos privados, importaciones, informes, exportaciones y estados de cuenta | Catálogo de informes, storage, ACL, retención y snapshots definidos |
| M13 | Auditoría, alertas, notificaciones, grupos y entregas multicanal | Actores, destinos, retención, workers y aislamiento plataforma/tenant cerrados |
| M14 | Suscripciones SaaS, facturación, cobros de plataforma, suspensión, retención y continuidad | Plano de control, estados contractuales y límites offline definidos |
| M15 | Dispositivos, cursores, operaciones, conflictos, outbox y sincronización | Contrato online/offline, idempotencia, ACK y suspensión cerrados |

**Nota de dependencias cruzadas:** la secuencia anterior no implica que los dominios sean independientes. En particular, ventas, cobros, caja/fondos, inventario, costos, Club y reversos requieren restricciones y pruebas transaccionales conjuntas. Las tablas pueden crearse por lotes, pero no se habilitará escritura de dominio hasta que todos los componentes de su transacción estén desplegados y probados.

## 6. Orden interno de cada migración de dominio

1. Crear tipos/catálogos controlados y tablas base con PK, NOT NULL y CHECK locales.
2. Declarar claves candidatas exactas que servirán como destino de FK tenant-safe.
3. Añadir FK compuestas por tenant/sucursal, documento/renglón, actor/membresía y fuente tipada.
4. Crear índices de soporte para FK, búsquedas operativas, idempotencia y unicidad parcial.
5. Incorporar restricciones temporales y agregadas: exclusiones, locks de dominio y constraint triggers diferibles cuando sean necesarios.
6. Configurar inmutabilidad y transiciones de estado permitidas.
7. Incorporar funciones/servicios SQL mínimos solo cuando el contrato los exija; evitar lógica de negocio duplicada entre triggers y API.
8. Aplicar grants mínimos y RLS habilitado/forzado.
9. Ejecutar pruebas del dominio, tenant isolation, sucursal, concurrencia, idempotencia y rollback.
10. Registrar la evidencia y marcar el lote como habilitado solo tras superar todos los controles.

## 7. Controles obligatorios por lote

### 7.1 Integridad estructural

- Todas las FK tenant-scoped incluyen business_id; las de sucursal validan tenant y sucursal.
- No existen FK polimórficas source_type/source_id sin destino relacional.
- Toda FK tiene índice de soporte con orden compatible.
- UNIQUE parciales cubren estados vigentes e idempotencia donde corresponda.
- Los CHECK validan combinaciones por tipo y signos de importes.
- Los acumulados multirregistro no se simulan con CHECK por fila: se resuelven con transacción, locks y/o constraint trigger diferible.
- Se detectan ciclos de FK y referencias circulares antes de crear constraints; preferir referencias unidireccionales y claves candidatas justificadas.

### 7.2 Seguridad y RLS

- RLS habilitado y forzado en todas las tablas tenant-scoped.
- Contexto tenant/sucursal derivado en servidor y fijado por transacción; no confiado al cliente.
- Rol runtime sin privilegios de bypass, propiedad de tablas ni DDL.
- Pruebas con tenant A intentando leer/escribir UUID conocidos de tenant B.
- Pruebas de sucursal no autorizada y acceso consolidado limitado a sucursales habilitadas.
- Pruebas de ausencia, revocación y expiración de membresía.
- Permisos de aprobación distintos de ejecución; el aprobador no es solicitante ni ejecutor cuando aplica.
- Archivos privados inaccesibles por URL/ID sin autorización contextual.

### 7.3 Transacciones, concurrencia e idempotencia

- Dos operaciones simultáneas no pueden consumir dos veces el mismo saldo, lote, pago, componente o cantidad.
- El orden de locks es determinista y documentado por dominio.
- Reintento con la misma clave y mismo hash devuelve el resultado persistido.
- Misma clave con hash distinto devuelve conflicto sin efecto.
- Error antes del commit no deja asientos parciales.
- Timeout después del commit puede recuperarse consultando la misma clave.
- Outbox y efecto de dominio se confirman atómicamente; workers usan claim/lease y son recuperables.

### 7.4 Operación y recuperación

- Migración repetible desde base vacía.
- Snapshot/backup previo a cambios destructivos o de alto riesgo.
- Restauración probada en entorno aislado.
- Verificación de checksum y estado de migración.
- Tiempo de ejecución, locks y riesgo de bloqueo registrados.
- Procedimiento de rollback o migración correctiva documentado; no borrar hechos financieros para revertir.

## 8. Pruebas mínimas antes de habilitar cada dominio

1. Instalación completa desde cero hasta la versión objetivo.
2. Aplicación de migraciones pendientes sobre una base de la versión anterior.
3. Rechazo de checksum modificado y de ejecución concurrente del migrador.
4. FK tenant-safe y branch-safe con IDs válidos de otro comercio/sucursal.
5. RLS SELECT/INSERT/UPDATE/DELETE con rol runtime real, incluidos casos negativos.
6. Append-only de hechos confirmados y compensación tipada.
7. Dos sesiones concurrentes sobre el mismo recurso y validación de no sobreconsumo.
8. Reintentos, timeout pre/post commit e idempotencia.
9. Aprobación vencida, reutilizada, con payload alterado y actor no independiente.
10. Rollback transaccional y restauración desde backup.
11. Integridad de snapshots, archivos y hashes donde aplique.
12. Regresión cruzada de dominios afectados.

## 9. Primer entregable de implementación cuando se autorice

La primera entrega técnica no será un esquema completo habilitado para operación. Será un **esqueleto de migraciones y entorno de pruebas** que contenga únicamente:
- Convención de versiones, checksum y lock del migrador.
- Extensiones estrictamente necesarias y aprobadas.
- Esquemas y roles de despliegue/runtime con privilegios mínimos.
- Pruebas de instalación limpia y verificación de permisos de base.
- Documentación de ejecución local/CI y recuperación.

No se incorporarán datos de negocio, credenciales reales, secretos ni funcionalidades comerciales en ese primer entregable.

## 10. Criterio de aprobación para iniciar DDL

Se podrá comenzar a escribir migraciones solo cuando:
- Los diez bloqueantes de la sección 4 estén cerrados o formalmente diferidos con alcance y responsable definidos.
- El inventario de 202 entidades esté completo columna por columna.
- Las 202 capacidades estén mapeadas a permisos, alcance, segregación y políticas RLS ejecutables.
- La matriz de invariantes incluya casos positivos, negativos y concurrentes por dominio.
- El entorno PostgreSQL objetivo, roles, esquemas, extensiones y estrategia de despliegue estén aprobados.
- Exista una rama de trabajo y un Pull Request para revisión.

**Resultado esperado:** una secuencia de migraciones determinista, segura, auditable y reproducible. Hasta que se cumplan estas condiciones, el estado del proyecto sigue siendo diseño documental y no hay DDL ni backend implementados.

## Cierre explícito de FK de compras y recepciones

El diccionario físico de compras §24 y §31 enumera las tuplas de la cadena compra/renglón/recepción/detalle/diferencia/cierre/devolución. Se cotejaron las claves tenant-safe maestras, se corrigió el orden de la FK de presentación y se cerró documentalmente la integridad de sucursal: UNIQUE (business_id,branch_id,id) en recepciones y diferencias; FK de diferencia a recepción con sucursal incluida; FK de eventos a diferencia con sucursal incluida; y referencia directa al detalle sin purchase_item_id redundante. Se preserva la recepción autorizada en sucursal alternativa a la compra. Este avance es documental y no desbloquea M06. Siguen pendientes la consistencia del resto de claves extendidas, la cadena con movimientos de inventario/costo, los índices hijos definitivos y las pruebas PostgreSQL.



## Integración recepción/devolución con inventario y costo — 18/12/2026

La decisión de diseño se consolida en [CIERRE_CADENA_RECEPCIONES_DEVOLUCIONES_INVENTARIO_COSTOS_2026-12-18.md](CIERRE_CADENA_RECEPCIONES_DEVOLUCIONES_INVENTARIO_COSTOS_2026-12-18.md): FK tipadas desde movimientos/eventos hacia detalles de recepción/devolución; claves candidatas tenant-safe en los detalles; FK de evento de costo a movimiento por comercio/sucursal/producto; y constraint trigger diferible para igualdad de sucursal/producto/unidad/cantidad y existencia coordinada de ambos ledgers. No hay referencias inversas desde documentos ni FK polimórficas.

Antes de M06 se deben materializar las FK e índices exactos, escribir y probar el trigger diferible, cubrir los 18 casos de aceptación del contrato, verificar RLS y EXPLAIN, y comprobar rollback/idempotencia/concurrencia. La decisión documental no genera DDL ni desbloquea M06.



### Manifiesto exacto FK/índices de recepción y devolución — 18/12/2026

Consultar [MANIFIESTO_FK_INDICES_CADENA_RECEPCIONES_DEVOLUCIONES_INVENTARIO_COSTOS_2026-12-18.md](MANIFIESTO_FK_INDICES_CADENA_RECEPCIONES_DEVOLUCIONES_INVENTARIO_COSTOS_2026-12-18.md). El orden de migración deberá crear primero las claves candidatas (business_id,id) de ambos detalles, luego las FK tipadas, los cuatro índices UNIQUE parciales por fuente y el índice no único para FK-PCE-IM, y finalmente el constraint trigger diferible y sus pruebas. No agregar base_unit_id a product_cost_events: comparar products.base_unit_id con detalle y movimiento.

La especificación no es DDL ejecutable ni desbloquea M06.


### Diseño de constraint trigger diferible para recepciones/devoluciones — 18/12/2026

Consultar [DISENO_CONSTRAINT_TRIGGER_DIFERIBLE_CADENA_RECEPCIONES_DEVOLUCIONES_INVENTARIO_COSTOS_2026-12-18.md](DISENO_CONSTRAINT_TRIGGER_DIFERIBLE_CADENA_RECEPCIONES_DEVOLUCIONES_INVENTARIO_COSTOS_2026-12-18.md). Antes de generar DDL, la migración deberá respetar la separación entre:
1. locks de dominio adquiridos por el servicio antes de escribir;
2. guardas inmediatas de append-only y mutabilidad;
3. constraint triggers AFTER ROW DEFERRABLE INITIALLY DEFERRED que revalidan el estado final;
4. FK/UNIQUE/CHECK declarativos que impiden referencias inválidas y doble fuente.

No asumir que el trigger diferido evita carreras por sí solo. Runtime no debe recibir DML directo sobre ledgers; los servicios/procedimientos deben adquirir cabeceras, detalles, saldos y proyecciones en orden canónico, releer acumulados bajo lock y confirmar documento, ledgers, proyecciones e idempotencia en una sola transacción. Las pruebas deben usar dos sesiones reales y cubrir el aislamiento elegido, conflictos de serialización, rollback e idempotencia.

El diseño enumera 32 pruebas bloqueantes. Ya quedaron cerrados documentalmente la elegibilidad de productos no inventariables, los estados draft/dispatched/cancelled de devolución y las claves exactas de lock de inventory_balances y product_branch_cost_state. Permanece pendiente la política monetaria de valuación de devoluciones inventariables, además de DDL, pruebas PostgreSQL reales, RLS, rollback, concurrencia, idempotencia y EXPLAIN. No es SQL ejecutable ni desbloquea M06.


### Dependencias cerradas para trigger de recepciones/devoluciones — 18/12/2026

El diseño de trigger ya fija: elegibilidad por products.tracks_stock; ausencia total de movimiento, evento y proyecciones para productos no inventariables; estado final purchase_returns.dispatched; y locks por las PK exactas de inventory_balances y product_branch_cost_state, precedidos por lock de products. La devolución física v1 queda limitada a productos con control de stock.

Antes de DDL permanece abierta la política monetaria de valuación de devoluciones inventariables, además de la implementación y pruebas reales. No interpretar el cierre de estas dependencias como aprobación de la fórmula de valuación ni como desbloqueo de M06.

## Anexo — especificación pre-SQL de FK y constraint trigger para recepciones/devoluciones (18/12/2026)

La secuencia documental específica de la cadena de compras → recepción/devolución → inventario → costos está en [ESPECIFICACION_MIGRACION_FK_TRIGGER_RECEPCIONES_DEVOLUCIONES_2026-12-18.md](ESPECIFICACION_MIGRACION_FK_TRIGGER_RECEPCIONES_DEVOLUCIONES_2026-12-18.md). Este anexo no reserva número de migración ni autoriza SQL.

El cotejo confirmó `purchase_receipts.status='confirmed'`, `purchase_receipt_items.unit_cost_base_snapshot NUMERIC(20,6)` y `product_cost_events.unit_cost NUMERIC(20,6)`. La comparación unit_cost/snapshot es exacta en NUMERIC; no se impone fórmula sobre `value_delta` sin regla aprobada.

Antes de escribir SQL deben cerrarse el modelo de privilegios/RLS de la función, la fórmula de `value_delta` si se valida, la valuación de devolución y los criterios de rendimiento. Las migraciones aplicadas serán inmutables, versionadas y ejecutadas por el migrador con rol de despliegue. M06 continúa bloqueado.


## Decisión documental de seguridad del constraint trigger — 18/12/2026

El modelo objetivo es una función SECURITY DEFINER estrictamente de solo lectura, propiedad de un rol técnico NOLOGIN sin BYPASSRLS ni ownership de tablas protegidas. El rol recibe SELECT mínimo y una política RLS exclusiva tenant-only, sin filtro de sucursal, para comprobar historia entre sucursales del mismo comercio. Runtime conserva RLS y alcance de sucursal; no recibe grants transversales ni DML sobre ledgers. La función usa search_path cerrado, referencias calificadas, sin SQL dinámico ni API/RPC. La decisión es condicional a pruebas PostgreSQL reales; si invoker resulta suficiente, se prefiere invoker. No se genera SQL ni se habilita M06. Detalle: `docs/CONTRATO_SEGURIDAD_FUNCION_TRIGGER_INTEGRIDAD_RECEPCIONES_DEVOLUCIONES_2026-12-18.md`.

## 8. Harness de validación RLS/trigger

Se agregó `tests/postgresql/rls_integrity_harness/` con una fixture PostgreSQL sintética para verificar roles, RLS/FORCE RLS, combinación de políticas, lectura transversal del validador, límites runtime, DML y rechazo diferido. El harness no representa el esquema físico de producción ni autoriza migración.

Punto de seguridad: una GUC personalizada puede cambiarse desde SQL arbitrario. `SET LOCAL` limpia el contexto al finalizar la transacción, pero no autentica su valor. El modelo exige conexión SQL exclusiva de la API autenticada; si se requiere resistencia a runtime comprometido/inyección SQL, hay que reemplazar el contexto GUC por un mecanismo autenticado antes del DDL.

Scripts preparados, no ejecutados. Ver `tests/postgresql/rls_integrity_harness/README.md`. M06 sigue bloqueado.
