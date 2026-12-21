# Arquitectura inicial

## Objetivo
Construir una plataforma SaaS multiempresa con web y Android complementarios. Android debe permitir trabajar offline y sincronizar operaciones de manera segura.

Esta es una arquitectura objetivo inicial, no una descripción de componentes ya implementados. Las decisiones finales se tomarán después de auditar el proyecto fuente de Natural Claus y validar requisitos operativos.

## Componentes

### Aplicación web
- React + TypeScript como dirección inicial.
- Interfaz adaptable a escritorio y móvil.
- Acceso a servicios mediante API autenticada.
- No debe conectarse directamente a la base de datos con credenciales privilegiadas.

### Aplicación Android
- Kotlin.
- Base local SQLite o alternativa compatible con la estrategia Android elegida.
- Repositorios que separen persistencia local y acceso remoto.
- Cola local de operaciones pendientes (outbox).
- Sincronización reintentable, observable e idempotente.

### Backend y datos
- PostgreSQL como base relacional central.
- Autenticación centralizada.
- API para operaciones de negocio.
- Autorización en servidor y políticas de aislamiento multiempresa.
- Almacenamiento de archivos privado y segmentado por comercio.

## Multiempresa y seguridad
Toda entidad comercial perteneciente a un comercio deberá quedar asociada a un identificador de comercio (business_id) o a una relación equivalente justificada.

Reglas obligatorias:
1. El servidor determina qué comercios puede operar el usuario a partir de sus membresías verificadas.
2. Nunca confiar en un business_id enviado por el cliente sin validar la membresía y el permiso.
3. Aplicar aislamiento en cada lectura y escritura, incluyendo informes, archivos y procesos en segundo plano.
4. Probar explícitamente que un usuario de un comercio no puede leer ni modificar datos de otro.
5. Registrar acciones sensibles y cambios administrativos.

## Usuarios y permisos
Modelo inicial de roles, sujeto a validación:
- Propietario: administración integral del comercio, usuarios y suscripción.
- Administrador: gestión operativa y configuración autorizada.
- Vendedor: ventas, pedidos y clientes.
- Encargado de stock: productos, compras y movimientos de inventario.
- Consulta: lectura e informes.

Los permisos deberán poder asignarse por comercio. Un mismo usuario podrá pertenecer a más de un comercio y tener permisos diferentes en cada uno.

## Sincronización Android
La sincronización se basará en operaciones, no en reemplazar saldos absolutos.

Cada operación pendiente deberá incluir, como mínimo:
- Identificador único generado en el dispositivo.
- Comercio y usuario de contexto, validados nuevamente en servidor.
- Tipo de operación y entidad afectada.
- Datos necesarios para procesarla.
- Fecha local de creación y versión/esquema del evento.
- Estado, intentos y último error técnico.

Controles:
- Idempotencia: repetir una solicitud no debe duplicar ventas, pagos ni movimientos.
- Orden: preservar dependencias entre operaciones relacionadas.
- Reintentos: temporizados y seguros.
- Conflictos: reglas explícitas por entidad; no resolver silenciosamente.
- Trazabilidad: conservar identificadores de operación y respuesta del servidor.

Ventas, compras, pagos, ajustes y movimientos de stock deben registrarse como eventos/movimientos auditables. Los saldos y existencias se derivan de esos movimientos o se actualizan mediante transacciones consistentes.

## Copias de seguridad y recuperación
Antes de operar con datos reales se definirán:
- Frecuencia y retención de copias.
- Cifrado y control de acceso.
- Procedimiento probado de restauración.
- Objetivos de recuperación (RPO/RTO).
- Auditoría de restauraciones.

## Migración desde Natural Claus
No se copiará código ni se conectará NaturalGestion a la base productiva de Natural Claus sin una decisión explícita y un plan revisado.

Primero se auditará el ZIP fuente vigente y se documentarán:
- Tablas, columnas, claves y relaciones SQLite.
- Migraciones de base de datos.
- Reglas de negocio y cálculos.
- Flujos de compras, ventas, precios, stock, clientes e informes.
- Club de beneficios.
- Backup y restauración.

Después se diseñará una correspondencia SQLite a PostgreSQL, con importación de prueba, conteos, conciliación de totales y plan de reversión.

## Decisiones técnicas todavía abiertas
- Proveedor definitivo de backend y autenticación.
- Estrategia exacta de API.
- Motor y librerías de persistencia Android.
- Proveedor de pagos SaaS, reintentos y catálogo comercial de planes.
- Infraestructura de archivos, copias, región, cifrado y claves.
- Requisitos legales, fiscales y de privacidad según jurisdicción.

Las políticas funcionales de conflictos offline, períodos de gracia y conciliación de operaciones pendientes ya están especificadas en las reglas operativas; falta diseñar e implementar sus mecanismos técnicos.

## Suscripciones y aplicación del estado del servicio

La plataforma deberá contar con un servicio central de suscripciones por comercio. El estado de la suscripción será una condición de autorización adicional a la identidad, membresía, rol y permisos del usuario.

Comportamiento funcional confirmado:

- Suscripción mensual con fecha de vencimiento por comercio.
- Período de gracia de 7 días desde el vencimiento impago, con avisos al administrador y operación normal durante ese período.
- Al finalizar la gracia sin pago regularizado, suspensión del comercio: se deniegan nuevas escrituras y operaciones comerciales, pero se mantiene consulta de solo lectura y exportación de sus propios datos.
- La regularización reactiva el comercio sin eliminar ni alterar su información histórica.
- El estado de un tenant no debe afectar la disponibilidad ni los datos de otros tenants.

La validación del estado deberá realizarse en servidor y aplicarse de forma uniforme a API y aplicaciones cliente. La interfaz podrá reflejar el estado, pero no será el mecanismo de seguridad. La suspensión contempla la política offline aprobada: Android puede crear operaciones hasta 72 horas desde la última confirmación válida del servidor. Cumplido ese plazo, bloquea nuevas operaciones hasta revalidar online. Las operaciones ya encoladas se conservan y se validan según el historial de suscripción, los timestamps de servidor y la recepción de la suspensión por el dispositivo; el reloj local no es autoridad. Los conflictos quedan en revisión y no se descartan silenciosamente.

La pasarela/proveedor de pagos, reintentos de cobro, catálogo de planes, límites, cancelación y cierre definitivo de cuentas quedan pendientes de definición. Este apartado describe arquitectura objetivo y reglas acordadas, no componentes implementados.

## Cancelación y eliminación controlada de comercios

La plataforma deberá gestionar la cancelación y el ciclo de vida de datos por tenant como un proceso separado del estado de pago corriente.

Comportamiento funcional confirmado:

- El comercio puede solicitar la cancelación en cualquier momento.
- Mantiene operación normal hasta finalizar el período ya abonado.
- Desde esa fecha pasa a modo de solo lectura y puede consultar/exportar sus propios datos.
- Se conserva la información durante 90 días desde la finalización del servicio.
- Durante esa ventana el administrador puede solicitar una exportación completa.
- Al finalizar la ventana, los datos podrán eliminarse definitivamente, previa notificación y sujeto a obligaciones legales de conservación.
- Una obligación legal de retención prevalece sobre el plazo general y deberá limitar la retención a los datos alcanzados por ella.
- Todo el proceso será auditable y aislado por tenant.

Los controles de autorización deberán impedir escrituras desde web, API y Android durante el modo de solo lectura. Los trabajos de exportación y eliminación deberán ejecutarse en servidor, con alcance de tenant validado y sin posibilidad de afectar datos de otros comercios. La eliminación deberá contemplar base de datos, archivos y copias según una política de retención y expiración coherente.

Los formatos y contenidos de la exportación, avisos, tratamiento de copias de seguridad, retenciones legales y prueba de eliminación se definirán antes de implementar este proceso. Este apartado describe la arquitectura objetivo y la política acordada, no una función ya implementada.



