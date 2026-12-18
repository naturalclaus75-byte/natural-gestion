# Auditoría cruzada integral de diccionarios físicos y matrices — NaturalGestion

**Fecha:** 18 de diciembre de 2026.  
**Estado:** auditoría documental transversal completada; quedan cierres físicos y decisiones previas al DDL.  
**Base:** rama `main`; matriz maestra, inventario RLS, matriz relacional, modelo, reglas, arquitectura, seguridad, diccionarios físicos y revisiones relacionales por dominio.  
**Alcance:** coherencia entre entidades, claves y relaciones tenant-safe, ledgers, transacciones, permisos/RLS, sincronización y reglas comerciales compartidas.  
**No es:** esquema SQL ejecutable, auditoría sobre una base PostgreSQL, prueba de RLS, prueba de concurrencia ni aprobación para generar DDL.

## 1. Dictamen ejecutivo

La revisión confirma que la arquitectura documental conserva un modelo de **193 entidades**, sin necesidad demostrada de incorporar entidades nuevas. Se compararon los nombres de entidades de las tablas de la matriz maestra y del inventario físico/RLS: ambos contienen exactamente 193 nombres, sin faltantes ni sobrantes.

La coherencia transversal es buena en los principios estructurales: separación G/T/B/H/X; tenant-safe mediante claves compuestas; alcance de sucursal adicional a RLS; ledgers append-only; correcciones compensatorias; idempotencia; y confirmación atómica de los efectos comerciales. Los documentos de pedidos/entregas/producción y sincronización se incorporan al mismo marco, sin ampliar el allowlist offline aprobado.

Se detectó, no obstante, un problema de mantenimiento documental: **tres revisiones físicas conservan como pendientes hallazgos que ya fueron corregidos en sus diccionarios vigentes**. Se registra su conciliación en las secciones siguientes y se agregan notas de reconciliación a esos documentos para que el lector no aplique hallazgos obsoletos. También quedan decisiones y contratos físicos verdaderamente abiertos, enumerados en la sección 6.

**Conclusión:** el modelo está más consolidado, pero no está cerrado para DDL definitivo. Primero deben completarse los contratos físicos restantes, alinear las revisiones históricas, aprobar los pendientes funcionales y preparar pruebas ejecutables.

## 2. Cobertura y correspondencia de entidades

### 2.1 Matriz maestra e inventario RLS

- `docs/MATRIZ_ENTIDADES_POSTGRESQL.md`: 193 entidades.
- `docs/INVENTARIO_FISICO_Y_PERFILES_RLS.md`: 193 entidades.
- Comparación de nombres: conjuntos idénticos; cero entidades exclusivas de una matriz.
- `subscription_plans` está incluida en ambas. La matriz la presenta como formalización del nombre legado `plans`; el inventario la identifica como catálogo global versionado.
- Las entidades de pedidos, reservas, entregas, producción, alertas, grupos de notificación y sincronización ya forman parte de las 193.

La igualdad anterior es una comprobación documental de listas. No acredita que existan 193 tablas en PostgreSQL: todavía no hay esquema implementado.

### 2.2 Diccionarios y revisiones cubiertos

Se contrastaron los diccionarios de identidad/core y gobierno; catálogo/precios/costos; inventario; compras/proveedores; ventas/cobros; cajas/fondos; Club; pedidos/reservas/catálogo/entregas/producción; informes/archivos; auditoría/alertas/notificaciones; suscripciones SaaS; y sincronización/offline. También se contrastaron sus revisiones relacionales específicas y los documentos transversales de arquitectura, reglas, modelo, roles/permisos, políticas RLS y seguridad.

## 3. Invariantes transversales que se mantienen coherentes

