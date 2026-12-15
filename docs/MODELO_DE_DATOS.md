# Modelo de datos propuesto para NaturalGestion

**Estado:** borrador de diseño para revisión; no implementado.  
**Base de relevamiento:** ZIP de Natural Clau's Android 0.20.7, versionCode 38, SQLite versión 14.  
**Objetivo:** plataforma SaaS multiempresa, multiusuario, multisucursal y con operación Android offline-first.

## 1. Cómo leer este documento

Se distinguen tres clases de información:

- **[Fuente]**: dato o estructura observada en el proyecto Natural Clau's auditado.
- **[Propuesta]**: entidad, campo o regla recomendada para NaturalGestion; requiere validación antes de implementarse.
- **[Pendiente]**: definición que no puede cerrarse con la evidencia disponible o requiere decisión del negocio.

El modelo no es una copia uno a uno de SQLite. NaturalGestion tendrá identificadores globales, pertenencia explícita a comercios, trazabilidad, usuarios, sucursales y sincronización.

## 2. Decisiones estructurales propuestas

1. **PostgreSQL como base central.** Las relaciones y restricciones se aplicarán en la base y en la capa de servicio.
2. **Identificadores UUID.** Las entidades principales usarán UUID generado en cliente o servidor, para que Android pueda crear registros offline sin esperar un ID secuencial central.
3. **Aislamiento por comercio.** Toda entidad comercial tendrá business_id. La API obtendrá el comercio autorizado desde la sesión/membresía validada; no confiará en el identificador enviado por la app.
4. **Sucursal opcional por operación.** Las entidades que representan actividad física tendrán branch_id cuando corresponda. El comercio puede comenzar con una sucursal principal.
5. **Auditoría común.** Registrar creación, modificación, actor, origen y fechas. Las operaciones contabilizadas no se borrarán físicamente: se anularán mediante estados y movimientos compensatorios.
6. **Dinero y cantidades exactos.** Usar tipos decimales de precisión fija en PostgreSQL, nunca float/double para importes persistidos. Definir moneda por comercio y guardar el código ISO de moneda en documentos financieros.
7. **Sincronización por operaciones.** Cada comando offline tendrá UUID idempotente, dispositivo, usuario, comercio, fecha de creación y estado de sincronización.
8. **Archivos separados.** Imágenes y documentos se guardarán en almacenamiento de objetos privado; la base almacenará metadatos y claves, no rutas locales del teléfono.

## 3. Convenciones comunes

### 3.1 Columnas comunes

Para entidades comerciales:

| Campo | Tipo propuesto | Uso |
|---|---|---|
| id | UUID PK | Identificador estable, generado sin conexión |
| business_id | UUID FK | Comercio propietario; obligatorio |
| created_at | timestamptz | Fecha de creación del servidor o fecha aceptada de sincronización |
| created_by | UUID FK a usuarios, nullable en importaciones de sistema | Usuario que originó el registro |
| updated_at | timestamptz | Última modificación confirmada |
| updated_by | UUID FK, nullable | Último usuario que modificó |
| deleted_at | timestamptz nullable | Baja lógica para catálogos; no usar para borrar operaciones financieras |

Las operaciones además tendrán fecha/hora comercial, estado, referencia externa/idempotente y actor. Los timestamps del dispositivo se conservarán como dato de origen, pero el servidor registrará cuándo recibió y confirmó la operación.

### 3.2 Nombres y tipos

- Tablas y columnas en snake_case.
- Claves primarias UUID.
- Claves foráneas explícitas.
- Cantidades: numeric(18,3) como punto de partida; validar precisión para gramos, unidades y fraccionamiento.
- Dinero: numeric(19,4) como punto de partida; mostrar redondeo según moneda y configuración.
- Porcentajes y multiplicadores: numeric(9,4).
- Fechas de operación: timestamptz; fechas de vencimiento/periodos comerciales: date.
- Estados como valores controlados mediante CHECK o tablas de referencia; evitar texto libre para estados críticos.
- No usar nombres o teléfonos como claves.

## 4. Identidad, comercios y permisos

### 4.1 Entidades

#### users — usuarios globales

| Campo | Tipo propuesto | Descripción |
|---|---|---|
| id | UUID PK | Identidad global |
| email | citext / varchar único | Correo de acceso, sujeto a verificación |
| display_name | varchar | Nombre visible |
| phone | varchar nullable | Teléfono opcional |
| status | enum/check | invited, active, suspended |
| auth_provider_id | varchar nullable | Referencia al proveedor de autenticación; nunca guardar contraseña en texto |
| created_at, updated_at | timestamptz | Auditoría |

