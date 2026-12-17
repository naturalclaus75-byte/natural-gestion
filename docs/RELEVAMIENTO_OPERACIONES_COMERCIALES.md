# Relevamiento de operaciones comerciales — Natural Claus

**Fuente analizada:** `NaturalClaus_Android_Proyecto(9).zip`  
**Versión declarada en Gradle:** 0.20.7 (`versionCode 38`)  
**Base SQLite:** `natural_claus.db`, versión de esquema 14.  
**Alcance:** análisis estático de `Database.kt` y `MainActivity.kt`. No se ejecutó la aplicación ni se modificaron archivos del proyecto original.

Este documento describe el comportamiento observable en el código fuente. Las decisiones de diseño propuestas para NaturalGestion se identifican como tales y no deben confundirse con funcionalidades ya implementadas.

## 1. Productos, unidades y precios

### Comportamiento observado

- El producto mantiene costo por kilogramo, precio de venta por kilogramo y stock expresado en gramos.
- También puede mantener precios específicos para 500 g y 100 g, además de recargo individual, imagen, baja lógica, indicadores de visibilidad y marca de combo.
- Los precios de 500 g y 100 g pueden estar fijados explícitamente. Cuando no existe valor específico, el modelo calcula valores derivados a partir del precio por kg y del recargo aplicable.
- La importación XLSX identifica coincidencias por nombre normalizado (sin distinguir mayúsculas, acentos ni espacios sobrantes). En coincidencias actualiza costo y precios, conservando stock, imagen y recargo individual; los productos nuevos ingresan con stock cero.
- La baja de un producto es lógica: se oculta de la operatoria normal, pero se conserva para los antecedentes de compras y ventas.
- Los cambios de precios pueden generar una versión histórica de la lista. Se conserva un máximo de 60 versiones.

### Configuración relacionada

- Recargo general: clave `surcharge_default`.
- Margen general: clave `margin_default`.
- Modo de costo de compra: clave `purchase_cost_mode`, con valores observados `purchase` y `average`.

### Implicancias para NaturalGestion

1. Separar costo, precio de lista, presentación y precio efectivamente aplicado en cada operación.
2. Mantener precios históricos/snapshots por renglón vendido; una modificación posterior del catálogo no debe alterar ventas anteriores.
3. **Decisión confirmada para NaturalGestion:** los precios son comunes por defecto a todo el comercio, con posibilidad de establecer excepciones para productos específicos en sucursales determinadas. La excepción no modifica el precio general ni el de otras sucursales; debe conservar vigencia, autoría e historial.
4. No usar el nombre del producto como clave primaria de importación. NaturalGestion deberá ofrecer una estrategia de correspondencia estable y revisión de conflictos.

## 2. Compras y costos

### Flujo de compra con carrito

1. Se inicia una compra y se selecciona opcionalmente un proveedor.
2. Se ingresan número de factura/remito y fecha.
3. Se agregan uno o más productos con cantidad en gramos y costo por kg.
4. Se calcula el subtotal por renglón y el total de la compra.
5. Al confirmar, se crea una cabecera en `purchases`.
6. Por cada producto se registra un movimiento `COMPRA`, asociado al proveedor y a la cabecera, y se incrementa el stock.
7. El costo del producto se actualiza según el modo configurado:
   - `purchase`: adopta el costo por kg de la compra.
   - `average`: calcula promedio ponderado usando stock previo no negativo y cantidad comprada.

### Compra rápida desde un producto

La pantalla de movimiento rápido también crea una cabecera de compra sin proveedor ni comprobante y registra un movimiento `COMPRA`. Utiliza la misma configuración de costo último/ponderado.

### Gastos

- Los gastos se registran con concepto, fecha e importe.
- Pueden asociarse opcionalmente a una compra mediante `purchase_id`.
- Los informes distinguen gastos asociados a compras y gastos independientes.

### Observación crítica de integridad

La confirmación del carrito crea la cabecera de compra y luego registra cada renglón mediante llamadas separadas. Cada movimiento actualiza stock y costo dentro de su propia transacción, pero el conjunto completo de cabecera + todos los renglones no está envuelto en una única transacción global visible en este flujo. Una interrupción podría dejar una compra parcialmente registrada.

### Implicancias para NaturalGestion

- La compra completa, sus renglones, actualización de inventario, actualización de costo y gastos asociados deben confirmarse en una única transacción de servidor.
- La compra debe conservar cantidades, costo unitario, subtotal, proveedor, comprobante, fecha y sucursal.
- El costo se calcula por sucursal, pero el método de valuación se selecciona una sola vez por comercio (último costo o promedio ponderado móvil) y rige para todas sus sucursales. La decisión fue confirmada por el usuario; debe ser auditable y no aplicarse retroactivamente.
- Debe existir una política explícita para devoluciones, notas de crédito y correcciones de compras; no se observa un flujo específico completo en el código relevado.

## 3. Ventas y renglones

### Registro de venta

**Decisión confirmada sobre precios offline:** cuando un dispositivo opera sin conexión, puede realizar ventas con la última lista de precios que tenga sincronizada, aunque exista una versión más reciente en el servidor. No requiere autorización adicional por el solo hecho de estar desactualizada. La interfaz debe advertirlo e indicar la fecha/hora de la última sincronización. La venta conserva el precio aplicado y la versión de lista utilizada; al sincronizar, esos importes no se recalculan ni modifican retroactivamente.

- Una venta tiene una cabecera en `sales` y uno o más renglones en `movements`.
- La cabecera registra cliente opcional, forma de pago, estado cobrado/no cobrado, fecha de creación, fecha de cobro y marca de gentileza.
- Cada renglón registra producto, cantidad en gramos, precio unitario por kg derivado del total, total, cliente y vínculo a la venta.
- Se permite vender a un cliente seleccionado o a “Consumidor final” (cliente nulo).
- La venta requiere al menos un renglón, producto activo existente y cantidad mayor a cero.
- El stock se descuenta al registrar la venta, incluso si queda pendiente de cobro.
- Una gentileza queda marcada como tal, se registra como cobrada a nivel técnico, pero sus renglones tienen total cero.
- La cabecera y todos los renglones se guardan dentro de una única transacción. Se verifica que la cantidad de renglones guardados coincida con la solicitada.
- La acreditación de puntos del Club se intenta después de confirmar la venta. Un error de puntos no revierte ni oculta la venta confirmada.

