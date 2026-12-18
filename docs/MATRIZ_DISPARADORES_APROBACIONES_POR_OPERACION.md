# Matriz de disparadores y persistencia de aprobaciones por operación

**Fecha:** 18 de diciembre de 2026.  
**Estado:** especificación documental propuesta, conciliada con los contratos de dominio existentes; pendiente de aprobación formal y de valores comerciales de umbrales.  
**Depende de:** `MATRIZ_SEGREGACION_POR_PERMISO.md`, `REGISTRO_VERSIONADO_POLITICAS_SEGREGACION.md` y los diccionarios/contratos físicos de cada dominio.

## 1. Objetivo y alcance

Esta matriz convierte la clase global `second_actor_conditional` en disparadores verificables por operación. No convierte todos los permisos en aprobaciones dobles ni reemplaza permisos, límites de negocio, validaciones contables, controles de stock, RLS o auditoría.

Se distinguen cuatro respuestas:

- **Permiso + auditoría:** el actor autorizado puede operar y se registra el evento; no hay aprobación previa de otra persona por defecto.
- **Aprobación condicional:** el motor evalúa los disparadores definidos aquí y en la política versionada. Si ninguno se activa, continúa el flujo ordinario; si alguno se activa, queda pendiente de aprobación.
- **Aprobación previa obligatoria:** se exige siempre para esa transición destructiva o de alto impacto, sin depender de un umbral monetario.
- **Denegación no aprobable:** la operación viola una invariante, carece de integridad o intenta eludir controles; no se resuelve obteniendo una aprobación.

La clase del permiso sigue siendo el mínimo global. La regla de dominio puede endurecerla. Un comercio nunca puede desactivar un disparador obligatorio ni ampliar un umbral por encima del máximo que defina plataforma.

## 2. Tipos cerrados de disparador

| Tipo | Cálculo/condición | Aplicación |
|---|---|---|
| `amount` | Importe elegible final, moneda ISO 4217 explícita; activa con importe >= umbral | Ventas, compras, pagos, gastos, reversos y caja |
| `amount_delta` | Valor absoluto del cambio económico respecto del estado previo | Cambios de costo, crédito, caja/fondos |
| `exposure_after` | Exposición total resultante luego de la operación, incluyendo obligaciones relacionadas abiertas | Ventas a crédito y excepciones de límite/vencimiento |
| `quantity` | Cantidad absoluta en unidad base identificada | Ajustes, conteos, transferencias, producción |
| `inventory_value` | Cantidad afectada multiplicada por costo snapshot vigente de la operación | Ajustes, conteos, transferencias y producción |
| `points` | Puntos a acreditar, debitar, revertir o ajustar | Club |
| `record_count` | Cantidad de registros/filas afectados, calculada por servidor | Importaciones, exportaciones y operaciones masivas |
| `data_volume` | Volumen de datos o sensibilidad del conjunto, medido por métrica versionada | Exportación/descarga/impresión |
| `risk_level` | Nivel de taxonomía cerrada evaluado por servidor | Excepciones, fraude, seguridad y cambios críticos |
| `scope_change` | Cambio de sucursal, tenant, titularidad, destino o alcance autorizado | Seguridad, fondos, transferencias y asignaciones |
| `state_transition` | Transición irreversible, excepcional o de alto impacto expresamente listada | Reaperturas, restauraciones, reversos y publicación |

Los umbrales monetarios se guardan por moneda y nunca se comparan importes de monedas distintas. Los umbrales de cantidad incluyen unidad base. Si la regla requiere umbral pero falta moneda/unidad, configuración vigente o cálculo verificable, se bloquea la confirmación. No se convierte moneda sin política y fuente oficial de cotización aprobadas.

## 3. Reglas por dominio y operación

### 3.1 Ventas, devoluciones y pedidos web

