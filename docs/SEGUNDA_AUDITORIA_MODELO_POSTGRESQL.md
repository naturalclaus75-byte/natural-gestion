# Segunda auditoría cruzada — modelo PostgreSQL NaturalGestion

> **Nota de vigencia:** esta segunda auditoría es un registro histórico de la revisión anterior. Fue complementada y supersedida en los hallazgos de coherencia por la [Auditoría cruzada integral del modelo PostgreSQL](AUDITORIA_CRUZADA_INTEGRAL_MODELO_POSTGRESQL.md), que contiene el estado actual y las correcciones posteriores. No utilizar este documento aislado como dictamen vigente.


**Estado:** revisión documental de la iteración posterior a `AUDITORIA_CRUZADA_MODELO_POSTGRESQL.md`.  
**Resultado:** avance importante; todavía no se autoriza generar ni desplegar DDL definitivo.  
**Alcance revisado:** modelo de datos, arquitectura, reglas operativas, relevamiento comercial, importaciones/informes/catálogo/backups y matriz maestra de entidades.

## 1. Cambios realizados en esta iteración

1. Creada `MATRIZ_ENTIDADES_POSTGRESQL.md` con entidades agrupadas por dominio, ámbito global/comercio/sucursal, claves y unicidades principales, relaciones, restricciones de negocio, borrado/retención e invariantes.
2. Corregida la autorización: se explicitó la asignación de roles a membresías mediante `membership_roles`, y la relación `membership_branch_scopes` / `membership_branches` con FK compuestas del mismo tenant.
3. Reconciliado el modelo financiero: anticipos y saldos a favor de clientes/proveedores forman parte del alcance funcional online mediante ledgers, documentos, pagos y aplicaciones; no se habilita por ello su operatoria offline en v1.
4. Alineada la arquitectura con la política aprobada de suscripción offline: máximo de 72 horas desde la última confirmación válida; operaciones ya encoladas se conservan y validan, sin confiar en el reloj local.
5. Alineado el flujo de catálogo: pedido separado de venta, estados e historial, retiro/envío, reserva opcional al aceptar, vencimiento predeterminado de 48 horas configurable, atención parcial con aceptación del cliente y una venta idempotente por entrega.
6. Alineado el documento de backups: mínimo aprobado de backups diarios, PITR 7 días, retención diaria 30 días y restauración selectiva por comercio; RPO/RTO objetivo e infraestructura permanecen abiertos.
7. Incorporadas las reglas recientemente confirmadas de costeo de stock negativo y valuación de transferencias entre sucursales en los tres documentos principales.

## 2. Estado de los hallazgos anteriores

| Hallazgo anterior | Estado documental | Observación |
|---|---|---|
| C1 — roles y alcance de sucursal | Corregido conceptualmente | Se definieron asignación de roles y relaciones de alcance; falta materializar y probar constraints/RLS |
| C2 — matriz exhaustiva de entidades | Avanzado | Nueva matriz maestra; requiere convertir relaciones descriptivas en diccionario físico y DDL |
| C3 — reservas y tránsito | Avanzado | Entidades de reservas, eventos, despacho, recepción, tránsito y diferencias identificadas |
| C4 — exclusividad de caja | Especificado | Índice único parcial recomendado y flujo offline descrito; falta prueba concurrente real |
| A1 — costos e historial | Avanzado | Política, estado, eventos, stock negativo, transferencias y cargos identificados; falta formalizar ecuaciones y asientos |
| A2/A3 — cuentas por cobrar/pagar y gastos | Avanzado | Entidades de documentos, pagos, componentes, aplicaciones, ledgers y asignaciones identificadas |
| A4 — medios y liquidaciones | Avanzado | Medios, habilitación por sucursal, fondos, liquidaciones y ajustes identificados |
| A5 — Club FEFO y reversión | Avanzado | Lotes, ledger y asignación de consumos a lotes identificados; falta especificación de constraints y pruebas de concurrencia |
| A6 — pedidos y entregas | Avanzado | Pedido, historial, propuesta parcial, reservas, entregas y relación única entrega-venta identificados |
| A7 — importaciones, informes y archivos | Avanzado | Ejecuciones, filas, archivos, exportaciones y notificaciones identificados |
| A8 — dispositivos y conflictos | Avanzado | Dispositivos, cursores, operaciones, conflictos y resultados identificados |
| M1 — herencia de configuración | Parcial | La matriz separa configuración de comercio y excepción de sucursal; falta catálogo cerrado de parámetros y alcance |
| M2 — moneda, precisión, impuestos y redondeo | Parcialmente resuelto | Moneda funcional, precisión base y regla de redondeo confirmadas; impuestos, requisitos fiscales, descuentos y conciliación siguen pendientes |
| M3 — precios y snapshots | Avanzado | Vigencias, excepciones por sucursal y snapshots identificados; falta constraint exacto para no solapamiento |
| M4 — suscripción y ciclo de vida | Parcial | Reglas de gracia, suspensión, 72 horas offline y cancelación descritas; faltan detalles de pagos/proveedor y retención |
| M5 — backups y restauración | Parcial | Mínimos aprobados corregidos; RPO/RTO, proveedor, región y consistencia de objetos pendientes |
| M6 — índices e invariantes | Avanzado | Se enumeran mecanismos recomendados; faltan DDL y pruebas de concurrencia |

## 3. Riesgos e inconsistencias que siguen abiertos

### 3.1 Integridad multiempresa y autorización
La matriz enumera FK compuestas, pero el modelo físico debe revisar entidad por entidad que ninguna FK comercial pueda omitir `business_id`. Deben definirse las políticas RLS concretas, cómo se establece el contexto tenant por transacción y cómo se prueba el aislamiento con roles de aplicación reales. También debe definirse el modelo exacto de rol propietario y recuperación administrativa.

### 3.2 Finanzas y contabilidad
Se debe acordar un diccionario de documentos y asientos para evitar duplicar pasivos/egresos al imputar gastos a costo de inventario. Debe formalizarse el tratamiento de notas de crédito, reintegros, devoluciones, fondos en tránsito, comisiones, retenciones y liquidaciones. La matriz es un inventario de entidades, no sustituye el modelo contable ni fiscal.

### 3.3 Costos e inventario
Antes del DDL deben formalizarse:
- Fórmula de promedio ponderado móvil y precisión/redondeo.
- Tratamiento de devoluciones de clientes/proveedores y mercadería dañada.
- Cómo se vinculan ajustes por regularización del stock negativo con las salidas que originaron el faltante.
- Cómo se incorpora flete/costos adicionales en compras y transferencias sin duplicar gasto.
- Orden de eventos concurrentes de inventario y reconstrucción/reconciliación de proyecciones.

### 3.4 Moneda, impuestos y comprobantes
**Moneda funcional resuelta:** cada comercio configura una moneda funcional principal; ARS es el valor predeterminado para Argentina. En v1 ventas, compras, caja y cuentas corrientes operan en esa moneda; los documentos conservan código e importes originales. No se habilitan operaciones multimoneda, conversiones ni diferencias de cambio en v1. Cambiar moneda exige procedimiento autorizado y auditado, sin reexpresión automática de históricos.