### Alcance offline confirmado para la primera versión de NaturalGestion

Android permitirá consultar productos, clientes, precios y stock de la última sincronización; registrar ventas usando la última lista sincronizada (con advertencia de posible desactualización); y registrar cobros asociados a ventas. Las operaciones offline quedarán encoladas y se sincronizarán al recuperar conexión, con identificadores idempotentes y sin recalcular importes históricos.

Quedan fuera del modo offline inicial las compras, transferencias entre sucursales, ajustes de inventario y canjes del Club de Beneficios. Estas operaciones podrán realizarse online y su incorporación offline se evaluará en etapas posteriores, una vez definidos y probados los controles de concurrencia, autorización y conciliación.

### Caja y sesiones

**Decisión confirmada para NaturalGestion:** las cajas, sesiones, aperturas, cierres y saldos son independientes por sucursal. Los informes podrán consolidar resultados, pero no mezclarán ni trasladarán movimientos o saldos entre sucursales. Cada caja admite turnos sucesivos, pero no más de una sesión abierta simultáneamente. La exclusividad rige entre todos los dispositivos: si una caja ya tiene una sesión activa, otro dispositivo no puede abrirla hasta que esa sesión se cierre o se resuelva mediante un procedimiento autorizado. El mecanismo técnico de coordinación y su comportamiento ante desconexión se definirá en el diseño de sincronización.

### Cobros

- Una venta puede registrarse cobrada o en cuenta corriente.
- Una venta pendiente puede marcarse cobrada, fijando fecha de cobro y opcionalmente forma de pago.
- También puede volver a estado no cobrado; en ese caso se limpia la fecha de cobro y se revierten los puntos que correspondan.
- El listado de cobros permite filtrar pendientes y buscar por cliente.

### Anulación/eliminación

La interfaz ofrece dos caminos:
- Eliminar y devolver las cantidades al stock.
- Eliminar sin modificar el stock.

En ambos casos se revierten los puntos acreditados y se eliminan físicamente los renglones de `movements` y la cabecera de `sales`. Por lo tanto, la anulación no deja una cabecera anulada consultable en el historial de ventas.

### Implicancias para NaturalGestion

**Decisión confirmada para NaturalGestion:** no se permitirá eliminar físicamente ventas ni ninguna otra operación confirmada (compras, cobros, movimientos de inventario, transferencias, ajustes u otros documentos). Se conservarán cabeceras y renglones con estados explícitos; la anulación o corrección generará eventos y movimientos compensatorios enlazados al original. Se registrarán usuario responsable, fecha/hora, sucursal y motivo, y la reversión será idempotente. Los efectos sobre stock, saldos financieros y puntos del Club se compensarán sin borrar el historial. Las reglas específicas de permisos y condiciones se detallarán por tipo de operación.

## 4. Inventario y movimientos

### Comportamiento observado

- El inventario se almacena en gramos enteros por producto.
- `COMPRA` incrementa stock; los renglones `VENTA` lo decrementan.
- `ARMADO_COMBO` descuenta stock de cada componente y referencia el combo que lo consumió.
- Los ajustes masivos de stock modifican directamente `products.stock_g`; el método `setStock` no inserta un movimiento de ajuste.
- Los movimientos de producto muestran hasta 500 registros recientes.
- El umbral de stock mínimo se guarda en configuración general mediante `min_stock_g`.

### Implicancias para NaturalGestion

- Separar saldo actual de libro de movimientos. El saldo debe poder reconstruirse o auditarse desde movimientos inmutables.
- Cada movimiento debe registrar tipo, cantidad, costo/valor de referencia, fecha, origen, documento, usuario, comercio y sucursal.
- Los ajustes deben ser documentos auditables con motivo; no deben cambiar el saldo silenciosamente.
- **Decisión confirmada para NaturalGestion:** se permite vender por defecto aunque la cantidad supere el stock disponible, con advertencia visible. Cada comercio puede activar el bloqueo de ventas sin existencias; la configuración rige para todas sus sucursales. Cuando se permite, el saldo negativo queda registrado en la sucursal de la venta y la misma regla se aplica offline con la última configuración sincronizada.
- Para varias sucursales, mantener saldo por producto y sucursal. **Decisión confirmada para NaturalGestion:** toda transferencia exige despacho en origen y recepción en destino; no hay transferencia inmediata. La salida se registra al despachar, la entrada por las cantidades efectivamente recibidas y la mercadería en tránsito se controla por separado. Se admite recepción parcial y toda diferencia debe justificarse y quedar auditada.

## 5. Combos y armado/producción

- Un producto puede marcarse como combo.
- `combo_items` guarda componentes y gramos necesarios para producir una unidad.
- La receta se reemplaza dentro de una transacción.
- El armado requiere cantidad positiva y receta no vacía.
- Por cada componente se descuenta la cantidad requerida y se registra un movimiento `ARMADO_COMBO` con referencia al combo.
- Se incrementa el stock del producto combo.
- El costo por kg del combo se calcula como promedio ponderado entre el stock previo del combo y la cantidad recién armada, cuyo costo se calcula a partir de los costos actuales de sus componentes.
- La transacción agrupa consumos, actualización de stock y costo del combo.

### Implicancias para NaturalGestion

Modelar recetas/versiones, órdenes de producción, consumos y productos terminados como entidades diferenciadas. Registrar costo real consumido y permitir mermas, sustituciones y cambios de receta sin reescribir producciones históricas. El comportamiento observado no documenta mermas ni producción parcial.

## 6. Clientes y proveedores

- Los clientes tienen nombre, teléfono, dirección y baja lógica.
- Las ventas conservan vínculo a cliente; el cliente de la cabecera es la referencia principal y una rutina de reconciliación alinea el cliente de los renglones.
- Se pueden reasignar ventas de un cliente a otro, por ejemplo al unificar duplicados.
- Los proveedores tienen nombre, teléfono y dirección; no se observa baja lógica en la tabla de proveedores.
- El cliente y proveedor son opcionales en las operaciones de compra/venta respectivas.

### Implicancias para NaturalGestion

**Decisión confirmada:** los clientes tienen una ficha única compartida por todo el comercio; las ventas y demás operaciones conservan la sucursal donde se originaron. El historial del cliente es unificado y su consulta respeta los permisos del usuario. Los proveedores también pertenecen al comercio. Deben contemplarse identificadores externos, normalización de teléfono y detección de duplicados sin fusionar automáticamente registros.

