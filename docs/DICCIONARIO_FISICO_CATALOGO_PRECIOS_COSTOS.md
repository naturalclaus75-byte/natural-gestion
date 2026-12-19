# Diccionario físico — catálogo, unidades, presentaciones, precios y costos

**Estado:** especificación física preliminar para revisión; no es DDL ejecutable ni implementación.
**Dependencias:** `MODELO_DE_DATOS.md`, `MATRIZ_ENTIDADES_POSTGRESQL.md`, `INVENTARIO_FISICO_Y_PERFILES_RLS.md`, `DICCIONARIO_FISICO_CORE_IDENTIDAD_TENANCY.md` y `DICCIONARIO_FISICO_GOBIERNO_IDENTIDAD_SESIONES.md`.
**Alcance:** categorías, unidades, conversiones, productos, habilitación por sucursal, presentaciones, listas/versiones de precios, excepciones de sucursal, políticas e historial de costos y regularización de costo con stock negativo.

Este documento define el maestro de catálogo compartido por comercio y las proyecciones/operaciones que tienen alcance de sucursal. No incluye todavía el diccionario físico de inventario, compras, ventas ni movimientos de stock; sus referencias se modelan mediante claves externas preparadas para esos dominios.

## 1. Convenciones y reglas comunes

- UUID como identificador; `TIMESTAMPTZ` UTC para instantes; timestamps generados por servidor.
- Todas las tablas tenant-scoped incluyen `business_id`; todas las relaciones entre entidades del mismo comercio usan FK compuestas `(business_id,id)`.
- Valores cuantitativos y monetarios usan `NUMERIC`, nunca `REAL` ni `DOUBLE PRECISION`.
- Cantidades de referencia: hasta 3 decimales en peso/volumen; el sistema admite precisión interna mayor cuando la unidad lo requiere.
- Precio y costo unitario: hasta 4 decimales como referencia inicial. No truncar cálculos intermedios.
- Los importes ARS se redondean comercialmente al múltiplo de $0,50 más cercano, empate hacia arriba. Otras monedas respetan su escala habitual, empate hacia arriba. La regla se aplica en los límites definidos del documento/operación; no se usa como factor de conversión de unidades.
- Los productos, categorías, unidades y presentaciones son compartidos por todas las sucursales del comercio. Stock, disponibilidad operativa, mínimos y costo vigente son por sucursal.
- El precio general pertenece al comercio. Una excepción por sucursal solo afecta a ese producto/presentación en esa sucursal.
- Un cambio de catálogo o precio nunca modifica snapshots de ventas, compras, recepciones o movimientos ya confirmados.
- Bajas lógicas para maestros referenciados; no borrar físicamente entidades que tengan historial.
- Las proyecciones actuales son reconstruibles desde eventos/documentos fuente y deben poder conciliarse.
- Los servicios derivan el tenant del contexto autenticado; no confían en `business_id` enviado por web/Android.

## 2. Categorías — `categories`

**Ámbito:** T.

| Columna | Tipo | Nulo | Regla |
|---|---|---:|---|
| `id` | UUID | No | PK |
| `business_id` | UUID | No | Tenant |
| `name` | TEXT | No | Nombre visible no vacío |
| `name_normalized` | TEXT | No | Nombre normalizado por backend para unicidad/consulta |
| `parent_id` | UUID | Sí | Categoría padre del mismo comercio |
| `sort_order` | INTEGER | No | Orden de presentación, default 0 |
| `active` | BOOLEAN | No | Default true |
| `created_at` | TIMESTAMPTZ | No | Servidor |
| `updated_at` | TIMESTAMPTZ | No | Servidor |
| `deleted_at` | TIMESTAMPTZ | Sí | Baja lógica |

Restricciones:
- PK `id`; UNIQUE `(business_id,id)`.
- FK `(business_id,parent_id)` a `categories(business_id,id)`.
- CHECK nombre no vacío y `parent_id IS NULL OR parent_id <> id`.
- Índices únicos parciales separados y con claves distintas: categorías raíz `(business_id,name_normalized) WHERE parent_id IS NULL AND deleted_at IS NULL`; categorías hijas `(business_id,parent_id,name_normalized) WHERE parent_id IS NOT NULL AND deleted_at IS NULL`. El índice de raíces no incluye `parent_id`, porque los NULL repetidos no se consideran iguales en un UNIQUE ordinario de PostgreSQL.
- La API impide ciclos en la jerarquía y no permite asignar como padre una categoría eliminada.
- Desactivar una categoría no desactiva ni elimina sus productos. La reasignación de productos es una operación separada y auditada.

## 3. Catálogo global de unidades — `unit_definitions`

**Ámbito:** G, administrado por plataforma. Contiene unidades canónicas de referencia, no unidades comerciales particulares.

| Columna | Tipo | Nulo | Regla |
|---|---|---:|---|
| `id` | UUID | No | PK |
| `code` | TEXT | No | Código estable global |
| `name` | TEXT | No | Nombre de presentación |
| `symbol` | TEXT | No | Símbolo |
| `dimension` | TEXT | No | `mass`, `volume`, `count`, `length`, `other` |
| `precision_scale` | SMALLINT | No | Decimales de cantidad admitidos |
| `active` | BOOLEAN | No | Disponible para nuevos comercios |
| `created_at` | TIMESTAMPTZ | No | Servidor |
| `updated_at` | TIMESTAMPTZ | No | Servidor |

Restricciones:
- PK `id`; UNIQUE `code`.
- CHECK de dimensión y `precision_scale BETWEEN 0 AND 9`.
- Solo plataforma puede crear, modificar o desactivar. Cambios de símbolo/nombre no alteran snapshots históricos.
- Ejemplos de unidades canónicas: kilogramo, gramo, litro, mililitro y unidad. No se presupone que todos los productos se venden por peso.

## 4. Unidades de medida del comercio — `units_of_measure`

**Ámbito:** T. Cada comercio dispone de su catálogo de unidades activas, que puede incorporar definiciones globales o unidades personalizadas.

| Columna | Tipo | Nulo | Regla |
|---|---|---:|---|
| `id` | UUID | No | PK |
| `business_id` | UUID | No | Tenant |
| `unit_definition_id` | UUID | Sí | Definición global de origen, si aplica |
| `code` | TEXT | No | Código único por comercio |
| `name` | TEXT | No | Nombre comercial |
| `symbol` | TEXT | No | Símbolo |
| `dimension` | TEXT | No | Dimensión física o de conteo |
| `precision_scale` | SMALLINT | No | Precisión de cantidades |
| `is_base_eligible` | BOOLEAN | No | Puede ser unidad base de producto |
| `active` | BOOLEAN | No | Default true |
| `created_at` | TIMESTAMPTZ | No | Servidor |
| `updated_at` | TIMESTAMPTZ | No | Servidor |
| `deleted_at` | TIMESTAMPTZ | Sí | Baja lógica |

Restricciones:
- PK `id`; UNIQUE `(business_id,id)`; UNIQUE `(business_id,code)`.
- FK opcional `unit_definition_id` a `unit_definitions(id)`.
- CHECK de dimensión y precisión.
- Si se deriva de una definición global, dimensión y precisión deben ser compatibles con ella.
- Una unidad utilizada por productos o movimientos no se elimina físicamente ni se cambia de dimensión; se desactiva.
- Los códigos de unidad son inmutables después de ser utilizados en documentos confirmados.

## 5. Conversiones — `unit_conversions`

**Ámbito:** T. Conversión explícita entre dos unidades del mismo comercio y dimensión.

| Columna | Tipo | Nulo | Regla |
|---|---|---:|---|
| `id` | UUID | No | PK |
| `business_id` | UUID | No | Tenant |
| `from_unit_id` | UUID | No | Unidad origen |
| `to_unit_id` | UUID | No | Unidad destino |
| `factor` | NUMERIC(24,12) | No | Multiplicador positivo |
| `valid_from` | TIMESTAMPTZ | No | Inicio de vigencia |
| `valid_to` | TIMESTAMPTZ | Sí | Fin exclusivo |
| `created_by_membership_id` | UUID | Sí | Actor |
| `created_at` | TIMESTAMPTZ | No | Servidor |