## Conciliación de ventas offline bajo bloqueo de stock

La aplicación Android aplicará la última política de stock sincronizada, que es única por comercio. Con bloqueo activo, solo permitirá encolar una venta offline si el stock disponible local resulta suficiente. La operación conservará la versión y marca temporal de los datos de stock empleados en la validación, además de su UUID, clave idempotente, dispositivo, usuario y sucursal.

La API de sincronización deberá ejecutar una validación transaccional contra el estado vigente del servidor. Si la venta ya no puede aceptarse sin vulnerar la política de bloqueo, no se aplicará ningún efecto parcial sobre venta, stock, caja ni cuentas; la operación pasará a conflicto/revisión y se expondrá para resolución autorizada. Los reintentos deberán devolver el mismo resultado lógico y nunca duplicar efectos. No se debe resolver este conflicto mediante “última escritura gana”.

Cuando el bloqueo esté desactivado, la venta podrá sincronizarse aunque genere stock negativo, de acuerdo con la política general. Debido a la concurrencia offline, la validación local no constituye una reserva de stock ni garantiza disponibilidad exclusiva.


## Operación offline de sesiones de caja

La apertura de caja es una operación online obligatoria: requiere autorización vigente y confirmación transaccional del servidor, que comprueba la exclusividad de la sesión abierta. Android no debe crear una apertura provisional offline ni habilitar una nueva sesión sin confirmación del servidor.

Una sesión abierta y confirmada puede continuar operando offline. Las ventas, cobros y movimientos permitidos se registran localmente, vinculados a la sesión confirmada, y se envían mediante outbox idempotente al recuperar conectividad. La aplicación conserva la secuencia local y el orden causal de los movimientos.

El cierre puede efectuarse offline y queda como cierre local pendiente de sincronización. El dispositivo conserva el arqueo, los importes declarados y el conjunto de operaciones conocidas al momento del cierre. El servidor no habilita una nueva apertura para esa caja hasta procesar el cierre pendiente y resolver cualquier conflicto que impida aceptarlo.

La sincronización debe procesar los movimientos de la sesión y el cierre con controles transaccionales e idempotencia. Si aparecen movimientos faltantes, duplicados, inconsistencias de secuencia o diferencias de arqueo, se conserva el cierre y sus movimientos y se crea un caso de conciliación. No se altera ni elimina el registro original. La exclusividad de sesión abierta se garantiza en servidor mediante restricciones y/o bloqueo transaccional, no mediante la interfaz del dispositivo.


## Suscripción y continuidad offline

El servidor emitirá/confirmará el estado de suscripción y su instante de verificación. Android conservará esa confirmación y podrá operar offline durante un máximo de 72 horas desde la última confirmación válida. La aplicación mostrará la última verificación y el tiempo de gracia restante. Cumplido el plazo, bloqueará la creación de nuevas operaciones comerciales hasta validar nuevamente el estado online.

Las operaciones generadas localmente antes del bloqueo se conservarán en la outbox y se sincronizarán al recuperar conectividad. El servidor evaluará cada una con sus marcas temporales, usuario, dispositivo, comercio y sucursal, y con el historial de vigencia/suspensión de la suscripción. No se descartarán automáticamente operaciones ya registradas. Una suspensión administrativa o por incumplimiento podrá aplicarse inmediatamente al dispositivo desde que este reciba la actualización; desde ese momento no podrá iniciar nuevas operaciones. El tratamiento de operaciones encoladas antes de recibir el aviso dependerá de la fecha efectiva y el alcance de la suspensión y deberá quedar auditado.

La marca temporal del dispositivo es evidencia operativa, no autoridad absoluta. La arquitectura deberá registrar también el tiempo de recepción del servidor, detectar desviaciones relevantes del reloj local y definir reglas de validación frente a alteraciones o períodos de desconexión prolongados. El período de gracia no extiende la suscripción contractual ni reemplaza la verificación del servidor.


## Reversión de puntos del Club

La anulación total o parcial de una venta con puntos acreditados genera un evento compensatorio enlazado con la venta, sus renglones anulados y la acreditación original. El proceso debe ejecutarse transaccionalmente y con clave idempotente para impedir una doble reversión.

El motor identifica los lotes de puntos originados por la venta. Descuenta primero los puntos de esos lotes que aún estén disponibles, sin modificar su historial. Si una parte ya fue consumida, la porción no recuperable genera saldo negativo de puntos/deuda del socio. Los vencimientos ya procesados no se revierten ni se reactivan: se conserva su estado vencido y se registra la compensación correspondiente; si los puntos vencidos ya habían sido utilizados mediante un flujo permitido, la porción no recuperable se refleja en el saldo negativo.

Las acreditaciones posteriores se aplican primero contra el saldo negativo. Solo el excedente crea puntos disponibles en un nuevo lote y con vencimiento calculado según la política vigente en la fecha de esa acreditación. El ledger debe permitir reconstruir acreditación, consumo, vencimiento, reversión, deuda y compensaciones posteriores, manteniendo la sucursal y el actor de cada evento.

Las anulaciones parciales revierten únicamente los puntos atribuibles a la parte anulada, aplicando la regla y snapshot de acumulación de la operación original. Las resoluciones manuales requieren autorización y auditoría. No se permite borrar movimientos ni alterar retrospectivamente lotes consumidos o vencidos.


## Costeo con promedio ponderado y saldo negativo

Cuando el método del comercio sea promedio ponderado móvil, el costo de las salidas que profundicen un saldo negativo se determinará utilizando el último promedio válido conocido para el producto en esa sucursal. Cada salida conservará el costo provisional y la versión/referencia de valuación aplicada.

Al recibirse mercadería, el motor separará la cantidad recibida en dos tramos: (a) la cantidad necesaria para compensar el saldo negativo y (b) el excedente que pasa a stock positivo. Para el tramo (a), calculará la diferencia entre el costo de recepción aplicable y el costo provisional asociado al faltante y registrará un ajuste de costo independiente, enlazado a la recepción y a los movimientos que generaron el saldo negativo. No reescribirá el costo ni el margen histórico de las ventas ya confirmadas. El tramo (b) ingresará al stock positivo y será la base para el nuevo promedio ponderado móvil, conforme a la fórmula de valuación aprobada.

Ejemplo: saldo −5 kg, costo provisional $1.000/kg y recepción de 8 kg a $1.200/kg. Se compensan 5 kg y se registra ajuste por $1.000; los 3 kg excedentes ingresan a $1.200/kg. Los ajustes deben ser trazables por producto, sucursal, recepción, período y origen del faltante, y procesarse de forma transaccional e idempotente.

El diseño deberá distinguir costo provisional de salida, costo de recepción, ajuste por regularización del negativo y costo promedio vigente del inventario positivo. Los informes mostrarán el ajuste por separado y permitirán reconciliarlo con los movimientos originales. Devoluciones, costos adicionales y recepciones parciales deberán respetar la inmutabilidad de los documentos confirmados.


## Valuación de transferencias entre sucursales

El despacho de una transferencia transporta el costo contable unitario vigente en la sucursal de origen para cada producto. La recepción en destino registra las cantidades efectivamente recibidas al costo de origen transportado, sin sustituirlo por el costo promedio preexistente en destino. El movimiento deberá preservar snapshots de cantidad, costo, moneda y método de valuación aplicable al origen en el momento del despacho.

Los gastos de transporte vinculados se modelan como conceptos separados de la mercadería. Si se incorporan al costo, su distribución se configura para cada transferencia mediante una base seleccionable: importe, cantidad o peso. El sistema conserva el importe total, la base seleccionada, los valores base por línea y el prorrateo resultante. No se capitaliza el gasto automáticamente sin una decisión explícita.