## 7. Club de Beneficios

### Alta y estado de socio

- Un cliente puede incorporarse al Club; la relación se almacena en `club_members`.
- La membresía tiene fecha de alta, estado activo y teléfono capturado al momento del alta.
- Desactivar una membresía no elimina su historial.
- El programa puede activarse/desactivarse mediante `club_enabled`.

### Acreditación

- Solo se acreditan puntos cuando el Club está activo, la venta está cobrada, no es gentileza, tiene cliente y ese cliente es socio activo.
- El importe base es la suma de los renglones de la venta.
- Parámetros observados: importe por punto (`club_amount_per_point`) y tasa (`club_points_per_amount`).
- La categoría se calcula con el gasto de ventas cobradas y no gentilezas de los últimos 90 días:
  - Bronce: multiplicador 1,0.
  - Plata: multiplicador 1,2 desde el umbral configurado.
  - Oro: multiplicador 1,5 desde el umbral configurado.
- Se aplica además el mayor multiplicador de las promociones activas que cubran la fecha actual.
- Los puntos se redondean hacia abajo a dos decimales.
- Al volver a cobrar una venta previamente des-cobrada, se puede generar una reacreditación.

### Reversión, ajustes y canjes

- Cambiar una venta a no cobrada o eliminarla genera un movimiento negativo de reversión por los puntos netos acreditados.
- Los ajustes manuales requieren puntos distintos de cero y motivo no vacío.
- Los canjes validan que el Club esté activo y que el saldo alcance el costo de la recompensa. El canje registra la redención y un movimiento negativo en el ledger.
- Las promociones guardan nombre, multiplicador, fechas y estado activo.
- Las recompensas guardan nombre, descripción, costo en puntos y estado activo.

### Vencimiento: comportamiento observado y decisión para NaturalGestion

En Natural Claus existe una configuración `club_expiry_months` con valor inicial 12, pero el cálculo observado utiliza 12 meses desde la fecha del último movimiento y registra el vencimiento al consultar el saldo cuando detecta inactividad y saldo positivo. Esta lógica de vencimiento global por inactividad no se trasladará a NaturalGestion.

**Decisión confirmada para NaturalGestion:** los puntos vencerán individualmente por lote de acreditación. Cada lote tendrá fecha de generación, cantidad, saldo remanente y vencimiento. El plazo predeterminado será de 12 meses y será configurable por comercio. Al consumir puntos se utilizarán primero los lotes con vencimiento más próximo (FEFO); a igualdad de vencimiento, los más antiguos. El socio podrá consultar los puntos disponibles y próximos a vencer. Cada vencimiento generará un movimiento auditable vinculado al lote en el ledger.

### Implicancias para NaturalGestion

- Usar un ledger de puntos inmutable y transaccional, vinculado a ventas, canjes, ajustes y vencimientos.
- Modelar lotes de acreditación y su saldo remanente; cada consumo debe asignarse a uno o más lotes.
- Evitar recalcular saldos borrando movimientos.
- Aplicar el plazo configurado por comercio a cada lote y conservar la política/plazo aplicado al momento de la acreditación.
- Procesar vencimientos y consumos de forma transaccional e idempotente para evitar doble consumo o doble vencimiento.
- **Decisión confirmada para NaturalGestion:** el Club es único y compartido por todo el comercio. Se acumulan puntos por compras elegibles en cualquier sucursal, el socio consulta saldo e historial desde cualquiera y puede canjear recompensas en cualquiera. Las reglas, categorías, promociones y recompensas son comunes; cada movimiento registra la sucursal donde se generó o canjeó. Los canjes deben descontar el saldo compartido de forma transaccional y los movimientos offline se concilian con idempotencia.
- Evitar que dos canjes concurrentes consuman el mismo saldo; validar y registrar dentro de una transacción con bloqueo apropiado.

## 8. Reconciliación de ventas históricas

El código repara vínculos incompletos entre movimientos `VENTA` y cabeceras `sales`:
- Agrupa movimientos antiguos sin `sale_id` por cliente y marca temporal exacta y crea cabeceras cobradas.
- Si existen renglones con `sale_id` pero falta la cabecera, reconstruye la cabecera con el mismo ID.
- Alinea el cliente de los renglones con el cliente de la cabecera.

Esto es una reparación de compatibilidad histórica propia de la base local; no debe convertirse en una regla normal de negocio en NaturalGestion. En el SaaS, la creación de cabecera y renglones debe ser atómica desde el inicio.

## 9. Riesgos y decisiones de diseño prioritarias

| Tema | Evidencia en Natural Claus | Tratamiento recomendado en NaturalGestion |
|---|---|---|
| Compra parcial | Cabecera y renglones no se confirman en una única transacción global visible | Transacción integral de compra |
| Venta | Cabecera y renglones se confirman juntos | Mantener atomicidad y agregar idempotencia |
| Anulación | Eliminación física de venta y renglones | Anulación lógica + reversos auditables |
| Ajuste de stock | Puede modificar saldo sin movimiento | Documento de ajuste obligatorio |
| Stock | Saldo único por producto | Saldo por sucursal |
| Costo | Último costo o promedio ponderado configurable | Método seleccionable por comercio y uniforme entre sucursales; costos calculados por sucursal |
| Combo | Consumo y producto terminado dentro de una transacción | Órdenes de producción con receta versionada |
| Club | Ledger de movimientos; vencimiento observado por inactividad global con plazo efectivo fijo de 12 meses | Ledger robusto con vencimiento por lote, plazo configurable por comercio, consumo FEFO y concurrencia segura |
| Historial de cliente | Cabecera y renglones mantienen redundancia de cliente | Una sola fuente de verdad con relaciones normalizadas |

## 10. Límites de este relevamiento

- Se analizaron estáticamente los dos archivos Kotlin principales del ZIP. No se ejecutó la aplicación.
- No se probaron escenarios con datos reales, fallos de proceso, concurrencia ni restauración de copias.
- No se revisaron todos los detalles de exportaciones, catálogo, importación de imágenes, permisos Android ni automatizaciones de backup.
- No se infieren reglas que no estén expresadas en el código.
- La descripción de Natural Claus es una referencia funcional, no una especificación que NaturalGestion deba copiar literalmente.

