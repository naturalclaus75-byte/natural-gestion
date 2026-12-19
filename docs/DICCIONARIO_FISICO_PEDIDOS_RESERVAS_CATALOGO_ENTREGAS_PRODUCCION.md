# Diccionario físico — pedidos, reservas, catálogo online, entregas, recetas, producción y combos

**Fecha:** 17 de diciembre de 2026.  
**Estado:** especificación física preliminar integrada; requiere revisión técnica, cierre de parámetros operativos y aprobación antes del DDL.  
**Dependencias:** `MODELO_DE_DATOS.md`, `MATRIZ_ENTIDADES_POSTGRESQL.md`, `MATRIZ_RELACIONES_CLAVES_FORANEAS_RESTRICCIONES.md`, `INVENTARIO_FISICO_Y_PERFILES_RLS.md`, `MATRIZ_POLITICAS_RLS.md`, `DICCIONARIO_FISICO_CATALOGO_PRECIOS_COSTOS.md`, `DICCIONARIO_FISICO_INVENTARIO_MOVIMIENTOS.md`, `DICCIONARIO_FISICO_VENTAS_CLIENTES_COBROS.md` y `REVISION_FISICA_RELACIONAL_PEDIDOS_RESERVAS_CATALOGO_ENTREGAS_PRODUCCION.md`.

Este documento concreta las 22 entidades ya presentes en la matriz maestra. **No agrega entidades**. Define columnas propuestas, tipos, nulabilidad, claves, restricciones y contratos transaccionales. No es DDL ejecutable ni acredita que existan tablas, API, workers, catálogo web o pantallas implementadas.

## 1. Convenciones y reglas comunes

- UUID como PK; `TIMESTAMPTZ` UTC y generado por servidor para instantes; `DATE` solo para fechas comerciales.
- Todas las entidades tenant-scoped llevan `business_id UUID NOT NULL`, PK `id` y UNIQUE `(business_id,id)`, salvo PK compuesta expresamente indicada.
- Toda FK interna usa `(business_id,referenced_id)`; una entidad con sucursal usa FK `(business_id,branch_id)` a `branches`. Relaciones cruzadas deben demostrar tenant y sucursal de ambos extremos.
- Cantidades normalizadas: `NUMERIC(24,9)` en unidad base. Precio/costo unitario: `NUMERIC(20,6)`; importes: `NUMERIC(24,6)`. No usar FLOAT/REAL/DOUBLE.
- Moneda: `CHAR(3)`, coincidente con la moneda funcional del comercio. No se mezclan monedas en una misma operación.
- Identificadores idempotentes: `TEXT NOT NULL`, no vacíos, únicos por comercio y ámbito de comando. Correlación: `UUID NOT NULL`.
- Los códigos de estado/tipo son controlados por backend; CHECK limita vocabulario conocido y el servicio valida transiciones. No aceptar códigos arbitrarios del cliente.
- Snapshots de nombres, presentaciones, direcciones, cantidades, factores, precios, moneda, tarifas y versiones son inmutables una vez aceptados/confirmados.
- Documentos/eventos confirmados son append-only. Corregir por eventos y movimientos compensatorios vinculados, nunca mediante UPDATE/DELETE del historial.
- Una FK válida no concede autorización. Cada acción valida identidad, membresía activa, permiso atómico, alcance de sucursal, estado SaaS y transición permitida.
- El tenant se deriva del contexto autenticado del servidor. Ningún `business_id`, `branch_id`, precio, estado, disponibilidad o actor enviado por navegador/dispositivo es autoridad.

## 2. Catálogo público

### 2.1 `catalog_settings`

**Ámbito:** T. Una configuración por comercio.

| Columna | Tipo | Nulo | Regla |
|---|---|---:|---|
| `business_id` | UUID | No | PK y FK a `businesses(id)` |
| `public_enabled` | BOOLEAN | No | Default false |
| `public_slug` | TEXT | Sí | Identificador público normalizado |
| `store_name_snapshot` | TEXT | No | Nombre público |
| `description` | TEXT | Sí | Texto público |
| `fulfillment_modes` | TEXT[] | No | Subconjunto no vacío de `pickup`, `delivery` |
| `accept_guest_orders` | BOOLEAN | No | Default true |
| `default_reservation_ttl_hours` | SMALLINT | No | Default 48; rango 1–720 |
| `timezone` | TEXT | No | Zona IANA del comercio |
| `row_version` | BIGINT | No | Control optimista |
| `updated_by_membership_id` | UUID | Sí | Actor del mismo tenant |
| `created_at` | TIMESTAMPTZ | No | Servidor |
| `updated_at` | TIMESTAMPTZ | No | Servidor |

Restricciones:
- PK `business_id`; FK a membresía para actor.
- UNIQUE parcial `public_slug` global entre comercios cuando no sea NULL y el catálogo esté habilitado; normalización y reserva de slugs protegidos.
- CHECK de TTL y modalidades permitidas; validación de `timezone` contra catálogo IANA en servicio.
- Desactivar catálogo impide nuevas lecturas públicas y pedidos nuevos; no cancela ni borra pedidos existentes.
- La exposición pública se realiza mediante servicio/proyección de campos permitidos. No conceder SELECT anónimo sobre tablas tenant.

### 2.2 `catalog_products`

**Ámbito:** T. La fila representa publicación explícita de un producto.

| Columna | Tipo | Nulo | Regla |
|---|---|---:|---|
| `id` | UUID | No | PK |
| `business_id` | UUID | No | Tenant |
| `product_id` | UUID | No | Producto maestro |
| `published` | BOOLEAN | No | Default false |
| `visible` | BOOLEAN | No | Default true |
| `orderable` | BOOLEAN | No | Default true |
| `public_name` | TEXT | Sí | Override editorial |
| `public_description` | TEXT | Sí | Descripción pública |
| `sort_order` | INTEGER | No | Default 0 |
| `published_at` | TIMESTAMPTZ | Sí | Servidor |
| `created_at` | TIMESTAMPTZ | No | Servidor |
| `updated_at` | TIMESTAMPTZ | No | Servidor |

Restricciones:
- UNIQUE `(business_id,product_id)`; UNIQUE `(business_id,id)`.
- FK compuesta a `products`; producto debe estar activo para publicar.
- Publicación no equivale a disponibilidad: disponibilidad se calcula para sucursal/modalidad al consultar y confirmar.
- Despublicar/ocultar impide nuevos pedidos, pero conserva snapshots y pedidos históricos.
- No exponer costos, márgenes, stock detallado, políticas internas ni campos privados.

### 2.3 `catalog_product_media`

**Ámbito:** T.

| Columna | Tipo | Nulo | Regla |
|---|---|---:|---|
| `id` | UUID | No | PK |
| `business_id` | UUID | No | Tenant |
| `catalog_product_id` | UUID | No | Publicación |
| `stored_file_id` | UUID | No | Archivo privado del mismo tenant |
| `media_role` | TEXT | No | `image` o `document` permitido solo si se publica |
| `alt_text` | TEXT | Sí | Texto alternativo |
| `sort_order` | INTEGER | No | Default 0 |
| `created_at` | TIMESTAMPTZ | No | Servidor |

Restricciones:
- FK compuesta a `catalog_products` y a `stored_files`.
- UNIQUE `(business_id,catalog_product_id,stored_file_id)`; UNIQUE parcial de orden por publicación cuando corresponda.
- La relación debe probar que `stored_files.owner_type/owner_id` corresponde a esta publicación, mediante FK tipada o constraint trigger; object key no es autorización.
- Objetos privados, validación MIME por contenido, tamaño y malware; entrega mediante URL firmada breve o proxy autorizado. No URL pública permanente.

