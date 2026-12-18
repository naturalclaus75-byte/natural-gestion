# Reglas operativas propuestas — NaturalGestion

**Estado:** especificación funcional preliminar para revisión.  
**Alcance:** comercio con una o varias sucursales, web y Android offline-first.  
**Importante:** estas reglas son propuestas de diseño. No constituyen código implementado ni sustituyen la validación del usuario.

## 1. Jerarquía de configuración

Cuando una regla admita configuración por sucursal, se aplicará esta precedencia:

1. Valor específico de la sucursal.
2. Valor general del comercio.
3. Valor predeterminado del sistema.

La pantalla debe indicar si un valor es heredado o personalizado. Cambiar el valor general no debe sobrescribir excepciones existentes en sucursales.

## 2. Precios de venta

### Decisión confirmada
- Los precios serán comunes a todo el comercio por defecto.
- Se podrán definir excepciones de precio para productos determinados en sucursales específicas, sin modificar el precio general ni los precios de las demás sucursales.
- Para resolver el precio efectivo: excepción activa del producto en la sucursal → precio/lista general del comercio.
- La excepción debe conservar alcance, vigencia, autoría e historial; al retirarla, vuelve a aplicarse el precio general.
- Cada venta conserva una instantánea del nombre, código, presentación, cantidad, precio unitario, descuento e impuestos informativos aplicados.
- Modificar el precio del catálogo no modifica ventas anteriores.
- Los precios manuales tienen prioridad sobre los sugeridos.
- Los precios sugeridos se calculan según margen/recargo configurado, pero nunca cambian silenciosamente un precio manual.
- El historial registra precio anterior, precio nuevo, fecha, usuario, lista y alcance (comercio o sucursal).

### Controles
- Moneda y precisión decimal definidas por comercio.
- Regla de redondeo explícita y uniforme.
- Permisos diferenciados para consultar, modificar y autorizar excepciones.
- Opcionalmente, precio mínimo o margen mínimo con advertencia o autorización, sin bloquear por defecto.

## 3. Costos y valuación de inventario

### Propuesta predeterminada
- El costo de inventario se calcula por sucursal, porque cada una puede recibir mercadería a costos y fechas diferentes.
- Método inicial configurable por comercio: último costo o promedio ponderado móvil. El método elegido debe quedar registrado y no cambiarse retroactivamente.
- Los costos se expresan en la unidad base del producto y en la moneda del comercio.
- Una recepción de compra registra el costo de adquisición y actualiza el costo de la sucursal receptora.
- Los gastos atribuibles a la compra podrán distribuirse entre sus renglones mediante un criterio explícito (por importe, cantidad o peso); no se incorporan automáticamente sin configuración.
- Las ventas guardan una instantánea del costo usado para informes de margen.
- Una transferencia conserva el costo contable de origen como costo de entrada en destino, salvo que una política de costeo aprobada defina otro tratamiento.
- Los cambios de método requieren fecha de vigencia, autorización y procedimiento de transición.

### Decisión confirmada
- El comercio podrá seleccionar entre último costo y promedio ponderado móvil.
- La selección será única para todo el comercio y se aplicará a todas sus sucursales; no se permitirá elegir un método distinto por sucursal.
- El método elegido quedará registrado y no se aplicará retroactivamente. Cualquier cambio posterior requerirá fecha de vigencia, autorización y procedimiento de transición.

## 4. Stock, mínimos y faltantes

- Cada sucursal mantiene saldo propio por producto.
- El stock mínimo y punto de reposición se configuran por producto y sucursal.
- Al vender, el sistema muestra advertencias de stock insuficiente o mínimo alcanzado.
- **Decisión confirmada:** por defecto se permite continuar con stock insuficiente y registrar saldo negativo. Cada comercio puede activar una política que bloquee la venta cuando no haya stock suficiente.
- La política es única por comercio y rige en todas sus sucursales; el saldo negativo, si se permite, se registra únicamente en la sucursal de la venta.
- La validación y la advertencia deben funcionar tanto online como offline. El dispositivo debe aplicar la última configuración sincronizada y registrar su versión; al sincronizar, las operaciones se concilian sin duplicarse.
- Los ajustes requieren motivo y permiso; los ajustes sensibles pueden requerir autorización.
- Los saldos se obtienen del libro de movimientos; cualquier saldo almacenado es una proyección reconciliable.
- No se permite editar directamente un saldo sin generar su movimiento correspondiente.

## 5. Transferencias entre sucursales

### Flujo confirmado
1. Crear la transferencia en la sucursal de origen, indicando destino y detalle.
2. Validar disponibilidad y mostrar advertencias; no se descuenta stock ni se considera transferida la mercadería antes del despacho.
3. **Despacho obligatorio:** registrar la salida de origen y cambiar el estado a «En tránsito». No existe transferencia inmediata.
4. **Recepción obligatoria:** la sucursal de destino confirma las cantidades efectivamente recibidas. Solo entonces se registra la entrada en destino.
5. Si hay diferencias, registrar faltantes/sobrantes y su motivo; nunca ajustar silenciosamente. Se admite recepción parcial y quedan pendientes las cantidades no recibidas hasta su resolución.
6. Cerrar la transferencia una vez resueltas las cantidades despachadas, recibidas y las diferencias; conservar quién preparó, despachó y recibió.

Estados: borrador → despachada/en tránsito → recibida parcial o totalmente → cerrada. Cancelar antes del despacho no genera movimientos. Después del despacho, cualquier cancelación o corrección requiere retorno o reversión auditada. La mercadería en tránsito se informa separada del stock disponible.

### Controles
- Origen y destino deben ser sucursales activas del mismo comercio y no pueden coincidir.
- La persona que despacha necesita permiso en origen; quien recibe necesita permiso en destino.
- La recepción offline se encola y sincroniza con clave idempotente.
- Informes muestran mercadería en tránsito separada del stock disponible.

## 6. Caja, turnos y medios de pago

**Decisión confirmada:** las cajas, sesiones, aperturas, cierres y saldos se administran de forma independiente por sucursal. Los informes podrán consolidar resultados de varias sucursales, pero sin mezclar ni trasladar sus movimientos o saldos de caja. Cada caja admite una sola sesión abierta simultáneamente, incluso si se intenta operar desde dispositivos diferentes; para abrir una nueva sesión, la anterior debe estar cerrada o resuelta mediante un procedimiento autorizado.

- Cada caja pertenece a una sucursal.
- Una caja puede tener sesiones/turnos sucesivos, pero **no puede tener más de una sesión abierta simultáneamente**, independientemente del usuario o dispositivo.
- Apertura: fondo inicial por medio de pago.
- Durante el turno se registran cobros, ingresos, retiros, devoluciones y otros movimientos identificados.
- Cierre: saldo teórico calculado, importe contado/declarado y diferencia.
- El cierre no modifica ventas ni pagos originales; registra el arqueo y la diferencia.
- Los medios de pago se configuran a nivel comercio y pueden habilitarse por sucursal.
- Los movimientos de caja tienen usuario, fecha, sucursal, caja, sesión y referencia a la operación que los originó.
- Reabrir un turno cerrado requiere permiso especial y deja auditoría.
- **Decisión confirmada:** una misma caja no puede tener dos sesiones abiertas simultáneamente, aunque los intentos provengan de dispositivos distintos. Un dispositivo no podrá abrir una caja que ya tenga una sesión activa. El cierre o resolución de la sesión debe preceder a una nueva apertura.

## 7. Clientes compartidos

**Decisión confirmada:** el registro de clientes es único para todo el comercio y está disponible desde todas sus sucursales. No se crean fichas separadas por sucursal para una misma persona.

- Cada venta registra la sucursal y el usuario que la originó.
- El historial del cliente es unificado y puede filtrarse por sucursal, sujeto a los permisos del usuario.
- Los datos de contacto y observaciones mantienen controles de acceso.
- Los duplicados se resuelven mediante una operación de fusión auditada, sin borrar ni alterar las ventas históricas.
- Un cliente “Consumidor final” puede representarse como cliente opcional/nulo o entidad especial de sistema; se elegirá una única convención técnica para evitar duplicados.

## 8. Club de Beneficios entre sucursales

**Decisión confirmada:** el Club funciona como un programa único y compartido por todo el comercio.

- Un cliente socio acumula puntos por compras elegibles realizadas en cualquiera de las sucursales.
- El saldo y el historial de puntos son únicos para el socio y pueden consultarse desde cualquier sucursal.
- Los premios pueden canjearse en cualquiera de las sucursales, sin quedar restringidos a la sucursal donde se originaron los puntos.
- Las reglas de acumulación, categorías, promociones, recompensas y condiciones de canje son comunes a todo el comercio; no se configuran de manera independiente por sucursal.
- Cada movimiento del ledger identifica la sucursal donde se generaron, ajustaron, vencieron o canjearon los puntos, además de la operación y el usuario que lo originaron.
- Los canjes deben validar y descontar el saldo compartido de forma transaccional para impedir que dos sucursales consuman simultáneamente los mismos puntos.
- La operatoria offline deberá encolar los movimientos con identificadores idempotentes y conciliar el saldo compartido al sincronizar; la resolución de concurrencia se definirá en el diseño técnico de sincronización.

## 8.1. Vencimiento de puntos del Club

**Decisión confirmada:** los puntos vencerán por antigüedad de cada lote de acreditación, no por inactividad global del socio.

- Cada acreditación constituye un lote identificable, con fecha de generación, cantidad original, saldo remanente y fecha de vencimiento.
- El plazo predeterminado será de 12 meses y podrá configurarse por comercio; se conservará el plazo aplicado al crear cada lote.
- Al utilizar puntos, se consumirán primero los lotes con vencimiento más próximo (FEFO); a igualdad de vencimiento, los más antiguos.
- El socio podrá consultar saldo disponible y puntos próximos a vencer.
- Cada vencimiento generará un movimiento auditable en el ledger, vinculado al lote y con sucursal/fecha de procesamiento.
- Los vencimientos y consumos deberán ser transaccionales e idempotentes.

## 9. Usuarios, roles y permisos

### Roles iniciales sugeridos
- Propietario: administración total del comercio.
- Administrador: configuración, usuarios y operaciones autorizadas.
- Encargado: gestión operativa de una o varias sucursales.
- Vendedor/cajero: ventas, pedidos y cobros según alcance.
- Operador de stock: compras, recepción, ajustes y transferencias según alcance.
- Consulta: lectura de información autorizada.

### Principios
- Los roles son plantillas; los permisos efectivos se derivan de permisos explícitos.
- La membresía define a qué comercio pertenece el usuario.
- El alcance de sucursales limita dónde puede ejecutar cada permiso.
- Los permisos se separan por acción: ver, crear, editar, anular, aprobar, exportar y administrar.
- El usuario no puede concederse permisos ni cambiar su propio rol salvo que otra autoridad lo permita.
- La autorización se valida en servidor. Ocultar botones en la interfaz no es una medida de seguridad.
- Las operaciones realizadas offline se vuelven a validar al sincronizar. Si el permiso fue revocado, la operación queda en conflicto para revisión; no se aplica automáticamente.
- Los cambios de roles, permisos y sucursales autorizadas quedan auditados.

## 10. Operación sin conexión y sincronización

### Alcance offline confirmado para la primera versión

**Decisión confirmada:** la primera versión Android permitirá trabajar sin conexión con el siguiente alcance:

- Consultar productos, clientes y precios previamente sincronizados.
- Registrar ventas con la última lista de precios sincronizada, aunque esté desactualizada. La interfaz debe advertirlo e indicar cuándo se sincronizó por última vez.
- Registrar cobros asociados a ventas.
- Consultar stock según la última información sincronizada, identificándolo como dato potencialmente desactualizado.
- Encolar las operaciones realizadas offline y sincronizarlas cuando vuelva la conexión.

Quedan fuera del alcance offline de la primera versión: compras, transferencias entre sucursales, ajustes de inventario y canjes del Club de Beneficios. Se podrán incorporar en etapas posteriores, una vez definidos y probados sus controles de concurrencia, autorización y conciliación. La exclusión offline no impide que esas operaciones estén disponibles cuando el dispositivo esté conectado.

### Datos y operaciones
- Android conserva localmente los datos necesarios para las sucursales autorizadas y la actividad operativa.
- Cada operación offline recibe UUID, identificador de dispositivo, usuario, comercio, sucursal, hora local, secuencia y clave idempotente.
- La cola outbox conserva estado: pendiente, enviando, sincronizada, requiere revisión o rechazada.
- Reintentar una operación no puede duplicar ventas, cobros, movimientos, transferencias ni puntos.
- Los cambios maestros (por ejemplo, descripción de producto) pueden usar control de versión y resolución de conflictos.
- Las operaciones financieras y de inventario no se resuelven con “última escritura gana”; se concilian mediante eventos y reglas explícitas.

### Conflictos
- Dos ventas offline del mismo stock pueden generar saldo negativo; la política de stock decide si se permite o se requiere revisión.
- **Decisión confirmada:** si el dispositivo está offline, se permite vender con la última lista de precios sincronizada, aunque esté desactualizada, sin requerir autorización adicional por ese solo motivo.
- La interfaz debe advertir que los precios pueden no estar actualizados e indicar la fecha/hora de la última sincronización de la lista.
- Cada venta conserva el precio efectivamente mostrado y aceptado, junto con la versión de la lista utilizada; la sincronización no modifica retroactivamente el precio ni el importe de la venta.
- Una sucursal desactivada o un usuario revocado impiden nuevas operaciones sincronizadas, salvo proceso de recuperación autorizado.
- La interfaz muestra fecha de última sincronización y cantidad de operaciones pendientes.

## 11. Informes y consolidación multisucursal

- Todo informe operativo admite filtro por período y sucursal.
- Los usuarios autorizados pueden seleccionar “Todas las sucursales”.
- Los informes consolidados suman operaciones, pero no mezclan saldos físicos: muestran stock por sucursal y total consolidado como dato adicional.
- Transferencias se excluyen de ventas y compras; se muestran en informes de movimientos internos.
- Las ventas se atribuyen a la sucursal donde se registraron.
- Los informes financieros distinguen ventas, cobros, cuentas pendientes, devoluciones y anulaciones.
- Los totales deben poder rastrearse hasta las operaciones que los componen.