## 11. Próximo trabajo

1. Relevar importaciones, informes, catálogo y copias de seguridad.
2. Completar el mapa de índices, consultas frecuentes y relaciones implícitas.
3. Convertir las reglas operativas en casos de uso y criterios de aceptación.
4. Completar los detalles técnicos de anulaciones y vencimientos del Club en casos de uso y criterios de aceptación. Las políticas funcionales de ambos temas ya fueron confirmadas.
5. Después de validar el modelo, diseñar migraciones PostgreSQL y pruebas automatizadas. No crear ni migrar datos productivos antes de esa aprobación.

## Sincronización y conciliación de operaciones offline

**Decisión confirmada para NaturalGestion:** cuando Android recupere conexión, enviará su cola de operaciones pendientes mediante identificadores únicos y claves idempotentes. Cada operación conservará comercio, sucursal, usuario, dispositivo, fecha/hora local y contexto necesario para validación y auditoría.

El servidor volverá a validar permisos y estado de la sucursal, además de las reglas de negocio. Los reintentos no podrán duplicar documentos ni movimientos. Las ventas y los cobros offline conservarán los precios e importes que el usuario aceptó al registrarlos; no se recalcularán al sincronizar.

Los conflictos no resolubles automáticamente permanecerán preservados y marcados para revisión o con rechazo explícito y motivo. El usuario podrá distinguir operaciones pendientes, en proceso, sincronizadas, fallidas y que requieren intervención. No se permitirá descartar operaciones silenciosamente ni aplicar «última escritura gana» de forma general a movimientos financieros o de inventario.

La política de stock negativo ya confirmada se mantiene: las ventas offline se concilian respetando la configuración aplicable y atribuyendo sus movimientos a la sucursal donde se originaron. Los mecanismos técnicos concretos de concurrencia y resolución por dominio se definirán en el diseño posterior.

Esta es una regla funcional acordada; no significa que la sincronización ya esté desarrollada.

## Devoluciones de ventas

**Decisión confirmada para NaturalGestion:** las devoluciones se vincularán con la venta original y sus renglones, y podrán ser parciales o totales. El sistema impedirá devolver más unidades de las efectivamente vendidas, considerando devoluciones anteriores.

La mercadería incrementará el stock únicamente cuando se confirme su recepción física. El movimiento se atribuirá a la sucursal receptora y quedará relacionado con la venta original.

**El importe reconocido por la devolución quedará íntegramente como crédito a favor del mismo cliente para futuras compras dentro del mismo comercio. No se realizará reintegro en efectivo ni por el medio de pago original, y el crédito no será transferible a otro cliente ni retirable de caja.** El movimiento de crédito se registrará en el ledger de la cuenta corriente, vinculado a la devolución y a la venta original. Su aplicación futura respetará las reglas generales de créditos de clientes y conservará cualquier remanente no utilizado.

Cuando la venta haya generado puntos del Club, se registrará el ajuste correspondiente en el ledger, considerando los puntos acreditados, consumidos y vencidos. No se eliminarán movimientos anteriores. Cada devolución conservará usuario, fecha/hora, sucursal, motivo y referencias al documento original.
Cuando la venta haya generado puntos del Club, se registrará el ajuste correspondiente en el ledger, vinculado a la devolución y a los lotes/movimientos originales. Se descontarán primero los puntos que sigan disponibles; si el socio ya utilizó parte y no alcanza el saldo, la devolución continuará y el faltante se registrará como saldo negativo/deuda de puntos. Las acreditaciones futuras cancelarán primero esa deuda y solo el excedente quedará disponible en un nuevo lote. Los puntos vencidos no se reactivarán. No se eliminarán movimientos anteriores. Cada devolución conservará usuario, fecha/hora, sucursal, motivo y referencias al documento original.

La confirmación de la devolución y sus efectos sobre inventario, crédito del cliente y puntos deberán ser transaccionales. Las correcciones posteriores se harán mediante reversiones auditadas e idempotentes. Los detalles de tratamiento de puntos cuando el socio ya no tenga saldo suficiente, permisos y devoluciones originadas offline se resolverán en los casos de uso.

Este acuerdo es una especificación funcional; no implica que el módulo de devoluciones esté implementado.

## Devoluciones a proveedores

**Decisión confirmada para NaturalGestion:** las devoluciones a proveedores se vincularán con la compra original y sus renglones. Se permitirán devoluciones parciales o totales, controlando que la cantidad acumulada devuelta no supere la cantidad comprada.

El stock se descontará de la sucursal que entrega la mercadería al confirmar el despacho físico. Se registrarán proveedor, sucursal, usuario, fecha/hora, motivo, cantidades, costos de referencia y comprobantes.

El efecto económico se documentará como reintegro, nota de crédito o saldo a favor, según corresponda. Se ajustarán costos e informes mediante movimientos trazables, sin modificar ni borrar la compra original. La devolución física y su efecto financiero podrán tener estados y fechas diferentes cuando el proveedor liquide posteriormente.

Toda corrección posterior se realizará mediante reversión auditada e idempotente. Los permisos, el tratamiento contable detallado y los efectos específicos según el método de valuación se completarán en los casos de uso.

Este acuerdo es una especificación funcional; no significa que el módulo esté implementado.

## Cobros parciales y múltiples medios de pago

**Decisión confirmada para NaturalGestion:** una venta podrá cobrarse totalmente en un solo pago o mediante varios pagos parciales. Cada pago podrá combinar uno o más medios de pago, cuya distribución deberá coincidir con el importe recibido.

Los pagos podrán registrarse en fechas y sucursales diferentes de la sucursal donde se realizó la venta. Cada cobro conservará la sucursal receptora, el usuario, la fecha/hora, el importe y los medios utilizados. El movimiento de caja corresponderá a la sucursal que recibió el dinero, según la naturaleza del medio de pago.

El saldo pendiente se mantendrá actualizado a partir de los cobros confirmados, aplicaciones de créditos y anulaciones o devoluciones aplicables. Se admiten anticipos y saldos a favor mediante movimientos explícitos de ledger; no se permiten sobregiros ni doble aplicación. La operatoria offline de anticipos y créditos queda fuera de la primera versión.