1. **Aislamiento:** cada relación de negocio debe demostrar pertenencia al mismo comercio mediante FK compuesta; cuando corresponda, también debe demostrar sucursal, cliente, proveedor, producto, moneda o documento padre.
2. **Autorización:** RLS limita tenant; la API valida identidad, membresía activa, permiso atómico, sucursal, estado SaaS y reglas del dominio. Ocultar controles de interfaz no concede seguridad.
3. **Ledgers:** stock, caja/fondos, crédito monetario, puntos del Club, costos y auditoría conservan hechos append-only. Las correcciones se realizan por asientos/eventos compensatorios, nunca reescribiendo hechos confirmados.
4. **Transacciones:** el documento de origen, sus efectos financieros/físicos, proyecciones y respuesta idempotente se confirman en una misma transacción de dominio, con locks y restricciones agregadas cuando corresponda.
5. **Idempotencia:** las claves tienen ámbito de negocio y operación; los reintentos no duplican efectos. En sincronización offline el ámbito incluye el registro del dispositivo.
6. **Pagos:** componentes de cobro/pago son la fuente de los movimientos de caja/fondos. La referencia es unidireccional desde el ledger al componente; un componente no puede producir simultáneamente efectivo y fondos.
7. **Compras:** compra, recepción física, obligación, pago, aplicación y crédito de proveedor son hechos separados. Solo la recepción aceptada modifica inventario.
8. **Ventas y devoluciones:** venta, cobro, aplicación, crédito monetario, devolución física y reversión de puntos son procesos separados y coordinados. El crédito monetario no se mezcla con puntos del Club.
9. **Inventario y costos:** `inventory_movements` es el ledger físico; `inventory_balances` es proyección. Los eventos de costo no sustituyen movimientos físicos y se correlacionan sin FK inversa circular.
10. **Pedidos y producción:** pedido no equivale a venta; reservas no mueven stock; entregas parciales producen ventas separadas e idempotentes; producción consume ingredientes y registra salidas atómicamente; los combos utilizan un único modo de stock por operación.
11. **SaaS:** el estado contractual reside en el plano de control de plataforma, separado del estado administrativo del comercio. La restauración de un tenant no puede revertir suspensión, cancelación ni revocaciones.
12. **Offline:** primera versión permite consultar datos sincronizados y registrar ventas/cobros asociados bajo las condiciones aprobadas. Compras, transferencias, ajustes, canjes, reservas, entregas y producción permanecen fuera del modo offline.

## 4. Reconciliaciones de revisiones físicas con diccionarios vigentes

Las revisiones siguientes describen correctamente los riesgos que encontraron en su momento, pero su texto de hallazgos/pedientes no fue actualizado después de incorporar las correcciones a los diccionarios. Se deben leer con esta conciliación:

### RC-01 — Fuentes de movimientos de inventario

La revisión `REVISION_FISICA_RELACIONAL_INVENTARIO_TRANSFERENCIAS.md` todavía describe `inventory_movements.source_domain/source_id/source_line_id` como referencia polimórfica pendiente. El diccionario vigente `DICCIONARIO_FISICO_INVENTARIO_MOVIMIENTOS.md` ya no define esas columnas: enumera referencias tipadas por origen, CHECK por `movement_type`, unicidad parcial por fuente y dirección unidireccional desde el movimiento al detalle de origen.

**Estado conciliado:** la corrección de diseño está incorporada en el diccionario. La revisión histórica debe marcar este hallazgo como resuelto documentalmente. Siguen pendientes las tuplas FK finales, constraints diferibles donde correspondan, catálogo definitivo de fuentes y pruebas PostgreSQL.

### RC-02 — Fuentes de eventos de costo y regularizaciones

La revisión `REVISION_FISICA_RELACIONAL_COSTOS_Y_STOCK_NEGATIVO.md` todavía menciona `source_type/source_id/source_line_id` y `receipt_source_type/receipt_source_id/receipt_source_line_id` como campos polimórficos vigentes. El diccionario `DICCIONARIO_FISICO_CATALOGO_PRECIOS_COSTOS.md` ya especifica columnas de fuente tipadas, CHECK de exclusividad por tipo de evento, vínculo de `product_cost_events` hacia `inventory_movement_id` y ausencia de FK inversa.

**Estado conciliado:** resuelto documentalmente en el diccionario. Permanecen pendientes la definición exacta de claves candidatas/FK, precisión y redondeo de regularizaciones, constraints agregadas, pruebas y la decisión sobre regularización por transferencia entrante en destino.

### RC-03 — Fuentes y aplicación del crédito de proveedor

La revisión `REVISION_FISICA_RELACIONAL_COMPRAS_PAGOS_CREDITOS_PROVEEDOR.md` conserva como hallazgos abiertos el origen polimórfico de `supplier_credit_ledger`, el evento duplicado `credit_applied` y la relación circular de componentes con caja/fondos. El diccionario vigente `DICCIONARIO_FISICO_COMPRAS_PROVEEDORES_RECEPCIONES.md` ya define fuentes tipadas (`source_supplier_payment_id`, `source_purchase_return_id`, `source_purchase_return_item_id`), excluye `credit_applied` del ledger y establece que `payable_applications` es el registro canónico de aplicaciones. También elimina las referencias inversas desde `supplier_payment_components` a los ledgers. El detalle `purchase_receipt_items` ya contiene `purchase_id` redundante para demostrar que recepción y renglón pertenecen a la misma compra.