## 12. Anulaciones y reversiones

**Decisión confirmada:** ninguna operación confirmada podrá eliminarse físicamente. Las ventas, compras, cobros, movimientos de inventario, transferencias, ajustes y demás documentos confirmados conservarán su registro original.

- La anulación o corrección se realizará mediante un evento de anulación y los movimientos compensatorios que correspondan, enlazados con la operación original.
- Se conservarán usuario responsable, fecha/hora, sucursal, motivo y autorización cuando corresponda.
- Los movimientos financieros, de stock y de puntos del Club se revertirán mediante asientos compensatorios; no se borrarán ni reescribirán los movimientos originales.
- La operación original quedará identificada con su estado (por ejemplo, anulada o parcialmente revertida) y seguirá disponible para consulta y auditoría.
- La reversión debe ser idempotente para impedir que un reintento genere compensaciones duplicadas.
- Las reglas específicas de qué operaciones pueden anularse, los plazos y los permisos se detallarán por tipo de documento.

## 13. Auditoría y trazabilidad

Registrar al menos:
- usuario y membresía que ejecutaron la acción;
- comercio y sucursal;
- tipo de acción y entidad afectada;
- fecha/hora del servidor y, cuando proceda, hora del dispositivo;
- valores anteriores/nuevos o referencia al evento;
- motivo de ajustes, anulaciones y autorizaciones excepcionales;
- identificador de operación e idempotencia.

No almacenar contraseñas, tokens ni secretos en eventos de auditoría. Las auditorías no deben poder ser editadas por usuarios operativos.

## 14. Matriz de decisiones propuestas

| Tema | Propuesta inicial |
|---|---|
| Catálogo | Compartido por comercio |
| Precios | Comunes por defecto; excepciones por sucursal |
| Costos | Calculados por sucursal |
| Método de costo | Seleccionable por comercio; el mismo método rige en todas sus sucursales |
| Stock | Independiente por sucursal |
| Stock negativo | Decisión confirmada: permitido con advertencia por defecto; bloqueo configurable por comercio y uniforme entre sucursales |
| Transferencias | Decisión confirmada: despacho y recepción obligatorios; sin transferencia inmediata; recepción parcial y diferencias auditadas |
| Cajas | Independientes por sucursal; una sola sesión abierta por caja, sin aperturas simultáneas desde distintos dispositivos (decisión confirmada) |
| Clientes | Compartidos por comercio |
| Club | Decisión confirmada: programa, socios, puntos, reglas y recompensas compartidos; acumular, consultar y canjear en cualquier sucursal; movimientos identifican sucursal; vencimiento por lote, 12 meses predeterminados y configurable por comercio |
| Informes | Por sucursal o consolidados |
| Android offline | Decisión confirmada para primera versión: consulta de productos/clientes/precios y stock sincronizados; registro offline de ventas y cobros; cola idempotente. Compras, transferencias, ajustes de inventario y canjes del Club quedan para etapas posteriores |
| Anulaciones | Reversiones auditadas; no borrado destructivo |

## 14.1. Copias de seguridad y recuperación

**Decisión confirmada:** NaturalGestion tendrá una política centralizada de respaldo y recuperación con estos mínimos:

- Copias automáticas diarias de la base de datos.
- Recuperación a un momento determinado (PITR) con una ventana de 7 días.
- Retención de copias diarias durante 30 días.
- Restauración selectiva de un comercio (tenant), sin afectar los datos de otros comercios.
- Toda restauración requiere autorización y deja auditoría de solicitante, autorizador, ejecutor, alcance, momento objetivo y resultado.
- Se realizarán pruebas periódicas de restauración y verificación de integridad.

La política de respaldo deberá cubrir también los archivos del comercio y definir cómo se coordinan con la recuperación de la base de datos. Los objetivos cuantitativos RPO/RTO, proveedor, región y detalles de implementación se fijarán al seleccionar la infraestructura, sin reducir los mínimos aquí aprobados.

## 15. Decisiones que requieren validación del usuario

Las decisiones operativas enumeradas en este documento ya fueron confirmadas para el alcance actual, incluido el vencimiento de puntos por lote y la política inicial de copias de seguridad y recuperación. Las cuestiones de detalle técnico que aún requieran definición se resolverán durante el diseño de sincronización y la especificación de casos de uso.

---
Estas reglas son una base de diseño, no una declaración de funciones implementadas.

## 10.1. Política confirmada de sincronización y conflictos offline

**Decisión confirmada:** al recuperar conexión, Android enviará las operaciones offline pendientes mediante una cola durable y un protocolo idempotente. La sincronización no descartará silenciosamente operaciones ni alterará los importes históricos aceptados.

- Cada operación tendrá un identificador único global y una clave de idempotencia estable, además de comercio, sucursal, usuario, dispositivo, fecha/hora de creación local y contexto/versiones relevantes.
- El servidor verificará identidad, pertenencia al comercio, permisos vigentes, acceso a la sucursal, estado de las entidades y reglas de negocio antes de aceptar cada operación.
- Los reintentos con el mismo identificador no podrán duplicar ventas, cobros ni sus efectos asociados.
- Las ventas y los cobros registrados offline conservarán sus importes, precios, descuentos y demás datos efectivamente aceptados en el dispositivo. La sincronización no los recalculará retroactivamente.
- Si una operación no puede aplicarse por permisos revocados, sucursal inactiva, referencias incompatibles u otro conflicto, quedará identificada como pendiente de revisión o rechazada con motivo explícito; no se eliminará de la cola sin resolución trazable.
- El usuario podrá consultar el estado de las operaciones: pendientes, en proceso, sincronizadas, fallidas o que requieren intervención, con detalle del motivo cuando corresponda.
- La resolución de conflictos financieros, de inventario y de caja deberá respetar las reglas específicas de cada dominio. No se aplicará una política general de «última escritura gana».
- La política de stock negativo previamente aprobada seguirá rigiendo al conciliar ventas offline; la sincronización deberá registrar los efectos en la sucursal de origen y aplicar la configuración vigente según las reglas de versionado definidas.
- Toda aceptación, rechazo, reintento y resolución deberá conservar trazabilidad e idempotencia.

Los algoritmos de ordenamiento, bloqueo, conciliación de concurrencia y resolución automática por tipo de operación se definirán durante el diseño técnico; esta decisión establece el comportamiento funcional esperado, no una implementación ya realizada.

## 12.1. Devoluciones de ventas

**Decisión confirmada:** las devoluciones deberán vincularse siempre con la venta original y con los renglones devueltos. Se admitirán devoluciones totales o parciales, sin superar las cantidades efectivamente vendidas menos devoluciones anteriores.

- La devolución registrará productos, cantidades, importes y condiciones correspondientes a los renglones originales.
- La mercadería solo incrementará el stock después de confirmar su recepción física. El movimiento se registrará en la sucursal donde se recibe la devolución, que no necesariamente tiene que ser la sucursal de la venta original; cualquier diferencia de sucursal deberá quedar identificada y auditada.
- **El importe reconocido por la devolución se acreditará íntegramente a favor del mismo cliente para futuras compras dentro del mismo comercio. No se reintegrará dinero en efectivo ni por el medio de pago original; tampoco se permitirá transferir ese crédito a otro cliente ni retirarlo de caja.**
- El crédito generado por la devolución se registrará como movimiento identificable del ledger de créditos del cliente, vinculado con la devolución y la venta original. Su aplicación posterior respetará las reglas generales: mismo cliente y comercio, aplicación hasta el importe pendiente de una compra y conservación del remanente para compras futuras.
- Si la venta generó puntos del Club, se calculará y registrará la reversión que corresponda a los importes devueltos, respetando el ledger, los lotes de acreditación, los consumos ya realizados y los vencimientos. No se borrarán ni reescribirán movimientos previos.

- **Si los puntos de la venta ya fueron utilizados, la devolución no se bloqueará por saldo insuficiente:** se descontarán primero los puntos que permanezcan disponibles de los lotes correspondientes y la cantidad no recuperable se registrará como saldo negativo/deuda de puntos del socio. Las acreditaciones futuras se aplicarán primero a cancelar esa deuda; solo el excedente generará puntos disponibles en un lote nuevo.
- Los puntos de los lotes que ya vencieron no se reactivarán. La reversión conservará la relación con los lotes y movimientos originales, y registrará los ajustes compensatorios necesarios.
- La devolución conservará usuario responsable, fecha/hora, sucursal, motivo y vínculo con la venta y sus renglones.
- Las devoluciones confirmadas no se eliminarán físicamente; cualquier corrección posterior se hará mediante una reversión auditada e idempotente.
- Los permisos para registrar y aprobar devoluciones se definirán en los casos de uso y matriz de permisos. La acreditación del crédito deberá formar parte de la misma operación transaccional de confirmación.

La operación deberá ser transaccional en sus efectos sobre documento de devolución, stock, ledger de crédito del cliente y puntos. Las reglas para devoluciones de ventas originalmente registradas offline se ajustarán al protocolo de sincronización y conciliación aprobado.

## 12.2. Devoluciones a proveedores

**Decisión confirmada:** toda devolución a proveedor deberá vincularse con la compra original y con sus renglones. Se admitirán devoluciones parciales o totales, sin superar las cantidades compradas que permanezcan disponibles para devolución, descontando devoluciones anteriores.

- La salida de mercadería se registrará en la sucursal que efectivamente la entrega, al confirmar el despacho físico.
- Se registrará el motivo, proveedor, sucursal, usuario, fecha/hora, cantidades, costos de referencia y comprobantes asociados.
- El efecto económico se documentará según corresponda como reintegro del proveedor, nota de crédito o saldo a favor. Se conservará el vínculo con la compra original y el documento del proveedor.
- El costo de inventario y los informes de compras se ajustarán mediante movimientos compensatorios trazables, sin modificar ni borrar la compra original ni su historial.
- Si el proveedor emite una nota de crédito pendiente de aplicación o un reintegro posterior, el documento y su estado financiero deberán poder consultarse separadamente de la salida física.
- Las devoluciones confirmadas no se eliminarán físicamente. Toda corrección posterior requerirá una reversión auditada e idempotente.
- La confirmación deberá mantener consistencia transaccional entre el documento de devolución y el movimiento de inventario; los efectos financieros se registrarán con su propio estado y trazabilidad.

Los permisos, el tratamiento de costos según el método de valuación seleccionado y los casos de devolución sin reintegro inmediato se detallarán en los casos de uso.

## 6.1. Cobros parciales y múltiples medios de pago

**Decisión confirmada:** una venta podrá cancelarse en un único pago o mediante varios cobros parciales. Cada cobro podrá componerse de uno o más medios de pago.

- Cada pago registrará importe, fecha/hora, usuario, sucursal receptora, medios de pago e importes asignados a cada medio.
- El saldo pendiente de la venta se calculará a partir de su importe y los cobros confirmados, considerando las anulaciones y devoluciones que correspondan.
- Los pagos podrán realizarse en fechas diferentes y en sucursales distintas de aquella donde se originó la venta. Se conservará la sucursal que recibió cada pago.
- Cada cobro recibido afectará la caja de la sucursal receptora y la sesión de caja correspondiente, cuando el medio y la operación impliquen movimiento de caja.
- No se permitirá cobrar un importe superior al saldo pendiente salvo que el excedente se registre explícitamente como anticipo/crédito a favor del mismo cliente, con aplicación exclusiva a futuras compras del mismo comercio según la política confirmada en el apartado 6.2.
- Los cobros confirmados no se eliminarán físicamente. Las anulaciones o correcciones se registrarán mediante movimientos compensatorios auditados e idempotentes.
- El historial de la venta y la cuenta corriente del cliente mostrarán los pagos, saldos y sucursales intervinientes, respetando los permisos de consulta.

La distribución de un cobro entre medios de pago deberá sumar exactamente el importe total del cobro. Las reglas de conciliación, comisiones y liquidaciones de medios electrónicos se especificarán en los casos de uso.

## 6.2. Anticipos y saldos a favor de clientes

**Decisión confirmada:** el comercio podrá registrar anticipos entregados por clientes antes de una compra y créditos originados por importes cobrados por encima del saldo exigible de sus ventas, así como créditos generados por devoluciones de ventas. Estos importes constituirán saldo a favor del cliente en su cuenta corriente.

- El saldo a favor pertenece al cliente y es compartido por todas las sucursales del comercio.
- Podrá aplicarse total o parcialmente al pago de una o más ventas futuras del mismo cliente y comercio, incluso si se originó en otra sucursal.
- Cada anticipo, crédito, aplicación o reversión identificará comercio, sucursal, usuario, fecha/hora, importe y operación relacionada cuando corresponda.
- La aplicación se registrará como movimiento explícito y reducirá el crédito disponible; no modificará ni sobrescribirá el cobro original.
- El sistema impedirá aplicar un importe superior al saldo disponible o consumir dos veces el mismo crédito, incluso ante operaciones concurrentes. La validación y el débito del saldo serán transaccionales e idempotentes.
- Los anticipos y saldos a favor, incluidos los originados por devoluciones, solo podrán utilizarse para futuras compras del mismo cliente dentro del mismo comercio. No serán reembolsables en efectivo, no se transferirán a otro cliente ni generarán una salida de caja para cancelar el crédito.
- Las correcciones se harán mediante movimientos compensatorios auditados; no se eliminarán movimientos confirmados.
- Esta decisión no habilita por sí sola la creación ni la aplicación offline de anticipos/saldos a favor. Su alcance offline se definirá expresamente en una etapa posterior.

## 6.3. Pagos a proveedores y cuenta corriente

**Decisión confirmada:** las compras podrán registrarse pagadas al contado o a crédito. Cada proveedor tendrá una cuenta corriente única dentro del comercio, compartida por todas sus sucursales.