## 3. Pedidos web

### 3.1 `web_orders`

**Ámbito:** B cuando se asigna sucursal; T durante recepción/revisión inicial.

| Columna | Tipo | Nulo | Regla |
|---|---|---:|---|
| `id` | UUID | No | PK |
| `business_id` | UUID | No | Tenant |
| `branch_id` | UUID | Sí | Sucursal de cumplimiento; obligatoria antes de aceptar |
| `order_number` | BIGINT | Sí | Número asignado por servidor al aceptar |
| `client_id` | UUID | Sí | Cliente existente del mismo tenant |
| `idempotency_key` | TEXT | No | Recepción del pedido |
| `status` | TEXT | No | `received`, `in_review`, `accepted`, `rejected`, `preparing`, `ready_for_pickup`, `out_for_delivery`, `delivered`, `cancelled` |
| `fulfillment_mode` | TEXT | No | `pickup` o `delivery` |
| `customer_name_snapshot` | TEXT | No | Contacto recibido |
| `customer_phone_snapshot` | TEXT | No | Contacto recibido |
| `customer_email_snapshot` | TEXT | Sí | Minimizado |
| `delivery_address_snapshot` | JSONB | Sí | Domicilio estructurado si delivery |
| `delivery_instructions_snapshot` | TEXT | Sí | Instrucciones |
| `currency_code` | CHAR(3) | No | Moneda aceptada |
| `subtotal_snapshot` | NUMERIC(24,6) | No | Antes de descuentos/envío |
| `discount_total_snapshot` | NUMERIC(24,6) | No | Default 0 |
| `total_snapshot` | NUMERIC(24,6) | No | No incluye cargo de envío salvo que se indique en el desglose |
| `accepted_at` | TIMESTAMPTZ | Sí | Servidor |
| `rejected_at` | TIMESTAMPTZ | Sí | Servidor |
| `cancelled_at` | TIMESTAMPTZ | Sí | Servidor |
| `status_reason` | TEXT | Sí | Motivo |
| `row_version` | BIGINT | No | Control optimista |
| `created_at` | TIMESTAMPTZ | No | Recepción server-side |
| `updated_at` | TIMESTAMPTZ | No | Servidor |

Restricciones:
- UNIQUE `(business_id,id)`, UNIQUE `(business_id,idempotency_key)`; UNIQUE parcial `(business_id,branch_id,order_number)` cuando haya número.
- FK compuestas a sucursal y cliente. La dirección/contacto de invitado se conserva como snapshot; no crear cliente implícito.
- CHECK de modalidad, importes no negativos y coherencia de timestamps/estados.
- Para retiro, sucursal asignada antes de aceptación. Para envío, sucursal asignada antes de reservar o programar entrega.
- El pedido no es venta, obligación ni cobro. Recibir/aceptar no mueve stock ni caja.
- Aceptar congela snapshot económico y renglones aceptados. Reasignar sucursal después de aceptación exige transición auditada previa a efectos.
- Transición de estado compara `row_version` y estado esperado bajo bloqueo; estado cabecera y evento se escriben en una misma transacción.

### 3.2 `web_order_items`

**Ámbito:** B, heredado del pedido.

| Columna | Tipo | Nulo | Regla |
|---|---|---:|---|
| `id` | UUID | No | PK |
| `business_id` | UUID | No | Tenant |
| `web_order_id` | UUID | No | Pedido |
| `line_number` | INTEGER | No | Orden inmutable |
| `product_id` | UUID | No | Producto maestro |
| `presentation_id` | UUID | Sí | Presentación vendible |
| `product_name_snapshot` | TEXT | No | Nombre al recibir/aceptar |
| `sku_snapshot` | TEXT | Sí | Código |
| `presentation_name_snapshot` | TEXT | Sí | Presentación |
| `unit_id_snapshot` | UUID | No | Unidad |
| `quantity_requested` | NUMERIC(24,9) | No | Cantidad original |
| `quantity_accepted` | NUMERIC(24,9) | Sí | Cantidad acordada |
| `quantity_cancelled` | NUMERIC(24,9) | No | Default 0 |
| `quantity_base_requested` | NUMERIC(24,9) | No | Factor aplicado |
| `conversion_factor_snapshot` | NUMERIC(24,12) | No | Unidad a base |
| `unit_price_snapshot` | NUMERIC(20,6) | No | Precio aceptado |
| `discount_amount_snapshot` | NUMERIC(24,6) | No | Default 0 |
| `line_total_snapshot` | NUMERIC(24,6) | No | Total acordado |
| `currency_code` | CHAR(3) | No | Moneda |
| `created_at` | TIMESTAMPTZ | No | Servidor |

Restricciones:
- UNIQUE `(business_id,id)`, UNIQUE `(business_id,web_order_id,line_number)`.
- FK compuestas a pedido, producto, unidad; presentación compuesta `(business_id,product_id,presentation_id)` para validar producto correcto.
- CHECK cantidades solicitadas y factores positivos; aceptada nullable hasta decisión; cancelada no negativa y no superior a aceptada; importes no negativos.
- La cantidad original nunca se sobrescribe. Entregado, cancelado y pendiente deben reconciliar con cantidad aceptada.
- No borrar ni renumerar líneas una vez recibido el pedido.

### 3.3 `web_order_events`

**Ámbito:** H/B.

| Columna | Tipo | Nulo | Regla |
|---|---|---:|---|
| `id` | UUID | No | PK |
| `business_id` | UUID | No | Tenant |
| `branch_id` | UUID | Sí | Sucursal si ya asignada |
| `web_order_id` | UUID | No | Pedido |
| `event_type` | TEXT | No | Tipo controlado |
| `from_status` | TEXT | Sí | Estado previo |
| `to_status` | TEXT | Sí | Estado nuevo |
| `actor_membership_id` | UUID | Sí | Actor humano |
| `actor_service_code` | TEXT | Sí | Actor de sistema |
| `origin` | TEXT | No | `public_web`, `backoffice`, `android`, `worker` |
| `reason` | TEXT | Sí | Motivo |
| `idempotency_key` | TEXT | No | Único por tenant |
| `correlation_id` | UUID | No | Correlación |
| `occurred_at` | TIMESTAMPTZ | No | Instante validado |
| `recorded_at` | TIMESTAMPTZ | No | Servidor |

Restricciones:
- FK compuesta a pedido, sucursal y membresía.
- UNIQUE `(business_id,idempotency_key)`.
- CHECK XOR: exactamente uno entre `actor_membership_id` y `actor_service_code`; actor humano del mismo tenant.
- Append-only. Respuesta de cliente a propuesta usa `origin=public_web` y evidencia/correlación, nunca membresía ficticia.
- Evento y cambio de cabecera atómicos.

### 3.4 `order_partial_proposals`

**Ámbito:** H/B, conjunto versionado por pedido.