**Estado conciliado:** estos cuatro puntos están resueltos documentalmente en el diccionario vigente. La revisión debe marcarlos como resueltos y conservar como pendientes únicamente los contratos no cerrados: tipos/check finales de fuentes externas, reversión de pagos/aplicaciones/devoluciones/créditos, constraints agregadas y pruebas.

### RC-04 — Dirección de los vínculos de caja y cobros

Los diccionarios de ventas/cobros, compras/pagos y cajas/fondos coinciden en que los ledgers de efectivo/fondos referencian los componentes financieros; los componentes no guardan referencias inversas a movimientos. La matriz relacional ya refleja esta regla. Se considera una decisión transversal consolidada.

## 5. Hallazgos transversales y acciones

| ID | Hallazgo | Severidad | Acción previa al DDL |
|---|---|---|---|
| X-01 | Revisiones de inventario, costos y compras conservan pendientes ya resueltos en diccionarios vigentes. | Alta documental | Incorporar notas de reconciliación y mantener una sola fuente vigente por contrato. |
| X-02 | La matriz relacional contiene el resumen de varios dominios, pero no consolida con el mismo detalle todos los cierres de ventas, compras, Club, identidad, SaaS y sincronización. | Media | Mantener enlaces y añadir referencias a las revisiones específicas; evitar duplicar contratos completos. |
| X-03 | Varias reglas agregadas no pueden protegerse con CHECK de fila: sumas de componentes, aplicaciones, cantidades acumuladas, lotes/consumos, prorrateos, saldos y exclusividad entre ledgers. | Alta técnica | Definir constraints diferibles, triggers o servicios transaccionales, con orden de locks y pruebas de concurrencia. |
| X-04 | Los predicados RLS SQL, privilegios runtime, funciones y pruebas negativas todavía no están implementados. | Crítica previa a producción | Aprobar SQL por tabla/operación y probar con roles reales sin BYPASSRLS. |
| X-05 | La matriz de permisos aún requiere cierre de asignaciones efectivas, acciones atómicas y segregación de funciones en operaciones sensibles. | Alta | Trazar cada transición y excepción a permiso, alcance, actor y evento de auditoría. |
| X-06 | Persisten referencias cuya tupla final o estrategia de integridad depende de decisión entre FK redundante y constraint trigger diferible. | Alta | Cerrar claves candidatas y FK exactas por cadena documental antes del DDL. |
| X-07 | Persisten decisiones funcionales/operativas no cerradas en reversión de canje, transferencias caja-fondo parciales, costos por transferencia entrante y otros procesos de reversión. | Alta | Resolver cada caso sin alterar reglas ya aprobadas ni sumar entidades por conveniencia. |
| X-08 | La evidencia temporal de operaciones offline frente a suspensión SaaS no puede basarse solo en reloj local, firma del grant o secuencia del dispositivo. | Crítica | Definir fuente temporal confiable; sin evidencia suficiente, mantener revisión manual y no aceptar automáticamente. |
| X-09 | Proveedores de identidad, pago, almacenamiento, cifrado/llaves, antimalware, región, RPO/RTO y retenciones específicas siguen sin decisión final. | Alta para producción | Resolver arquitectura/operación y contratos externos antes de desplegar. |
| X-10 | No existen todavía DDL, migraciones, API, backend, workers, web, Android ni pruebas ejecutables de NaturalGestion. | Bloqueante de implementación | No declarar cierre técnico ni producción hasta construir y validar esos componentes. |

## 6. Pendientes funcionales y físicos que continúan abiertos

### 6.1 Ventas, cobros y crédito de clientes
- Cerrar el contrato de reversión de devoluciones, CHECK de tipos/signos del ledger y restricciones agregadas de componentes, aplicaciones y crédito.
- Completar FK/contratos de caja, inventario, costos y Club con sus pruebas concurrentes.
- Definir RLS SQL y permisos efectivos por operación.

### 6.2 Compras, proveedores y créditos
- Cerrar tipos/check de fuentes de crédito externas, reversión de pagos, aplicaciones y devoluciones.
- Aprobar restricciones agregadas de recepción, devolución, pagos, aplicaciones y costos capitalizables.
- Completar segregación de funciones y pruebas.

