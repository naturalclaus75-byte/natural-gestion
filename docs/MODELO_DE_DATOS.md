# Modelo de datos inicial — NaturalGestion

**Estado:** propuesta de diseño para revisión; no es todavía un esquema SQL ejecutable.  
**Alcance obligatorio desde la primera versión:** multiempresa y multisucursal.

La especificación de relaciones tenant-safe, claves foráneas, restricciones y concurrencia se complementa con [MATRIZ_RELACIONES_CLAVES_FORANEAS_RESTRICCIONES.md](MATRIZ_RELACIONES_CLAVES_FORANEAS_RESTRICCIONES.md).

## 1. Decisiones estructurales

1. Un **comercio** es el tenant y propietario lógico de sus datos, suscripción, usuarios, catálogo y sucursales.
2. Un comercio puede tener una o muchas **sucursales**. La sucursal no es otro comercio ni otro tenant.
3. Un usuario global puede pertenecer a varios comercios mediante membresías independientes.
4. Los permisos se asignan por comercio y pueden limitarse a una, varias o todas las sucursales.
5. Los datos comunes del comercio se comparten; las operaciones y saldos operativos se identifican por sucursal.
6. El diseño utilizará PostgreSQL con esquema compartido, claves UUID y `business_id` explícito en toda tabla que contenga datos de un comercio. Las relaciones entre registros del mismo comercio se protegerán con claves foráneas compuestas.
7. El aislamiento se aplicará en backend y base de datos mediante Row-Level Security (RLS). RLS complementa la autorización de la aplicación; no la reemplaza.
8. La aplicación Android mantendrá datos locales y una cola de operaciones pendientes. Cada operación tendrá identificador idempotente y contexto de comercio/sucursal.

## 2. Comercio y sucursales

### `businesses` — comercios
- `id` UUID PK.
- `legal_name`, `trade_name`.
- `tax_id` (CUIT u otra identificación; opcional según jurisdicción).
- `status` (active, closed): ciclo de vida administrativo del registro. No duplica el estado contractual de la suscripción, que se administra en el plano de control SaaS.
- `timezone`, `default_currency`, `locale`.
- `logo_file_id`, `created_at`, `updated_at`, `deleted_at`.

La suscripción pertenece al comercio, no a cada sucursal.

### `branches` — sucursales
- `id` UUID PK.
- `business_id` FK obligatoria.
- `code` identificador corto único dentro del comercio.
- `name`, `address`, `phone`, `email`.
- `timezone` opcional; hereda la del comercio si está vacía.
- `is_main`, `status` (active, inactive).
- `created_at`, `updated_at`, `deleted_at`.

Restricciones:
- `UNIQUE (business_id, id)`.
- `UNIQUE (business_id, code)`.
- Como máximo una sucursal principal activa por comercio.
- Cada comercio debe tener al menos una sucursal operativa antes de registrar operaciones.
- Una sucursal con movimientos no se elimina físicamente; se desactiva y conserva su historial.

### `business_settings` y `branch_settings`
Configuración general del comercio y excepciones por sucursal. Se evitará duplicar configuraciones sin necesidad: la sucursal hereda el valor del comercio salvo que exista una excepción explícita. La política de venta con stock insuficiente (`allow_negative_stock`) se define exclusivamente a nivel de comercio y se aplica de forma uniforme a todas sus sucursales; no admite excepciones por sucursal.

## 3. Usuarios, membresías y autorización

### `users`
Identidad global de acceso: `id`, email normalizado único, nombre visible, estado y marcas de tiempo. Las credenciales y secretos de autenticación se gestionan mediante un proveedor seguro; no se guardan contraseñas en texto plano.

### `business_memberships`
Vincula usuario y comercio:
- `id`, `business_id`, `user_id`.
- `status` (invited, active, suspended, revoked).
- `joined_at`, `created_at`.
- Un usuario no puede tener dos membresías activas duplicadas en el mismo comercio.

### `roles`, `permissions`, `role_permissions` y `membership_roles`
Los roles pertenecen al comercio y contienen permisos del catálogo global. `membership_roles` asigna explícitamente uno o varios roles a cada membresía; una membresía sin rol efectivo no obtiene permisos operativos. Los roles iniciales sugeridos son propietario, administrador, encargado, vendedor, operador de stock y solo lectura.

### `membership_branch_scopes` y `membership_branches`
Cada membresía tiene un único alcance: `all_branches` o `selected_branches`. En el segundo caso, `membership_branches` relaciona la membresía con una o varias sucursales. Ambas relaciones incluyen `business_id` y usan FK compuestas para garantizar que membresía y sucursal pertenezcan al mismo comercio. La restricción de modo impide asignar sucursales seleccionadas cuando el alcance es `all_branches`.

Una autorización efectiva exige simultáneamente: usuario autenticado, membresía activa, permiso para la acción y alcance válido sobre la sucursal. No se confiará en el `business_id` o `branch_id` enviados por el cliente sin validación del servidor.

## 4. Catálogo, unidades, presentaciones, precios y costos

El detalle físico de categorías, catálogo de unidades, productos, presentaciones, listas/versiones de precios, excepciones por sucursal y costeo se desarrolla en [DICCIONARIO_FISICO_CATALOGO_PRECIOS_COSTOS.md](DICCIONARIO_FISICO_CATALOGO_PRECIOS_COSTOS.md). Ese documento es una especificación preliminar, no DDL ni implementación.

### Categorías y productos

- `categories`: jerarquía compartida por comercio, con padre opcional y sin ciclos.
- `products`: maestro único por comercio, con SKU/barcode opcionales, categoría, unidad base, descripción, imagen y baja lógica.
- El mismo producto se comparte entre sucursales; no se duplica para manejar stock, costos o habilitación diferentes.
- `product_branch_settings`: habilitación, mínimo de stock, nivel de reposición y ubicación por sucursal. Los mínimos generan advertencias; no bloquean automáticamente una venta.

### Unidades y presentaciones

- `unit_definitions`: catálogo canónico global administrado por plataforma.
- `units_of_measure`: unidades instanciadas por comercio, estándar o personalizadas; la separación evita mezclar políticas RLS globales y tenant.
- `unit_conversions`: conversiones positivas, versionadas y entre unidades compatibles.
- `product_presentations`: presentaciones configurables (por ejemplo kg, 500 g, 100 g, unidad o envase), con factor a unidad base. No se codifican tres presentaciones fijas en la aplicación.
- Cada documento conserva unidad y cantidad originales, factor aplicado y cantidad normalizada en unidad base.

### Precios y listas

**Decisión confirmada:** el precio general se comparte entre sucursales. Se permiten excepciones por producto/presentación/sucursal, sin alterar el precio general ni el de otras sucursales.

- `price_lists` identifica una lista; `price_list_versions` conserva versiones publicadas inmutables y sus vigencias.
- `product_prices` contiene precios generales por versión/producto/presentación.
- `branch_product_prices` contiene excepciones por sucursal.
- Resolución del precio efectivo: excepción vigente de sucursal; si no existe, precio general de la misma versión.
- `price_history` y `branch_price_history` conservan eventos de cambios y autoría. Publicar una nueva versión no altera ventas históricas.
- Precio sugerido, precio manual, precio publicado y precio realmente aplicado son conceptos separados. La fórmula y el alcance de los porcentajes/recargos del precio sugerido quedan pendientes de definición específica.

### Costos y política de valuación

Cada comercio selecciona un único método: último costo o promedio ponderado móvil. La política es común a todas las sucursales, pero el costo y su historial son independientes por sucursal.

- `costing_policies` y `costing_policy_history`: método vigente, cambios autorizados, vigencias y transición no retroactiva.
- `product_branch_cost_state`: proyección de costo/valor por producto y sucursal, reconciliable con eventos.
- `product_cost_events`: libro append-only de impactos de valuación.
- `negative_stock_cost_layers` y `negative_stock_cost_regularizations`: costo provisional de salidas con stock negativo y regularización posterior por recepción.

**Reglas confirmadas:** con promedio ponderado y stock negativo, las salidas usan el último promedio válido como costo provisional. Una recepción cubre primero el faltante negativo, regulariza la diferencia entre costo provisional y costo real sin reescribir ventas históricas, y el excedente ingresa al stock positivo participando del nuevo promedio. La misma política se aplica en todas las sucursales, aunque cada una conserva su propia valuación.

## 5. Inventario por sucursal

### `inventory_balances`
Saldo actual/proyectado por combinación `business_id + branch_id + product_id`. Restricción única sobre esa combinación. El saldo es una proyección transaccional; el libro de movimientos es la fuente auditable. El diseño físico de saldos, ledger, secuencias, ajustes y conciliación se detalla en [DICCIONARIO_FISICO_INVENTARIO_MOVIMIENTOS.md](DICCIONARIO_FISICO_INVENTARIO_MOVIMIENTOS.md).

### `inventory_movements`
Libro inmutable de movimientos:
- `id`, `business_id`, `branch_id`, `product_id`.
- `movement_type`: purchase_receipt, sale, adjustment, transfer_in, transfer_out, production_consumption, production_output, return, reversal.
- `quantity_delta` firmado en unidad base; se admite saldo resultante negativo cuando la política del comercio lo permite.
- `unit_cost`, `occurred_at`, `recorded_at`.
- `source_type`, `source_id`, `idempotency_key`.
- `created_by_user_id`, `reason`, `reversal_of_movement_id`.

No se editan ni borran movimientos confirmados. Una corrección genera movimiento compensatorio enlazado al original.

### `stock_transfers` y `stock_transfer_items`
Transferencias entre sucursales del mismo comercio:
- origen y destino obligatorios y diferentes.
- estados draft, approved, in_transit, partially_received, received, discrepancy_review, closed y cancelled; el detalle físico fija las transiciones y exige despacho y recepción separados.
- detalle de productos, cantidades despachadas, cantidades recibidas y diferencias justificadas.
- movimientos de salida y entrada vinculados a la transferencia, con claves idempotentes.
- recepción parcial admitida; las cantidades pendientes permanecen en tránsito hasta su recepción o resolución auditada.

**Decisión confirmada:** despacho y recepción son pasos obligatorios; no existe transferencia inmediata. El despacho reduce el stock disponible en origen y registra la mercadería en tránsito. La recepción incrementa el stock disponible en destino por las cantidades efectivamente recibidas. Las diferencias requieren motivo y resolución auditada. La transferencia no se registra como compra ni como venta.

## 6. Compras, proveedores y gastos

- `suppliers`: agenda común del comercio, compartida entre sucursales.
- `purchases`: documento asociado a proveedor y sucursal de origen/asignación; declara explícitamente si genera obligación financiera.
- `purchase_items`: producto, cantidad ordenada, unidad/factor snapshot, costo unitario, descuentos e impuestos informativos.
- `purchase_receipts` y `purchase_receipt_items`: recepciones físicas parciales; solo cantidades aceptadas incrementan stock y costo.
- `supplier_payments` y `supplier_payment_components`: pagos independientes, parciales o con varios medios; no se utiliza una tabla polimórfica de componentes.
- `payables`, `payable_applications` y `supplier_credit_ledger`: obligaciones y créditos derivados; cuenta corriente única por proveedor/comercio.
- `expenses`: gasto del comercio o imputado a una sucursal; debe tener regla explícita de distribución si se reparte entre sucursales.

Confirmar una compra no incrementa stock: solo la recepción física confirmada afecta la sucursal receptora y su costo. Una obligación financiera puede existir antes de recibir toda la mercadería, y un pago puede aplicarse a obligaciones de distintas sucursales dentro de la cuenta corriente consolidada del proveedor.

## 7. Clientes, ventas, caja y cobros

### Clientes
`clients` es una agenda única y compartida por todo el comercio, con identificador interno, nombre, contacto, dirección y estado. Todas las sucursales autorizadas consultan la misma ficha y el historial comercial unificado. La sucursal donde se originó cada operación se registra en la venta u otra operación correspondiente, no duplicando la ficha. La visualización de datos y operaciones se controla mediante permisos.

### Ventas
- `sales`: documento interno de una sucursal, con cliente opcional, caja/sesión cuando corresponda, snapshots económicos, moneda, usuario, estado e idempotencia.
- `sale_items`: producto/presentación, cantidad y unidad original/base, factor snapshot, precio/costo snapshot, descuentos e impuestos administrativos.
- `sale_item_tax_snapshots` y `sale_discount_allocations`: snapshots por renglón de tasas/bases y distribución de descuentos generales por mayores restos.
- Cada venta pertenece a una sucursal. Los precios y versiones de lista quedan fijados al confirmar; los cambios posteriores no reescriben documentos.
- La confirmación genera, de forma atómica, obligación nominativa cuando corresponde, movimientos de inventario/costo, aplicaciones de cobros iniciales, efectos de caja y puntos del Club conforme a los dominios respectivos.
- En v1 solo se emiten documentos internos no fiscales; no se implementa ARCA ni facturación electrónica.

### Cuenta corriente de clientes
- `receivables`: obligación/documento originado por venta, con sucursal de origen, importe original, vencimiento, plazo y gracia snapshot. La consulta y exposición se consolidan por cliente/comercio.
- `receivable_payments`: hecho financiero independiente, recibido en una sucursal y distribuible entre una o varias obligaciones del mismo cliente/comercio.
- `payment_components`: descomposición del cobro por medios habilitados en la sucursal receptora; la suma coincide exactamente con el cobro.
- `receivable_applications`: aplicaciones parciales/totales entre cobros y obligaciones; conservan sucursal pagadora y sucursal de origen de la deuda.
- `customer_credit_ledger`: anticipos, excedentes explícitos, créditos por devolución, aplicaciones y reversiones. El crédito solo puede usarse en futuras compras del mismo cliente/comercio; no es reembolsable ni transferible.
- Los saldos son derivados de documentos, aplicaciones y ledgers confirmados. No se guardan como importes editables ni se duplica un mismo cobro por aplicarlo a varias ventas.

### Límites, vencimientos y promesas
- `business_credit_policies` y `client_credit_settings`: límite general y override particular, plazo y período de gracia; el valor particular reemplaza al general y los snapshots existentes no cambian.
- La deuda vencida en cualquier sucursal bloquea nuevas ventas financiadas en todo el comercio; contado no se bloquea. El plazo de gracia es en días corridos y el bloqueo comienza el día calendario posterior al último día de gracia.
- Una venta que alcance o supere el límite efectivo exige autorización especial puntual; una venta con deuda vencida también requiere autorización especial. La excepción queda ligada a la venta y no cambia la política.
- `payment_promises`: una promesa activa por cliente/comercio, con importe único y fecha prevista; no constituye pago ni reduce deuda. Puede asociarse a varios documentos del mismo cliente.
- Modificar y cancelar promesas requieren permisos especiales independientes; registrar también requiere permiso explícito. Solo se considera cumplida con el 100 % de pagos reales aplicados a documentos asociados; si al finalizar el día previsto falta importe, pasa a incumplida sin alterar saldos ni generar alerta automática.

### Devoluciones de ventas
`sale_returns` y `sale_return_items` registran devoluciones parciales/totales vinculadas a la venta y sus renglones. El crédito reconocido se acredita al mismo cliente para futuras compras del mismo comercio; no se devuelve efectivo ni se transfiere a otra persona. La recepción física se registra separadamente en `sale_return_receipts`; solo la cantidad recibida y aceptada como utilizable incrementa el stock en la sucursal receptora. Las reversiones del Club se vinculan a los renglones devueltos y siguen el ledger específico de puntos.

### Caja y cobros
Las cajas y sesiones son independientes por sucursal. Un cobro afecta la caja/sesión de la sucursal receptora cuando corresponda; una aplicación de crédito no es un cobro nuevo ni genera entrada de caja. La sesión abierta debe haber sido confirmada por servidor para operar offline; no se permite abrir una caja offline.

**Diseño físico:** el detalle de ventas, obligaciones, cobros, aplicaciones, créditos, devoluciones, límites, vencimientos, promesas y exportaciones se encuentra en [DICCIONARIO_FISICO_VENTAS_CLIENTES_COBROS.md](DICCIONARIO_FISICO_VENTAS_CLIENTES_COBROS.md). Esta referencia complementa el diccionario físico de inventario, costos y caja; no implica DDL ni implementación.


## 8. Combos y producción

- `recipes` y `recipe_items`: definición de componentes y cantidades.
- `production_orders`: sucursal, producto terminado, cantidad, estado y responsable.
- `production_consumptions`: componentes consumidos.
- `production_outputs`: productos terminados generados.

La producción se ejecuta como una operación atómica: consume componentes en la sucursal y genera producto terminado en esa misma sucursal. No se permitirá que una receta consuma stock de otra sucursal de forma implícita.

## 9. Club de Beneficios