La precisión base y el redondeo comercial ya están confirmados: para ARS se redondean precios unitarios, importes de renglón y totales al múltiplo de $0,50 más cercano, con empates hacia arriba; para otras monedas se usa su escala monetaria habitual, también con empates hacia arriba. Siguen pendientes el tratamiento de descuentos e impuestos, los ajustes y tolerancias de conciliación y el alcance de comprobantes fiscales por jurisdicción. No debe inferirse cumplimiento fiscal argentino hasta definir requisitos y revisar normativa aplicable.

### 3.5 Pedidos, precios y logística
Se acordó reserva de 48 horas por defecto y entrega parcial, pero aún falta precisar asignación del costo de envío entre varias entregas, qué snapshot de precio prevalece si hay cambio antes de aceptar una propuesta parcial, y reglas de cancelación/modificación cuando ya hubo entregas. Los documentos históricos no se reescriben.

### 3.6 Operación offline y caja
Las políticas funcionales están documentadas, pero falta especificar el protocolo exacto de sincronización, secuencia, idempotencia, respuesta almacenada, política por dominio y resolución manual. Debe probarse la caja cerrada por otro dispositivo mientras existe una cola local, y las ventas concurrentes offline con bloqueo de stock.

### 3.7 Infraestructura y SaaS
Proveedor de autenticación, backend/API, pagos de suscripción, almacenamiento, región, cifrado, rotación de claves, RPO/RTO objetivo, monitoreo y recuperación de archivos continúan pendientes.

## 4. Matriz de invariantes a convertir en pruebas

Antes de aprobar el esquema, cada invariante debe tener una prueba positiva y una negativa, incluyendo concurrencia cuando corresponda:

1. Una membresía no puede operar en sucursales fuera de su alcance.
2. Ninguna referencia de comercio/sucursal puede apuntar a otro tenant.
3. No pueden existir dos sesiones abiertas para la misma caja.
4. Una clave idempotente no produce dos ventas, cobros, movimientos ni recepciones.
5. Una entrega no puede originar más de una venta.
6. Recepciones, entregas y devoluciones acumuladas no superan cantidades autorizadas.
7. Reservas concurrentes no superan stock disponible cuando rige el bloqueo.
8. Dos cobros o créditos concurrentes no pueden aplicar más que el saldo.
9. El consumo FEFO de puntos no puede sobregirar lotes ni duplicar débitos.
10. La regularización de stock negativo no modifica snapshots de ventas históricas.
11. El despacho/recepción de transferencias concilia cantidad enviada, recibida, pendiente y diferencia.
12. Los gastos imputados al costo no duplican el pasivo ni el egreso original.
13. RLS bloquea consultas y escrituras cruzadas incluso manipulando IDs enviados por el cliente.
14. La restauración de un tenant no afecta filas ni objetos de otros comercios.

## 5. Plan inmediato

1. Definir precisión de cantidades e importes, redondeos, impuestos y requisitos fiscales por jurisdicción (la moneda funcional ya fue confirmada).
2. Formalizar el diccionario financiero y las fórmulas de costo/inventario.
3. Completar un diccionario físico por tabla con columnas, tipos, PK, FK, UNIQUE, CHECK, índices, RLS y retención.
4. Revisar la matriz contra cada sección de los relevamientos y eliminar toda duplicación/ambigüedad restante.
5. Diseñar DDL en rama de desarrollo, nunca en producción.
6. Ejecutar pruebas automatizadas multiempresa, multisucursal, concurrencia, idempotencia, offline y restauración.
7. Solo después de aprobar pruebas, planificar migraciones y despliegue.

## 6. Conclusión

La especificación documental está más completa y los hallazgos críticos anteriores tienen una respuesta de diseño. Sin embargo, el modelo aún no está listo para considerarse un esquema PostgreSQL definitivo: faltan decisiones monetarias/fiscales, formalización financiera y de costos, diccionario físico completo, políticas RLS concretas y pruebas.

**No se creó DDL, no se creó una base PostgreSQL y no se modificó Natural Claus.** NaturalGestion continúa en etapa de especificación y validación.

## 7. Decisión confirmada: precisión numérica y monetaria

Se aprobó una política base para cantidades, precios, costos e importes:

- Cantidades con precisión definida por unidad de medida; referencia inicial de hasta 3 decimales para peso y volumen, con mayor precisión interna admitida cuando corresponda.
- Precios y costos unitarios con hasta 4 decimales internos como referencia inicial, sin truncamiento y ampliables cuando el dominio lo requiera.
- Importes monetarios redondeados a la escala de la moneda funcional del comercio; no asumir dos decimales universales.
- Cálculos intermedios con precisión suficiente, evitando redondeos prematuros.
- Snapshots documentales que preservan valores y moneda efectivamente aplicados.

### Impacto en hallazgos

El hallazgo M2 queda **parcialmente resuelto**: moneda funcional, precisión base y regla de redondeo comercial confirmadas. Para ARS, precios unitarios, importes de renglón y totales se redondean al múltiplo de $0,50 más cercano, con empates hacia arriba; las demás monedas usan su escala habitual, con empates hacia arriba. Permanecen abiertos el tratamiento de descuentos e impuestos, los ajustes y tolerancias de conciliación y los requisitos fiscales por jurisdicción. Los tipos y escalas SQL definitivos se establecerán en el diccionario físico.

### Próximas verificaciones

1. Formalizar el tratamiento de descuentos e impuestos y los ajustes de conciliación de renglones/cabecera.
2. Crear casos de prueba compartidos para Android y servidor que verifiquen el redondeo de precios unitarios, renglones y totales en ARS a múltiplos de $0,50, empates hacia arriba y escalas habituales de otras monedas.
3. Incluir cantidades fraccionarias, precios unitarios de alta precisión, descuentos, impuestos y operaciones offline en las pruebas.
4. Actualizar el diccionario físico y las restricciones antes de generar DDL.

La decisión es documental: no implica que existan tablas, migraciones ni lógica implementada.

## 8. Decisión confirmada: descuentos e impuestos

Se confirma el criterio común para documentos de venta y compra:

1. El descuento específico se aplica al renglón correspondiente.
2. El descuento general se distribuye proporcionalmente entre renglones según sus importes previos al descuento.
3. La base imponible se calcula después de los descuentos.
4. Los impuestos se calculan por renglón según categoría fiscal y tasa/condición aplicable.
5. Se aplica el redondeo comercial aprobado: ARS a múltiplos de $0,50 para precios unitarios, renglones y totales, con empates hacia arriba; otras monedas según su escala habitual, también con empates hacia arriba.
6. Los documentos conservan snapshots de importes originales, descuentos y distribución, bases imponibles, categorías/tasas/condiciones, impuestos y totales. No se recalculan por cambios posteriores.

Las reglas fiscales deben ser configurables y versionadas por jurisdicción y condición fiscal. No se presumen tasas ni cumplimiento fiscal argentino hasta completar el relevamiento normativo y de comprobantes. El modelo debe permitir ajustes de conciliación explícitos y auditables.

### Impacto en hallazgo M2