Restricciones:
- PK `id`; UNIQUE `(business_id,id)`.
- FK compuestas a ambas unidades y a membresía creadora.
- CHECK `from_unit_id <> to_unit_id`, `factor > 0`, `valid_to IS NULL OR valid_to > valid_from`.
- Índice por comercio/unidades/vigencia.
- No puede haber dos conversiones solapadas para el mismo par y sentido: exigir exclusión temporal sobre `(business_id,from_unit_id,to_unit_id,tstzrange(valid_from,valid_to,'[)'))` o mecanismo serializado equivalente, con `valid_to NULL` como intervalo abierto. Si se implementa `EXCLUDE USING gist` sobre UUID/tiempo, documentar y habilitar la extensión PostgreSQL necesaria (`btree_gist`) en el plan de migraciones.
- La API/servicio valida misma dimensión, consistencia de conversiones inversas y ausencia de ciclos con factores incompatibles bajo bloqueo transaccional de las unidades involucradas. No inferir conversión entre dimensiones diferentes.
- Cambiar un factor crea nueva vigencia; no se reescriben conversiones utilizadas por documentos anteriores.
- Cada producto conserva su unidad base. La cantidad operativa se normaliza a esa unidad y cada documento conserva la unidad/cantidad original y el factor aplicado.

## 6. Productos — `products`

**Ámbito:** T. Maestro compartido del comercio.

| Columna | Tipo | Nulo | Regla |
|---|---|---:|---|
| `id` | UUID | No | PK |
| `business_id` | UUID | No | Tenant |
| `category_id` | UUID | Sí | Categoría del mismo comercio |
| `base_unit_id` | UUID | No | Unidad base comercial |
| `sku` | TEXT | Sí | Código interno visible |
| `sku_normalized` | TEXT | Sí | Valor normalizado por backend para unicidad |
| `barcode` | TEXT | Sí | Código de barras visible |
| `barcode_normalized` | TEXT | Sí | Valor normalizado por backend para unicidad/búsqueda |
| `name` | TEXT | No | Nombre no vacío |
| `description` | TEXT | Sí | Descripción interna |
| `tracks_stock` | BOOLEAN | No | Controla existencia |
| `is_combo` | BOOLEAN | No | Producto compuesto; detalle de receta en dominio de producción |
| `active` | BOOLEAN | No | Habilitado en catálogo |
| `image_file_id` | UUID | Sí | Referencia a archivo privado |
| `created_at` | TIMESTAMPTZ | No | Servidor |
| `updated_at` | TIMESTAMPTZ | No | Servidor |
| `deleted_at` | TIMESTAMPTZ | Sí | Baja lógica |

Restricciones:
- PK `id`; UNIQUE `(business_id,id)`.
- FK compuestas a categoría y unidad de medida.
- `image_file_id`, cuando no sea NULL, debe tener FK compuesta `(business_id,image_file_id)` a `stored_files(business_id,id)` y validar que el objeto esté asociado al comercio y al propósito de imagen de producto. Esta FK queda bloqueada hasta que el diccionario de archivos formalice `UNIQUE(business_id,id)` y la relación tipada de propietario.
- Índices únicos parciales por comercio para `sku_normalized` y `barcode_normalized` cuando no sean NULL y el producto no esté eliminado; CHECK para mantener original y normalizado coherentes.
- CHECK nombre no vacío.
- El código de barras puede repetirse en comercios distintos; no se fuerza unicidad global.
- La baja lógica impide nuevas operaciones, pero no borra snapshots ni historial.
- `tracks_stock=false` no permite movimientos de stock ordinarios; cualquier excepción (por ejemplo, servicio) debe estar expresamente tipificada.
- `is_combo` identifica un producto compuesto, pero sus componentes y movimientos se definirán en el diccionario de producción.

## 7. Configuración por sucursal — `product_branch_settings`

**Ámbito:** B. Relaciona un producto compartido con una sucursal donde está habilitado.

| Columna | Tipo | Nulo | Regla |
|---|---|---:|---|
| `business_id` | UUID | No | Tenant |
| `branch_id` | UUID | No | Sucursal |
| `product_id` | UUID | No | Producto |
| `enabled` | BOOLEAN | No | Disponibilidad operativa |
| `minimum_stock` | NUMERIC(24,6) | Sí | Umbral de advertencia |
| `reorder_level` | NUMERIC(24,6) | Sí | Umbral sugerido de reposición |
| `location_code` | TEXT | Sí | Ubicación física local |
| `updated_at` | TIMESTAMPTZ | No | Servidor |
| `updated_by_membership_id` | UUID | Sí | Actor |

Restricciones:
- PK y UNIQUE `(business_id,branch_id,product_id)`.
- FK compuestas a sucursal, producto y membresía actualizadora.
- CHECK mínimos no negativos cuando se informen.
- Los mínimos son alertas, no bloqueos automáticos de venta. La política de permitir o bloquear stock negativo se define por comercio y se valida en el dominio de ventas/inventario, no en esta tabla.
- Deshabilitar un producto en una sucursal no elimina su stock, costos ni historia; bloquea su uso en nuevas operaciones ordinarias según permisos.
- Cada sucursal puede tener configuración distinta; el catálogo del producto no se duplica.

## 8. Presentaciones — `product_presentations`

**Ámbito:** T. Define unidades vendibles/paquetes para un producto sin codificar presentaciones fijas en la aplicación.

| Columna | Tipo | Nulo | Regla |
|---|---|---:|---|
| `id` | UUID | No | PK |
| `business_id` | UUID | No | Tenant |
| `product_id` | UUID | No | Producto |
| `unit_id` | UUID | No | Unidad de la presentación |
| `code` | TEXT | No | Código único dentro del producto |
| `name` | TEXT | No | Nombre visible |
| `quantity_in_base_unit` | NUMERIC(24,9) | No | Factor positivo a unidad base |
| `is_default` | BOOLEAN | No | Presentación predeterminada |
| `is_sellable` | BOOLEAN | No | Puede venderse |
| `is_purchasable` | BOOLEAN | No | Puede comprarse, si aplica |
| `rounding_increment` | NUMERIC(24,9) | Sí | Incremento permitido de cantidad |
| `active` | BOOLEAN | No | Default true |
| `created_at` | TIMESTAMPTZ | No | Servidor |
| `updated_at` | TIMESTAMPTZ | No | Servidor |
| `deleted_at` | TIMESTAMPTZ | Sí | Baja lógica |

Restricciones:
- PK `id`; UNIQUE `(business_id,id)`; UNIQUE `(business_id,product_id,code)`.
- FK compuestas a producto y unidad. UNIQUE `(business_id,product_id,id)` permite validar que cada precio referencia una presentación del producto correcto.
- CHECK `quantity_in_base_unit > 0`; `rounding_increment IS NULL OR rounding_increment > 0`.
- Índice único parcial para una sola presentación predeterminada activa por producto.
- La unidad de presentación debe tener dimensión compatible con la unidad base y su factor debe estar validado.
- Una presentación usada en documentos no se elimina ni cambia de factor: se desactiva y se crea una nueva versión/presentación.
- El precio no se almacena como verdad maestra en esta tabla; se mantiene en las tablas de precios. Los snapshots de venta conservan presentación, factor, cantidad, precio y redondeos aplicados.
- Las reglas de recargo por presentación y la fórmula de precio sugerido se mantienen separadas del precio manual/publicado. Su alcance y parámetros requieren una definición funcional específica; no se inventan aquí.

## 9. Listas de precios — `price_lists`

**Ámbito:** T. Identidad lógica de una lista del comercio; las versiones contienen los importes efectivos por período.

| Columna | Tipo | Nulo | Regla |
|---|---|---:|---|
| `id` | UUID | No | PK |
| `business_id` | UUID | No | Tenant |
| `code` | TEXT | No | Código único |
| `name` | TEXT | No | Nombre visible |
| `is_default` | BOOLEAN | No | Lista principal del comercio |
| `active` | BOOLEAN | No | Estado |
| `created_at` | TIMESTAMPTZ | No | Servidor |
| `updated_at` | TIMESTAMPTZ | No | Servidor |

Restricciones:
- PK `id`; UNIQUE `(business_id,id)`; UNIQUE `(business_id,code)`.
- Índice único parcial para una lista predeterminada activa por comercio.
- Una lista se desactiva, no se elimina si tiene versiones o ventas vinculadas.

## 10. Versiones de lista — `price_list_versions`

**Ámbito:** H/T. Cada modificación publicada crea una versión nueva, conservando la anterior.