### 6.3 Caja, fondos y liquidaciones
- Resolver si las transferencias entre caja y cuenta de fondos admiten recepción parcial y, si se admite, definir eventos/entidad de etapa antes de tocar las 193 entidades.
- Cerrar tipos de fuente, XOR, unicidad por etapa y alcance de cuentas globales/de sucursal.
- Completar aprobaciones, conciliación y pruebas.

### 6.4 Inventario y costos
- Cerrar catálogo de fuentes tipadas, tuplas FK y triggers diferibles para las relaciones entre documentos y movimientos.
- Definir resolución de diferencias y granularidad de efectos por etapa.
- Resolver si una transferencia entrante puede regularizar stock negativo en destino, conservando costo de origen.
- Cerrar precisión, redondeo y conciliación de costos.

### 6.5 Club de Beneficios
- Resolver cómo restaurar puntos al revertir un canje, conservando el vencimiento original y tratando lotes que vencieron mientras el canje estaba vigente; no reactivar lotes vencidos silenciosamente.
- Formalizar la partición de acreditaciones que primero compensan saldo negativo y luego crean lotes disponibles.
- Completar fórmula de acumulación, reglas de elegibilidad, suspensión de membresía, recompensas y permisos.
- Completar constraints, RLS y pruebas.

### 6.6 Identidad, permisos y seguridad
- Seleccionar proveedor de identidad y vínculo durable `issuer + subject`; no vincular cuentas por coincidencia de email.
- Cerrar restricciones transaccionales de alcance `all_branches/selected_branches`, reingreso de membresía y actores de plataforma.
- Definir principales de servicio, MFA/autenticación reciente, límites de intentos y retención de evidencias.
- Convertir la matriz RLS y de roles en políticas SQL y permisos runtime probados.

### 6.7 SaaS y continuidad
- Formalizar el anclaje mensual de ciclos en días 29–31 y cambios de moneda.
- Elegir proveedor de pago y definir conciliación/webhooks.
- Definir evidencia temporal confiable para operaciones offline durante suspensión tardía.
- Definir RPO/RTO, infraestructura/región, cifrado, custodia de claves y manifiesto de consistencia DB/archivos.

### 6.8 Archivos, informes y notificaciones
- Definir propietario tipado de archivos, proveedor/región, cifrado, antimalware, TTL/revocación de URLs, retención y holds legales.
- Definir watermarks/snapshot reproducible, límites de ejecución y lease de workers.
- Cerrar proveedores, consentimiento, límites, estados de entrega y retención de notificaciones.

### 6.9 Pedidos, entregas y producción
- Validar en pruebas el prorrateo de envío y residual de redondeo en última entrega.
- Cerrar estados/transiciones, verificación de cliente externo, vencimiento de reservas, costos/mermas/rendimientos y seguridad del endpoint público.
- Validar FK compuestas y triggers de acumulados, ciclos de recetas/combos y atomicidad de conversión de entrega en venta.

### 6.10 Sincronización offline
- Elegir librería SQLite/cifrado, protocolo, algoritmo de cursor, backoff, cuotas, retención y SLA.
- Definir payloads versionados y contratos concretos de cada comando.
- Implementar workers/leases, RLS y pruebas de caída, reintento, restauración, concurrencia y revocación.
- Mantener el allowlist offline aprobado; no ampliar operaciones por inferencia.

## 7. Criterio de cierre antes del DDL

No autorizar DDL definitivo hasta que cada entidad y relación tenga:
1. Columnas y tipos finales, nulabilidad, defaults y precisión.
2. PK, claves candidatas, FK compuestas y CHECK explícitos, con tenant/sucursal/titular coincidentes.
3. Estrategia definida para invariantes entre filas y temporales.
4. Política de borrado/retención y comportamiento de reversión.
5. Perfil RLS, permiso atómico, alcance de sucursal y actor de auditoría.
6. Transacción, locks, idempotencia, secuencia y recuperación.
7. Casos de aceptación automatizables y pruebas PostgreSQL con roles reales.

La matriz maestra y el inventario RLS deberán seguir reconciliados en 193 entidades; cualquier alta futura requiere justificación, actualización simultánea de ambos y revisión del diccionario/relaciones.

## 8. Dictamen final