| Columna | Tipo | Nulo | Regla |
|---|---|---:|---|
| `id` | UUID | No | PK de renglón de propuesta |
| `business_id` | UUID | No | Tenant |
| `web_order_id` | UUID | No | Pedido |
| `web_order_item_id` | UUID | No | Renglón original |
| `proposal_group_id` | UUID | No | Identifica el conjunto de oferta |
| `proposal_version` | INTEGER | No | Versión creciente por pedido |
| `quantity_offered` | NUMERIC(24,9) | No | Oferta para el renglón |
| `unit_price_snapshot` | NUMERIC(20,6) | No | Precio ofrecido |
| `line_total_snapshot` | NUMERIC(24,6) | No | Total |
| `currency_code` | CHAR(3) | No | Moneda |
| `status` | TEXT | No | `pending`, `accepted`, `rejected`, `expired`, `superseded` |
| `expires_at` | TIMESTAMPTZ | No | Vencimiento servidor |
| `responded_at` | TIMESTAMPTZ | Sí | Respuesta |
| `response_origin` | TEXT | Sí | Canal de respuesta |
| `response_evidence_hash` | TEXT | Sí | Hash de evidencia disponible |
| `created_by_membership_id` | UUID | No | Autor |
| `created_at` | TIMESTAMPTZ | No | Servidor |

Restricciones:
- UNIQUE `(business_id,id)`; UNIQUE `(business_id,proposal_group_id,web_order_item_id)`; UNIQUE por pedido/grupo/versión/renglón.
- FK compuesta a pedido y renglón con restricción que prueba que el renglón pertenece al mismo pedido.
- CHECK cantidad ofrecida > 0, no mayor a solicitada pendiente, importe no negativo y estado controlado.
- No se aceptan ofertas superpuestas que comprometan más cantidad que la solicitada. La aceptación bloquea pedido y renglones y vuelve a calcular acumulados.
- Nueva propuesta no actualiza la anterior; aceptación expresa del cliente es condición para generar entrega/venta.

## 4. Reservas de inventario

### 4.1 `stock_reservations`

**Ámbito:** B/H; extensión tipada del contrato de inventario.

| Columna | Tipo | Nulo | Regla |
|---|---|---:|---|
| `id` | UUID | No | PK |
| `business_id` | UUID | No | Tenant |
| `branch_id` | UUID | No | Sucursal |
| `web_order_id` | UUID | No | Pedido que origina la reserva |
| `status` | TEXT | No | `active`, `partially_consumed`, `consumed`, `released`, `expired` |
| `idempotency_key` | TEXT | No | Comando crear/confirmar |
| `expires_at` | TIMESTAMPTZ | No | Default por comercio, 48 h |
| `confirmed_by_membership_id` | UUID | No | Confirmador |
| `confirmed_at` | TIMESTAMPTZ | No | Servidor |
| `row_version` | BIGINT | No | Concurrencia |
| `correlation_id` | UUID | No | Correlación |
| `created_at` | TIMESTAMPTZ | No | Servidor |

Restricciones:
- UNIQUE `(business_id,id)`; UNIQUE `(business_id,idempotency_key)`; índice para reservas activas por sucursal/vencimiento.
- FK compuestas a sucursal, pedido y membresía; pedido debe ser del mismo tenant y sucursal de cumplimiento.
- Una reserva activa por pedido/sucursal, salvo política de reserva segmentada expresamente habilitada; preferir una cabecera con varios renglones.
- CHECK de estado y expiración futura al crear.
- Se crea solo por decisión del comercio al aceptar pedido, nunca al recibir carrito.
- Default 48 horas, configurable por comercio con duración positiva y límite máximo pendiente de parametrización; misma regla en sucursales. Renovar exige confirmación del cliente y registra evento, vencimiento anterior/nuevo y evidencia.
- No mueve stock físico ni genera costo. Expiración server-side no cancela pedido automáticamente.

### 4.2 `stock_reservation_items`

| Columna | Tipo | Nulo | Regla |
|---|---|---:|---|
| `id` | UUID | No | PK |
| `business_id` | UUID | No | Tenant |
| `branch_id` | UUID | No | Sucursal |
| `stock_reservation_id` | UUID | No | Reserva |
| `web_order_item_id` | UUID | No | Renglón aceptado |
| `product_id` | UUID | No | Producto |
| `quantity_reserved_base` | NUMERIC(24,9) | No | Reservada |
| `quantity_consumed_base` | NUMERIC(24,9) | No | Consumida, default 0 |
| `quantity_released_base` | NUMERIC(24,9) | No | Liberada, default 0 |
| `created_at` | TIMESTAMPTZ | No | Servidor |

Restricciones:
- FK compuestas a reserva, renglón, producto, sucursal; relación debe demostrar que renglón pertenece al pedido de la reserva y producto coincide.
- UNIQUE `(business_id,stock_reservation_id,web_order_item_id)`; no usar UNIQUE reserva+producto porque un pedido puede tener líneas distintas del mismo producto.
- CHECK `quantity_reserved_base > 0`; consumida/liberada >= 0; suma consumida+liberada <= reservada.
- Cantidad total reservada no supera pendiente aceptada del renglón ni disponibilidad neta al confirmar.
- La proyección `inventory_balances.reserved_quantity` se actualiza en la misma transacción que el evento. La disponibilidad es on-hand menos reservado.

### 4.3 `stock_reservation_events`

**Ámbito:** H/B.

| Columna | Tipo | Nulo | Regla |
|---|---|---:|---|
| `id` | UUID | No | PK |
| `business_id` | UUID | No | Tenant |
| `branch_id` | UUID | No | Sucursal |
| `stock_reservation_id` | UUID | No | Reserva |
| `reservation_item_id` | UUID | Sí | Renglón afectado |
| `event_type` | TEXT | No | `created`, `renewed`, `consumed`, `released`, `expired`, `compensated` |
| `quantity_delta_base` | NUMERIC(24,9) | Sí | Cambio aplicado |
| `previous_expires_at` | TIMESTAMPTZ | Sí | Vencimiento anterior |
| `new_expires_at` | TIMESTAMPTZ | Sí | Vencimiento nuevo |
| `actor_membership_id` | UUID | Sí | Actor humano |
| `actor_service_code` | TEXT | Sí | Worker/sistema |
| `idempotency_key` | TEXT | No | Único |
| `correlation_id` | UUID | No | Correlación |
| `occurred_at` | TIMESTAMPTZ | No | Servidor |
| `reason` | TEXT | Sí | Motivo/evidencia |

Restricciones:
- FK compuestas a reserva, detalle y membresía; CHECK XOR de actor.
- UNIQUE `(business_id,idempotency_key)`.
- Append-only; un evento por efecto idempotente. Expiración con claim/lease en worker, no depende de reloj del cliente.
- Consumo de reserva y salida de inventario por venta se confirman en transacción coordinada; liberación/expiración no genera movimiento físico.

## 5. Entregas parciales y ventas

### 5.1 `order_deliveries`

**Ámbito:** B/H.

| Columna | Tipo | Nulo | Regla |
|---|---|---:|---|
| `id` | UUID | No | PK |
| `business_id` | UUID | No | Tenant |
| `branch_id` | UUID | No | Sucursal de cumplimiento |
| `web_order_id` | UUID | No | Pedido |
| `delivery_number` | INTEGER | No | Ordinal por pedido |
| `status` | TEXT | No | `draft`, `prepared`, `dispatched`, `delivered`, `cancelled` |
| `fulfillment_mode` | TEXT | No | `pickup` o `delivery` |
| `recipient_name_snapshot` | TEXT | Sí | Receptor |
| `recipient_phone_snapshot` | TEXT | Sí | Contacto |
| `address_snapshot` | JSONB | Sí | Domicilio |
| `shipping_instructions_snapshot` | TEXT | Sí | Indicaciones |
| `idempotency_key` | TEXT | No | Comando |
| `created_by_membership_id` | UUID | No | Creador |
| `confirmed_by_membership_id` | UUID | Sí | Responsable |
| `dispatched_at` | TIMESTAMPTZ | Sí | Servidor |
| `delivered_at` | TIMESTAMPTZ | Sí | Servidor |
| `delivery_confirmation_method` | TEXT | Sí | `recipient_signature` o `carrier_proof` |
| `evidence_file_id` | UUID | Sí | Archivo privado de evidencia, si corresponde |
| `evidence_sha256` | CHAR(64) | Sí | Hash del archivo/evidencia |
| `external_carrier_reference` | TEXT | Sí | Identificador verificable del transportista |
| `created_at` | TIMESTAMPTZ | No | Servidor |

