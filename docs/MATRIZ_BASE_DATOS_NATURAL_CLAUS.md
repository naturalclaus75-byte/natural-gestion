# Matriz de base de datos de referencia — Natural Claus

> Fuente: `NaturalClaus_Android_Proyecto(9).zip`, archivo `NaturalClaus/app/src/main/java/ar/com/naturalclaus/Database.kt`.
>
> Esta matriz describe el esquema SQLite que resulta de `onCreate()` más las migraciones hasta la versión 14. Es un relevamiento estático del código fuente, no una inspección de una base de datos real. No implica que NaturalGestion deba reproducir literalmente este diseño.

## Identificación de la fuente

- Aplicación de referencia: Natural Claus Android.
- Versión declarada en `app/build.gradle`: `versionName 0.20.7`, `versionCode 38`.
- Clase: `Database`.
- Archivo SQLite: `natural_claus.db`.
- Versión de esquema declarada en `SQLiteOpenHelper`: **14**.
- Motor: SQLite.
- Estrategia: creación inicial en `onCreate()` y actualización incremental en `onUpgrade(oldVersion, newVersion)`.

## Convenciones de lectura

- Los tipos indicados son las afinidades declaradas en SQLite: `INTEGER`, `REAL` y `TEXT`.
- `NULL permitido` significa que la columna no declara `NOT NULL`; cuando no se indica un valor por defecto, no se declara uno en el DDL relevado.
- `PK` identifica la clave primaria. `AUTOINCREMENT` se conserva cuando aparece en la definición.
- Las relaciones señaladas como lógicas se deducen de nombres y consultas del código. El DDL inspeccionado no declara restricciones `FOREIGN KEY`.
- No se encontraron declaraciones vigentes `CREATE INDEX` ni `CREATE UNIQUE INDEX` en este archivo. La migración del Club elimina explícitamente un índice llamado `idx_club_sale_kind`; no se debe asumir que exista otro índice secundario activo.
- Las claves primarias generan los índices internos correspondientes de SQLite; eso no equivale a índices secundarios diseñados para consultas.

## 1. Inventario de tablas y columnas

### 1.1 `products` — Productos

| Columna | Tipo | Nulo | Default | Clave / observación |
|---|---|---:|---|---|
| `id` | INTEGER | No | — | PK AUTOINCREMENT |
| `name` | TEXT | No | — | Nombre |
| `cost_kg` | REAL | No | 0 | Costo por kg |
| `price_kg` | REAL | No | 0 | Precio por kg |
| `stock_g` | INTEGER | No | 0 | Existencia en gramos |
| `surcharge` | REAL | Sí | — | Recargo particular |
| `image_uri` | TEXT | Sí | — | URI de imagen |
| `price_100g` | REAL | Sí | — | Precio manual de 100 g |
| `price_500g` | REAL | Sí | — | Agregado en migración 6 |
| `deleted` | INTEGER | No | 0 | Baja lógica; agregado en migración 7 |
| `hidden_flags` | INTEGER | No | 0 | Banderas de ocultamiento; migración 11 |
| `is_combo` | INTEGER | No | 0 | Indica producto combo; migración 11 |

Relaciones lógicas: `movements.product_id`, `combo_items.combo_id` y `combo_items.component_id` apuntan a productos. El código usa gramos como unidad de stock.

### 1.2 `movements` — Movimientos de inventario y renglones comerciales

| Columna | Tipo | Nulo | Default | Clave / observación |
|---|---|---:|---|---|
| `id` | INTEGER | No | — | PK AUTOINCREMENT |
| `kind` | TEXT | No | — | Tipo de movimiento |
| `product_id` | INTEGER | No | — | Referencia lógica a producto |
| `grams` | INTEGER | No | — | Cantidad en gramos |
| `unit_price` | REAL | No | — | Precio unitario |
| `total` | REAL | No | — | Importe del renglón |
| `created_at` | TEXT | No | CURRENT_TIMESTAMP | Fecha/hora |
| `client_id` | INTEGER | Sí | — | Referencia lógica a cliente |
| `supplier_id` | INTEGER | Sí | — | Referencia lógica a proveedor |
| `combo_id` | INTEGER | Sí | — | Referencia lógica a combo; agregado en migración 14 |
| `purchase_id` | INTEGER | Sí | — | Cabecera de compra; agregado en migración 5 |
| `sale_id` | INTEGER | Sí | — | Cabecera de venta; agregado en migración 8 |