La contraseña y los factores de autenticación serán responsabilidad del proveedor de identidad, no de una columna propia.

#### businesses — comercios/tenants

| Campo | Tipo | Descripción |
|---|---|---|
| id | UUID PK | Comercio |
| legal_name | varchar | Razón social o titular |
| trade_name | varchar | Nombre comercial |
| slug | varchar único | Identificador legible |
| status | enum/check | trial, active, suspended, closed |
| default_currency | char(3) | Moneda principal, inicialmente ARS si se confirma |
| timezone | varchar | Zona horaria comercial |
| logo_file_id | UUID nullable | Logo en almacenamiento privado |
| created_at, updated_at | timestamptz | Auditoría |

#### business_memberships — pertenencia usuario-comercio

| Campo | Tipo | Descripción |
|---|---|---|
| id | UUID PK | Membresía |
| business_id | UUID FK | Comercio |
| user_id | UUID FK | Usuario |
| status | enum/check | invited, active, suspended |
| invited_by | UUID FK nullable | Usuario que invitó |
| joined_at | timestamptz nullable | Aceptación |
| unique | (business_id, user_id) | Una membresía por usuario y comercio |

Un usuario podrá tener varias membresías, y cada membresía tendrá roles propios.

#### roles, permissions, membership_roles, role_permissions

- roles: roles predefinidos y roles personalizados por comercio.
- permissions: catálogo de permisos técnicos, por ejemplo products.read, products.write, sales.create, sales.void, reports.read, users.manage.
- membership_roles: asigna uno o más roles a una membresía.
- role_permissions: permisos incluidos en cada rol.

**Roles iniciales propuestos:** propietario, administrador, vendedor, encargado de stock y consulta. Los permisos efectivos se calculan desde la membresía activa; el servidor los verifica en cada operación.

### 4.2 Sucursales

#### branches

Campos propuestos: id, business_id, name, code, address, phone, is_main, active y columnas de auditoría. Restricción única sugerida: (business_id, code).

Cada comercio tendrá una sucursal principal creada durante el alta. El inventario podrá manejarse por sucursal; no se asumirá un único stock global si el comercio opera en más de un local.

## 5. Configuración y personalización

#### business_settings

Una fila por comercio y clave, o configuración tipada por secciones. Propuesta inicial:

- Moneda, zona horaria y formato regional.
- Unidad base de inventario y precisión.
- Margen y recargo predeterminados.
- Política de stock negativo y umbral de stock mínimo.
- Preferencias de catálogo y lista de precios.
- Parámetros del Club de Beneficios.
- Datos visibles en comprobantes e informes.

Los valores sensibles (tokens, claves API, credenciales) no se guardarán aquí. Se almacenarán en un gestor de secretos.

#### business_branding

Nombre público, logo, colores opcionales, datos de contacto y textos de marca. El logo referenciará un archivo privado.

## 6. Catálogo, productos y precios

### 6.1 categories

Campos: id, business_id, parent_id nullable, name, sort_order, active y auditoría. Permite jerarquía opcional de categorías.

### 6.2 products

| Campo | Tipo propuesto | Descripción |
|---|---|---|
| id, business_id | UUID | Identidad y comercio |
| sku | varchar nullable | Código interno |
| barcode | varchar nullable | Código de barras |
| name | varchar | Nombre |
| description | text nullable | Descripción |
| category_id | UUID nullable | Categoría |
| base_unit_id | UUID FK | Unidad base de inventario |
| product_type | enum/check | simple, combo, service |
| cost_method | enum/check | weighted_average, last_purchase, manual |
| current_cost | numeric(19,4) | Costo vigente por unidad base |
| active | boolean | Disponible |
| hidden_in_price_list | boolean | Oculto de lista |
| hidden_in_catalog | boolean | Oculto de catálogo |
| min_stock | numeric(18,3) nullable | Umbral de alerta |
| image_file_id | UUID nullable | Imagen principal |
| deleted_at | timestamptz nullable | Baja lógica |

Restricciones sugeridas: unicidad de SKU/barcode dentro del comercio cuando no sean nulos. La existencia no se editará como campo libre del producto; se obtendrá del inventario por sucursal.

**Relación con Natural Claus:** el producto fuente tiene costo por kg, precio por kg, stock en gramos, recargo individual, precios manuales de 500 g/100 g, imagen, flags de visibilidad, baja lógica y marca de combo. NaturalGestion normaliza estos conceptos y permite más unidades/presentaciones.