Los cobros confirmados no se borrarán; cualquier corrección se registrará mediante movimientos compensatorios auditados e idempotentes. El historial de la venta y la cuenta corriente mostrarán los pagos y saldos, sujetos a permisos.

Este acuerdo es una especificación funcional; no implica que la funcionalidad esté implementada.

## Anticipos y saldos a favor de clientes

**Decisión confirmada para NaturalGestion:** se admitirán anticipos entregados antes de una compra y saldos a favor originados por importes cobrados por encima de lo exigible. El crédito quedará asociado a la ficha única del cliente y podrá utilizarse en ventas futuras de cualquier sucursal del mismo comercio.

La aplicación podrá ser total o parcial. Cada aplicación identificará la venta, sucursal, usuario, fecha/hora e importe; el saldo disponible se reducirá como movimiento de cuenta corriente, sin alterar el cobro que originó el crédito. El sistema impedirá aplicaciones superiores al saldo disponible y doble consumo ante operaciones simultáneas mediante validación transaccional e idempotencia.

Los créditos originados por devoluciones, anticipos y excedentes cobrados no serán reembolsables en dinero ni transferibles. Solo podrán aplicarse a futuras compras del mismo cliente y comercio. Las correcciones se realizarán mediante reversiones auditadas.

La confirmación no amplía el alcance offline inicial: la creación y aplicación de anticipos/saldos a favor offline quedan fuera de la primera versión y requerirán diseño y aprobación específica para una etapa posterior.

Esta es una regla funcional acordada; no significa que la cuenta corriente de anticipos y saldos a favor esté implementada.

## Pagos a proveedores y cuenta corriente

**Decisión confirmada para NaturalGestion:** las compras podrán quedar pagadas al contado o pendientes de pago. Se mantendrá una cuenta corriente única por proveedor para todo el comercio, accesible desde las sucursales según los permisos del usuario.

Se permitirán pagos totales y parciales, registrados en una o varias operaciones y desde sucursales diferentes de aquella donde se originó la compra. Cada pago conservará sucursal pagadora, usuario, fecha/hora, importe y uno o más medios de pago. Si se combinan medios, sus importes deberán sumar exactamente el total del pago.

Los anticipos entregados al proveedor y los importes pagados por encima de la deuda exigible generarán un crédito a favor del comercio. Ese crédito podrá aplicarse total o parcialmente a compras/deudas futuras del mismo proveedor, incluso en otra sucursal. No se permitirá utilizar dos veces el mismo crédito ni aplicar más de lo disponible.

Las notas de crédito y los reintegros se registrarán mediante movimientos financieros propios, vinculados al documento de origen. Los movimientos de caja se atribuirán a la sucursal que efectuó el pago o recibió el reintegro. Las compras y pagos originales permanecerán intactos; las correcciones se harán mediante reversiones auditadas e idempotentes.

La confirmación no amplía el alcance offline inicial: los pagos a proveedores, anticipos y aplicaciones de créditos offline quedan fuera de la primera versión y requerirán diseño y aprobación específica para una etapa posterior.

Esta es una regla funcional acordada; no significa que los módulos de compras, pagos o cuenta corriente estén implementados.

## Medios de pago y conciliación

**Decisión confirmada para NaturalGestion:** los medios de pago se configurarán una sola vez a nivel comercio y podrán habilitarse o deshabilitarse por sucursal. El catálogo inicial incluirá efectivo, transferencias bancarias, tarjetas de débito y crédito, billeteras virtuales, cheques y medios personalizados.

El sistema distinguirá los importes disponibles inmediatamente de aquellos pendientes de acreditación. En consecuencia, registrar un cobro con tarjeta o billetera no significará necesariamente que el dinero ya esté disponible en la cuenta bancaria o caja.

Para medios con liquidación posterior se registrarán las liquidaciones del operador, vinculadas con los cobros originales. La conciliación permitirá comparar importe bruto, comisiones, retenciones, ajustes e importe neto efectivamente acreditado, conservando fechas previstas y reales, referencias externas y diferencias pendientes.

Las comisiones y diferencias se registrarán como conceptos independientes, sin modificar los cobros originales. Los informes mostrarán por separado cobros registrados, fondos pendientes, acreditaciones efectivas, comisiones y diferencias. Los movimientos de caja y fondos conservarán su sucursal de origen.

Esta es una regla funcional acordada; no significa que la configuración de medios ni la conciliación estén implementadas.

## Movimientos internos de caja, arqueos y cierres

**Decisión confirmada para NaturalGestion:** se contemplarán ingresos y retiros de fondos que no deriven directamente de ventas/cobros, transferencias entre cajas, arqueos y cierres de sesión.

Los ingresos y retiros registrarán tipo, motivo, importe, medio de pago, sucursal, caja, sesión, usuario y fecha/hora. Las transferencias identificarán origen y destino y exigirán registrar despacho y recepción; hasta confirmar la recepción, los fondos permanecerán identificados como pendientes/en tránsito. Las diferencias deberán justificarse y auditarse. Estas transferencias no se contabilizarán como ventas ni cobros.

El arqueo comparará por medio de pago el saldo teórico con el efectivo u otros valores contados/declarados. Los sobrantes y faltantes se registrarán por separado con motivo, usuario y autorización cuando corresponda. El cierre conservará el resumen de la sesión y sus diferencias; no podrá editarse después de confirmado. Cualquier reapertura será excepcional, autorizada y auditada.

La operatoria respeta las cajas independientes por sucursal y la restricción de una sola sesión abierta por caja, incluso entre dispositivos. Los informes consolidados conservarán la identificación de sucursal y caja.

Los movimientos internos, transferencias entre cajas, arqueos y cierres no estarán disponibles offline en la primera versión Android. Su habilitación posterior requerirá diseñar y validar concurrencia, idempotencia y conciliación.

Este acuerdo es una especificación funcional; no significa que estas funciones estén implementadas.

## Inventarios físicos y ajustes de stock

**Decisión confirmada para NaturalGestion:** se permitirán inventarios físicos completos o parciales por sucursal, con alcance seleccionable por producto, categoría, sector o totalidad del inventario.

El conteo podrá realizarse sin detener las ventas ni la operación habitual. Para ello, el sistema deberá contemplar los movimientos de stock que ocurran desde el inicio del inventario y hasta su confirmación, de modo que la comparación no confunda diferencias reales con movimientos posteriores al conteo.