Restricciones:
- UNIQUE `(business_id,id)`, UNIQUE `(business_id,idempotency_key)`, UNIQUE `(business_id,web_order_id,delivery_number)`.
- FK compuestas a pedido, sucursal y membresías; `evidence_file_id` referencia `stored_files(business_id,id)` con clasificación privada y acceso controlado. Sucursal igual a la sucursal asignada al pedido y a la reserva consumida/venta.
- CHECK de modalidad y estados/timestamps coherentes. Si `status='delivered'`, `delivered_at`, `confirmed_by_membership_id` y `delivery_confirmation_method` son obligatorios. `recipient_signature` exige archivo privado + SHA-256; `carrier_proof` exige referencia externa o archivo privado + SHA-256. `evidence_sha256` debe ser hexadecimal minúsculo de 64 caracteres. No tratar una marca libre como evidencia.
- Una entrega confirmada es inmutable. Corrección mediante reversión/compensación. `delivery_sales` solo se crea después de esta confirmación probatoria; su vínculo a una venta es evidencia de que la mercadería fue entregada y bloquea la cancelación integral por `sale_reversals`.
- Pedido queda `delivered` solo cuando todos los renglones aceptados están entregados o cancelados expresamente.

### 5.2 `order_delivery_items`

| Columna | Tipo | Nulo | Regla |
|---|---|---:|---|
| `id` | UUID | No | PK |
| `business_id` | UUID | No | Tenant |
| `order_delivery_id` | UUID | No | Entrega |
| `web_order_item_id` | UUID | No | Renglón de pedido |
| `product_id` | UUID | No | Producto |
| `quantity_delivered_base` | NUMERIC(24,9) | No | Cantidad entregada |
| `unit_price_snapshot` | NUMERIC(20,6) | No | Precio acordado |
| `discount_amount_snapshot` | NUMERIC(24,6) | No | Default 0 |
| `line_total_snapshot` | NUMERIC(24,6) | No | Importe de esta entrega |
| `created_at` | TIMESTAMPTZ | No | Servidor |

Restricciones:
- FK compuestas a entrega, renglón y producto; FK adicional/trigger prueba que el renglón corresponde al pedido de la entrega y producto coincide.
- UNIQUE `(business_id,order_delivery_id,web_order_item_id)`.
- CHECK cantidad > 0 e importes no negativos.
- Bajo bloqueo del pedido/renglón, acumulado de entregas confirmadas no supera cantidad aceptada; entregado+cancelado no supera aceptado.
- La entrega no puede exceder reserva consumible. Si no hay reserva, se aplica política de stock general y neto de reservas activas.

### 5.3 `delivery_sales`

**Ámbito:** H/B, puente explícito.

| Columna | Tipo | Nulo | Regla |
|---|---|---:|---|
| `id` | UUID | No | PK |
| `business_id` | UUID | No | Tenant |
| `branch_id` | UUID | No | Sucursal |
| `order_delivery_id` | UUID | No | Entrega |
| `sale_id` | UUID | No | Venta |
| `created_at` | TIMESTAMPTZ | No | Servidor |
| `idempotency_key` | TEXT | No | Conversión |

Restricciones:
- UNIQUE `(business_id,id)`, UNIQUE `(business_id,order_delivery_id)`, UNIQUE `(business_id,sale_id)`, UNIQUE `(business_id,idempotency_key)`.
- FK compuestas a entrega y venta, incluyendo `branch_id`; venta y entrega deben coincidir en tenant/sucursal.
- La venta contiene exactamente los productos y cantidades de la entrega, validados por servicio/constraint diferible.
- Conversión atómica: venta, renglones, obligación, movimientos/costos, consumo de reservas, relación puente y outbox/efectos Club según reglas de ventas.
- Reintento devuelve venta ya vinculada; no crea segunda venta, cobro, salida de stock, puntos ni cargo de envío.
- Cada entrega parcial origina como máximo una venta independiente. No existe venta hasta confirmar la entrega según regla del comercio.

## 6. Envíos y asignación de cargos

### 6.1 `order_shipping_charges`

**Ámbito:** T/B según se asigne a una entrega/sucursal; se conserva el pedido como raíz.

| Columna | Tipo | Nulo | Regla |
|---|---|---:|---|
| `id` | UUID | No | PK |
| `business_id` | UUID | No | Tenant |
| `web_order_id` | UUID | No | Pedido |
| `order_delivery_id` | UUID | Sí | NULL para cargo general del pedido |
| `branch_id` | UUID | Sí | Sucursal si el cargo se fija tras asignación |
| `charge_type` | TEXT | No | `base_shipping`, `additional`, `surcharge`, `discount` |
| `status` | TEXT | No | `draft`, `confirmed`, `cancelled` |
| `amount` | NUMERIC(24,6) | No | Importe no negativo |
| `currency_code` | CHAR(3) | No | Moneda |
| `zone_snapshot` | TEXT | Sí | Zona |
| `rate_snapshot` | JSONB | Sí | Tarifa, mínimo y regla/version |
| `allocation_method` | TEXT | No | `proportional_merchandise_value` |
| `idempotency_key` | TEXT | No | Único |
| `created_by_membership_id` | UUID | No | Actor |
| `confirmed_at` | TIMESTAMPTZ | Sí | Servidor |
| `created_at` | TIMESTAMPTZ | No | Servidor |

Restricciones:
- FK compuestas a pedido, entrega opcional, sucursal y membresía; entrega debe pertenecer al pedido.
- UNIQUE `(business_id,idempotency_key)`; UNIQUE parcial para un cargo base confirmado por pedido, salvo tipo/ordinal explícito.
- CHECK importe >= 0 y moneda igual al pedido.
- Snapshot de tarifa y modalidad; cambios posteriores de zona/tarifa no modifican el cargo confirmado.
- El cargo no se incorpora automáticamente al subtotal de mercadería ni se repite completo en cada venta parcial.

### 6.2 `order_shipping_allocations`

| Columna | Tipo | Nulo | Regla |
|---|---|---:|---|
| `id` | UUID | No | PK |
| `business_id` | UUID | No | Tenant |
| `order_shipping_charge_id` | UUID | No | Cargo |
| `order_delivery_id` | UUID | No | Entrega |
| `sale_id` | UUID | No | Venta derivada |
| `branch_id` | UUID | No | Sucursal |
| `allocated_amount` | NUMERIC(24,6) | No | Importe asignado |
| `allocation_basis_amount` | NUMERIC(24,6) | No | Base mercadería de entrega |
| `allocation_method` | TEXT | No | Snapshot de regla |
| `idempotency_key` | TEXT | No | Único |
| `created_at` | TIMESTAMPTZ | No | Servidor |