### 6.3 Unidades y presentaciones

#### units

Catálogo de unidades: gramo, kilogramo, unidad, mililitro, litro, etc. Campos: código, nombre, dimensión, precisión y factor de conversión cuando aplique.

#### product_variants (opcional, a validar)

Para presentaciones que se venden como paquete o unidad diferenciada: producto, código, nombre de presentación, cantidad en unidad base, SKU/barcode y precio propio opcional.

Para productos fraccionables por peso, las cantidades se registrarán en unidad base (por ejemplo gramos), con presentación comercial de kg, 500 g, 100 g u otra definida por el comercio.

### 6.4 product_prices

Historial de precios con vigencia:

- id, business_id, product_id, variant_id nullable.
- price_type: retail, wholesale, manual u otro tipo aprobado.
- amount, currency_code.
- valid_from, valid_to nullable.
- source: manual, suggested, import.
- created_by, created_at.

Se conservará el precio aplicado en cada renglón de venta, por lo que modificar la lista no alterará operaciones históricas.

### 6.5 pricing_rules

Reglas configurables por comercio: margen, recargo, redondeo, precio sugerido y prioridad de aplicación. El precio sugerido se calcula y muestra separado del precio manual vigente. No se reemplazará un precio manual sin una acción explícita del usuario.

### 6.6 product_price_list_versions y product_price_list_version_items

Cabecera de versión (fecha, autor, descripción y origen) y detalle de productos/precios incluidos. Permite comparar, consultar y restaurar una lista anterior creando una nueva versión; no sobrescribir el historial previo.

### 6.7 files

Metadatos de archivos: UUID, comercio, clave de almacenamiento, nombre original, MIME, tamaño, hash, propietario/autor y fechas. El binario vive en almacenamiento privado. Acceso siempre validado por comercio.

## 7. Inventario y movimientos

### 7.1 inventory_balances

Proyección de saldo por business_id + branch_id + product_id. Campos: cantidad disponible, cantidad reservada (si se habilitan reservas), versión y fecha de actualización. No es el libro contable de movimientos; se actualiza transaccionalmente con cada movimiento.

### 7.2 inventory_movements

Libro inmutable de movimientos:

| Campo | Tipo | Descripción |
|---|---|---|
| id | UUID PK | Movimiento |
| business_id | UUID | Comercio |
| branch_id | UUID | Sucursal |
| product_id | UUID | Producto |
| movement_type | enum/check | purchase_in, sale_out, adjustment_in/out, combo_component_out, combo_finished_in, return_in/out, transfer_in/out |
| quantity | numeric(18,3) | Cantidad en unidad base; signo definido por tipo o guardado positivo con dirección explícita |
| unit_cost | numeric(19,4) nullable | Costo unitario aplicable |
| unit_price | numeric(19,4) nullable | Precio unitario cuando corresponda |
| source_type, source_id | varchar, UUID | Documento origen |
| occurred_at | timestamptz | Fecha comercial |
| created_by | UUID nullable | Actor |
| idempotency_key | UUID | Evita duplicados de sincronización |
| reverses_movement_id | UUID nullable | Movimiento compensado |

No permitir editar ni borrar un movimiento confirmado. Una corrección se registra mediante movimiento compensatorio vinculado al original.

### 7.3 stock_adjustments y stock_transfers

Documentos de ajuste y transferencia, con cabecera, motivo, sucursal origen/destino, estado, detalle y movimientos relacionados. Las transferencias generan salida y entrada vinculadas, dentro de una transacción atómica.

### 7.4 Reglas propuestas

- Stock por sucursal; el total del comercio será una suma de sucursales.
- Alertas de mínimo configurables.
- Permitir stock negativo si el comercio lo habilita; de lo contrario bloquear según permiso y política. La decisión debe ser explícita.
- Cada movimiento debe indicar origen y actor.
- El saldo se actualiza en la misma transacción que el documento y sus movimientos.
- No sincronizar saldos absolutos como sustituto del historial de movimientos.

## 8. Proveedores, compras y gastos

### 8.1 suppliers

Datos comerciales del proveedor: nombre, CUIT opcional, teléfono, email, dirección, notas, estado y auditoría. CUIT y validaciones fiscales quedan pendientes de especificación.

### 8.2 purchase_documents

Cabecera de compra:

- proveedor opcional;
- sucursal receptora;
- tipo/número de comprobante;
- fecha del comprobante y fecha de recepción;
- moneda y tipo de cambio si se admiten varias monedas;
- subtotal, impuestos, descuentos, total;
- estado: draft, received, partially_received, voided;
- notas y usuario creador.

### 8.3 purchase_items

Detalle: documento, producto/variante, cantidad, unidad, cantidad convertida a unidad base, costo unitario, descuento, impuesto y subtotal. El costo recibido y el costo histórico quedan guardados aunque luego cambie el costo actual del producto.

### 8.4 expenses

Gastos con concepto, categoría, fecha, importe, moneda, sucursal, proveedor opcional, documento de compra opcional, comprobante/archivo y estado. Distinguir gastos imputados a compra de gastos operativos independientes para evitar doble contabilización.

### 8.5 Costos

**Pendiente de decisión funcional:** método por defecto para costo de producto (promedio ponderado, última compra o manual), tratamiento de gastos asociados, flete, impuestos recuperables/no recuperables, devoluciones y compras parciales.

Propuesta técnica: persistir el costo unitario recibido en cada línea y registrar cambios de valuación en un historial de costos. La fórmula y los componentes que forman el costo deben quedar documentados y probados antes de implementarse.

## 9. Clientes, ventas, pagos y cuentas corrientes

### 9.1 customers

Cliente del comercio, independiente de usuarios de acceso. Campos: nombre/razón social, teléfono, email, dirección, documento/CUIT opcional, notas, estado y auditoría. El cliente “Consumidor final” se representa como venta sin customer_id o mediante una política explícita; no crear registros duplicados automáticamente.

### 9.2 sales

Cabecera de venta/pedido:

- comercio, sucursal, cliente nullable;
- número interno;
- tipo: sale, order, gift u otro aprobado;
- estado: draft, confirmed, partially_paid, paid, voided;
- fecha de creación y fecha comercial;
- subtotal, descuento, impuesto, total y moneda;
- canal/origen: web, android, import, integration;
- usuario vendedor y dispositivo de origen;
- idempotency_key;
- referencia a venta original en devoluciones/correcciones.

### 9.3 sale_items

Renglones con producto/variante, descripción histórica, cantidad y unidad, cantidad base, precio unitario aplicado, costo histórico opcional, descuento, impuesto, total y referencia a lista/precio. La descripción y precio quedan como snapshot para preservar el ticket histórico.

### 9.4 payments

Pagos recibidos: venta, fecha, importe, moneda, medio de pago, referencia externa, estado, caja/sucursal, usuario y clave idempotente. Una venta puede tener varios pagos; no se modelará un único campo paid como estado suficiente.

### 9.5 payment_methods

Medios de pago configurables por comercio: efectivo, transferencia, tarjeta, billetera y otros. No almacenar números completos de tarjeta ni credenciales de medios de pago.

### 9.6 customer_account_entries

Libro de cuenta corriente del cliente, si el comercio habilita crédito: cargo por venta, pago, nota de crédito, ajuste y reversión. Cada entrada se vincula a su documento origen y no se edita una vez confirmada.

### 9.7 sale_returns y sale_return_items

Devoluciones y notas de crédito: venta original, motivo, cantidades devueltas, importe, destino del producto (reingreso a stock, merma u otro) y movimientos compensatorios. La política exacta de devolución y reembolso queda pendiente.

### 9.8 Reglas propuestas

- La venta confirmada guarda cabecera, renglones, pagos y movimientos de stock dentro de una transacción consistente.
- Venta pendiente no equivale a venta no registrada: se conserva documento y saldo pendiente.
- Cobros parciales se registran como pagos independientes.
- Anulación requiere permiso, motivo y movimientos compensatorios; no borrar la venta.
- Los obsequios deben distinguirse de ventas con cobro cero.
- La falta de cliente se permite para consumidor final.
- La repetición de una solicitud offline no debe crear otra venta ni otro cobro.

## 10. Combos y producción

### 10.1 combo_recipes y combo_recipe_items

Definen el producto terminado y los componentes requeridos, con cantidad en unidad base y versión/vigencia de receta.

### 10.2 production_batches y production_batch_items

Documento de armado/producción: sucursal, producto terminado, cantidad producida, costo calculado, fecha, usuario, estado y receta utilizada. Los renglones guardan consumo real de componentes y sus costos.

Una producción confirmada genera movimientos de salida de componentes y entrada de producto terminado dentro de una transacción. Las recetas versionadas permiten saber qué composición se utilizó históricamente.