- Se admitirán pagos totales y parciales, en uno o varios momentos y desde distintas sucursales.
- Cada pago identificará proveedor, comercio, sucursal que realiza el pago, usuario, fecha/hora, importe, uno o más medios de pago y documentos/deudas a los que se aplica.
- Cuando un pago combine medios, la suma de sus componentes deberá coincidir con el importe total del pago.
- Los anticipos al proveedor y los importes pagados en exceso generarán crédito a favor del comercio en la cuenta corriente del proveedor.
- Los créditos podrán aplicarse total o parcialmente a compras o deudas futuras del mismo proveedor, aunque se originaran en otra sucursal.
- El sistema impedirá aplicar créditos inexistentes, duplicados o superiores al saldo disponible, y evitará pagos superiores a la deuda pendiente salvo que se registren explícitamente como anticipo/crédito. Las validaciones y aplicaciones serán transaccionales e idempotentes.
- Las notas de crédito y reintegros del proveedor se registrarán como movimientos independientes, vinculados a la compra, devolución o crédito que corresponda; no modificarán ni eliminarán la compra original.
- Cada movimiento conservará sucursal, usuario, fecha/hora, importe, medio y referencia documental. Los movimientos de efectivo y otros medios que afecten caja se imputarán a la sucursal que efectuó el pago o recibió el reintegro.
- Las correcciones se harán mediante movimientos compensatorios auditados; no se borrarán movimientos confirmados.
- Esta decisión no habilita por sí sola pagos, anticipos ni aplicaciones de créditos offline. Su alcance offline se definirá separadamente.

## 6.4. Medios de pago y conciliación

**Decisión confirmada:** los medios de pago serán configurables a nivel comercio y podrán habilitarse o deshabilitarse por sucursal. El catálogo inicial contemplará efectivo, transferencia bancaria, tarjetas de débito y crédito, billeteras virtuales, cheques y medios personalizados.

- Cada medio tendrá una clasificación operativa y financiera que determine si representa fondos disponibles inmediatamente o importes pendientes de acreditación.
- El registro de un cobro no implicará que todos los medios estén acreditados o disponibles. Se conservarán por separado la fecha del cobro, la fecha prevista y la fecha efectiva de acreditación.
- Los medios electrónicos con liquidación posterior deberán permitir registrar liquidaciones por lote o período, vinculándolas con los cobros originales.
- La conciliación comparará importes brutos cobrados con importes efectivamente acreditados y permitirá identificar comisiones, retenciones, ajustes, diferencias y operaciones aún pendientes.
- Cada liquidación conservará proveedor/operador, referencia externa, fechas, importe bruto, comisiones, retenciones, importe neto acreditado, cuenta receptora y estado de conciliación.
- Las diferencias no se corregirán modificando el cobro original: se registrarán como conceptos separados, con motivo, usuario y trazabilidad.
- Los fondos disponibles y pendientes se mostrarán diferenciados en informes y consultas financieras. Los saldos de caja seguirán perteneciendo a la sucursal correspondiente; la conciliación bancaria o del operador no trasladará fondos entre cajas.
- Los medios personalizados deberán permitir definir nombre y comportamiento operativo, respetando los controles de permisos y auditoría.

## Movimientos internos de caja, arqueos y cierres

**Decisión confirmada:** NaturalGestion distinguirá los movimientos internos de caja de las ventas y los cobros, con registro y trazabilidad propios.

- **Ingresos:** permiten incorporar fondos a una caja por conceptos que no provienen directamente de una venta o cobro. Deben indicar tipo, motivo, importe, medio de pago, sucursal, caja, sesión, usuario y fecha/hora.
- **Retiros:** permiten extraer fondos por gastos, depósitos bancarios u otros motivos. Deben registrar los mismos datos de trazabilidad y el destino o concepto del retiro.
- **Transferencias entre cajas:** se registran como una operación vinculada entre caja de origen y caja de destino, incluso cuando pertenezcan a sucursales diferentes. Deben identificarse despacho y recepción; el importe no se considerará recibido en destino hasta su confirmación. Las diferencias requieren motivo y auditoría. La transferencia no crea ventas ni cobros.
- **Arqueos:** se realizan por medio de pago y comparan el saldo teórico con el importe contado o declarado. El resultado conserva ambos valores y la diferencia.
- **Sobrantes y faltantes:** se registran como diferencias independientes, con motivo, usuario, fecha/hora y autorización cuando corresponda. No se corrigen silenciosamente los movimientos que originaron el saldo teórico.
- **Cierres:** conservan el resumen del turno, saldos teóricos, importes arqueados y diferencias. Una vez confirmado, el cierre no se modifica directamente. Una reapertura será excepcional, requerirá permiso/autorización y dejará registro de quién la solicitó, autorizó y ejecutó, motivo y cambios posteriores.

Las cajas y sus saldos siguen siendo independientes por sucursal. Cada caja admite una sola sesión abierta a la vez, sin importar el dispositivo. Los informes podrán consolidar resultados, pero mantendrán identificadas las cajas y sucursales de origen.

**Alcance offline:** los ingresos, retiros, transferencias entre cajas, arqueos y cierres no estarán habilitados offline en la primera versión Android. Su incorporación requerirá definir y probar controles de concurrencia, idempotencia y conciliación.

## 6.6. Inventarios físicos y ajustes de stock

**Decisión confirmada:** se permitirán inventarios físicos completos o parciales por sucursal, producto, categoría o sector.

- El conteo podrá realizarse mientras la sucursal continúa operando. El sistema deberá identificar los movimientos de stock ocurridos desde el inicio del conteo para calcular la diferencia sobre una base consistente y evitar que ventas, recepciones u otros movimientos posteriores distorsionen el resultado.
- Durante el conteo se registrarán las cantidades físicas observadas sin modificar el stock teórico ni generar ajustes automáticamente.
- Antes de confirmar, se presentará por producto el stock teórico considerado, la cantidad contada y la diferencia resultante, con posibilidad de revisar discrepancias.
- La confirmación generará movimientos de ajuste positivos o negativos en la sucursal correspondiente. Cada ajuste conservará inventario/conteo de origen, producto, cantidad, motivo, usuario y fecha/hora.
- Se podrán configurar umbrales o tipos de diferencia que requieran aprobación de un encargado o administrador. Los permisos para contar, revisar, confirmar y autorizar deberán distinguirse.
- El conteo original y sus resultados permanecerán auditables. Las correcciones posteriores se harán mediante movimientos compensatorios vinculados, nunca editando o eliminando movimientos confirmados.
- **Alcance offline:** los inventarios físicos y ajustes no estarán disponibles offline en la primera versión Android. Su incorporación posterior requerirá controles de concurrencia, idempotencia y conciliación.

## 6.7. Compras y recepción física de mercadería

**Decisión confirmada:** registrar una compra no incrementará por sí mismo el stock. El inventario aumentará únicamente al confirmar la recepción física de los productos en una sucursal.

- Una compra podrá registrarse antes de que llegue la mercadería y conservará sus cantidades pendientes de recepción.
- Se permitirán una o varias recepciones parciales, en fechas diferentes, vinculadas a la misma compra y a sus renglones.
- Cada recepción identificará sucursal receptora, productos, cantidades efectivamente recibidas, usuario y fecha/hora. Las cantidades recibidas no podrán superar lo pendiente de recepción, salvo que exista una corrección autorizada y documentada de la compra.
- Las cantidades aún no recibidas permanecerán pendientes y visibles. Las diferencias entre lo solicitado/documentado y lo recibido deberán registrarse y resolverse explícitamente; no se cerrarán ni ajustarán de manera silenciosa.
- Al confirmar cada recepción, se generarán los movimientos de entrada de stock y se actualizará el costo de inventario de la sucursal receptora según el método seleccionado por el comercio (último costo o promedio ponderado móvil). El costo se calculará sobre mercadería efectivamente recibida y conforme a las reglas de costeo aprobadas.
- Las recepciones confirmadas conservarán su detalle e historial. Las correcciones posteriores se realizarán mediante movimientos compensatorios y auditoría, sin modificar ni eliminar los registros originales.
- **Alcance offline:** compras y recepciones no estarán disponibles offline en la primera versión Android.

## 16. Gastos del comercio

**Decisión confirmada:** NaturalGestion permitirá registrar gastos generales del comercio y gastos vinculados a compras. Las categorías serán configurables por comercio.

Cada gasto conservará, como mínimo, sucursal a la que se atribuye, fecha, categoría, descripción, importe, usuario responsable y comprobante adjunto cuando exista. También podrá vincularse con un proveedor y, cuando corresponda, con una compra.

Los gastos podrán registrarse pagados o pendientes. Se admitirán pagos totales o parciales y la combinación de uno o más medios de pago; la suma de los componentes de cada pago deberá coincidir con el importe efectivamente pagado. Cada pago identificará la sucursal que lo realiza y afectará únicamente sus fondos/caja, según el medio utilizado. Los importes pendientes permanecerán identificados como deuda hasta su cancelación.

Los gastos directamente atribuibles a la adquisición de mercadería podrán distribuirse entre los renglones de la compra mediante un criterio explícito y trazable (por ejemplo, importe, cantidad o peso). La distribución afectará el costo de adquisición de los productos recibidos, respetando el método de valuación seleccionado por el comercio. El gasto financiero original y sus pagos se registrarán una sola vez: su asignación al costo no generará un segundo egreso, una segunda deuda ni un segundo gasto financiero. Los importes no atribuibles a mercadería permanecerán como gastos del período.

Los gastos y pagos confirmados no se eliminarán ni modificarán destructivamente. Las correcciones se harán mediante movimientos compensatorios vinculados, con motivo, usuario, fecha/hora y autorización cuando corresponda. El registro y la gestión de gastos quedan fuera del alcance offline de la primera versión Android.

## 17. Suscripciones, período de gracia y suspensión

**Decisión confirmada:** NaturalGestion funcionará mediante suscripciones mensuales por comercio. Cada suscripción conservará su fecha de vencimiento y estado.

- Ante un vencimiento impago, comenzará un período de gracia de 7 días. Durante ese período se enviarán avisos al administrador del comercio y la operatoria continuará normalmente.
- Al finalizar la gracia sin regularización, la suscripción pasará a estado suspendido.
- Durante la suspensión no se podrán registrar nuevas operaciones comerciales. El comercio conservará acceso de solo lectura para consultar y exportar sus propios datos.
- Una vez regularizado el pago, el servicio se reactivará y el comercio recuperará la operatoria, sin pérdida de información ni historial.
- La suspensión y reactivación se aplicarán exclusivamente al comercio correspondiente y nunca afectarán a otros tenants.
- Los cambios de estado, avisos y acciones administrativas deberán quedar auditados.

Los detalles de cobro, reintentos, medios de pago, planes, límites, cancelación voluntaria y tratamiento de datos al finalizar definitivamente una suscripción se definirán en decisiones específicas. Esta política no implica que la facturación o el control automático de suscripciones estén implementados.

## 18. Cancelación de suscripción y conservación de datos

**Decisión confirmada:** el comercio podrá cancelar su suscripción en cualquier momento. La cancelación no producirá el borrado inmediato de sus datos.

- El comercio conservará la operatoria normal hasta el final del período ya abonado.
- Al finalizar el período abonado, el servicio pasará a modo de solo lectura: no se permitirán nuevas operaciones comerciales, pero el administrador podrá consultar y exportar los datos propios.
- Los datos se conservarán durante 90 días desde la finalización del servicio para permitir su recuperación o exportación.
- Durante ese plazo, el administrador podrá solicitar una exportación completa de la información del comercio.
- Cumplidos los 90 días, la información podrá eliminarse definitivamente, previa notificación al comercio y siempre que no exista una obligación legal de conservación.
- Las obligaciones legales, fiscales, contables o de otra naturaleza que exijan conservar determinada información prevalecerán sobre el plazo general de 90 días.
- La cancelación, los cambios de estado, las notificaciones, las exportaciones y cualquier eliminación deberán quedar auditados. La eliminación deberá limitarse al tenant correspondiente y no afectar a otros comercios.

El procedimiento de exportación completa, el contenido/formato de los archivos, el calendario de avisos, la gestión de solicitudes de eliminación y las excepciones legales se detallarán antes de implementar el ciclo de vida de cuentas. Esta política no significa que la cancelación o eliminación automática estén implementadas.

## Catálogo online

**Decisión confirmada:** cada comercio podrá activar o desactivar su catálogo online. La publicación de productos será explícita: solo se mostrarán los productos que el comercio habilite para el catálogo.

- El catálogo podrá mostrar fotografías, descripción, presentaciones y disponibilidad de los productos publicados.
- Antes de consultar precios y disponibilidad, el cliente deberá seleccionar la sucursal o modalidad de atención que corresponda. El precio mostrado respetará la regla de precio efectivo ya definida: excepción vigente del producto para la sucursal seleccionada; en su ausencia, precio general del comercio.
- El cliente podrá armar un carrito y enviarlo como pedido. El envío no generará una venta, no descontará stock ni registrará un cobro.
- El pedido ingresará para revisión del comercio, que podrá verificar disponibilidad y condiciones y luego aceptarlo o rechazarlo.
- Al enviar el pedido se conservará una instantánea de los productos, presentaciones, cantidades y precios mostrados y aceptados por el cliente. Los cambios posteriores del catálogo o de precios no alterarán esa solicitud histórica.
- El pedido podrá compartirse mediante WhatsApp y también deberá quedar disponible para su gestión dentro de NaturalGestion.
- La activación del catálogo no implica publicar automáticamente todos los productos ni aceptar automáticamente los pedidos.

Esta política define el comportamiento funcional; los estados detallados del pedido, las reglas de entrega/retiro y las condiciones de conversión de un pedido aceptado en venta se especificarán en decisiones y casos de uso posteriores. No implica que el catálogo esté implementado.

## Entrega y retiro de pedidos del catálogo

**Decisión confirmada:** cada comercio podrá habilitar retiro en sucursal, envío a domicilio o ambas modalidades para los pedidos del catálogo.

- Para retiro, el cliente seleccionará la sucursal donde desea retirar el pedido.
- Para envío a domicilio, el cliente informará la dirección y los datos necesarios para coordinar la entrega.
- Cada pedido conservará la modalidad elegida y los datos asociados al momento de su envío.
- Al revisar y aceptar el pedido, el comercio podrá confirmar las condiciones concretas de entrega o retiro.
- La aceptación no genera automáticamente una venta, un cobro ni un movimiento de stock. La conversión a venta y cualquier reserva de existencias requieren el flujo que se defina específicamente para esos procesos.