Durante la captura se registrarán cantidades físicas, pero no se modificará el stock teórico. Antes de confirmar, se mostrarán stock teórico de referencia, cantidad contada y diferencia. La confirmación generará los movimientos de ajuste positivos o negativos correspondientes en la sucursal, con motivo, usuario, fecha/hora y vínculo al inventario que los originó.

Se distinguirán los permisos para contar, revisar, confirmar y autorizar. Podrán configurarse umbrales o clases de diferencias que requieran aprobación de un encargado o administrador. Los conteos y ajustes confirmados conservarán su historial; cualquier corrección posterior se realizará mediante movimientos compensatorios auditados, sin borrar ni reescribir los originales.

Los inventarios físicos y ajustes quedan fuera del alcance offline de la primera versión Android. Su incorporación posterior requerirá definir y probar controles de concurrencia, idempotencia y conciliación.

Este acuerdo es una especificación funcional; no significa que el módulo de inventarios esté implementado.

## Compras y recepción física de mercadería

**Decisión confirmada para NaturalGestion:** el registro de una compra no incrementará automáticamente el stock. La existencia de cada sucursal aumentará únicamente cuando se confirme la recepción física de la mercadería.

Una compra podrá quedar registrada antes de la llegada de los productos y mantener cantidades pendientes. Se permitirán recepciones parciales en una o varias fechas, siempre vinculadas a la compra y a sus renglones. Cada recepción identificará la sucursal receptora, productos, cantidades efectivamente recibidas, usuario y fecha/hora.

El sistema mantendrá visibles las cantidades pendientes y controlará que las recepciones acumuladas no superen lo pendiente, salvo corrección autorizada y documentada. Las diferencias (faltantes, sobrantes, productos dañados o rechazados) deberán registrarse y resolverse explícitamente.

Al confirmar una recepción se generarán los movimientos de entrada de stock y se actualizará el costo de inventario de la sucursal receptora conforme al método seleccionado por el comercio: último costo o promedio ponderado móvil. El cálculo se realizará sobre las cantidades efectivamente recibidas y conservará la trazabilidad del costo aplicado.

Las recepciones confirmadas no se modificarán ni eliminarán. Las correcciones posteriores se harán mediante movimientos compensatorios auditados. Las compras y recepciones quedan fuera del alcance offline de la primera versión Android.

Este acuerdo es una especificación funcional; no significa que los módulos de compras y recepción estén implementados.

## Gastos del comercio

**Decisión confirmada para NaturalGestion:** se registrarán gastos generales y gastos asociados a compras. Cada comercio podrá configurar sus categorías de gastos.

El registro identificará sucursal, fecha, categoría, descripción, importe, usuario y comprobante cuando exista. Podrá incluir proveedor y vínculo con una compra. Los gastos podrán quedar pagados o pendientes; se admitirán pagos parciales y pagos compuestos por varios medios, con desglose que coincida con el importe abonado. Cada pago se atribuirá a la sucursal que efectivamente lo realiza y afectará sus fondos/caja según el medio utilizado.

Los gastos atribuibles a la adquisición de mercadería podrán distribuirse explícitamente entre compras y sus renglones mediante un criterio definido y auditable. Esa distribución incidirá en el costo de adquisición de los productos recibidos y respetará el método de valuación del comercio. No creará un segundo gasto, deuda ni movimiento de pago: el registro financiero se conserva una sola vez y la distribución es una imputación de costo. Los gastos no atribuibles a inventario se reconocen como gastos del período.

Los gastos y pagos confirmados no se eliminarán ni reescribirán. Las correcciones se realizarán mediante movimientos compensatorios auditados, con motivo y responsable. La gestión de gastos queda fuera del alcance offline de la primera versión Android.

Este acuerdo es una especificación funcional; no significa que el módulo de gastos esté implementado.

## Catálogo online y pedidos web

**Decisión confirmada para NaturalGestion:** cada comercio podrá activar o desactivar su catálogo online y decidir qué productos publica. La publicación será explícita por producto; los artículos no habilitados no aparecerán al público.

El catálogo podrá presentar fotografías, descripciones, presentaciones, precios y disponibilidad. El cliente deberá elegir la sucursal o modalidad de atención que utilizará para que el sistema determine el contexto de precio y disponibilidad. Se aplicará la política de precios ya confirmada: excepción vigente de sucursal para el producto, cuando exista; de lo contrario, precio general del comercio.

El carrito enviado se registrará como pedido pendiente de revisión, nunca como venta automática. El comercio deberá revisar disponibilidad y condiciones y podrá aceptar o rechazar el pedido. El pedido conservará una instantánea de productos, presentaciones, cantidades y precios que se mostraron al cliente al enviarlo, sin recalcularse por cambios posteriores.

Se permitirá compartir el pedido mediante WhatsApp, manteniendo además el registro y la gestión del pedido dentro de NaturalGestion. El flujo acordado incluye estados e historial, modalidades de retiro/envío, reserva opcional al aceptar, atención parcial con aceptación del cliente y conversión de cada entrega parcial en una venta independiente. La aceptación no crea automáticamente venta ni cobro.

Este acuerdo es una especificación funcional y no significa que el catálogo online o la gestión de pedidos estén implementados.

## Entrega y retiro de pedidos del catálogo

**Decisión confirmada para NaturalGestion:** el comercio podrá habilitar retiro en sucursal, envío a domicilio o ambas modalidades.

En modalidad de retiro, el cliente seleccionará la sucursal donde desea retirar el pedido. En modalidad de envío, informará dirección y datos necesarios para coordinar la entrega. El pedido conservará la modalidad y los datos seleccionados/informados, incluso si luego se modifican los datos del cliente o las opciones logísticas del comercio.

Al revisar y aceptar el pedido, el comercio podrá confirmar las condiciones de entrega o retiro. Esta aceptación no crea automáticamente una venta ni un cobro. La conversión a venta se realiza por cada entrega efectiva, de forma idempotente; la reserva es opcional al aceptar y vence por defecto a las 48 horas (configurable). Las tarifas, zonas, horarios y excepciones logísticas se parametrizarán en el diseño técnico sin alterar los snapshots del pedido.

Este acuerdo es una especificación funcional y no significa que la logística de pedidos esté implementada.

## Importación de datos

**Decisión confirmada para NaturalGestion:** se podrán importar productos, clientes y proveedores desde archivos Excel (.xlsx) y CSV.