La tabla funciona como registro de movimientos y como detalle de ventas/compras. No hay una tabla independiente de ítems de compra o venta en este esquema.

### 1.3 `settings` — Configuración clave/valor

| Columna | Tipo | Nulo | Default | Clave / observación |
|---|---|---:|---|---|
| `key` | TEXT | No | — | PK |
| `value` | TEXT | No | — | Valor almacenado como texto |

Contiene configuraciones generales y del Club. Entre las claves insertadas por el esquema: `surcharge_default`, `club_enabled`, `club_points_per_amount`, `club_amount_per_point`, `club_redeem_limit_percent`, `club_silver_threshold`, `club_gold_threshold` y `club_expiry_months`.

### 1.4 `clients` — Clientes

| Columna | Tipo | Nulo | Default | Clave / observación |
|---|---|---:|---|---|
| `id` | INTEGER | No | — | PK AUTOINCREMENT |
| `name` | TEXT | No | — | Nombre |
| `phone` | TEXT | No | '' | Teléfono |
| `address` | TEXT | No | '' | Dirección |
| `deleted` | INTEGER | No | 0 | Baja lógica; migración 10 |

### 1.5 `suppliers` — Proveedores

| Columna | Tipo | Nulo | Default | Clave / observación |
|---|---|---:|---|---|
| `id` | INTEGER | No | — | PK AUTOINCREMENT |
| `name` | TEXT | No | — | Nombre |
| `phone` | TEXT | No | '' | Teléfono |
| `address` | TEXT | No | '' | Dirección |

### 1.6 `expenses` — Gastos

| Columna | Tipo | Nulo | Default | Clave / observación |
|---|---|---:|---|---|
| `id` | INTEGER | No | — | PK AUTOINCREMENT |
| `concept` | TEXT | No | — | Concepto |
| `date` | TEXT | No | — | Fecha |
| `amount` | REAL | No | — | Importe |
| `purchase_id` | INTEGER | Sí | — | Vinculación lógica a compra; migración 5 |

### 1.7 `purchases` — Cabeceras de compra

| Columna | Tipo | Nulo | Default | Clave / observación |
|---|---|---:|---|---|
| `id` | INTEGER | No | — | PK AUTOINCREMENT |
| `supplier_id` | INTEGER | Sí | — | Referencia lógica a proveedor |
| `invoice` | TEXT | No | '' | Número de comprobante |
| `date` | TEXT | No | — | Fecha |
| `total` | REAL | No | 0 | Total |

Los renglones se vinculan desde `movements.purchase_id`.

### 1.8 `sales` — Cabeceras de venta

| Columna | Tipo | Nulo | Default | Clave / observación |
|---|---|---:|---|---|
| `id` | INTEGER | No | — | PK AUTOINCREMENT |
| `client_id` | INTEGER | Sí | — | Referencia lógica a cliente |
| `payment_method` | TEXT | No | '' | Medio de pago |
| `paid` | INTEGER | No | 1 | Estado de cobro (booleano almacenado como entero) |
| `created_at` | TEXT | No | CURRENT_TIMESTAMP | Fecha/hora de creación |
| `paid_at` | TEXT | Sí | — | Fecha/hora de cobro |
| `gift` | INTEGER | No | 0 | Marca de obsequio (booleano como entero); migración 9 |

Los renglones se vinculan desde `movements.sale_id`. Las ventas históricas migradas desde la versión anterior se agrupan por cliente y fecha/hora, y se consideran cobradas.

### 1.9 `combo_items` — Componentes de combos

| Columna | Tipo | Nulo | Default | Clave / observación |
|---|---|---:|---|---|
| `combo_id` | INTEGER | No | — | Parte de PK compuesta; referencia lógica a producto combo |
| `component_id` | INTEGER | No | — | Parte de PK compuesta; referencia lógica a producto componente |
| `grams` | INTEGER | No | — | Cantidad del componente en gramos |