La recepción puede ser parcial. Las cantidades no recibidas permanecen en tránsito hasta su resolución; si se determina un faltante, daño o pérdida, se registra una diferencia vinculada al despacho y a la recepción, con motivo y responsable cuando corresponda. Solo la cantidad recibida se incorpora al stock de destino. Los eventos de despacho, recepción, diferencia y resolución son auditables e idempotentes; nunca se reemplazan ni eliminan silenciosamente.


## Moneda funcional del tenant

La configuración del comercio incluye una moneda funcional principal, con ARS como valor predeterminado para Argentina. En v1, ventas, compras, caja y cuentas corrientes usan esa moneda; cada documento persiste su código de moneda y snapshots originales. No se habilitan operaciones multimoneda, conversiones ni diferencias de cambio en esta etapa.

El backend validará que los documentos nuevos usen la moneda funcional vigente. Cambiarla requiere un proceso administrativo explícito, autorización, fecha de vigencia y auditoría; nunca reexpresa operaciones anteriores de forma automática. La representación monetaria y las reglas de redondeo se parametrizarán según moneda y tipo de importe. El diseño deja abierta una futura extensión multimoneda.

## Precisión numérica y consistencia de importes

**Decisión confirmada:** la arquitectura utilizará precisión decimal exacta para cantidades, precios, costos e importes financieros. En ARS, el redondeo comercial se aplica a precios unitarios, importes de renglón y totales al múltiplo de $0,50 más cercano, con empates hacia arriba. Para otras monedas se utiliza la escala monetaria habitual de la moneda, con empates hacia arriba.

La precisión de cantidades dependerá de la unidad de medida (referencia inicial de hasta 3 decimales para peso/volumen, con mayor precisión interna cuando sea necesario). Precios y costos unitarios conservarán hasta 4 decimales internos como referencia inicial, ampliables cuando el dominio lo requiera. Los cálculos intermedios mantendrán precisión suficiente y no redondearán prematuramente.

El orden determinista será: redondear el precio unitario, calcular y redondear cada renglón y, por último, calcular y redondear el total del documento. Cualquier ajuste necesario para conciliar detalle y cabecera debe quedar explícito. La misma regla deberá ejecutarse en backend y Android offline y cubrirse con pruebas compartidas para impedir diferencias entre dispositivos, servidor e informes. Los documentos conservarán snapshots inmutables de los valores aplicados. Quedan por precisar los tratamientos particulares de descuentos e impuestos y las tolerancias de conciliación.

## Política transversal de descuentos e impuestos

La arquitectura comercial aplica descuentos e impuestos de forma determinista y reproducible tanto en servidor como en Android:

- Descuentos específicos sobre cada renglón.
- Descuento general del documento distribuido proporcionalmente entre renglones según sus importes previos.
- Base imponible calculada después de los descuentos.
- Impuestos calculados por renglón según categoría fiscal y tasa/condición aplicable.
- Redondeo conforme a la política comercial confirmada: ARS a múltiplos de $0,50 para precios unitarios, renglones y totales, con empates hacia arriba; otras monedas según escala habitual, con empates hacia arriba.
- Persistencia de snapshots completos para que los documentos históricos no cambien al actualizar precios, reglas fiscales o configuración.

El cálculo debe compartir reglas y casos de prueba entre servidor y cliente Android. Las reglas fiscales serán configurables/versionadas por jurisdicción y condición; no se asumirán tasas ni cumplimiento normativo antes de completar la validación fiscal. Los ajustes de conciliación deben ser explícitos y trazables.

### Asignación del descuento general: método de mayores restos

La distribución proporcional del descuento general debe ser reproducible en todos los clientes. Se utilizará el método de mayores restos: se calculan cuotas proporcionales exactas en unidades de la escala mínima de redondeo, se asigna inicialmente la parte entera de cada cuota y las unidades restantes se adjudican a los mayores restos fraccionarios. Los empates se resuelven por el orden original de los renglones. La suma de las asignaciones debe coincidir exactamente con el descuento de cabecera. El servidor y Android compartirán la misma especificación y casos de prueba; las asignaciones efectivas quedan guardadas en el snapshot.

## Alcance fiscal de v1

**Decisión confirmada:** la primera versión opera con documentos internos no fiscales. No incluye emisión electrónica ni conexión con ARCA. La capa documental debe marcar de forma inequívoca los documentos internos como no fiscales y mantener separada cualquier futura integración fiscal para evitar confundir documentos de gestión con comprobantes autorizados.

Los cálculos o desgloses de impuestos que se utilicen para gestión interna no constituyen por sí mismos liquidación fiscal ni validación de cumplimiento. Una futura etapa fiscal deberá incorporarse como módulo separado, sujeto a relevamiento legal, diseño de numeración/autorización, integración y pruebas.

## Catálogo de medios de pago

El catálogo de medios de pago se configura una sola vez por comercio y se habilita por sucursal. La primera versión ofrece efectivo, transferencia bancaria, tarjetas de débito y crédito, billeteras virtuales y medios personalizados. Las operaciones guardan snapshots del medio utilizado y su alcance, de modo que cambios posteriores de configuración no alteren el historial.

La arquitectura debe mantener separados el cobro comercial, el movimiento de caja y la acreditación/liquidación bancaria o del adquirente. La disponibilidad de un medio en una sucursal no implica que el dinero esté acreditado ni conciliado. Las integraciones con proveedores de pago y sus reglas específicas se definirán por separado.


## Cobros parciales, múltiples medios y anticipos

**Decisión confirmada:** una venta puede recibir varios pagos, combinando medios de pago en una misma operación comercial. La arquitectura debe desacoplar el registro del pago de su aplicación a una venta: un pago puede aplicarse parcialmente o distribuirse entre varias obligaciones, y una venta puede recibir aplicaciones de varios pagos. Los importes recibidos aún no aplicados constituyen anticipos/saldos a favor del cliente y podrán aplicarse total o parcialmente después.

El saldo pendiente se calcula desde el total documental y las aplicaciones vigentes. La API debe ejecutar registro y aplicación con transacciones, control de concurrencia e idempotencia; nunca duplicar el pago por reintentos. Los excedentes solo se aceptan si quedan registrados expresamente como crédito del cliente. Caja, cuenta financiera y liquidación del medio continúan siendo dimensiones separadas: registrar un cobro no significa que los fondos estén acreditados.



## Decisión confirmada: tratamiento económico de devoluciones de ventas

El importe reconocido por una devolución de venta se acreditará íntegramente como crédito a favor del mismo cliente para futuras compras dentro del mismo comercio.
Cuando una devolución revierta puntos ya acreditados por la venta, el motor descontará primero los puntos aún disponibles en sus lotes originales. Si fueron consumidos, la parte no recuperable generará saldo negativo/deuda de puntos del socio, sin bloquear la devolución. Las acreditaciones posteriores cancelarán primero esa deuda y solo el excedente formará un nuevo lote; los puntos vencidos no se reactivarán. La reversión será transaccional, idempotente y trazable hasta los lotes y movimientos originales.

 No se reintegrará dinero en efectivo ni por el medio de pago original, no se transferirá el crédito a otro cliente y no se generará una salida de caja para cancelarlo. La acreditación deberá quedar vinculada a la devolución y a la venta original dentro del ledger de crédito del cliente, y confirmarse transaccionalmente con los efectos de inventario y Club que correspondan. La aplicación posterior seguirá la política general de créditos de clientes y conservará el remanente no utilizado.

## Decisión confirmada: anticipos de clientes con aplicación exclusiva a futuras compras