| Operación/permisos | Disparador | Resultado |
|---|---|---|
| Confirmar venta ordinaria (`sales.confirm`) | Ninguno por defecto; aplicar crédito, precio, stock y demás políticas propias | Permiso + auditoría. La venta no requiere aprobación doble universal. |
| Cancelar venta confirmada (`sales.cancel`) | `amount` neto aún no revertido; `sale_fulfillment_events` prueba no entrega completa por renglón, cero `handover_confirmed`; no existir puente `delivery_sales` | `sales.cancel` solicita/ejecuta; `sales.cancel.approve` autoriza cuando la regla exige segundo actor. Evidencia ausente/desconocida o entrega parcial bloquea; borrador sin efectos usa flujo ordinario. |
| Confirmar devolución (`sales.returns.confirm`) | `amount` del crédito a reconocer y `quantity`/valor físico devuelto; riesgo por ausencia de recepción o estado excepcional | Aprobación condicional. Se mantienen topes acumulados, snapshots, recepción y reversión Club. |
| Reversar devolución | Transición irreversible y monto/cantidad netos a revertir | Aprobación previa según umbral y segregación; motivo controlado y documento compensatorio. |
| Anular/cancelar pedido web (`web_orders.cancel`) | Importe/anticipo comprometido, preparación, despacho, entrega o conversión a venta | Aprobación condicional cuando hay efectos o riesgo; pedido sin efectos puede cancelarse ordinariamente. |
| Asignar sucursal (`web_orders.branch.assign`) | `scope_change` o reasignación después de preparación/compromiso | Revisión independiente cuando altera responsabilidad, stock reservado o entrega; toda reasignación queda auditada. |
| Propuesta parcial/excepción de pedido | Diferencia de importe/cantidad frente a lo solicitado y estado de aceptación | Aprobación según regla de excepción; nunca modificar silenciosamente pedido aceptado. |

Para crédito a clientes se conserva la regla vigente: no habilitar nuevas ventas a crédito con deuda vencida, salvo autorización de usuario con permiso especial. El plazo de gracia es configurable y se computa en días corridos. La excepción evalúa `exposure_after` y deuda vencida del cliente; no se evalúa solo el importe aislado de la nueva venta. La aprobación no elimina ni condona deuda ni modifica vencimientos.

### 3.2 Compras, devoluciones y pagos a proveedores

| Operación/permisos | Disparador | Resultado |
|---|---|---|
| Crear/confirmar compra (`purchases.create` y `purchases.confirm`) | `amount` total final o `risk_level` si la compra se aparta de proveedor/condiciones aprobadas | Aprobación solo si regla configurada lo exige; sin regla activada, flujo ordinario con permiso y auditoría. |
| Recepción de compra (`purchases.receive`) | Diferencia entre cantidad/documento y cantidad aceptada; `quantity` e `inventory_value` de la discrepancia | Aprobación condicional para aceptar diferencias; nunca forzar la cantidad recibida ni sobrepasar el saldo pendiente. |
| Devolver a proveedor (`purchases.return`) | `amount`, `quantity` y estado de recepción/despacho | Aprobación condicional; la salida física y el reconocimiento del crédito del proveedor son hechos separados. |
| Cancelar compra confirmada (`purchases.cancel`) | Importe/recepción/obligación ya generada y efectos de inventario | Aprobación previa si existe efecto financiero o físico; cancelación de borrador sin efectos es ordinaria. |
| Registrar/aplicar pago a proveedor | `amount`, beneficiario/cuenta y alcance de caja/fondos | Aprobación condicional por importe, cambio de destino o riesgo; respetar moneda funcional snapshot. |
| Revertir pago (`supplier_payments.reverse`) | `amount` neto aún no revertido y estado de conciliación | `supplier_payments.reverse` solicita/ejecuta; `supplier_payments.reverse.approve` autoriza cuando la regla exige segundo actor. Compensación del movimiento, no edición del pago original. |

Las aplicaciones a obligaciones deben seguir el contrato de `payable_applications`; no se crea un segundo asiento de aplicación en el ledger de créditos. Un pago o crédito no puede aplicarse dos veces ni superar saldos.

### 3.3 Cuentas por cobrar, pagos y crédito comercial

| Operación/permisos | Disparador | Resultado |
|---|---|---|
| Cambiar política de crédito (`receivables.policy.manage`) | `risk_level`, relajación de límite/plazo, modificación de gracia o regla de bloqueo | Revisión independiente si relaja controles vigentes; nunca puede rebajar mínimos de plataforma. |
| Exceder límite (`receivables.limit.override`) | `exposure_after` comparada con límite vigente, no solo importe de la venta | Aprobación previa por actor distinto. |
| Operar con deuda vencida (`receivables.overdue.override`) | Existencia de deuda vencida luego del plazo de gracia configurable en días corridos | Aprobación previa por actor distinto y motivo; no altera la deuda vencida. |
| Cancelar promesa de pago (`receivables.promises.cancel`) | Saldo vencido asociado, historial de promesas y motivo | Aprobación condicional según importe/riesgo; no registra cobro ni cambia el ledger. |
| Revertir cobro/aplicación (`payments.reverse`) | `amount` neto no revertido, conciliación y período | Aprobación previa cuando regla se active; asiento compensatorio e idempotencia obligatorios. |
| Gestionar crédito/excedente (`payments.credit.manage`) | Importe, fuente y destino del crédito | Aprobación condicional; fuente tipada, motivo y autorización consumible cuando corresponda. |