**Fuente:** Natural Claus tiene combo_items, is_combo y registra movimientos por componentes y producto armado; la propuesta separa receta de ejecución/producción para conservar historia y trazabilidad.

## 11. Club de Beneficios

### 11.1 loyalty_programs

Configuración por comercio: activo, nombre, reglas de acumulación, equivalencia de puntos, límite de canje, período de categoría y vencimiento. Parámetros configurables; no fijar silenciosamente doce meses si el comercio elige otro plazo.

### 11.2 loyalty_memberships

Relación cliente-programa: fecha de alta, estado, identificador de socio y datos de contacto históricos necesarios. El socio continúa vinculado al cliente del comercio.

### 11.3 loyalty_point_transactions

Libro de puntos inmutable: socio, tipo (accrual, redemption, adjustment, expiration, reversal), puntos positivos/negativos, venta origen, canje origen, motivo, fecha, actor e idempotency_key. El saldo es la suma de movimientos válidos.

### 11.4 loyalty_tiers, loyalty_promotions, loyalty_rewards, loyalty_redemptions

- Categorías con umbrales, multiplicadores y período de evaluación.
- Promociones con vigencia, condiciones y multiplicador.
- Premios con costo en puntos, disponibilidad y estado.
- Canjes con socio, premio, puntos debitados, estado y documento de origen.

Reversión de una venta debe compensar los puntos acreditados. Ajustes manuales requieren motivo y permiso. Vencimientos deben generar movimientos explícitos y ser idempotentes.

**Fuente:** la aplicación actual calcula categorías por gasto cobrado de los últimos 90 días, tiene multiplicadores Bronce/Plata/Oro, promociones, recompensas, canjes y movimientos de puntos. Los valores actuales observados son Bronce 1,00×, Plata 1,20× y Oro 1,50×; serán valores iniciales configurables, no constantes universales de NaturalGestion.

## 12. Historial, auditoría y sincronización

### 12.1 audit_log

Registro append-only de eventos sensibles: comercio, actor, acción, entidad, ID, fecha, origen, dispositivo, cambios permitidos (sin secretos ni datos sensibles innecesarios) y correlation_id.

### 12.2 devices

Dispositivos registrados: comercio, usuario, identificador aleatorio de instalación, plataforma, versión de app, última sincronización, estado y revocación. No usar IMEI ni identificadores publicitarios.

### 12.3 sync_operations

Cola/outbox del dispositivo y registro de recepción del servidor:

- operation_id UUID único;
- business_id, branch_id, user_id y device_id;
- entity_type, entity_id, operation_type;
- payload versionado;
- client_created_at y server_received_at;
- status: pending, accepted, rejected, conflict;
- error_code y respuesta mínima;
- idempotency_key único por comercio.

El servidor valida nuevamente membresía, permisos, versión del esquema, referencias y reglas de negocio. El cliente no puede imponer su propio actor o comercio sin validación.

### 12.4 Conflictos

Reglas por tipo:
- Catálogos editables: control optimista de versión y resolución explícita si dos usuarios cambian el mismo registro.
- Ventas, cobros, compras y movimientos: operaciones append-only/idempotentes; nunca resolver sobrescribiendo el documento completo.
- Stock: aplicar movimientos en orden de aceptación del servidor, conservando fecha de origen y fecha de recepción.
- Configuración: versión y última modificación; cambios concurrentes se presentan para resolución.

## 13. Suscripciones SaaS

Entidades propuestas:
- plans: nombre, límites y prestaciones.
- subscriptions: comercio, plan, estado, período y proveedor de facturación.
- subscription_events: renovaciones, cambios, cancelaciones y fallos.
- usage_counters o vistas agregadas: usuarios, sucursales, almacenamiento y límites.

No guardar datos de tarjetas ni procesar cobros directamente sin proveedor de pagos adecuado. Facturación y medios de pago para Argentina requieren decisión y revisión normativa aparte.

## 14. Relaciones principales (vista resumida)

- users N:M businesses mediante business_memberships.
- businesses 1:N branches, products, customers, suppliers, sales, purchase_documents.
- business_memberships N:M roles; roles N:M permissions.
- products 1:N product_prices, inventory_movements, inventory_balances.
- branches 1:N inventory_balances y documentos operativos.
- purchase_documents 1:N purchase_items; compras pueden generar movimientos de inventario.
- sales 1:N sale_items, payments; venta confirmada puede generar movimientos de inventario.
- customers 1:N sales, customer_account_entries, loyalty_memberships.
- products combo N:M productos componentes mediante recetas versionadas.
- loyalty_memberships 1:N loyalty_point_transactions y loyalty_redemptions.
- Toda entidad comercial pertenece a un business; toda operación debe tener sucursal cuando aplique.