Los pagos anticipados y los importes no aplicados se mantienen como crédito del cliente. Su único destino permitido es la aplicación total o parcial a futuras compras del mismo cliente y comercio. La arquitectura no ofrecerá flujo de devolución en efectivo, transferencia de crédito entre clientes ni salida de caja para cancelar ese saldo. La aplicación se procesa de forma transaccional e idempotente, conserva la trazabilidad del pago de origen y registra el documento de destino. El saldo no aplicado permanece disponible en la cuenta corriente.



## Aclaración confirmada: uso del crédito y conservación del remanente

Al aplicar un anticipo o saldo a favor, el sistema cubrirá automáticamente el importe de la compra hasta donde alcance el crédito disponible. Si el crédito es mayor que el importe de esa compra, el excedente permanece en la cuenta corriente del cliente para compras posteriores. La operación no obliga a consumir el crédito completo y nunca aplicará un importe superior al pendiente de la compra.



## Decisión confirmada: composición de pagos mixtos

La arquitectura permitirá cancelar una compra mediante una combinación de crédito del cliente y múltiples pagos nuevos, incluso con medios distintos dentro de la misma operación. La aplicación del crédito se limita al saldo pendiente; el importe restante puede dividirse libremente entre los medios habilitados en la sucursal. Cada aplicación/pago será persistido de forma independiente, con idempotencia y trazabilidad, y la operación completa deberá mantener consistencia transaccional. El saldo de crédito sobrante permanece en la cuenta corriente.



## Decisión confirmada: ventas con saldo financiado en cuenta corriente

La arquitectura admitirá ventas entregadas sin cobro inicial, registrando el importe impago como cuenta por cobrar del cliente. La operación podrá cancelarse posteriormente mediante uno o varios pagos y medios diferentes, o mediante crédito disponible del cliente, respetando las reglas de aplicación ya confirmadas. La venta y su saldo no se confunden con el movimiento de caja: solo los cobros efectivamente recibidos generan los movimientos financieros correspondientes. Las políticas de autorización y límites de crédito quedan configurables y pendientes de especificación.


## Decisión confirmada: control de límite de crédito por cliente

La política de crédito se configura por comercio y cliente y se comparte entre sus sucursales. Antes de confirmar una venta a crédito, el backend evalúa la exposición consolidada del cliente (saldo pendiente vigente más el nuevo importe financiado, menos pagos y créditos aplicados). Si la operación alcanza o supera el límite, se bloquea para el usuario común y solo puede continuar mediante autorización de un usuario con permiso especial.

La excepción es puntual: no aumenta ni reemplaza el límite configurado. Se registra como evento auditable relacionado con la venta y conserva el autorizador, el motivo, el límite y la exposición evaluados, la sucursal y la fecha/hora del servidor. La verificación y la confirmación deben compartir una transacción o mecanismo de serialización que impida autorizaciones eludidas por ventas simultáneas entre sucursales. Una operación offline no puede presumir una autorización central ni confirmar una excepción sin validación del servidor.


## Aclaración confirmada: herencia de límites de crédito

La configuración de crédito tendrá un límite general predeterminado por comercio y permitirá excepciones particulares por cliente. La resolución del límite efectivo será: límite particular vigente del cliente, si existe; en caso contrario, límite general del comercio. Modificar el valor general solo afectará a clientes que lo hereden. La aplicación debe mostrar el origen del valor y conservar historial/versionado de cambios. El límite y la exposición se comparten entre todas las sucursales.
\n\n## Política de vencimientos y bloqueo por mora\n\nLa arquitectura resolverá el plazo efectivo por cliente: plazo particular vigente cuando exista, de lo contrario plazo general del comercio. Al crear el saldo financiado se calculará y persistirá su vencimiento como dato histórico inmutable para esa operación; cambios posteriores de configuración solo afectarán operaciones nuevas.\n\nAntes de confirmar una nueva venta a crédito, el servidor comprobará si el cliente posee deuda vencida en cualquier sucursal del comercio. Si existe, bloqueará la operación salvo aprobación puntual de un usuario con permiso especial. Las ventas de contado no se bloquean por esta condición. La excepción no limpia la mora ni cambia el plazo: habilita únicamente la venta autorizada y debe registrar motivo, autorizador, instante del servidor, sucursal y deuda vencida evaluada. La evaluación, autorización y confirmación deben ser transaccionales y resistentes a concurrencia. El cliente Android offline no puede autorizar ni asumir una excepción central; requiere conexión y validación del servidor.\n\n\n## Herencia del período de gracia\n\nLa política tendrá un período de gracia general por comercio y permitirá valores particulares por cliente. Se resolverá el valor particular vigente cuando exista; de lo contrario, se utilizará el general. La interfaz mostrará el origen del valor y el sistema conservará historial y vigencias. El período de gracia se aplicará al evaluar la mora para nuevas ventas a crédito, sin cambiar la fecha de vencimiento original de los saldos.\n\n\n## Cómputo del período de gracia\n\nEl período se computará en días corridos, sin excluir sábados, domingos ni feriados. La fecha original de vencimiento se conserva; el cálculo de gracia se aplica para determinar cuándo se activa el bloqueo de nuevas ventas a crédito. La regla deberá implementarse con fechas y zona horaria de negocio consistentes en servidor y clientes.\n\n\n## Instante de activación del bloqueo\n\nEl último día del período de gracia se considera íntegramente incluido. La deuda pasa a estado vencido al finalizar ese día y el bloqueo de nuevas ventas a crédito se activa a partir del día calendario siguiente, según la zona horaria configurada para el comercio. El servidor es la autoridad temporal; los relojes de dispositivos offline no determinan la mora ni autorizan excepciones.\n\n\n## Informe de clientes con deuda vencida\n\nLa aplicación ofrecerá un informe de deuda vencida con cliente, importe vencido, días de atraso y sucursal donde se originó cada saldo. Se podrá consultar el detalle por sucursal/origen y el total consolidado por cliente para el comercio. La consulta respetará el alcance de sucursales asignado al usuario. Los días de atraso se calcularán desde el inicio efectivo de la mora (posterior al período de gracia), con fecha y zona horaria autoritativas del servidor.\n\n\n## Estado de cuenta del cliente\n\nLa aplicación permitirá generar el estado de cuenta individual para impresión y envío. Presentará movimientos de cuenta en orden cronológico: ventas/compras financiadas, pagos, cobranzas, aplicaciones de pagos y créditos, fechas de operación y vencimiento, importes originales, importes aplicados y saldo pendiente. Separará saldos vigentes de vencidos e indicará días de atraso y sucursal de origen. Los usuarios autorizados podrán consultar una vista consolidada entre sucursales o limitada a su alcance. La emisión será trazable y los canales concretos de envío se especificarán posteriormente.\n\n\n## Selección de período del estado de cuenta\n\nLa interfaz permitirá indicar fecha inicial y fecha final. El resultado presentará saldo inicial anterior al período, movimientos del rango y saldo final. La selección podrá combinarse con vista por sucursal o consolidada, siempre dentro del alcance autorizado del usuario. Los cálculos utilizarán fechas de contabilización y reglas temporales del comercio.\n\n\n## Salidas del estado de cuenta\n\nEl estado de cuenta tendrá salida imprimible y exportación a PDF y Excel. Los archivos se generarán con el mismo conjunto de datos, rango, filtros y alcance por sucursal/consolidado que la consulta visual, incluyendo saldo inicial, detalle de movimientos y saldo final.\n\n\n## Envío de estado de cuenta por WhatsApp\n\nSe permitirá el envío directo por WhatsApp con aprobación explícita obligatoria antes de enviar. El flujo debe mostrar vista previa, destinatario y número, período y alcance del estado de cuenta, y solicitar confirmación. El sistema registrará aprobación, usuario, fecha/hora del servidor, documento enviado y resultado reportado por el proveedor. La ausencia de aprobación cancela el envío. El proveedor y la integración técnica se definirán en una etapa posterior; no se presupone que ya estén implementados.\n
## Requisito arquitectónico: aprobación humana antes de cada recordatorio WhatsApp