El tratamiento funcional de descuentos e impuestos queda definido. M2 continúa **parcialmente resuelto** porque siguen pendientes los requisitos fiscales por jurisdicción, comprobantes, tasas/exenciones concretas y tolerancias de conciliación. También debe formalizarse el algoritmo de distribución de residuos de redondeo del descuento general para que servidor y Android produzcan resultados idénticos.

### Próximas verificaciones

1. Definir un método determinista para asignar centavos/residuos del descuento general proporcional entre renglones, sin perder igualdad entre suma de asignaciones y descuento de cabecera.
2. Preparar casos de prueba compartidos para descuentos por renglón, descuento general, bases imponibles, múltiples impuestos, exenciones y redondeo.
3. Completar relevamiento fiscal y de comprobantes para las jurisdicciones objetivo.
4. Incorporar tablas, claves, snapshots, restricciones y RLS al diccionario físico antes de generar DDL.

La decisión es documental; no implica que exista lógica implementada, DDL ni base de datos.

## 9. Decisión confirmada: distribución de residuos del descuento general

Se confirma el método de mayores restos para distribuir el descuento general proporcional entre renglones:

1. Calcular las cuotas proporcionales exactas en unidades de la escala mínima de redondeo de la moneda.
2. Asignar inicialmente la parte entera de cada cuota.
3. Distribuir las unidades residuales a los renglones con mayores restos fraccionarios.
4. Resolver empates por el orden original de los renglones.
5. Verificar que la suma de asignaciones coincida exactamente con el descuento general de cabecera.

El método debe ser determinista e idéntico en servidor y Android. El snapshot conserva la asignación efectiva por renglón y el orden de desempate. Se deberá crear una batería común de pruebas, incluyendo empates, descuentos pequeños, importes iguales y monedas con distintas escalas.

### Impacto en hallazgo M2

La distribución de residuos del descuento general queda definida funcionalmente. M2 sigue parcialmente resuelto por los requisitos fiscales y de comprobantes aún pendientes, además de las tolerancias y reglas de conciliación que deban validarse. No se habilita todavía el DDL definitivo.

La decisión es documental; no implica lógica implementada ni base de datos creada.

## 10. Decisión confirmada: documentos internos, sin emisión fiscal en v1

Se confirma que la primera versión de NaturalGestion emitirá únicamente documentos internos de gestión. Quedan fuera de v1 la facturación electrónica, los comprobantes fiscales autorizados y la integración con ARCA. Los documentos deben identificarse claramente como internos/no fiscales y no presentarse como facturas válidas.

Los descuentos, bases e impuestos definidos anteriormente podrán conservarse para control administrativo/comercial cuando corresponda, pero no implican liquidación tributaria ni cumplimiento fiscal. Una futura etapa fiscal requerirá relevamiento normativo, diseño específico, integración y pruebas.

### Impacto en hallazgos fiscales

El alcance de producto para v1 queda definido; no queda resuelto el cumplimiento fiscal de una futura integración. La auditoría deberá mantener ese trabajo como fuera de alcance actual y requisito previo a cualquier módulo fiscal posterior.

## 11. Decisión confirmada: catálogo y habilitación de medios de pago

Se confirma que cada comercio administra un catálogo común de medios de pago y puede habilitar o deshabilitar cada medio por sucursal. El catálogo inicial incluye efectivo, transferencia bancaria, tarjeta de débito, tarjeta de crédito, billeteras virtuales y medios personalizados por el comercio.

El modelo debe distinguir definición del medio, habilitación por sucursal, aplicación del pago, movimiento de caja y eventual liquidación/acreditación/conciliación. Las operaciones históricas conservan el medio utilizado aunque cambie la configuración. Un pago registrado no equivale necesariamente a fondos acreditados: tarjetas y billeteras pueden requerir liquidación, comisiones, retenciones y conciliación separadas.

### Impacto en la matriz financiera

La regla funcional queda confirmada. Antes del DDL deben detallarse las relaciones entre pagos, cajas, cuentas financieras, liquidaciones, comisiones, retenciones, devoluciones y conciliaciones, con sus invariantes y pruebas de consistencia. Esta decisión no implica implementación ni integración con proveedores de pago.


## 12. Decisión confirmada: pagos múltiples, cobros parciales y anticipos

Se confirma que una venta podrá recibir uno o varios pagos y combinar medios diferentes. Se admiten cobros parciales, anticipos previos o no aplicados y saldos pendientes. El diseño separará el pago recibido de su aplicación a una venta: un pago puede distribuirse entre varias ventas y una venta puede cancelarse con varias aplicaciones. Los importes no aplicados se conservan como crédito/anticipo del cliente; el excedente no se absorbe de forma implícita. El saldo pendiente y el estado de cancelación se derivan de los documentos y aplicaciones vigentes.

### Impacto en el modelo y controles pendientes

La decisión funcional queda confirmada y debe reflejarse en pagos, aplicaciones, cuentas de crédito de clientes y saldos de cuentas por cobrar. Antes del DDL deben definirse las FK/UNIQUE/CHECK, el aislamiento transaccional y las pruebas para impedir sobreaplicaciones, dobles cobros por reintento, aplicación concurrente del mismo anticipo, y reversiones duplicadas. También debe comprobarse la separación entre cobro, movimiento de caja y liquidación/acreditación del medio de pago.

La decisión es documental; no implica tablas, DDL ni lógica implementada.



## 13. Decisión confirmada: anticipos y saldos a favor aplicables únicamente a futuras compras
## Regla confirmada: reversión de puntos por devoluciones de ventas

Las devoluciones parciales o totales deben revertir proporcionalmente los puntos vinculados a los renglones/importes devueltos. Se recuperan primero los puntos disponibles de los lotes originales; si parte ya fue consumida, el faltante se registra como saldo negativo/deuda de puntos del socio y no bloquea la devolución. Las acreditaciones futuras cancelan primero esa deuda y solo el excedente se acredita en un nuevo lote. Los lotes vencidos no se reactivan. Antes del DDL deberán definirse y probarse la asignación de puntos a renglones/devoluciones parciales, la concurrencia entre canjes y devoluciones, la idempotencia y la trazabilidad de cada reversión.



Se confirma que los anticipos y saldos a favor de clientes no serán reembolsables ni transferibles. Solo podrán utilizarse para futuras compras del mismo cliente dentro del mismo comercio. No se generará una salida de caja ni un movimiento financiero de devolución para cancelar ese crédito. El saldo no aplicado permanecerá en la cuenta corriente y se reducirá mediante aplicaciones válidas a documentos de compra/venta posteriores.

### Impacto en el modelo y auditoría

La regla debe reflejarse en las restricciones del dominio de aplicaciones de crédito: cliente y comercio de origen y destino deben coincidir; la aplicación no puede superar el saldo disponible; debe ser transaccional e idempotente. Se preservan el pago original y el historial de aplicaciones. Las pruebas deberán verificar que no se pueda transferir crédito entre clientes, reembolsarlo en efectivo ni sobregirar el saldo, incluso con solicitudes concurrentes.

La decisión es documental; no implica DDL, tablas implementadas ni lógica desplegada.



## 14. Aclaración confirmada: aplicación del crédito hasta el importe de la compra