PK compuesta: `(combo_id, component_id)`.

### 1.10 `price_history` — Historial de listas de precios

| Columna | Tipo | Nulo | Default | Clave / observación |
|---|---|---:|---|---|
| `id` | INTEGER | No | — | PK AUTOINCREMENT |
| `created_at` | TEXT | No | CURRENT_TIMESTAMP | Fecha/hora |
| `data` | TEXT | No | — | Datos serializados como texto |

El esquema no especifica la estructura interna del contenido de `data`; debe relevarse el código que serializa y restaura el historial antes de diseñar su migración.

### 1.11 `club_members` — Socios del Club

| Columna | Tipo | Nulo | Default | Clave / observación |
|---|---|---:|---|---|
| `client_id` | INTEGER | No | — | PK; referencia lógica a cliente |
| `joined_at` | TEXT | No | CURRENT_TIMESTAMP | Alta |
| `active` | INTEGER | No | 1 | Estado activo (booleano como entero) |
| `phone_at_join` | TEXT | No | '' | Teléfono registrado al alta |

### 1.12 `club_movements` — Libro de movimientos de puntos

| Columna | Tipo | Nulo | Default | Clave / observación |
|---|---|---:|---|---|
| `id` | INTEGER | No | — | PK AUTOINCREMENT |
| `client_id` | INTEGER | No | — | Referencia lógica a cliente |
| `sale_id` | INTEGER | Sí | — | Referencia lógica a venta |
| `points` | REAL | No | — | Puntos acreditados/debitados |
| `kind` | TEXT | No | — | Tipo de movimiento |
| `reason` | TEXT | No | '' | Motivo |
| `created_at` | TEXT | No | CURRENT_TIMESTAMP | Fecha/hora |

El saldo se obtiene sumando `points`. El código utiliza movimientos compensatorios para reversos y vencimientos; para NaturalGestion conviene preservar el libro de movimientos y no recalcular/sobrescribir saldos históricos.

### 1.13 `club_rewards` — Recompensas

| Columna | Tipo | Nulo | Default | Clave / observación |
|---|---|---:|---|---|
| `id` | INTEGER | No | — | PK AUTOINCREMENT |
| `name` | TEXT | No | — | Nombre |
| `description` | TEXT | No | '' | Descripción |
| `points_cost` | REAL | No | — | Costo en puntos |
| `active` | INTEGER | No | 1 | Estado activo |

### 1.14 `club_promotions` — Promociones del Club

| Columna | Tipo | Nulo | Default | Clave / observación |
|---|---|---:|---|---|
| `id` | INTEGER | No | — | PK AUTOINCREMENT |
| `name` | TEXT | No | — | Nombre |
| `multiplier` | REAL | No | 2 | Multiplicador |
| `start_date` | TEXT | No | — | Inicio |
| `end_date` | TEXT | No | — | Fin |
| `active` | INTEGER | No | 1 | Estado activo |

### 1.15 `club_redemptions` — Canjes

| Columna | Tipo | Nulo | Default | Clave / observación |
|---|---|---:|---|---|
| `id` | INTEGER | No | — | PK AUTOINCREMENT |
| `client_id` | INTEGER | No | — | Referencia lógica a cliente |
| `reward_id` | INTEGER | No | — | Referencia lógica a recompensa |
| `points` | REAL | No | — | Puntos utilizados |
| `created_at` | TEXT | No | CURRENT_TIMESTAMP | Fecha/hora |

## 2. Relaciones lógicas relevadas

Las siguientes relaciones aparecen en consultas y operaciones, pero no están protegidas por restricciones FK en el DDL:

| Origen | Columna | Destino lógico | Observación |
|---|---|---|---|
| `movements` | `product_id` | `products.id` | Producto del movimiento |
| `movements` | `client_id` | `clients.id` | Cliente de la operación |
| `movements` | `supplier_id` | `suppliers.id` | Proveedor |
| `movements` | `purchase_id` | `purchases.id` | Cabecera de compra |
| `movements` | `sale_id` | `sales.id` | Cabecera de venta |
| `movements` | `combo_id` | `products.id` | Combo relacionado |
| `purchases` | `supplier_id` | `suppliers.id` | Proveedor de la compra |
| `expenses` | `purchase_id` | `purchases.id` | Gasto asociado a compra |
| `sales` | `client_id` | `clients.id` | Cliente de venta |
| `combo_items` | `combo_id` | `products.id` | Producto combo |
| `combo_items` | `component_id` | `products.id` | Producto componente |
| `club_members` | `client_id` | `clients.id` | Cliente socio |
| `club_movements` | `client_id` | `clients.id` | Titular de puntos |
| `club_movements` | `sale_id` | `sales.id` | Venta que origina/revierte puntos |
| `club_redemptions` | `client_id` | `clients.id` | Socio que canjea |
| `club_redemptions` | `reward_id` | `club_rewards.id` | Recompensa canjeada |

## 3. Historial de migraciones SQLite

El helper declara esquema 14. El código implementa las siguientes actualizaciones condicionales:

| Umbral | Cambios observados |
|---|---|
| `oldVersion < 2` | Crea `clients` si no existe, con nombre y teléfono. |
| `oldVersion < 3` | Agrega `products.image_uri`. |
| `oldVersion < 4` | Agrega `products.price_100g`, dirección de cliente, crea proveedores y gastos, y agrega `movements.supplier_id`. |
| `oldVersion < 5` | Agrega `expenses.purchase_id` y `movements.purchase_id`, crea `purchases` y migra movimientos `COMPRA` existentes a cabeceras de compra. |
| `oldVersion < 6` | Agrega `products.price_500g`. |
| `oldVersion < 7` | Agrega `products.deleted`. |
| `oldVersion < 8` | Crea `sales`, agrega `movements.sale_id` y agrupa ventas históricas por cliente y `created_at`; se consideran cobradas y sin medio de pago. |
| `oldVersion < 9` | Agrega `sales.gift`. |
| `oldVersion < 10` | Agrega `clients.deleted`. |
| `oldVersion < 11` | Agrega `products.hidden_flags` y `products.is_combo`; crea `combo_items`. |
| `oldVersion < 12` | Crea `price_history`; completa `price_500g` y `price_100g` faltantes usando los valores calculados en ese momento. |
| `oldVersion < 13` | Crea el esquema del Club y agrega configuraciones iniciales del programa. |
| `oldVersion < 14` | Agrega `movements.combo_id`. |

### Creación desde cero versus actualización

`onCreate()` crea directamente el esquema completo actual (incluida la columna `movements.combo_id` y las tablas del Club). `onUpgrade()` conserva la secuencia histórica para bases existentes. Para una migración de datos real se debe probar tanto una base nueva como copias representativas de bases antiguas; no basta con ejecutar el DDL final sobre una base existente.

## 4. Hallazgos técnicos y límites del relevamiento

1. **Sin claves foráneas declaradas:** el esquema depende de la lógica de la aplicación para mantener consistencia entre tablas. NaturalGestion deberá incorporar FK reales y definir reglas de borrado/restricción.
2. **Sin índices secundarios declarados en este archivo:** habrá que diseñar índices PostgreSQL según consultas, filtros por comercio/sucursal, fechas y claves de relación.
3. **Importes y cantidades:** SQLite usa `REAL` para dinero y algunos valores de puntos. En PostgreSQL se deberá evaluar `NUMERIC(p,s)` para importes y cantidades decimales, evitando errores de representación binaria.
4. **Fechas como texto:** los campos de fecha/hora son `TEXT`; el formato y zona horaria deben normalizarse al diseñar la API y la sincronización.
5. **Configuración sin tipado:** `settings.value` almacena texto; NaturalGestion necesita configuración tipada, ámbito de comercio/sucursal y validaciones.
6. **Detalle comercial mixto:** `movements` reúne inventario, renglones de compras y renglones de ventas. El modelo SaaS propuesto separa cabeceras y detalles para mejorar integridad, trazabilidad y reportes.
7. **Historial serializado:** `price_history.data` necesita un relevamiento adicional del formato y del código de lectura/escritura.
8. **Club:** puntos y canjes deben conservar trazabilidad; también se debe revisar la discrepancia entre el ajuste configurable `club_expiry_months` y la rutina de vencimiento observada que compara contra 12 meses fijos.
9. **Bajas lógicas:** productos y clientes tienen `deleted`; la política SaaS deberá definir retención, restauración y auditoría.
10. **Multisucursal no existe en el esquema de referencia:** las tablas SQLite no contienen `business_id` ni `branch_id`. Esas dimensiones deben incorporarse en NaturalGestion, no inferirse ni simularse durante la importación.