### 3.4 Gastos, caja y fondos

| Operación/permisos | Disparador | Resultado |
|---|---|---|
| Pagar gasto (`expenses.pay`) | `amount`, beneficiario, medio y cambio de destino | Aprobación condicional por umbral o riesgo; componentes financieros en una única transacción. |
| Movimiento manual de caja (`cash.manual_movement`) | `amount` absoluto, tipo ingreso/retiro y motivo | Aprobación separada cuando umbral/riesgo lo active; no autoaprobación. |
| Ajuste por diferencia de arqueo (`cash.adjust.approve`) | Diferencia absoluta, acumulado por sesión y `risk_level` | Aprobación previa por actor distinto según umbral; diferencia original permanece en historial. |
| Reapertura de caja (`cash.reopen`) | `state_transition` | Aprobación independiente siempre. Es una transición excepcional; no se resuelve por importe cero. |
| Transferencia entre cajas (`cash.transfer.dispatch` y `cash.transfer.receive`) | Diferencia entre despachado/recibido, `amount`, sucursales y retraso/incidencia | La autorización de despacho y recepción se evalúa separadamente; discrepancia requiere revisión. La recepción no puede superar lo despachado. |
| Transferencia de fondos (`funds.transfer`) | `amount`, origen/destino, beneficiario y `scope_change` | Aprobación condicional por umbral o destino/riesgo. Cuentas y moneda deben ser compatibles. |
| Alta/cambio/cierre de cuenta (`funds.accounts.manage`) | Cambio de titular/CBU/alias/destino, cuenta de alcance comercio/sucursal o cierre con partidas pendientes | Revisión independiente para cambios de destino y cierre con saldo/conciliaciones pendientes. |
| Depósito/liquidación/conciliación | Diferencia absoluta y partidas no conciliadas | Registrar discrepancia; solo el ajuste económico requiere autorización según umbral. No alterar el movimiento original. |

La política de transferencias entre sucursales se define por valor/cantidad y riesgo de ruta, con control tanto sobre sucursal de origen como destino. No se fija aquí aprobación doble universal para toda transferencia; el disparador se parametriza y el despacho/recepción conservan actores distintos cuando la regla de dominio lo exija.

### 3.5 Inventario, costos y producción

| Operación/permisos | Disparador | Resultado |
|---|---|---|
| Ajuste manual (`inventory.adjust`) | `quantity` absoluta y `inventory_value` calculado con costo snapshot | Aprobación condicional si cualquiera de los umbrales configurados se alcanza; creador no aprueba. |
| Conciliación de conteo | Diferencia aceptada contra saldo teórico, `quantity`, `inventory_value`, recuento discrepante | Aprobación/recuento según regla; sin base temporal consistente, queda en revisión y no afecta stock. |
| Transferencia de inventario | `quantity`, `inventory_value`, destino y discrepancias previas | Aprobación condicional; origen y destino validan permisos y sucursales; recepción parcial no supera despacho. |
| Cambio sensible de costo (`costs.sensitive.approve`) | `amount_delta` y porcentaje de variación respecto del costo anterior, además de impacto sobre stock valorizado | Revisión independiente cuando se active umbral/riesgo; se conserva snapshot de costo y motivo. |
| Confirmar/revertir producción (`production.confirm` y `production.reverse`) | Cantidades de componentes/producto terminado, `inventory_value`, rendimiento anómalo o reversión | Confirmación según regla de lote/valor/riesgo; reversión siempre compensatoria, nunca editar producción confirmada. |
| Publicar receta/combo (`recipes.publish`, `combos.publish`) | Cambio de composición, rendimiento, costo o disponibilidad | Permiso + auditoría; aprobación condicional si altera costos/stock de forma material o publica una versión con riesgo definido. |