Se aclara la regla de utilización de anticipos y saldos a favor: al pagar una compra con crédito disponible, el sistema aplica automáticamente el menor importe entre el saldo de crédito y el importe pendiente de esa compra. Si el crédito supera el total de la compra, esta queda cubierta y el remanente permanece en la cuenta corriente del cliente para futuras compras. Por lo tanto, no es obligatorio consumir el crédito completo en una sola operación. Se mantiene la prohibición de reembolso y transferencia entre clientes.

### Impacto en el modelo y pruebas

La aplicación debe ejecutarse en una transacción atómica y ser idempotente. Debe impedir tanto la sobreaplicación del crédito disponible como la aplicación por encima del saldo pendiente de la compra. El remanente debe coincidir con el crédito original menos todas las aplicaciones y reversiones válidas. Las pruebas incluirán crédito mayor, igual y menor que el importe de compra, compras sucesivas, concurrencia y reintentos.

La decisión es documental; no implica DDL ni lógica implementada.



## 15. Decisión confirmada: crédito y múltiples medios de pago en una misma compra

Se confirma que una misma compra podrá cancelarse combinando saldo a favor del cliente con uno o varios pagos nuevos, y que esos pagos podrán utilizar distintos medios habilitados en la sucursal. Por ejemplo, el crédito puede cubrir una parte y el resto dividirse entre efectivo, transferencia, tarjeta o billetera virtual.

La aplicación del crédito se limita al importe pendiente de la compra. La suma de crédito aplicado y pagos imputados no puede superar ese importe. Cada componente conserva su registro, medio de pago histórico, importe, fecha, sucursal, usuario y referencias. El crédito sobrante permanece en la cuenta corriente, según las reglas ya aprobadas.

### Impacto en el modelo y pruebas

El documento de compra debe poder recibir múltiples aplicaciones y múltiples pagos. Deben mantenerse separados el ledger de crédito del cliente, las aplicaciones de crédito, los pagos recibidos, los movimientos de caja y las liquidaciones/acreditaciones de medios electrónicos. La confirmación de la operación debe ser atómica e idempotente. Las pruebas deben cubrir combinaciones de crédito + efectivo + transferencia + tarjeta, pagos parciales, crédito excedente, concurrencia y reintentos.

La decisión es documental; no implica DDL ni lógica implementada.



## 16. Decisión confirmada: ventas a cuenta corriente sin pago inicial

Se confirma que NaturalGestion permitirá entregar una compra sin recibir dinero al momento de la venta. El importe total o parcial no pagado quedará como saldo pendiente en la cuenta corriente del cliente. Los cobros posteriores podrán realizarse en forma parcial o total, combinando uno o varios medios de pago y aplicaciones de crédito disponibles según las reglas aprobadas.

### Impacto en el modelo y controles pendientes

Debe mantenerse la separación entre documento de venta, cuenta por cobrar, pagos recibidos, aplicaciones, crédito del cliente y movimientos de caja/liquidaciones. Una venta sin pago inicial no genera movimiento de caja. El saldo pendiente se calcula a partir del total exigible menos pagos y créditos válidamente aplicados, considerando anulaciones y reversiones.

Quedan por definir límites de crédito por cliente, autorizaciones, permisos, vencimientos, alertas de mora y tratamiento de clientes sin identificación. Las pruebas deberán cubrir venta sin pago inicial, pagos parciales posteriores, pagos mixtos, saldo cero, anulaciones y concurrencia.

La decisión es documental; no implica DDL ni lógica implementada.


## 17. Decisión confirmada: límite de crédito por cliente y bloqueo con excepción autorizada

Cada comercio podrá establecer un límite de deuda por cliente, compartido entre todas sus sucursales. Para evaluar una nueva venta a crédito se considera la exposición consolidada del cliente en ese comercio: deuda pendiente vigente más el importe que quedaría financiado por la nueva venta, menos pagos y créditos válidamente aplicados.

Cuando la operación alcance o supere el límite, el sistema bloqueará la venta a crédito para usuarios sin permiso especial. Un usuario con autorización específica podrá aprobar una excepción puntual. La excepción no cambia el límite ni habilita automáticamente operaciones posteriores. Debe quedar vinculada a la venta y registrar autorizador, motivo, fecha/hora del servidor, comercio, sucursal, límite vigente, deuda previa e importe/exposición resultante.

### Impacto en el modelo y controles

El modelo debe representar el límite por cliente y comercio, el permiso para autorizar excepciones y el evento de autorización vinculado a la venta. La exposición se calcula a nivel comercio, no por sucursal, para evitar que el cliente eluda el límite operando en otra sede. La comprobación del límite, la autorización (si corresponde) y la confirmación de la venta deben ser atómicas o usar un mecanismo de serialización equivalente para evitar que ventas concurrentes desde sucursales diferentes excedan el límite sin control.

La validación definitiva corresponde al servidor. Una operación offline no puede presumir ni conceder una excepción central; si requiere superar el límite, queda sin confirmar hasta obtener autorización online. Deben agregarse pruebas de límite justo por debajo, exactamente en el límite, por encima, excepción autorizada/no autorizada, revocación de permiso y concurrencia entre sucursales. La decisión es documental: no implica DDL, tablas implementadas ni lógica desplegada.


## 18. Aclaración confirmada: límite general predeterminado y límite particular por cliente

Cada comercio podrá definir un límite de crédito general predeterminado para sus clientes y, cuando lo necesite, establecer un límite particular para un cliente determinado. El límite particular reemplaza al general para ese cliente; si no existe, se aplica el límite general. Los cambios al límite general solo afectan a clientes que lo heredan y nunca sobrescriben límites particulares. La interfaz debe identificar el origen del límite efectivo y el modelo conservará historial de cambios y vigencias.

### Impacto en el modelo y controles