| Columna | Tipo | Nulo | Regla |
|---|---|---:|---|
| `id` | UUID | No | PK |
| `business_id` | UUID | No | Tenant |
| `price_list_id` | UUID | No | Lista |
| `version_number` | BIGINT | No | Secuencia por lista |
| `status` | TEXT | No | `draft`, `published`, `cancelled` (cancelled solo para draft) |
| `effective_from` | TIMESTAMPTZ | No | Inicio |
| `effective_to` | TIMESTAMPTZ | Sí | Fin temporal; se fija una sola vez al publicar la sucesora |
| `created_by_membership_id` | UUID | No | Autor |
| `published_by_membership_id` | UUID | Sí | Aprobador/publicador |
| `published_at` | TIMESTAMPTZ | Sí | Publicación |
| `change_summary` | TEXT | Sí | Motivo/resumen |
| `created_at` | TIMESTAMPTZ | No | Servidor |

Restricciones:
- PK `id`; UNIQUE `(business_id,id)`; UNIQUE `(business_id,price_list_id,version_number)`.
- FK compuestas a lista y membresías actoras.
- CHECK de estados y vigencia.
- El contenido de una versión publicada (renglones y metadatos comerciales) es inmutable; al publicar una sucesora solo puede fijarse una vez el `effective_to` de la versión anterior.
- No pueden existir dos versiones publicadas solapadas; `effective_from` debe ser estrictamente creciente por lista. Formalizar EXCLUDE temporal por `(business_id,price_list_id,tstzrange(effective_from,effective_to,'[)')) WHERE status='published'`, o demostrar mecanismo serializable equivalente. Si se usa GiST sobre claves UUID, resolver `btree_gist` en el plan de migraciones.
- La publicación es transaccional: bloquear la lista, validar secuencia y renglones, fijar el fin temporal previo, publicar la nueva y emitir historial; todo o nada. Dos publicaciones concurrentes deben serializarse por lista.
- Una versión usada por ventas offline permanece disponible para auditar el snapshot sincronizado.

## 11. Precios generales — `product_prices`

**Ámbito:** T. Precios por producto y presentación en una versión de lista general del comercio.

| Columna | Tipo | Nulo | Regla |
|---|---|---:|---|
| `id` | UUID | No | PK |
| `business_id` | UUID | No | Tenant |
| `price_list_version_id` | UUID | No | Versión publicada/draft |
| `product_id` | UUID | No | Producto |
| `presentation_id` | UUID | Sí | NULL si el precio es por unidad base |
| `unit_price` | NUMERIC(20,6) | No | Precio no negativo |
| `currency_code` | CHAR(3) | No | Moneda funcional del comercio |
| `created_at` | TIMESTAMPTZ | No | Servidor |

Restricciones:
- PK `id`; UNIQUE `(business_id,id)`.
- FK compuestas a versión y producto. La presentación usa FK `(business_id,product_id,presentation_id)` a `product_presentations(business_id,product_id,id)` para garantizar correspondencia producto/presentación.
- Unicidad por `(business_id,price_list_version_id,product_id,presentation_id)`; como PostgreSQL trata NULL como distinto, se requieren índices únicos parciales separados para precio base y precio por presentación.
- CHECK `unit_price >= 0`.
- `currency_code` referencia el código global de `currency_definitions` (que debe exponer clave candidata UNIQUE por código). La moneda debe coincidir con `business_settings.functional_currency_code` al publicar la versión; esa igualdad entre tablas se valida dentro de la transacción de publicación, no mediante CHECK de fila.
- Las filas de una versión publicada no se actualizan ni eliminan. El precio nuevo se incorpora en otra versión.
- Precio sugerido, precio manual y precio publicado son conceptos distintos; el precio de esta tabla es el publicado para esa versión.

## 12. Excepciones por sucursal — `branch_product_prices`

**Ámbito:** B. Sobrescribe el precio general solo para el producto/presentación y sucursal indicados.

| Columna | Tipo | Nulo | Regla |
|---|---|---:|---|
| `id` | UUID | No | PK |
| `business_id` | UUID | No | Tenant |
| `branch_id` | UUID | No | Sucursal |
| `price_list_version_id` | UUID | No | Versión de lista |
| `product_id` | UUID | No | Producto |
| `presentation_id` | UUID | Sí | Presentación o unidad base |
| `unit_price` | NUMERIC(20,6) | No | Precio excepcional |
| `currency_code` | CHAR(3) | No | Moneda funcional |
| `created_at` | TIMESTAMPTZ | No | Servidor |

Restricciones:
- PK `id`; UNIQUE `(business_id,id)`.
- FK compuestas a sucursal, versión y producto. La presentación usa FK `(business_id,product_id,presentation_id)` a `product_presentations(business_id,product_id,id)`.
- Índices únicos parciales equivalentes para NULL/no NULL de presentación.
- CHECK `unit_price >= 0`.
- `currency_code` referencia `currency_definitions(code)` y debe coincidir con la moneda funcional del comercio en la publicación, validada transaccionalmente.
- Solo existe una excepción efectiva por sucursal/producto/presentación y período de versión.
- Resolver precio efectivo: excepción vigente de sucursal, si existe; en su defecto, precio general de la misma versión. Nunca modificar el precio general al cargar una excepción.
- El contenido de versión y sus excepciones publicadas son inmutables; solo se permite fijar una vez el fin temporal de la versión anterior. Correcciones mediante nueva versión/evento.

## 13. Historial de cambios de precio — `price_history` y `branch_price_history`

**Ámbito:** H/T para precio general; H/B para excepción de sucursal. Ambos son append-only.

Campos comunes:
- `id UUID PK`
- `business_id UUID NOT NULL`
- `price_list_version_id UUID NOT NULL`
- `product_id UUID NOT NULL`
- `presentation_id UUID NULL`
- `old_unit_price NUMERIC(20,6) NULL`
- `new_unit_price NUMERIC(20,6) NOT NULL`
- `currency_code CHAR(3) NOT NULL`
- `change_type TEXT NOT NULL` (`created`, `changed`, `removed`, `restored`)
- `actor_membership_id UUID NOT NULL`
- `reason TEXT NULL`
- `changed_at TIMESTAMPTZ NOT NULL`

En `branch_price_history` se agrega `branch_id UUID NOT NULL`.

Restricciones:
- FK tenant-safe a versión, producto, presentación y membresía; en historial de sucursal también a sucursal.
- CHECK de `change_type`; importes no negativos cuando no sean NULL.
- `currency_code` referencia `currency_definitions(code)`; conserva la moneda del cambio histórico aunque posteriormente cambie la moneda funcional del comercio.
- No UPDATE/DELETE desde runtime. El cambio de lista registra un evento por precio afectado y el resumen de versión permite identificar productos modificados.
- La lectura y exportación del historial requieren permiso específico y se auditan.
- El historial conserva cambios de precio, no sustituye la versión completa de lista.

## 14. Política de costeo — `costing_policies`

**Ámbito:** T. Una única política vigente por comercio, aplicada uniformemente a todas sus sucursales.

| Columna | Tipo | Nulo | Regla |
|---|---|---:|---|
| `id` | UUID | No | PK |
| `business_id` | UUID | No | Tenant |
| `method` | TEXT | No | `last_cost` o `weighted_average` |
| `effective_from` | TIMESTAMPTZ | No | Vigencia |
| `effective_to` | TIMESTAMPTZ | Sí | Fin exclusivo |
| `status` | TEXT | No | `active`, `superseded`, `cancelled` |
| `created_by_membership_id` | UUID | No | Autor |
| `approved_by_membership_id` | UUID | Sí | Aprobador si se exige separación |
| `created_at` | TIMESTAMPTZ | No | Servidor |

Restricciones:
- PK `id`; UNIQUE `(business_id,id)`.
- FK compuestas a membresías actoras.
- CHECK de método y estado; índice único parcial para una política activa/vigente por comercio.
- El método se define a nivel comercio, no por sucursal. El costo y estado de valuación sí son por sucursal.
- Cambiar método requiere permiso especial, aprobación, fecha efectiva y procedimiento de transición. No recalcula ventas ni documentos históricos.
- La fila de política cerrada no se modifica; se registra nueva política y evento de cambio.

## 15. Historial de política — `costing_policy_history`

**Ámbito:** H/T. Registro append-only de cambios y transiciones de política.

Campos:
- `id UUID PK`, `business_id UUID NOT NULL`, `old_policy_id UUID NULL`, `new_policy_id UUID NOT NULL`, `old_method TEXT NULL`, `new_method TEXT NOT NULL`, `effective_at TIMESTAMPTZ NOT NULL`, `transition_strategy TEXT NOT NULL`, `reason TEXT NOT NULL`, `actor_membership_id UUID NOT NULL`, `approved_by_membership_id UUID NULL`, `created_at TIMESTAMPTZ NOT NULL`.