La habilitación de modalidades podrá configurarse por comercio. La disponibilidad de sucursales y condiciones logísticas deberá respetar las opciones habilitadas. Los estados logísticos detallados, costos de envío, zonas cubiertas, horarios y cambios de modalidad quedan para decisiones posteriores. Esta regla es una especificación funcional, no una funcionalidad implementada.

## Importación inicial y actualización de datos

**Decisión confirmada:** NaturalGestion permitirá importar productos, clientes y proveedores desde archivos Excel (.xlsx) y CSV.

- Antes de ejecutar la importación, el usuario podrá relacionar las columnas del archivo con los campos correspondientes de NaturalGestion y revisar una vista previa.
- El sistema detectará posibles duplicados y advertirá sobre ellos antes de confirmar.
- Para registros coincidentes, el usuario podrá elegir omitirlos o actualizar los datos existentes, según las opciones disponibles para cada entidad.
- La importación de productos no modificará existencias. El stock inicial se cargará mediante un proceso específico de inventario inicial, separado de la importación del catálogo.
- Se registrará quién ejecutó la importación, fecha/hora, archivo de origen y resultado, incluyendo cantidades creadas, actualizadas, omitidas y rechazadas, además de los errores detectados.
- La operación estará limitada al comercio del usuario y su ejecución requerirá los permisos correspondientes.

La importación deberá validar formatos, campos obligatorios, tipos de datos y relaciones antes de confirmar. El detalle de claves de coincidencia, resolución de conflictos por campo, tratamiento de errores parciales y límites de tamaño se definirá en casos de uso y diseño técnico. Esta regla no significa que el importador esté implementado.

## Reglas de actualización durante importaciones

**Decisión confirmada:** al importar registros que ya existen, el usuario podrá optar por omitirlos o actualizar únicamente los campos incluidos en el archivo y expresamente autorizados para actualización.

- La opción **Omitir** conserva íntegramente el registro existente.
- La opción **Actualizar** modifica solo los campos mapeados, presentes en el archivo y habilitados por el usuario para esa importación.
- Los campos vacíos no borrarán ni reemplazarán información existente por defecto. La limpieza de un campo requerirá una indicación expresa del usuario y deberá mostrarse en la vista previa.
- En productos, los cambios de datos importados no modificarán precios ni existencias cuando esos campos no estén incluidos y autorizados expresamente.
- Antes de confirmar, el sistema mostrará un resumen de registros y campos que se crearán, actualizarán, omitirán o limpiarán.

La vista previa deberá permitir revisar los cambios efectivos antes de aplicarlos. Se conservará auditoría de las opciones elegidas y del resultado. Esta regla complementa la política general de importación y no significa que el importador esté implementado.

## Informes, consultas y exportaciones

**Decisión confirmada para NaturalGestion:** el sistema contará con un módulo de informes que incluirá ventas, compras, gastos, stock, clientes, proveedores, caja y reportes específicos del Club de Beneficios.

Los informes ofrecerán filtros por período y sucursal y, según corresponda a cada informe, por producto, categoría, cliente o proveedor. Se podrán consultar resultados de una sucursal individual o consolidados para todo el comercio. Los consolidados mantendrán la identificación de la sucursal de origen de cada operación y no mezclarán saldos ni movimientos operativos que deban permanecer separados.

Los informes podrán imprimirse y exportarse a PDF y Excel. Los permisos distinguirán la consulta de información de la autorización para exportarla; se aplicarán además los alcances de sucursal y comercio asignados al usuario. La generación y exportación deberán respetar el aislamiento entre comercios y quedar sujetas a auditoría cuando corresponda.

Este acuerdo es una especificación funcional; no significa que los informes estén implementados. El detalle de indicadores, fórmulas, diseños y permisos por informe se definirá en los casos de uso.

## Combos, recetas y producción

**Decisión confirmada para NaturalGestion:** el sistema permitirá crear combos comerciales integrados por varios productos, con un precio de venta propio, y definir recetas de elaboración con ingredientes y cantidades.

La producción confirmada descontará del stock de la sucursal los ingredientes efectivamente utilizados y registrará el producto elaborado como entrada de inventario. Se podrán registrar mermas y desperdicios durante el proceso, identificando cantidades y motivos. El costo de producción se calculará a partir de los costos vigentes de los ingredientes, respetando el método de valuación seleccionado por el comercio.

Cada operación conservará la trazabilidad entre receta, ingredientes, cantidades consumidas, mermas, producto elaborado, costo calculado, sucursal, usuario y fecha/hora. Los movimientos de stock y costos serán auditables; las correcciones se realizarán mediante movimientos compensatorios, sin alterar operaciones confirmadas. La gestión de existencias y producción será independiente por sucursal.

El detalle de versiones de recetas, rendimientos, unidades, permisos, producción parcial y tratamiento de diferencias se precisará en los casos de uso. Este acuerdo es una especificación funcional y no significa que combos, recetas o producción estén implementados.

## Fotografías y archivos adjuntos

**Decisión confirmada para NaturalGestion:** el sistema permitirá almacenar fotografías de productos para fichas y catálogo, logotipos e imágenes del comercio, comprobantes de compras y gastos, documentos asociados a clientes y proveedores cuando corresponda, y archivos vinculados a operaciones específicas.

Cada archivo quedará asociado al comercio propietario y, cuando corresponda, a la entidad, sucursal u operación relacionada. El acceso respetará los permisos del usuario y el aislamiento entre comercios. Se conservarán los vínculos y metadatos necesarios para identificar el archivo, su tipo, origen y registro asociado.

Los archivos deberán incluirse en la política de copias de seguridad y recuperación, manteniendo consistencia con los registros de base de datos. El diseño técnico definirá almacenamiento, límites de tamaño y formatos, versiones, eliminación lógica/física, retención, seguridad y entrega de archivos. Este acuerdo es una especificación funcional; no significa que la gestión de archivos esté implementada.

## Notificaciones y alertas

**Decisión confirmada para NaturalGestion:** el sistema contemplará notificaciones operativas y administrativas para informar eventos que requieran atención o seguimiento.

El catálogo inicial incluirá:
- Stock mínimo alcanzado o stock insuficiente, con contexto de producto y sucursal.
- Nuevos pedidos del catálogo y cambios relevantes de estado.
- Compras con cantidades pendientes de recepción y recepciones que requieran seguimiento.
- Vencimientos, pagos pendientes y otros eventos relevantes de cuentas corrientes de clientes y proveedores.
- Cierres de caja pendientes y diferencias detectadas en arqueos.
- Próximo vencimiento o vencimiento de lotes de puntos del Club de Beneficios.
- Vencimiento, falta de pago o problemas de estado de la suscripción del comercio.
- Alertas administrativas y operativas importantes.

Los canales iniciales serán las notificaciones dentro de la aplicación y el correo electrónico cuando corresponda. Cada usuario podrá configurar qué tipos de notificaciones desea recibir y por qué canal, dentro de las opciones habilitadas por el comercio y respetando sus permisos y sucursales asignadas.

Las alertas conservarán el comercio, evento de origen, entidad relacionada, sucursal cuando corresponda, fecha/hora y estado de atención o entrega. Las notificaciones se aislarán por comercio; una alerta de una sucursal solo será visible para usuarios autorizados sobre esa sucursal. Los eventos generales del comercio, como la suscripción, se dirigirán a los usuarios con permisos administrativos pertinentes. Las alertas del Club respetarán su alcance compartido entre sucursales y los permisos de cada usuario.

La generación y entrega de notificaciones deberá ser idempotente y trazable, evitando duplicados ante reintentos. El estado de entrega por canal y los errores deberán poder consultarse para diagnóstico. Las notificaciones no reemplazan los registros ni las autorizaciones de las operaciones que las originan.

No forman parte de esta decisión los canales WhatsApp, SMS ni las notificaciones push de Android; podrán evaluarse por separado.

Esta política es una especificación funcional y no significa que el sistema de notificaciones esté implementado.

## Estados y ciclo de vida de pedidos del catálogo

**Decisión confirmada para NaturalGestion:** los pedidos recibidos desde el catálogo online tendrán el siguiente flujo general:

1. **Recibido:** el pedido fue enviado por el cliente y quedó registrado, pendiente de revisión del comercio.
2. **En revisión:** el comercio está verificando disponibilidad, cantidades y condiciones de atención.
3. **Aceptado:** el comercio confirma que puede atender el pedido. La aceptación no genera una venta ni un cobro.
4. **Rechazado:** el comercio informa que no puede atenderlo; debe conservarse el motivo.
5. **Preparando:** el comercio comenzó a preparar los productos solicitados.
6. **Listo para retirar:** estado aplicable a pedidos con retiro en sucursal.
7. **En camino:** estado aplicable a pedidos con envío a domicilio.
8. **Entregado:** se confirma la entrega al cliente.
9. **Cancelado:** el pedido fue cancelado, conservando motivo, responsable y fecha/hora.

Los estados logísticos posteriores a la preparación dependen de la modalidad elegida: retiro o envío. El historial conservará cada transición, usuario o actor responsable, fecha/hora y motivo cuando corresponda. Los cambios de estado deberán respetar permisos y generar notificaciones según las preferencias configuradas.

La conversión de un pedido aceptado a venta será una acción explícita del comercio. La venta resultante deberá conservar la referencia al pedido y registrar sus propios datos comerciales, sucursal, precios efectivamente aplicados y demás snapshots. La conversión no deberá duplicar pedidos ni ventas ante reintentos.

Los casos de uso detallarán las transiciones permitidas, quién puede ejecutarlas, condiciones para cancelar o rechazar, tratamiento de pedidos parcialmente preparados/entregados y el momento de reserva o afectación del stock. Esta definición no implica que el flujo esté implementado.

## Reserva de stock para pedidos del catálogo

**Decisión confirmada para NaturalGestion:** al recibir un pedido del catálogo no se reservará stock automáticamente. Al aceptar el pedido, el comercio podrá decidir si reserva las cantidades disponibles.

Cuando se confirme una reserva, las unidades comprometidas dejarán de estar disponibles para otras ventas, aunque deberán seguir identificadas como stock físico y stock reservado. Si el comercio acepta sin reservar, las existencias permanecerán disponibles y podrán variar antes de la preparación.

Al cancelar el pedido o vencer la reserva, las cantidades reservadas se liberarán y volverán a estar disponibles. El plazo de vencimiento será configurable; su valor predeterminado, límites y reglas de renovación se definirán en los casos de uso.

Al convertir el pedido en venta, el sistema deberá consumir correctamente la reserva existente y registrar el movimiento de stock una sola vez. Si no existía reserva, aplicará la validación de disponibilidad y la política de stock del comercio. Las operaciones de reservar, liberar y convertir deberán ser transaccionales, auditables e idempotentes para impedir compromisos o descuentos duplicados.

Quedan para los casos de uso las reservas parciales, la gestión de faltantes, la modificación de cantidades después de aceptar, la expiración automática y la resolución de concurrencia con ventas realizadas desde otros dispositivos o sucursales. La reserva se gestionará en la sucursal elegida para atender el pedido y no mezclará existencias de otras sucursales.

Esta decisión es una especificación funcional y no significa que la reserva de stock esté implementada.

## Atención parcial de pedidos del catálogo

**Decisión confirmada para NaturalGestion:** un pedido podrá atenderse parcialmente cuando no sea posible o conveniente entregar la totalidad de los productos o cantidades solicitadas.

El comercio podrá proponer al cliente cantidades inferiores o la atención de solo algunos renglones. La propuesta deberá quedar registrada y el cliente deberá aceptarla o rechazarla antes de continuar con esa modalidad parcial. La respuesta del cliente, fecha/hora y detalle aceptado quedarán asociados al pedido.

Si el cliente acepta, el pedido podrá mantenerse con cantidades pendientes para una entrega posterior, siempre que ambas partes acuerden mantener el remanente. Cada entrega parcial registrará productos y cantidades efectivamente entregadas, fecha/hora, sucursal y responsable. La venta se generará únicamente por las cantidades efectivamente entregadas, conservando el vínculo con el pedido y evitando facturar o descontar dos veces las mismas unidades.

Cuando no queden cantidades pendientes, el pedido pasará a entregado. Si el remanente no se continuará atendiendo, deberá cancelarse expresamente, con motivo y trazabilidad; no se considerará entregado por el solo hecho de haber realizado una entrega parcial.

Las reservas de stock, si existen, se consumirán por las cantidades efectivamente entregadas y se liberarán para las cantidades canceladas o cuya reserva venza. Las reglas de precios para entregas sucesivas, aceptación de cambios, plazos del remanente y tratamiento de devoluciones se detallarán en los casos de uso.

Esta decisión es una especificación funcional y no significa que la atención parcial esté implementada.

## Conversión de entregas parciales en ventas

**Decisión confirmada:** cada entrega parcial de un pedido del catálogo podrá generar su propia venta, vinculada al pedido original y a la entrega que la origina. La venta incluirá exclusivamente los productos y cantidades efectivamente entregados en esa entrega.

Cada venta conservará los precios confirmados para esa entrega y su snapshot económico, sin recalcularlos retroactivamente. Los cobros podrán ser totales o parciales y se regirán por las reglas generales de cobros, medios de pago y saldos ya definidas.

El pedido conservará el historial y las relaciones con todas sus entregas y ventas. La conversión de una misma entrega deberá ser idempotente: los reintentos no podrán generar ventas duplicadas ni repetir movimientos de stock o financieros. La conversión y sus efectos deberán coordinarse transaccionalmente.

Esta regla no altera la decisión de que aceptar un pedido no crea por sí mismo una venta ni un cobro.

## Vencimiento y renovación de reservas de stock

**Decisión confirmada:** las reservas de stock de pedidos del catálogo tendrán una duración predeterminada de 48 horas. El plazo será configurable por comercio y se aplicará de manera coherente a sus sucursales.

El sistema deberá advertir al comercio antes del vencimiento para que pueda gestionar el pedido. La reserva podrá renovarse cuando el cliente confirme que mantiene el pedido; la renovación deberá quedar registrada con responsable, fecha/hora y nuevo vencimiento.

Al alcanzar el vencimiento vigente, las cantidades reservadas se liberarán automáticamente y volverán a estar disponibles. La expiración y liberación deberán ser trazables e idempotentes, sin liberar dos veces las mismas cantidades.