Restricciones y regla adoptada:
- FK compuestas a cargo, entrega y venta; tenant/sucursal coincidentes y venta enlazada a la entrega mediante `delivery_sales`.
- UNIQUE `(business_id,order_shipping_charge_id,order_delivery_id)`; UNIQUE `(business_id,idempotency_key)`.
- CHECK importes/base no negativos.
- Para entregas parciales, el cargo se distribuye proporcionalmente al subtotal neto de mercadería de cada entrega respecto del subtotal neto total aceptado del pedido. El redondeo se hace a escala monetaria; el remanente de redondeo se asigna a la última entrega confirmada. La asignación total nunca supera el cargo y al completar/cancelar el pedido debe reconciliar exactamente.
- Cargo de envío se factura como concepto separado en cada venta parcial que corresponda; no se vuelve a cargar el importe total del pedido.
- Si se cancela el remanente antes de la última entrega, se recalcula solo el saldo no asignado bajo bloqueo, sin modificar asignaciones confirmadas. Cualquier diferencia se resuelve con un cargo/ajuste compensatorio, no editando asignaciones.

## 7. Recetas y producción

### 7.1 `recipes`

**Ámbito:** T. Una fila representa una versión inmutable de receta.

| Columna | Tipo | Nulo | Regla |
|---|---|---:|---|
| `id` | UUID | No | PK |
| `business_id` | UUID | No | Tenant |
| `recipe_code` | TEXT | No | Identidad lógica |
| `version_number` | INTEGER | No | Versión creciente |
| `name` | TEXT | No | Nombre |
| `output_product_id` | UUID | No | Producto elaborado |
| `output_unit_id` | UUID | No | Unidad de salida |
| `expected_yield_quantity` | NUMERIC(24,9) | No | Rendimiento esperado > 0 |
| `status` | TEXT | No | `draft`, `published`, `retired` |
| `effective_from` | TIMESTAMPTZ | No | Inicio |
| `effective_to` | TIMESTAMPTZ | Sí | Fin exclusivo |
| `created_by_membership_id` | UUID | No | Autor |
| `published_by_membership_id` | UUID | Sí | Publicador |
| `published_at` | TIMESTAMPTZ | Sí | Servidor |
| `created_at` | TIMESTAMPTZ | No | Servidor |

Restricciones:
- UNIQUE `(business_id,id)`, UNIQUE `(business_id,recipe_code,version_number)`.
- FK compuestas a producto, unidad y membresías.
- CHECK rendimiento > 0, vigencia válida y estado consistente.
- Una sola versión publicada vigente por `(business_id,recipe_code)`; publicación serializada por código.
- Versión publicada inmutable; nueva modificación crea nueva versión. Orden de producción conserva versión exacta.
- Validar dimensión y unidad compatible entre salida y producto resultante.

### 7.2 `recipe_items`

| Columna | Tipo | Nulo | Regla |
|---|---|---:|---|
| `id` | UUID | No | PK |
| `business_id` | UUID | No | Tenant |
| `recipe_id` | UUID | No | Versión exacta |
| `line_number` | INTEGER | No | Orden |
| `ingredient_product_id` | UUID | No | Producto ingrediente |
| `ingredient_unit_id` | UUID | No | Unidad de receta |
| `quantity_per_yield` | NUMERIC(24,9) | No | Cantidad > 0 para rendimiento definido |
| `conversion_factor_snapshot` | NUMERIC(24,12) | No | Conversión a unidad base |
| `is_waste_allowance` | BOOLEAN | No | Indica tolerancia prevista, default false |
| `created_at` | TIMESTAMPTZ | No | Servidor |

Restricciones:
- UNIQUE `(business_id,id)`; UNIQUE `(business_id,recipe_id,line_number)`.
- FK compuestas a receta, producto ingrediente y unidad.
- CHECK cantidad/factor positivos; ingrediente no puede ser el producto resultante de esa receta.
- No permitir ciclos directos ni indirectos entre productos elaborados: validación de grafo transaccional al publicar receta. Un CHECK no alcanza.
- La receta publicada no se edita; producción guarda snapshot de cantidad/factor y versión.

### 7.3 `production_orders`

**Ámbito:** B/H. Una fila representa una ejecución/lote de producción; una producción mayor puede dividirse en varias órdenes idempotentes.

| Columna | Tipo | Nulo | Regla |
|---|---|---:|---|
| `id` | UUID | No | PK |
| `business_id` | UUID | No | Tenant |
| `branch_id` | UUID | No | Sucursal productora |
| `production_number` | BIGINT | No | Número por sucursal |
| `recipe_id` | UUID | No | Versión exacta |
| `output_product_id` | UUID | No | Producto elaborado |
| `target_quantity_base` | NUMERIC(24,9) | No | Objetivo > 0 |
| `actual_output_quantity_base` | NUMERIC(24,9) | Sí | Cantidad obtenida |
| `status` | TEXT | No | `draft`, `confirmed`, `cancelled`, `reversed` |
| `costing_method_snapshot` | TEXT | No | Método aplicado |
| `row_version` | BIGINT | No | Control optimista del borrador |
| `unit_cost_snapshot` | NUMERIC(20,6) | Sí | Costo unitario calculado |
| `total_cost_snapshot` | NUMERIC(24,6) | Sí | Costo total |
| `idempotency_key` | TEXT | No | Confirmación |
| `correlation_id` | UUID | No | Correlación |
| `created_by_membership_id` | UUID | No | Creador |
| `confirmed_by_membership_id` | UUID | Sí | Confirmador |
| `created_at` | TIMESTAMPTZ | No | Servidor |
| `confirmed_at` | TIMESTAMPTZ | Sí | Servidor |

Restricciones:
- UNIQUE `(business_id,id)`; UNIQUE `(business_id,branch_id,production_number)`; UNIQUE `(business_id,idempotency_key)`.
- FK compuestas a sucursal, receta, producto y membresías. El producto de salida debe coincidir con `recipes.output_product_id`; FK/trigger diferible verifica coincidencia.
- CHECK objetivo > 0, cantidades y costos no negativos, estado/timestamps coherentes.
- La sucursal debe tener habilitados producto elaborado e ingredientes; cada componente se valida contra inventario/costo de esa misma sucursal.
- Borrador editable con `row_version` hasta confirmación; confirmada inmutable.
- La confirmación registra consumos, salidas, movimientos y eventos de costo en una transacción atómica. Producción parcial se modela con órdenes/lotes separados y sus propias claves idempotentes.
- El costo total de salida se deriva de costos de ingredientes efectivamente consumidos más costos atribuibles expresamente registrados; no se sobrescribe costo histórico.

### 7.4 `production_consumptions`

| Columna | Tipo | Nulo | Regla |
|---|---|---:|---|
| `id` | UUID | No | PK |
| `business_id` | UUID | No | Tenant |
| `branch_id` | UUID | No | Sucursal |
| `production_order_id` | UUID | No | Orden |
| `recipe_item_id` | UUID | No | Renglón de receta |
| `product_id` | UUID | No | Ingrediente |
| `quantity_consumed_base` | NUMERIC(24,9) | No | Consumo > 0 |
| `quantity_waste_base` | NUMERIC(24,9) | No | Merma incluida, default 0 |
| `unit_cost_snapshot` | NUMERIC(20,6) | No | Costo por unidad base |
| `total_cost_snapshot` | NUMERIC(24,6) | No | Costo consumido |
| `created_at` | TIMESTAMPTZ | No | Servidor |