El límite general se configura en el ámbito del comercio y los límites particulares se vinculan al cliente dentro de ese mismo comercio. La resolución del límite efectivo debe ser determinista y utilizarse en todas las sucursales. Se mantienen el bloqueo al alcanzar o superar el límite y la excepción puntual autorizada, con registro auditable. Deben probarse herencia, sobrescritura, modificación del valor general, retiro de un límite particular para volver a heredar y concurrencia entre sucursales. Esta aclaración es documental y no implica DDL ni implementación.
\n\n## Nueva decisión confirmada: vencimientos y bloqueo por deuda vencida\n\nSe incorpora un plazo general de vencimiento por comercio y la posibilidad de sobrescribirlo por cliente. El plazo particular vigente prevalece; si no existe, se hereda el general. La interfaz debe identificar el origen y el modelo conservar historial y vigencias. Cada saldo financiado guardará el plazo aplicado y su fecha de vencimiento como snapshot; cambios posteriores no alteran vencimientos históricos.\n\nLa deuda vencida de un cliente, consolidada entre todas las sucursales del comercio, bloqueará nuevas ventas a crédito. Las ventas de contado no se bloquean por esta regla. Un usuario con permiso especial podrá autorizar una excepción única, vinculada a la venta y auditada con autorizador, fecha/hora del servidor, motivo, sucursal y deuda vencida evaluada. La excepción no elimina la mora ni cambia las condiciones generales. La evaluación y confirmación serán transaccionales y seguras ante concurrencia; no se admiten excepciones offline sin validación central.\n\n### Impacto pendiente de formalización física\n\nEl diccionario físico deberá definir entidades y restricciones para políticas de vencimiento, snapshots de vencimiento por saldo, cálculo de deuda vencida, permisos y eventos de excepción. Las pruebas deberán cubrir herencia/sobrescritura de plazos, cambios sin recálculo histórico, vencimientos en límites de fecha, mora compartida entre sucursales, autorización puntual, concurrencia y comportamiento offline. Esta decisión amplía la especificación; no implica que existan DDL ni lógica implementada.\n\n\n## Aclaración confirmada: período de gracia heredado o personalizado\n\nCada comercio tendrá un período de gracia general y podrá establecer uno particular por cliente. El particular vigente prevalece; si no existe, se aplica el general. La interfaz identificará el origen del valor y se conservará historial y vigencias. El período de gracia solo difiere el momento en que una deuda se considera vencida a efectos del bloqueo de nuevas ventas a crédito; nunca reescribe la fecha de vencimiento original del documento/saldo.\n\n### Pendiente de precisión\n\nEl modelo físico y las reglas de cálculo deberán definir unidad y límites del período, significado de cero, cómputo de días (corridos o hábiles), zona horaria y el instante exacto en que se activa el bloqueo.\n\n\n## Aclaración confirmada: días corridos\n\nEl período de gracia se contará en días corridos, incluyendo sábados, domingos y feriados. La fecha de vencimiento original se conserva y el período solo determina el momento en que se considera vencida la deuda para bloquear nuevas ventas a crédito.\n\nLas pruebas del modelo deberán verificar el cómputo en cambios de mes y año, fines de semana, feriados (que no alteran el conteo), límites de día y zona horaria del comercio.\n\n\n## Aclaración confirmada: inicio efectivo del bloqueo\n\nEl último día del período de gracia se incluye completo. La deuda se considera vencida al finalizar ese día y el bloqueo de nuevas ventas a crédito comienza a partir del día calendario siguiente, utilizando la zona horaria configurada para el comercio y el tiempo autoritativo del servidor.\n\nLas pruebas deberán comprobar operaciones durante el último día de gracia y desde el primer instante del día siguiente, incluidos cambios de mes/año y diferencias entre reloj del dispositivo y servidor.\n\n\n## Decisión confirmada: informe de clientes con deuda vencida\n\nSe requiere un informe específico que muestre como mínimo cliente, importe vencido, días de atraso y sucursal de origen de cada deuda. Debe permitir ver el detalle por origen y el total consolidado por cliente en todo el comercio. El acceso a datos respetará el alcance de sucursales de cada usuario; el total consolidado solo estará disponible cuando su permiso incluya ese alcance. Los días de atraso se calcularán desde el inicio efectivo de la mora, posterior al período de gracia, con fecha y zona horaria del servidor.\n\n### Verificaciones pendientes del diseño físico\n\nLas pruebas deberán comprobar saldos parciales y pagos aplicados, múltiples sucursales, consolidación sin duplicaciones, días de atraso en límites de fecha y permisos de consulta. El informe deberá reflejar el saldo pendiente real, no el importe original cuando existan pagos o aplicaciones parciales.\n\n\n## Decisión confirmada: estado de cuenta individual del cliente\n\nEl sistema permitirá generar estados de cuenta individuales para imprimir y enviar. Deben mostrar cronológicamente compras/ventas financiadas, pagos/cobranzas, aplicaciones de pagos y créditos, fechas de operación y vencimiento, importes originales, importes aplicados y saldos pendientes. Distinguirán saldos vigentes y vencidos, mostrarán días de atraso y sucursal de origen, y permitirán vista consolidada del comercio o detalle por sucursal según permisos. La generación deberá ser trazable, con usuario y fecha/hora de emisión y referencia de los datos presentados. Los canales concretos de envío quedan pendientes.\n\n### Pruebas pendientes\n\nVerificar pagos parciales, pagos no aplicados, créditos del cliente, operaciones en varias sucursales, orden cronológico, saldos a una fecha de corte, cálculo de mora, permisos y consistencia entre el informe de deuda vencida y el estado de cuenta.\n\n\n## Aclaración confirmada: estado de cuenta con rango seleccionable\n\nEl estado de cuenta permitirá seleccionar fecha inicial y final. Debe mostrar saldo inicial acumulado anterior al período, movimientos contabilizados dentro del rango y saldo final. Se podrá consultar por sucursal o consolidado según permisos. La inclusión se determinará por fecha de contabilización, preservando las fechas originales y demás snapshots de cada operación.\n\n### Pruebas adicionales\n\nValidar rangos inclusivos, saldo inicial, períodos sin movimientos, pagos y aplicaciones con fechas distintas, conciliación del saldo final y consistencia entre consulta por sucursal y consolidada.\n\n\n## Aclaración confirmada: PDF y Excel para estados de cuenta\n\nAdemás de impresión y envío, el estado de cuenta se podrá exportar a PDF y Excel. Las salidas conservarán el rango, filtros y alcance seleccionados e incluirán saldo inicial, movimientos y saldo final. Debe existir trazabilidad de la generación y pruebas de igualdad de importes y totales entre pantalla, PDF y Excel.\n\n\n## Decisión confirmada: WhatsApp directo con aprobación previa\n\nEl usuario podrá enviar el estado de cuenta directamente por WhatsApp, pero cada envío requerirá aprobación explícita. Antes de enviar se mostrará una vista previa con el destinatario/número, período, alcance y contenido del documento. Se registrará quién aprobó, cuándo, a quién se envió, qué documento/versión y el resultado informado por la integración. Sin aprobación no se enviará. La selección del proveedor/API y las condiciones técnicas/operativas de WhatsApp siguen pendientes; esta decisión es de especificación y no implica integración implementada.\n\nLas pruebas deberán cubrir cancelación sin aprobación, número incorrecto, aprobación, fallas del proveedor, reintentos sin duplicación y trazabilidad del documento enviado.\n
## Nuevo requisito confirmado: recordatorios WhatsApp con aprobación individual

Se confirma que NaturalGestion podrá preparar recordatorios de deudas próximas a vencer, pero **cada mensaje deberá ser autorizado individualmente antes del envío**. No se admite envío automático por el solo hecho de que el comercio active la función ni aprobación global para una serie de mensajes. Sin aprobación explícita de un usuario autorizado, el aviso no se envía.

### Impacto en la auditoría del modelo

Agregar a la revisión física el ciclo de vida del aviso, la versión exacta del contenido y destinatario aprobado, el evento de aprobación, el despacho, el resultado del proveedor y la idempotencia de reintentos. Verificar permisos y validación server-side, concurrencia, cancelación/rechazo, cambios de número o contenido después de aprobar y fallas del proveedor. La aprobación debe invalidarse si cambia el destinatario o la versión del mensaje. La preparación automática no debe poder invocar directamente el proveedor.

La integración, proveedor, programación concreta de avisos y estructura física siguen pendientes. Este requisito es documental y no implica DDL, código ni integración implementados.
## Aclaración confirmada: primer recordatorio tres días antes del vencimiento

