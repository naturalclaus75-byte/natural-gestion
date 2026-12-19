# Mapa de correspondencia: modelo inicial vs. modelo físico actual

**Fecha:** 19 de diciembre de 2026  
**Origen:** `docs/MODELO_DE_DATOS.md`, rama histórica `docs/modelo-datos-inicial`.  
**Destino:** diccionarios y contratos de `main`.  
**Estado:** análisis documental; no constituye migración, DDL ni aprobación de esquema productivo.

## 1. Criterio de lectura

- **1:1:** el concepto conserva una entidad principal, aunque cambien campos o restricciones.
- **Split:** una entidad inicial se distribuye entre varias entidades actuales.
- **Merge/reemplazo:** varias ideas iniciales quedan consolidadas o sustituidas por otro contrato.
- **Nuevo:** el dominio actual agrega entidades sin equivalente histórico.
- **Pendiente:** no se encontró un destino físico suficientemente definido en los documentos cotejados; no se debe inventar una tabla ni forzar una equivalencia.

La correspondencia identifica conceptos y responsabilidades, no compatibilidad de columnas. Los nombres históricos no autorizan copiar tipos, estados, claves ni relaciones.

## 2. Matriz entidad por entidad

| Entidad/concepto histórico | Correspondencia actual en main | Tipo | Diferencia o transformación obligatoria | Prioridad |
|---|---|---|---|---|
| `users` | `users` en CORE_IDENTIDAD_TENANCY | 1:1 revisado | Identidad global; autenticación delegada, estados y verificación server-side. No mezclar usuario con cliente comercial. | Alta |
| `businesses` | `businesses` | 1:1 revisado | Tenant separado del ciclo contractual SaaS; no trasladar estados trial/suspended de suscripción al estado administrativo del comercio. | Alta |
| `business_memberships` | `business_memberships`, invitaciones, historial y gobierno de identidad | Split/ampliado | Ciclo invitación/aceptación/suspensión/revocación, titularidad y recuperación se modelan por contratos separados. | Alta |
| `branches` | `branches` | 1:1 revisado | Alcance y relaciones tenant-safe; sucursal es dimensión de operación, no un rol. | Alta |
| `roles` | `roles` | 1:1 revisado | Roles tenant-scoped; rol reservado `titular_operativo` protegido y no asignable libremente. | Alta |
| `permissions` | `permissions` catálogo global | Reemplazo/ampliado | Códigos atómicos, clasificación, alcance y segregación; no usar permisos genéricos ni comodines. | Bloqueante seguridad |
| `membership_roles` | `membership_roles` | 1:1 revisado | Asignaciones con vigencia/revocación y actor; múltiples roles suman. | Alta |
| `role_permissions` | `role_permissions` | 1:1 revisado | FK compuesta y validación de catálogo/tenant; prohibir permisos de plataforma en roles comerciales. | Alta |
| `business_settings` | Configuración tipada en diccionarios de catálogo, Club, crédito, pedidos y seguridad | Split | No hay una bolsa universal de configuración como contrato físico. Cada dominio conserva versión, alcance y reglas propias. | Alta |
| `business_branding` | Branding y archivos privados, relacionado con identidad/archivos | Pendiente de correspondencia física completa | El modelo actual de archivos e informes debe ser la fuente; verificar entidad y claves exactas antes de mapear columnas. | Media |
| `categories` | `categories` | 1:1 revisado | Categorías tenant-scoped, normalización y jerarquía; no confundir con catálogos globales de unidades. | Alta |
| `units` | `unit_definitions`, `units_of_measure`, `unit_conversions` | Split | Separar definición global, unidad configurada por comercio y conversión versionada/vigente. | Bloqueante cantidades |
| `products` | `products` + `product_branch_settings` | 1:N/ampliado | Maestro de catálogo separado de disponibilidad, mínimos y configuración por sucursal. `product_type`, `current_cost` y flags iniciales no se trasladan sin reglas vigentes. | Bloqueante catálogo |
| `product_variants` | `product_presentations` y snapshots de unidad/presentación en documentos | Reemplazo/ampliado | Presentación vendible no debe confundirse con producto maestro ni unidad base. | Alta |
| `product_prices` | `price_lists`, `price_list_versions`, `product_prices`, `branch_product_prices`, historiales | Split | Precio efectivo por lista/sucursal y vigencia; conservar snapshots históricos. | Alta |
| `pricing_rules` | Reglas de precio efectivo y configuración de precios documentadas en catálogo | Parcial | Confirmar entidad/versionado físico de reglas antes de migrar reglas históricas; no crear una tabla paralela por nombre. | Media |
| `product_price_list_versions` | `price_list_versions` | 1:1 conceptual | Versión pertenece a lista; no asumir que existe la misma cabecera global inicial. | Alta |
| `product_price_list_version_items` | `product_prices` y snapshots/versiones de lista | Split | La granularidad vigente se define por listas, productos y excepciones de sucursal; cotejar claves antes de conversión. | Alta |
| `files` | Archivos privados/almacenamiento y artefactos de informes | Reemplazo/ampliado | Metadatos, storage privado, permisos, retención y artefactos; validar el diccionario específico de archivos antes de DDL. | Alta |
| `inventory_balances` | `inventory_balances` | 1:1 como proyección | No es libro fuente; saldo físico, reservado y valuación se concilian por ledgers separados. | Bloqueante inventario |
| `inventory_movements` | `inventory_movements` + documentos fuente tipados + `product_cost_events` | Split | Eliminar `source_type/source_id`; usar FKs tipadas tenant/sucursal/producto, secuencia física, correlación e inmutabilidad. | Bloqueante inventario/costos |
| `stock_adjustments` | `inventory_adjustments`, `inventory_adjustment_items`, conteos y eventos de conciliación | Split/reemplazo | Distinguir ajuste, conteo, motivo, autorización y movimientos resultantes. Apertura inicial requiere subtipo y unicidad aún pendientes. | Bloqueante inventario |
| `stock_transfers` | `stock_transfers`, despachos, recepciones parciales, diferencias y eventos | Split | Transferencia no es un movimiento doble simple; tránsito y diferencias tienen trazabilidad propia. | Bloqueante inventario |
| `suppliers` | `suppliers` | 1:1 revisado | Identidad comercial tenant-scoped y datos normalizados; obligaciones y pagos no viven en proveedor. | Alta |
| `purchase_documents` | `purchases` | Renombrado/evolucionado | Cabecera de compra con estado y snapshots monetarios; no equivale a recepción física. | Bloqueante compras |
| `purchase_items` | `purchase_items` | 1:1 ampliado | Renglón pedido/documentado separado de lo efectivamente recibido; cantidades y costos base snapshot. | Bloqueante compras |
| Recepción de compra (ausente como agregado inicial) | `purchase_receipts`, `purchase_receipt_items`, discrepancias y eventos | Nuevo | Recepción parcial y aceptación física son hechos independientes de la compra. | Bloqueante compras/inventario |
| Devolución a proveedor (inicial no desarrollada) | `purchase_returns`, `purchase_return_items` | Nuevo | Separar despacho físico, obligación/crédito y compensación de inventario/costo. | Bloqueante |
| `expenses` | Gastos y su integración con compras/caja/fondos | Parcial | La ubicación física y la imputación de costos deben respetar el diccionario de compras y caja; evitar doble imputación. | Alta |
| `customers` | `clients` en diccionario de ventas | 1:1 con cambio de nombre | Cliente comercial no es usuario. Identidad de consumidor final debe ser explícita en operación; no usar NULL genérico ni duplicados automáticos. | Bloqueante ventas |
| `sales` | `sales` + `receivables` + eventos de cumplimiento y, para web, entregas/puente | Split | Venta, obligación, pedido web y entrega son agregados distintos. No trasladar tipos/estados históricos simplificados. | Bloqueante ventas |
| `sale_items` | `sale_items` | 1:1 ampliado | Snapshots de producto, presentación, unidad, precio, descuentos y costo; integridad de fuentes compuestas. | Bloqueante |
| `payments` | `receivable_payments`, `payment_components`, `receivable_applications`, `sale_payment_components` | Split | Separar cobro, componentes por medio/fondo y aplicación a obligaciones; idempotencia y compensaciones. | Bloqueante pagos |
| `payment_methods` | `payment_methods`, `branch_payment_methods` | 1:N | Catálogo del comercio y habilitación por sucursal; no almacenar credenciales de medios. | Alta |
| `customer_account_entries` | `receivables`, `customer_credit_ledger`, aplicaciones y snapshots/exports de cuenta | Split | Deuda y crédito a favor son libros/obligaciones diferenciados; saldo derivado y conciliable, no tabla genérica editable. | Bloqueante crédito |
| `sale_returns` | `sale_returns`, `sale_return_items`, `sale_return_receipts` y reversos financieros | Split | Devolución comercial, recepción física aceptada y crédito/reintegro son hechos separados. Solo lo recibido/usable afecta stock. | Bloqueante |
| `sale_return_items` | `sale_return_items` + recepción física por renglón y efectos tipados | Split | Limitar acumulados contra venta original y devoluciones previas; snapshots monetarios no equivalen al costo de inventario. | Bloqueante |
| `combo_recipes` | `recipes`, `recipe_items`, `combos`, `combo_items` | Merge/normalización | Versionar receta y distinguir receta productiva de composición de combo comercial. | Alta |
| `combo_recipe_items` | `recipe_items` y/o `combo_items` | Split | Asignar según consumo productivo o composición comercial; no asumir equivalencia 1:1. | Alta |
| `production_batches` | `production_orders`, `production_consumptions`, `production_outputs` | Split | Cabecera y ledgers de consumo/salida separados; fuentes tipadas en inventario y costo. | Bloqueante inventario/costos |
| `production_batch_items` | `production_consumptions` y `production_outputs` | Split | No mantener un único detalle ambiguo para componentes consumidos y producto terminado. | Bloqueante |
| `loyalty_programs` | `loyalty_programs`, `loyalty_program_events` | 1:N | Configuración vigente más historial append-only/versionado. | Alta |
| `loyalty_memberships` | `loyalty_memberships`, `loyalty_membership_events` | 1:N | Membresía única por cliente/comercio, identificación normalizada y eventos de estado. | Alta |
| `loyalty_point_transactions` | `loyalty_point_ledger`, `loyalty_point_lots`, `loyalty_lot_consumptions`, expiraciones | Split/reemplazo | Ledger inmutable más lotes y consumo FEFO; no inferir lotes históricos ficticios de saldos agregados. | Bloqueante Club |
| `loyalty_tiers` | Reglas/categorías del programa y su configuración versionada | Parcial | Confirmar entidad física exacta dentro del diccionario Club; evitar tabla duplicada de categorías. | Media |
| `loyalty_promotions` | Reglas y eventos/versiones del programa | Parcial | La semántica comercial se conserva, pero la entidad física debe cotejarse con el catálogo de reglas vigente. | Media |
| `loyalty_rewards` | `loyalty_rewards` | 1:1 ampliado | Recompensas con elegibilidad, vigencia y disponibilidad; operación de canje separada. | Alta |
| `loyalty_redemptions` | `loyalty_redemptions`, `loyalty_redemption_events`, lot consumptions | 1:N | Canje online, estado, entrega, consumo FEFO y reversión compensatoria. | Bloqueante Club |
| `audit_log` | `audit_events` + eventos/expedientes tipados de dominio | Reemplazo | Un libro común de auditoría, sin duplicarlo con un log universal paralelo; accesos sensibles y alertas son dominios relacionados. | Alta |
| `devices` | `registered_devices` y `business_device_registrations` | Split | Separar identidad de instalación/dispositivo y autorización por comercio/membresía/sucursal. | Alta |
| `sync_operations` | `sync_operations`, `sync_conflicts`, `device_sync_cursors`, grants y ACK server-side | Split | Comando local, recepción, resultado idempotente, conflicto y cursor son estados/recursos diferentes. Outbox externo no pertenece aquí. | Bloqueante offline |
| `plans` | `subscription_plans` | Renombrado/evolucionado | Catálogo de plataforma, con versiones/precios/prestaciones; no es estado del comercio. | Alta |
| `subscriptions` | `subscriptions`, `subscription_periods`, eventos y grants | Split | Contrato autoritativo plataforma, período, gracia, suspensión y proyección de acceso separados. | Bloqueante SaaS |
| Contadores de uso (propuestos) | Contadores/mediciones y límites SaaS, pendientes de definición completa | Pendiente | No asumir tabla física final ni reglas de medición. | Media |