El vencimiento de una reserva no cancelará automáticamente el pedido. El pedido podrá permanecer pendiente para revisión y contacto con el cliente. Si luego se confirma una entrega, deberá verificarse nuevamente la disponibilidad y aplicarse la política general de stock.

La duración exacta de avisos previos, cantidad de renovaciones y tratamiento de reservas parcialmente consumidas se detallarán en los casos de uso.

## Configuración de costos de envío

**Decisión confirmada:** NaturalGestion permitirá configurar las modalidades de costo de envío para los pedidos del catálogo:

- Envío gratuito.
- Tarifa fija por pedido.
- Tarifas diferenciadas según zona de entrega.
- Envío gratuito a partir de un importe mínimo de compra.
- Condiciones o tarifas particulares por sucursal cuando el comercio lo requiera.

El costo de envío deberá mostrarse separado del importe de los productos y conservarse en el pedido. Cuando el pedido se convierta total o parcialmente en una o varias ventas, el importe de envío aplicado deberá quedar registrado de forma trazable, sin duplicarlo por cada entrega o conversión. La asignación del costo de envío entre entregas/ventas parciales se definirá en los casos de uso.

Las reglas, importes, zonas, mínimos, vigencias y sucursales alcanzadas serán configurables por el comercio. Los cambios de configuración no modificarán retroactivamente pedidos ya recibidos o aceptados: cada pedido conservará un snapshot de las condiciones de envío informadas al cliente.


## Política de ventas offline con bloqueo de stock negativo

**Decisión confirmada:** cuando el comercio tenga activado el bloqueo de ventas con stock insuficiente, Android podrá registrar una venta offline únicamente si el stock local sincronizado indica disponibilidad suficiente para las cantidades vendidas. El dispositivo deberá identificar que la validación se realizó con información local potencialmente desactualizada y conservar la versión/fecha de sincronización del stock utilizado.

Al sincronizar, el servidor volverá a validar la disponibilidad considerando las operaciones ya aceptadas y la concurrencia entre dispositivos. Si otra operación concurrente consumió el stock y la venta offline produciría un saldo negativo, la venta quedará en estado de conflicto/revisión y no se confirmará ni se descartará automáticamente. Se conservarán íntegramente la operación local, su identidad idempotente y los datos necesarios para que un usuario autorizado resuelva el conflicto.

Si el comercio permite stock negativo, las ventas offline continuarán y el saldo negativo se registrará en la sucursal correspondiente. Esta política es uniforme para todas las sucursales del comercio. La validación local reduce el riesgo, pero no garantiza impedir faltantes cuando varios dispositivos venden simultáneamente sin conexión.


## Política de sesiones de caja sin conexión

**Decisión confirmada:** la apertura de una sesión de caja requiere conexión con el servidor. El servidor verificará que la caja no tenga otra sesión abierta y registrará la apertura antes de habilitar la operatoria.

Una sesión abierta y sincronizada podrá continuar operando desde Android si el dispositivo pierde conexión. Las ventas y los cobros se registrarán localmente y se encolarán con identificadores idempotentes, vinculados a la sesión, caja, sucursal, usuario y dispositivo.

Se permitirá cerrar la sesión offline. El cierre y su arqueo quedarán pendientes de sincronización y deberán conservar el detalle local de los movimientos, importes declarados, diferencias y momento del cierre. No se permitirá abrir otra sesión para esa caja hasta que el servidor reciba y procese el cierre anterior. El servidor mantendrá la exclusividad de sesión abierta.

Al sincronizar, se conciliará el cierre con los movimientos recibidos y los registros del servidor. Las diferencias o inconsistencias quedarán pendientes de revisión autorizada; no se modificarán ni descartarán silenciosamente los movimientos originales. Los reintentos serán idempotentes y no duplicarán ventas, cobros, movimientos de caja ni cierres.


## Política de suscripción durante períodos sin conexión

**Decisión confirmada:** Android podrá continuar registrando operaciones comerciales offline durante un período de gracia de 72 horas contado desde la última confirmación válida del estado de la suscripción recibida del servidor.

Al cumplirse las 72 horas sin poder verificar el estado, la aplicación bloqueará la creación de nuevas operaciones comerciales hasta recuperar conectividad y validar la suscripción. Las operaciones que ya se hayan registrado localmente se conservarán y se enviarán al recuperar la conexión; no se borrarán por el vencimiento del período de gracia.

Al sincronizar, el servidor validará cada operación con su fecha/hora de origen, identidad del dispositivo, usuario, comercio y sucursal, y determinará el estado de suscripción aplicable. Una suspensión administrativa o por incumplimiento podrá tener efecto inmediato: al reconectarse y recibir esa condición, el dispositivo deberá impedir nuevas operaciones. Las operaciones registradas antes de recibir la notificación se conservarán para validación y resolución según la vigencia efectiva de la suspensión y las reglas contractuales; no se descartarán automáticamente.

El dispositivo deberá mostrar el momento de la última verificación, el tiempo de gracia restante y el motivo del bloqueo cuando corresponda. El reloj local no será autoridad definitiva para determinar la vigencia: se conservarán marcas temporales del dispositivo y del servidor, y el diseño técnico deberá contemplar manipulación o desajuste del reloj. Esta política no autoriza a continuar indefinidamente sin verificar la suscripción.


## Reversión de puntos por anulación de ventas

**Decisión confirmada:** cuando se anule una venta que haya acreditado puntos, el Club generará un movimiento compensatorio vinculado a la venta y a la acreditación originales; nunca borrará ni reescribirá el ledger.

- Si los puntos acreditados siguen disponibles, la reversión los descontará de los lotes correspondientes.
- Si el socio ya utilizó parte de esos puntos, se descontará lo que permanezca disponible y el importe no recuperable se registrará como saldo de puntos negativo/deuda de puntos.
- Las acreditaciones futuras compensarán primero el saldo negativo; solo el remanente quedará disponible para canje y se asignará a un nuevo lote con su vencimiento propio.
- Si los puntos originales ya vencieron, la reversión no los reactivará ni creará un lote nuevo. Se registrará el ajuste compensatorio y, cuando corresponda, el saldo negativo por la parte previamente utilizada.

La reversión deberá ser transaccional e idempotente, conservar cantidades, lotes, fechas, sucursal, usuario, motivo y referencias a la venta/anulación y acreditación originales. Si la anulación es parcial, la reversión de puntos será proporcional a los renglones/cantidades efectivamente anulados según la regla de acumulación aplicada originalmente. Cualquier excepción manual requerirá permiso y auditoría.


## Promedio ponderado móvil cuando existe stock negativo

**Decisión confirmada:** si el comercio utiliza promedio ponderado móvil y una sucursal tiene stock negativo, las salidas se costearán provisionalmente con el último costo promedio válido registrado para ese producto y sucursal. El costo provisional y la referencia de la valuación utilizada quedarán identificados en cada venta.

Cuando ingrese una compra, la cantidad recibida se aplicará primero a cubrir el saldo negativo. Para esa porción se comparará el costo de compra con el costo provisional utilizado para las salidas que originaron el faltante. La diferencia se registrará como ajuste de costo separado y trazable; no se recalcularán ni modificarán retroactivamente las ventas ya registradas. La cantidad recibida que exceda el faltante ingresará al stock positivo y participará en el cálculo del nuevo promedio ponderado móvil.

Ejemplo ilustrativo: stock de −5 kg con costo provisional de $1.000/kg; se reciben 8 kg a $1.200/kg. Los primeros 5 kg cubren el faltante y generan una diferencia de costo de $1.000 (5 × $200), registrada como ajuste. Los 3 kg restantes ingresan al stock positivo con costo de $1.200/kg. El ajuste debe poder consultarse por comercio, sucursal, producto, compra y período, y conservar el vínculo con los movimientos que lo originaron.

La implementación deberá definir el tratamiento de devoluciones, recepciones parciales y costos adicionales atribuibles a la compra sin romper esta regla ni modificar asientos históricos. Los ajustes deberán ser idempotentes y auditables.


## Valuación y diferencias en transferencias entre sucursales

**Decisión confirmada:** una transferencia conserva el costo contable que la mercadería tenía en la sucursal de origen al momento del despacho. La sucursal receptora incorpora las cantidades efectivamente recibidas con ese costo de origen; no se reemplaza por el promedio que ya tuviera la sucursal de destino.

Los gastos de transporte atribuibles a la transferencia se registran por separado. Cuando el comercio decida incorporarlos al costo de la mercadería, se distribuyen entre los productos transferidos usando un criterio configurable para la operación: por importe, cantidad o peso. Deben conservarse el gasto original, el criterio, la base de distribución y el importe asignado a cada producto para permitir su auditoría. El gasto no se incorpora silenciosamente.

Las diferencias entre lo despachado y lo recibido (faltantes, daños u otras pérdidas) se registran como diferencias de transferencia, con motivo, cantidades, producto, sucursales y responsable cuando corresponda. Solo la cantidad efectivamente recibida ingresa al inventario de destino. La diferencia no se transforma en una compra, venta ni ajuste sin trazabilidad.

La transferencia debe mantener el vínculo entre despacho, recepción —incluidas recepciones parciales—, gastos asociados y diferencias. Los informes permitirán conciliar costo de origen, costo recibido, transporte distribuido y pérdidas/diferencias. La contabilización y el reconocimiento de responsabilidad deberán respetar las reglas contables del comercio y no alterar operaciones confirmadas.


## Moneda funcional del comercio y operaciones multimoneda

**Decisión confirmada:** cada comercio tendrá una moneda funcional principal configurable. Para comercios de Argentina, ARS será el valor predeterminado, pero no una moneda obligatoria ni fija. En la primera versión, ventas, compras, caja y cuentas corrientes operarán en la moneda funcional del comercio.

Cada documento conservará la moneda en la que fue emitido y sus importes originales. En v1 no se habilitarán operaciones multimoneda dentro de un mismo comercio, conversiones entre monedas ni gestión de diferencias de cambio. La arquitectura deberá dejar preparado el modelo para incorporar esos procesos en una etapa posterior sin alterar documentos históricos.

La moneda funcional no podrá cambiarse si existen operaciones confirmadas sin un procedimiento de migración autorizado, auditado y con fecha de vigencia. El cambio no reexpresará automáticamente operaciones históricas. La precisión decimal y las reglas de redondeo se definirán por moneda y tipo de importe antes del DDL definitivo.

## 16. Precisión de cantidades, precios, costos y redondeo

**Decisión confirmada:** se adopta una política de precisión interna y redondeo monetario explícito. Para comercios cuya moneda funcional sea el peso argentino (ARS), el redondeo comercial se realiza al múltiplo de $0,50 más cercano y se aplica tanto a precios unitarios como a importes de renglón y totales. Los empates exactos se redondean hacia arriba. Para las demás monedas se utiliza la escala monetaria habitual definida para cada moneda, con redondeo al valor representable más cercano y empates hacia arriba.

- **Cantidades:** la precisión de captura y almacenamiento se definirá por unidad de medida. Para unidades de peso y volumen, la referencia inicial será de hasta 3 decimales; el modelo permitirá mayor precisión interna cuando la unidad, el instrumento de medición o una operación lo requiera. No se truncarán cantidades válidas por una limitación genérica.
- **Precios unitarios y costos:** se conservarán internamente hasta 4 decimales como precisión inicial, con capacidad técnica para mayor precisión cuando sea necesario. La presentación podrá mostrar menos decimales según la configuración y el contexto, sin alterar el valor almacenado.
- **Importes monetarios:** en ARS, precios unitarios, importes de cada renglón y total final del documento se redondean al múltiplo de $0,50 más cercano; si el valor queda exactamente a mitad de camino, se redondea hacia arriba. Ejemplos: $125,12 → $125,00; $125,25 → $125,50; $125,75 → $126,00. En otras monedas se redondea según la escala monetaria habitual de su definición, también con empates hacia arriba.
- **Cálculos intermedios:** descuentos, impuestos, márgenes, recargos, prorrateos y costos unitarios conservarán precisión interna suficiente. No se redondeará prematuramente cada operación intermedia.
- **Documentos:** primero se aplica el redondeo comercial al precio unitario; luego se calcula y redondea el importe de cada renglón; finalmente se calcula y redondea el total del documento, incluidos los conceptos globales que correspondan. La implementación deberá mostrar y registrar cualquier ajuste de redondeo necesario para que el total sea conciliable con el detalle.
- **Trazabilidad:** se conservarán los valores unitarios, cantidades, descuentos, impuestos informativos, moneda y resultados aplicados como snapshots del documento. Cambios posteriores de configuración no recalculan documentos históricos.
- **Validación:** la regla de incremento, alcance y desempate del redondeo comercial está confirmada. Antes del DDL se formalizarán los tratamientos específicos de descuentos e impuestos, los ajustes de conciliación y las tolerancias.

Esta política aplica a ventas, compras, costos, caja, cuentas corrientes, gastos, Club, informes, importaciones y sincronización offline.

## Descuentos e impuestos en documentos comerciales

**Decisión confirmada:** se adopta el siguiente criterio general para ventas y compras, sujeto a la configuración fiscal aplicable a cada comercio y jurisdicción:

1. El descuento específico de un producto/renglón se aplica sobre ese renglón.
2. El descuento general del documento se distribuye proporcionalmente entre los renglones, según sus importes previos a ese descuento.
3. La base imponible se determina después de aplicar los descuentos correspondientes.
4. Los impuestos se calculan por renglón según su categoría fiscal y la alícuota/condición aplicable.
5. Se aplica la política de redondeo comercial ya confirmada: en ARS, precios unitarios, renglones y totales al múltiplo de $0,50 más cercano, con empates hacia arriba; en otras monedas, según su escala monetaria habitual, también con empates hacia arriba.
6. El documento conserva snapshots de importes originales, descuentos, distribución del descuento general, bases imponibles, categorías/alícuotas, impuestos y totales efectivamente aplicados. Cambios posteriores de configuración no recalculan documentos históricos.

Las categorías fiscales, tasas, exenciones y tratamientos deben ser configurables y versionados por jurisdicción y condición fiscal. No se presumen alícuotas ni cumplimiento fiscal argentino hasta completar el relevamiento normativo y de comprobantes. Los descuentos e impuestos deben quedar desglosados y auditables; no se permite ocultar ajustes de conciliación entre renglones y cabecera.