Restricciones:
- FK compuestas a orden, receta/renglón y producto; la unidad y sucursal deben coincidir con la versión de receta/orden.
- UNIQUE `(business_id,production_order_id,recipe_item_id)`.
- CHECK consumo > 0, merma >= 0 y merma <= consumo; costo >= 0.
- El ledger `inventory_movements` referencia `production_consumption_id` y el evento `product_cost_events` referencia este detalle según contrato de costos. El detalle no almacena FK inversa al movimiento, evitando ciclo de inserción.
- Cada detalle genera como máximo un movimiento de consumo y un evento de costo por lote.

### 7.5 `production_outputs`

| Columna | Tipo | Nulo | Regla |
|---|---|---:|---|
| `id` | UUID | No | PK |
| `business_id` | UUID | No | Tenant |
| `branch_id` | UUID | No | Sucursal |
| `production_order_id` | UUID | No | Orden |
| `product_id` | UUID | No | Producto terminado |
| `quantity_produced_base` | NUMERIC(24,9) | No | Salida > 0 |
| `quantity_usable_base` | NUMERIC(24,9) | No | Cantidad apta para stock |
| `quantity_rejected_base` | NUMERIC(24,9) | No | Merma/rechazo |
| `unit_cost_snapshot` | NUMERIC(20,6) | No | Costo unitario |
| `total_cost_snapshot` | NUMERIC(24,6) | No | Costo total capitalizado |
| `created_at` | TIMESTAMPTZ | No | Servidor |

Restricciones:
- FK compuestas a orden y producto; UNIQUE `(business_id,production_order_id,product_id)` si solo hay un producto de salida por orden.
- CHECK cantidades positivas/no negativas y `usable + rejected = produced`; costos no negativos.
- El ledger `inventory_movements` referencia `production_output_id`; el evento de costo referencia el mismo detalle. No FK inversa al movimiento.
- Solo cantidad usable aumenta stock. Rechazo/merma se registra explícitamente, no como ajuste sin fuente.

## 8. Combos

### 8.1 `combos`

**Ámbito:** T. Versión comercial de composición.

| Columna | Tipo | Nulo | Regla |
|---|---|---:|---|
| `id` | UUID | No | PK |
| `business_id` | UUID | No | Tenant |
| `combo_code` | TEXT | No | Identidad lógica |
| `version_number` | INTEGER | No | Versión |
| `product_id` | UUID | No | Producto maestro marcado `is_combo=true` |
| `name_snapshot` | TEXT | No | Nombre de combo |
| `stock_mode` | TEXT | No | `components` o `finished_product`; default `components` |
| `status` | TEXT | No | `draft`, `published`, `retired` |
| `effective_from` | TIMESTAMPTZ | No | Inicio |
| `effective_to` | TIMESTAMPTZ | Sí | Fin |
| `created_by_membership_id` | UUID | No | Autor |
| `published_at` | TIMESTAMPTZ | Sí | Servidor |
| `created_at` | TIMESTAMPTZ | No | Servidor |

Restricciones:
- UNIQUE `(business_id,id)`, UNIQUE `(business_id,combo_code,version_number)`.
- FK compuestas a producto y membresía; producto debe estar marcado combo.
- CHECK `stock_mode` permitido y vigencia válida.
- Una versión publicada inmutable; la venta conserva versión y composición.
- Decisión física: modo predeterminado `components`, porque la composición representa los artículos que se entregan; `finished_product` se reserva para combos previamente elaborados y almacenados como SKU inventariable. Nunca descontar simultáneamente combo terminado y componentes.

### 8.2 `combo_items`

| Columna | Tipo | Nulo | Regla |
|---|---|---:|---|
| `id` | UUID | No | PK |
| `business_id` | UUID | No | Tenant |
| `combo_id` | UUID | No | Versión de combo |
| `line_number` | INTEGER | No | Orden |
| `component_product_id` | UUID | No | Producto componente |
| `presentation_id` | UUID | Sí | Presentación snapshot |
| `quantity_per_combo_base` | NUMERIC(24,9) | No | Cantidad > 0 |
| `conversion_factor_snapshot` | NUMERIC(24,12) | No | Factor |
| `created_at` | TIMESTAMPTZ | No | Servidor |

Restricciones:
- UNIQUE `(business_id,id)`; UNIQUE `(business_id,combo_id,line_number)`.
- FK compuestas a combo, producto y presentación; presentación debe pertenecer al producto componente.
- CHECK cantidad/factor positivos; el combo no puede contenerse a sí mismo ni ciclos indirectos entre combos.
- Si `stock_mode=components`, cada línea genera decremento por cantidad vendida × composición, en unidad base. Si `finished_product`, se descuenta solo el producto combo y no sus componentes.
- El snapshot de composición usado por una venta queda fijado en la venta/consumo de stock; una nueva versión no altera ventas anteriores.

## 9. Índices y claves compuestas mínimas

- `catalog_settings`: UNIQUE parcial de slug público normalizado; acceso por `public_enabled`.
- `catalog_products`: UNIQUE `(business_id,product_id)`; índices por publicación/visibilidad/orden.
- `catalog_product_media`: `(business_id,catalog_product_id,sort_order)`; índice a `stored_file_id`.
- `web_orders`: UNIQUE `(business_id,idempotency_key)`; `(business_id,branch_id,status,created_at DESC)`; `(business_id,client_id,created_at DESC)`.
- `web_order_items`: UNIQUE `(business_id,web_order_id,line_number)`; índices por producto.
- `web_order_events`: UNIQUE `(business_id,idempotency_key)`; `(business_id,web_order_id,recorded_at)`.
- `order_partial_proposals`: `(business_id,web_order_id,proposal_group_id,proposal_version)`; índice parcial de pendientes por `expires_at`.
- `stock_reservations`: UNIQUE idempotency; índice parcial `(business_id,branch_id,expires_at)` para activas.
- `stock_reservation_items`: UNIQUE reserva+renglón de pedido; índice por `(business_id,branch_id,product_id)`.
- `stock_reservation_events`: UNIQUE idempotency; `(business_id,stock_reservation_id,occurred_at)`.
- `order_deliveries`: UNIQUE pedido+número e idempotencia; `(business_id,branch_id,status,created_at)`.
- `order_delivery_items`: UNIQUE entrega+renglón.
- `delivery_sales`: UNIQUE entrega y venta; índices por venta y sucursal.
- `order_shipping_charges`: UNIQUE idempotency; índice por pedido/estado.
- `order_shipping_allocations`: UNIQUE cargo+entrega e idempotencia.
- `recipes`: UNIQUE código+versión; índice de receta vigente.
- `recipe_items`: UNIQUE receta+renglón; índice por ingrediente.
- `production_orders`: UNIQUE sucursal+número e idempotencia; índice por estado/fecha.
- `production_consumptions`: UNIQUE orden+renglón receta; índice por producto/sucursal.
- `production_outputs`: UNIQUE orden+producto; índice por producto/sucursal.
- `combos`: UNIQUE código+versión; índice por producto/estado/vigencia.
- `combo_items`: UNIQUE combo+renglón; índice por componente.

Todas las FK utilizadas para integridad entre tenants deben tener índice en el lado hijo cuando no queden cubiertas por UNIQUE/PK. Evaluar selectividad y planes con volúmenes realistas.

## 10. Invariantes transaccionales, concurrencia e idempotencia