## 3. Entidades y capacidades nuevas del modelo actual

Estas piezas no tienen equivalente suficiente en el modelo inicial y no deben ser omitidas en un futuro plan de migración:

1. **Identidad y gobierno:** invitaciones, transferencias/periodos de titularidad, recuperación, sesiones, dispositivos, alcance de sucursal y catálogo de permisos protegido.
2. **Catálogo/costos:** unidad global vs. unidad del comercio, conversiones, configuración por sucursal, listas y excepciones de precios, política de costeo, historial, estado por sucursal, eventos de costo, capas negativas y regularizaciones.
3. **Inventario:** conteos, despachos/recepciones parciales, tránsito, discrepancias y eventos de resolución, reservas y ledger de eventos, apertura tipada y secuencias independientes.
4. **Compras:** recepciones parciales, aceptación física, discrepancias, cierres de cantidad, devoluciones, obligaciones, pagos, componentes, aplicaciones, créditos y asignaciones de costos de adquisición.
5. **Ventas y crédito:** obligaciones, cobros con componentes, aplicaciones, crédito a favor, políticas y excepciones de crédito, autorizaciones puntuales, promesas de pago, evidencia de cumplimiento, reversión de cobros y exportaciones de estado de cuenta.
6. **Caja/fondos:** cajas, sesiones/eventos, movimientos de efectivo, arqueos/diferencias/ajustes, transferencias internas, cuentas y movimientos de fondos, liquidaciones y cierres con snapshot.
7. **Pedidos y producción:** catálogo público, pedidos web, propuestas parciales, reservas, entregas, puente `delivery_sales`, cargos y asignaciones de envío, recetas, órdenes/consumos/salidas de producción y combos.
8. **Club:** eventos de membresía/programa, lotes, consumos FEFO, expiración reanudable, eventos de canje y reversión.
9. **Offline y efectos externos:** cursores, conflictos, grants, resultados idempotentes, outbox transaccional, lease/reintentos y consumidores idempotentes.
10. **Seguridad y operación:** políticas de segregación versionadas, aprobaciones previas, auditoría de accesos sensibles, alertas/escalamiento, notificaciones, suscripciones SaaS, retención y jobs de continuidad.