### Distribución determinista del descuento general (decisión confirmada)

La distribución proporcional del descuento general utilizará el método de mayores restos:

1. Determinar el descuento general total ya expresado en la unidad mínima de redondeo aplicable a la moneda.
2. Calcular para cada renglón su cuota proporcional exacta según el importe del renglón previo al descuento general.
3. Asignar inicialmente a cada renglón la parte entera de su cuota, expresada en unidades de redondeo.
4. Distribuir las unidades restantes, una por una, a los renglones con mayor resto fraccionario.
5. Si hay empate en el resto, respetar el orden original de los renglones del documento.

La suma de los descuentos asignados debe coincidir exactamente con el descuento general de cabecera. El procedimiento debe ser determinista e idéntico en servidor y Android; se guardan las cuotas/ asignaciones efectivas en el snapshot del documento. No se admiten diferencias ocultas ni ajustes implícitos.

## Alcance fiscal de la primera versión (decisión confirmada)

La primera versión de NaturalGestion **no emitirá comprobantes fiscales electrónicos ni se integrará con ARCA**. Generará únicamente documentos internos de gestión (por ejemplo, presupuestos, pedidos, ventas, compras, recibos internos e informes), claramente identificados como documentos internos/no fiscales y sin presentarlos como facturas o comprobantes fiscales válidos.

La emisión fiscal electrónica queda fuera del alcance de v1 y podrá evaluarse como etapa posterior, mediante un proyecto específico de requisitos legales, autorización, integración y pruebas. Esta decisión no elimina la necesidad de registrar importes, descuentos e impuestos informativos/administrativos cuando el comercio los necesite para su gestión; esos datos no convierten al documento interno en comprobante fiscal ni acreditan cumplimiento tributario.

## Medios de pago (decisión confirmada)

Los medios de pago se administrarán desde la configuración del comercio y podrán habilitarse o deshabilitarse individualmente en cada sucursal. El catálogo inicial incluirá:

- Efectivo.
- Transferencia bancaria.
- Tarjeta de débito.
- Tarjeta de crédito.
- Billeteras virtuales.
- Otros medios personalizados, definidos por el comercio.

La definición del medio es común al comercio; la habilitación determina en qué sucursales puede utilizarse. Los cobros y pagos conservarán el medio efectivamente utilizado, comercio, sucursal, fecha, importe, usuario y vínculo con la operación correspondiente. La configuración posterior no modificará operaciones históricas.

La clasificación del medio de pago no reemplaza el registro de caja, cuenta bancaria, liquidación de tarjeta, comisión, retención o conciliación. Esos movimientos financieros deberán modelarse y vincularse explícitamente, evitando considerar que una venta cobrada equivale necesariamente a fondos ya acreditados.


## Cobros parciales, pagos múltiples y anticipos de clientes (decisión confirmada)

Una venta podrá cancelarse mediante uno o varios pagos, incluso combinando distintos medios (por ejemplo, efectivo y transferencia). Cada pago será un registro independiente, con fecha, importe, moneda, medio, sucursal, caja/cuenta cuando corresponda, usuario y referencia/idempotencia. La suma aplicada a la venta no podrá superar el importe pendiente, salvo que el excedente se registre explícitamente como anticipo o saldo a favor del cliente.

Se admitirán:
- Cobros parciales: la venta conserva el saldo pendiente hasta completar su cancelación.
- Pagos combinados: varios medios y/o varios pagos para una misma venta.
- Anticipos: importes recibidos antes de una venta o aún no aplicados; se mantienen como crédito disponible del cliente.
- Aplicación de anticipos: total o parcial a una o varias ventas, conservando trazabilidad del origen y destino.
- Saldos pendientes: se calculan a partir del total documental menos pagos y créditos efectivamente aplicados; no se editan manualmente.

El pago recibido y su aplicación a una venta son hechos relacionados pero diferenciados: un pago no debe duplicarse al aplicarse, dividirse o reasignarse. Los pagos no aplicados permanecen como saldo a favor/anticipo. Los cambios, devoluciones y reversiones se registran con movimientos compensatorios auditables. La condición de pago de la venta (pendiente, parcial o pagada) se deriva de las aplicaciones vigentes.



## Decisión confirmada: anticipos y saldos a favor no reembolsables

Los anticipos y saldos a favor de clientes solo podrán aplicarse como crédito a futuras compras del mismo cliente dentro del mismo comercio. No se permitirá devolverlos en efectivo, transferirlos a otro cliente ni convertirlos en una salida de caja o retiro de fondos. La aplicación a una compra deberá quedar registrada y auditada, con importe, fecha, usuario, sucursal y documento de destino. El crédito no aplicado seguirá visible en la cuenta corriente del cliente hasta su utilización. Esta regla no autoriza a borrar ni alterar el pago original.



## Aclaración confirmada: aplicación automática del crédito a compras

Al utilizar un anticipo o saldo a favor, el sistema aplicará automáticamente hasta cubrir el importe total de la compra. Si el crédito disponible supera el importe de la compra, la diferencia permanecerá como saldo a favor en la cuenta corriente del mismo cliente y comercio. No se exigirá que el cliente consuma todo su crédito en una única compra ni se permitirá aplicar más crédito que el total adeudado por esa compra. El remanente no se devuelve ni se transfiere.



## Decisión confirmada: combinación de crédito y múltiples medios de pago en una compra

Una misma compra podrá cancelarse combinando el saldo a favor del cliente con uno o varios medios de pago. El crédito disponible se aplicará hasta el importe pendiente de la compra; el resto podrá abonarse, en uno o varios pagos, con distintos medios habilitados en la sucursal (por ejemplo, efectivo, transferencia y tarjeta). La suma de crédito aplicado y pagos imputados no podrá superar el total pendiente. Cada componente conservará su medio, importe, fecha, sucursal y referencia, y el crédito no utilizado permanecerá en la cuenta corriente.



## Decisión confirmada: ventas a cuenta corriente sin pago inicial

Se permitirá entregar/retirar una compra sin recibir un pago al momento de la operación. El importe total o parcial no pagado quedará registrado como saldo pendiente en la cuenta corriente del cliente. La venta conservará su documento, sucursal, fecha, usuario y condiciones originales. Los cobros posteriores podrán realizarse en uno o varios pagos y con distintos medios habilitados. La autorización de ventas a crédito, los límites por cliente y los permisos para habilitarlas deberán ser configurables y se definirán en el relevamiento de políticas de crédito.


## Decisión confirmada: límite de crédito por cliente y autorización de excepciones

Cada comercio podrá configurar un límite de deuda por cliente. La política y su valor serán comunes a todas las sucursales del comercio, para que una deuda generada en cualquier sucursal compute en la evaluación consolidada del mismo cliente.

Antes de confirmar una venta que deje deuda pendiente, el sistema calculará la exposición del cliente en el comercio considerando los saldos de cuenta corriente vigentes y el nuevo importe que quedaría financiado, descontando pagos y créditos válidamente aplicados. Si la operación hace que se alcance o supere el límite configurado, la venta a crédito quedará bloqueada para usuarios sin autorización especial. Un usuario con permiso específico podrá autorizar la excepción y continuar.

La excepción deberá registrar usuario autorizador, fecha/hora del servidor, cliente, comercio, sucursal, venta, límite vigente, deuda previa, importe adicional, exposición resultante y motivo. La autorización no modifica el límite ni habilita automáticamente futuras ventas. La validación debe ser transaccional y protegerse ante ventas concurrentes desde distintas sucursales o dispositivos; el servidor es la autoridad final. Las operaciones offline no podrán dar por autorizada una excepción que requiera validación central.


## Aclaración confirmada: límite general predeterminado y límites particulares

Cada comercio podrá definir un límite de crédito general predeterminado, aplicable a todos los clientes que no tengan un límite particular. También podrá asignar a clientes determinados un límite individual que reemplace al general para ese cliente. La configuración y la evaluación de la exposición continúan siendo comunes a todas las sucursales del comercio. Debe quedar visible si el límite efectivo de un cliente es heredado del comercio o personalizado. Si se modifica el límite general, solo cambia el de los clientes que lo heredan; no se alteran los límites particulares ya configurados. Se mantienen el bloqueo al alcanzar o superar el límite y la excepción puntual mediante permiso especial y auditoría.
\n\n## Decisión confirmada: vencimientos y bloqueo por deuda vencida\n\nEl comercio configurará un plazo general de vencimiento para las ventas a crédito y podrá definir un plazo particular por cliente. El plazo particular vigente reemplaza al general; si no existe, se hereda el general. La interfaz identificará el origen del plazo y se conservará historial de cambios, autor y fecha de vigencia. Los cambios de configuración no recalculan ni modifican vencimientos ya asignados a operaciones anteriores.\n\nSi un cliente registra deuda vencida, se bloqueará la generación de nuevas ventas a crédito en todas las sucursales del comercio. La venta de contado no queda bloqueada por esta regla. Un usuario con permiso especial podrá aprobar una excepción puntual. La excepción no elimina ni posterga automáticamente la deuda vencida, no modifica el plazo ni habilita futuras ventas.\n\nLa autorización deberá quedar auditada y vinculada a la venta: usuario autorizante, fecha/hora del servidor, motivo, comercio, sucursal, deuda vencida detectada y operación habilitada. La validación final será centralizada, transaccional y concurrente entre sucursales y dispositivos. En modo offline no se podrá conceder ni presumir una excepción; la venta a crédito que requiera autorización deberá esperar validación online.\n\n\n## Aclaración confirmada: período de gracia general y particular\n\nEl comercio configurará un período de gracia general, expresado en días, y podrá definir un período particular para determinados clientes. El período particular vigente reemplaza al general; si no existe, el cliente hereda el general. La interfaz identificará si el valor es heredado o personalizado y se conservará historial de cambios y vigencias. La fecha de vencimiento original no se modifica: el período de gracia solo determina desde cuándo la deuda se considera vencida a efectos del bloqueo de nuevas ventas a crédito.\n\n\n## Aclaración confirmada: cómputo de días de gracia\n\nEl período de gracia se computará en días corridos, incluyendo sábados, domingos y feriados. Se mantiene la fecha de vencimiento original; el período de gracia solo determina cuándo la deuda pasa a considerarse vencida a efectos del bloqueo de nuevas ventas a crédito.\n\n\n## Aclaración confirmada: instante de activación del bloqueo\n\nLa deuda se considerará vencida una vez finalizado el último día del período de gracia. El bloqueo de nuevas ventas a crédito comenzará a partir del día calendario siguiente. El cálculo utilizará la zona horaria configurada para el comercio y una referencia temporal autoritativa del servidor.\n\n\n## Decisión confirmada: informe de clientes con deuda vencida\n\nEl sistema incluirá un informe de clientes con deuda vencida. Mostrará, como mínimo, cliente, importe vencido, días de atraso y sucursal de origen de cada deuda. Cuando un cliente tenga saldos vencidos originados en varias sucursales, el informe permitirá identificar cada origen y visualizar el total consolidado del cliente a nivel comercio. El informe respetará permisos de acceso por sucursal y permitirá consultar la deuda consolidada solo a usuarios autorizados para ese alcance.\n\n\n## Decisión confirmada: estado de cuenta individual del cliente\n\nEl sistema permitirá generar un estado de cuenta individual por cliente, tanto para imprimir como para enviar. Incluirá el detalle de compras/ventas financiadas, pagos y cobranzas recibidos, aplicaciones de pagos y créditos, fechas de operación y vencimiento, importes originales, importes aplicados y saldos pendientes. Deberá distinguir saldos vigentes y vencidos, mostrar días de atraso cuando corresponda y permitir consultar el saldo consolidado del cliente entre sucursales, identificando la sucursal de origen de cada movimiento. El documento respetará los permisos de acceso y conservará trazabilidad de la información emitida. Los canales y mecanismos concretos de envío se definirán en el diseño funcional de comunicaciones.\n\n\n## Aclaración confirmada: período seleccionable del estado de cuenta\n\nEl usuario podrá seleccionar una fecha inicial y una fecha final para generar el estado de cuenta. El documento mostrará los movimientos comprendidos en ese período e incluirá el saldo anterior al inicio como saldo inicial, para que el saldo final del período sea conciliable. Se podrá consultar por sucursal o de forma consolidada según los permisos del usuario.\n\n\n## Aclaración confirmada: formatos del estado de cuenta\n\nEl estado de cuenta podrá imprimirse y exportarse a PDF y Excel, además de poder enviarse. Los archivos respetarán el período, sucursal/alcance y filtros seleccionados, e incluirán saldo inicial, movimientos y saldo final.\n\n\n## Decisión confirmada: envío directo por WhatsApp con aprobación previa\n\nNaturalGestion permitirá enviar el estado de cuenta directamente al cliente por WhatsApp, pero nunca lo enviará automáticamente sin aprobación explícita del usuario. Antes del envío se mostrará una vista previa del documento y se solicitará confirmar destinatario, período, alcance/sucursales e importes. El sistema deberá verificar que el número de WhatsApp corresponda al contacto seleccionado y registrar resultado del envío, usuario aprobador, fecha/hora, destinatario y referencia del documento enviado. Si no se obtiene aprobación, no se envía. La integración técnica y el proveedor/canal de WhatsApp quedan pendientes de definición.\n
## Decisión confirmada: recordatorios de vencimiento por WhatsApp con autorización individual

NaturalGestion podrá detectar deudas próximas a vencer y preparar recordatorios para enviar por WhatsApp. **Ningún recordatorio se enviará automáticamente ni por una autorización general del comercio**: cada mensaje deberá contar con aprobación explícita de un usuario autorizado antes de su envío.

El flujo previsto será:
1. El sistema identifica los saldos próximos a vencer según la fecha de vencimiento y las condiciones vigentes.
2. Prepara el aviso y lo deja pendiente de revisión, sin contactar al cliente.
3. Un usuario con permiso revisa el destinatario, número, deuda/documento, vencimiento y contenido del mensaje.
4. Solo tras la aprobación explícita se habilita el envío.
5. Se registra la decisión, el usuario aprobador, fecha/hora del servidor, destinatario, contenido/versión, operación relacionada y resultado informado por el proveedor. Si no hay aprobación, se conserva como no enviado.