## 5. Mapeo preliminar hacia NaturalGestion

Este mapeo es conceptual y debe revisarse junto con el modelo SaaS. No es un script SQL ni una orden de migración.

| Natural Claus SQLite | Destino conceptual NaturalGestion | Transformación / decisión |
|---|---|---|
| `products` | `products`, `product_branch_settings`, `product_costs`, `product_prices` | Separar identidad común, stock/costo por sucursal y precios según política aprobada. |
| `movements` | `inventory_movements`, `purchase_items`, `sale_items` | Clasificar por `kind`; preservar IDs de origen para trazabilidad. |
| `settings` | `business_settings`, `branch_settings` | Tipar valores y determinar ámbito; no importar secretos o tokens. |
| `clients` | `clients` | Asociar a comercio; mantener identificador de origen durante migración. |
| `suppliers` | `suppliers` | Asociar a comercio. |
| `expenses` | `expenses` | Asociar a comercio y sucursal; preservar vínculo con compra. |
| `purchases` | `purchases`, `purchase_items`, `purchase_payments` | Cabecera y renglones separados; pagos requieren validar origen de datos. |
| `sales` | `sales`, `sale_items`, `sale_payments` | Separar detalle y pagos; preservar estado, fecha y marca de obsequio. |
| `combo_items` | `recipes`, `recipe_items` | Validar semántica de combo frente a receta/producción. |
| `price_history` | `price_lists`, `product_prices`, `price_history` | Decodificar primero el campo serializado `data`. |
| `club_members` | `loyalty_memberships` | Asociar al cliente y programa del comercio. |
| `club_movements` | `loyalty_point_ledger` | Migrar como libro inmutable con referencias a ventas. |
| `club_rewards` | `loyalty_rewards` | Asociar a programa. |
| `club_promotions` | `loyalty_promotions` | Asociar a programa y validar fechas/estado. |
| `club_redemptions` | `loyalty_redemptions` | Preservar socio, recompensa, puntos y fecha. |

### Requisitos adicionales al migrar a SaaS

- Incorporar `business_id` a todos los datos pertenecientes a un comercio.
- Incorporar `branch_id` a existencias, costos, movimientos, compras, ventas, cajas y gastos que sean propios de sucursal.
- Conservar catálogo y clientes compartidos dentro del comercio según las reglas operativas acordadas.
- Definir claves de idempotencia y referencias de origen para permitir reintentos de importación/sincronización sin duplicar operaciones.
- Aplicar autorización por comercio y sucursal en backend; nunca confiar únicamente en filtros del cliente Android.
- Diseñar el ledger de stock y puntos con reversos compensatorios y auditoría, evitando borrar movimientos financieros/de inventario.
- Excluir del relevamiento/migración archivos de firma, claves, tokens, secretos y configuraciones de despliegue de Natural Claus.

## 6. Pendientes para cerrar el relevamiento

- [ ] Inspeccionar las funciones de lectura/escritura de `price_history.data` y documentar su estructura exacta.
- [ ] Extraer los valores reales de `kind` de `movements` y `club_movements`, sin asumir que la lista visible en algunas consultas es exhaustiva.
- [ ] Completar reglas de borrado/anulación y efectos sobre stock, caja, ventas y puntos.
- [ ] Revisar formato y zona horaria de fechas almacenadas.
- [ ] Diseñar índices según consultas reales y volumen esperado.
- [ ] Definir estrategia de migración de identificadores y deduplicación.
- [ ] Validar mapeo y reglas de sucursal antes de diseñar migraciones PostgreSQL.

---
**Estado:** matriz estructural inicial completada desde el código de creación/migración SQLite. El relevamiento funcional profundo y la validación del modelo SaaS continúan pendientes.