## 4. Entidades iniciales que no deben migrarse literalmente

- `inventory_movements.source_type/source_id`: reemplazar por fuentes tipadas y claves compuestas.
- `inventory_balances.reserved_quantity`: no tratarlo como fuente autónoma; reconstruir desde ledger de reservas.
- `products.current_cost` y `inventory_movements.unit_cost`: no sustituyen los eventos/capas/estado de costos.
- `sales` con tipos/estados genéricos: separar pedido, venta, obligación, cumplimiento y devolución.
- `payments`: no usar como registro único de cobro, componentes y aplicaciones.
- `customer_account_entries`: no convertirlo en libro universal de deuda/crédito.
- `loyalty_point_transactions`: no reconstruir lotes ni FEFO ficticios desde su saldo.
- `sync_operations`: no mezclar comandos de dispositivo, cursor/ACK y outbox.
- `audit_log`: no duplicar el libro común de auditoría ni absorber eventos tipados.
- Tipos `numeric(18,3)` y `numeric(19,4)`: no son estándares actuales; la precisión depende de magnitud, unidad, moneda y contrato.

## 5. Bloqueos de migración detectados

| Bloqueo | Motivo | Condición para cerrar |
|---|---|---|
| Identidad/roles | Gobierno de titularidad, permisos atómicos, segregación y RLS no desplegados | DDL/RLS/ACL, proveedor de autenticación y pruebas de aislamiento |
| Catálogo/unidades | Conversión, precisión y reglas de precio aún requieren cierre integral | Contratos aprobados, constraints, snapshots y pruebas |
| Inventario/apertura | Falta ancla física única y manifiesto/corte histórico; ledger de reservas aún requiere cierre | Baseline tipado, secuencias, reconstrucción y pruebas concurrentes |
| Costos | Fórmulas monetarias, moneda, redondeo, devoluciones, ajustes, transferencias y transición de método abiertas | Política contable completa y conciliación reproducible |
| Compras/ventas/caja | Atomicidad transversal y jerarquía global de locks sin certificar | Servicios/funciones reales, locks y pruebas PostgreSQL concurrentes |
| Club | Integridad de lotes, FEFO, reversos y concurrencia no ejecutados | DDL/RLS/servicios y pruebas de concurrencia/idempotencia |
| Offline/outbox | Contratos documentados, pero no hay código de dominio ejecutable en el árbol inspeccionado | Implementación, almacenamiento durable, ACK/cursor, outbox y pruebas |
| SaaS | Proveedor, facturación, fiscalidad, RPO/RTO e infraestructura pendientes | Decisiones operativas y técnicas aprobadas |