La configuración del comercio podrá habilitar o deshabilitar la preparación de estos avisos, pero nunca suprimir la aprobación individual previa. Deben contemplarse corrección del número, rechazo/cancelación, fallas del proveedor y reintentos idempotentes sin duplicar mensajes. La integración y el proveedor de WhatsApp siguen pendientes de selección; esta regla es especificación, no implementación.
## Aclaración confirmada: primer recordatorio tres días antes del vencimiento

El sistema preparará el primer aviso de deuda próxima a vencer con una anticipación de tres días corridos respecto de la fecha de vencimiento. El aviso quedará pendiente de revisión y aprobación individual; esta anticipación no habilita el envío automático. La zona horaria del comercio y la fecha de vencimiento registrada serán la referencia para determinar cuándo preparar el aviso.
## Aclaración confirmada: segundo recordatorio en la fecha de vencimiento

Si el saldo continúa pendiente, el sistema preparará un segundo aviso en la propia fecha de vencimiento. Este aviso también quedará pendiente de revisión y aprobación individual; no se enviará automáticamente. Debe distinguirse de un aviso de deuda vencida: la fecha de vencimiento no implica por sí sola que haya terminado el período de gracia configurado ni que se active el bloqueo por mora. Se conservarán la fecha de preparación, el estado del saldo evaluado y la trazabilidad del aviso.
## Decisión confirmada: no generar un tercer aviso al finalizar el período de gracia

No se preparará un tercer recordatorio cuando termine el período de gracia y la deuda pase a considerarse vencida. El esquema de avisos de vencimiento queda limitado a dos instancias: una tres días corridos antes y otra en la fecha de vencimiento, ambas sujetas a aprobación individual previa. La mora y sus efectos operativos (incluido el bloqueo de nuevas ventas a crédito según las reglas aprobadas) se siguen calculando independientemente de estos avisos.
## Decisión confirmada: registro y seguimiento de promesas de pago

NaturalGestion permitirá registrar promesas de pago realizadas por clientes, indicando como mínimo cliente, importe comprometido y fecha prevista de pago. La promesa quedará vinculada a la cuenta corriente y, cuando corresponda, a los saldos/documentos que el cliente indique que desea cancelar. Se conservarán fecha de registro, usuario responsable, observaciones y estado de seguimiento. Una promesa no equivale a un cobro: solo el pago efectivamente recibido y aplicado reducirá la deuda. El tratamiento de promesas incumplidas y su efecto —si alguno— sobre mora, vencimientos y bloqueo de crédito requiere definición específica.


## Aclaración confirmada: seguimiento de promesas incumplidas sin alerta automática

No se generará una alerta automática cuando llegue la fecha prevista de una promesa de pago y el cliente no haya cumplido. La promesa conservará su estado y sus datos para consulta y seguimiento por los usuarios autorizados. Su incumplimiento no constituye un pago ni modifica el saldo, la fecha de vencimiento original, el cómputo de mora ni las reglas de bloqueo de nuevas ventas a crédito. Cualquier cobro real deberá registrarse y aplicarse por los mecanismos habituales.


## Decisión confirmada: una sola promesa activa por cliente

Un cliente no podrá mantener más de una promesa de pago activa simultáneamente dentro del mismo comercio. El sistema deberá impedir el registro o la activación de una segunda promesa mientras exista otra activa para ese cliente. Las promesas anteriores se conservarán para consulta e historial. Los estados que liberan la posibilidad de registrar una nueva promesa deberán precisarse en el diseño detallado del ciclo de vida.


## Decisión confirmada: vencimiento automático de promesas de pago

Si llega la fecha prevista de una promesa y no se registró el pago correspondiente, el sistema cambiará automáticamente su estado a «Incumplida». Ese estado dejará de contar como promesa activa y permitirá registrar una nueva promesa para el cliente. El cambio de estado no generará alertas, no constituye un pago ni modifica el saldo, el vencimiento original de la deuda, el cálculo de mora o las reglas de bloqueo de nuevas ventas a crédito. El pago se considerará realizado únicamente cuando se registre y aplique válidamente por los mecanismos habituales.


## Decisión confirmada: cumplimiento total de la promesa

Una promesa de pago se considerará cumplida únicamente cuando se haya abonado y registrado el importe total comprometido. Un pago parcial no cambia la promesa a «Cumplida»: permanece activa hasta completar el importe o hasta alcanzar su fecha prevista. Si al llegar esa fecha el importe comprometido no está íntegramente pagado, la promesa pasa automáticamente a «Incumplida» y libera la posibilidad de registrar una nueva promesa. Los pagos parciales sí se registran y aplican normalmente a la deuda, reduciendo el saldo por el importe efectivamente cobrado; no modifican el importe histórico comprometido de la promesa.

## Decisión confirmada: promesa asociada a varias deudas o documentos

Una promesa de pago podrá asociarse a una o varias deudas/documentos pendientes del mismo cliente, incluso cuando correspondan a distintas sucursales del mismo comercio. La promesa tendrá un único importe total comprometido y una única fecha prevista. La asociación identifica las obligaciones contempladas, pero no altera sus saldos, vencimientos originales ni reglas de mora. Los pagos reales deberán registrarse y aplicarse conforme a las reglas generales; solo se imputará a la promesa el importe efectivamente cobrado y aplicado a las obligaciones asociadas, sin duplicar pagos ni aplicaciones. El cumplimiento exige cubrir el 100 % del importe comprometido. La decisión es documental y no implica implementación.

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

Toda consulta del historial de auditoría deberá generar, a su vez, un evento en la auditoría común. El evento identificará al usuario y su membresía, comercio, alcance/sucursales consultados, fecha y hora autoritativas del servidor, período revisado, filtros aplicados, tipo de historial consultado y resultado de la consulta. Se registrarán también los intentos denegados cuando un usuario intente acceder sin autorización.

El registro de la consulta no duplicará el contenido de los eventos revisados ni expondrá datos sensibles innecesarios. La exportación del historial seguirá generando su propio evento, con formato, filtros y alcance, sin sustituir el evento de consulta. Estos eventos tendrán las mismas reglas de inmutabilidad, acceso restringido y conservación indefinida. El registro debe evitar recursión: auditar una consulta no debe provocar una cadena infinita de nuevas consultas auditadas.

Esta decisión es documental y no implica implementación.


## Decisión confirmada: canales múltiples para alertas de auditoría

Cada comercio podrá seleccionar varios canales simultáneos para recibir alertas derivadas de eventos de auditoría. Los canales previstos son notificaciones dentro de NaturalGestion, correo electrónico y WhatsApp. La configuración podrá habilitar uno, varios o todos los canales disponibles, según las capacidades y configuraciones vigentes del comercio.

La selección de canales no modifica los criterios de detección, severidad, autorización ni trazabilidad de la alerta. El sistema deberá conservar el evento que originó la alerta, destinatarios o grupos de destino, canales seleccionados, fecha/hora de generación y de cada intento de entrega, resultado y referencia del proveedor cuando corresponda. Los fallos de un canal no deberán borrar la alerta ni impedir registrar el resultado de los demás canales. Los reintentos deberán ser controlados e idempotentes para evitar notificaciones duplicadas.

WhatsApp y correo requerirán configuración válida del canal y destinatarios autorizados; no se presumirá que están conectados ni se enviará información sensible innecesaria en el mensaje. La notificación interna deberá permanecer consultable según permisos. Las preferencias de canal y los cambios de configuración serán auditables.

Esta decisión define los canales disponibles y seleccionables, no implica que las integraciones o el motor de alertas estén implementados.


## Decisión confirmada: niveles de severidad de alertas

Las alertas de auditoría tendrán cuatro niveles de severidad: **informativa**, **advertencia**, **alta** y **crítica**. La severidad permitirá distinguir eventos de seguimiento de situaciones que requieren atención prioritaria. Los criterios que asignan cada nivel y las acciones asociadas deberán poder configurarse de forma controlada por el servicio/comercio, dentro de límites de seguridad definidos por el sistema. La severidad asignada, la regla que la determinó y cualquier cambio posterior quedarán trazables. La severidad no modifica ni reemplaza el evento original de auditoría.

Esta decisión es documental y no implica implementación.


## Decisión confirmada: envío inmediato de alertas críticas

Las alertas clasificadas como **críticas** tendrán prioridad de notificación y deberán iniciar su envío inmediatamente después de generarse, sin esperar los intervalos o lotes normales de notificación. Se utilizarán los canales habilitados y configurados por el comercio. La prioridad inmediata no elimina los controles de autorización, disponibilidad del canal, protección de datos ni trazabilidad. Cada intento y resultado de entrega quedará registrado; los reintentos serán controlados e idempotentes para evitar duplicados. Si un canal no está disponible, se registrará el fallo y se continuará por los demás canales habilitados.

Esta decisión es documental y no implica implementación.


## Decisión confirmada: panel de seguridad y atención de alertas críticas

Las alertas críticas permanecerán visibles en un panel de seguridad hasta que un usuario autorizado las revise y las marque expresamente como atendidas. La generación, notificación, visualización, revisión y atención son estados/acciones distintos: el envío de una notificación o la apertura de la alerta no la marcarán como atendida. La acción de atención registrará usuario responsable, fecha/hora del servidor y observación o resolución cuando corresponda. La alerta y su evento de origen no se eliminarán ni modificarán; el historial de cambios de estado será inmutable y auditable. El panel respetará permisos y alcance del comercio/sucursales.

Esta decisión es documental y no implica implementación.

## Decisión confirmada: escalamiento automático de alertas críticas no atendidas

Las alertas críticas que permanezcan sin reconocimiento/atención podrán escalarse automáticamente cuando venza un plazo configurable. El plazo, los responsables o grupos de destino y la secuencia de escalamiento deberán poder configurarse por comercio, con reglas explícitas y auditables. El escalamiento no equivale a marcar la alerta como atendida ni la cierra: la alerta seguirá visible en el panel de seguridad hasta que un usuario autorizado registre su atención. Cada escalamiento y notificación conservará fecha/hora del servidor, nivel o etapa, destinatarios, canales intentados y resultados. La ejecución será idempotente y segura ante concurrencia; los fallos de entrega no eliminarán ni cerrarán la alerta. Los detalles de cantidad de etapas, repetición y plazos máximos quedan pendientes de definición. Esta decisión es documental y no implica implementación.

## Aclaración confirmada: escalamiento reiterado por etapas hasta la atención

El escalamiento de una alerta crítica podrá recorrer varias etapas sucesivas (por ejemplo, encargado y luego administrador) según la secuencia configurada por el comercio. Cada etapa tendrá su propio plazo y responsables o grupos de destino. Mientras la alerta no haya sido atendida explícitamente por un usuario autorizado, el proceso podrá avanzar a la siguiente etapa y continuar según la política configurada. La atención detendrá los escalonamientos futuros de esa alerta, sin borrar las etapas ni los intentos ya registrados. El avance entre etapas será idempotente, seguro ante concurrencia y basado en tiempo autoritativo del servidor. Cada etapa, destinatario, intento y resultado de entrega quedará trazado; el fallo de un canal no impedirá los demás. La política deberá definir qué ocurre al alcanzar la última etapa; ese comportamiento se relevará por separado. Esta aclaración es documental y no implica DDL ni implementación.

## Decisión confirmada: reiteración en la última etapa hasta la atención

En el escalamiento de alertas críticas, al alcanzar la última etapa configurada sin que exista atención registrada, el sistema continuará reiterando el aviso al responsable o grupo de máximo nivel según un intervalo configurable. La reiteración continuará hasta que un usuario autorizado registre la atención. No se cerrará ni se dará por atendida la alerta por alcanzar la última etapa, por enviar reiteraciones ni por fallos de entrega. Cada reiteración tendrá trazabilidad propia e idempotencia; los canales mantendrán resultados independientes. La política y sus cambios serán auditables. Esta decisión es documental y no implica implementación.

## Decisión confirmada: intervalos de reiteración configurables por comercio y severidad

El intervalo de reiteración de avisos en la última etapa del escalamiento será configurable por comercio y podrá definirse de manera independiente para cada nivel de severidad. La política aplicable quedará versionada y sus cambios serán auditables. Las alertas ya generadas conservarán la política y el intervalo que les correspondan según la regla de vigencia que se defina en el diseño técnico; no se alterará el historial de intentos ya ejecutados. La reiteración continuará hasta la atención explícita por un usuario autorizado. Esta decisión es documental y no implica implementación.

## Decisión confirmada: destinatarios configurables por etapa del escalamiento

Cada etapa de la política de escalamiento podrá definir sus destinatarios de manera independiente. En cada etapa se podrán combinar usuarios individuales, roles y grupos de usuarios, sin heredar obligatoriamente los destinatarios de otra etapa. La configuración deberá validar que los destinatarios pertenezcan al comercio y tengan alcance y permisos compatibles con la atención de alertas; los cambios quedarán versionados y auditados. La resolución efectiva de destinatarios respetará el aislamiento por comercio y los permisos vigentes. Esta decisión es documental y no implica implementación.

## Decisión confirmada: deduplicación de destinatarios por etapa y canal

Si una misma persona resulta destinataria de una etapa por más de una vía (asignación individual, rol o grupo), recibirá una sola notificación por canal para esa ejecución de etapa. La deduplicación se realizará sobre la identidad efectiva del usuario, no sobre el tipo de asignación. Se conservarán las distintas vías por las que fue incluido para permitir auditoría y explicación de la resolución, sin generar mensajes duplicados. Los resultados y reintentos serán independientes por canal y usarán claves idempotentes. Esta decisión es documental y no implica implementación.

## Decisión confirmada: destinatarios de respaldo por etapa

Cada etapa de escalamiento podrá definir destinatarios principales y destinatarios de respaldo. Los respaldos serán configurables por etapa y podrán incluir usuarios individuales, roles y grupos, combinados entre sí. Su activación y el tratamiento de los casos que la disparan deberán quedar definidos en la política de escalamiento. Se aplicarán las mismas validaciones de pertenencia al comercio, vigencia, permisos, alcance de sucursales, deduplicación por usuario y canal, trazabilidad y auditoría que para los destinatarios principales. Esta decisión es documental y no implica implementación.

## Decisión confirmada: suplencia parcial con destinatarios de respaldo por etapa