El servicio de notificaciones podrá detectar vencimientos próximos y generar avisos pendientes, pero el componente de despacho debe exigir una aprobación individual, explícita y verificable antes de invocar al proveedor de WhatsApp. La activación de la función por parte del comercio solo habilita la preparación de avisos; no concede permiso para enviarlos automáticamente.

La autorización debe validarse en servidor, asociarse a una versión concreta del mensaje y destinatario, y consumirse de forma segura para impedir envíos sin aprobación o duplicados por concurrencia/reintentos. Deben persistirse estados, auditoría y resultado del proveedor. La selección del proveedor/API y la implementación técnica siguen pendientes; esto es un requisito de arquitectura, no una integración existente.
## Aclaración confirmada: primer recordatorio tres días antes del vencimiento

El sistema preparará el primer aviso de deuda próxima a vencer con una anticipación de tres días corridos respecto de la fecha de vencimiento. El aviso quedará pendiente de revisión y aprobación individual; esta anticipación no habilita el envío automático. La zona horaria del comercio y la fecha de vencimiento registrada serán la referencia para determinar cuándo preparar el aviso.
## Aclaración confirmada: segundo recordatorio en la fecha de vencimiento

Si el saldo continúa pendiente, el sistema preparará un segundo aviso en la propia fecha de vencimiento. Este aviso también quedará pendiente de revisión y aprobación individual; no se enviará automáticamente. Debe distinguirse de un aviso de deuda vencida: la fecha de vencimiento no implica por sí sola que haya terminado el período de gracia configurado ni que se active el bloqueo por mora. Se conservarán la fecha de preparación, el estado del saldo evaluado y la trazabilidad del aviso.
## Decisión confirmada: no generar un tercer aviso al finalizar el período de gracia

No se preparará un tercer recordatorio cuando termine el período de gracia y la deuda pase a considerarse vencida. El esquema de avisos de vencimiento queda limitado a dos instancias: una tres días corridos antes y otra en la fecha de vencimiento, ambas sujetas a aprobación individual previa. La mora y sus efectos operativos (incluido el bloqueo de nuevas ventas a crédito según las reglas aprobadas) se siguen calculando independientemente de estos avisos.
## Requisito arquitectónico: seguimiento de promesas de pago

La aplicación deberá ofrecer registro y consulta de promesas de pago, con importe y fecha prevista, asociadas al cliente y opcionalmente a los documentos/saldos indicados. El registro será una entidad de seguimiento separada del flujo de cobros y no podrá alterar saldos contables. Las modificaciones deberán ser auditables y sincronizables de forma idempotente. Las reglas de vencimiento, mora y crédito no deben modificarse por registrar una promesa; cualquier efecto adicional requerirá una decisión funcional explícita.


## Decisión funcional: promesas incumplidas sin notificación automática

La arquitectura no deberá disparar alertas automáticas por el mero incumplimiento de la fecha prevista de una promesa de pago. La consulta y seguimiento del estado quedarán disponibles para usuarios autorizados. Los procesos de mora, vencimiento y bloqueo de crédito continuarán basándose en las fechas y reglas de los saldos/documentos, nunca en la promesa. No se requiere un servicio de notificaciones para este evento.

Definición documental; no existe implementación asociada.


## Decisión funcional: una promesa activa por cliente

La lógica de aplicación y la validación central deberán impedir que un cliente tenga más de una promesa de pago activa en el mismo comercio. La validación debe ser segura ante solicitudes concurrentes desde distintas sucursales o dispositivos. Las promesas finalizadas se mantienen en el historial; el conjunto de estados que permiten una nueva promesa se especificará al cerrar el ciclo de vida.

Definición documental; no existe implementación asociada.


## Decisión funcional: cambio automático de promesa a «Incumplida»

Un proceso del sistema deberá revisar las promesas cuya fecha prevista haya llegado y cambiar a «Incumplida» aquellas para las que no se haya registrado el pago correspondiente. La transición libera la unicidad de promesa activa y permite registrar una nueva. El proceso debe ser idempotente y coordinarse transaccionalmente con el registro/aplicación de cobros y la creación de promesas para evitar estados inconsistentes. No se enviarán notificaciones por este evento ni se producirán efectos financieros o sobre mora/crédito.

Quedan por definir el instante de corte y la zona horaria aplicable, así como el criterio para pagos parciales o promesas asociadas a varios documentos. Definición documental; no existe implementación asociada.


## Decisión funcional: cumplimiento total de promesas de pago

La promesa solo se considerará «Cumplida» cuando los pagos reales registrados y aplicados cubran el importe total comprometido. Un pago parcial mantiene la promesa activa; al llegar la fecha prevista, si resta cualquier importe comprometido sin cubrir, el proceso automático la marca «Incumplida». Los cobros parciales se procesan por el circuito financiero habitual y reducen la deuda por el importe efectivamente cobrado, sin alterar el importe comprometido histórico. La evaluación del cumplimiento debe coordinarse transaccionalmente con el registro y aplicación de pagos.

Queda por especificar la imputación de pagos a promesas asociadas a uno o varios documentos y la prevención de doble contabilización. Definición documental; no existe implementación asociada.

## Decisión confirmada: promesas vinculadas a múltiples documentos

La arquitectura deberá soportar que una promesa de pago agrupe varios documentos/saldos pendientes del mismo cliente dentro del mismo comercio, incluso entre sucursales. La operación de alta y sus asociaciones deberá validarse transaccionalmente en servidor, respetando la regla de una sola promesa activa por cliente/comercio y evitando asociaciones cruzadas entre tenants o clientes. El registro de una promesa no genera movimientos financieros. El cumplimiento se determinará a partir de pagos reales y aplicaciones válidas, conciliadas una sola vez contra el importe comprometido. Esta definición amplía la especificación; no implica servicios ni lógica implementados.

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

La capa de autorización y consulta del módulo de auditoría deberá emitir un evento auditable por cada acceso al historial, tanto permitido como denegado. El evento incluirá identidad del actor, tenant, alcance de sucursales, fecha/hora autoritativa, período, filtros, tipo de historial y resultado. La instrumentación se realizará en el servidor y no dependerá de que la interfaz informe voluntariamente la consulta.

Las consultas y exportaciones se distinguirán: la consulta registra su propia actividad y cada exportación mantiene además el evento específico de generación ya definido. Se deberá evitar la recursión (la escritura del evento de acceso no se trata como una nueva consulta al historial) y garantizar idempotencia/correlación ante reintentos. Los filtros se registrarán sin replicar los datos sensibles consultados. El evento se incorporará al mismo almacenamiento protegido, inmutable y de conservación indefinida.

Especificación arquitectónica; no implica servicios ni código implementados.


## Decisión confirmada: canales múltiples para alertas de auditoría

Cada comercio podrá seleccionar varios canales simultáneos para recibir alertas derivadas de eventos de auditoría. Los canales previstos son notificaciones dentro de NaturalGestion, correo electrónico y WhatsApp. La configuración podrá habilitar uno, varios o todos los canales disponibles, según las capacidades y configuraciones vigentes del comercio.

La selección de canales no modifica los criterios de detección, severidad, autorización ni trazabilidad de la alerta. El sistema deberá conservar el evento que originó la alerta, destinatarios o grupos de destino, canales seleccionados, fecha/hora de generación y de cada intento de entrega, resultado y referencia del proveedor cuando corresponda. Los fallos de un canal no deberán borrar la alerta ni impedir registrar el resultado de los demás canales. Los reintentos deberán ser controlados e idempotentes para evitar notificaciones duplicadas.