1. Aceptar pedido: bloquear pedido/renglones, verificar publicación, precio vigente aceptado, sucursal, modalidad, cantidades y versión; actualizar estado y evento en una transacción. No genera stock/venta/cobro.
2. Propuesta parcial: bloquear pedido/renglones y acumulados; evitar aceptar ofertas superpuestas; la aceptación del cliente es explícita y verificable.
3. Crear reserva: bloquear `inventory_balances` de todos los productos en orden `(business_id,branch_id,product_id)`; recalcular disponible neto de reservas y verificar política de stock; insertar reserva/eventos y actualizar reservado en una transacción.
4. Expirar/liberar: worker reclama por lease, vuelve a validar estado y vencimiento del servidor, registra evento y reduce reservado una sola vez.
5. Confirmar entrega/venta: bloquear pedido/renglones, entrega, reservas y saldos de inventario en orden determinista; verificar acumulados y política de stock; crear venta, movimientos/costos, consumo de reserva, puente y efectos financieros/outbox todo o nada.
6. Idempotencia por comando/entrega: un reintento devuelve resultado existente. No duplicar ventas, obligaciones, movimientos, reservas, cargos, asignaciones, caja ni puntos.
7. Cargo envío: bloquear cargo/pedido antes de asignar; suma asignada nunca supera cargo; residual se reconcilia al finalizar/cancelar remanente.
8. Producción: bloquear saldos de ingredientes y producto terminado en orden determinista; confirmar consumos, salidas, movimientos y eventos de costo de forma atómica; no confirmar si faltan permisos/stock cuando la política bloquea.
9. Recetas/combos: serializar publicación por código; validar ciclos en grafo; versiones publicadas inmutables.
10. Reversión: compensar venta/entrega/reserva/producción y movimientos/costos; conservar originales; no permitir doble compensación de cantidades.

## 11. RLS, permisos y auditoría

- Catálogo público: ninguna tabla tenant se abre a rol anónimo. Endpoint público expone proyección explícita de publicaciones activas; límites anti-enumeración y anti-abuso.
- Tablas T: RLS por `business_id`; tablas B/H: tenant más sucursal autorizada; tablas históricas append-only sin UPDATE/DELETE runtime.
- `catalog_product_media` requiere permisos de catálogo y autorización adicional del archivo en `stored_files`; no exponer bucket/key.
- Pedido recibido por público no crea membresía ni actor humano. Registrar actor de sistema/canal público tipado y auditar recepción.
- Permisos atómicos diferenciados: administrar catálogo público; publicar/despublicar producto; consultar pedidos; aceptar/rechazar; proponer alternativa; aceptar propuesta desde canal cliente; cancelar; crear/renovar/liberar reserva; preparar/confirmar entrega; convertir entrega en venta; consultar envíos; administrar tarifas/cargos; consultar recetas; crear/editar/publicar receta; crear/confirmar/revertir producción; administrar combos.
- Permisos de consulta, exportación y acceso a datos de contacto se separan. Contacto/dirección requieren minimización y auditoría.
- Worker de expiración/entrega/producción usa tenant y sucursal resueltos en servidor, lease, claim, heartbeat, reintentos acotados y claves idempotentes; sin BYPASSRLS.
- Las transiciones y efectos sensibles se registran en `audit_events` existente; no se crean tablas de auditoría paralelas.

## 12. Pruebas de aceptación previas al DDL

1. Slug público duplicado, desactivación y reactivación; sin fuga de datos tenant.
2. Producto no publicado, oculto, inactivo o no orderable no puede incorporarse a nuevo pedido.
3. Precio cambia después del pedido: snapshot aceptado no cambia.
4. Invitado sin ficha de cliente; pedido mantiene contacto snapshot y no crea cliente duplicado.
5. Pedido recibido no descuenta stock, no genera venta, cobro ni puntos.
6. Aceptación con sucursal faltante o ajena al tenant se rechaza.
7. Dos operadores cambian estado simultáneamente: solo transición válida gana; evento y cabecera atómicos.
8. Propuestas concurrentes no ofrecen/aceptan cantidades por encima de pendiente; no entrega antes de aceptación expresa.
9. Reserva parcial, total, renovación con confirmación, vencimiento servidor y reintento idempotente.
10. Reserva no genera movimiento físico ni costo; disponibilidad reduce reservado.
11. Venta ordinaria y sincronización Android revalidan disponibilidad neta de reservas.
12. Expiración y cancelación concurrentes liberan una sola vez; no reserva negativa.
13. Dos entregas concurrentes del mismo renglón no exceden cantidad aceptada.
14. Entrega de sucursal distinta de pedido/reserva/venta se rechaza sin reasignación autorizada.
15. Conversión reintentada devuelve la misma venta; no duplica stock, deuda, caja ni puntos.
16. Una entrega produce como máximo una venta y una venta se vincula como máximo a una entrega.
17. Cargo de envío en entregas parciales: prorrateo, redondeo y residual final suman exactamente el cargo; no se cobra dos veces.
18. Cancelación de remanente de pedido conserva asignaciones previas y resuelve solo saldo pendiente.
19. Receta publicada inmutable; nueva versión no cambia producción histórica.
20. Ciclos directos/indirectos de recetas y combos se rechazan.
21. Producción consume ingredientes y genera producto terminado en misma sucursal y transacción; no efectos parciales.
22. Producción parcial en lotes separados no duplica consumos/salidas/costos.
23. Merma y rechazo quedan explícitos; solo salida usable aumenta stock.
24. Costos de salida se reconstruyen desde consumos efectivos y política vigente; no reescribir costo histórico.
25. Combo components descuenta solo componentes; finished_product descuenta solo SKU terminado.
26. Cambio de composición/precio no altera venta histórica.
27. FK cruzada entre tenant/sucursal, producto, pedido, reserva, venta, receta o archivo se rechaza.
28. RLS impide lectura/escritura fuera de tenant y sucursales; rol público no enumera tablas/archivos.
29. Worker sin contexto, lease vencido o reintento duplicado no produce efectos dobles.
30. Reversión compensa todos los efectos sin borrar documentos/eventos originales.
31. Operación offline creada antes/después de suspensión respeta decisión SaaS autoritativa; no confiar solo en reloj local.
32. Auditoría conserva actor/origen, permiso, sucursal, transición, idempotencia y correlación.

## 13. Pendientes y límites expresos

- Validar técnicamente el prorrateo proporcional del cargo de envío y la regla de redondeo/residual con casos reales; se adopta como default documental para cerrar el contrato.
- Confirmar el uso de `finished_product` solo cuando el combo sea fabricado/almacenado como SKU inventariable; default `components`.
- Revisar si la política de reserva requiere máximo menor/mayor que 720 horas, manteniendo default de 48 horas ya definido.
- Completar el catálogo final de estados, códigos de motivo y permisos atómicos.
- Cerrar el vínculo exacto de archivos mediante contrato de `stored_files` y validar FK/constraint trigger para propietario tipado.
- Validar DDL, RLS, constraints diferibles, deadlocks, workers, outbox y rendimiento con PostgreSQL real.
- Definir proveedores/infraestructura y parámetros de despliegue.
- No generar DDL, migraciones ni código de aplicación hasta aprobar las dependencias y ejecutar pruebas.

**Conclusión:** este diccionario desarrolla físicamente las 22 entidades ya existentes y deja sus contratos enlazados a inventario, costos, ventas, caja, Club, archivos, auditoría y sincronización. Continúa siendo especificación documental; no crea ni implementa tablas o funcionalidades.


### 5.1.1 Evidencia de entrega y relación con reversión de ventas