El usuario podrá mapear las columnas del archivo con los campos del sistema y revisar una vista previa antes de confirmar. Se validarán los datos y se advertirán posibles duplicados. Para registros existentes, el proceso permitirá omitirlos o actualizar los datos, según las opciones disponibles para la entidad y los permisos del usuario.

La importación de productos no cambiará el stock. Las existencias iniciales deberán cargarse mediante un proceso específico de inventario inicial, separado y trazable.

Cada ejecución conservará usuario, comercio, fecha/hora, origen y resultado, con cantidades de registros creados, actualizados, omitidos y rechazados y detalle de errores. La operación respetará el aislamiento entre comercios y los permisos asignados.

Quedan para los casos de uso y el diseño técnico las claves exactas para detectar coincidencias, el detalle de qué campos pueden actualizarse, el tratamiento de errores parciales y los límites de archivo. Este acuerdo es una especificación funcional; no significa que la importación esté implementada.

## Actualización selectiva de registros durante importaciones

**Decisión confirmada para NaturalGestion:** cuando un registro del archivo coincida con uno existente, el usuario podrá omitirlo o actualizarlo selectivamente. La actualización afectará solo los campos incluidos en el archivo y expresamente autorizados para esa importación.

Los campos vacíos no eliminarán ni sobrescribirán datos existentes, salvo que el usuario marque de forma expresa la limpieza del campo. Esa acción deberá aparecer claramente en la vista previa antes de confirmar.

En productos, precios y existencias no cambiarán si esos campos no están incluidos y autorizados expresamente; la importación no sustituye el proceso específico de inventario inicial. Antes de ejecutar, se mostrará un resumen de altas, modificaciones, omisiones y limpiezas previstas.

Este acuerdo complementa la política de importación y es una especificación funcional; no significa que estas reglas estén implementadas.

## Informes, consultas y exportaciones

**Decisión confirmada para NaturalGestion:** se incluirá un módulo de informes con reportes de ventas, compras, gastos, stock, clientes, proveedores, caja y Club de Beneficios.

Los informes admitirán filtros por período y sucursal y, cuando corresponda, por producto, categoría, cliente o proveedor. Podrán consultarse por sucursal individual o consolidados a nivel comercio. Los consolidados deberán conservar la sucursal de origen de cada operación para permitir trazabilidad y análisis por establecimiento.

Se permitirá imprimir y exportar informes a PDF y Excel. La consulta y la exportación tendrán permisos diferenciados, respetando el alcance de sucursales autorizado para cada usuario. El acceso a informes y datos exportados quedará limitado al comercio correspondiente.

El catálogo de indicadores, fórmulas, columnas, agrupaciones, formatos y permisos específicos se detallará en los casos de uso. Esta decisión es una especificación funcional y no implica que el módulo esté implementado.

## Combos, recetas y producción

**Decisión confirmada para NaturalGestion:** se podrán configurar combos comerciales formados por varios productos, con un precio de venta propio. También se podrán definir recetas de elaboración que indiquen ingredientes y cantidades necesarias para producir un artículo.

Al confirmar una producción, el sistema descontará los ingredientes efectivamente utilizados del stock de la sucursal y registrará el ingreso del producto elaborado. Se contemplará el registro de mermas y desperdicios, con cantidades y motivos. El costo de producción se calculará a partir de los costos vigentes de los ingredientes, aplicando el método de valuación elegido por el comercio.

La trazabilidad deberá relacionar cada producción con la receta aplicada, ingredientes, cantidades consumidas, mermas, producto elaborado, costo, sucursal, usuario y fecha/hora. Los stocks y movimientos serán independientes por sucursal; las operaciones confirmadas no se borrarán y sus correcciones serán auditadas.

Quedan para los casos de uso la definición de versiones de recetas, rendimientos, unidades y conversiones, producción parcial, permisos, tratamiento de diferencias y detalle de cómo se reflejará el costo en el producto terminado. Este acuerdo es una especificación funcional; no significa que estas funciones estén implementadas.

## Fotografías y archivos adjuntos

**Decisión confirmada para NaturalGestion:** se podrán cargar y administrar fotografías de productos para sus fichas y el catálogo online, logotipos e imágenes del comercio, comprobantes de compras y gastos, documentos asociados a clientes y proveedores cuando corresponda, y archivos adjuntos a operaciones específicas.

Los archivos estarán aislados por comercio y vinculados al registro correspondiente. Su consulta, carga y administración respetarán los permisos del usuario y el alcance de sucursales cuando corresponda. Se mantendrá trazabilidad de su asociación con productos, entidades y operaciones.

Las copias de seguridad deberán contemplar tanto los archivos como sus metadatos y relaciones en la base de datos, de manera que una restauración por comercio no deje referencias rotas ni afecte archivos de otros comercios. Los formatos admitidos, tamaños máximos, versionado, almacenamiento, retención y reglas de eliminación se definirán en el diseño técnico. Esta decisión es una especificación funcional y no implica que la gestión de archivos esté implementada.

## Notificaciones y alertas

**Decisión confirmada para NaturalGestion:** se incluirá un sistema de notificaciones para eventos operativos y administrativos que requieran atención.

El relevamiento funcional inicial comprende alertas de stock mínimo o insuficiente; nuevos pedidos del catálogo y cambios de estado; compras pendientes de recepción; vencimientos y pagos de cuentas corrientes; cierres de caja pendientes y diferencias de arqueo; vencimientos próximos o efectivos de puntos del Club; vencimiento o problemas de suscripción; y otras alertas administrativas u operativas importantes.

Los canales aprobados inicialmente son la bandeja de notificaciones dentro de NaturalGestion y el correo electrónico cuando corresponda. Cada usuario podrá elegir los tipos de alertas y canales que desea recibir. La configuración deberá respetar los permisos, roles y sucursales asignadas: las alertas de una sucursal no se mostrarán a usuarios sin acceso a ella, mientras que los eventos generales del comercio se dirigirán a responsables autorizados. El Club mantiene alcance compartido entre sucursales, sin eliminar la identificación de la sucursal donde se originó cada evento.

Se requiere trazabilidad de generación y entrega, estados por canal, registro de errores e idempotencia para evitar duplicados. Las notificaciones informan; no sustituyen la confirmación, autorización ni registro formal de las operaciones.