La auditoría cruzada documental confirma igualdad entre matriz maestra e inventario RLS (193/193) y consolida invariantes compartidas. Se identificaron y conciliaron tres grupos de hallazgos obsoletos en revisiones anteriores, que se deben marcar como resueltos documentalmente en sus documentos de dominio. Los pendientes reales se mantienen explícitos; no se han convertido en decisiones implícitas.

**No se crea ni aprueba DDL.** No se implementaron tablas, migraciones, RLS SQL, backend, API, workers, aplicación web/Android ni servicios. No se ejecutaron pruebas PostgreSQL, SQLite, concurrencia, carga ni recuperación. Natural Claus permanece intacto.


## Actualización de etapa — contrato de reversión de devoluciones de ventas, 18 de diciembre de 2026

Se incorporó [CONTRATO_FISICO_REVERSO_DEVOLUCIONES_VENTAS.md](CONTRATO_FISICO_REVERSO_DEVOLUCIONES_VENTAS.md) y se vinculó desde el diccionario de ventas, la revisión relacional de ventas y la matriz relacional. El pendiente 6.1 de reversión de devoluciones queda **definido documentalmente**: documento compensatorio total/parcial sin entidad nueva, crédito revertido sin salida de caja, reversión física solo con mercadería disponible, costo y Club en sus ledgers respectivos, no reactivar lotes vencidos y atomicidad integral.

La etapa no cierra implementación: todavía deben incorporarse formalmente los campos/claves a diccionarios y matrices, definir estados/permisos finales y construir/probar DDL, constraints agregadas, locks y transacciones PostgreSQL. El resto de pendientes de 6.1 (CHECK, saldos/proyecciones, RLS y pruebas) continúa abierto.


### Incorporación física del contrato de reversión — 18 de diciembre de 2026

Los campos y relaciones del contrato de reversión de devoluciones quedaron incorporados formalmente como extensiones de entidades existentes en `DICCIONARIO_FISICO_VENTAS_CLIENTES_COBROS.md`, `MATRIZ_RELACIONES_CLAVES_FORANEAS_RESTRICCIONES.md` e `INVENTARIO_FISICO_Y_PERFILES_RLS.md`. La matriz RLS documenta el alcance de comercio/sucursal y la exigencia de permiso atómico específico, manteniendo pendientes los predicados SQL y las pruebas. No se incorporó ninguna entidad: la matriz maestra permanece sin cambios y el total esperado sigue siendo 193.

El roadmap marca completada la incorporación documental de campos/relaciones y el alcance RLS. Siguen pendientes el cierre de estados/permisos, constraints agregadas/diferibles y pruebas PostgreSQL.


## Actualización — contrato físico de reversión de canjes del Club, 18 de diciembre de 2026
Se incorporó `docs/CONTRATO_FISICO_REVERSO_CANJES_CLUB.md` y se integró en el diccionario físico y la revisión relacional del Club, la matriz de relaciones, el inventario RLS y las matrices de permisos/RLS. La regla funcional queda cerrada: los puntos se restauran únicamente al lote consumido originalmente y solo si continúa vigente; los lotes vencidos no se reactivan ni se sustituyen con acreditaciones posteriores. La reversión requiere cancelación efectiva de la entrega o recuperación física verificable; beneficios digitales emitidos/activados/consumidos son irreversibles por el flujo ordinario. Los efectos requeridos se confirman atómicamente, sin caja ni crédito monetario. No se agregan entidades; el total documental permanece en 193.

Quedan pendientes para el cierre físico previo al DDL: columnas/tipos exactos y CHECK para representar la porción restaurada y no restaurable sin inflar el saldo, FK compuestas y límites agregados por consumo/canje, estados definitivos de entrega, predicados SQL/grants RLS y pruebas PostgreSQL de concurrencia, idempotencia y rollback. La regla funcional no equivale a implementación.


## Actualización — cierre de desglose físico del ledger del Club, 18 de diciembre de 2026
Se cerró documentalmente la representación de deuda y lotes en `DICCIONARIO_FISICO_CLUB_BENEFICIOS.md` y `REVISION_FISICA_RELACIONAL_CLUB_BENEFICIOS.md`, y se incorporaron sus FK/constraints a la matriz relacional. Los créditos ordinarios se desglosan entre deuda cancelada y puntos que crean lotes; las reversiones de ventas, entre disponibilidad recuperada del lote original y deuda creada; las reversiones de canje, entre puntos restaurados al lote original vigente y puntos vencidos no restaurables. La porción vencida queda en eventos/detalle sin asiento positivo de ledger. La conciliación de deuda y disponibilidad se deriva; no se agrega entidad y el modelo permanece en 193.