Restricciones:
- FK tenant-safe a ambas políticas y membresías.
- CHECK de métodos; `transition_strategy` debe pertenecer al catálogo controlado por API/migración.
- Un evento de transición es inmutable y único por nueva política.
- La transición nunca modifica snapshots de documentos ya confirmados.

## 16. Estado de costo por producto/sucursal — `product_branch_cost_state`

**Ámbito:** B. Proyección actual reconciliable con movimientos de inventario y eventos de costo.

| Columna | Tipo | Nulo | Regla |
|---|---|---:|---|
| `business_id` | UUID | No | Tenant |
| `branch_id` | UUID | No | Sucursal |
| `product_id` | UUID | No | Producto |
| `current_unit_cost` | NUMERIC(20,6) | Sí | Costo efectivo para método último costo o promedio |
| `last_valid_average_cost` | NUMERIC(20,6) | Sí | Último promedio válido previo a stock negativo |
| `inventory_value_positive` | NUMERIC(24,6) | No | Valor de stock positivo |
| `provisional_negative_value` | NUMERIC(24,6) | No | Valor provisional pendiente de regularización |
| `valuation_sequence` | BIGINT | No | Secuencia de eventos aplicada |
| `last_cost_event_id` | UUID | Sí | Último evento aplicado |
| `updated_at` | TIMESTAMPTZ | No | Servidor |

Restricciones:
- PK `(business_id,branch_id,product_id)`.
- FK compuestas a sucursal y producto.
- FK compuesta `(business_id,branch_id,product_id,last_cost_event_id)` a `product_cost_events(business_id,branch_id,product_id,id)` cuando `last_cost_event_id` no sea NULL; la clave candidata del evento se declara en §17.2.
- CHECK de valores no negativos para componentes de valor; la cantidad física se mantiene en `inventory_balances`, no se duplica aquí.
- Esta tabla no es fuente de verdad histórica; se reconstruye/reconcilia desde eventos de costo y movimientos de inventario.
- El método efectivo se obtiene de la política vigente del comercio. No se configura una política distinta por sucursal.
- `current_unit_cost` representa el costo de referencia vigente según método; con stock negativo, el promedio válido anterior se conserva como costo provisional y no se promedia con una cantidad negativa como si fuera stock positivo.

## 17. Eventos de costo — `product_cost_events`

**Ámbito:** H/B. Libro append-only de impactos de valuación.

Campos:
- `id UUID PK`, `business_id UUID NOT NULL`, `branch_id UUID NOT NULL`, `product_id UUID NOT NULL`.
- `event_type TEXT NOT NULL`: `purchase_receipt`, `sale_issue`, `adjustment`, `transfer_in`, `transfer_out`, `negative_stock_provisional`, `negative_stock_regularization`, `customer_return`, `supplier_return`, `reversal`, `policy_transition`.
- `quantity_delta NUMERIC(24,9) NOT NULL`; `unit_cost NUMERIC(20,6) NULL`; `value_delta NUMERIC(24,6) NOT NULL`.
- `purchase_receipt_item_id UUID NULL`, `sale_item_id UUID NULL`, `sale_reversal_item_id UUID NULL`, `sale_return_receipt_id UUID NULL`, `purchase_return_item_id UUID NULL`, `inventory_adjustment_item_id UUID NULL`, `stock_transfer_dispatch_item_id UUID NULL`, `stock_transfer_receipt_item_id UUID NULL`, `negative_stock_cost_regularization_item_id UUID NULL`, `costing_policy_history_id UUID NULL`.
- `inventory_movement_id UUID NULL`: movimiento físico correlacionado cuando el evento afecta stock.
- `idempotency_key TEXT NOT NULL`; `sequence_number BIGINT NOT NULL`; `occurred_at TIMESTAMPTZ NOT NULL`; `recorded_at TIMESTAMPTZ NOT NULL`.
- `created_by_membership_id UUID NULL`; `reason TEXT NULL`; `reversal_of_event_id UUID NULL`.

Restricciones:
- UNIQUE `(business_id,id)`; UNIQUE `(business_id,idempotency_key)`; UNIQUE `(business_id,branch_id,product_id,sequence_number)`; UNIQUE `(business_id,branch_id,product_id,id)` como clave candidata para referencias tenant/sucursal/producto-safe.
- FK compuestas a sucursal, producto y membresía; FK tipadas a la fuente compatible con `event_type`; FK a `inventory_movement_id` por comercio/sucursal/producto; FK autorreferente tenant-safe para reverso. Para `event_type='reversal'` por cancelación de venta, exigir además `sale_reversal_item_id` y `reversal_of_event_id` del evento original del mismo producto/sucursal/venta.
- CHECK `event_type`, fuente tipada exclusiva y reglas de signo validadas por tipo. No se admite `source_type/source_id/source_line_id` polimórfico.
- No UPDATE/DELETE de eventos confirmados; corrección por evento compensatorio.
- El servicio de dominio aplica evento, actualiza proyección y saldo de inventario dentro de una transacción idempotente.
Para fuentes de recepción/devolución, la FK tipada al detalle no prueba por sí sola sucursal y producto cuando estos se derivan de la cabecera. Antes del DDL se debe especificar la FK exacta disponible y el constraint trigger diferible (o redundancia controlada con claves candidatas) que compara tenant, sucursal, producto, cantidad y unidad con la fuente. La auditoría `AUDITORIA_CLAVES_CANDIDATAS_FK_E_INDICES_COMPRAS_2026-12-18.md` registra esta brecha y exige inventario de índices del lado hijo. La matriz inicial por FK y tabla hija está en `MATRIZ_INDICES_SOPORTE_FK_COMPRAS_INVENTARIO_COSTOS_FONDOS_2026-12-18.md`; su cotejo físico y EXPLAIN siguen pendientes.
- Un evento de costo no sustituye el movimiento de inventario; ambos comparten la fuente tipada y se confirman atómicamente. La FK está en el evento de costo hacia el movimiento; el movimiento no guarda FK inversa al evento.

- Mapeo de fuente: `purchase_receipt` → `purchase_receipt_item_id`; `sale_issue/negative_stock_provisional` → `sale_item_id`; `customer_return` → `sale_return_receipt_id`; `supplier_return` → `purchase_return_item_id`; `adjustment` → `inventory_adjustment_item_id`; `transfer_out/in` → detalle de despacho/recepción; `negative_stock_regularization` → `negative_stock_cost_regularization_item_id`; `policy_transition` → `costing_policy_history_id`; `reversal` → `reversal_of_event_id` y, cuando proviene de cancelación de venta, `sale_reversal_item_id` como fuente tipada adicional. CHECK exige la combinación exacta de referencias correspondiente.

## 18. Capas de costo provisional por stock negativo — `negative_stock_cost_layers`

**Ámbito:** H/B. Conserva la porción de salidas que quedó temporalmente valuada con costo provisional por falta de existencia.

Campos:
- `id UUID PK`, `business_id UUID NOT NULL`, `branch_id UUID NOT NULL`, `product_id UUID NOT NULL`.
- `source_cost_event_id UUID NOT NULL`: evento de salida/provisional que originó el saldo.
- `source_movement_id UUID NOT NULL`: movimiento de inventario de origen.
- `original_quantity NUMERIC(24,9) NOT NULL`.
- `provisional_unit_cost NUMERIC(20,6) NOT NULL`; `original_provisional_value NUMERIC(24,6) NOT NULL`.
- `created_at TIMESTAMPTZ NOT NULL`. El saldo remanente se deriva de la cantidad original menos los ítems de regularización confirmados; la capa de origen no se modifica.

Restricciones:
- FK tenant-safe a sucursal/producto/evento; referencia al movimiento de inventario del dominio de inventario.
- CHECK `original_quantity > 0` y valores no negativos.
- Índice por comercio/sucursal/producto y fecha de creación.
- La capa de origen es inmutable; la cantidad consumida se obtiene de la suma de `quantity_regularized` en detalles confirmados. El servicio bloquea la capa y verifica que la suma no supere la cantidad original.
- La asignación de recepciones a capas sigue orden determinista (FIFO por secuencia/fecha del evento), salvo que una regla contable aprobada defina otro criterio. No se permite selección arbitraria del cliente.

## 19. Regularizaciones — `negative_stock_cost_regularizations` y `negative_stock_cost_regularization_items`