Las advertencias de stock mínimo/insuficiente no sustituyen autorización. La política de stock insuficiente y su eventual excepción se valida en servidor al confirmar; el snapshot de costo/unidad/cantidad se conserva.

### 3.6 Club de Beneficios

| Operación/permisos | Disparador | Resultado |
|---|---|---|
| Acreditación manual (`club.earn.manual`) | `points`, socio/programa, motivo, origen y operador | Autorización según límites por puntos/riesgo; no altera saldo directamente. |
| Ajuste manual (`club.points.adjust`) | `points` absoluto, sentido, saldo/lotes afectados y motivo | Aprobación previa cuando regla lo requiera; asiento compensatorio y ledger append-only. |
| Revertir canje (`club.redeem.cancel`) | Puntos consumidos/restaurables, estado de entrega y valor snapshot del beneficio si existe | Aprobación condicional; nunca restaurar puntos vencidos ni duplicar consumo. |
| Administrar programa (`club.program.manage`) | Cambio de fórmula, vencimiento, acumulación, elegibilidad o reglas económicas | Revisión independiente si cambia derechos ya devengados o relaja controles; versionado inmutable y vigencia futura. |
| Canje ordinario (`club.redeem`) | Sin aprobación doble por defecto; validación de saldo, FEFO, vigencia, recompensa, entrega y stock | Permiso + transacción atómica. |

No se transforma automáticamente puntos a dinero para evaluar umbrales. Solo puede usarse valor monetario si el beneficio tiene un costo/valor snapshot explícito en su definición.

### 3.7 Seguridad, datos sensibles, informes y archivos

| Operación/permisos | Disparador | Resultado |
|---|---|---|
| Invitar/asignar roles/delegar permisos/alcances | Elevación propia, concesión de permiso especial, autoridad igual/superior a la del actor o ampliación sensible | Aprobación independiente. Cambios ordinarios no autoelevadores: permiso, validación de delegabilidad y auditoría. |
| Revocar sesiones/dispositivos de terceros | Afectación de titular/administrador, investigación activa o `risk_level` alto | Revisión independiente cuando el contexto sea crítico; revocación propia sigue siendo inmediata. |
| Cambiar políticas de seguridad/destinatarios | Reducción de cobertura, desactivación de canal crítico o cambio de destino sensible | Aprobación independiente para cambios que debilitan protección; nunca ocultar alertas ni autoaprobar el cambio propio. |
| Leer auditoría/datos sensibles | `risk_level`, finalidad, alcance, volumen y clasificación | Lectura ordinaria con permiso y evento de acceso; segundo actor solo ante disparador de alto riesgo definido, no para cada consulta rutinaria. |
| Exportar/imprimir/descargar | `record_count`, `data_volume`, sensibilidad, sucursales alcanzadas y destinatario | Permiso específico + auditoría; aprobación adicional cuando se supere umbral o se active riesgo. |
| Eliminar archivos (`files.delete`) | Clasificación, retención legal, vínculo documental y posibilidad de recuperación | Aprobación independiente si la eliminación está permitida; nunca eliminar evidencia retenida o documento fuente inmutable. |

El permiso de auditoría no concede acceso al recurso subyacente. La aprobación de exportación no amplía alcance ni columnas autorizadas.

### 3.8 Backups y restauración

| Operación/permisos | Disparador | Resultado |
|---|---|---|
| Solicitar backup/restauración (`backups.request`) | `state_transition`, tenant, alcance y motivo | Solicitud registrada; no ejecuta restauración. |
| Aprobar restauración (`backups.restore.approve`) | Siempre | Aprobador distinto del solicitante y ejecutor; verificación de tenant/alcance, punto de recuperación y plan. |
| Ejecutar restauración (`backups.restore.execute`) | Siempre | Ejecutor distinto del aprobador; servicio restringido y operación idempotente/auditable. |

La restauración es tenant-level y no puede revertir el estado contractual autoritativo del plano de control ni reactivar membresías, permisos o accesos revocados posteriormente. Debe existir validación post-restore y registro de resultado.

### 3.9 Importaciones, sincronización y operaciones automatizadas