El sistema preparará el primer aviso de deuda próxima a vencer con una anticipación de tres días corridos respecto de la fecha de vencimiento. El aviso quedará pendiente de revisión y aprobación individual; esta anticipación no habilita el envío automático. La zona horaria del comercio y la fecha de vencimiento registrada serán la referencia para determinar cuándo preparar el aviso.
## Aclaración confirmada: segundo recordatorio en la fecha de vencimiento

Si el saldo continúa pendiente, el sistema preparará un segundo aviso en la propia fecha de vencimiento. Este aviso también quedará pendiente de revisión y aprobación individual; no se enviará automáticamente. Debe distinguirse de un aviso de deuda vencida: la fecha de vencimiento no implica por sí sola que haya terminado el período de gracia configurado ni que se active el bloqueo por mora. Se conservarán la fecha de preparación, el estado del saldo evaluado y la trazabilidad del aviso.
## Decisión confirmada: no generar un tercer aviso al finalizar el período de gracia

No se preparará un tercer recordatorio cuando termine el período de gracia y la deuda pase a considerarse vencida. El esquema de avisos de vencimiento queda limitado a dos instancias: una tres días corridos antes y otra en la fecha de vencimiento, ambas sujetas a aprobación individual previa. La mora y sus efectos operativos (incluido el bloqueo de nuevas ventas a crédito según las reglas aprobadas) se siguen calculando independientemente de estos avisos.
## Nuevo requisito confirmado: promesas de pago

Se confirma el registro y seguimiento de promesas de pago por cliente, con importe comprometido y fecha prevista, y asociación opcional a saldos/documentos pendientes. Deben conservarse autor, fecha de registro, estado, observaciones e historial de cambios. La promesa es un compromiso informado, no un pago: no genera movimiento de caja ni reduce la cuenta por cobrar hasta que exista un cobro real y su aplicación válida.

### Verificaciones pendientes

Auditar permisos, integridad de relaciones dentro del mismo comercio, cambios y cancelaciones, promesas parciales o múltiples, cumplimiento parcial, vencimiento de la fecha prometida y concurrencia. Aún debe decidirse si una promesa incumplida produce algún efecto operativo sobre mora o autorización de crédito. Requisito documental; no implica DDL ni implementación.


## Hallazgo/resolución: promesas de pago incumplidas

**Decisión confirmada:** no generar alertas automáticas cuando una promesa alcance su fecha prevista sin cumplirse. La promesa debe seguir disponible para consulta y seguimiento de usuarios autorizados, conservando estado e historial. El incumplimiento no debe crear pagos, movimientos de caja ni aplicaciones, ni modificar saldos, vencimientos originales, mora o bloqueos de crédito.

**Pruebas requeridas antes del DDL:** comprobar que el cambio de estado por fecha no produce efectos financieros ni notificaciones; que los cobros reales se registran y aplican por separado; y que los cálculos de mora/bloqueo permanecen determinados exclusivamente por los documentos/saldos y sus reglas de vencimiento y gracia.

La resolución es documental y no implica DDL ni lógica implementada.


## Hallazgo/resolución: una sola promesa activa por cliente

**Decisión confirmada:** cada cliente podrá tener como máximo una promesa de pago activa dentro del comercio, con independencia de la sucursal. Debe conservarse el historial de promesas anteriores. La prevención de duplicidad debe resistir altas concurrentes; una validación solo en la interfaz no es suficiente.

**Pendiente:** definir qué estados (por ejemplo, cumplida, cancelada o incumplida) son terminales y liberan la posibilidad de registrar una nueva promesa. Antes del DDL deberán probarse altas concurrentes desde sucursales distintas y transiciones de estado.

La resolución es documental y no implica DDL ni lógica implementada.


## Hallazgo/resolución: transición automática de promesa a «Incumplida»

**Decisión confirmada:** al llegar la fecha prevista sin que se haya registrado el pago correspondiente, la promesa pasará automáticamente a «Incumplida». Dejará de considerarse activa y permitirá registrar una nueva promesa para el cliente. No se generará alerta ni efecto financiero; tampoco se modificarán saldo, vencimiento original, mora o bloqueo de crédito.

**Controles y pruebas previos al DDL:** idempotencia del proceso, carrera entre pago y cambio de estado, carrera entre transición y alta de nueva promesa, preservación del historial y ausencia de movimientos/notificaciones colaterales. Queda por definir el instante de corte y zona horaria, y el tratamiento de pagos parciales o promesas vinculadas a varios documentos.

La resolución es documental y no implica DDL ni lógica implementada.


## Hallazgo/resolución: cumplimiento íntegro de la promesa

**Decisión confirmada:** la promesa solo se considera cumplida cuando se paga el importe total comprometido. Los pagos parciales no cambian el estado a «Cumplida» ni liberan la promesa activa. Si llega la fecha prevista con cualquier importe comprometido pendiente, se marca «Incumplida». Los pagos parciales se registran y aplican normalmente a la deuda, reduciéndola por el importe efectivamente cobrado; el compromiso original permanece inalterado.

**Pruebas previas al DDL:** pagos parciales sucesivos, pago total antes del vencimiento, pago total concurrente con el proceso de vencimiento, saldo comprometido residual mínimo, y conciliación entre importe prometido, pagos imputados y saldo real de documentos. Definir la imputación cuando existan varios documentos asociados y evitar contabilizar un pago más de una vez.

La resolución es documental y no implica DDL ni lógica implementada.

## Nueva decisión confirmada para auditoría: promesa asociada a varios documentos

Una promesa podrá abarcar varias deudas/documentos pendientes del mismo cliente dentro del comercio, aunque tengan distintas sucursales de origen. La auditoría previa al DDL deberá verificar: integridad tenant/cliente en cada asociación; imposibilidad de asociar documentos ajenos; compatibilidad con la restricción de una promesa activa por cliente/comercio; conciliación del importe comprometido con cobros reales aplicados; ausencia de doble contabilización cuando un pago se distribuya entre documentos; pagos parciales y pagos concurrentes con la transición automática a «Incumplida»; y preservación de saldos/vencimientos originales. La asociación documental no debe generar movimientos financieros. Esta decisión no implica DDL ni implementación.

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

Incorporar a la auditoría del modelo los siguientes controles obligatorios:
- Toda consulta al historial de auditoría genera un evento de acceso, tanto si es permitida como denegada.
- El evento identifica actor/membresía, tenant, sucursal/alcance, timestamp de servidor, tipo de historial, período, filtros, resultado y correlación de solicitud.
- Las exportaciones conservan su evento propio y se relacionan con la consulta que las originó cuando corresponda.
- Los filtros no deben duplicar el contenido sensible consultado ni almacenar secretos.
- El mecanismo evita recursión al registrar el acceso y mantiene idempotencia ante reintentos.
- Los eventos son inmutables, append-only y de conservación indefinida, con integridad verificable.
- Las pruebas cubren consulta permitida/denegada, filtros y alcances, exportación, reintentos, ausencia de recursión, protección de datos y preservación en backup/restauración.