## 15. Índices y restricciones mínimas

- Índices en todas las FK y en (business_id, created_at) de documentos.
- Índices para búsquedas de productos por nombre normalizado, SKU y código de barras dentro del comercio.
- Índices de inventario por (business_id, branch_id, product_id).
- Índices de ventas por comercio, sucursal, fecha, cliente y estado.
- Índices de movimientos por producto, sucursal, fecha y documento origen.
- Unicidad de (business_id, idempotency_key) para operaciones sincronizadas.
- Unicidad de (business_id, user_id) en membresías.
- Restricciones para impedir que una relación conecte registros de comercios diferentes, mediante claves foráneas compuestas o políticas equivalentes.
- Restricciones para cantidades positivas en líneas de documentos cuando la semántica requiera cantidad positiva; el sentido del stock se expresa en el tipo de movimiento.

## 16. Correspondencia inicial con Natural Claus SQLite

| SQLite Natural Claus | NaturalGestion propuesto | Tratamiento |
|---|---|---|
| products | products, product_prices, inventory_balances | Separar precio, catálogo y saldo |
| movements | inventory_movements, sale_items, purchase_items | Diferenciar documentos de movimientos |
| settings | business_settings, business_branding, pricing_rules, loyalty_programs | Configuración tipada por comercio |
| clients | customers | Cliente no es usuario de acceso |
| suppliers | suppliers | Agregar comercio, sucursal y auditoría |
| expenses | expenses | Relacionar con documentos y categorías |
| purchases | purchase_documents, purchase_items | Separar cabecera y detalle |
| sales | sales, sale_items, payments | Soportar cobros parciales y trazabilidad |
| combo_items | combo_recipes, combo_recipe_items, production_batches | Versionar receta y armado |
| price_history | product_price_list_versions, product_price_list_version_items | Versiones normalizadas |
| club_members | loyalty_memberships | Relación con cliente y programa |
| club_movements | loyalty_point_transactions | Libro inmutable e idempotente |
| club_rewards | loyalty_rewards | Mantener catálogo de premios |
| club_promotions | loyalty_promotions | Agregar reglas y condiciones |
| club_redemptions | loyalty_redemptions | Estado y vínculo transaccional |

Esta correspondencia es conceptual, no un script de migración. La migración real necesitará mapear filas, tipos, valores por defecto, IDs, fechas y registros huérfanos.

## 17. Decisiones que requieren aprobación del negocio

Antes de convertir el borrador en esquema SQL, confirmar:

1. **Sucursales:** ¿stock independiente por sucursal desde el primer día? Recomendación: sí, aunque cada comercio empiece con una sola.
2. **Unidades:** ¿la unidad base será configurable por producto (gramos, unidades, ml, etc.)? Recomendación: sí.
3. **Costos:** ¿método predeterminado promedio ponderado, última compra o selección por comercio/producto? Recomendación: configurable, con promedio ponderado como valor inicial solo si se confirma.
4. **Stock negativo:** ¿permitido con advertencia, bloqueado o configurable por comercio? Recomendación: configurable.
5. **Cobros:** ¿permitir pagos parciales y múltiples medios de pago para una misma venta? Recomendación: sí.
6. **Cuenta corriente:** ¿se incluye en la primera versión o después del flujo básico de ventas y cobros?
7. **Club:** ¿vencimiento de puntos configurable por comercio? Recomendación: sí, con movimientos de expiración.
8. **Moneda:** ¿iniciar exclusivamente con ARS o admitir varias monedas desde el comienzo? Recomendación: almacenar moneda en documentos desde el principio aunque la interfaz inicial use ARS.
9. **Sucursal y usuarios offline:** ¿un dispositivo puede quedar asignado a una sucursal y operar con más de un usuario? Recomendación: dispositivo registrado, sesión individual y sucursal activa explícita.

## 18. Próximo paso técnico

Una vez aprobadas las decisiones del punto 17, preparar:
1. Diagrama ER completo.
2. Diccionario de datos con nulabilidad, defaults, índices y restricciones.
3. Migraciones PostgreSQL iniciales solo para identidad, comercios, sucursales, membresías y permisos.
4. Pruebas automatizadas de aislamiento multiempresa.
5. Luego, módulos de catálogo e inventario.

No crear tablas productivas ni migrar datos de Natural Claus antes de completar esta revisión.