**Cabecera — ámbito H/B:**
- `id UUID PK`, `business_id UUID NOT NULL`, `branch_id UUID NOT NULL`, `product_id UUID NOT NULL`.
- `purchase_receipt_item_id UUID NULL`, `stock_transfer_receipt_item_id UUID NULL`. CHECK exige exactamente una fuente tipada; ambas deben corresponder a la sucursal/producto regularizados.
- `received_quantity NUMERIC(24,9) NOT NULL`, `quantity_applied_to_negative NUMERIC(24,9) NOT NULL`, `quantity_entering_positive_stock NUMERIC(24,9) NOT NULL`.
- `receipt_unit_cost NUMERIC(20,6) NOT NULL`, `total_cost_difference NUMERIC(24,6) NOT NULL`.
- `idempotency_key TEXT NOT NULL`, `created_at TIMESTAMPTZ NOT NULL`, `created_by_membership_id UUID NULL`.

**Detalle — ámbito H/B:**
- `id UUID PK`, `business_id UUID NOT NULL`, `regularization_id UUID NOT NULL`, `negative_stock_cost_layer_id UUID NOT NULL`.
- `quantity_regularized NUMERIC(24,9) NOT NULL`, `provisional_unit_cost NUMERIC(20,6) NOT NULL`, `receipt_unit_cost NUMERIC(20,6) NOT NULL`, `cost_difference NUMERIC(24,6) NOT NULL`, `created_at TIMESTAMPTZ NOT NULL`.

Restricciones:
- FK compuestas a sucursal/producto, una de las recepciones fuente tipadas, capa y cabecera. No se admite `receipt_source_type/receipt_source_id/receipt_source_line_id` polimórfico.
- UNIQUE `(business_id,idempotency_key)` en cabecera; UNIQUE por regularización/capa en detalle, o índice único según la granularidad aprobada.
- CHECK cantidades positivas y `received_quantity = quantity_applied_to_negative + quantity_entering_positive_stock` dentro de tolerancia decimal definida.
- La suma regularizada por capa nunca supera `original_quantity`; se calcula contra los detalles confirmados y se valida bloqueando la capa y la recepción en la transacción.
- La regularización registra diferencia entre costo real de recepción y costo provisional atribuido a las salidas previas. No reescribe ventas ni movimientos históricos; crea ajuste compensatorio de valuación.
- El excedente de recepción ingresa al stock positivo y participa del nuevo promedio ponderado. La parte que cubre negativo liquida la capa provisional; el servicio concilia cantidades, valores y nuevo estado.
- Reintentos no duplican regularizaciones ni ajustes.

## 20. Resolución del precio efectivo y snapshots

1. Determinar la lista y versión vigentes para la fecha/operación según la política comercial del comercio.
2. Buscar excepción publicada de sucursal para producto/presentación.
3. Si existe, usarla; de lo contrario, usar el precio general de la misma versión.
4. Validar producto y presentación activos y habilitados en la sucursal.
5. Guardar en cada venta: ID de producto/presentación, SKU/código y nombre snapshot, unidad, cantidad original, factor a unidad base, precio unitario aplicado, moneda, lista/versión, alcance (general/sucursal), descuento, impuestos informativos y total redondeado.
6. En ventas offline, usar la última versión sincronizada y registrar su ID y momento de sincronización. El servidor no repricia silenciosamente al sincronizar.
7. Una excepción de sucursal nunca cambia el precio general ni otras sucursales.

## 21. RLS y privilegios por entidad

| Entidad | Ámbito | Perfil |
|---|---|---|
| `unit_definitions` | G | Lectura del catálogo activo; escritura solo por plataforma/migración; no contiene datos tenant |
| `categories` | T | RLS tenant + membresía activa; escritura con permiso de catálogo; baja lógica |
| `units_of_measure` | T | RLS tenant + membresía activa; escritura con permiso de configuración/catálogo |
| `unit_conversions` | T | RLS tenant + permiso de unidades; conversiones solo dentro del comercio |
| `products` | T | RLS tenant + permiso de catálogo; cambios de unidad base controlados y auditados |
| `product_branch_settings` | B | Tenant + sucursal autorizada; cambios con permiso de catálogo/stock |
| `product_presentations` | T | RLS tenant + permiso de catálogo/precios; presentaciones usadas históricamente se desactivan, no se reescriben |
| `price_lists`, `price_list_versions`, `product_prices` | T/H | RLS tenant; publicación con permiso especial; versiones publicadas inmutables |
| `branch_product_prices` | B | Tenant + sucursal autorizada; excepción solo con permiso de precios por sucursal |
| `price_history` | H/T | Lectura con permiso de historial/auditoría; INSERT por servicio de publicación; UPDATE/DELETE denegados |
| `branch_price_history` | H/B | Lectura con permiso y alcance de sucursal; INSERT por servicio; UPDATE/DELETE denegados |
| `costing_policies` | T | Lectura administrativa; cambio solo con permiso especial y aprobación; una política vigente |
| `costing_policy_history` | H/T | Lectura con permiso de auditoría/costos; INSERT por transición; UPDATE/DELETE denegados |
| `product_branch_cost_state` | B | Lectura con permiso de costos/stock; escritura solo por servicio transaccional |
| `product_cost_events` | H/B | Lectura sensible con permiso; INSERT por operación de dominio; UPDATE/DELETE denegados |
| `negative_stock_cost_layers` | H/B | Solo servicio de costeo y lectura autorizada; consumo transaccional FIFO; sin borrado |
| `negative_stock_cost_regularizations`, `negative_stock_cost_regularization_items` | H/B | Lectura con permiso de costos/auditoría; INSERT por servicio de recepción/costeo; UPDATE/DELETE denegados |

Reglas transversales:
- Tablas T: RLS habilitado y forzado; `business_id` debe coincidir con el tenant confiable de la transacción.
- Tablas B: tenant y sucursal deben coincidir con el contexto autorizado; informes consolidados aplican filtro de sucursales permitidas.
- Tablas H: no se admiten UPDATE/DELETE desde runtime; corrección por eventos compensatorios.
- `unit_definitions` es global y no debe recibir `business_id` artificial ni política tenant.
- Runtime sin `SUPERUSER`, `BYPASSRLS` ni ownership de tablas. Migraciones y servicios de plataforma con credenciales separadas.
- La API valida además permiso atómico, estado de suscripción y reglas de negocio. RLS no reemplaza autorización ni validación de sucursal.

## 22. Transacciones e invariantes

- Alta/edición de producto: validar categoría/unidad/presentación; cambios que afecten operaciones históricas crean nueva presentación o baja lógica.
- Publicación de lista: bloquear lista, validar versión y precios, cerrar vigencia anterior, publicar versión, escribir historial y notificar/sincronizar; todo o nada.
- Precio excepcional: validar sucursal, producto, presentación y versión; nunca modificar el precio general.
- Cambio de política de costo: requerir autorización, bloquear estado de política, registrar transición y aplicar estrategia de cambio sin reescribir historia.
- Recepción que afecta stock/costo: inventario, evento de costo, estado proyectado y regularización de stock negativo deben confirmarse atómicamente.
- Cada operación sensible lleva clave de idempotencia; reintentar no duplica eventos, precios ni ajustes.
- Secuencia de costo por producto/sucursal debe serializarse o bloquear la fila de estado para impedir proyecciones divergentes ante recepciones/ventas concurrentes.

## 23. Pruebas de aceptación mínimas

1. Un usuario de un comercio no puede leer ni modificar categorías, productos, precios o costos de otro.
2. Dos sucursales comparten el mismo producto, pero mantienen configuración operativa y costo independientes.
3. Un precio excepcional de sucursal no altera el precio general ni el de otra sucursal.
4. La resolución de precio prioriza excepción vigente y luego precio general.
5. Una nueva versión de lista conserva la versión anterior y permite identificar productos modificados.
6. Una venta conserva snapshots de producto, presentación, precio, versión, moneda y factor aunque el catálogo cambie.
7. No se aceptan conversiones entre dimensiones incompatibles ni factores no positivos.
8. Un producto no se vende en una sucursal donde esté deshabilitado, salvo operación autorizada que quede auditada.
9. Los mínimos de stock generan advertencias y no bloquean automáticamente la venta; el bloqueo de stock negativo depende de la configuración comercial.
10. La política de costeo es única por comercio y no puede divergir entre sucursales.
11. Con stock negativo y promedio ponderado, las salidas usan último promedio válido provisional; la recepción cubre primero el negativo y regulariza diferencia sin reescribir ventas.
12. El excedente de recepción se incorpora al stock positivo y al nuevo promedio ponderado.
13. La misma recepción reintentada no duplica stock, costo ni regularización.
14. Las proyecciones de costo se concilian con eventos y movimientos; una reconstrucción reproduce el mismo estado.
15. Las versiones publicadas, snapshots y eventos históricos no se pueden modificar desde runtime.