| Operación/permisos | Disparador | Resultado |
|---|---|---|
| Confirmar importación (`imports.confirm`) | `record_count`, errores/advertencias, registros financieros/de stock y variaciones de datos maestros | Aprobación condicional; vista previa, resumen de impacto, hash del lote y transacción atómica. |
| Resolver conflicto offline (`sync.conflicts.resolve`) | Conflicto sobre ledger, saldo, stock, caja, crédito o Club; discrepancia de hash | Conflicto de efecto financiero/stock requiere revisión autorizada; mismo idempotency key con hash distinto se rechaza, no se aprueba como reintento. |
| Reintentar operación (`sync.operations.retry`) | Mismo identificador y hash original | Reintento idempotente no necesita nueva aprobación si conserva autorización vigente; hash distinto es conflicto no aprobable. |
| Worker/automatismo | Ninguno puede actuar como aprobador humano | El worker ejecuta solo una autorización humana ya consumida y vigente; no inventa actor ni evita revalidaciones. |

### 3.10 Comunicaciones y notificaciones

- **Todo aviso o mensaje por WhatsApp requiere aprobación individual previa por mensaje**, sin excepción por tener el canal activado, ser alerta, plantilla, campaña o envío automatizado. Debe mostrar vista previa del contenido/destinatario y registrar autorizador, fecha, destinatario y resultado. No se habilitan envíos automáticos.
- No se permite convertir una aprobación de canal, campaña o lote en autorización general para futuros mensajes.
- Las alertas técnicas, operativas y comerciales que se entreguen por WhatsApp también requieren aprobación individual previa. Se respetan consentimiento, destinatarios autorizados, snapshot de destinatarios y configuración de canal.
- Reintentos de entrega del mismo mensaje aprobado usan la misma clave/idempotencia y contenido aprobado. Un cambio de destinatario o contenido exige nueva aprobación.
- `notifications.send.approve` no puede ser satisfecho por el mismo actor que solicita/envía el mensaje cuando la política exige separación.

## 4. Anti-fraccionamiento

La agregación solo opera dentro de una familia de riesgo definida por dominio. La clave se construye en servidor a partir de datos confiables, por ejemplo:

- comercio + sucursal + actor/beneficiario + tipo de operación + contraparte;
- cliente + cuenta corriente + familia de excepción de crédito;
- proveedor + cuenta/obligación + pagos relacionados;
- sesión de caja + tipo de movimiento;
- producto + sucursal + ajuste/conteo;
- socio + programa + tipo de movimiento de puntos;
- lote de importación o exportación + conjunto de recursos.

La ventana temporal y el método de acumulación se versionan por regla. Se agregan operaciones confirmadas y pendientes relevantes sin contar dos veces reintentos idempotentes ni operaciones anuladas/revertidas. La aprobación se calcula sobre el agregado; no se acepta una clave de agrupación proporcionada por el cliente.

## 5. Persistencia de aprobación por dominio

No se crea una tabla universal con `subject_type/subject_id` como única referencia: sería una referencia polimórfica sin integridad. Tampoco se usa `audit_events` como fuente del estado de aprobación.

La aprobación se conserva en la cabecera/expediente tipado de la operación que produce el efecto, reutilizando columnas existentes cuando ya existan. Campos mínimos lógicos:

- estado: `not_required`, `pending`, `approved`, `rejected`, `expired`, `consumed`, `invalidated`;
- `policy_version_id` y `policy_rule_id` aplicados;
- hash canónico de los datos materiales aprobados;
- solicitante membership/actor y fecha server-side;
- aprobador membership/actor y fecha server-side;
- expiración, consumo y clave idempotente;
- motivo, resultado y correlación;
- sucursal y tenant que fueron evaluados.

El modelo físico concreto debe resolver FK tenant-safe hacia `business_segregation_policy_versions`, regla, membresías, sucursal y documento del dominio. No aceptar IDs o fechas de aprobación enviados por el cliente.

### 5.1 Anclajes tipados por dominio