Quedan expresamente fuera de esta decisión WhatsApp, SMS y notificaciones push de Android. Su eventual incorporación deberá aprobarse por separado.

Esta definición completa el relevamiento funcional de notificaciones, pero no significa que el módulo esté desarrollado.

## Estados y flujo de pedidos del catálogo

**Decisión confirmada para NaturalGestion:** el pedido enviado por el cliente recorrerá un flujo con los estados recibido, en revisión, aceptado, rechazado, preparando, listo para retirar o en camino, entregado y cancelado.

El estado recibido indica que el pedido quedó registrado; en revisión, que el comercio verifica disponibilidad y condiciones; aceptado, que confirma que puede atenderlo; rechazado, que no puede atenderlo y debe informar el motivo; preparando, que comenzó a armarlo; listo para retirar y en camino representan las etapas logísticas según la modalidad; entregado confirma la recepción por el cliente; cancelado registra la cancelación con su motivo e historial.

Cada transición deberá quedar registrada con fecha/hora y responsable, respetando los permisos. El cliente y el comercio deberán poder consultar el estado correspondiente. Los cambios relevantes podrán generar notificaciones según las preferencias aprobadas.

La aceptación no crea automáticamente una venta ni un cobro. El comercio deberá ejecutar expresamente la conversión a venta, conservando la relación con el pedido de origen y evitando duplicados. Quedan para los casos de uso las transiciones permitidas en detalle, la reserva de stock, los pedidos parciales, las cancelaciones en etapas avanzadas y las condiciones de entrega.

Esta definición es una especificación funcional; no significa que el flujo esté desarrollado.

## Reserva de stock para pedidos del catálogo

**Decisión confirmada para NaturalGestion:** no se reservarán existencias cuando el cliente envíe el pedido. Al aceptar el pedido, el comercio decidirá si compromete las cantidades disponibles.

Si reserva, las unidades comprometidas dejarán de estar disponibles para otras ventas y quedarán identificadas como stock reservado. Si acepta sin reservar, las existencias continuarán disponibles y podrán cambiar antes de la preparación. La cancelación o el vencimiento de la reserva liberarán las cantidades comprometidas. El plazo predeterminado será de 48 horas, configurable por comercio y uniforme para todas sus sucursales.

Al convertir el pedido en venta, el sistema deberá consumir la reserva sin generar un segundo descuento de stock. Si no hubo reserva, se aplicará la política general de disponibilidad y stock del comercio. La gestión deberá ser transaccional, auditable e idempotente.

Las reservas parciales, faltantes y cambios de cantidades se registrarán con trazabilidad; vencimiento y liberación serán automáticos, transaccionales e idempotentes. Los mecanismos de concurrencia se definirán en el diseño técnico. La reserva se asociará a la sucursal que atenderá el pedido. Esta definición es funcional y no significa que la reserva esté desarrollada.

## Atención parcial de pedidos del catálogo

**Decisión confirmada para NaturalGestion:** el comercio podrá proponer atender solo algunos productos o cantidades inferiores a las solicitadas. El cliente deberá aceptar o rechazar expresamente esa propuesta. La decisión quedará registrada en el historial del pedido.

Si acepta, se podrán realizar una o varias entregas parciales. Cada entrega identificará los productos y cantidades efectivamente entregados, fecha/hora, sucursal y responsable. La venta se generará por las cantidades entregadas, no por el total originalmente solicitado.

Las cantidades no entregadas podrán permanecer pendientes si ambas partes acuerdan continuar con el pedido. Si no se continuará con el remanente, deberá cancelarse expresamente y conservarse el motivo. El pedido se considerará entregado cuando no tenga cantidades pendientes; una entrega parcial por sí sola no lo cerrará como entregado.

Las reservas de stock se consumirán según las cantidades efectivamente entregadas y se liberarán para el remanente cancelado o cuya reserva venza. Quedan para los casos de uso los plazos para atender remanentes, la gestión de cambios de precio entre entregas y los estados detallados de entregas parciales.

Esta definición es una especificación funcional; no significa que la atención parcial esté desarrollada.

## Conversión de entregas parciales en ventas

**Decisión confirmada:** cada entrega parcial podrá convertirse en una venta independiente, vinculada al pedido y a la entrega correspondiente. La venta incluirá solamente las cantidades efectivamente entregadas.

Se conservarán los precios aceptados para esa entrega y el snapshot económico de la venta. Los cobros podrán ser totales o parciales, conforme a las reglas generales ya aprobadas. El pedido mantendrá el historial de todas las entregas y ventas vinculadas.

La conversión será idempotente: una misma entrega no podrá generar más de una venta. Los reintentos no duplicarán ventas, movimientos de stock ni movimientos financieros. La aceptación del pedido no generará automáticamente una venta ni un cobro.

Los detalles de restricciones, claves únicas y transacciones se resolverán en el diseño PostgreSQL.

## Vencimiento y renovación de reservas de stock

**Decisión confirmada:** la reserva de stock tendrá un plazo predeterminado de 48 horas, configurable por comercio y uniforme para sus sucursales. El sistema deberá avisar al comercio antes del vencimiento.

Si el cliente confirma que mantiene el pedido, el comercio podrá renovar la reserva. La renovación registrará responsable, fecha/hora y nuevo vencimiento. Al vencer, las cantidades aún reservadas se liberarán automáticamente, con registro auditable e idempotencia.

La expiración de la reserva no cancela automáticamente el pedido: este podrá permanecer pendiente de revisión. Para continuar con la atención deberá verificarse nuevamente la disponibilidad. Los avisos previos, cantidad de renovaciones y manejo de reservas parcialmente consumidas se detallarán en casos de uso.

## Configuración de costos de envío

**Decisión confirmada:** el comercio podrá ofrecer envíos gratuitos, tarifa fija por pedido, tarifas según zona, envío gratuito desde un importe mínimo de compra y tarifas particulares por sucursal.

El costo de envío se mostrará separado de los productos y quedará registrado en el pedido y, cuando corresponda, en la venta. El pedido conservará las condiciones informadas al cliente, aunque el comercio cambie posteriormente sus tarifas.

Para pedidos con entregas parciales y varias ventas vinculadas, se deberá evitar duplicar el costo de envío. La forma de distribuirlo entre entregas, zonas, mínimos, vigencias y excepciones se detallará en los casos de uso.