WhatsApp y correo requerirán configuración válida del canal y destinatarios autorizados; no se presumirá que están conectados ni se enviará información sensible innecesaria en el mensaje. La notificación interna deberá permanecer consultable según permisos. Las preferencias de canal y los cambios de configuración serán auditables.

Esta decisión define los canales disponibles y seleccionables, no implica que las integraciones o el motor de alertas estén implementados.
La arquitectura deberá desacoplar la detección de alertas de la entrega multicanal mediante una cola/outbox o mecanismo equivalente. Cada canal tendrá adaptador, control de disponibilidad, reintentos acotados, idempotencia y observabilidad. La indisponibilidad de correo o WhatsApp no deberá bloquear la generación ni la persistencia de la alerta.


## Decisión confirmada: niveles de severidad de alertas

El motor de alertas clasificará cada alerta en uno de cuatro niveles: informativa, advertencia, alta o crítica. La evaluación utilizará reglas versionadas y configurables, con valores predeterminados seguros. La severidad deberá permanecer independiente de los canales y estados de entrega: un fallo de notificación no reduce la severidad. Las reclasificaciones se conservarán de forma trazable y no alterarán el evento de auditoría de origen.

Esta decisión es documental y no implica implementación.


## Decisión confirmada: envío inmediato de alertas críticas

El despachador de notificaciones deberá separar la cola prioritaria de alertas críticas del procesamiento ordinario, iniciando su entrega sin esperar ventanas periódicas ni lotes normales. La prioridad se aplicará a los canales configurados y disponibles para el comercio. El diseño contemplará límites técnicos, idempotencia, reintentos controlados, fallos parciales y registro de tiempos por canal. La entrega inmediata no significa garantizar recepción instantánea por redes o proveedores externos; se medirá y conservará el tiempo real de procesamiento y la respuesta del proveedor.

Esta decisión es documental y no implica implementación.


## Decisión confirmada: panel de seguridad y atención de alertas críticas

Se prevé un panel de seguridad para seguimiento de alertas críticas. La alerta seguirá pendiente de atención aunque haya sido notificada o visualizada; solo una acción explícita autorizada podrá marcarla como atendida. La autorización se validará en servidor. Los cambios de estado y observaciones se persistirán con identidad del actor y tiempo autoritativo, mediante historial auditable. La consulta del panel respetará aislamiento tenant y alcance de sucursales; la atención no borrará la alerta ni su evento original.

Esta decisión es documental y no implica implementación.

## Decisión confirmada: escalamiento automático de alertas críticas no atendidas

La arquitectura deberá incluir un proceso confiable que evalúe alertas críticas aún no atendidas y active el escalamiento al vencer el plazo configurado por comercio. La política definirá etapas, plazos y responsables/grupos; su configuración y cambios estarán auditados y versionados. El proceso deberá ser idempotente, tolerante a reintentos y concurrencia, y desacoplar el escalamiento de la entrega por cada canal. Un fallo de correo, WhatsApp o notificación interna no deberá impedir los demás intentos ni cambiar el estado de atención. El escalamiento nunca marcará la alerta como atendida: permanecerá en el panel hasta la intervención autorizada. La ejecución debe usar tiempo autoritativo del servidor. Cantidad de etapas, repetición y límites temporales quedan pendientes. Es especificación, no implementación.

## Aclaración confirmada: escalamiento reiterado por etapas hasta la atención

El escalamiento de una alerta crítica podrá recorrer varias etapas sucesivas (por ejemplo, encargado y luego administrador) según la secuencia configurada por el comercio. Cada etapa tendrá su propio plazo y responsables o grupos de destino. Mientras la alerta no haya sido atendida explícitamente por un usuario autorizado, el proceso podrá avanzar a la siguiente etapa y continuar según la política configurada. La atención detendrá los escalonamientos futuros de esa alerta, sin borrar las etapas ni los intentos ya registrados. El avance entre etapas será idempotente, seguro ante concurrencia y basado en tiempo autoritativo del servidor. Cada etapa, destinatario, intento y resultado de entrega quedará trazado; el fallo de un canal no impedirá los demás. La política deberá definir qué ocurre al alcanzar la última etapa; ese comportamiento se relevará por separado. Esta aclaración es documental y no implica DDL ni implementación.

## Decisión confirmada: reiteración en la última etapa hasta la atención

La arquitectura deberá mantener un proceso de reiteración para alertas críticas que permanezcan sin atención después de alcanzar la última etapa. El aviso se repetirá al responsable o grupo de máximo nivel con un intervalo configurable hasta que se registre atención autorizada. El planificador usará tiempo de servidor, con ejecución idempotente y segura ante concurrencia; los canales se procesarán independientemente y sus fallos no cerrarán la alerta ni detendrán indebidamente otros canales. La atención detendrá futuras reiteraciones. Es especificación, no implementación.

## Decisión confirmada: intervalos de reiteración configurables por comercio y severidad

La arquitectura deberá resolver la política de reiteración según el comercio y la severidad de cada alerta, utilizando el intervalo configurado para esa combinación. Las políticas serán versionadas y los cambios auditables; la planificación de avisos conservará la referencia a la versión aplicable para asegurar trazabilidad y comportamiento reproducible. El proceso continuará hasta la atención autorizada, con idempotencia, concurrencia segura y tiempo autoritativo del servidor. Especificación documental, no implementación.

## Decisión confirmada: resolución de destinatarios por etapa

La arquitectura de alertas deberá resolver destinatarios de forma independiente para cada etapa de escalamiento. Una etapa podrá dirigirse a usuarios concretos, roles, grupos o una combinación de estos. El servicio de resolución deberá comprobar pertenencia al comercio, vigencia de las asignaciones y alcance/permisos aplicables, y generar una instantánea trazable de los destinatarios efectivos de cada ejecución para preservar la historia aunque luego cambien usuarios, roles o grupos. La configuración y sus modificaciones serán versionadas y auditadas. Esta definición no implica que el servicio esté implementado.

## Decisión confirmada: deduplicación en la resolución de destinatarios

El componente de resolución de destinatarios consolidará las coincidencias por identidad de usuario dentro de cada ejecución de etapa. Si el mismo usuario pertenece a varios roles/grupos o además está asignado individualmente, se generará una sola entrega por canal, conservando las fuentes de inclusión para auditoría. La deduplicación será por ejecución de etapa y canal; no impedirá que el usuario reciba notificaciones correspondientes a otras etapas o alertas distintas. Los reintentos deberán reutilizar la misma identidad idempotente de entrega.

## Decisión confirmada: resolución de destinatarios de respaldo

La arquitectura permitirá configurar destinatarios principales y destinatarios de respaldo independientemente en cada etapa. Ambos conjuntos admitirán usuarios individuales, roles y grupos, y pasarán por las mismas verificaciones de tenant, vigencia, permisos y alcance. El motor deberá resolver y registrar la procedencia de los destinatarios efectivos, deduplicar por usuario y canal y preservar el resultado de cada ejecución. La condición operativa exacta que activa los respaldos se definirá por separado; no se asumirá que un fallo de entrega equivale a que no existan destinatarios principales válidos. Esta definición no implica implementación.

## Decisión confirmada: resolución parcial de destinatarios de respaldo

La arquitectura de notificaciones resolverá destinatarios por etapa sin reemplazar indiscriminadamente a todos los principales. Se notificará a los principales vigentes y habilitados; los respaldos se incorporarán para cubrir los casos en que falte un destinatario principal disponible o una asignación vigente. Esta suplencia parcial permite que principales válidos y respaldos actúen en una misma etapa.

La selección deberá ejecutarse de forma determinista, aislada por comercio y con validación de membresía, permisos y alcance de sucursales. Se conservarán versión de política, causa de activación, asignaciones y destinatarios efectivos. Los fallos de transporte/entrega se gestionan por canal mediante estados y reintentos independientes, sin convertirlos automáticamente en una sustitución de destinatario. Definición arquitectónica; no hay servicios implementados.