| Dominio | Registro que conserva la autorización | Integridad exigida |
|---|---|---|
| Ventas/devoluciones | `sales`, `sale_returns` o expediente tipado de reversión de devolución | FK al documento/venta/renglón/cliente; snapshot/hash del total y líneas netas; aprobación consumida una vez |
| Crédito de clientes | `credit_authorizations` y operación de venta vinculada | Cliente, sucursal, venta, exposición posterior, moneda y autorización de un solo uso |
| Cobros/créditos | `receivable_payments`, aplicación/reversión o ajuste del `customer_credit_ledger` | Fuente y obligación tipadas; importe/moneda; reversión ligada al asiento original |
| Compras/devoluciones | `purchases`, `purchase_returns` o recepción/discrepancia | Proveedor, compra, recepción, renglones, cantidades, moneda y valor snapshot |
| Pagos a proveedores | `supplier_payments`, `payable_applications` o reversión | Proveedor, obligación, componente, cuenta/sesión, importe y moneda |
| Caja/fondos | Movimiento/ajuste/reapertura/transferencia y expediente de arqueo correspondiente | FK a sesión, movimiento, cuenta y sucursales; diferencia y saldo snapshot |
| Inventario | `inventory_adjustments`, conciliación de `stock_counts`, `stock_transfers` | Producto, unidad base, sucursal origen/destino, cantidad y costo snapshot |
| Costos | Evento de costo y fuente tipada que lo origina | Costo anterior/nuevo, impacto valorizado, política y motivo |
| Club | Evento de acreditación, ajuste o reversión de canje vinculado al ledger | Socio, programa, puntos/lotes, fuente, entrega y regla versionada |
| Importaciones | Lote de importación y resultado de confirmación | Hash del archivo/lote, filas y efectos concretos, sin UUID polimórfico |
| Informes/archivos | Ejecución/exportación/artefacto privado | Filtros, alcance, clasificación, filas/volumen, destinatario y hash del artefacto |
| Restauraciones | Expediente de restauración tenant-level | Backup/punto, comercio, solicitante, aprobador, ejecutor, plan y resultado |
| WhatsApp | Registro tipado de mensaje/entrega/outbox comercial | Preview/hash exacto, destinatario, aprobador, fecha, resultado e idempotencia |

Cuando un documento ya contiene `approved_by_membership_id`, se conserva y se amplía su contexto solo si falta. No duplicar una aprobación en un segundo ledger. Para más de un aprobador, se requiere una relación hija tipada del dominio con FK a su documento; no se habilita `two_approvers` mediante un array JSON.

### 5.2 Ciclo de vida y consumo

1. Crear borrador/intención y validar permiso de ejecución, alcance, estado del tenant y reglas de dominio.
2. Calcular disparadores y resolver versión/regla vigentes del lado servidor.
3. Si no se activa aprobación, confirmar con auditoría normal.
4. Si se activa, persistir estado `pending` y snapshot/hash canónico; no producir efectos de ledger, stock, caja, crédito, Club o envío.
5. El aprobador revisa el mismo snapshot, con permiso específico, actor distinto y alcance vigente.
6. Al confirmar, bajo una transacción y locks de dominio, revalidar política vigente, permisos, membresías, sucursal, hash, expiración, umbral acumulado y disponibilidad.
7. Marcar aprobación consumida y confirmar el efecto de dominio en la misma transacción. Si falla cualquier paso, rollback completo.
8. Un cambio material invalida la aprobación y exige nueva revisión. Un rechazo no puede transformarse en aprobación por edición del mismo registro.
9. Timeout posterior al commit se recupera con la misma clave idempotente y devuelve el resultado persistido; no vuelve a consumir aprobación.

## 6. Comercios unipersonales y ausencia de segundo actor

Se establece esta regla, sin excepción implícita:

1. El titular puede administrar el comercio, publicar políticas que **solo endurezcan** el mínimo vigente y hacer cambios administrativos no autoelevadores con autenticación reciente, motivo y auditoría.
2. Para una política que aumente controles, el titular único puede aprobar/publicar su propia propuesta si el diff demuestra que no relaja ningún control, umbral, alcance ni cantidad de aprobadores. Debe registrarse como excepción de gobernanza unipersonal, no como segundo actor ficticio.
3. El titular no puede aprobar su propia elevación de permisos, cambio de alcance que lo beneficie, excepción de crédito propia, reverso propio ni operación que requiera segundo actor.
4. Si una operación activa un disparador de segundo actor y no existe otra membresía humana elegible, la operación queda bloqueada en estado pendiente. El comercio puede incorporar un segundo miembro con autoridad independiente; no se reduce el umbral ni se simula un aprobador.
5. El personal de plataforma no se usa como aprobador comercial ordinario del tenant. Un procedimiento de emergencia de plataforma, si se define, será una excepción de plataforma separada, con causa, autorización de plataforma, alcance mínimo, duración limitada y auditoría; no sustituye la aprobación humana exigida por la política comercial.
6. Los controles de restauración y demás operaciones con separación obligatoria no se ejecutan en modo unipersonal sin aprobador y ejecutor distintos.