El programa se configura una sola vez por comercio y es común a todas sus sucursales; los socios se relacionan con clientes compartidos. La membresía es única por cliente/comercio y la identificación operativa usa el teléfono normalizado, sin duplicar fichas de clientes. El socio acumula puntos, consulta su saldo y canjea recompensas en cualquiera de las sucursales. Las reglas, categorías automáticas y recompensas iniciales son comunes al comercio, sin configuración independiente por sucursal. El detalle físico está en [DICCIONARIO_FISICO_CLUB_BENEFICIOS.md](DICCIONARIO_FISICO_CLUB_BENEFICIOS.md).

Entidades propuestas: `loyalty_programs`, `loyalty_program_events`, `loyalty_memberships`, `loyalty_membership_events`, `loyalty_point_lots`, `loyalty_point_ledger`, `loyalty_lot_consumptions`, `loyalty_rewards`, `loyalty_redemptions`, `loyalty_redemption_events` y `loyalty_point_expiration_runs`. No se mantiene un saldo editable autoritativo; el saldo se deriva del ledger y de los consumos de lotes.

**Decisión confirmada:** los puntos vencen individualmente por lote, no por inactividad global del socio. El plazo predeterminado es de 12 meses, configurable por comercio; el plazo y la fecha de vencimiento quedan fijados en cada lote. Los canjes consumen FEFO (vencimiento más próximo y, a igualdad, lote más antiguo). Cada vencimiento genera un asiento append-only, auditable e idempotente. Los lotes vencidos no se reactivan.

Las ventas elegibles generan una única acreditación según la versión de reglas aplicable y los snapshots de la venta. Cuando la venta se registra offline, el efecto Club solo se confirma después de la aceptación del servidor durante la sincronización; no se concede saldo canjeable localmente. Canjes y acreditaciones manuales son online-only en v1. El canje bloquea y consume lotes transaccionalmente, con clave idempotente, evitando doble consumo concurrente.

En devoluciones o anulaciones se revierten los puntos correspondientes. Se recuperan primero los puntos disponibles de los lotes originales; la parte ya gastada puede producir saldo negativo sin bloquear la devolución. Las acreditaciones futuras compensan primero ese saldo y solo el excedente crea un lote nuevo. El crédito monetario por devolución se mantiene en `customer_credit_ledger`, separado del ledger Club.

## 10. Auditoría, archivos y sincronización

### Alcance offline confirmado para la primera versión Android

Se almacenarán localmente los datos sincronizados necesarios para consultar productos, clientes, precios y stock de las sucursales autorizadas. Sin conexión se permitirá registrar ventas y cobros asociados a ventas. Las ventas conservarán el precio aplicado y la versión de lista utilizada; el stock consultado se identificará como dato de la última sincronización y potencialmente desactualizado.

La cola local registrará cada operación con UUID, dispositivo, usuario, comercio, sucursal, secuencia y clave idempotente. Al recuperar la conexión, ventas y cobros se sincronizarán sin duplicaciones ni modificación retroactiva de sus importes.

**Fuera del alcance offline de la primera versión:** compras, transferencias entre sucursales, ajustes de inventario y canjes del Club. Estas operaciones podrán ejecutarse online y su disponibilidad offline se evaluará en etapas posteriores, después de definir y probar los controles de concurrencia, autorización y conciliación.

- `audit_events`: actor, comercio, sucursal opcional, acción, entidad, identificador, fecha y metadatos permitidos.
- `files`: metadatos de imágenes/documentos; los objetos se guardan en almacenamiento privado con rutas separadas por comercio.
- `sync_operations` o outbox local: UUID de operación, comercio, sucursal, dispositivo, secuencia, payload versionado, estado, reintentos y error.
- Los trabajos en segundo plano y las claves de caché deben incluir el comercio y, cuando aplique, la sucursal.
- Los timestamps se guardan en UTC y se presentan usando la zona horaria del comercio/sucursal.

## 11. Reglas de integridad obligatorias

1. Toda tabla con datos propios de un comercio incluye `business_id`.
2. Toda operación de sucursal incluye `business_id` y `branch_id`.
3. Las FK compuestas garantizan que producto, cliente, proveedor, operación y sucursal pertenezcan al mismo comercio.
4. La sucursal pertenece al comercio de la operación; nunca se acepta una sucursal de otro comercio.
5. La membresía y el permiso se verifican en cada solicitud y operación offline al sincronizar.
6. RLS protege filas por comercio y el backend aplica alcance por sucursal.
7. Los importes usan `NUMERIC` (no coma flotante binaria); cantidades usan precisión decimal definida por unidad.
8. **Regla confirmada:** ninguna operación confirmada se elimina físicamente. Las anulaciones y correcciones generan eventos y movimientos compensatorios enlazados al original, con usuario, fecha, sucursal y motivo; los registros originales permanecen consultables.
9. Las operaciones confirmadas se corrigen mediante reversión/compensación, no borrado destructivo.
10. Las claves idempotentes evitan duplicar ventas, pagos, transferencias y movimientos al reintentar sincronización.
11. Las restricciones únicas e índices incluyen `business_id` y, cuando corresponda, `branch_id`.

## 12. Esquema de aislamiento recomendado

Se recomienda comenzar con una base PostgreSQL compartida y tablas compartidas, identificando cada fila con `business_id`, y activar RLS como defensa en profundidad. Es una opción operativamente sencilla para un SaaS de comercios pequeños y medianos, siempre que se diseñen y prueben las políticas desde el inicio. La aplicación no utilizará un rol de base de datos con privilegios de superusuario ni con bypass de RLS.

El contexto del comercio debe establecerse de forma segura y limitada a la transacción para evitar filtraciones entre solicitudes cuando se utilicen conexiones agrupadas. La autorización de sucursal se valida además en el backend y en las relaciones de datos.

## 13. Resumen de decisiones funcionales confirmadas

1. **Resuelto:** los precios son comunes por defecto para todo el comercio, con excepciones por producto y sucursal. Una excepción no modifica el precio general ni los precios de las demás sucursales.
2. **Resuelto:** el costo/valuación se calcula por sucursal, con un método seleccionado por comercio y uniforme para todas sus sucursales (último costo o promedio ponderado móvil).
3. **Resuelto:** stock negativo permitido por defecto con advertencia; el comercio puede activar el bloqueo de ventas sin existencias. La política es uniforme entre sucursales y se aplica también en Android offline.
4. **Resuelto:** todas las transferencias requieren despacho y recepción; no se permite transferencia inmediata. Se admite recepción parcial y las diferencias deben quedar justificadas y auditadas.
5. **Resuelto:** las cajas, sesiones, aperturas, cierres y saldos son independientes por sucursal. Los informes pueden consolidar resultados, sin mezclar saldos ni movimientos. Se mantiene la exclusividad de una sesión abierta por caja, entre todos los dispositivos.
6. **Resuelto:** los clientes tienen una ficha única por comercio, compartida entre sucursales; cada operación conserva la sucursal de origen y el historial puede consultarse de forma unificada según permisos.
7. **Resuelto:** el Club es compartido por comercio; se acumulan, consultan y canjean puntos en cualquier sucursal. Las reglas, categorías, promociones y recompensas son comunes; cada movimiento identifica la sucursal de origen.
8. **Resuelto:** Android permitirá consultar productos, clientes, precios y stock sincronizados, y registrar ventas y cobros offline. Las operaciones se encolan y sincronizan con idempotencia. Compras, transferencias, ajustes de inventario y canjes del Club quedan excluidos del modo offline en la primera versión.

## 14. Criterios de aceptación del diseño

- Un usuario puede pertenecer a dos comercios y cambiar de contexto sin mezclar datos.
- Un comercio puede tener al menos dos sucursales activas.
- Un usuario limitado a sucursal A no puede consultar ni operar sucursal B.
- Un administrador autorizado puede consultar reportes consolidados.
- Una venta en A reduce únicamente el inventario de A. Si el comercio permite stock negativo, una venta superior a la existencia puede dejar saldo negativo en A; si el bloqueo está activado, la venta no se confirma.
- Una compra recibida en B incrementa únicamente el inventario de B.
- Una transferencia A→B conserva origen, destino, cantidades, responsables y estados.
- Un producto común puede tener stock diferente y, si se configura, precio distinto en cada sucursal.
- Una operación offline reintentada no duplica ventas, cobros ni movimientos.
- Ninguna consulta puede acceder a datos de otro comercio, incluso si se omite accidentalmente un filtro en la capa de aplicación.

## 14.1. Respaldo y recuperación

La arquitectura deberá soportar copias automáticas diarias de la base de datos, PITR con ventana de 7 días y retención de copias diarias durante 30 días. Debe permitir restaurar selectivamente un comercio sin alterar los demás tenants. Las restauraciones serán procesos privilegiados, autorizados y auditados, con registro del comercio afectado, punto temporal solicitado, responsables y resultado. Se probarán periódicamente las restauraciones y la integridad de los datos recuperados.

El respaldo debe contemplar también los archivos asociados al comercio y mantener consistencia entre base de datos y objetos almacenados. RPO/RTO cuantitativos, proveedor, región, cifrado, gestión de claves y detalles de implementación quedan pendientes de la selección de infraestructura y su evaluación de costos.

## 15. Referencias técnicas