## Decisión confirmada: salto inmediato de etapas sin destinatarios

El motor de escalamiento comprobará la existencia de destinatarios efectivos luego de aplicar la resolución de principales y respaldos. Si el conjunto queda vacío, marcará la etapa como sin destinatarios y avanzará inmediatamente a la siguiente, sin esperar su temporizador ordinario. La transición se ejecutará con tiempo de servidor, control de concurrencia e idempotencia.

El evento conservará etapa, versión de política, resultado y motivos de la ausencia, timestamp y etapa siguiente. La alerta no se considera atendida ni cerrada. Si la última etapa carece de destinatarios efectivos, se mantiene la alerta abierta y se continúa con la política de reiteración de máximo nivel, dejando trazabilidad de la imposibilidad de notificar.

## Decisión confirmada: tratamiento arquitectónico de última etapa sin destinatarios

Cuando la resolución de la última etapa de escalamiento no encuentre destinatarios efectivos, ni principales ni de respaldo, el sistema generará una incidencia de configuración crítica visible para el propietario y los administradores autorizados del comercio. La incidencia se vinculará con la alerta crítica original, la etapa final y la versión de política que se evaluó.

La generación deberá ser idempotente, transaccional y segura ante concurrencia. Se registrarán causas, resultado de elegibilidad y tiempo de servidor. Esta incidencia no reemplaza ni cierra la alerta original: la alerta permanece abierta/no atendida y continúa la reiteración configurada para el máximo nivel, sin inventar destinatarios. La corrección posterior de la configuración deberá quedar auditada. La arquitectura deberá separar claramente la entrega de notificaciones, la atención de la alerta original y la salud/configuración de los destinatarios. Es una definición documental, no una implementación.

## Decisión confirmada: resolución automática de incidencia al restablecer destinatarios

La arquitectura deberá reevaluar la última etapa cuando cambie su configuración o cuando corresponda validar su disponibilidad. Si se confirma que existe al menos un destinatario efectivo entre principales y respaldos, se cerrará automáticamente la incidencia de configuración crítica asociada. La operación conservará la política/version evaluada, destinatarios elegibles, timestamp de servidor y origen de la corrección; si la corrección fue realizada por una persona, identificará al usuario responsable.

El proceso será idempotente y seguro ante concurrencia. El cierre de la incidencia de configuración no modificará el ciclo de vida de la alerta crítica original: esta seguirá abierta/no atendida y con su política de reiteración hasta que un usuario autorizado la atienda. La arquitectura debe mantener separados ambos estados y sus auditorías. Esta definición es documental, no una implementación.

## Decisión confirmada: detección preventiva de pérdida de destinatarios

La arquitectura deberá detectar, antes de su efectividad cuando sea posible, eventos conocidos que puedan dejar una etapa de escalamiento sin cobertura: vencimientos próximos de asignaciones, bajas/desactivaciones de usuarios, modificaciones de roles o grupos y cambios/revocaciones de permisos o alcances. Ante riesgo detectado, generará una alerta preventiva dirigida a responsables administrativos autorizados del comercio, con causa, etapa, política y fecha prevista cuando exista.

La detección preventiva no reemplaza la evaluación autoritativa de destinatarios en el momento de ejecutar el escalamiento. Si la etapa ya no tiene destinatarios efectivos, se aplicarán las reglas existentes de avance inmediato y, en la última etapa, generación de incidencia de configuración crítica y reiteración sin destinatarios inventados. El procesamiento deberá ser idempotente, auditable y aislado por tenant. Esta definición es documental, no una implementación.

## Aclaración confirmada: cierre automático de alertas preventivas

La arquitectura deberá reevaluar las condiciones que originaron una alerta preventiva cuando cambien asignaciones, usuarios, roles, grupos, permisos o alcances. Si la reevaluación confirma que el riesgo desapareció y la etapa conserva destinatarios efectivos suficientes, cerrará automáticamente la alerta preventiva. Se registrarán política/version, resultado, destinatarios efectivos, timestamp de servidor y origen/actor de la corrección.

El cierre será idempotente y seguro ante concurrencia. Si el riesgo vuelve a presentarse, el sistema deberá registrar un nuevo episodio o reapertura correlacionada, conservando el historial. El cierre preventivo no alterará el ciclo de vida de alertas críticas ni incidencias de configuración. Esta definición es documental, no una implementación.


## Validación de operaciones offline ante suspensión efectiva no recibida por el dispositivo

Si un dispositivo permanece desconectado y no recibió la notificación de suspensión, puede generar operaciones locales únicamente dentro de la ventana offline aprobada de 72 horas desde la última confirmación válida. Cuando sincronice, el backend deberá evaluar cada operación contra el historial temporal de la suscripción, sin equiparar la hora local declarada con una prueba autoritativa.

Las operaciones cuya fecha de origen validada sea anterior a la fecha/hora efectiva de suspensión podrán procesarse si superan las demás validaciones de negocio, permisos, integridad y concurrencia. Las operaciones con fecha de origen igual o posterior a la suspensión efectiva no podrán confirmarse como operaciones comerciales ordinarias; se rechazarán o enviarán a revisión autorizada si existe incertidumbre temporal o evidencia contradictoria. La fecha de recepción del servidor, la hora del dispositivo, la secuencia local, el estado de suscripción y la última confirmación emitida al dispositivo deberán conservarse para fundamentar la decisión.

La notificación recibida tardíamente no posterga la suspensión. Una vez que el dispositivo recibe el estado suspendido, bloquea la creación de nuevas operaciones. La sincronización debe ser atómica, idempotente y auditable: ninguna operación se elimina silenciosamente ni produce efectos parciales mientras su aceptación está pendiente. Este control complementa, y no amplía, el límite offline de 72 horas.


## Seguridad de identidad y aislamiento

La identidad global, las membresías, la titularidad y la recuperación se especifican en `docs/IDENTIDAD_TITULARIDAD_Y_RECUPERACION.md`. La autenticación, las sesiones, los dispositivos, el contexto transaccional de tenant y los controles RLS se detallan en `docs/SEGURIDAD_AUTENTICACION_SESIONES_RLS.md`.

La arquitectura mantiene estas capas separadas:
1. autenticación de identidad mediante proveedor externo;
2. membresía activa por comercio;
3. autorización de permisos y sucursal en backend;
4. aislamiento adicional de filas mediante PostgreSQL RLS;
5. auditoría de accesos, cambios administrativos y operaciones sensibles.

El cliente web/Android no tendrá acceso directo con credenciales privilegiadas a PostgreSQL. La API valida identidad y membresía. La GUC simple no es una barrera suficiente frente a SQL arbitrario bajo runtime. B1 (HMAC) queda sujeto a gates de comparación constante y canal lateral de pgcrypto; B2 (firma asimétrica) requiere extensión verificadora compatible y revisada; C requiere login PostgreSQL independiente por tenant, no un runtime común con membresía global. La evaluación preliminar concluye que C tenant-only no resuelve por sí sola el alcance de sucursal. Ninguna alternativa está aprobada y el mecanismo final sigue pendiente. Esta ampliación es documental y no implica servicios de autenticación o seguridad ya desplegados.


## Cierre físico relacional del plano SaaS y continuidad

La revisión [REVISION_FISICA_RELACIONAL_SUSCRIPCIONES_FACTURACION_CONTINUIDAD.md](REVISION_FISICA_RELACIONAL_SUSCRIPCIONES_FACTURACION_CONTINUIDAD.md) complementa esta arquitectura con claves compuestas, unicidad temporal de contratos/períodos, integridad de facturas/pagos/aplicaciones, eventos, avisos, grants offline, retención y restauración.