## 24. Pendientes antes del DDL definitivo

- Confirmar nomenclatura final de unidad canónica y catálogo de unidades inicial.
- Definir reglas de recargo por presentación, fórmula de precio sugerido, ámbito de porcentajes y redondeo del precio sugerido. Hasta entonces, el sugerido es un cálculo derivado y nunca reemplaza un precio manual/publicado.
- Definir si se permitirán varias listas comerciales simultáneas además de la lista principal; la estructura admite varias, pero la política de selección debe aprobarse.
- Completar la FK de `products.image_file_id` cuando el diccionario de archivos cierre la clave candidata tenant-safe y la relación de propietario.
- Formalizar la FK de `currency_code` de precios e historial al catálogo global y la validación contra moneda funcional de `business_settings` en publicación.
- Definir la moneda snapshot de los eventos/capas de costo para preservar interpretación histórica ante un eventual cambio de moneda funcional; no asumir que el valor numérico por sí solo identifica su unidad monetaria.
- Definir precisión final por dimensión/unidad y tolerancias de conversión.
- Definir procedimiento determinista de transición entre último costo y promedio ponderado, incluyendo stock negativo existente.
- Cerrar las FK tipadas a detalles de inventario/recepción conforme a `REVISION_FISICA_RELACIONAL_COSTOS_Y_STOCK_NEGATIVO.md`; quedan pendientes constraints agregadas y pruebas.
- Convertir esta especificación a DDL, índices, triggers/procedimientos estrictamente necesarios, políticas RLS y pruebas automatizadas.
- Revisar con contabilidad el tratamiento de ajustes de valuación por regularización de stock negativo antes de producción.

**Estado real:** diseño físico documental. No existen todavía estas tablas ni servicios implementados en NaturalGestion.


**Contrato físico de ventas:** [DICCIONARIO_FISICO_VENTAS_CLIENTES_COBROS.md](DICCIONARIO_FISICO_VENTAS_CLIENTES_COBROS.md) define los snapshots de precio, costo, presentación, descuentos e impuestos de cada renglón vendido. Los cambios posteriores del catálogo/listas no reescriben esos snapshots.


## 22. Aprobación de cambios sensibles de costo

Los `product_cost_events` ya conservan creador, motivo, fuente tipada, idempotencia y reversión. Para eventos de cambio sensible que activen segregación, incorporar aprobador/fecha y evidencia de versión/regla/hash/vencimiento/consumo conforme a [COTEJO_FISICO_CAMPOS_APROBACION_POR_DOMINIO.md](COTEJO_FISICO_CAMPOS_APROBACION_POR_DOMINIO.md). Los eventos automáticos de compra, venta y transferencia no requieren una segunda aprobación por el mero hecho de generar un evento de costo; heredan la autorización del documento fuente cuando corresponda.


### 17.1 Integración con cancelación integral de venta

Cada renglón inventariable de `sale_reversal_items` produce como máximo un `product_cost_events` de `event_type='reversal'`, con FK `sale_reversal_item_id` y `reversal_of_event_id` al evento `sale_issue` original. El evento referencia mediante `inventory_movement_id` al movimiento positivo `sale_reversal` recién confirmado. Cantidad y valor compensan los snapshots del evento original, sin recalcular el costo histórico. La FK fuente es tenant/sucursal/producto-safe; índice UNIQUE parcial por `sale_reversal_item_id` impide duplicar el impacto. Renglones no inventariables no crean evento de costo. La actualización de proyección, evento y movimiento es atómica.


### 17.2 Claves candidatas para reversión de costo

`product_cost_events` declara UNIQUE `(business_id,branch_id,product_id,id)` para que `sale_reversal_items.original_cost_event_id` y `reversal_of_event_id` validen el mismo comercio, sucursal y producto. `sale_reversal_items` conserva la clave `(business_id,branch_id,id,product_id)`. La FK del evento compensatorio a `sale_reversal_items` y la FK autorreferente al evento original se verifican conjuntamente; el evento original debe ser el `sale_issue` generado por el mismo `original_sale_item_id`. UNIQUE parcial por `(business_id,sale_reversal_item_id)` impide duplicar el efecto de costo.



### 17.3 Integración de eventos de costo con recepciones y devoluciones — 18/12/2026

La decisión completa se documenta en [CIERRE_CADENA_RECEPCIONES_DEVOLUCIONES_INVENTARIO_COSTOS_2026-12-18.md](CIERRE_CADENA_RECEPCIONES_DEVOLUCIONES_INVENTARIO_COSTOS_2026-12-18.md) y reemplaza la nota de §17 que dejaba abierta la elección de FK/trigger o redundancia.

- product_cost_events mantiene FK fuente tipada al mismo detalle que originó el movimiento y FK compuesta (business_id,branch_id,product_id,inventory_movement_id) al movimiento físico. No se agrega FK inversa desde movimiento a evento.
- Se agregan claves candidatas UNIQUE (business_id,id) a purchase_receipt_items y purchase_return_items para que ambas FK fuente sean tenant-safe y construibles.
- Constraint trigger diferible compara sucursal de cabecera, producto, unidad base, cantidad y signo entre detalle, movimiento y evento; exige que el evento apunte al movimiento de esa misma fuente.
- Para recepción, el evento usa cantidad positiva igual a la aceptada y el costo snapshot de recepción. Para devolución, usa cantidad negativa igual a la despachada y el snapshot de costo de origen; la política de valuación de devoluciones sigue pendiente de aprobación.
- Un detalle físico de recepción/devolución de producto tracks_stock=true requiere movimiento y evento correlacionados; no se admite evento sin movimiento ni duplicación por fuente. Para tracks_stock=false, el costo snapshot de adquisición no genera evento de valuación de inventario ni actualiza product_branch_cost_state. Todo efecto inventariable se confirma junto con sus proyecciones.

La definición es documental; no hay FK/triggers desplegados. La validación de las tuplas y pruebas PostgreSQL sigue bloqueando M06.



### 17.4 Tuplas FK e índices exactos de eventos de costo — 18/12/2026

El manifiesto completo está en [MANIFIESTO_FK_INDICES_CADENA_RECEPCIONES_DEVOLUCIONES_INVENTARIO_COSTOS_2026-12-18.md](MANIFIESTO_FK_INDICES_CADENA_RECEPCIONES_DEVOLUCIONES_INVENTARIO_COSTOS_2026-12-18.md). Las FK fuente son (business_id,purchase_receipt_item_id) → purchase_receipt_items(business_id,id) y (business_id,purchase_return_item_id) → purchase_return_items(business_id,id). La FK al movimiento es (business_id,branch_id,product_id,inventory_movement_id) → inventory_movements(business_id,branch_id,product_id,id).

Índices UNIQUE parciales hijos por fuente: (business_id,purchase_receipt_item_id) WHERE purchase_receipt_item_id IS NOT NULL y (business_id,purchase_return_item_id) WHERE purchase_return_item_id IS NOT NULL. Para FK al movimiento se usa un índice no único (business_id,branch_id,product_id,inventory_movement_id) WHERE inventory_movement_id IS NOT NULL: no se impone unicidad global no documentada entre todos los tipos de eventos y movimientos.

**Aclaración de unidad:** product_cost_events no tiene base_unit_id. No se agrega esa columna. La unidad del evento es implícitamente products.base_unit_id; el trigger compara products.base_unit_id, el base_unit_id del detalle fuente y el base_unit_id del movimiento. La FK al producto conserva el tenant.

### 17.5 Elegibilidad de productos y lock de proyección en la cadena de compras — 18/12/2026

product_branch_cost_state se bloquea por su PK exacta (business_id,branch_id,product_id), después de bloquear inventory_balances con la misma tupla. La fila products se bloquea antes para impedir cambios concurrentes de base_unit_id o tracks_stock durante la confirmación.

Para products.tracks_stock=false, una recepción conserva el unit_cost_base_snapshot del detalle, pero no crea product_cost_events ni actualiza product_branch_cost_state: esta proyección representa valuación de inventario, no el costo general de toda adquisición. El reconocimiento como gasto/costo no inventariable se resuelve por el dominio financiero/de gastos y sus reglas propias. En v1 no se admite devolución física de stock para estos productos.

La política monetaria de valuación de devoluciones de productos inventariables sigue pendiente: el trigger verifica vínculo, signo y cantidad, mientras que el método de costeo vigente y el snapshot de origen deben aplicarse según una decisión separada.