`order_deliveries` es la fuente autoritativa para entregas originadas en pedidos web. El método y la evidencia se conservan en la misma cabecera inmutable; los archivos son privados, se acceden por permiso y se valida SHA-256 al recuperar. `delivery_sales` enlaza la entrega confirmada con la venta y la sucursal. Si existe ese puente, la venta se considera entregada; no se admite cancelación integral, sino el flujo de devolución si la mercadería retorna. Las ventas directas sin `web_order` usan `sale_fulfillment_events` del diccionario de ventas, con evidencia por renglón. La ausencia de evidencia no equivale a no entrega.


## 11. Claves candidatas para ledgers de producción — 18/12/2026

Se agregan claves candidatas exactas a las fuentes ya definidas en §7.4 y §7.5, sin reemplazar sus restricciones de unicidad funcional:

- `production_consumptions`: UNIQUE `(business_id,branch_id,product_id,id)`.
- `production_outputs`: UNIQUE `(business_id,branch_id,product_id,id)`.

Las FK de los ledgers quedan fijadas así:

- `inventory_movements(business_id,branch_id,product_id,production_consumption_id)` → `production_consumptions(business_id,branch_id,product_id,id)`.
- `inventory_movements(business_id,branch_id,product_id,production_output_id)` → `production_outputs(business_id,branch_id,product_id,id)`.
- `product_cost_events(business_id,branch_id,product_id,production_consumption_id)` → `production_consumptions(business_id,branch_id,product_id,id)`.
- `product_cost_events(business_id,branch_id,product_id,production_output_id)` → `production_outputs(business_id,branch_id,product_id,id)`.

En ambos ledgers, los índices hijos de estas fuentes son UNIQUE parciales por la tupla completa, con predicado de la columna fuente correspondiente `IS NOT NULL). Cada detalle de consumo y cada detalle de salida produce como máximo un movimiento y un evento de costo de su tipo. No se agrega FK inversa en el detalle fuente.

Un constraint trigger diferible/servicio transaccional valida que la orden, la versión de receta y el detalle correspondan al mismo tenant y sucursal; que el producto del consumo sea el ingrediente de `recipe_item_id`, o el producto de salida corresponda a la orden; que la unidad usada sea `products.base_unit_id`; que el consumo genere signo negativo y la salida signo positivo solo por `quantity_usable_base`; y que movimiento/evento compartan fuente, producto, sucursal y cantidad normalizada. Los ledgers no duplican `production_order_id` ni `recipe_item_id`.

Todas las FK a fuentes históricas usan `ON DELETE RESTRICT ON UPDATE RESTRICT`. Las claves candidatas y reglas aquí descritas no crean constraints desplegadas ni sustituyen las pruebas PostgreSQL.
## 16. Addendum de auditoría — ledger de reservas (19/12/2026)

El cotejo confirma las entidades existentes `stock_reservations`, `stock_reservation_items` y `stock_reservation_events`. No se agrega una entidad paralela. Antes del DDL deben cerrarse estas precisiones:

1. `stock_reservation_events` necesita una secuencia autoritativa monotónica y no reutilizable por reserva; `occurred_at` no reemplaza el orden de aplicación. La granularidad recomendada es secuencia por cabecera, con detalles ordenados dentro de cada evento.
2. `quantity_delta_base` debe significar exclusivamente cambio firmado de saldo reservado: positivo en `created`, negativo en `consumed`, `released` y `expired`, cero en `renewed`. Todo evento cuantitativo debe apuntar a `reservation_item_id`; renovación puede ser de cabecera o detalle, pero debe declararse.
3. `quantity_consumed_base` y `quantity_released_base` en `stock_reservation_items` son acumuladores/proyecciones reconstruibles desde eventos, no historia autoritativa. Mantener `consumed + released <= reserved`; remanente = reservado - consumido - liberado.
4. `inventory_balances.reserved_quantity` debe coincidir con la suma de remanentes activos por comercio/sucursal/producto al mismo corte. Disponible = on_hand - reserved; nunca se suma tránsito.
5. El evento de compensación debe identificar el evento original mediante FK tipada, respetar su saldo reversible y conservar ambos eventos. No se permite compensar más de lo no revertido.
6. El consumo debe vincularse tipadamente con el renglón de entrega/venta que lo satisface. Consumo, venta, salida física, evento de costo y proyecciones se confirman atómicamente, evitando doble descuento.
7. La expiración libera solo el remanente; no mueve stock ni cancela automáticamente el pedido. Worker server-side con claim/lease, revalidación e idempotencia.
8. Cancelación parcial, reasignación de sucursal y reserva con varios productos deben preservar el detalle y su historia; no consumir desde otra sucursal.
9. Ventas offline no crean, renuevan ni consumen reservas. Al sincronizar, el servidor revalida disponibilidad y reservas vigentes.

La reconstrucción se ejecuta en snapshot consistente: eventos ordenados por secuencia → acumuladores por detalle → suma por producto/sucursal → comparación con `inventory_balances.reserved_quantity`. Cualquier diferencia se trata como incidente y se corrige reconstruyendo proyecciones, nunca editando eventos históricos.

Estas precisiones no habilitan DDL: quedan pendientes la secuencia física, el FK exacto de consumo a fulfillment/venta y la política final de transición de cabecera para consumos/liberaciones/expiraciones parciales.
## 17. Precisión de referencias y secuencia del ledger de reservas — 19/12/2026

El cotejo de entidades de entrega confirma que `order_delivery_items` contiene `web_order_item_id`, `product_id` y `quantity_delivered_base`, mientras `delivery_sales` enlaza la entrega confirmada con su venta. Para reservas originadas en pedidos web, el vínculo tipado de consumo recomendado es `order_delivery_item_id`; la venta se deriva por `order_delivery_item_id.order_delivery_id → delivery_sales.sale_id`. No agregar `sale_id` redundante al evento.

Extensión propuesta de `stock_reservation_events`:
- `event_sequence BIGINT NOT NULL`, UNIQUE por `(business_id,stock_reservation_id,event_sequence)`, asignada al bloquear la cabecera de reserva.
- `order_delivery_item_id UUID NULL`, obligatorio para `consumed`, FK tenant-safe a `order_delivery_items`.
- `compensates_event_id UUID NULL`, obligatorio para `compensated`, FK compuesta a evento de la misma reserva/detalle.

Semántica propuesta de `quantity_delta_base`:
- `created`: positivo, requiere detalle;
- `consumed`, `released`, `expired`: negativo, requieren detalle;
- `renewed`: NULL, evento de cabecera que conserva vencimiento anterior/nuevo y evidencia;
- `compensated`: signo inverso del evento compensado, requiere detalle y referencia.
Los eventos cuantitativos no admiten cero. La cantidad del evento es el delta firmado de saldo reservado, no cantidad física ni acumulado consumido.

En `consumed`, servicio/constraint diferible verifica mismo tenant, sucursal, pedido, renglón y producto entre reserva y entrega; acumulado consumido no excede remanente reservado ni cantidad entregada. Consumo, venta, puente `delivery_sales`, movimiento físico, evento de costo y proyecciones se confirman atómicamente. Una entrega sin reserva no crea evento de consumo.

Compensar un evento de reserva no devuelve stock físico. Si hay retorno físico, corresponde al flujo de devolución; si se revierte una operación no entregada, corresponde al flujo de reversión de venta. La compensación del ledger de reservas solo corrige el saldo reservado y nunca modifica el evento original.

La cabecera conserva estados existentes, pero su derivación completa ante mezcla de consumos, liberaciones y expiraciones parciales aún requiere una tabla de decisión exhaustiva. También falta cerrar el orden global de locks entre pedido, reserva, entrega, venta y balances. Estas propuestas no habilitan DDL.