La auditoría deberá verificar que el permiso para consultar eventos no amplíe el permiso operativo sobre los datos subyacentes. Esta adición es documental; no hay DDL ni implementación.


## Decisión confirmada: canales múltiples para alertas de auditoría

Cada comercio podrá seleccionar varios canales simultáneos para recibir alertas derivadas de eventos de auditoría. Los canales previstos son notificaciones dentro de NaturalGestion, correo electrónico y WhatsApp. La configuración podrá habilitar uno, varios o todos los canales disponibles, según las capacidades y configuraciones vigentes del comercio.

La selección de canales no modifica los criterios de detección, severidad, autorización ni trazabilidad de la alerta. El sistema deberá conservar el evento que originó la alerta, destinatarios o grupos de destino, canales seleccionados, fecha/hora de generación y de cada intento de entrega, resultado y referencia del proveedor cuando corresponda. Los fallos de un canal no deberán borrar la alerta ni impedir registrar el resultado de los demás canales. Los reintentos deberán ser controlados e idempotentes para evitar notificaciones duplicadas.

WhatsApp y correo requerirán configuración válida del canal y destinatarios autorizados; no se presumirá que están conectados ni se enviará información sensible innecesaria en el mensaje. La notificación interna deberá permanecer consultable según permisos. Las preferencias de canal y los cambios de configuración serán auditables.

Esta decisión define los canales disponibles y seleccionables, no implica que las integraciones o el motor de alertas estén implementados.
La revisión del modelo deberá comprobar aislamiento por comercio, permisos sobre destinatarios y configuración, no exposición de datos sensibles, estados por canal independientes, idempotencia, reintentos, fallos parciales, auditoría de cambios y preservación de la alerta aunque falle la entrega. Verificar que ningún canal se considere operativo sin configuración y credenciales válidas.


## Decisión confirmada: niveles de severidad de alertas

Verificar que el modelo distinga los cuatro niveles de severidad (informativa, advertencia, alta y crítica), preserve la regla/versión que determinó cada clasificación y registre reclasificaciones sin sobrescribir datos históricos. Comprobar que severidad no se confunda con resultado del evento ni con estado de entrega, y que fallos de canales no alteren la clasificación.

Esta decisión es documental y no implica implementación.


## Decisión confirmada: envío inmediato de alertas críticas

Verificar que las alertas críticas se despachen por una vía prioritaria sin esperar intervalos ordinarios; que la prioridad opere por cada canal habilitado; que los intentos y reintentos sean idempotentes; que los fallos parciales no oculten el resultado de otros canales; y que se conserven timestamps suficientes para medir latencia. Comprobar que el modelo no prometa recepción instantánea cuando depende de proveedores externos y que preserve la trazabilidad.

Esta decisión es documental y no implica implementación.


## Decisión confirmada: panel de seguridad y atención de alertas críticas

Verificar que una alerta crítica no desaparezca ni se marque atendida por el solo hecho de enviarse o visualizarse; que solo un usuario autorizado pueda registrar la atención; que cada transición quede auditada con actor, hora servidor y observación; que la alerta y el evento de origen permanezcan íntegros; que el panel respete tenant y permisos/sucursales; y que estado de atención y estados de entrega sean independientes.

Esta decisión es documental y no implica implementación.

## Decisión confirmada: escalamiento automático de alertas críticas no atendidas

La auditoría cruzada deberá verificar que las alertas críticas sin atención se escalen al vencer el plazo configurable; que políticas, etapas, destinatarios y cambios estén versionados/auditados; que las ejecuciones sean idempotentes y seguras ante concurrencia; y que cada canal tenga resultado independiente. Confirmar que fallos de entrega no eliminen la alerta ni bloqueen otros canales, que el escalamiento no marque la alerta como atendida y que solo un usuario autorizado pueda registrar su atención. Verificar trazabilidad temporal con reloj de servidor, aislamiento por comercio, permisos y preservación histórica. Cantidad de etapas, repetición y plazos máximos quedan pendientes de definición. Esta decisión es documental y no implica DDL ni implementación.

## Aclaración confirmada: escalamiento reiterado por etapas hasta la atención

El escalamiento de una alerta crítica podrá recorrer varias etapas sucesivas (por ejemplo, encargado y luego administrador) según la secuencia configurada por el comercio. Cada etapa tendrá su propio plazo y responsables o grupos de destino. Mientras la alerta no haya sido atendida explícitamente por un usuario autorizado, el proceso podrá avanzar a la siguiente etapa y continuar según la política configurada. La atención detendrá los escalonamientos futuros de esa alerta, sin borrar las etapas ni los intentos ya registrados. El avance entre etapas será idempotente, seguro ante concurrencia y basado en tiempo autoritativo del servidor. Cada etapa, destinatario, intento y resultado de entrega quedará trazado; el fallo de un canal no impedirá los demás. La política deberá definir qué ocurre al alcanzar la última etapa; ese comportamiento se relevará por separado. Esta aclaración es documental y no implica DDL ni implementación.

## Decisión confirmada: reiteración en la última etapa hasta la atención

La auditoría cruzada deberá comprobar que, alcanzada la última etapa sin atención, se reiteren avisos al máximo nivel con intervalo configurable hasta la atención autorizada. Verificar trazabilidad individual de cada reiteración, idempotencia, concurrencia, resultados independientes por canal, uso de tiempo servidor y que ni la reiteración ni los fallos de entrega cierren o reconozcan la alerta. La atención debe detener futuras reiteraciones sin borrar el historial. Esta decisión es documental y no implica DDL ni implementación.

## Decisión confirmada: intervalos de reiteración configurables por comercio y severidad

La auditoría cruzada deberá verificar que cada comercio pueda definir intervalos de reiteración distintos por nivel de severidad; que las políticas tengan versión/vigencia y cambios auditados; y que alertas y ejecuciones conserven la referencia a la política aplicable. Comprobar que los cambios no reescriban intentos anteriores, que la reiteración continúe hasta la atención autorizada y que el proceso mantenga idempotencia, integridad y trazabilidad temporal. Esta decisión es documental y no implica DDL ni implementación.

## Decisión confirmada: auditoría de destinatarios por etapa de escalamiento

La auditoría cruzada deberá comprobar que cada etapa pueda configurar destinatarios independientemente y combinar usuarios individuales, roles y grupos. Verificar que las asignaciones estén aisladas por comercio, que se validen membresía, vigencia, permisos y alcance de sucursales, y que cada ejecución conserve la instantánea de destinatarios efectivos y sus resultados por canal. Los cambios de asignación deberán versionarse y auditarse sin alterar ejecuciones históricas. Comprobar integridad referencial, idempotencia y reconstrucción de quién fue notificado en cada etapa. Esta decisión es documental y no implica DDL ni implementación.

## Decisión confirmada: auditoría de deduplicación de destinatarios

La auditoría cruzada deberá verificar que un usuario incluido en una misma etapa por varias vías (asignación individual, roles o grupos) reciba una sola notificación por canal y ejecución de etapa. Deben conservarse todas las vías de inclusión como trazabilidad, aunque exista una única entrega efectiva. Comprobar que la deduplicación no suprima notificaciones de otras etapas o alertas, y que la clave idempotente evite duplicados ante concurrencia y reintentos. Esta decisión es documental y no implica DDL ni implementación.