Quedan pendientes cierre de columnas/FK de las demás entidades del Club, estados definitivos de entrega, política de membresía suspendida, fórmula comercial de acumulación, predicados RLS SQL, constraints agregadas ejecutables y pruebas PostgreSQL. La documentación no implica DDL ni implementación.


## Cierre físico del Club de Beneficios — 18 de diciembre de 2026

Se contrastaron las once entidades del Club entre diccionario físico, revisión relacional, matriz FK, inventario RLS, matriz de permisos y matriz RLS. Se cerraron documentalmente columnas/tipos/nulabilidad, claves, relaciones compuestas tenant-safe, índices, estados de membresía y entrega, y permisos atómicos. No se incorporaron entidades: la matriz maestra y el inventario permanecen en 193.

Decisiones añadidas: membresía suspendida/inactiva conserva puntos e historial y bloquea acumulación/canje; vencimientos siguen por lote; entrega física se revierte solo por porción no entregada/cancelable o físicamente recuperada; digital emitido/activado/consumido no admite reversión ordinaria. El acceso consolidado requiere permiso específico. Ledger/lotes/consumos/eventos confirmados son append-only y su escritura queda en transacciones de dominio.

Pendiente antes del DDL: aprobar fórmula comercial de acumulación (base elegible, pagos parciales, exclusiones y redondeo); traducir predicados RLS/grants a SQL; implementar constraints agregadas/procedimientos y ejecutar pruebas PostgreSQL de aislamiento, concurrencia, expiración, idempotencia y rollback. La documentación no acredita implementación ni pruebas ejecutadas.


## Cierre de fórmula de acumulación Club — 18 de diciembre de 2026

Se contrastó la regla comercial con el snapshot de venta, renglones, cobros, aplicaciones, crédito de cliente y devoluciones. Queda definido: devengamiento único al confirmar venta elegible; base neta de descuentos y antes de impuestos; fórmula versionada con FLOOR al total de venta; mismo cálculo para contado/crédito/parcial; cobros, anticipos y créditos aplicados no duplican puntos; devolución revierte proporcionalmente base/puntos originales con HALF_UP acumulado y ajuste exacto al completar el renglón. La membresía debe estar activa al confirmar y no hay acreditación retroactiva.

Se agregó `sale_return_items.eligible_base_reversed` como snapshot para la reversión parcial. La matriz FK contempla unicidad de `sale_earn` por venta/membresía, fuente tipada de cada renglón devuelto y validación agregada bajo locks. La política no mezcla el ledger monetario de crédito del cliente con el ledger de puntos.

El criterio está cerrado documentalmente. Continúan pendientes SQL/grants RLS, constraints/procedimientos transaccionales y pruebas reales. No se ha ejecutado DDL ni backend.

## Actualización posterior — inventario de entidades y discrepancias de transferencias (18 de diciembre de 2026)

Las referencias históricas a 193 entidades en esta auditoría corresponden al corte anterior a las incorporaciones documentadas posteriormente. El inventario global pasó luego a 201 entidades mediante contratos tipados de cobros, reversiones y evidencia; la auditoría del lote 3 incorporó una entidad adicional, `stock_transfer_discrepancy_events`, para separar el hecho inmutable de detección de sus resoluciones append-only.

**Conteo vigente verificado en main:** matriz maestra 202 entidades e inventario RLS 202 entidades. La nueva entidad aparece en ambos, en la matriz de relaciones y en el diccionario físico de inventario. No se altera el histórico de auditoría de los cortes anteriores; este apartado establece el total vigente.

La referencia polimórfica de fuentes de `inventory_movements` ya fue sustituida por FK tipadas; la revisión física previa se concilia en [REVISION_FISICA_RELACIONAL_INVENTARIO_TRANSFERENCIAS.md](REVISION_FISICA_RELACIONAL_INVENTARIO_TRANSFERENCIAS.md) §13. La cobertura y las brechas de inventario están en [AUDITORIA_COBERTURA_COLUMNAS_INVENTARIO_TRANSFERENCIAS_2026-12-18.md](AUDITORIA_COBERTURA_COLUMNAS_INVENTARIO_TRANSFERENCIAS_2026-12-18.md).