Cada etapa de escalamiento tendrá destinatarios principales y destinatarios de respaldo. La suplencia será parcial: se notificará a todos los destinatarios principales que estén vigentes, disponibles y habilitados para esa etapa; los respaldos cubrirán únicamente los lugares o destinatarios principales que no puedan participar por falta de disponibilidad o de asignación vigente. Por lo tanto, la existencia de principales válidos no impide utilizar respaldos para cubrir las ausencias restantes.

Los respaldos podrán definirse mediante usuarios individuales, roles y grupos, con las mismas validaciones de comercio, membresía, vigencia, permisos y alcance de sucursales que los principales. La ejecución conservará la política/versionado aplicado, el motivo de activación de cada respaldo, las asignaciones de origen, los destinatarios efectivos y los resultados independientes por canal. Se aplicará deduplicación por usuario y canal dentro de cada ejecución de etapa, conservando todas las vías de inclusión.

La falta de entrega de un mensaje a través de un proveedor o canal no debe confundirse automáticamente con la indisponibilidad o falta de asignación de un destinatario; los fallos de entrega siguen el mecanismo propio de reintentos y trazabilidad por canal. Esta regla define la selección de destinatarios, no garantiza la entrega por proveedores externos. Decisión documental; no implica implementación.

## Decisión confirmada: avance inmediato si una etapa queda sin destinatarios efectivos

Si, al resolver una etapa, no existe ningún destinatario principal ni de respaldo elegible para recibir la notificación, el escalamiento avanzará inmediatamente a la etapa siguiente, sin esperar el plazo ordinario de esa etapa. La condición se determina luego de validar vigencia, disponibilidad, membresía, permisos y alcance de sucursales, y de resolver la suplencia parcial.

El avance no equivale a atención ni cierre de la alerta. Se registrarán la etapa sin destinatarios efectivos, las causas detectadas, la fecha/hora del servidor, la política/versionado aplicado y la transición inmediata a la etapa siguiente. El proceso será idempotente y seguro ante concurrencia. Si tampoco hay destinatarios efectivos en la última etapa, se aplicará la política de reiteración del máximo nivel, sin inventar destinatarios ni considerar atendida la alerta; la incidencia de ausencia de destinatarios deberá quedar visible y trazable para su corrección.

## Decisión confirmada: alerta de configuración crítica por última etapa sin destinatarios

Si la última etapa del escalamiento de una alerta crítica queda sin destinatarios efectivos —ni principales ni de respaldo—, además de mantener abierta y no atendida la alerta y aplicar la reiteración del máximo nivel según la política vigente, NaturalGestion deberá generar una alerta independiente de configuración crítica. Esta alerta informará que la etapa final carece de destinatarios efectivos y que, por ello, no existe un receptor configurado para los avisos de máximo nivel.

La alerta de configuración deberá ser visible para el propietario y los administradores del comercio, respetando el aislamiento por tenant y los permisos administrativos correspondientes. No se inventarán ni asignarán destinatarios automáticamente. Se conservarán el comercio, alerta crítica de origen, etapa, versión de política, fecha/hora del servidor, causas de ausencia de destinatarios y estado de la incidencia. Su generación será idempotente para evitar duplicados ante reintentos o concurrencia. La corrección de la configuración y su responsable quedarán auditados. Esta alerta de configuración no equivale a atender ni cerrar la alerta crítica original y no sustituye su reiteración. Esta decisión es documental; no implica implementación.

## Decisión confirmada: cierre automático de la incidencia de configuración al corregirse los destinatarios

La alerta de configuración crítica generada por ausencia de destinatarios efectivos en la última etapa se cerrará automáticamente cuando, tras una nueva evaluación válida de la configuración, esa etapa vuelva a contar con al menos un destinatario efectivo entre principales y respaldos. El cierre registrará la configuración/política evaluada, los destinatarios efectivos detectados, la fecha y hora del servidor y la identidad del usuario responsable del cambio correctivo cuando este sea atribuible a una modificación realizada por un usuario. Si la corrección proviene de un cambio automático o de una causa no atribuible a un usuario, se registrará ese origen sin inventar un responsable.

El cierre de la incidencia de configuración no atenderá ni cerrará la alerta crítica original, no cancelará por sí solo sus reiteraciones ni alterará su historial de escalamiento. La alerta original continuará según sus propias reglas hasta que un usuario autorizado registre su atención. La transición de cierre será idempotente, auditable y segura ante concurrencia. Esta decisión es documental; no implica implementación.

## Decisión confirmada: alertas preventivas por riesgo de quedar sin destinatarios

NaturalGestion deberá generar alertas preventivas cuando detecte que una etapa de escalamiento podría quedar sin destinatarios efectivos por vencimiento próximo de asignaciones, baja o desactivación de usuarios, cambios de roles/grupos o revocación/modificación de permisos y alcances. La detección deberá realizarse antes de que la etapa quede efectivamente sin destinatarios, siempre que el cambio o vencimiento sea conocido por el sistema.

La alerta preventiva identificará comercio, política y etapa afectadas, causa o evento que genera el riesgo, fecha prevista cuando exista, destinatarios efectivos actuales y acción correctiva necesaria. Se notificará a los responsables administrativos autorizados según la configuración de seguridad del comercio, sin exponer información sensible innecesaria. La alerta preventiva no sustituye la validación de destinatarios al ejecutar el escalamiento: si finalmente no hay destinatarios efectivos, se aplican las reglas ya definidas de avance inmediato y, en última etapa, incidencia de configuración crítica. La generación y resolución serán trazables e idempotentes. Esta decisión es documental y no implica implementación.

## Aclaración confirmada: cierre automático de alertas preventivas al desaparecer el riesgo

Las alertas preventivas por riesgo de pérdida de destinatarios se cerrarán automáticamente cuando una nueva evaluación confirme que el riesgo desapareció y la etapa conserva destinatarios efectivos suficientes conforme a la política vigente. Se registrarán la causa de resolución, la política/versión evaluada, el resultado de elegibilidad, los destinatarios efectivos y el timestamp del servidor. Si la corrección deriva de una acción humana, se identificará al usuario responsable; si deriva de un proceso automático, se registrará ese origen sin inventar un actor.

El cierre será idempotente, auditable y seguro ante concurrencia. Si el riesgo reaparece, se generará o reabrirá una alerta preventiva según una clave de correlación que evite duplicados y preserve el historial de episodios. El cierre de la alerta preventiva no modifica ni atiende alertas críticas de auditoría ni incidencias de configuración relacionadas. Esta aclaración es documental y no implica implementación.


## Aclaración confirmada: operaciones offline registradas antes de recibir una suspensión

Si un dispositivo Android permanece desconectado y todavía no recibió la notificación de suspensión del comercio, podrá registrar localmente operaciones mientras su período de gracia offline de 72 horas siga vigente. Si la suscripción fue suspendida efectivamente durante ese intervalo, las operaciones registradas antes de que el dispositivo recibiera la notificación no se descartarán automáticamente: se conservarán en la cola y quedarán pendientes de validación del servidor.

Al recuperar conexión, el servidor evaluará cada operación según el historial de estados de la suscripción y su fecha/hora efectiva de vigencia, contrastando la hora declarada por el dispositivo con la información temporal y de recepción del servidor. Las operaciones cuya fecha válida de origen sea anterior a la suspensión efectiva podrán aceptarse si también cumplen las restantes reglas de autorización e integridad. Las operaciones cuya fecha válida sea igual o posterior a la suspensión efectiva no se confirmarán como operaciones comerciales ordinarias y quedarán rechazadas o en revisión según la evidencia disponible y el procedimiento de resolución autorizado.

La recepción tardía de la notificación no extiende la suscripción ni desplaza la fecha efectiva de suspensión. El dispositivo deberá bloquear nuevas operaciones desde que recibe la suspensión. El reloj local, por sí solo, nunca será prueba suficiente para aceptar una operación. Toda decisión de aceptación, rechazo o revisión conservará motivo, referencias, timestamps, actor/proceso e idempotencia. No se borrarán operaciones ni efectos parciales: la decisión de sincronización será atómica.

Esta regla precisa el tratamiento de operaciones creadas antes de que el dispositivo conociera la suspensión; no modifica el límite offline de 72 horas ni habilita nuevas operaciones después de recibir el bloqueo.


## Revisión física relacional de suscripciones y continuidad

La revisión [REVISION_FISICA_RELACIONAL_SUSCRIPCIONES_FACTURACION_CONTINUIDAD.md](REVISION_FISICA_RELACIONAL_SUSCRIPCIONES_FACTURACION_CONTINUIDAD.md) convierte las reglas de suscripción, cobro, gracia, cancelación, retención, offline y backup en requisitos relacionales y transaccionales previos al DDL.

Se mantienen las decisiones ya aprobadas: siete días corridos de gracia por impago; operación normal durante la gracia; solo lectura/exportación tras suspensión; cancelación efectiva al fin del período abonado; retención general de 90 días sujeta a obligaciones/holds; backups diarios, PITR de siete días y retención de 30 días; y tolerancia offline de 72 horas desde la última confirmación server-side.

Se agrega una cautela técnica: reloj local, firma del grant y secuencia offline no prueban por sí solos la hora absoluta de una operación. Si no hay evidencia temporal confiable que la ubique antes de la suspensión efectiva, queda en revisión y no se confirma automáticamente. La restauración tenant-level tampoco reactiva el estado contractual ni permisos revocados, porque estos pertenecen al plano de control independiente.

Esta sección no implementa facturación, cobros, avisos, workers, backups ni restauración.

## Auditoría, alertas de seguridad y notificaciones

La revisión [REVISION_FISICA_RELACIONAL_AUDITORIA_SEGURIDAD_ALERTAS_NOTIFICACIONES.md](REVISION_FISICA_RELACIONAL_AUDITORIA_SEGURIDAD_ALERTAS_NOTIFICACIONES.md) formaliza que auditoría conserva hechos inmutables; las alertas mantienen su propio ciclo de atención; las entregas por canal no equivalen a lectura ni atención; la atención autorizada detiene escalamiento; y los grupos de notificación no conceden permisos. Los fallos de canal no cancelan otros canales ni cierran alertas. Una etapa sin destinatarios avanza inmediatamente y la última etapa genera incidencia de configuración sin inventar destinatarios.

La auditoría registra lecturas sensibles y denegaciones relevantes minimizando datos. La conservación indefinida requiere validación legal de privacidad. Estas son reglas documentales; no hay workers ni integraciones desplegados.


## Contrato operativo complementario de sincronización

Se formaliza el detalle técnico sin modificar el alcance offline aprobado en la sección 10:

- La outbox es durable y solo cambia a sincronizada después de persistir la respuesta terminal del servidor en Android. Un timeout no equivale a rechazo ni a aceptación; se reintenta con la misma clave.
- La clave idempotente se limita a comercio + registro de dispositivo + operación. La repetición con el mismo hash devuelve el resultado original; la misma clave con contenido distinto se rechaza como conflicto de protocolo.
- La secuencia es monotónica por dispositivo y detecta huecos/reordenamientos; no representa tiempo absoluto ni establece orden global entre dispositivos.
- Pull usa cursor opaco por stream; Android aplica el lote localmente en transacción y recién entonces emite ACK. Cursor expirado/inválido requiere snapshot completo, preservando outbox.
- Cada comando se valida nuevamente en servidor: usuario, membresía, dispositivo, comercio, sucursal, permisos, estado SaaS, grant offline y reglas de negocio. El payload no puede elegir el contexto autorizado.
- Las dependencias se procesan en orden. Un cobro dependiente de una venta no aceptada queda bloqueado/revisión; un lote devuelve estado por comando, sin transacción global gigante.
- Errores técnicos transitorios (timeout, indisponibilidad, deadlock) son reintentables; rechazos comerciales, revocaciones y conflictos son resultados explícitos. Ningún error se convierte en éxito por reintento.
- La resolución de stock, caja, crédito y Club usa transacciones/locks del dominio. No se sincronizan saldos absolutos ni se aplica última escritura gana a hechos financieros o de inventario.
- La restauración de backup local no revive dispositivos revocados ni duplica efectos ya aceptados. Las respuestas se recuperan por clave idempotente.
- El servidor conserva hash/tombstone idempotente aunque purgue payload según política futura.

El detalle de columnas, constraints, cursores, payloads, conflictos, límites y 40 pruebas está en [DICCIONARIO_FISICO_SINCRONIZACION_OFFLINE_COLAS.md](DICCIONARIO_FISICO_SINCRONIZACION_OFFLINE_COLAS.md). Estos criterios son documentales y no amplían operaciones offline permitidas ni implican implementación.


## 34. Fórmula de acumulación del Club — cierre comercial 18-12-2026

- Los puntos se devengan una sola vez al confirmar una venta elegible de un cliente con membresía activa y programa activo; no dependen de que la venta sea de contado, a crédito o parcialmente pagada.
- La base es la suma de las bases netas de renglón después de descuentos de línea y generales y antes de impuestos. Impuestos, cargos no elegibles, cobros, anticipos, créditos monetarios e intereses quedan excluidos.
- La tasa, unidad de importe, mínimo de compra y productos/categorías incluidos o excluidos son configuración versionada. En v1 se aplica `FLOOR(base × puntos_por_unidad / importe_por_unidad)` una sola vez por venta.
- Una venta sin cliente socio activo no acumula y no genera puntos retroactivos por una afiliación posterior.
- Cobros parciales, medios mixtos, pagos posteriores y aplicaciones de anticipos/créditos no generan puntos adicionales. Aplicar crédito a una venta futura no crea un segundo evento: la nueva venta acumula una sola vez al confirmarse.
- Devoluciones parciales revierten puntos según base elegible neta devuelta, con redondeo acumulado HALF_UP y ajuste final exacto en devolución total. Se usan snapshots del documento original.
- Si los puntos ya fueron utilizados, la devolución se confirma: se recupera disponibilidad del lote original y el faltante pasa a deuda de puntos. No se usan lotes posteriores ni se reactivan vencidos.
- Cada venta tiene un único asiento de acumulación idempotente. Cobros y sincronizaciones repetidos no duplican puntos. La fórmula detallada, campos snapshot y ejemplos están en §21 de `DICCIONARIO_FISICO_CLUB_BENEFICIOS.md`.