## 7. Umbrales iniciales: qué queda parametrizado y qué no

No se asignan montos, cantidades, ventanas ni porcentajes sin una decisión comercial sustentada. Para habilitar cada regla antes de producción, la plataforma debe exigir una configuración completa:

- operación y permiso canónico;
- disparador y métrica/base de cálculo;
- moneda ISO 4217 o unidad base cuando corresponda;
- umbral y operador de comparación (por defecto >=);
- ventana/clave anti-fraccionamiento, si aplica;
- mínimo de aprobadores y separación de actores;
- sucursal/alcance de aprobación;
- expiración y política de revalidación;
- vigencia y versión;
- comportamiento de denegación/fail closed.

Si una regla se marca como condicional y no tiene los parámetros necesarios, no puede publicarse ni quedar activa. Si la plataforma exige aprobación siempre, se expresa como disparador `state_transition` sin umbral numérico.

## 8. Casos de aceptación mínimos

1. Importe exactamente igual al umbral: aprobación requerida.
2. Importe menor: no se activa ese umbral, pero siguen vigentes los controles inferiores y la auditoría.
3. Dos monedas diferentes: no se comparan ni agregan.
4. Umbral sin moneda/unidad: no se publica la regla y se bloquea la operación protegida.
5. Operaciones fraccionadas relacionadas: el agregado activa el umbral.
6. Reintento idempotente con mismo hash: no suma dos veces ni consume dos aprobaciones.
7. Misma clave con hash distinto: conflicto no aprobable.
8. Aprobador igual al ejecutor con varios roles: denegar.
9. Aprobador revocado o fuera de sucursal antes de confirmar: denegar.
10. Cambio de línea, importe, contraparte, sucursal, destino, moneda o contenido: invalidar aprobación.
11. Aprobación expirada o consumida: denegar.
12. Restauración: solicitante, aprobador y ejecutor son actores distintos.
13. Comercio unipersonal intenta operación con segundo actor obligatorio: queda pendiente/bloqueada; no se genera aprobador ficticio.
14. Comercio unipersonal publica política más estricta: permitir solo con diff verificado, autenticación reciente, motivo y auditoría.
15. Intento de relajar política de plataforma: rechazar publicación.
16. WhatsApp: cambiar contenido o destinatario después de aprobar exige nueva aprobación individual.
17. Worker intenta aprobar o saltar control: denegar.
18. Caída del motor o falta de configuración: fail closed para operaciones protegidas.

## 9. Pendientes de cierre antes del DDL

1. Aprobar valores comerciales por operación, moneda/unidad y ventana anti-fraccionamiento.
2. Completar el cotejo de campos de aprobación existentes contra los campos mínimos de la sección 5 y definir alteraciones puntuales en cada diccionario físico.
3. Definir formalmente el flujo de emergencia de plataforma, si el producto lo necesita; no es necesario para el flujo ordinario y no puede convertirse en bypass.
4. Resolver cualquier regla de dos aprobadores humanos si una futura operación la exige; ningún permiso actual la impone universalmente.
5. Incorporar reglas al inventario, constraints, FK compuestas, índices, triggers, grants y RLS; implementar y probar concurrencia, locks, idempotencia y rollback.

**Límite:** esta matriz es especificación documental. No crea tablas, DDL, servicios, endpoints, workers ni motor desplegado. No habilita operaciones productivas.


## 10. Cotejo físico de campos existentes

La reutilización de solicitante/aprobador/ejecutor y las extensiones mínimas por entidad se detallan en [COTEJO_FISICO_CAMPOS_APROBACION_POR_DOMINIO.md](COTEJO_FISICO_CAMPOS_APROBACION_POR_DOMINIO.md). Se preservan los expedientes tipados existentes; no se agrega una tabla universal. Los anclajes tipados y las relaciones con ledgers de cancelación de venta/reversión de pago quedaron definidos en `CONTRATOS_TIPADOS_REVERSOS_VENTA_Y_PAGO_PROVEEDOR.md` y §13 de la matriz relacional. Los permisos de ejecución y aprobación se separaron en el catálogo. Antes del DDL siguen pendientes la evidencia autoritativa de entrega/retirada, umbrales por operación, valores iniciales y reglas completas por dominio.