## 6. Orden recomendado de saneamiento

1. Cerrar el inventario de entidades y claves candidatas, usando este mapa junto con la matriz maestra y los diccionarios físicos.
2. Resolver los pendientes de precisión/unidades, moneda/redondeo y apertura/reservas antes de fijar DDL.
3. Aprobar atomicidad y orden global de locks con fuentes ejecutables reales.
4. Cerrar permisos/RLS/ACL y pruebas fieles por tenant/sucursal.
5. Preparar un plan de migración separado por dominio, con mapeo de IDs, huérfanos, snapshots, fechas y conciliaciones; no ejecutar aún.
6. Solo después de aprobar los contratos, diseñar migraciones PostgreSQL y pruebas de ida/rollback en entorno aislado.

## 7. Dictamen

El modelo histórico conserva valor como relevamiento conceptual, pero no es una fuente física normativa. La mayor parte de sus conceptos tiene correspondencia actual, aunque varios se dividen en múltiples agregados y ledgers. Las correspondencias marcadas como parciales o pendientes requieren cotejo adicional; no deben resolverse mediante tablas genéricas improvisadas.

**No se generó DDL, no se modificó PostgreSQL, no se migraron datos, no se alteró la rama histórica y no se ejecutaron pruebas. M06 permanece bloqueado.**


## Actualización — cobertura cruzada de matrices y RLS (19/12/2026)

La auditoría de cobertura cruzada confirma que el inventario vigente es de 202 entidades en la matriz maestra y el inventario físico/RLS. Este mapa sigue siendo la correspondencia del modelo histórico, no un inventario exhaustivo de todas las entidades actuales. Los perfiles RLS agrupados no equivalen a políticas SQL por tabla/rol/operación. Ver [auditoría de cobertura cruzada](AUDITORIA_COBERTURA_CRUZADA_MAPA_MATRICES_RLS_2026-12-19.md). No se modificó el modelo físico ni se habilitó M06.