## 21. Tuplas fuente exactas de producción, regularización y política — 18/12/2026

Esta sección complementa y prevalece sobre las notas generales de §17–§19 que remitían a una definición futura de tuplas para algunas fuentes.

### 21.1 Fuentes de producción

`product_cost_events` incorpora las columnas nullable `production_consumption_id UUID` y `production_output_id UUID`. Se incorporan también `production_consumption` y `production_output` al catálogo cerrado de `event_type`.

- `production_consumption` exige exclusivamente `production_consumption_id` y FK `(business_id,branch_id,product_id,production_consumption_id)` → `production_consumptions(business_id,branch_id,product_id,id)`.
- `production_output` exige exclusivamente `production_output_id` y FK `(business_id,branch_id,product_id,production_output_id)` → `production_outputs(business_id,branch_id,product_id,id)`.
- Índices hijos UNIQUE parciales sobre cada tupla completa, con su columna fuente `IS NOT NULL`. Una fuente de producción origina como máximo un evento de costo del tipo correspondiente.
- El evento de consumo es negativo; el evento de salida capitaliza únicamente `quantity_usable_base`. La validación diferible coteja sucursal, producto, orden, receta/unidad base, cantidad y movimiento correlacionado. No se agrega FK inversa en los detalles.

### 21.2 Regularización de stock negativo

La FK y la clave candidata del detalle quedan fijadas en [REVISION_FISICA_RELACIONAL_COSTOS_Y_STOCK_NEGATIVO.md](REVISION_FISICA_RELACIONAL_COSTOS_Y_STOCK_NEGATIVO.md) §9.1: FK tenant-safe `(business_id,negative_stock_cost_regularization_item_id)` a `negative_stock_cost_regularization_items(business_id,id)`, UNIQUE parcial en el ledger y validación diferible que recorre detalle → cabecera → capa/recepción para comprobar tenant/sucursal/producto/cantidad. No se duplican sucursal ni producto en el detalle.

### 21.3 Transición de política

`costing_policy_history` declara UNIQUE `(business_id,id)`; `product_cost_events` usa FK `(business_id,costing_policy_history_id)` y un índice hijo no único `(business_id,costing_policy_history_id,branch_id,product_id)` parcial por no NULL. La transición tiene alcance comercio y puede originar eventos para múltiples pares producto/sucursal; la correspondencia del evento con el conjunto realmente afectado se valida en el servicio/trigger. No imponer unicidad por historial.

### 21.4 Reglas de fuentes de venta y devolución

Aplican las claves candidatas e índices de §32 del diccionario de ventas: `sale_items` con UNIQUE `(business_id,branch_id,product_id,id)`; `sale_return_receipts` con UNIQUE `(business_id,id)` y validación diferible de producto derivado, sucursal receptora, condición y cantidad. Los índices parciales por tipo de evento permiten un `sale_issue` y un `negative_stock_provisional` independientes para el mismo renglón, y un solo evento `customer_return` por recepción utilizable.

Las FK a detalles históricos y al historial de política usan `ON DELETE RESTRICT ON UPDATE RESTRICT`. Este contrato no es DDL ni implementación.

### 21.5 Índice de soporte de FK para renglones de venta

Como `sale_item_id` admite dos tipos de evento, los dos índices UNIQUE parciales por tipo no cubren por sí solos todas las filas que participan de la FK. Se agrega además un índice B-tree no único `(business_id,branch_id,product_id,sale_item_id) WHERE sale_item_id IS NOT NULL` para soportar la FK completa y las búsquedas/restricciones referenciales. Los UNIQUE parciales separados siguen imponiendo cardinalidad máxima uno por `sale_issue` y uno por `negative_stock_provisional`; no se reemplazan entre sí.


## 23. Matriz exhaustiva CHECK/XOR de `product_cost_events` — 18/12/2026

Esta sección sustituye el mapeo abreviado de fuentes de §17 y consolida las ampliaciones de §21. El conjunto cerrado de fuentes nullable es: `purchase_receipt_item_id`, `sale_item_id`, `sale_reversal_item_id`, `sale_return_receipt_id`, `purchase_return_item_id`, `inventory_adjustment_item_id`, `stock_transfer_dispatch_item_id`, `stock_transfer_receipt_item_id`, `negative_stock_cost_regularization_item_id`, `costing_policy_history_id`, `production_consumption_id`, `production_output_id` y `reversal_of_event_id`. `inventory_movement_id` es una correlación física separada, no una fuente alternativa.

### 23.1 Catálogo cerrado y tabla de verdad de fuentes

| `event_type` | Fuente obligatoria | Fuentes restantes |
|---|---|---|
| `purchase_receipt` | `purchase_receipt_item_id` | NULL |
| `sale_issue` | `sale_item_id` | NULL |
| `negative_stock_provisional` | `sale_item_id` | NULL |
| `adjustment` | `inventory_adjustment_item_id` | NULL |
| `transfer_in` | `stock_transfer_receipt_item_id` | NULL |
| `transfer_out` | `stock_transfer_dispatch_item_id` | NULL |
| `negative_stock_regularization` | `negative_stock_cost_regularization_item_id` | NULL |
| `customer_return` | `sale_return_receipt_id` | NULL |
| `supplier_return` | `purchase_return_item_id` | NULL |
| `policy_transition` | `costing_policy_history_id` | NULL |
| `production_consumption` | `production_consumption_id` | NULL |
| `production_output` | `production_output_id` | NULL |
| `reversal` | `reversal_of_event_id` y, solo si revierte una cancelación integral de venta, `sale_reversal_item_id` | NULL en todas las demás fuentes |

El dominio de `event_type` es exactamente el conjunto de trece valores de la tabla. Para cada tipo se exige la fuente obligatoria y NULL en todas las fuentes restantes. En `reversal`, `reversal_of_event_id` es obligatorio siempre; `sale_reversal_item_id` es obligatorio si y solo si el evento compensa una reversión de venta, y en ese caso debe apuntar al mismo renglón/cancelación que el evento original. Para una reversión no originada en cancelación de venta, `sale_reversal_item_id` debe ser NULL.

### 23.2 Correlación con `inventory_movement_id`

El movimiento no integra el XOR de fuentes, porque es el efecto físico correlacionado y no reemplaza al documento fuente.

| `event_type` | Regla de `inventory_movement_id` |
|---|---|
| `purchase_receipt`, `sale_issue`, `customer_return`, `supplier_return`, `transfer_in`, `transfer_out`, `production_consumption`, `production_output` | Obligatorio; mismo tenant/sucursal/producto y fuente física que el evento. |
| `negative_stock_provisional` | Obligatorio; referencia el mismo movimiento de venta que originó la porción provisional. |
| `negative_stock_regularization` | NULL; la recepción que liquida la capa conserva su propio evento/movimiento de recepción. El evento de regularización es un ajuste de valuación, no un segundo movimiento físico. |
| `policy_transition` | NULL; transición de política de alcance comercio, sin movimiento físico. |
| `adjustment` | Obligatorio si el ajuste cambia cantidad física; NULL solo para ajuste puramente valuatorio documentado por el servicio. |
| `reversal` | Obligatorio si el evento original tiene movimiento físico; NULL si el original fue puramente valuatorio. Si existe, debe referenciar el movimiento que compensa al original, mismo tenant/sucursal/producto. |

Para todo evento con movimiento, la FK compuesta es `(business_id,branch_id,product_id,inventory_movement_id)` → `inventory_movements(business_id,branch_id,product_id,id)`. El índice hijo es no único, ya que más de un evento de costo puede compartir un movimiento físico (por ejemplo, el evento de salida y el evento provisional asociado). El trigger diferible verifica que fuente, cantidad física y movimiento sean coherentes y que el movimiento tenga el tipo de dominio esperado.

### 23.3 Signos y cardinalidad de los eventos