- AWS Database Blog, [Multi-tenant data isolation with PostgreSQL Row-Level Security](https://aws.amazon.com/blogs/database/multi-tenant-data-isolation-with-postgresql-row-level-security/): comparación de aislamiento silo, bridge y pool y uso de RLS.
- AWS Builder Center, [Designing an Enterprise-Grade Multi-Tenant SaaS Platform](https://builder.aws.com/content/3MHFFA0tbQGIHxK7Hq8GyRfB9Lj/designing-an-enterprise-grade-multi-tenant-saas-platform-architecture-data-isolation-security-and-scalability): claves de tenant, RLS y precauciones con conexiones agrupadas.

---
Este documento es una propuesta de diseño. No se han creado tablas, servicios ni aplicaciones funcionales.

## Sincronización offline: identidad, cola y conflictos

**Política funcional confirmada.** El modelo deberá representar cada operación originada offline con, como mínimo:

- UUID/identificador global de operación y clave de idempotencia única.
- Comercio, sucursal, usuario y dispositivo de origen.
- Fecha/hora local de creación y marcas temporales de recepción/procesamiento del servidor.
- Tipo de operación, referencia al documento o entidad afectada, y versión de los datos/configuración relevantes cuando aplique.
- Estado de sincronización: pendiente, en proceso, sincronizada, fallida, requiere revisión o rechazada.
- Número de intentos y detalle/código del último error o conflicto, sin sustituir el registro original.

El servidor deberá validar permisos vigentes, membresía, sucursal y reglas de negocio antes de aplicar la operación. Las claves idempotentes deberán impedir que reintentos creen documentos o efectos duplicados. Los eventos originales y sus resultados de sincronización serán trazables.

Las ventas y los cobros creados offline deberán conservar los snapshots económicos aceptados en el dispositivo; no se recalcularán por cambios posteriores de precios o configuración. Los conflictos que no puedan resolverse con reglas deterministas quedarán pendientes de revisión, con sus datos preservados. La interfaz deberá permitir consultar operaciones pendientes, sincronizadas, fallidas y que requieren intervención.

El diseño físico de tablas, índices, retención de la cola, orden de aplicación y mecanismos de concurrencia queda sujeto a la validación del modelo PostgreSQL. Esta especificación no implica que el esquema o el sincronizador estén implementados.

## Devoluciones de ventas

**Política funcional confirmada.** El modelo deberá representar devoluciones vinculadas a la venta original y a sus renglones, permitiendo devoluciones parciales o totales y controlando que la cantidad acumulada devuelta no supere la cantidad vendida.

Cada devolución deberá conservar sucursal de recepción, usuario, fecha/hora, motivo, cantidades e importes reconocidos, y referencias a la venta y renglones originales. El ingreso de mercadería al inventario se registrará únicamente al confirmar su recepción física, en la sucursal receptora.

**El importe reconocido por la devolución se acreditará íntegramente como crédito a favor del mismo cliente para futuras compras dentro del mismo comercio. No se devolverá dinero en efectivo ni por el medio de pago original; el crédito no podrá transferirse a otro cliente ni convertirse en una salida de caja.** El crédito se registrará en el ledger del cliente con referencia a la devolución y venta originales. Su aplicación posterior respetará las restricciones generales de titularidad, comercio, importe máximo aplicable y conservación del remanente.

Si la venta generó puntos del Club, la devolución deberá producir los ajustes correspondientes en el ledger, vinculados a la venta y a la devolución, sin borrar movimientos. Se descontarán primero los puntos disponibles de los lotes originales; si ya fueron utilizados y no alcanzan, la diferencia se registrará como saldo negativo/deuda de puntos del socio. Las acreditaciones futuras cancelarán primero esa deuda y solo el excedente se asignará a un nuevo lote. Los lotes vencidos no se reactivarán. Todo ajuste conservará trazabilidad de lotes y movimientos originales.

Los efectos del documento, inventario, crédito del cliente y Club deberán confirmarse transaccionalmente. Las devoluciones confirmadas serán inmutables y cualquier corrección se realizará mediante reversión auditada e idempotente. El esquema físico, las restricciones e índices se definirán durante la validación del modelo PostgreSQL.

## Devoluciones a proveedores

**Política funcional confirmada.** El modelo deberá representar devoluciones vinculadas a la compra original y a sus renglones, con devoluciones parciales o totales y una restricción que impida devolver más cantidad que la comprada y aún no devuelta.

Cada devolución registrará proveedor, sucursal que entrega la mercadería, usuario, fecha/hora, motivo, cantidades, costos de referencia y comprobantes. La salida de inventario se reconocerá al confirmar el despacho físico desde la sucursal.

El efecto económico se modelará según el documento y acuerdo con el proveedor: reintegro, nota de crédito o saldo a favor. El ajuste de costo e informes se representará mediante movimientos y referencias compensatorias, sin reescribir la compra original. Se deberá poder distinguir la devolución física de la liquidación o aplicación financiera cuando ocurran en momentos diferentes.

La operación confirmada será inmutable; las correcciones se harán mediante reversión auditada e idempotente. El diseño físico de entidades, restricciones e índices queda sujeto a la validación del modelo PostgreSQL.

El diseño físico de devoluciones, despacho de inventario y reconocimiento financiero separado se desarrolla en [DICCIONARIO_FISICO_COMPRAS_PROVEEDORES_RECEPCIONES.md](DICCIONARIO_FISICO_COMPRAS_PROVEEDORES_RECEPCIONES.md).

## Cobros parciales y múltiples medios de pago

**Política funcional confirmada.** El modelo deberá permitir que una venta tenga múltiples cobros parciales, registrados en fechas y sucursales diferentes. Cada cobro podrá distribuirse entre varios medios de pago, y la suma de sus componentes deberá coincidir con el importe total del cobro.

Cada cobro conservará fecha/hora, usuario, comercio, sucursal receptora, importe y referencia a la venta o cuenta corriente que cancela. Los componentes del cobro identificarán el medio de pago y el importe correspondiente. El registro afectará la caja y sesión de la sucursal receptora cuando corresponda.

El saldo pendiente se derivará de la venta, cobros confirmados, anulaciones, devoluciones y aplicaciones de crédito válidas. Se admiten anticipos y saldos a favor mediante ledger explícito; no se admiten sobregiros ni doble aplicación. La operatoria offline de anticipos y créditos no está incluida en la primera versión.

Los cobros confirmados serán inmutables; las correcciones se representarán mediante anulaciones o movimientos compensatorios auditados e idempotentes. El diseño físico de entidades, restricciones e índices se definirá durante la validación del modelo PostgreSQL.
El diseño físico de cobros independientes, componentes y aplicaciones se desarrolla en [DICCIONARIO_FISICO_VENTAS_CLIENTES_COBROS.md](DICCIONARIO_FISICO_VENTAS_CLIENTES_COBROS.md).

## Anticipos y saldos a favor de clientes

**Decisión funcional confirmada:** el modelo deberá representar anticipos y créditos de clientes como un ledger inmutable de movimientos, compartido por todas las sucursales del comercio.

- Registrar créditos por anticipos previos a una venta y por importes cobrados que excedan el saldo exigible, siempre mediante una operación explícita y autorizada.
- Registrar por separado las aplicaciones del crédito a ventas futuras y las reversiones compensatorias autorizadas; no se admiten reintegros de dinero al cliente.
- Cada movimiento conservará comercio, cliente, sucursal, usuario, fecha/hora, importe, tipo, estado, referencia al documento de origen y clave de idempotencia.
- El saldo disponible será derivable de los movimientos confirmados o mantenerse como proyección reconciliable; nunca será un campo editable directamente.
- Las aplicaciones deberán vincularse con la venta y el cobro que corresponda. El crédito podrá originarse en una sucursal y aplicarse en otra.
- La reserva/consumo del crédito y la aplicación financiera deberán ejecutarse transaccionalmente, bloqueando o versionando el saldo para impedir sobregiros y doble aplicación concurrente.
- Los créditos originados por devoluciones permanecerán a favor del cliente para futuras compras; no se crearán movimientos de débito por reintegro de dinero.
- Las reversiones serán nuevos movimientos compensatorios, auditados e idempotentes; no se borrarán asientos confirmados.
- La operatoria offline de anticipos y aplicaciones de créditos no forma parte del alcance aprobado hasta ahora y deberá definirse separadamente.
El diseño físico del ledger de anticipos/créditos y sus aplicaciones se desarrolla en [DICCIONARIO_FISICO_VENTAS_CLIENTES_COBROS.md](DICCIONARIO_FISICO_VENTAS_CLIENTES_COBROS.md).

## Pagos a proveedores y cuenta corriente

**Decisión funcional confirmada:** el modelo deberá soportar una cuenta corriente única por proveedor y comercio, compartida entre sucursales, con compras al contado o a crédito, pagos parciales, anticipos y créditos a favor del comercio.

- Las compras y sus obligaciones pendientes conservarán sus documentos y renglones originales.
- Los pagos serán entidades independientes, con cabecera y distribución por uno o más medios de pago; la suma de las distribuciones deberá coincidir con el total del pago.
- Cada pago registrará comercio, proveedor, sucursal pagadora, usuario, fecha/hora, moneda, importe, estado, referencias y clave de idempotencia.
- Las aplicaciones de pagos a una o más obligaciones identificarán importe, documento, sucursal y fecha. Podrán aplicarse pagos originados en una sucursal a deudas de compras de otra sucursal.
- Anticipos y excesos de pago se representarán como créditos del comercio frente al proveedor mediante movimientos de ledger. Sus aplicaciones a compras futuras y los reintegros/notas de crédito se registrarán como movimientos separados.
- El saldo de deuda y el crédito disponible serán derivados de movimientos confirmados o proyecciones reconciliables; no serán saldos editables directamente.
- La aplicación de pagos y créditos deberá ser transaccional, con bloqueo o control de versión e idempotencia para impedir doble aplicación, sobregiros y pagos duplicados.
- Los movimientos que afecten caja identificarán la sucursal y caja correspondientes. Un pago realizado en una sucursal no trasladará ni mezclará saldos de caja de otra.
- Anulaciones y correcciones generarán movimientos compensatorios auditados, vinculados a los asientos originales; nunca se borrarán pagos confirmados.
- La operatoria offline de pagos a proveedores, anticipos y aplicación de créditos no está incluida en el alcance offline aprobado y requerirá una decisión específica.

El diseño físico de obligaciones, pagos mixtos, aplicaciones, anticipos y créditos consolidados se desarrolla en [DICCIONARIO_FISICO_COMPRAS_PROVEEDORES_RECEPCIONES.md](DICCIONARIO_FISICO_COMPRAS_PROVEEDORES_RECEPCIONES.md).

## Medios de pago y conciliación

**Decisión funcional confirmada:** el catálogo de medios se define a nivel comercio y su habilitación a nivel sucursal. Incluye efectivo, transferencia bancaria, débito, crédito, billeteras virtuales, cheques y medios personalizados.

Cada medio conserva clasificación operativa: efectivo físico, banco, operador/billetera, clearing o liquidación diferida. Los snapshots históricos no cambian al modificar o deshabilitar el medio. Un mismo componente financiero no puede generar dos veces el mismo efecto.

El registro de un cobro/pago no equivale a acreditación bancaria. Tarjetas, billeteras y operadores pueden generar fondos pendientes y luego liquidaciones con bruto, comisiones, retenciones, contracargos, ajustes y neto acreditado. Liquidación y acreditación son eventos separados. Conciliación bancaria automática queda fuera de v1; se admite registro y conciliación manual con referencias y evidencia.

El efectivo físico se registra en cash_movements; fondos bancarios/electrónicos en fund_movements. Las transferencias entre cuentas propias no son ingresos ni gastos. Depósitos/retiros entre caja y cuenta requieren un flujo explícito con importe en tránsito y confirmación.

El diseño físico se desarrolla en [DICCIONARIO_FISICO_CAJAS_FONDOS_ARQUEOS.md](DICCIONARIO_FISICO_CAJAS_FONDOS_ARQUEOS.md); esta sección no implica implementación.


## Movimientos internos de caja, arqueos y cierres

**Decisión funcional confirmada:** caja física, cuentas de fondos y liquidaciones son dominios relacionados pero separados.

- cash_registers: cajas físicas, cada una perteneciente a una sucursal.
- cash_sessions: sesiones de caja; una sola sesión no finalizada por caja. Apertura online, exclusiva server-side.
- cash_session_events y cash_session_closures: historial de transiciones y snapshot inmutable del cierre, incluyendo secuencia offline.
- cash_movements: ledger append-only del efectivo físico; los cobros/pagos en efectivo generan un asiento por componente, no por cabecera.
- cash_counts y cash_count_items: arqueos por sesión, con detalle por medio/denominación y comparación contado vs teórico.
- internal_cash_transfers: transferencias físicas entre cajas, con despacho y recepción separados; los importes no recibidos permanecen en tránsito.
- fund_accounts y fund_movements: cuentas bancarias, operadores, billeteras y clearing; los saldos se derivan de un ledger separado del efectivo físico.
- fund_transfers y cash_fund_transfers: transferencias entre cuentas propias y depósitos/retiros entre efectivo y cuenta, con etapas y confirmaciones.
- payment_methods y branch_payment_methods: catálogo a nivel comercio y habilitación por sucursal; cada medio define si afecta efectivo, fondos o liquidación diferida.
- settlements, settlement_items y settlement_adjustments: liquidaciones de operadores, componentes incluidos, comisiones, retenciones, contracargos y diferencias.
- expense_payment_components: detalle de medios de pago de gastos; la suma de componentes coincide con cada pago.

Las operaciones manuales de ingreso/retiro se registran como cash_movements, nunca como ventas o gastos implícitos. La asignación de gastos a costos de adquisición no genera un segundo egreso. Los cobros y pagos generan sus movimientos por componente; la aplicación a una obligación no genera otra entrada/salida de fondos.

Una transferencia física no es instantánea: despacho genera salida en origen y tránsito; recepción genera entrada en destino. Los arqueos no modifican saldos. Diferencias requieren aprobación y asiento compensatorio explícito. Los cierres confirmados son inmutables; reaperturas excepcionales son eventos auditados.

El diseño físico, las restricciones, índices, estados, referencias a componentes y transacciones se desarrollan en [DICCIONARIO_FISICO_CAJAS_FONDOS_ARQUEOS.md](DICCIONARIO_FISICO_CAJAS_FONDOS_ARQUEOS.md). Esta sección no constituye DDL ni implementación.

## Inventarios físicos y ajustes de stock

El modelo deberá contemplar inventarios físicos completos y parciales, siempre asociados a una sucursal y a un alcance de conteo (productos seleccionados, categoría, sector o inventario general).

Entidades y relaciones conceptuales:
- Cabecera de inventario: comercio, sucursal, alcance, estado, fecha/hora de inicio y cierre, usuario responsable y versión/corte de movimientos considerado.
- Renglones de conteo: producto, stock teórico de referencia, cantidad física contada, diferencia calculada y observaciones.
- Movimientos concurrentes: referencias a ventas, recepciones, devoluciones, transferencias u otros movimientos producidos durante el conteo, para reconstruir una comparación consistente sin detener la operación.
- Revisión y aprobación: usuario revisor, decisión, fecha/hora, motivo y reglas/umbrales que determinaron si se requería autorización.
- Ajustes de inventario: movimientos positivos o negativos generados únicamente al confirmar el inventario, vinculados a su cabecera y renglón, con sucursal, producto, cantidad, motivo, usuario y fecha/hora.

El stock teórico no se modificará durante la captura del conteo. La diferencia se calculará sobre una base temporal coherente, considerando los movimientos ocurridos durante el proceso. La confirmación deberá generar los ajustes de forma transaccional e idempotente.

Los inventarios confirmados y sus movimientos serán inmutables desde el punto de vista histórico. Las correcciones se modelarán mediante reversos/compensaciones auditables. El diseño deberá separar permisos de conteo, revisión, confirmación y autorización de diferencias.

Los inventarios y ajustes quedan fuera del alcance offline de la primera versión Android. Las tablas, restricciones, estrategia de corte y tratamiento de concurrencia se definirán al validar el modelo PostgreSQL; esta sección no constituye DDL ni implementación.

## Compras y recepción física de mercadería

El modelo deberá separar el documento de compra de la recepción física y de los movimientos de inventario y costo que esta produce. Registrar una compra no debe incrementar el stock.

Entidades y relaciones conceptuales:
- Cabecera de compra y renglones: comercio, proveedor, sucursal prevista o asignada, cantidades solicitadas, precios/costos documentados, estado y saldo pendiente de recepción.
- Recepciones: una compra podrá tener múltiples recepciones parciales, cada una con sucursal receptora, usuario, fecha/hora, estado y referencia al documento de compra.
- Renglones de recepción: producto, cantidad efectivamente recibida, unidad, costo de referencia y vínculo al renglón de compra.
- Diferencias y resolución: cantidades faltantes, sobrantes, dañadas o rechazadas, motivo, responsable, autorización y resolución.
- Movimientos de inventario: entradas generadas exclusivamente por recepciones físicas confirmadas, vinculadas a la recepción y a sus renglones.
- Historial de costos: actualización por sucursal al confirmar cada recepción, aplicando el método único seleccionado por comercio (último costo o promedio ponderado móvil) y conservando trazabilidad del costo de origen.

Las cantidades recibidas acumuladas deberán controlarse contra las cantidades pendientes del renglón de compra. Las recepciones parciales deben mantener visible el saldo pendiente hasta completar o resolver la recepción. La confirmación de recepción, sus movimientos de stock y la actualización de costo deberán ser atómicas e idempotentes.

Los documentos y recepciones confirmados serán inmutables en su historial. Las correcciones se registrarán mediante reversos o movimientos compensatorios auditables. Compras y recepciones quedan fuera del alcance offline de la primera versión Android.

Las entidades, restricciones, estados y transacciones físicas se definirán al validar el modelo PostgreSQL; esta sección no constituye DDL ni implementación.

El diseño físico de documentos, renglones, recepciones parciales, diferencias y cierre de cantidades pendientes se desarrolla en [DICCIONARIO_FISICO_COMPRAS_PROVEEDORES_RECEPCIONES.md](DICCIONARIO_FISICO_COMPRAS_PROVEEDORES_RECEPCIONES.md).

## Gastos del comercio

El modelo distingue el documento de gasto, sus imputaciones y sus pagos, sin duplicar efectos financieros ni de costo.

- expenses: documento de gasto, de alcance comercio o sucursal, con fecha, categoría configurable, descripción, importe, usuario y referencias opcionales a proveedor/compra.
- Categorías de gasto: catálogo configurable por comercio, con estado e historial.
- expense_payments: pagos parciales asociados al gasto, con sucursal pagadora, usuario y fecha.
- expense_payment_components: componentes por medio de pago; suma exacta igual al importe del pago.
- expense_allocations: distribución del gasto entre sucursales o costos de adquisición, sin duplicar gasto ni egreso.
- Comprobantes/archivos: referencias a archivos almacenados con permisos y ciclo de vida propios.

El componente en efectivo genera salida en cash_movements; el bancario/electrónico genera fund_movements. La asignación de gasto a costo de adquisición no constituye un nuevo pago ni movimiento de fondos. El saldo pendiente se deriva del gasto confirmado menos pagos y compensaciones válidas.

Gastos, pagos e imputaciones confirmados son inmutables; correcciones mediante eventos o movimientos compensatorios auditables e idempotentes. La gestión de gastos no forma parte de la cola offline de Android v1. El diseño físico de caja y componentes de pago está en [DICCIONARIO_FISICO_CAJAS_FONDOS_ARQUEOS.md](DICCIONARIO_FISICO_CAJAS_FONDOS_ARQUEOS.md).


## Suscripciones y estado de servicio

El modelo deberá representar la suscripción comercial separada de los datos operativos del comercio.

Entidades/conceptos a contemplar:

- **Plan:** definición comercial de prestaciones, precio, periodicidad y límites aplicables.
- **Suscripción:** relación con un comercio, plan vigente, periodicidad mensual, fechas de inicio y vencimiento, estado y referencias a cambios de plan.
- **Historial de estado:** transiciones de la suscripción (activa, en período de gracia, suspendida y reactivada), con fecha/hora, motivo y actor o proceso que produjo el cambio.
- **Aviso de vencimiento:** registro de notificaciones al administrador, canal, fecha/hora y resultado de entrega.
- **Pago de suscripción:** registro de cobros, referencias del proveedor de pagos y estado de conciliación, cuyo diseño detallado queda pendiente.

Reglas funcionales confirmadas: el impago al vencimiento inicia un período de gracia de 7 días con avisos; durante la gracia el comercio continúa operando normalmente. Cumplida la gracia sin regularización, la suscripción se suspende: se bloquean nuevas operaciones comerciales, pero se permite acceso de solo lectura y exportación de los datos propios. La regularización reactiva el servicio sin pérdida de información ni historial.

El control de acceso aplica el estado de suscripción por comercio, sin afectar otros tenants. Durante suspensión se deniegan nuevas escrituras y se permite consulta/exportación. Android puede registrar nuevas operaciones offline hasta 72 horas desde la última confirmación válida del servidor; luego bloquea nuevas operaciones hasta revalidar online. Las operaciones ya encoladas se conservan y el servidor las evalúa según timestamps de servidor, historial de suscripción y momento en que el dispositivo recibió la suspensión. El reloj del dispositivo no es autoridad. Los casos no deterministas quedan en revisión; nunca se descartan silenciosamente.

Los planes, pagos, suscripciones e historial deberán ser auditables. La estructura física, las restricciones y la integración con el proveedor de pagos se definirán durante la validación del modelo PostgreSQL; esta sección no constituye DDL ni implementación.

## Cancelación de suscripción y ciclo de vida de los datos

El modelo deberá conservar el estado de cancelación y el ciclo de vida posterior de cada comercio sin confundir la cancelación comercial con la eliminación de sus datos.

Conceptos a contemplar:

- **Solicitud de cancelación:** comercio, suscripción, solicitante, fecha/hora, motivo opcional y fecha efectiva prevista.
- **Período de servicio abonado:** fecha de finalización del período vigente, durante el cual se mantiene la operatoria normal.
- **Estado posterior al servicio:** al finalizar el período abonado, el tenant pasa a modo de solo lectura.
- **Ventana de conservación:** plazo de 90 días desde la finalización del servicio, con fecha de inicio y vencimiento explícitas.
- **Solicitud/registro de exportación:** solicitante, alcance, fecha/hora, estado, formato y resultado de la exportación completa.
- **Avisos:** notificaciones de cancelación, vencimiento del plazo de conservación y eventual eliminación, con canal y resultado de entrega.
- **Proceso de eliminación:** ejecución limitada al tenant, con fecha, alcance, resultado, responsable/proceso y constancia de las excepciones aplicadas.

La eliminación definitiva podrá ejecutarse al concluir los 90 días, previa notificación y siempre que no haya obligaciones legales de conservación. Las retenciones legales deberán poder identificar qué datos se conservan, por qué fundamento y hasta qué fecha, sin impedir innecesariamente la eliminación del resto de la información.

Los registros de auditoría necesarios para demostrar cancelación, exportación, notificación y eliminación deberán tratarse conforme a sus propios plazos legales. El esquema físico, la política de archivos y copias, y los mecanismos de borrado verificable se definirán durante la validación del modelo PostgreSQL; esta sección no constituye DDL ni implementación.

## Catálogo online y pedidos web

**Decisión funcional confirmada:** el catálogo se habilita o deshabilita por comercio y cada producto requiere una habilitación explícita de publicación. El modelo deberá permitir conservar la configuración del catálogo y los datos editoriales/publicables del producto (por ejemplo, descripción, fotografías y presentaciones), sin confundirlos con el maestro interno ni publicar automáticamente todo el inventario.

La consulta del catálogo deberá tener un contexto de sucursal o modalidad de atención para resolver precio y disponibilidad. El precio efectivo se obtiene aplicando la excepción vigente de la sucursal seleccionada, si existe, o el precio general del comercio. La disponibilidad informada deberá corresponder al contexto seleccionado y presentarse como información operativa, no como reserva de stock.

El carrito enviado por el cliente crea un **pedido web**, no una venta. El pedido requiere revisión del comercio para verificar disponibilidad y condiciones y ser aceptado o rechazado. El modelo deberá separar pedido, renglones y sus estados del ciclo de vida de ventas, cobros y movimientos de inventario.

Al momento del envío se conservará una instantánea de los datos relevantes mostrados al cliente: producto, presentación, cantidad y precio unitario/importe. Las modificaciones posteriores del catálogo o de las listas de precios no modificarán el pedido recibido. El pedido podrá compartirse por WhatsApp y deberá conservarse también para su administración dentro de NaturalGestion.

El flujo funcional está acordado: pedido web con snapshot, estados e historial; aceptación no crea por sí sola venta/cobro; se confirma modalidad de retiro o envío; reserva opcional solo al aceptar, con plazo predeterminado de 48 horas configurable; propuesta de atención parcial requiere aceptación del cliente; cada entrega parcial puede originar una venta independiente e idempotente. Los casos de uso detallarán excepciones, estados permitidos y el tratamiento de pedidos abiertos al desactivar el catálogo. Esta especificación no constituye tablas ni funcionalidad implementada.

## Modalidad de entrega o retiro de pedidos

El pedido web deberá conservar la modalidad seleccionada por el cliente: retiro en sucursal o envío a domicilio. El comercio podrá habilitar una o ambas modalidades.

Para retiro, el pedido identificará la sucursal seleccionada. Para envío, conservará la dirección y los datos de entrega informados por el cliente. Estos datos deberán quedar asociados al pedido como una instantánea, de modo que cambios posteriores en la ficha del cliente o en la configuración logística no alteren el pedido histórico.

Al aceptar el pedido, el comercio confirma modalidad y condiciones de entrega/retiro. La aceptación no crea por sí sola venta ni cobro. La reserva es opcional y explícita, con vencimiento predeterminado de 48 horas configurable por comercio; la expiración libera cantidades remanentes sin cancelar automáticamente el pedido. Las entregas parciales y su conversión idempotente en ventas independientes se describen en las reglas de pedidos. Esta sección documenta reglas funcionales; no constituye un esquema físico implementado.

La revisión física relacional [REVISION_FISICA_RELACIONAL_PEDIDOS_RESERVAS_CATALOGO_ENTREGAS_PRODUCCION.md](REVISION_FISICA_RELACIONAL_PEDIDOS_RESERVAS_CATALOGO_ENTREGAS_PRODUCCION.md) precisa los contratos tenant-safe y por sucursal para publicaciones, pedidos, propuestas parciales, reservas, entregas, ventas derivadas, cargos de envío, recetas, producción y combos. No agrega entidades: se mantienen las 193 de la matriz maestra. Antes del DDL siguen bloqueados el criterio de asignación del cargo de envío entre entregas parciales y el tratamiento de inventario de los combos. La revisión es documental y no constituye implementación.

## Importaciones de productos, clientes y proveedores

El sistema deberá admitir procesos de importación desde archivos XLSX y CSV para productos, clientes y proveedores. Cada proceso conservará el comercio propietario, usuario ejecutor, fecha/hora, archivo de origen o su huella de identificación, configuración de mapeo de columnas, estado y resumen de resultados.

La ejecución tendrá una etapa de preparación con mapeo de columnas, validación y vista previa antes de confirmar. Se deberán representar los resultados por fila y las acciones aplicadas: creación, actualización, omisión o rechazo. Las detecciones de posibles duplicados deberán quedar visibles para que el usuario aplique la política permitida (omitir o actualizar).

La importación de productos no generará movimientos de inventario ni alterará saldos de stock. La carga de existencias iniciales será un proceso de inventario separado, con sus propias autorizaciones y movimientos auditables.

El diseño deberá permitir registrar errores de validación y conservar trazabilidad del proceso sin cruzar datos entre tenants. Las claves de coincidencia, reglas de actualización por campo, atomicidad o procesamiento por lotes y límites de archivos se concretarán en el diseño técnico. Esta especificación no implica tablas ni procesos implementados.

## Política de actualización de registros importados

El proceso de importación deberá conservar, por registro, la acción propuesta y los campos que se modificarán. Para coincidencias con registros existentes, el usuario podrá elegir omitir el registro o actualizar únicamente los campos mapeados, presentes en el archivo y autorizados para esa ejecución.

Los valores vacíos del archivo no deberán interpretarse como instrucciones de borrado. La limpieza de un campo requerirá una marca/acción explícita del usuario, visible en la vista previa y registrada en la auditoría. Para productos, los campos de precio y stock no se modificarán si no fueron incluidos y autorizados expresamente; la importación no generará movimientos de inventario.

Antes de ejecutar, la interfaz presentará un resumen de altas, actualizaciones, omisiones y limpiezas previstas. El registro de importación deberá permitir reconstruir qué opciones se eligieron y qué campos se aplicaron, respetando el aislamiento por comercio. Esta definición es funcional y no implica implementación.

## Informes y exportaciones

**Decisión confirmada:** NaturalGestion dispondrá de informes de ventas, compras, gastos, stock, clientes, proveedores, caja y Club de Beneficios. Admitirá filtros por período y sucursal y, según el tipo de informe, por producto, categoría, cliente o proveedor. Los resultados podrán consultarse por sucursal o consolidados por comercio, preservando la sucursal de origen de cada operación.

Los informes se podrán imprimir y exportar a PDF y Excel. El modelo deberá permitir consultas trazables sobre los documentos y movimientos de origen, respetando el aislamiento por comercio y los permisos de consulta y exportación, incluidos los alcances de sucursal. Los consolidados serán agregaciones de información identificable; no implicarán fusionar movimientos, cajas ni saldos independientes.

El detalle de indicadores, dimensiones, fórmulas, snapshots, formatos y auditoría de exportaciones se precisará durante los casos de uso y el diseño técnico. Esta sección define requisitos funcionales, no tablas ni código ya implementados.

El diseño físico preliminar de catálogo, parámetros, cortes temporales, cálculos conciliables, ejecución, exportaciones, archivos privados, permisos, RLS y auditoría se especifica en [DICCIONARIO_FISICO_INFORMES_CONSULTAS_EXPORTACIONES.md](DICCIONARIO_FISICO_INFORMES_CONSULTAS_EXPORTACIONES.md). Ese documento desarrolla las entidades `report_runs` y `report_exports`, reutiliza `account_statement_exports` como snapshot especializado y no incorpora programación recurrente a v1.

## Combos, recetas y producción

**Decisión confirmada:** NaturalGestion deberá contemplar combos comerciales compuestos por varios productos y con precio de venta propio, además de recetas que definan ingredientes y cantidades para elaborar productos.

El modelo deberá representar la composición de combos y recetas, sus productos/ingredientes, cantidades y unidades, y las operaciones de producción por sucursal. Una producción confirmada registrará consumos de ingredientes y entrada del producto elaborado. Las mermas y desperdicios se identificarán como cantidades y movimientos trazables, con sus motivos.

El costo del producto elaborado se calculará con los costos vigentes de los ingredientes y el método de valuación seleccionado a nivel comercio, manteniendo el mismo método para todas sus sucursales. Cada operación deberá conservar relaciones entre receta aplicada, ingredientes consumidos, mermas, producto resultante, costo, sucursal, usuario y fecha/hora. Los movimientos confirmados serán inmutables y las correcciones se representarán mediante compensaciones auditadas.

El diseño detallado deberá resolver versionado de recetas, rendimientos, unidades y conversiones, producción parcial, redondeos, permisos y asignación del costo. Esta sección expresa requisitos funcionales y no define todavía tablas definitivas ni código implementado.

## Fotografías y archivos adjuntos

**Decisión confirmada:** el modelo deberá contemplar archivos para fotografías de productos, logotipos e imágenes del comercio, comprobantes de compras y gastos, documentos de clientes y proveedores cuando corresponda, y adjuntos vinculados a operaciones.

Cada archivo deberá pertenecer a un comercio y poder relacionarse, según su uso, con productos, comercio, sucursales, clientes, proveedores o documentos/operaciones. Se deberán conservar metadatos como tipo, nombre, ubicación lógica, tamaño, formato, autoría, fecha de carga y entidad relacionada, sin exponer rutas o identificadores de almacenamiento entre tenants.

Los permisos de lectura, carga y administración se aplicarán también a los archivos. La arquitectura deberá respaldar los objetos y sus metadatos coordinadamente con la base de datos para permitir restauraciones consistentes por comercio. El diseño técnico precisará proveedor y mecanismo de almacenamiento, versionado, límites, retención, eliminación y seguridad. Esta sección expresa requisitos funcionales, no tablas ni código implementados.

## Notificaciones y preferencias de usuario

**Decisión confirmada:** NaturalGestion tendrá un catálogo de eventos notificables y preferencias de recepción por usuario. Los canales iniciales serán la bandeja de notificaciones dentro de la aplicación y el correo electrónico cuando corresponda.

El modelo deberá permitir representar, como mínimo:
- Tipos de evento: stock mínimo/insuficiente; pedidos nuevos y cambios de estado del catálogo; compras pendientes de recepción; vencimientos y pagos de cuentas corrientes; cierres de caja y diferencias de arqueo; vencimiento próximo o efectivo de puntos del Club; vencimiento o problemas de suscripción; alertas administrativas y operativas.
- Notificación generada: comercio (tenant), tipo de evento, entidad y operación de origen, sucursal opcional, destinatarios o regla de destinatarios, fecha/hora de generación, prioridad, contenido y estado.
- Preferencias por usuario: tipos de evento habilitados, canales permitidos y, cuando corresponda, alcance de sucursales. Las preferencias nunca amplían los permisos de acceso.
- Entrega por canal: canal, destinatario lógico, estado (pendiente, enviado/entregado cuando el proveedor lo informe, leído en la aplicación, fallido), fechas, intentos y detalle técnico de error no sensible.
- Identificador idempotente del evento/origen para impedir notificaciones duplicadas ante reintentos.

Las notificaciones deberán quedar aisladas por comercio. Las alertas de sucursal solo podrán consultarlas usuarios autorizados para esa sucursal; las alertas generales del comercio se limitarán a los roles con permisos adecuados. Los eventos del Club conservarán la sucursal de origen cuando corresponda, aunque el programa sea compartido. Las alertas de suscripción se asociarán al comercio y se dirigirán a usuarios con permisos administrativos.

La generación, asignación y entrega deberá ser auditable y procesarse de forma idempotente. Se deberá distinguir el estado de la notificación en la aplicación del estado de entrega del correo electrónico; no se presumirá que un correo fue leído por el solo hecho de haber sido enviado.

No se incorporan por esta decisión WhatsApp, SMS ni push Android. La estructura deberá permitir evaluar canales adicionales en el futuro sin habilitarlos implícitamente.

Esta sección define requisitos conceptuales; las tablas, claves, índices, políticas de retención y mecanismos de entrega se validarán durante el diseño PostgreSQL. No implica implementación.

## Estados y trazabilidad de pedidos del catálogo

**Decisión confirmada:** los pedidos del catálogo deberán representar, como mínimo, los estados recibido, en revisión, aceptado, rechazado, preparando, listo para retirar, en camino, entregado y cancelado. Los estados listo para retirar y en camino corresponden respectivamente a las modalidades de retiro y envío.

El modelo deberá conservar el estado actual y un historial inmutable de transiciones, con pedido, estado anterior y nuevo, actor responsable, fecha/hora, motivo cuando corresponda y origen del cambio. Las transiciones deberán validarse según el flujo y los permisos del actor. Los pedidos rechazados o cancelados conservarán sus motivos y no se eliminarán físicamente.

La aceptación del pedido no creará por sí sola una venta ni un cobro. La conversión a venta será una operación explícita y trazable, con vínculo entre pedido y venta. Se deberán aplicar restricciones transaccionales e idempotencia para evitar conversiones duplicadas. La venta conservará sus propios snapshots económicos y la sucursal correspondiente.

Las reglas funcionales están acordadas: reserva opcional al aceptar el pedido, plazo predeterminado de 48 horas configurable, propuestas parciales con aceptación del cliente y conversión de cada entrega en una venta independiente. La matriz maestra define las entidades conceptuales; los estados excepcionales, constraints y transacciones se precisarán en el DDL revisado. Esta sección no implica implementación.

## Reservas de stock de pedidos

**Decisión confirmada:** la recepción de un pedido del catálogo no genera una reserva automática. Al aceptar el pedido, el comercio podrá optar por reservar las cantidades disponibles.

El modelo deberá distinguir stock físico, stock reservado y stock disponible. Cada reserva deberá vincularse al pedido, comercio, sucursal y renglones/productos, con cantidades, estado, fecha de creación, vencimiento configurable y actor que la confirmó. Se conservará el historial de creación, modificación, liberación, vencimiento y consumo de reservas.

La cancelación o expiración liberará las cantidades comprometidas. Al convertir un pedido a venta, la reserva se consumirá y el movimiento de salida se registrará una sola vez; sin reserva previa, se aplicarán las validaciones de disponibilidad y la política de stock del comercio. Las operaciones deberán usar transacciones e identificadores idempotentes para prevenir reservas, liberaciones o descuentos duplicados y controlar concurrencia.

El modelo deberá permitir definir reservas parciales y registrar faltantes sin alterar silenciosamente cantidades. El plazo predeterminado es de 48 horas, configurable por comercio y uniforme entre sucursales. La renovación requiere confirmación del cliente y registro de actor/fecha/nuevo vencimiento. Las excepciones de modificaciones y concurrencia se detallarán en el diseño técnico. Esta sección expresa requisitos conceptuales y no implica implementación.

## Atención parcial y entregas de pedidos

**Decisión confirmada:** un pedido del catálogo podrá atenderse en forma parcial. El modelo deberá conservar las cantidades originalmente solicitadas, la propuesta de atención parcial del comercio y la aceptación o rechazo expreso del cliente, con fecha/hora y detalle de los renglones/cantidades aceptados.

Se deberán representar una o varias entregas parciales vinculadas al pedido, cada una con sucursal, fecha/hora, responsable y cantidades efectivamente entregadas por renglón. Las cantidades acumuladas entregadas no podrán superar las cantidades acordadas y pendientes. El remanente podrá permanecer pendiente por acuerdo entre las partes o cancelarse mediante una acción explícita con motivo e historial.

La venta se vinculará al pedido y corresponderá únicamente a las cantidades efectivamente entregadas en cada operación de entrega, sin duplicar ventas ni movimientos de stock ante reintentos. El pedido alcanzará el estado entregado cuando no queden cantidades pendientes; si se cancela el remanente, deberá conservarse el detalle de lo entregado y lo cancelado.

Las reservas asociadas se consumirán por cantidades efectivamente entregadas y se liberarán por cantidades canceladas o expiradas. Se requieren controles transaccionales e idempotencia para evitar excedentes y duplicaciones. Los detalles de cardinalidad pedido-entregas-ventas, precios en entregas sucesivas, plazos y estados específicos se validarán en los casos de uso y diseño PostgreSQL. Esta sección define requisitos conceptuales y no implica implementación.

## Conversión de entregas parciales en ventas

Cada entrega parcial podrá originar una venta independiente, relacionada tanto con el pedido original como con la entrega específica. La venta contendrá únicamente las cantidades efectivamente entregadas en esa entrega.

El modelo deberá conservar el precio y snapshot económico confirmado para cada entrega/venta, sin recalcular operaciones ya confirmadas. Los cobros podrán ser totales o parciales conforme al modelo general de cobros. El pedido deberá permitir reconstruir su historial completo de entregas y ventas asociadas.

La relación entre entrega y venta deberá impedir que una misma entrega se convierta más de una vez. Se requieren claves de idempotencia y controles transaccionales para evitar ventas duplicadas y repetición de efectos sobre stock y finanzas ante reintentos. La aceptación del pedido, por sí sola, no crea venta ni cobro.

La cardinalidad definitiva, restricciones únicas y estrategia transaccional se precisarán durante el diseño PostgreSQL. Esta sección establece requisitos conceptuales, no implementación.

## Vencimiento y renovación de reservas de stock

Las reservas de stock para pedidos del catálogo deberán conservar fecha/hora de creación, vencimiento vigente, sucursal, cantidades por producto, estado e historial de renovaciones y liberaciones. El plazo predeterminado será de 48 horas, configurable a nivel comercio y común a sus sucursales.

El sistema deberá soportar avisos previos al vencimiento. Una renovación requerirá confirmación del cliente de que mantiene el pedido y deberá registrar quién la realizó, cuándo y el nuevo vencimiento.

Al expirar una reserva, el sistema liberará automáticamente las cantidades aún reservadas. La expiración y liberación deberán ser transaccionales e idempotentes. El vencimiento de la reserva no cambiará por sí solo el estado del pedido ni lo cancelará; el pedido podrá permanecer pendiente de revisión.

El modelo deberá distinguir cantidades reservadas, consumidas por entregas/ventas y liberadas por cancelación o expiración, manteniendo trazabilidad por sucursal y producto. El diseño técnico definirá programación de avisos y mecanismos de concurrencia, respetando el plazo de 48 horas, la renovación confirmada y la liberación idempotente del remanente. Esta sección establece requisitos conceptuales y no implica implementación.

## Configuración de costos de envío

El modelo deberá permitir configurar por comercio modalidades de envío gratuito, tarifa fija por pedido, tarifas por zona, envío gratuito a partir de un importe mínimo de compra y condiciones particulares por sucursal.

El costo de envío se representará separado de los importes de productos. Cada pedido conservará un snapshot de la modalidad, tarifa, zona, mínimo y condiciones aplicadas al momento de informar/confirmar el pedido, para que cambios posteriores de configuración no alteren operaciones existentes.

Cuando un pedido se atienda parcialmente y origine varias ventas, el importe de envío deberá mantenerse trazable y no duplicarse automáticamente en cada venta. El criterio de asignación entre entregas/ventas parciales, junto con vigencias, rangos de zonas, acumulación de mínimos y excepciones, se precisará en los casos de uso y diseño PostgreSQL. Esta sección expresa requisitos conceptuales y no implica implementación.


## Requisito de modelo: validación y conflictos de ventas offline

El modelo físico deberá permitir conservar, para cada venta originada offline, el identificador idempotente, dispositivo, usuario/membresía, comercio, sucursal, secuencia local, fecha/hora del dispositivo, versión de política y versión/fecha de stock local utilizadas al validar. La cola de sincronización deberá distinguir pendiente, procesando, sincronizada, conflicto/revisión y rechazada, con historial de intentos y resultados.

La aceptación de una venta con bloqueo de stock activo deberá realizarse en una transacción que serialice o controle la concurrencia sobre los saldos de los productos/sucursal afectados. Si la disponibilidad vigente es insuficiente, se registrará un conflicto de sincronización sin confirmar la venta ni generar movimientos financieros o de inventario. La resolución autorizada deberá quedar auditada y ser idempotente. No se permite descartar la operación local ni aplicar parcialmente sus efectos.

La operación conservará el snapshot de precio y el stock observado en el dispositivo; el snapshot de precio no se recalcula al sincronizar. Si la política del comercio permite stock negativo, la venta se procesa conforme a esa regla. El diseño DDL deberá definir las restricciones, bloqueos/aislamiento transaccional y relaciones necesarias; este requisito no constituye implementación.


## Requisitos del modelo: sesiones de caja offline

La apertura requiere conexión y confirmación del servidor. La exclusividad se aplica por caja, no por dispositivo. Una sesión abierta y confirmada puede recibir ventas/cobros offline conforme a los permisos y reglas del dominio de ventas.

El cierre offline conserva arqueo declarado, dispositivo, usuario, sesión, secuencia local final y marcas temporales del dispositivo/servidor. El servidor procesa primero los movimientos pendientes de esa sesión en orden lógico e idempotente, determina un corte consistente y registra el cierre. Hasta que el cierre quede procesado, no puede abrirse otra sesión para esa caja.

Los movimientos locales pendientes, cierres pendientes y conflictos se conservan; no se descartan ni aplican parcialmente. Si faltan movimientos, hay secuencias incompatibles o el arqueo requiere revisión, el cierre queda en estado de conciliación y bloquea la nueva apertura. Cada transición conserva evento auditable. Los movimientos manuales, gastos, pagos a proveedores, transferencias, arqueos extraordinarios, liquidaciones y reaperturas no se encolan offline en v1.

El contrato físico completo está en [DICCIONARIO_FISICO_CAJAS_FONDOS_ARQUEOS.md](DICCIONARIO_FISICO_CAJAS_FONDOS_ARQUEOS.md).


## Requisitos del modelo: vigencia de suscripción y operaciones offline

El modelo deberá conservar el historial de estados de suscripción, períodos de vigencia, suspensiones, reactivaciones, motivo/categoría, fecha efectiva, fecha de registro y actor/proceso que realizó el cambio. La última confirmación de estado entregada a cada dispositivo deberá poder identificarse con versión, fecha/hora de emisión y vigencia de la política de gracia.

Cada operación offline deberá conservar fecha/hora declarada por el dispositivo, secuencia local, dispositivo, usuario, comercio, sucursal y fecha/hora de recepción del servidor. El servidor deberá poder evaluar la operación contra el estado de suscripción efectivo en el momento relevante, diferenciando operaciones ya registradas antes de una suspensión de las nuevas operaciones intentadas después de que el dispositivo recibió el bloqueo.

La política aprobada establece un máximo de 72 horas desde la última confirmación válida para crear nuevas operaciones offline. Cumplido ese plazo, el cliente bloquea nuevas operaciones hasta verificar online. Las operaciones previamente encoladas se conservan y se someten a validación; no se eliminan por el bloqueo. El esquema deberá soportar auditoría de decisiones, rechazos, conflictos y reactivaciones, así como detección de desvíos del reloj del dispositivo. Estos requisitos no constituyen DDL ni implementación.


## Requisitos del modelo: reversión de puntos y saldo negativo

El ledger del Club deberá soportar movimientos de acreditación, consumo, vencimiento, ajuste y reversión, con referencias explícitas a la venta, anulación y movimiento original. Los lotes de acreditación conservarán cantidad original, remanente disponible, cantidad consumida, cantidad revertida, vencimiento y estado; los eventos no modificarán destructivamente los asientos anteriores.

El modelo deberá representar saldo negativo/deuda de puntos cuando una reversión no pueda recuperar puntos ya consumidos. Las acreditaciones futuras deberán aplicarse primero a cancelar esa deuda; únicamente el excedente se asignará a un lote disponible nuevo, conservando la fecha de acreditación y el plazo de vencimiento aplicable. Los puntos vencidos no se reactivarán por la anulación de la venta que los originó.

La reversión deberá ser idempotente y transaccional, con restricción que impida revertir más de una vez la misma porción de acreditación. Para anulaciones parciales, el modelo deberá vincular cantidades/renglones anulados con la porción de puntos revertida. Cada evento conservará comercio, socio, sucursal, usuario/proceso, fecha/hora, motivo, operación origen y referencia compensatoria. Los cálculos y restricciones de consistencia se concretarán en el DDL; estos requisitos no constituyen implementación.


## Requisitos del modelo: regularización del stock negativo con promedio ponderado

El modelo deberá conservar por producto y sucursal el método de costeo aplicable (heredado del comercio), el último promedio válido, los costos provisionales asignados a salidas con stock negativo y los movimientos de recepción que regularizan esos saldos. Cada venta conservará su snapshot de costo, sin recalcularse al recibir mercadería posteriormente.

La recepción deberá poder descomponerse en cantidad aplicada a cubrir el saldo negativo y cantidad excedente que ingresa al stock positivo. Para la porción que cubre el negativo se registrará un ajuste de costo calculado contra el costo provisional de las salidas que generaron el faltante. El ajuste tendrá referencias a la recepción, al producto/sucursal y a los movimientos o conjunto de salidas regularizados, además de importe, moneda, fecha, autoría y clave idempotente. No se modificarán los asientos históricos.

El excedente ingresará al stock positivo y participará en el cálculo del nuevo promedio ponderado móvil. El esquema deberá permitir conciliar: cantidad negativa cubierta, costo provisional asociado, costo de recepción, diferencia ajustada, cantidad positiva resultante y nuevo costo promedio. Los ajustes no podrán duplicarse ante reintentos ni quedar parcialmente aplicados. Los informes deberán separar el ajuste de costo del margen histórico de las ventas. Estos requisitos no constituyen DDL ni implementación.


## Requisitos del modelo: costeo y conciliación de transferencias

El modelo deberá conservar por línea de transferencia el producto, cantidad despachada, costo unitario contable de origen, moneda y snapshot de valuación al momento del despacho. La recepción registrará cantidades efectivamente recibidas, incluso en varias recepciones parciales, y valorizará el ingreso a destino con el costo de origen transportado, sin sustituirlo por el promedio preexistente en destino.

Los gastos de transporte se registrarán como entidades/conceptos separados, relacionados con la transferencia. Cuando se capitalicen, deberá guardarse el criterio de distribución seleccionado para esa operación (importe, cantidad o peso), la base por línea y el importe asignado. El esquema debe permitir distinguir gasto no capitalizado de costo adicional distribuido.

Las diferencias entre despacho y recepción deberán quedar representadas mediante registros trazables de cantidad, tipo (faltante, daño, pérdida u otra diferencia), motivo, sucursales, fechas y responsable cuando corresponda. La cantidad efectivamente recibida será la única que genere ingreso de stock en destino; las cantidades pendientes continuarán en tránsito hasta su recepción o resolución. Debe poder conciliarse cantidad despachada = cantidad recibida + cantidad pendiente/resuelta como diferencia, evitando duplicaciones en reintentos.

El modelo deberá soportar auditoría e idempotencia para despacho, recepciones parciales, gastos, prorrateos, diferencias y resoluciones. Estos requisitos son especificación funcional y no constituyen DDL ni implementación.


## Moneda funcional y alcance multimoneda

Cada comercio configura una moneda funcional principal; ARS es el valor inicial predeterminado para comercios argentinos. En la primera versión, las operaciones de ventas, compras, caja y cuentas corrientes se registran en esa moneda. Los documentos almacenan código de moneda e importes originales como snapshots inmutables.

La primera versión no admite transacciones multimoneda dentro del mismo comercio, conversión automática ni contabilización de diferencias de cambio. El esquema debe evitar asumir que todos los importes futuros serán ARS y dejar espacio para una ampliación posterior. El cambio de moneda funcional exige un procedimiento autorizado, auditado y con vigencia; no reexpresa documentos ni saldos históricos automáticamente.

La escala de cantidades, importes, precios unitarios y redondeos se definirá por moneda y tipo de dato en el diccionario físico previo al DDL. No se debe asumir que todos los valores monetarios tienen siempre dos decimales.

## Precisión numérica y monetaria

**Decisión confirmada:** el modelo deberá separar precisión de cantidades, precisión interna de precios/costos y escala monetaria de importes. Para ARS, el redondeo comercial se aplica a precios unitarios, importes de renglón y totales al múltiplo de $0,50 más cercano, con empates hacia arriba. Para otras monedas se aplica el redondeo a su escala monetaria habitual, con empates hacia arriba.

- Cantidades: precisión definida por unidad de medida; referencia inicial de hasta 3 decimales para peso y volumen, admitiendo mayor precisión interna cuando corresponda.
- Precios y costos unitarios: hasta 4 decimales internos como referencia inicial, sin truncamiento y con posibilidad de ampliar precisión.
- Importes monetarios: para ARS, precios unitarios, importes de renglón y totales se redondean al múltiplo de $0,50 más cercano (empates hacia arriba); para otras monedas, al valor representable más cercano según su escala habitual (empates hacia arriba).
- Los cálculos intermedios conservarán precisión suficiente. El redondeo se aplicará en límites de cálculo/documento definidos de forma uniforme.
- Los snapshots de documentos deben preservar cantidad, precio/costo unitario, descuentos, impuestos, moneda e importes efectivamente aplicados, de modo que cambios posteriores no reescriban historia.

Antes del DDL se deberán formalizar el tratamiento de descuentos e impuestos, los ajustes de conciliación y las tolerancias. La secuencia funcional aprobada es redondear el precio unitario, luego el importe de cada renglón y finalmente el total del documento; cualquier ajuste necesario para conciliar detalle y cabecera deberá quedar explícito. Los tipos SQL y escalas definitivos se elegirán en el diccionario físico, evitando tipos binarios aproximados para importes financieros.

## Descuentos, bases imponibles e impuestos

**Decisión funcional confirmada:**

- Descuento de renglón: se aplica directamente al renglón correspondiente.
- Descuento general: se distribuye proporcionalmente entre los renglones según sus importes anteriores al descuento general. El modelo debe conservar el importe total del descuento y su asignación por renglón.
- Base imponible: se calcula después de los descuentos asignados.
- Impuestos: se calculan por renglón, de acuerdo con la categoría fiscal, tasa y condición aplicables.
- Redondeo: se aplica la regla comercial confirmada a precios unitarios, importes de renglón y totales; ARS a múltiplos de $0,50 con empates hacia arriba y otras monedas según su escala habitual.
- Snapshot: cada documento confirmado conserva importes originales, descuentos de renglón, descuento general distribuido, base imponible, categoría/tasa/condición fiscal, importe de impuesto y total resultante. Las modificaciones posteriores de listas, tasas o configuración no alteran históricos.

El modelo relacional deberá permitir varias categorías/tasas por documento y renglón, conservar la versión de la regla fiscal aplicada y registrar ajustes explícitos de conciliación. Tasas, exenciones y reglas fiscales serán parametrizadas por jurisdicción; no se codifican alícuotas ni se declara cumplimiento fiscal hasta validar requisitos legales y de comprobantes.

### Algoritmo de asignación del descuento general — mayores restos

**Decisión confirmada:** la asignación proporcional se resolverá mediante el método de mayores restos, operando en unidades de la escala mínima de redondeo de la moneda:

- Calcular cuotas proporcionales exactas a partir de los importes de renglón anteriores al descuento general.
- Asignar inicialmente a cada renglón la parte entera de su cuota en unidades de redondeo.
- Distribuir las unidades que resten a los renglones con mayores restos fraccionarios.
- Resolver empates por el orden original de los renglones.
- Garantizar que la suma de las asignaciones por renglón sea exactamente igual al descuento general de cabecera.

El documento debe persistir el descuento total, la asignación final por renglón y el orden utilizado para resolver empates. El algoritmo y su precisión intermedia deben ser iguales en servidor y Android para evitar divergencias.

## Alcance de documentos fiscales en v1 (decisión confirmada)

En la primera versión solo se emitirán documentos internos de gestión. No se implementarán comprobantes fiscales electrónicos, numeración fiscal autorizada, CAE/CAI ni integración con ARCA. Los tipos documentales internos deberán distinguirse técnicamente de cualquier futuro tipo fiscal y mostrarse claramente como no fiscales.

El modelo podrá conservar descuentos, bases e impuestos informativos/administrativos cuando sean necesarios para la gestión comercial, pero no deberá etiquetar esos registros como comprobantes fiscales ni afirmar validez tributaria. Una futura integración fiscal requerirá entidades, numeración, estados, respuestas del organismo, contingencias y auditoría específicas, previa validación normativa.

## Medios de pago y habilitación por sucursal

**Decisión confirmada:** el comercio administra un catálogo común de medios de pago y cada medio puede habilitarse o deshabilitarse por sucursal. El catálogo inicial contempla efectivo, transferencia bancaria, tarjeta de débito, tarjeta de crédito, billeteras virtuales y medios personalizados por el comercio.

El modelo relacional deberá separar como mínimo:

- Definición del medio de pago a nivel comercio.
- Habilitación/configuración del medio por sucursal.
- Aplicaciones de pago a ventas, compras, cobros, devoluciones u otras obligaciones, con snapshots del medio e importe utilizados.
- Movimientos de caja y, cuando corresponda, referencias a cuentas, liquidaciones y conciliaciones.

Una operación histórica conserva el medio y condiciones efectivamente utilizados aunque luego se deshabilite o modifique su configuración. El estado “cobrado” no implica por sí solo que una liquidación de tarjeta o billetera haya sido acreditada en banco; el modelo debe permitir registrar esa etapa separadamente.


## Cobros múltiples, aplicaciones, anticipos y saldos de clientes (decisión confirmada)

Una venta admite múltiples pagos y cada pago puede utilizar un medio distinto. El modelo debe separar al menos:
- **Pago recibido:** hecho financiero independiente, con importe, fecha, moneda funcional, medio y snapshot de sus condiciones, sucursal, usuario y referencia idempotente.
- **Aplicación de pago:** asignación total o parcial de un pago a una venta u obligación. Permite que un pago cubra varias ventas y que una venta reciba varios pagos, sin duplicar el registro financiero.
- **Anticipo/saldo a favor:** parte de un pago recibido que todavía no fue aplicada. Debe conservar titular, origen, saldo disponible y movimientos de aplicación/reversión.
- **Saldo pendiente:** importe documental todavía no cancelado, derivado de las aplicaciones y créditos válidos; no es un importe editable independiente.

Las restricciones transaccionales impedirán aplicar más importe del disponible del pago/anticipo y más importe que el saldo de la obligación, excepto excedentes expresamente convertidos en crédito del cliente. Las aplicaciones parciales y múltiples serán válidas. Toda reversión conservará el pago y la aplicación originales y generará compensaciones auditables. La condición de la venta se deriva: sin aplicaciones = pendiente; aplicación parcial = parcialmente pagada; saldo cero = pagada.



## Decisión confirmada: uso de anticipos y saldos a favor de clientes

Los anticipos y créditos no aplicados solo podrán utilizarse para futuras compras del mismo cliente dentro del mismo comercio. No serán reembolsables en efectivo, transferibles a otro cliente ni convertibles en movimientos de salida de caja. El modelo conservará el pago/anticipo original y sus aplicaciones como registros separados; el saldo disponible será una proyección del crédito recibido menos sus aplicaciones y reversiones válidas. Cada aplicación deberá referenciar el documento de compra/venta de destino, importe, fecha, usuario y sucursal. El crédito no utilizado permanece en la cuenta corriente del cliente.



## Aclaración confirmada: aplicación limitada al total de la compra

La aplicación de crédito de cliente se realizará por el menor valor entre el saldo a favor disponible y el importe pendiente de la compra. Si queda crédito sin utilizar, continuará disponible en la cuenta corriente del cliente para futuras compras. No se permitirá aplicar crédito por encima del importe de la compra ni generar un saldo negativo artificial en el documento de destino. La aplicación y el saldo remanente se registran de forma transaccional y auditable.



## Decisión confirmada: pagos mixtos por documento de compra

El modelo admitirá múltiples componentes de cancelación para una misma compra: aplicación de crédito/anticipo del cliente y uno o varios pagos nuevos con distintos medios. Las aplicaciones de crédito y los pagos recibidos seguirán siendo entidades relacionadas pero diferenciadas. La suma de las aplicaciones y pagos imputados no podrá superar el saldo pendiente del documento. Cada componente conservará su snapshot del medio de pago y su trazabilidad; el remanente de crédito no aplicado continuará disponible para el cliente.



## Decisión confirmada: cuenta corriente de clientes y ventas sin pago inicial

El modelo permitirá confirmar una venta sin pagos ni aplicaciones de crédito al momento de emitirla. El total pendiente se registrará en la cuenta corriente del cliente y se reducirá mediante cobros/aplicaciones posteriores. Debe distinguirse el documento de venta, el saldo de cuenta por cobrar, los pagos recibidos y las aplicaciones de esos pagos. Se conservarán snapshots del documento y un ledger auditable; el estado de cancelación se deriva de importes aplicados y reversiones válidas. Los límites, autorizaciones y evaluación de crédito quedan sujetos a configuración y definición posterior.


## Decisión confirmada: límite de crédito por cliente y autorización excepcional

El modelo contempla un límite de deuda configurable por comercio y cliente, compartido entre todas las sucursales. La exposición crediticia debe calcularse sobre la cuenta corriente consolidada del cliente dentro del comercio, sumando obligaciones pendientes y descontando pagos y créditos válidamente aplicados.

La confirmación de una venta que alcance o supere el límite requiere un permiso especial. Sin ese permiso, el sistema bloquea la venta a crédito; con autorización, permite la excepción sin modificar el límite permanente. Debe existir un registro auditable de autorización vinculado a la venta, con autorizador, fecha/hora, sucursal, límite vigente, exposición previa y posterior e importe financiado. El control de límite y la confirmación de la venta deben ser atómicos para evitar que operaciones concurrentes en sucursales distintas excedan el límite sin autorización.

A nivel relacional deberán modelarse la política/límite por cliente y comercio, los permisos de excepción y los eventos de autorización. La estructura física, las restricciones y el aislamiento transaccional se definirán en el diccionario físico; no se presupone DDL implementado.

El diseño físico de políticas, exposición consolidada y autorizaciones puntuales se desarrolla en [DICCIONARIO_FISICO_VENTAS_CLIENTES_COBROS.md](DICCIONARIO_FISICO_VENTAS_CLIENTES_COBROS.md).

## Aclaración confirmada: límite general y límite particular por cliente

El modelo permitirá configurar un límite de crédito general a nivel comercio y, opcionalmente, un límite particular para cada cliente. El límite efectivo será el particular cuando exista; de lo contrario, se aplicará el límite general del comercio. Los límites particulares no se modificarán cuando cambie el general. Debe conservarse la indicación de origen del límite efectivo (heredado o personalizado) y el historial de cambios, con autor, fecha de vigencia y motivo cuando corresponda. La política es común a todas las sucursales y se integra con el bloqueo y las excepciones autorizadas ya aprobados.


## Decisión confirmada: política de vencimientos y deuda vencida

El modelo contemplará un plazo general de vencimiento por comercio y plazos particulares opcionales por cliente. El plazo efectivo será el particular vigente si existe; en caso contrario, el general del comercio. Debe persistirse el plazo aplicado y la fecha de vencimiento como snapshot de cada saldo/documento financiado, de modo que los cambios posteriores de configuración no alteren vencimientos históricos. La resolución del plazo debe conservar origen (heredado o personalizado), vigencia e historial.

La existencia de deuda vencida bloqueará nuevas ventas financiadas del cliente en el ámbito consolidado del comercio. Las ventas de contado quedan fuera de este bloqueo. Se modelarán permisos y eventos de excepción puntual, vinculados a la venta y con datos de auditoría (autorizador, fecha/hora del servidor, motivo, comercio, sucursal y deuda vencida considerada). La comprobación de deuda vencida, la autorización y la confirmación de la venta deberán ser atómicas y seguras ante concurrencia entre sucursales. No se aceptará una excepción offline sin validación del servidor.



## Aclaración confirmada: herencia del período de gracia

El modelo contempla un período de gracia general por comercio y una sobrescritura opcional por cliente. El período efectivo será el particular vigente si existe; en caso contrario, el general. Debe conservarse origen, historial y vigencias. El período de gracia no altera el vencimiento contractual/documental almacenado en cada saldo; se aplica como política para determinar la condición de deuda vencida y el bloqueo de nuevas ventas financiadas.


## Aclaración confirmada: días corridos

Los días del período de gracia se computarán como días corridos, incluyendo fines de semana y feriados. La fecha de vencimiento original permanece inalterada; el período se utiliza únicamente para determinar la condición de deuda vencida y el bloqueo de nuevas ventas financiadas.


## Aclaración confirmada: límite temporal de la mora

La deuda pasa a considerarse vencida al finalizar el último día de gracia; el bloqueo de nuevas ventas financiadas comienza desde el día calendario siguiente. El cálculo deberá ser consistente con la zona horaria del comercio y basarse en tiempo del servidor, no en el reloj local del dispositivo.


## Decisión confirmada: informe de deuda vencida

Se incluirá un informe de clientes con deuda vencida. Como mínimo, deberá exponer cliente, saldo vencido, días de atraso y sucursal de origen por cada saldo/documento. Deberá poder presentar el detalle por origen y el total consolidado del cliente a nivel comercio. El cálculo de días de atraso se basará en la fecha efectiva desde la que la deuda se considera vencida según el vencimiento y el período de gracia aplicados, usando la zona horaria y fecha del servidor. Los permisos determinarán qué sucursales y totales consolidados puede consultar cada usuario.


## Decisión confirmada: estado de cuenta individual

Se podrá generar un estado de cuenta por cliente para impresión y envío. El estado de cuenta reflejará cronológicamente compras/ventas financiadas, pagos/cobranzas, aplicaciones de pagos y créditos, fechas de operación y vencimiento, importes originales, importes aplicados y saldos pendientes. Diferenciará saldos no vencidos y vencidos, calculará días de atraso según las reglas de vencimiento y gracia vigentes para cada saldo y señalará la sucursal de origen. Permitirá vista consolidada del comercio y detalle por sucursal, sujeto a permisos. La emisión deberá preservar una referencia temporal y los datos mostrados para su trazabilidad; los canales de envío quedan por definir.


## Aclaración confirmada: rango de fechas del estado de cuenta

El estado de cuenta admitirá selección de fecha desde y hasta. Incluirá los movimientos cuya fecha de contabilización corresponda al período seleccionado y expondrá el saldo inicial (saldo acumulado anterior al inicio), los movimientos del período y el saldo final a la fecha de corte. La consulta debe calcular saldos con base en movimientos y aplicaciones contabilizados, sin perder la trazabilidad de sucursal ni duplicar pagos.


## Aclaración confirmada: exportación del estado de cuenta

La salida del estado de cuenta soportará impresión, PDF y Excel. Cada salida reflejará exactamente los filtros y el rango de fechas seleccionados, el alcance por sucursal o consolidado, el saldo inicial, los movimientos y el saldo final. La generación deberá registrar usuario y fecha/hora para trazabilidad.


## Decisión confirmada: envío WhatsApp sujeto a aprobación

El estado de cuenta podrá enviarse directamente por WhatsApp, siempre con aprobación explícita previa. Antes de ejecutar el envío, la interfaz presentará una vista previa y confirmará destinatario/número, período, alcance de sucursales y contenido/importes. Debe conservarse un registro auditable del intento y resultado: usuario que aprobó, fecha/hora del servidor, destinatario, documento/versión enviada, canal y estado de entrega informado por la integración. Sin aprobación no se invoca el envío. La integración/proveedor específico queda por seleccionar.

## Decisión confirmada: recordatorios de vencimiento por WhatsApp con aprobación por mensaje

El modelo deberá representar recordatorios de deuda próxima a vencer en estados diferenciados (por ejemplo: preparado/pendiente de aprobación, aprobado, cancelado/rechazado, enviado y error). La preparación no constituye autorización de envío. Cada mensaje requiere una aprobación individual y explícita de un usuario con permiso; una configuración general del comercio no puede aprobar mensajes en lote ni habilitar envíos automáticos.

Se deberán conservar, como mínimo, cliente, comercio/sucursal de alcance, saldo/documento y vencimiento relacionado, destinatario y número revisados, contenido o versión del mensaje, estado, usuario y timestamp de aprobación, datos de envío y resultado del proveedor. Deben existir claves de idempotencia y trazabilidad de reintentos. Sin aprobación registrada no podrá ejecutarse el envío. La estructura física, proveedor e integración quedan pendientes; no hay tablas ni integración implementadas.
## Aclaración confirmada: primer recordatorio tres días antes del vencimiento

El sistema preparará el primer aviso de deuda próxima a vencer con una anticipación de tres días corridos respecto de la fecha de vencimiento. El aviso quedará pendiente de revisión y aprobación individual; esta anticipación no habilita el envío automático. La zona horaria del comercio y la fecha de vencimiento registrada serán la referencia para determinar cuándo preparar el aviso.
## Aclaración confirmada: segundo recordatorio en la fecha de vencimiento

Si el saldo continúa pendiente, el sistema preparará un segundo aviso en la propia fecha de vencimiento. Este aviso también quedará pendiente de revisión y aprobación individual; no se enviará automáticamente. Debe distinguirse de un aviso de deuda vencida: la fecha de vencimiento no implica por sí sola que haya terminado el período de gracia configurado ni que se active el bloqueo por mora. Se conservarán la fecha de preparación, el estado del saldo evaluado y la trazabilidad del aviso.
## Decisión confirmada: no generar un tercer aviso al finalizar el período de gracia

No se preparará un tercer recordatorio cuando termine el período de gracia y la deuda pase a considerarse vencida. El esquema de avisos de vencimiento queda limitado a dos instancias: una tres días corridos antes y otra en la fecha de vencimiento, ambas sujetas a aprobación individual previa. La mora y sus efectos operativos (incluido el bloqueo de nuevas ventas a crédito según las reglas aprobadas) se siguen calculando independientemente de estos avisos.
## Requisito confirmado: entidad de promesa de pago

El modelo deberá permitir registrar promesas de pago por cliente y comercio, con importe comprometido, fecha prevista, fecha/hora de registro, usuario que la registró, observaciones y estado. Deberá admitir la asociación opcional con uno o varios saldos/documentos pendientes y conservar el historial de cambios de estado. Una promesa no se contabiliza como pago, aplicación ni movimiento de caja y no reduce el saldo de la cuenta corriente. La semántica de promesas parciales, incumplidas y su efecto sobre reglas de crédito queda pendiente de decisión. No hay tabla implementada.

El diseño físico de promesas, asociaciones y eventos se desarrolla en [DICCIONARIO_FISICO_VENTAS_CLIENTES_COBROS.md](DICCIONARIO_FISICO_VENTAS_CLIENTES_COBROS.md).

## Aclaración confirmada: promesa incumplida sin alerta automática

El vencimiento de la fecha prevista de una promesa no generará por sí mismo una alerta automática ni un movimiento financiero. El modelo deberá conservar el estado de la promesa y permitir su consulta/seguimiento por usuarios autorizados. El estado de promesa incumplida es informativo: no reduce ni incrementa saldos, no cambia el vencimiento de los documentos asociados y no altera el cálculo de mora o bloqueo de crédito. Los cobros y sus aplicaciones siguen siendo los únicos eventos que reducen la cuenta por cobrar.

Esta definición es documental; no implica DDL ni implementación.


## Decisión confirmada: unicidad de promesa activa por cliente

Dentro de cada comercio, un cliente podrá tener como máximo una promesa de pago en estado activo. El modelo físico deberá permitir identificar inequívocamente las promesas activas y proteger esta regla ante altas concurrentes, preferentemente mediante una restricción/índice único parcial o un mecanismo transaccional equivalente, considerando el ámbito comercio-cliente. Las promesas históricas se conservan. La definición exacta de los estados terminales que liberan la unicidad queda pendiente.

Esta regla es documental; no implica DDL implementado.


## Decisión confirmada: transición automática a promesa incumplida

Al alcanzar la fecha prevista de una promesa sin que exista un pago correspondiente registrado y aplicado, el sistema deberá transicionar su estado a «Incumplida». Este estado será terminal a efectos de la unicidad de promesa activa y permitirá crear otra promesa para el mismo cliente. El proceso automático deberá ser idempotente, auditable y seguro ante concurrencia con el registro de pagos o nuevas promesas. No deberá crear pagos, aplicaciones, movimientos de caja ni alertas, ni modificar saldos o snapshots de vencimiento de los documentos asociados.

Antes del DDL deberán precisarse la zona horaria de evaluación, el instante de corte de la fecha prevista y cómo se determina el pago correspondiente cuando la promesa esté asociada a varios documentos o exista un pago parcial. Esta definición es documental; no implica DDL ni implementación.


## Decisión confirmada: cumplimiento por pago íntegro del importe prometido

El estado «Cumplida» solo podrá asignarse cuando la suma de los pagos reales válidamente registrados y aplicados a la promesa alcance el importe total comprometido. Los pagos parciales no cumplen la promesa ni liberan el cupo de promesa activa. Si llega la fecha prevista y el importe comprometido no está totalmente cubierto, la promesa transiciona a «Incumplida», aunque existan pagos parciales. Cada pago parcial conserva su registro y aplicación independiente y reduce la cuenta por cobrar únicamente por el importe efectivamente cobrado. El importe comprometido original de la promesa se conserva como dato histórico.

El diseño físico deberá definir cómo vincular e imputar pagos a una promesa, especialmente cuando esta se asocie a varios documentos, y cómo evitar doble contabilización entre pagos y aplicaciones. Esta definición es documental; no implica DDL ni implementación.

## Aclaración confirmada: asociación múltiple de documentos a una promesa

Una promesa de pago puede relacionarse con múltiples saldos/documentos pendientes del mismo cliente y comercio, potencialmente originados en distintas sucursales. El modelo lógico deberá representar esta relación mediante una asociación de detalle entre la promesa y cada documento/saldo incluido, con integridad referencial que impida vincular documentos de otro cliente o comercio. La promesa conserva un importe comprometido único y una fecha prevista única; la asociación no constituye una aplicación financiera. Los pagos reales y sus aplicaciones permanecen en sus entidades propias. Para determinar el cumplimiento, el modelo deberá poder conciliar el importe comprometido contra cobros reales efectivamente aplicados a los documentos asociados, sin contar dos veces un pago. Esta definición es documental; no implica DDL ni tablas implementadas.

## Aclaración confirmada: imputación global de pagos a una promesa con varios documentos

Cuando una promesa esté asociada a varias deudas o documentos pendientes del mismo cliente, no se fijará de antemano un importe comprometido individual para cada documento. La promesa tendrá un único importe total comprometido. Para evaluar su cumplimiento se computarán los pagos reales efectivamente registrados y aplicados a cualquiera de los documentos asociados, hasta alcanzar ese importe total.

Cada pago solo podrá computarse una vez, aunque se distribuya entre varios documentos. Los pagos aplicados a documentos no asociados a la promesa no computarán para ella. La imputación financiera seguirá las reglas generales de pagos y aplicaciones: esta regla solo determina el seguimiento del compromiso y no altera la distribución real del cobro, los saldos, ni los vencimientos de los documentos.

La promesa se marcará «Cumplida» únicamente cuando la suma de pagos computables alcance el 100 % del importe comprometido. Los pagos parciales mantienen la promesa activa; si llega la fecha prevista y queda cualquier parte del compromiso sin cubrir, pasará a «Incumplida» según las reglas ya aprobadas. El importe comprometido histórico no se reduce ni se redistribuye por pagos parciales.

Pruebas previas al DDL: pagos aplicados a uno o varios documentos asociados; pagos mixtos y parciales; pagos aplicados a documentos no asociados; pagos distribuidos entre varios documentos sin doble cómputo; pago total concurrente con la transición por fecha; y compromiso superior o inferior al total de las deudas asociadas. Esta aclaración es documental y no implica DDL ni implementación.

## Aclaración confirmada: corte de vencimiento de promesas por fecha local del comercio

La promesa permanecerá vigente durante todo el día calendario de su fecha prevista. Si al finalizar ese día todavía no se ha cubierto el 100 % del importe comprometido mediante pagos reales computables y aplicados a los documentos asociados, pasará automáticamente al estado «Incumplida». El corte se determinará usando la zona horaria configurada para el comercio y el tiempo autoritativo del servidor, no el reloj local del dispositivo.

El proceso deberá coordinarse de forma segura con pagos que se registren cerca del instante de corte: un pago válido contabilizado dentro del día previsto deberá poder completar la promesa; después del corte, la transición a «Incumplida» deberá ser consistente e idempotente. Se conservarán fecha/hora de transición, estado previo y trazabilidad. Esta regla no altera vencimientos de las deudas, mora, saldos ni bloqueos de crédito. Es una decisión documental y no implica DDL ni lógica implementada.

## Decisión confirmada: cancelación manual de promesas activas

Un usuario que cuente con el permiso correspondiente podrá cancelar manualmente una promesa de pago que todavía esté activa. La cancelación deberá registrar como mínimo el usuario responsable, fecha y hora del servidor, motivo y referencia a la promesa. La operación quedará auditada y no eliminará ni modificará el historial previo.

La promesa cancelada pasará a un estado terminal «Cancelada», dejará de ocupar el cupo de única promesa activa del cliente en el comercio y permitirá registrar una nueva promesa. No se considerará cumplida ni incumplida. La cancelación no genera pagos, aplicaciones, movimientos de caja ni notificaciones, y no altera deudas, saldos, vencimientos, mora ni bloqueos de crédito.

La autorización se validará en servidor. La cancelación y el alta concurrente de otra promesa deberán coordinarse transaccionalmente para impedir dos promesas activas simultáneas. También deberá impedirse cancelar una promesa ya cumplida, incumplida o cancelada; cualquier corrección excepcional deberá resolverse mediante un procedimiento autorizado y auditado, no reescribiendo el historial. Esta decisión es documental y no implica DDL ni implementación.

## Aclaración confirmada: autorización individual para cancelar promesas

La cancelación manual de una promesa activa requerirá la autorización de un solo usuario que tenga el permiso especial correspondiente. No se exigirá una segunda aprobación ni un esquema de doble control. El usuario que ejecuta la cancelación será quien quede identificado como responsable en la auditoría, junto con fecha/hora del servidor y motivo. Se mantienen la validación server-side, la trazabilidad y las demás condiciones de cancelación ya definidas. Esta aclaración es documental y no implica DDL ni implementación.

## Decisión confirmada: modificación auditada de promesas activas

Se permitirá modificar el importe comprometido y/o la fecha prevista de una promesa mientras permanezca activa. Cada modificación conservará los valores anteriores y nuevos, el usuario responsable, la fecha y hora del servidor y el motivo del cambio. El historial será consultable y no se sobrescribirán los datos históricos.

La modificación no registrará pagos ni aplicaciones, y no alterará por sí misma los saldos, vencimientos originales de las deudas, mora ni bloqueos de crédito. El importe comprometido vigente será la referencia para determinar el cumplimiento: los pagos reales computables ya aplicados a documentos asociados se contrastarán con el nuevo importe. Si se modifica la fecha prevista, el corte automático de incumplimiento utilizará la nueva fecha y la zona horaria del comercio. Las modificaciones deberán validarse en servidor y coordinarse transaccionalmente con pagos y procesos automáticos de vencimiento.

No se permitirá modificar promesas cumplidas, incumplidas o canceladas; cualquier corrección excepcional deberá seguir un procedimiento separado, autorizado y auditable. Los permisos específicos para modificar promesas y la exigencia de motivo obligatorio deberán definirse en la matriz de permisos antes del DDL. Esta decisión es documental y no implica DDL ni implementación.

## Decisión confirmada: permiso especial para modificar promesas

La modificación del importe comprometido y/o de la fecha prevista de una promesa activa requerirá un permiso especial específico. Este permiso será independiente del permiso especial para cancelar promesas: tener uno no concede automáticamente el otro. La operación identificará al usuario autorizado que la ejecutó y conservará los valores anteriores y nuevos, fecha/hora del servidor y motivo. La validación será obligatoria en servidor y quedará auditada. Esta decisión no define todavía si el permiso podrá asignarse a roles o usuarios individuales; se resolverá en el relevamiento de permisos. Es una definición documental, no una implementación.

## Decisión confirmada: permisos de consulta y gestión de promesas

La consulta de promesas de pago estará disponible para los usuarios que tengan permiso de acceso a la cuenta corriente del cliente, respetando en todo momento sus permisos y alcance de sucursales. Las acciones de registrar, modificar y cancelar promesas requerirán permisos específicos e independientes. El permiso de modificación será distinto del permiso de cancelación; el permiso de registro también será explícito. Todas las operaciones de escritura se validarán en el servidor y quedarán auditadas con el usuario responsable y fecha/hora autoritativa. La consulta no habilita ninguna acción de gestión. La asignación de estos permisos a roles o usuarios individuales se definirá en el relevamiento general de roles y permisos. Esta decisión es documental y no implica implementación.

## Decisión confirmada: auditoría común de autorizaciones y excepciones

Las excepciones de crédito, las modificaciones y cancelaciones de promesas de pago y las aprobaciones individuales de mensajes de WhatsApp deberán quedar registradas en un mecanismo común de auditoría. Cada registro conservará, como mínimo, el usuario responsable, fecha y hora autoritativas del servidor, comercio y sucursal cuando corresponda, acción realizada, entidad afectada, motivo y resultado. Se conservará además la referencia necesaria para reconstruir qué se autorizó y qué operación se ejecutó, sin reemplazar los registros transaccionales propios de cada módulo.

La auditoría será de solo anexado para los usuarios operativos: no podrán editarse ni borrarse registros históricos mediante las funciones normales del sistema. El acceso a su consulta estará sujeto a permisos específicos y al alcance de comercio/sucursales. Los intentos rechazados y las autorizaciones denegadas también deberán registrarse cuando correspondan a estas operaciones sensibles. El diseño técnico, retención y permisos detallados de auditoría se definirán antes del DDL. Esta decisión es documental y no implica implementación.

## Decisión confirmada: consulta y exportación de auditoría

Los usuarios que cuenten con permiso específico de auditoría podrán consultar los registros del mecanismo común mediante filtros por período, usuario, sucursal, tipo de acción, entidad afectada y resultado. La consulta respetará el alcance de comercio y sucursales autorizado para cada usuario. Los resultados podrán exportarse a PDF y Excel, conservando los filtros aplicados, el período, el alcance consultado y los datos de trazabilidad necesarios para interpretar el reporte.

La consulta y exportación serán de solo lectura y no permitirán modificar ni eliminar registros. La generación de cada exportación deberá quedar registrada en la auditoría común, identificando usuario, fecha/hora del servidor, filtros y alcance utilizados y formato generado. Esta decisión es documental y no implica implementación.

## Decisión confirmada: inmutabilidad de los registros de auditoría

Los registros de auditoría serán inmutables para todos los usuarios del comercio, incluidos propietarios y administradores. Ningún permiso operativo o administrativo habilitará su edición ni eliminación mediante la aplicación o sus funciones habituales.

Las correcciones excepcionales solo podrán realizarse mediante un procedimiento técnico especial, restringido y autorizado. Ese procedimiento deberá generar un nuevo registro vinculado al original, conservar íntegramente el evento original y dejar trazabilidad de la solicitud, autorización, responsable, fecha/hora del servidor, motivo, datos corregidos y resultado. No se permitirá sobrescribir ni borrar el registro original. El mecanismo deberá proteger también la integridad de la secuencia histórica y someterse a pruebas de acceso, integridad y recuperación.

Esta decisión es documental; no implica que el mecanismo esté implementado ni define todavía la tecnología concreta de protección.

## Decisión confirmada: conservación indefinida de auditorías

Los registros de auditoría se conservarán indefinidamente, sin vencimiento ni eliminación automática por antigüedad. La obligación de conservación seguirá vigente aunque el comercio o alguno de sus usuarios deje de operar o pierda acceso al servicio. La baja operativa de un comercio no autoriza a borrar ni purgar su historial de auditoría.

La política de backups y recuperación deberá contemplar la preservación de estos registros y su integridad a largo plazo. El acceso posterior a la baja quedará restringido a los procedimientos autorizados de consulta, cumplimiento y recuperación; conservar los registros no implica mantener habilitado el acceso operativo del comercio. Cualquier obligación legal de privacidad, conservación o supresión que resulte aplicable deberá analizarse al definir la política jurídica y técnica del servicio, sin habilitar una eliminación automática por plazo.

Esta decisión es documental y no implica implementación.

## Decisión confirmada: auditoría de acceso a información sensible

El sistema registrará los accesos y consultas de información sensible, aunque sean operaciones de solo lectura y no produzcan cambios. Se incluyen, como mínimo, fichas y datos de contacto de clientes, cuentas corrientes, saldos, movimientos y demás información financiera o comercial sensible que se defina en el inventario de datos.

Cada evento deberá identificar al usuario y su membresía, comercio, sucursal o alcance consultado cuando corresponda, fecha y hora autoritativas del servidor, tipo de acceso/consulta, entidad o recurso consultado, resultado (permitido o denegado) y contexto técnico suficiente para investigar el acceso. No se registrarán contraseñas, tokens, secretos ni el contenido sensible completo de la consulta dentro del evento; se utilizarán referencias e identificadores adecuados para mantener trazabilidad sin duplicar innecesariamente los datos protegidos.

Estos eventos formarán parte del mecanismo común de auditoría y estarán sujetos a las mismas reglas de inmutabilidad, consulta restringida y conservación indefinida. Los registros deberán permitir investigar accesos autorizados e intentos denegados, respetando el alcance de permisos y sucursales. La instrumentación deberá evitar registrar datos sensibles en claro y considerar volumen, rendimiento, integridad y protección contra manipulación.

Esta decisión es documental; no implica que el registro de accesos esté implementado ni define todavía el detalle técnico de cada evento.

## Decisión confirmada: consulta del historial de accesos a información sensible

Los usuarios con permiso específico de auditoría podrán consultar el historial de accesos y consultas de información sensible. La consulta ofrecerá filtros por período, usuario, cliente o entidad consultada, tipo de dato/recurso y resultado del acceso (permitido o denegado). Cuando corresponda, también permitirá acotar por sucursal, respetando siempre el alcance de comercio y sucursales autorizado para quien consulta.

El resultado mostrará la trazabilidad necesaria para identificar quién accedió, cuándo, a qué recurso y con qué resultado, sin exponer innecesariamente el contenido sensible consultado. La consulta será de solo lectura y sus accesos y exportaciones, si se habilitan, quedarán registrados en la auditoría común. Esta decisión no concede acceso a los datos subyacentes que el usuario no esté autorizado a consultar; el permiso de auditoría habilita la revisión de los eventos, no amplía los permisos operativos sobre clientes o finanzas.

Esta decisión es documental y no implica implementación.

## Decisión confirmada: auditoría de consultas al propio historial de auditoría

El modelo deberá representar los accesos de lectura al historial de auditoría como eventos de auditoría de primer nivel, sin crear una excepción de trazabilidad. Como mínimo, el evento referenciará actor/membresía, comercio, alcance o sucursales, fecha/hora del servidor, clase de historial consultado, período, filtros estructurados, resultado y correlación de solicitud. Los filtros se conservarán de forma segura y normalizada, sin copiar el contenido de los registros consultados ni incorporar secretos o datos sensibles innecesarios.

Las exportaciones conservarán su evento propio y podrán relacionarse con la consulta que las originó. El diseño deberá prevenir recursión y duplicación por reintentos mediante identificadores de solicitud/idempotencia, sin omitir intentos denegados. Estos eventos serán append-only, inmutables y de conservación indefinida, bajo las mismas restricciones del resto de la auditoría.

Requisito documental; no constituye DDL ni implementación.


## Decisión confirmada: canales múltiples para alertas de auditoría

Cada comercio podrá seleccionar varios canales simultáneos para recibir alertas derivadas de eventos de auditoría. Los canales previstos son notificaciones dentro de NaturalGestion, correo electrónico y WhatsApp. La configuración podrá habilitar uno, varios o todos los canales disponibles, según las capacidades y configuraciones vigentes del comercio.

La selección de canales no modifica los criterios de detección, severidad, autorización ni trazabilidad de la alerta. El sistema deberá conservar el evento que originó la alerta, destinatarios o grupos de destino, canales seleccionados, fecha/hora de generación y de cada intento de entrega, resultado y referencia del proveedor cuando corresponda. Los fallos de un canal no deberán borrar la alerta ni impedir registrar el resultado de los demás canales. Los reintentos deberán ser controlados e idempotentes para evitar notificaciones duplicadas.

WhatsApp y correo requerirán configuración válida del canal y destinatarios autorizados; no se presumirá que están conectados ni se enviará información sensible innecesaria en el mensaje. La notificación interna deberá permanecer consultable según permisos. Las preferencias de canal y los cambios de configuración serán auditables.

Esta decisión define los canales disponibles y seleccionables, no implica que las integraciones o el motor de alertas estén implementados.
El modelo deberá permitir una configuración de canales por comercio y registrar entregas por alerta y canal, con estados diferenciados (pendiente, enviado/entregado cuando el proveedor lo confirme, fallido y reintento programado), identificadores idempotentes y referencias externas seguras. No almacenar credenciales ni tokens en registros de auditoría.


## Decisión confirmada: niveles de severidad de alertas

El modelo deberá conservar en cada alerta su nivel de severidad (informativa, advertencia, alta o crítica), la regla/versión de configuración que lo asignó y la fecha/hora de evaluación. Los cambios de severidad o reclasificaciones se registrarán como eventos adicionales, sin sobrescribir el historial. La severidad será un atributo de la alerta, distinto del resultado del evento de auditoría y del estado de entrega por canal.

Esta decisión es documental y no implica implementación.


## Decisión confirmada: envío inmediato de alertas críticas

El modelo deberá representar la prioridad inmediata de las alertas críticas y conservar timestamps de generación, puesta en cola, inicio de cada intento y resultado por canal. La política de envío aplicada y los intentos/reintentos se registrarán de forma trazable, con claves idempotentes y referencias al evento y alerta originales. La indisponibilidad de un canal no deberá borrar ni cerrar como entregada la alerta en otros canales.

Esta decisión es documental y no implica implementación.


## Decisión confirmada: panel de seguridad y atención de alertas críticas

El modelo deberá separar el estado de ciclo de vida de la alerta de los estados de entrega por canal. Para alertas críticas se conservará su presencia pendiente de atención hasta una acción explícita de usuario autorizado. Registrar revisiones y atención con actor/membresía, timestamp de servidor, estado anterior/nuevo, observación y vínculo a la alerta original. Mantener historial append-only; no confundir notificada, vista, revisada y atendida. El estado de atención no modifica ni elimina el evento de auditoría de origen.

Esta decisión es documental y no implica implementación.

## Decisión confirmada: escalamiento automático de alertas críticas no atendidas

El modelo deberá representar la política de escalamiento configurable por comercio (plazos, etapas y responsables/grupos de destino), su versión vigente y las ejecuciones concretas de escalamiento. Cada ejecución conservará alerta relacionada, etapa, vencimiento evaluado, timestamp de servidor, destinatarios, canales y resultados independientes de entrega, con claves de idempotencia y correlación. El escalamiento no modificará el estado de atención ni cerrará la alerta; solo una atención explícita de usuario autorizado podrá hacerlo. Las políticas y sus cambios serán auditables y no reescribirán ejecuciones históricas. Cantidad de etapas, repetición y plazos máximos siguen pendientes. No implica DDL ni implementación.

## Aclaración confirmada: escalamiento reiterado por etapas hasta la atención

El escalamiento de una alerta crítica podrá recorrer varias etapas sucesivas (por ejemplo, encargado y luego administrador) según la secuencia configurada por el comercio. Cada etapa tendrá su propio plazo y responsables o grupos de destino. Mientras la alerta no haya sido atendida explícitamente por un usuario autorizado, el proceso podrá avanzar a la siguiente etapa y continuar según la política configurada. La atención detendrá los escalonamientos futuros de esa alerta, sin borrar las etapas ni los intentos ya registrados. El avance entre etapas será idempotente, seguro ante concurrencia y basado en tiempo autoritativo del servidor. Cada etapa, destinatario, intento y resultado de entrega quedará trazado; el fallo de un canal no impedirá los demás. La política deberá definir qué ocurre al alcanzar la última etapa; ese comportamiento se relevará por separado. Esta aclaración es documental y no implica DDL ni implementación.

## Decisión confirmada: reiteración en la última etapa hasta la atención

El modelo deberá representar la política de reiteración de la última etapa, incluido el intervalo configurable, y las ejecuciones sucesivas vinculadas a la alerta y a la etapa final. Cada ejecución conservará fecha/hora de servidor, destinatarios, canales, resultado por canal, correlación e idempotencia. La reiteración no modificará el estado de atención ni cerrará la alerta. Los cambios de política serán auditables y no reescribirán el historial. No implica DDL ni implementación.

## Decisión confirmada: intervalos de reiteración configurables por comercio y severidad

El modelo deberá permitir configurar intervalos de reiteración por comercio y por nivel de severidad, conservando versiones y vigencias de las políticas. Cada alerta y ejecución de reiteración deberá poder vincularse a la política/versión aplicable, para reconstruir qué intervalo correspondía en cada momento. Los cambios no reescribirán ejecuciones históricas y quedarán auditados. La reiteración finalizará ante atención autorizada. No implica DDL ni implementación.

## Decisión confirmada: destinatarios mixtos e independientes por etapa de escalamiento

El modelo deberá representar destinatarios asociados a cada etapa de una política de escalamiento, permitiendo múltiples asignaciones por etapa y la combinación de usuarios individuales, roles y grupos de usuarios. Las asignaciones deberán mantener el tipo de destinatario y su referencia, estar vinculadas al comercio y a la versión de política correspondiente, y permitir reconstruir qué destinatarios se resolvieron para cada ejecución histórica. No se asumirá una lista global común a todas las etapas. La integridad referencial, el alcance por sucursal cuando corresponda y la vigencia de membresías/roles/grupos deberán validarse al configurar y ejecutar la política. Definición documental; no constituye DDL ni implementación.

## Decisión confirmada: identidad efectiva y deduplicación de destinatarios

El modelo deberá permitir que varias asignaciones tipadas (usuario, rol o grupo) resuelvan al mismo usuario y consolidar ese usuario en un único destinatario efectivo por ejecución de etapa y canal. Se conservará la relación de procedencia entre el destinatario efectivo y todas las asignaciones que lo incluyeron, para trazabilidad, sin duplicar entregas. La clave de deduplicación deberá considerar comercio, ejecución/etapa, usuario efectivo y canal; los reintentos deberán ser idempotentes. Definición documental; no constituye DDL ni implementación.

## Decisión confirmada: modelado de destinatarios principales y de respaldo

El modelo conceptual deberá distinguir, dentro de cada etapa y versión de política, las asignaciones de destinatarios principales y las asignaciones de respaldo. Ambos conjuntos admitirán referencias tipadas a usuarios, roles y grupos, múltiples asignaciones y deduplicación al resolver usuarios efectivos. Deberá conservarse qué conjunto y qué asignaciones originaron cada destinatario efectivo y cada entrega. La condición exacta de activación del conjunto de respaldo queda pendiente de definición. Definición documental; no constituye DDL ni implementación.

## Decisión confirmada: suplencia parcial de destinatarios de escalamiento

El modelo deberá representar destinatarios principales y de respaldo por etapa. La resolución será parcial: conserva a los principales que estén vigentes y habilitados, y utiliza respaldos para cubrir los principales que no puedan participar por indisponibilidad o ausencia de asignación vigente. Los respaldos pueden ser usuarios, roles o grupos y deben respetar las mismas restricciones de tenant, membresía, vigencia, permisos y sucursales.

Para reconstruir cada ejecución deberán conservarse la versión de la política, el motivo por el que se activó cada respaldo, las asignaciones de origen, la lista efectiva deduplicada y los resultados por canal. La falla de entrega de un proveedor/canal se registra y reintenta por separado; no equivale por sí sola a que el destinatario principal carezca de asignación o esté indisponible. Revisar integridad, idempotencia y concurrencia de la resolución parcial. Especificación documental, sin DDL ni implementación.

## Decisión confirmada: transición inmediata ante etapa sin destinatarios efectivos

El modelo deberá permitir registrar una ejecución de etapa sin destinatarios efectivos y su transición inmediata a la etapa siguiente, sin consumir el plazo normal de espera. La condición se evalúa después de resolver principales y respaldos y validar sus asignaciones, vigencia, disponibilidad, membresía, permisos y alcance.

Persistir etapa evaluada, política/versionado, causas de inelegibilidad o ausencia de asignaciones, timestamp de servidor, resultado de resolución y etapa de destino. La transición debe ser atómica, idempotente y segura ante concurrencia. Si ocurre en la última etapa, no hay etapa posterior: la alerta permanece sin atender y se aplica la reiteración prevista para el máximo nivel, registrando que no hubo destinatarios efectivos. No se debe crear un destinatario ficticio ni cerrar la alerta.

## Decisión confirmada: entidad y trazabilidad de alerta por configuración crítica sin destinatarios

El modelo deberá representar una alerta de configuración crítica vinculada a la alerta crítica de origen y a la última etapa de su política de escalamiento cuando no existan destinatarios efectivos, ni principales ni de respaldo. Debe conservar tenant, referencia a la alerta origen, etapa, versión de política, timestamp de servidor, causas/resultados de elegibilidad, estado de la incidencia y trazabilidad de su resolución.

La visibilidad se limita al propietario y administradores autorizados del comercio. La generación debe ser idempotente y segura ante concurrencia. La incidencia de configuración es independiente del estado de atención de la alerta crítica original: no la atiende, no la cierra, no suprime la reiteración de máximo nivel y no crea destinatarios ficticios. Los cambios correctivos de asignaciones y la resolución de la incidencia deberán quedar auditados. Definir la entidad/relación e índices adecuados antes del DDL; esta decisión es documental y no implica implementación.

## Decisión confirmada: cierre y resolución de incidencia de configuración

La incidencia de configuración crítica por ausencia de destinatarios finales deberá admitir cierre automático cuando una reevaluación de la configuración vigente confirme al menos un destinatario efectivo en la última etapa, considerando principales y respaldos. Se conservarán la versión de política evaluada, el resultado de elegibilidad, los destinatarios efectivos, timestamp de servidor y el origen de la corrección. Cuando el cambio sea atribuible a una acción humana, registrar el usuario que realizó la corrección; para cambios automáticos o causas no atribuibles, registrar el origen correspondiente sin asignar un usuario ficticio.

La resolución de esta incidencia es independiente del estado de la alerta crítica original: no la marca atendida, no la cierra ni detiene sus reiteraciones. El cierre debe ser idempotente, transaccional, seguro ante concurrencia y conservar el historial de apertura y resolución. Esta decisión es documental y no implica implementación.

## Decisión confirmada: modelo de alertas preventivas de disponibilidad de destinatarios

El modelo deberá contemplar alertas preventivas vinculadas al comercio, política y etapa de escalamiento cuando una asignación esté próxima a vencer o cuando cambios conocidos de estado de usuario, roles, grupos, permisos o alcance puedan reducir los destinatarios efectivos hasta dejar la etapa sin cobertura. Registrar causa, fecha prevista si corresponde, evaluación de destinatarios actuales, momento de detección y estado/resolución.

La alerta preventiva es distinta de la alerta crítica original y de la incidencia crítica por ausencia efectiva de destinatarios. No reemplaza la reevaluación obligatoria al ejecutar una etapa ni modifica sus reglas de avance y reiteración. La generación y resolución deberán ser idempotentes y auditables, respetando aislamiento por tenant y visibilidad administrativa. Esta decisión es documental y no implica implementación.

## Aclaración confirmada: resolución automática de alertas preventivas

Las alertas preventivas por riesgo de pérdida de destinatarios deberán cerrarse automáticamente cuando una reevaluación de la configuración vigente confirme que el riesgo desapareció y la etapa vuelve a contar con destinatarios efectivos suficientes. La resolución conservará causa, versión de política, resultado de elegibilidad, destinatarios efectivos y timestamp de servidor; identificará al usuario responsable si la corrección fue humana, o el origen automático cuando corresponda.

La resolución será idempotente, auditable y segura ante concurrencia. Si el riesgo reaparece, deberá registrarse un nuevo episodio o reapertura trazable sin borrar el historial anterior. Este estado es independiente de la alerta crítica original y de cualquier incidencia de configuración crítica. Esta aclaración es documental y no implica implementación.


## Regla confirmada del modelo: operaciones offline y suspensión no conocida por el dispositivo

El modelo deberá permitir reconstruir la decisión de sincronización de cada operación offline cuando la suspensión del comercio se hizo efectiva antes de que el dispositivo recibiera la notificación. Se conservarán, como mínimo, la hora declarada de creación, secuencia local, dispositivo, usuario, comercio, sucursal, última confirmación de suscripción conocida por el dispositivo, versión/identificador del estado comunicado, fecha/hora efectiva de suspensión y fecha/hora de recepción en servidor.

La operación deberá registrar un resultado explícito de validación (aceptada, rechazada o pendiente de revisión), motivo, fecha/hora de decisión, versión de reglas aplicada y referencias a los eventos de suscripción y sincronización. Una fecha de origen validada anterior a la suspensión efectiva permite continuar las validaciones ordinarias; una fecha igual o posterior impide la confirmación comercial ordinaria. Si la evidencia temporal es insuficiente o contradictoria, se requiere revisión autorizada. La hora del dispositivo no constituye autoridad única.

La recepción tardía de la suspensión no modifica su fecha efectiva ni extiende el plazo contractual. El esquema deberá preservar la operación original y permitir una resolución atómica e idempotente, sin efectos parciales ni borrado destructivo. La regla no modifica el máximo de 72 horas offline ni permite crear operaciones después de que el dispositivo recibió el bloqueo.


## Referencia física del núcleo de identidad y tenant

El detalle de columnas, tipos, nulabilidad, claves primarias/foráneas, restricciones, relaciones y perfiles RLS de `users`, `businesses`, `branches`, `business_memberships`, `roles`, `permissions`, `role_permissions`, `membership_roles`, `membership_branch_scopes` y `membership_branches` se desarrolla en [DICCIONARIO_FISICO_CORE_IDENTIDAD_TENANCY.md](DICCIONARIO_FISICO_CORE_IDENTIDAD_TENANCY.md). El gobierno de titularidad, invitaciones, transferencias, recuperación excepcional, sesiones, dispositivos e historial de asignaciones se especifica en [DICCIONARIO_FISICO_GOBIERNO_IDENTIDAD_SESIONES.md](DICCIONARIO_FISICO_GOBIERNO_IDENTIDAD_SESIONES.md).

Ese documento es una especificación preliminar, no DDL ejecutable. Las entidades de titularidad, invitaciones, transferencias, recuperación excepcional y sesiones requieren un cierre físico específico antes de aprobar las migraciones.


## Referencia física de auditoría, accesos sensibles y alertas de seguridad

El diseño físico preliminar de `audit_events`, accesos sensibles, alertas por severidad, atención, políticas versionadas, escalamiento reiterado, destinatarios principales y de respaldo, canales de notificación, incidencias por falta de destinatarios y alertas preventivas se desarrolla en [DICCIONARIO_FISICO_AUDITORIA_ALERTAS_SEGURIDAD.md](DICCIONARIO_FISICO_AUDITORIA_ALERTAS_SEGURIDAD.md). El documento conserva las decisiones funcionales ya aprobadas y las traduce a entidades, relaciones, permisos, RLS y pruebas; no constituye DDL ni implementación.

## Referencia física del inventario y movimientos de stock

El diseño físico de `inventory_balances`, `inventory_movements`, ajustes, inventarios físicos, transferencias entre sucursales, recepciones parciales, diferencias, tránsito y contratos de reservas/costos se desarrolla en [DICCIONARIO_FISICO_INVENTARIO_MOVIMIENTOS.md](DICCIONARIO_FISICO_INVENTARIO_MOVIMIENTOS.md).

Ese diccionario complementa esta sección y prevalece para el detalle físico preliminar: el libro append-only de movimientos es la fuente histórica; los saldos por producto/sucursal son proyecciones reconciliables; la disponibilidad se deriva de stock físico menos reservas activas; la mercadería en tránsito no es stock disponible; y los movimientos de inventario y eventos de costo se confirman atómicamente. Los conteos no modifican stock hasta la conciliación autorizada. Las transferencias requieren despacho y recepción, admiten parciales y mantienen las diferencias abiertas auditadas.

**Estado:** especificación física preliminar, no DDL ejecutable ni implementación. Las compras, ventas, devoluciones, producción y reservas conservarán sus propios documentos fuente y deberán usar los contratos de movimiento definidos allí.


## Referencia física de compras, proveedores y recepciones

El diseño físico de proveedores, documentos de compra, renglones, recepciones parciales, diferencias, cierre de cantidades pendientes, devoluciones físicas, obligaciones, pagos mixtos, aplicaciones, créditos de proveedor y costos de adquisición se desarrolla en [DICCIONARIO_FISICO_COMPRAS_PROVEEDORES_RECEPCIONES.md](DICCIONARIO_FISICO_COMPRAS_PROVEEDORES_RECEPCIONES.md).

Este diccionario complementa las reglas funcionales de compras y cuenta corriente: separa la obligación financiera de la recepción física; la compra confirmada no mueve stock; la recepción aceptada genera movimiento y evento de costo atómicos; el pago es independiente y su excedente queda como crédito a favor del comercio; la devolución física no crea crédito hasta que el proveedor lo reconoce. La cuenta corriente es única por proveedor/comercio y conserva la sucursal de origen de cada obligación y la sucursal pagadora de cada pago.

**Estado:** especificación física preliminar, no DDL ejecutable ni implementación. La tabla `payment_components` se reserva al flujo de cobros de clientes; los pagos a proveedores tienen `supplier_payment_components` con relaciones concretas.


## 16. Suscripciones SaaS, facturación de plataforma y continuidad

La suscripción corresponde al comercio y no a sus sucursales. El catálogo global `subscription_plans` formaliza el concepto previo `plans` sin duplicarlo. La especificación física completa de períodos, facturas, pagos, aplicaciones, avisos, grants offline, suspensión, cancelación, retención y recuperación se encuentra en [DICCIONARIO_FISICO_SUSCRIPCIONES_FACTURACION_SAAS_CONTINUIDAD.md](DICCIONARIO_FISICO_SUSCRIPCIONES_FACTURACION_SAAS_CONTINUIDAD.md).

Reglas confirmadas: ciclo mensual; siete días corridos de gracia por impago con operación normal; luego suspensión de nuevas escrituras y conservación de lectura/exportación; reactivación solo tras pago confirmado y aplicado; cancelación efectiva al fin del período abonado; 90 días de retención postcancelación para exportación/recuperación, sujetos a obligaciones legales; tolerancia Android offline máxima de 72 horas desde última confirmación válida server-side.

Los pagos SaaS pertenecen a la plataforma y no a cajas, fondos, cuentas corrientes ni ledgers del tenant. La facturación fiscal de la plataforma requiere análisis legal/contable independiente; el alcance de documentos internos no fiscales del comercio no resuelve esa obligación. El estado contractual se valida server-side y no puede ser modificado por el propietario del tenant. Backups diarios, PITR 7 días y retención de copias diarias 30 días permanecen como política base; restauración tenant-level aislada y auditada. RPO/RTO, proveedor, región, claves y detalles de infraestructura siguen pendientes.

Estas reglas son especificación documental y no implican tablas SQL, servicios, pasarela, jobs ni aplicaciones implementadas.


## Diccionario físico de pedidos, reservas, catálogo online, entregas y producción

El detalle físico preliminar de `catalog_settings`, `catalog_products`, `catalog_product_media`, `web_orders`, `web_order_items`, `web_order_events`, `order_partial_proposals`, `stock_reservations`, `stock_reservation_items`, `stock_reservation_events`, `order_deliveries`, `order_delivery_items`, `delivery_sales`, `order_shipping_charges`, `order_shipping_allocations`, `recipes`, `recipe_items`, `production_orders`, `production_consumptions`, `production_outputs`, `combos` y `combo_items` se desarrolla en [DICCIONARIO_FISICO_PEDIDOS_RESERVAS_CATALOGO_ENTREGAS_PRODUCCION.md](DICCIONARIO_FISICO_PEDIDOS_RESERVAS_CATALOGO_ENTREGAS_PRODUCCION.md). El documento mantiene el total de 193 entidades y establece snapshots inmutables, FK tenant/sucursal-safe, reservas sin movimiento físico, entregas parciales idempotentes, producción atómica y stock de combos excluyente (componentes o producto terminado). Es especificación preliminar, no DDL ni implementación.



## Sincronización, dispositivos y operación offline

Las entidades existentes `business_device_registrations`, `device_sync_cursors`, `sync_operations` y `sync_conflicts` se detallan en [DICCIONARIO_FISICO_SINCRONIZACION_OFFLINE_COLAS.md](DICCIONARIO_FISICO_SINCRONIZACION_OFFLINE_COLAS.md). La revisión de integridad física, concurrencia, workers, revocaciones y 40 casos de aceptación está en [REVISION_FISICA_RELACIONAL_SINCRONIZACION_OFFLINE_COLAS.md](REVISION_FISICA_RELACIONAL_SINCRONIZACION_OFFLINE_COLAS.md). El inventario continúa en 193 entidades; se trata de especificación preliminar, no DDL ni implementación.