Se mantiene una frontera estricta: el plano de control de plataforma es la autoridad sobre suscripción, suspensión, cancelación y revocaciones. Una copia restaurada del tenant no puede modificar esa autoridad ni reactivar accesos. Los pagos SaaS nunca ingresan a los ledgers del comercio.

La evidencia de una operación Android offline no se considera prueba temporal absoluta por el solo hecho de estar firmada o secuenciada. Si no puede demostrarse que fue creada antes de la suspensión efectiva, debe quedar en revisión. La tolerancia offline sigue limitada a 72 horas desde la última confirmación válida del servidor.

Esta precisión es especificación de arquitectura y no implica implementación.

## Revisión física de auditoría, alertas y notificaciones

La revisión [`REVISION_FISICA_RELACIONAL_AUDITORIA_SEGURIDAD_ALERTAS_NOTIFICACIONES.md`](`REVISION_FISICA_RELACIONAL_AUDITORIA_SEGURIDAD_ALERTAS_NOTIFICACIONES.md`) cierra documentalmente las fronteras entre libro de auditoría, alertas derivadas, atención, escalamiento y entregas multicanal. Se reutiliza el motor general de notificaciones y exportaciones; los grupos no otorgan permisos. Los actores de servicio, ámbitos globales y tenant, workers y proveedores externos quedan segregados. La revisión mantiene 193 entidades y no agrega tablas.

Los contratos físicos, RLS SQL, outbox/claim, proveedores, secuencia verificable y pruebas siguen pendientes. Esta precisión es arquitectura documental, no implementación.

## Frontera física de archivos e informes

La revisión [REVISION_FISICA_RELACIONAL_ARCHIVOS_INFORMES_EXPORTACIONES.md](REVISION_FISICA_RELACIONAL_ARCHIVOS_INFORMES_EXPORTACIONES.md) establece que los metadatos `stored_files` y el objeto binario tienen controles separados: buckets privados, object keys opacas y acceso a través de un servicio que valida tenant, vínculo propietario, permisos, sucursal y vigencia. Las ejecuciones y artefactos usan `report_runs`/`report_exports`; el estado de cuenta mantiene snapshot especializado sin duplicar archivo. La paginación de informes multifuente necesita un corte consistente o manifiesto de watermarks por dominio. Los workers operan con claim/lease e idempotencia. La restauración verifica manifiestos y hashes entre base de datos y objetos.

Proveedor/región, cifrado/llaves, antimalware, RPO/RTO y políticas de URL firmada siguen pendientes. Esta frontera es especificación documental, no almacenamiento ni servicio implementado.


## Contrato físico de sincronización y consistencia offline

El contrato detallado de las entidades existentes `business_device_registrations`, `device_sync_cursors`, `sync_operations` y `sync_conflicts` se encuentra en [DICCIONARIO_FISICO_SINCRONIZACION_OFFLINE_COLAS.md](DICCIONARIO_FISICO_SINCRONIZACION_OFFLINE_COLAS.md), junto con la revisión [REVISION_FISICA_RELACIONAL_SINCRONIZACION_OFFLINE_COLAS.md](REVISION_FISICA_RELACIONAL_SINCRONIZACION_OFFLINE_COLAS.md).

La sincronización distingue:
- **Pull:** deltas/snapshots del servidor mediante cursor opaco por stream y dispositivo.
- **ACK:** confirmación de que Android aplicó localmente un lote; el cursor no avanza antes de ese ACK.
- **Push:** comandos outbox versionados, con UUID local, secuencia por dispositivo, hash canónico y clave idempotente.
- **Resultado:** respuesta terminal persistida por el servidor, repetible ante timeout/reintento.
- **Conflicto:** incidencia explícita, nunca resolución silenciosa ni “última escritura gana” para ledgers.

La idempotencia queda acotada por tenant + registro de dispositivo + clave; la misma clave con payload distinto es conflicto de protocolo. Los efectos comerciales y la respuesta idempotente se confirman en la misma transacción. Los comandos dependientes respetan su orden; no se supone un orden global entre dispositivos. Cada comando valida en servidor identidad, membresía, permisos, sucursal, dispositivo, suscripción, ventana offline y reglas del dominio.

La recuperación de cursor inválido requiere snapshot completo sin borrar la outbox. Los workers reclaman trabajo mediante lease y mantienen idempotencia de dominio. Los comandos dudosos por revocación o suspensión quedan en revisión, sin efectos parciales. La primera versión offline no se amplía: compras, transferencias, ajustes, canjes, reservas, entregas y producción continúan fuera de alcance.

El documento es especificación física; no implica API, cola, worker, SQLite cifrada, DDL ni sincronización implementados.


## Aislamiento RLS por membresía y sucursal — evaluación pendiente

El análisis de las 202 entidades determinó que un login PostgreSQL compartido por comercio+sucursal no distingue a dos usuarios con permisos diferentes. La alternativa C1b a evaluar representa un principal fijo por `(business_id, membership_id, branch_id)`, identificado por `session_user` y asociado a un mapeo protegido. Las filas T siguen siendo compartidas a nivel comercio, pero requieren autorización por membresía; las filas B y los históricos branch-origin quedan restringidos a la sucursal del principal. Las operaciones cruzadas usan coordinación acotada de ambos extremos, no un login runtime global.

C1b no está aprobada ni implementada. Su viabilidad depende de que el proveedor/pooler preserve la identidad PostgreSQL por principal, soporte cardinalidad de logins y permita revocación efectiva de sesiones. Debe compararse con B2 y probarse en fixture aislada. La comparación inicial detectó 26 diferencias de clasificación, ya conciliadas semánticamente: 202/202 etiquetas coincidentes y cero diferencias documentales restantes. Aún deben validarse las columnas/relaciones físicas y las policies mediante pruebas. No se crean roles, policies ni extensiones en esta etapa; M06 continúa bloqueado.


La especificación lógica de autorización DB por membresía (roles vigentes, permisos por acción, columnas sensibles, revocación y SECURITY DEFINER) está en `ESPECIFICACION_AUTORIZACION_DB_C1B_MEMBRESIA_SUCURSAL_PRE_DDL_2026-12-21.md`. No se agregó todavía una entidad de principals ni se eligió el mecanismo de credenciales. La decisión queda condicionada al proveedor/pooler y a pruebas de sesión abierta, pooling y SQL arbitrario.


## Aclaración operativa C1b: identidad y pooling

La evaluación `docs/EVALUACION_OPERATIVA_C1B_POOLING_REVOCACION_CONTAMINACION_2026-12-21.md` establece que la identidad DB por membresía+sucursal solo es válida si PostgreSQL recibe un login backend individual y conserva session_user. Pooling de transacción no se aprueba genéricamente: se acepta como hipótesis únicamente si el pooler separa backends por principal y supera pruebas anti-contaminación y revocación. Un usuario backend compartido es incompatible con C1b. El cierre de sesiones abiertas, capacidad y rotación son gates previos. No se eligió proveedor ni pooler, no se fijó SLA y no se ejecutó PostgreSQL. La alternativa C1b sigue condicionada y M06 continúa bloqueado.

## Criterios de selección de proveedor PostgreSQL para C1b

La matriz `docs/MATRIZ_REQUISITOS_PROVEEDORES_POSTGRESQL_POOLING_C1B_2026-12-21.md` establece los gates eliminatorios de proveedor/pooler y la evidencia que debe exigirse antes de cualquier selección. No se elige plataforma por disponibilidad comercial o etiqueta de pooling: debe probarse identidad backend individual, aislamiento de pools, revocación, RLS, límites, backups y portabilidad. Neon, Supabase, AWS RDS Proxy y Google Cloud SQL son referencias preliminares, no decisiones arquitectónicas. C1b y B2 siguen no aprobados; M06 continúa bloqueado.