- `purchase_receipt`, `customer_return`, `transfer_in` y `production_output`: `quantity_delta > 0`.
- `sale_issue`, `supplier_return`, `transfer_out` y `production_consumption`: `quantity_delta < 0` cuando el evento representa cantidad valuada; `sale_issue` registra solo la porción cubierta `C` y puede estar ausente si `C = 0`.
- `adjustment`: cantidad positiva o negativa cuando tiene efecto físico; si es ajuste exclusivamente valuatorio, `quantity_delta = 0`.
- `reversal`: `quantity_delta` es el opuesto de la cantidad del evento original (cero si el original es puramente valuatorio); compensaciones parciales se permiten y la suma de cantidades compensadas no puede superar el efecto original.
- `negative_stock_provisional`: representa únicamente la porción `P` de la salida que quedó descubierta por stock disponible; su cantidad es negativa. `sale_issue` representa la porción cubierta `C`; si ambos existen, `ABS(sale_issue.quantity_delta) + ABS(negative_stock_provisional.quantity_delta)` debe igualar la cantidad total vendida y ambos correlacionan con el mismo movimiento físico. No se duplica la cantidad entre eventos.
- `negative_stock_regularization`: la cantidad aplicada es positiva en el detalle de regularización, pero el evento es valuatorio y no representa una nueva entrada/salida física. Su `quantity_delta` debe quedar en cero; el ajuste monetario se conserva en `value_delta`.
- `policy_transition`: `quantity_delta = 0`; el cambio de método/estrategia no representa cantidad física.
- El evento `reversal` por cancelación de venta usa `sale_reversal_item_id` y `reversal_of_event_id` al `sale_issue` original, y correlaciona el movimiento `sale_reversal`. El costo histórico se compensa con snapshots, no se recalcula.

La cardinalidad máxima por fuente se fija mediante índices UNIQUE parciales, salvo `costing_policy_history_id`, que usa índice no único. Para `sale_item_id` se mantiene un índice de soporte no único que cubre todas las filas no nulas y dos índices UNIQUE parciales separados: uno para `event_type='sale_issue'` y otro para `event_type='negative_stock_provisional'`. Así ambos eventos pueden coexistir una vez cada uno por renglón.

### 23.4 Reglas monetarias y límites aún no cerrados

La propuesta algebraica de §5.1 de `AUDITORIA_INVARIANTES_CUANTITATIVOS_LEDGERS_COSTOS_2026-12-18.md` define candidatos para `purchase_receipt`, `sale_issue`, `negative_stock_provisional` y `negative_stock_regularization`, incluida la convención de signo de la regularización. Es una propuesta técnica pendiente de aprobación de moneda snapshot, redondeo, semántica de `value_delta` y costo congelado de venta; no constituye aún una ecuación contable aprobada ni un CHECK SQL. La valuación de devoluciones inventariables continúa pendiente.

Las ramas de exclusividad de fuentes y las condiciones de presencia/ausencia de `inventory_movement_id` quedan cerradas documentalmente. Los signos y ceros de §23.3 son el contrato de dominio propuesto, sujeto a revisar especialmente ajustes puramente valuatorios y reversos parciales al traducirlo a constraints/trigger. No se genera SQL ni se afirma que PostgreSQL lo haya validado.

## 25. Auditoría cuantitativa de eventos y regularizaciones — 18/12/2026

La auditoría de invariantes cuantitativos está en [AUDITORIA_INVARIANTES_CUANTITATIVOS_LEDGERS_COSTOS_2026-12-18.md](AUDITORIA_INVARIANTES_CUANTITATIVOS_LEDGERS_COSTOS_2026-12-18.md). Complementa §§17–19 y §23 sin sustituirlos.

Se explicita que el movimiento de inventario refleja toda la salida física, mientras `sale_issue` y `negative_stock_provisional` particionan la cantidad valuada entre la porción cubierta y la descubierta. Ambos eventos pueden compartir el mismo movimiento. La cantidad provisional se calcula contra la disponibilidad válida previa a la venta bajo lock, respetando el flujo de reservas. La regularización conserva `quantity_delta = 0`, mientras la recepción física conserva su único movimiento y evento.

Se formalizan las igualdades de cantidad de recepción (`quantity_applied_to_negative + quantity_entering_positive_stock = received_quantity`), consumo acumulado de capas y correlación fuente/movimiento/evento. Se incorpora como fórmula algebraica candidata de diferencia por capa `quantity_regularized × (receipt_unit_cost - provisional_unit_cost)`, pero no se aprueba aún su redondeo, moneda ni asignación definitiva a `value_delta`.

Permanecen bloqueadas la valuación de devoluciones inventariables, las ecuaciones monetarias por tipo, la reversión parcial monetaria, la transición entre métodos de costeo y la moneda snapshot de eventos/capas. No se autoriza DDL monetario por inferencia. M06 permanece bloqueado.

## 26. Auditoría monetaria de ajustes, transferencias y transición de costeo — 19/12/2026

La revisión [AUDITORIA_MONETARIA_AJUSTES_TRANSFERENCIAS_TRANSICION_COSTEO_2026-12-19.md](AUDITORIA_MONETARIA_AJUSTES_TRANSFERENCIAS_TRANSICION_COSTEO_2026-12-19.md) coteja la política `last_cost/weighted_average`, los snapshots de transferencia, los ajustes y las proyecciones por sucursal/producto.

Se confirma documentalmente que:
- el snapshot `origin_unit_cost_snapshot` se conserva desde despacho en recepciones parciales y no se reemplaza por el costo previo del destino;
- el valor de tránsito no tiene todavía subledger/proyección monetaria definida;
- el método es único por comercio, mientras el estado de costo es por sucursal/producto;
- no está definido el algoritmo de inicialización de la política destino ni el tratamiento de capas negativas abiertas;
- el `currency_code` de eventos/capas de costo o una referencia histórica inmutable de moneda sigue faltando.

Como candidatas algebraicas, y solo para escenarios simples sin diferencias ni stock negativo, se registran la transferencia de valor `-q × c_origen` en origen y `+q × c_origen` en destino, y la combinación ponderada `(V_destino + q × c_origen)/(Q_destino + q)`. Ninguna se considera aún regla monetaria aprobada. La transición entre métodos y la valuación de ajustes por motivo permanecen bloqueadas.

La revisión también resuelve una contradicción documental: la propuesta antigua de permitir que `transfer_in` regularice capas negativas no es una decisión aprobada. Se mantiene bloqueada hasta definir el algoritmo completo. No se genera DDL ni se habilita M06.


## 27. Auditoría monetaria de devoluciones y reversiones parciales — 19/12/2026

La auditoría [AUDITORIA_MONETARIA_DEVOLUCIONES_REVERSOS_PARCIALES_2026-12-19.md](AUDITORIA_MONETARIA_DEVOLUCIONES_REVERSOS_PARCIALES_2026-12-19.md) coteja customer_return, supplier_return y reversal con los documentos físicos fuente.

- El snapshot de costo de origen de devolución a proveedor es evidencia histórica, pero no determina por sí solo value_delta.
- El crédito comercial de devolución de cliente se calcula con snapshots de venta y no es costo de inventario. Solo una recepción física aceptada como utilizable genera entrada de stock.
- La valuación de customer_return queda abierta, incluyendo devoluciones recibidas en otra sucursal y ventas parcialmente cubiertas por stock negativo.
- Las reversiones parciales requieren prorrateo acumulado, residuo determinista y lock del evento original; no se aprueba todavía una fórmula monetaria.
- Moneda snapshot, escala, precisión y redondeo de eventos/capas siguen siendo bloqueantes.

No se cambia la estructura física ni se aprueba value_delta; M06 continúa bloqueado.


## 28. Auditoría de conciliación integral de ledgers — 19/12/2026

La auditoría [AUDITORIA_CONCILIACION_INTEGRAL_LEDGERS_INVENTARIO_COSTOS_2026-12-19.md](AUDITORIA_CONCILIACION_INTEGRAL_LEDGERS_INVENTARIO_COSTOS_2026-12-19.md) diferencia controles estructurales de eventos/proyecciones y conciliación monetaria aún no certificable.

- product_cost_events debe conciliar su secuencia y last_cost_event_id con product_branch_cost_state. Su secuencia es independiente de movement_sequence.
- Los eventos físicos se enlazan al movimiento correspondiente y a la misma fuente tipada. La venta es una cardinalidad especial: sale_issue y negative_stock_provisional pueden compartir un movimiento y sus cantidades absolutas suman la salida física.
- Las capas negativas se concilian en cantidad por original menos regularizaciones confirmadas, con FIFO y límite bajo lock. La reconciliación exacta de su valor permanece bloqueada por moneda/escala/redondeo y semántica de value_delta.
- No se puede reconstruir current_unit_cost ni certificar inventory_value_positive/provisional_negative_value hasta aprobar las ecuaciones por evento y la transición entre métodos.
- product_cost_events no declara correlation_id común; debe evaluarse si las fuentes tipadas y la referencia al movimiento bastan también para operaciones de costo sin movimiento.

No se agregan columnas ni se aprueban fórmulas monetarias. M06 permanece bloqueado.