## Decisión confirmada: auditoría de destinatarios de respaldo

La auditoría cruzada deberá verificar que cada etapa pueda configurar destinatarios principales y de respaldo, ambos con usuarios, roles y grupos. Debe conservarse la versión de política, el conjunto utilizado, las asignaciones de origen, los destinatarios efectivos, la deduplicación y los resultados por canal. Comprobar las mismas restricciones de tenant, membresía, vigencia, permisos y alcance que para destinatarios principales. La condición que activa los respaldos queda pendiente y no debe inferirse que cualquier fallo de entrega la activa. Esta decisión es documental y no implica DDL ni implementación.

## Decisión confirmada: auditoría de suplencia parcial de destinatarios de respaldo

La auditoría cruzada deberá verificar que la resolución por etapa conserve todos los destinatarios principales vigentes y habilitados, e incorpore respaldos solo para cubrir los casos de principales indisponibles o sin asignación vigente. La suplencia es parcial, no un reemplazo global: pueden coexistir principales válidos y respaldos en la misma ejecución.

Comprobar que cada respaldo utilizado tenga motivo trazable y que se conserve la versión de política, las asignaciones de origen, los destinatarios efectivos deduplicados y los resultados independientes por canal. Validar tenant, membresía, vigencia, permisos y alcance de sucursales para principales y respaldos. Distinguir la indisponibilidad del destinatario de un fallo de entrega del proveedor, que debe activar los reintentos y controles propios del canal y no una sustitución automática por sí solo. Esta decisión es documental y no implica DDL ni implementación.

## Decisión confirmada: auditoría de avance inmediato por ausencia de destinatarios

La auditoría cruzada deberá verificar que, si una etapa queda sin destinatarios efectivos después de evaluar principales y respaldos, el sistema avance inmediatamente a la etapa siguiente, sin esperar el plazo ordinario. Deben quedar registrados la etapa evaluada, versión de política, resultado de elegibilidad, causas de ausencia, timestamp de servidor y etapa de destino.

Comprobar que la transición sea atómica, idempotente y segura ante concurrencia, y que no marque la alerta como atendida ni cerrada. En la última etapa, verificar que se registre la ausencia de destinatarios, se mantenga la alerta abierta y se aplique la reiteración de máximo nivel sin inventar destinatarios.

## Decisión confirmada: auditoría de alerta de configuración crítica por ausencia de destinatarios finales

La auditoría cruzada deberá verificar que la ausencia de destinatarios efectivos en la última etapa (principales y respaldos) genere una incidencia de configuración crítica visible únicamente para el propietario y administradores autorizados del comercio. Comprobar vínculo con la alerta crítica de origen, etapa, versión de política, timestamp de servidor, causas de ausencia, estado y resolución/corrección auditada.

Verificar idempotencia y seguridad ante concurrencia para evitar incidencias duplicadas. La incidencia de configuración no debe marcar atendida ni cerrar la alerta crítica original, ni detener la reiteración del máximo nivel; tampoco debe crear destinatarios ficticios. Comprobar aislamiento por tenant, autorización de consulta, trazabilidad de cambios de asignación y consistencia entre la incidencia y la configuración corregida. Esta decisión es documental y no implica DDL ni implementación.

## Decisión confirmada: auditoría del cierre automático de incidencia de configuración

La auditoría cruzada deberá verificar que la incidencia de configuración crítica se cierre automáticamente solo después de una reevaluación válida que confirme al menos un destinatario efectivo en la última etapa, considerando principales y respaldos. El evento de resolución deberá registrar timestamp de servidor, versión de política evaluada, resultado y destinatarios efectivos, origen de la corrección y usuario responsable cuando exista una acción humana atribuible. No se asignará un responsable ficticio a cambios automáticos.

Comprobar idempotencia, concurrencia, conservación del historial de apertura/cierre y aislamiento por tenant. Verificar especialmente que resolver la incidencia de configuración no marque atendida ni cierre la alerta crítica original y no detenga sus reiteraciones, que continúan hasta la atención autorizada. Esta decisión es documental y no implica DDL ni implementación.

## Decisión confirmada: auditoría de alertas preventivas por riesgo de pérdida de destinatarios

La auditoría cruzada deberá verificar que se generen alertas preventivas cuando eventos conocidos indiquen riesgo de que una etapa quede sin destinatarios efectivos: vencimiento próximo de asignaciones, baja/desactivación de usuarios, cambios de roles/grupos o modificaciones/revocaciones de permisos y alcances. Comprobar que cada alerta identifique tenant, política, etapa, causa/evento, fecha prevista cuando exista, destinatarios efectivos evaluados y timestamps de detección y resolución.

Verificar que estas alertas sean distintas de la alerta crítica original y de la incidencia crítica por ausencia efectiva de destinatarios, que respeten visibilidad administrativa y aislamiento por tenant, y que su generación/resolución sea idempotente y auditable. La alerta preventiva no debe reemplazar la validación autoritativa en la ejecución del escalamiento ni alterar el avance inmediato o la reiteración ya definidos para ausencia efectiva. Esta decisión es documental y no implica DDL ni implementación.

## Aclaración confirmada: auditoría del cierre y recurrencia de alertas preventivas

La auditoría cruzada deberá verificar el cierre automático de una alerta preventiva solo después de que una reevaluación válida confirme que desapareció el riesgo y que la etapa mantiene destinatarios efectivos suficientes. El cierre conservará causa, versión de política, resultado de elegibilidad, destinatarios efectivos, timestamp de servidor y usuario responsable u origen automático.

Comprobar idempotencia, concurrencia, aislamiento por tenant y preservación del historial. Si el riesgo reaparece, deberá registrarse un nuevo episodio o reapertura correlacionada sin sobrescribir eventos anteriores. Verificar que cerrar la alerta preventiva no atienda ni cierre alertas críticas o incidencias de configuración relacionadas. Esta aclaración es documental y no implica DDL ni implementación.


## Decisión confirmada: auditoría de operaciones offline durante una suspensión no recibida

La auditoría deberá verificar que una operación creada offline antes de que el dispositivo recibiera la suspensión no se descarte automáticamente y que el servidor determine su elegibilidad según la fecha/hora efectiva de suspensión, el historial de estados, la última confirmación comunicada al dispositivo y la evidencia temporal disponible. Una operación con fecha de origen validada anterior a la suspensión puede aceptarse si supera el resto de controles; una operación igual o posterior no debe confirmarse como operación comercial ordinaria. La incertidumbre debe derivar en revisión autorizada, no en aceptación basada solo en el reloj local.

Comprobar que la notificación tardía no desplace la fecha efectiva ni extienda las 72 horas de gracia offline; que el dispositivo bloquee nuevas operaciones al recibir la suspensión; y que cada decisión conserve evidencia, motivo, timestamps, referencias e idempotencia. Verificar atomicidad, ausencia de efectos parciales, preservación de la operación original, aislamiento por comercio y pruebas de límites temporales, desajuste/manipulación del reloj, concurrencia y reintentos. Esta decisión es documental y no implica DDL ni implementación.
