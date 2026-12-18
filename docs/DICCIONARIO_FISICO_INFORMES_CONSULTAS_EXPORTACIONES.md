# Diccionario físico — informes, consultas y exportaciones

**Estado:** especificación física preliminar para revisión; no es DDL ejecutable ni implementación.
**Dependencias:** `MODELO_DE_DATOS.md`, `MATRIZ_ENTIDADES_POSTGRESQL.md`, `INVENTARIO_FISICO_Y_PERFILES_RLS.md`, `MATRIZ_ROLES_PERMISOS.md`, `MATRIZ_POLITICAS_RLS.md`, `SEGURIDAD_AUTENTICACION_SESIONES_RLS.md` y los diccionarios físicos de ventas/clientes/cobros, compras/proveedores, inventario, catálogo/precios/costos, cajas/fondos y Club de Beneficios.
**Alcance:** catálogo lógico de informes, contratos de consulta, filtros y períodos, agregaciones por sucursal y comercio, ejecución, exportación, archivos, permisos, RLS, auditoría, consistencia histórica y criterios de aceptación.
**Fuera de alcance:** DDL/migraciones, motor de reportes elegido, plantillas visuales finales, programación recurrente de informes, envío automático a terceros, contabilidad fiscal y dashboards analíticos externos.

## 1. Principios de diseño

1. Los informes son consultas de lectura sobre documentos, eventos y ledgers de los dominios. No constituyen una fuente financiera, de stock o de puntos independiente.
2. Cada informe debe tener código estable, versión de definición, descripción, dominio, permisos de consulta y exportación, filtros admitidos, granularidad y reglas de agregación.
3. La autorización se aplica antes de leer y agregar datos. Nunca se recuperan todas las sucursales para filtrarlas solamente en la interfaz.
4. El alcance de sucursal del usuario se calcula desde su membresía, permisos y asignaciones vigentes. La sucursal enviada como filtro no amplía ese alcance.
5. Un informe consolidado es una agregación de operaciones identificables del mismo comercio; no fusiona cajas, fondos, existencias, obligaciones ni ledgers que deban conservar su sucursal.
6. La consulta y la exportación son acciones distintas. Ver un informe no concede permiso para exportarlo, descargarlo, compartirlo ni consultar su versión consolidada.
7. Los documentos y movimientos confirmados conservan snapshots históricos. Los informes históricos no recalculan ventas, compras, costos, precios, tasas, medios de pago o reglas del Club con valores actuales.
8. Toda consulta debe ser reproducible en cuanto a definición, parámetros, alcance y corte de datos. Cuando una fuente admite correcciones compensatorias, la consulta refleja el estado contabilizado al corte y mantiene la trazabilidad del original y su reversión.
9. Las consultas no modifican saldos ni generan movimientos comerciales. Los procesos de mantenimiento de proyecciones o cachés no se exponen como acciones de informe.
10. La generación, descarga y acceso sensible quedan sujetos a auditoría, minimización de datos y controles de rendimiento.

## 2. Catálogo funcional de informes

El catálogo inicial será una definición versionada en código/configuración controlada por plataforma. No se propone una tabla editable `report_definitions` en v1: permitir que cada comercio altere fórmulas, permisos o consultas elevaría el riesgo de seguridad y de divergencia contable. Las personalizaciones futuras deberán ser declarativas y validadas.

Cada código de informe define: nombre y propósito, versión, fuentes autorizadas, dimensiones, métricas, filtros, fechas aplicables, granularidad, reglas de inclusión/exclusión, permisos, formatos disponibles, sensibilidad de columnas y pruebas de conciliación.

### 2.1 Familias y contenido mínimo

| Familia | Informes/consultas iniciales | Fuentes y criterio principal |
|---|---|---|
| Ventas | Resumen de ventas; detalle por documento/renglón; ventas por producto, categoría, cliente y sucursal; descuentos y devoluciones | `sales`, `sale_items`, snapshots y devoluciones. Distinguir importe bruto, descuentos, neto y reversos; no tratar cobros como ventas. |
| Compras | Resumen y detalle de compras; recepciones pendientes/parciales; compras por proveedor, producto y sucursal; devoluciones | `purchases`, renglones, recepciones aceptadas y devoluciones. Confirmación de compra y recepción física son hechos separados. |
| Stock e inventario | Existencias a fecha; disponible/reservado; movimientos; mínimos y reposición; transferencias en tránsito; inventarios físicos y diferencias | Saldos/proyecciones reconciliables con `inventory_movements`, reservas, conteos y transferencias. Mostrar unidad base y snapshots de conversión. |
| Costos y precios | Lista vigente e historial; cambios de precios; costos por producto/sucursal; evolución y valorización de stock; margen estimado | Versiones de precios, excepciones de sucursal, snapshots de venta y eventos de costo. Costos y márgenes requieren permiso específico. |
| Clientes y cuenta corriente | Ficha/historial comercial; estado de cuenta; deuda vigente y vencida; límites y promesas de pago | Cliente compartido, obligaciones, cobros, aplicaciones, créditos y promesas. Separar recibo/cobro de aplicación. |
| Proveedores | Cuenta corriente; obligaciones; pagos y aplicaciones; créditos; recepciones y devoluciones | Obligaciones, pagos, aplicaciones y ledger de crédito. La cuenta es consolidada por proveedor, con sucursal de origen/pago visible. |
| Caja y fondos | Movimientos de efectivo; sesiones y cierres; arqueos/diferencias; gastos; fondos; liquidaciones de operadores | Ledgers separados de efectivo y fondos; liquidaciones y acreditaciones son eventos distintos. |
| Club de Beneficios | Socios y categorías calculadas; acreditaciones; canjes; vencimientos; reversos; saldo y movimientos | Ledger, lotes y consumos FEFO. Saldo compartido por comercio; movimientos atribuidos a sucursal. |
| Auditoría y seguridad | Eventos; accesos sensibles; autorizaciones; denegaciones; exportaciones; alertas y atención | `audit_events` y entidades de alertas. Solo lectura y permiso específico de auditoría. |
| SaaS y operación | Estado de suscripción y eventos; importaciones; sincronización y conflictos; actividad operativa | Solo datos que el rol comercial puede consultar; no exponer información interna de otros tenants ni secretos de plataforma. |

El informe de deuda vencida y el estado de cuenta individual son requisitos funcionales ya confirmados y forman parte de la familia de clientes/cuenta corriente. Los informes de Club respetan el diccionario físico del Club; no duplican su saldo ni sus movimientos.

## 3. Parámetros normalizados y alcance

### 3.1 Parámetros comunes

Toda ejecución registra, según corresponda:

- `business_id`, actor/membresía solicitante y contexto de autorización.
- Código y versión del informe.
- Fecha desde/hasta, zona horaria efectiva y criterio temporal aplicado.
- Alcance: sucursal individual, conjunto explícito de sucursales autorizadas o comercio consolidado.
- Filtros tipados: estado, producto, categoría, cliente, proveedor, usuario, medio de pago, caja/cuenta, moneda y demás dimensiones admitidas por el informe.
- Agrupación, orden, columnas solicitadas, paginación y límites.
- Fecha/hora de solicitud, fecha/hora de corte de datos, estado y correlación.
- Formato de salida y configuración de presentación cuando exista exportación.

No todos los informes admiten todos los filtros. El catálogo valida el esquema de parámetros y rechaza filtros desconocidos, tipos inválidos, rangos invertidos, sucursales fuera del alcance y combinaciones incompatibles. Los identificadores se validan contra el mismo tenant.

### 3.2 Fechas, zona horaria y cortes

- Los instantes se almacenan en UTC. La interpretación de períodos comerciales usa la zona IANA del comercio; si la sucursal tiene zona propia válida, solo se utiliza cuando el informe declara explícitamente que opera con calendario local de sucursal.
- Para rangos de fechas locales, el inicio es inclusivo y el final se implementa como límite exclusivo del día siguiente en la zona horaria efectiva. Evitar límites artificiales como 23:59:59.999.
- La consulta registra qué fecha utiliza: fecha efectiva del documento/movimiento, fecha de contabilización/confirmación del servidor, vencimiento o fecha de recepción, según el dominio.
- Se conservan por separado fecha de ocurrencia declarada, fecha del dispositivo cuando aplique, recepción del servidor y contabilización autoritativa. La hora del dispositivo no gobierna cortes financieros ni de mora.
- Los informes “a fecha” calculan el estado con eventos contabilizados hasta un corte server-side inequívoco. Los informes por período definen expresamente si filtran por fecha de contabilización o por fecha efectiva.
- Un informe histórico debe poder distinguir operaciones registradas tarde, eventos offline aceptados después, anulaciones, devoluciones y ajustes compensatorios, sin reescribir el corte ya emitido.
- El saldo inicial de un período se reconstruye con movimientos contabilizados anteriores al inicio; el saldo final equivale a saldo inicial más débitos y créditos del período, según la convención del dominio.

### 3.3 Sucursal individual y consolidado

- El modo `branch` exige una sucursal dentro del alcance autorizado.
- El modo `selected_branches` solo admite el subconjunto autorizado explícitamente para el usuario y para ese informe.
- El modo `business_consolidated` requiere permiso consolidado específico y alcance sobre todas las sucursales que integran el resultado.
- No se infiere permiso consolidado por pertenecer al comercio, por tener acceso a un cliente compartido ni por poder consultar el saldo general.
- Las operaciones comunes del comercio (por ejemplo, catálogo) no se duplican artificialmente por sucursal. Los informes deben separar dimensiones globales de eventos originados en una sucursal.
- Un resultado consolidado conserva, cuando corresponda, la dimensión de sucursal de origen y permite desglosar el total sin volver a sumar filas de detalle ya incluidas.

## 4. Reglas de cálculo y conciliación por dominio

### 4.1 Ventas, cobros y cuenta corriente de clientes

- Venta, obligación, cobro, componente de pago, aplicación, crédito y movimiento de caja son hechos separados. No sumar el cobro a la venta como si fueran ingresos comerciales duplicados.
- Los informes de ventas se basan en documentos de venta y renglones; presentan descuentos e impuestos administrativos según snapshots, y muestran devoluciones/anulaciones como eventos relacionados.
- El informe de deuda vencida muestra cliente, documento/obligación, saldo pendiente, fecha de vencimiento, fecha efectiva de inicio de mora, días de atraso y sucursal de origen. El total consolidado del cliente se calcula una sola vez y solo con permiso consolidado.
- La mora utiliza el plazo y gracia snapshot de cada obligación, días corridos y zona horaria del comercio. El corte y la fecha actual provienen del servidor.
- El estado de cuenta incluye saldo inicial, movimientos cronológicos del período, débitos/créditos, importes originales y aplicados, saldo pendiente, vencimiento, estado vencido/no vencido y sucursal de origen/ejecución.
- Un cobro distribuido entre varias obligaciones aparece como un único hecho de cobro y como aplicaciones separadas. No multiplicar el total cobrado por el número de obligaciones.
- Los créditos a favor del cliente, incluidos los originados en devoluciones, se consultan desde su ledger y se distinguen de cobros y saldos de caja. No son reembolsos ni transferencias de efectivo.

### 4.2 Compras, proveedores y gastos

- Distinguir documento de compra, recepción física aceptada, obligación financiera, pago, aplicación y crédito de proveedor.
- El informe de stock/costos solo considera recepción aceptada para el efecto físico y de costo; una compra confirmada sin recepción no incrementa existencias.
- Los pagos a proveedores pueden cubrir obligaciones de distintas sucursales. Presentar pago y aplicaciones sin duplicar el importe del pago.
- Los gastos del comercio se asignan a sucursal solo cuando existe distribución explícita y documentada. No repartirlos por partes iguales ni inferir sucursal.
- Las devoluciones a proveedor, notas/ajustes financieros y salidas físicas se muestran como eventos vinculados pero separados.

### 4.3 Inventario y transferencias

- `inventory_movements` es la fuente histórica de cambios confirmados; `inventory_balances` es proyección conciliable, no una segunda fuente de verdad.
- Existencia física, cantidad reservada, disponible y mercadería en tránsito son métricas diferentes. Disponible se deriva de existencia menos reservas activas; tránsito no se suma al stock de una sucursal.
- El informe consolidado de existencias suma existencias de sucursales autorizadas; no suma de nuevo los productos compartidos ni convierte tránsito en stock disponible.
- Transferencias se muestran con origen, destino, despacho, recepción, cantidades parciales y diferencias. Una transferencia no es compra ni venta.
- El inventario físico compara conteo con saldo teórico al mismo corte. Las diferencias solo impactan el stock después del ajuste aprobado y contabilizado.
- La consulta histórica usa movimientos y snapshots de unidad/factor; no aplica conversiones actuales retroactivamente.

### 4.4 Costos, precios y rentabilidad

- El método de costo vigente para cada período se determina por la política versionada del comercio; el costo efectivo y su historial son independientes por sucursal.
- Informes históricos de ventas usan costo snapshot de la venta y los eventos de regularización relacionados cuando el informe declara expresamente una vista de costo conciliado. No recalculan el costo histórico con el costo actual.
- El costo actual se obtiene de estado/eventos de costo reconstruibles, según el método configurado. La valuación de stock se concilia con inventario y eventos de costo.
- El precio histórico es el realmente aplicado y snapshot de documento; el precio vigente es una consulta al catálogo/versiones actuales. No intercambiarlos.
- “Margen” y “rentabilidad” deben indicar fórmula y base (por ejemplo, margen bruto sobre venta neta o recargo sobre costo); no usar los términos como equivalentes.
- El acceso a costo, margen y rentabilidad es independiente del permiso de consultar ventas o productos. Exportar estas columnas exige permiso equivalente.

### 4.5 Caja, fondos y liquidaciones

- Efectivo físico y fondos bancarios/electrónicos se consultan desde ledgers separados. No se suman en un único saldo de caja.
- Cada cobro/pago tiene un efecto financiero por componente. La aplicación de un pago a una obligación no crea otro ingreso de caja/fondos.
- Las cuentas de operadores/clearing no equivalen a fondos bancarios acreditados. Una liquidación, sus ajustes y la acreditación bancaria son eventos diferenciados.
- El arqueo compara importe teórico y contado al corte. El conteo no modifica saldo; solo un ajuste aprobado genera movimiento compensatorio.
- Los cierres conservan snapshot y corte. Movimientos procesados posteriormente no reescriben el cierre original; se muestran en el período/evento correspondiente.
- Los informes consolidados muestran subtotales por sucursal, caja, cuenta y clasificación financiera; no autorizan movimientos entre ellas.

### 4.6 Club de Beneficios

- Los puntos se calculan desde el ledger y lotes; no se mantiene un saldo de informe editable ni se vuelve a acreditar al consultar.
- Los saldos por socio son compartidos por comercio. Un informe por sucursal atribuye los movimientos a la sucursal de origen, pero no presenta el saldo total compartido como si perteneciera íntegramente a cada sucursal.
- Los canjes respetan consumos FEFO; vencimientos, reversiones y débitos por saldo negativo se incluyen como movimientos distintos.
- El saldo a fecha se reconstruye con créditos, débitos, expiraciones, consumos y compensaciones; no sumar acreditaciones brutas como saldo disponible.
- Las ventas offline solo aparecen como acreditación Club después de aceptación del servidor, según la regla del diccionario Club.

### 4.7 Auditoría y datos sensibles

- Las consultas de auditoría incluyen actor, membresía, fecha/hora de servidor, comercio, sucursal/alcance, acción, recurso, resultado y filtros autorizados.
- La lectura de auditoría no habilita acceso al documento comercial subyacente. Se muestran referencias y metadatos mínimos.
- Los accesos sensibles, denegaciones relevantes, generación/descarga de exportaciones y consultas del propio historial de auditoría quedan auditados según las reglas comunes.
- No incluir contraseñas, tokens, secretos ni payloads sensibles completos en parámetros, registros de ejecución, archivos o auditoría.

## 5. Entidades físicas y responsabilidades

Se reutilizan las entidades ya presentes en la matriz maestra:

### 5.1 `report_runs` — ejecución de consulta/informe

**Ámbito:** X/T (proceso tenant-scoped). Una fila representa una solicitud lógica de informe, con o sin exportación.

Campos funcionales mínimos:

- `id`, `business_id`, código estable del informe y versión de definición.
- Actor solicitante: `user_id` y `membership_id`; dispositivo/origen técnico nullable cuando aplique.
- Sucursal de contexto nullable y modo de alcance (`branch`, `selected_branches`, `business_consolidated`).
- Parámetros/filtros normalizados y validados; lista exacta de sucursales incluidas o referencia inmutable a ese conjunto.
- Zona horaria y moneda de presentación aplicables.
- Fecha/hora de solicitud, inicio, finalización y corte de datos del servidor.
- Estado controlado: `queued`, `running`, `completed`, `failed`, `cancelled`, `expired`.
- Conteo de filas, resumen de resultado y error técnico saneado; no almacenar resultados sensibles completos si pueden reconstruirse de forma segura.
- Clave de correlación/idempotencia y metadatos de paginación/consistencia cuando correspondan.

Reglas:

- La ejecución valida permiso de consulta del código de informe, permiso de acceso a cada dimensión sensible y alcance de sucursales antes de consultar.
- El actor y tenant se derivan de contexto confiable; no se aceptan como autoridad desde parámetros del cliente.
- La definición del informe se resuelve por código y versión publicada; no se permite enviar SQL, expresiones o nombres de columnas arbitrarios.
- La lista de sucursales queda fijada al iniciar. Una revocación posterior impide nuevas páginas/descargas si el usuario ya no está autorizado; no concede acceso perpetuo por haber iniciado una ejecución.
- Una ejecución repetida por reintento con la misma clave no duplica trabajos ni exportaciones; una nueva solicitud intencional usa nueva clave.
- Una ejecución fallida no produce archivo descargable válido. El error público no revela SQL, nombres internos, secretos ni datos de otros tenants.
- Para consultas paginadas, cursor y orden deben ser deterministas y estar ligados a la ejecución/corte.

### 5.2 `report_exports` — artefacto exportado

**Ámbito:** X/T. Cada fila representa un artefacto derivado de una ejecución concreta.

Campos funcionales mínimos:

- `id`, `business_id`, `report_run_id`.
- Formato controlado: `pdf`, `xlsx` o `csv`; CSV se admite como formato técnico adicional, sin reemplazar impresión/PDF/Excel aprobados.
- Referencia privada a `stored_files` u objeto equivalente; nombre seguro, MIME, tamaño, hash y versión.
- Estado: `queued`, `generating`, `ready`, `failed`, `expired`, `revoked`.
- Fecha/hora de creación, disponibilidad, expiración y revocación; actor solicitante y worker generador.
- Metadatos de presentación: moneda, zona horaria, locale, columnas, orientación/página cuando aplique y resumen de filtros.
- Resultado de validación de integridad y correlación de generación.

Reglas:

- Un archivo se asocia a una única ejecución y hereda tenant, actor, período, filtros, corte y sucursales incluidas; no se reconstruyen parámetros desde el cliente al descargar.
- Los objetos son privados. No se exponen buckets públicos ni URLs permanentes.
- La descarga requiere autorización vigente, pertenencia al tenant, permiso de exportación del informe y alcance sobre las sucursales/columnas del artefacto.
- El identificador o URL no constituye autorización. Los enlaces temporales, si se usan, serán de vida corta, emitidos tras validar permiso y revocables por el servicio.
- Hash y tamaño permiten verificar integridad; el nombre del archivo no contiene datos personales, financieros ni secretos.
- Un archivo expirado o revocado no puede descargarse. La retención del archivo no modifica la retención indefinida de auditoría.
- La generación fallida no deja un artefacto parcialmente accesible; el objeto temporal se elimina mediante proceso controlado y auditable.

### 5.3 `account_statement_exports` — snapshot especializado del estado de cuenta

Se conserva como entidad especializada ya incluida en la matriz maestra, sin crear una segunda copia de archivo ni un segundo motor de exportación.

- Representa el snapshot de negocio del estado de cuenta: cliente, período, saldo inicial, movimientos incluidos, saldo final, corte, sucursales, filtros y referencia a la ejecución común.
- Debe vincularse a `report_runs` mediante FK tenant-safe y a `report_exports` cuando exista un archivo PDF/Excel/CSV.
- No almacena credenciales ni URL pública. El contenido o detalle congelado se protege con el mismo tenant y alcance sensible de cuenta corriente.
- Si la consulta se realiza solo en pantalla y no se solicita un artefacto, no se crea una exportación ficticia.
- No debe existir duplicación de archivos entre esta entidad y `report_exports`; el snapshot especializado guarda datos de estado de cuenta y `report_exports` gestiona el archivo descargable.

### 5.4 Catálogo lógico, sin tabla editable en v1

El catálogo de informes será versionado y desplegado con la aplicación. Cada versión define esquema de parámetros, fuentes, permisos, columnas, fórmulas, formatos, límites y pruebas. Un informe deshabilitado o retirado no elimina ejecuciones ni archivos históricos sujetos a retención.

No se propone `report_schedules` en v1: la programación recurrente y distribución automática no fueron aprobadas como requisito operativo. Tampoco se agrega `report_export_events` en esta etapa: los cambios de estado se conservan en `report_exports` y los accesos/acciones relevantes se registran en `audit_events`, evitando un historial duplicado. Si el volumen o la necesidad de reconstrucción exige un ledger específico, se revisará antes del DDL.

## 6. Seguridad, permisos y RLS

### 6.1 Permisos atómicos

El catálogo de permisos debe distinguir, como mínimo:

- Consultar cada informe por código o familia.
- Consultar datos consolidados del comercio.
- Exportar cada informe y formato.
- Descargar un artefacto previamente generado.
- Consultar columnas sensibles de costos/márgenes, datos de contacto, cuentas corrientes, fondos, Club y auditoría.
- Consultar/exportar auditoría mediante permiso específico.

Los permisos generales de “informes” no sustituyen permisos sensibles del dominio. Por ejemplo, tener permiso de consulta de ventas no implica consultar costos o margen; consultar socios no implica historial global; consultar auditoría no implica acceder a datos comerciales subyacentes.

### 6.2 RLS y autorización de sucursal

- `report_runs`, `report_exports` y `account_statement_exports` llevan `business_id` y FK compuestas tenant-safe.
- RLS limita tenant y actor/miembros autorizados según el propósito. La API valida permiso atómico, código de informe, dimensiones sensibles y alcance de sucursal.
- Los workers reciben un ID de trabajo validado, recuperan tenant/actor desde registro confiable y establecen contexto transaccional local. No aceptan `business_id`, `user_id` o lista de sucursales arbitrarios en el payload como autoridad.
- La consulta consolidada filtra el conjunto de sucursales permitido antes de agregar; el acceso a sucursal no autorizada se deniega incluso si el usuario conoce su UUID.
- Vistas, funciones y vistas materializadas no pueden evadir RLS ni exponer datos cruzados. Preferir agregados segregados por tenant y refrescos con rol técnico controlado.
- El acceso al archivo vuelve a validar autorización vigente; la autorización de generación no es una concesión permanente de descarga.
- Los objetos de almacenamiento son privados y se acceden por backend con control de tenant, permisos y expiración.

### 6.3 Auditoría

Registrar como mínimo:

- Solicitud de consulta y resultado (permitida/denegada), informe y versión, actor/membresía, fecha/hora servidor, filtros normalizados, período, corte y sucursales/alcance.
- Generación, fallo, expiración y revocación de exportación, formato, tamaño/hash y referencia de ejecución.
- Intentos de descarga permitidos/denegados, actor, recurso, tenant, alcance y resultado.
- Consultas de columnas o familias sensibles según política de auditoría de acceso sensible.

Los eventos se anexan a `audit_events`, son inmutables y se conservan indefinidamente conforme a la política existente. Los metadatos deben minimizar datos personales y no copiar el contenido completo del informe al evento. No se registran tokens, URL firmadas ni secretos.

## 7. Rendimiento, límites y consistencia

- Las consultas de pantalla usan paginación determinista, filtros obligatorios cuando el volumen lo exige, límites máximos de rango/filas y timeout configurable.
- Los informes pequeños pueden ejecutarse sincrónicamente. Los de gran volumen se encolan y pasan a `report_runs` con estado; el umbral se definirá mediante pruebas de carga, no se fija arbitrariamente en esta etapa.
- La exportación grande se genera de forma asíncrona. La UI muestra estado y permite consultar el resultado cuando esté listo, sin mantener una transacción abierta durante la generación.
- El worker limita memoria, duración, filas y tamaño de archivo; ante exceso solicita filtros más acotados o divide el trabajo mediante paginación/cursor seguro.
- Los índices se diseñan a partir de consultas reales: tenant, sucursal, fecha de contabilización/ocurrencia, estado y claves de relación. Evitar índices indiscriminados en JSON o columnas de baja selectividad.
- Las agregaciones se calculan sobre fuentes autoritativas o proyecciones reconciliables. Una caché/materialización debe declarar fecha de refresco y retraso; no presentarse como dato en tiempo real si no lo es.
- El aislamiento de lectura debe garantizar que todas las páginas de una ejecución correspondan al mismo corte lógico. Elegir snapshot consistente o corte por secuencia/versión por dominio; no mezclar páginas de instantes incompatibles.
- Una nueva exportación se identifica con su ejecución y versión de definición. No se sobrescribe silenciosamente un archivo anterior.
- La moneda funcional y sus reglas de presentación se snapshottean. No convertir ni reexpresar operaciones históricas por cambios posteriores de configuración.

## 8. Formatos y presentación

- **Impresión:** vista preparada para impresión desde la interfaz; debe respetar el mismo conjunto de filas, columnas, filtros y totales de la consulta.
- **PDF:** documento legible con título, comercio, sucursal/alcance, período, fecha/hora de generación, corte de datos, moneda, filtros y paginación.
- **Excel (XLSX):** hojas y columnas tipadas; fechas/horas y valores numéricos preservados como datos, no solo texto; totales y filtros visibles. Evitar fórmulas ejecutables no confiables y contenido que permita inyección de fórmulas.
- **CSV:** formato adicional de intercambio cuando esté habilitado; codificación, separador, decimal y escape documentados. Sanitizar celdas que puedan interpretarse como fórmulas al abrir en hojas de cálculo.
- Todos los formatos deben identificar zona horaria, moneda, unidades, criterios de corte y filtros. No truncar silenciosamente filas ni ocultar columnas requeridas para interpretar totales.
- El formato de presentación no altera precisión interna ni reglas de redondeo del dominio.

## 9. Retención y ciclo de vida

- Las ejecuciones y artefactos tendrán políticas de retención diferenciadas y configurables por plataforma, respetando requisitos legales y contratos. No se fija aquí una duración arbitraria para archivos.
- La expiración de un archivo elimina o invalida el objeto privado tras verificar referencias y obligaciones de retención; no elimina el registro de ejecución ni los eventos de auditoría.
- La retención de `audit_events` es indefinida conforme a decisión ya documentada, aun si el archivo deja de estar disponible.
- Una baja/suspensión de usuario, membresía o comercio impide nuevas consultas/descargas ordinarias según política de suscripción; no borra historia ni el registro de exportaciones.
- Los backups cubren metadatos y objetos conforme a política de recuperación. La restauración tenant-level debe preservar integridad entre `report_exports`, `stored_files` y referencias.

## 10. Casos de aceptación mínimos

1. Un usuario de un tenant no puede consultar ni exportar datos de otro tenant, ni siquiera con UUID conocido.
2. Un usuario limitado a sucursal A no ve filas de B en pantalla, paginación, PDF, XLSX ni CSV.
3. Un informe consolidado solo incluye sucursales expresamente autorizadas y requiere permiso consolidado.
4. Un usuario con permiso de consulta pero sin permiso de exportación puede consultar, pero no generar/descargar archivos.
5. Un usuario sin permiso de costos no obtiene costo/margen por columnas, exportación, API, vista ni caché.
6. La descarga vuelve a validar membresía, permiso, alcance y vigencia; un enlace antiguo o revocado no permite acceso.
7. Una consulta de deuda vencida coincide con obligaciones, aplicaciones y regla snapshot de vencimiento/gracia; no duplica pagos ni saldos consolidados.
8. Un estado de cuenta cumple saldo inicial + movimientos = saldo final y conserva cobros separados de sus aplicaciones.
9. Informes de caja distinguen efectivo, fondos, clearing y liquidaciones; el mismo componente financiero no se duplica.
10. Informes de inventario distinguen existencia, reservado, disponible y tránsito; un conteo sin ajuste aprobado no cambia stock.
11. Informes del Club concilian con ledger/lotes, respetan FEFO y no duplican el saldo compartido al agrupar por sucursal.
12. Un informe histórico mantiene precio/costo/regla snapshot aunque cambie el catálogo o la configuración vigente.
13. PDF, XLSX, CSV y pantalla presentan totales equivalentes, filtros y cortes idénticos.
14. Reintentar la misma solicitud idempotente no duplica ejecución ni archivo; una nueva solicitud genera un artefacto distinto.
15. Una generación fallida o expirada no permite descargar un archivo parcial.
16. Consultas, exportaciones y descargas sensibles generan auditoría inmutable, sin secretos ni contenido sensible innecesario.
17. Las páginas de una ejecución no mezclan cortes de datos incompatibles.
18. Los límites de tiempo, filas y tamaño se aplican sin pérdida silenciosa ni degradación de otros tenants.

## 11. Pendientes de cierre antes del DDL

- Aprobar catálogo exacto de informes v1, columnas, métricas, fórmulas y granularidad por código.
- Resolver el conjunto final de permisos atómicos por informe, familia, columna sensible y formato.
- Definir la estrategia técnica de snapshot consistente/corte por dominio y paginación para lecturas extensas.
- Definir umbrales de ejecución sincrónica/asíncrona, timeout, filas, tamaño, concurrencia y cuotas mediante pruebas de carga.
- Definir proveedor/arquitectura de almacenamiento privado, URLs temporales, cifrado, retención de artefactos y restauración.
- Definir plantillas PDF/XLSX/CSV, locales, formato decimal/fecha y protección frente a inyección de fórmulas.
- Confirmar integración física de `account_statement_exports` con `report_runs` y `report_exports` y revisar FK/constraints.
- Definir índices concretos y predicados RLS por tabla, incluyendo acceso de workers y descargas.
- Definir política legal/contractual de retención de archivos y datos personales, sin contradecir la conservación indefinida de auditoría ya acordada.
- Crear pruebas automatizadas de conciliación, seguridad, aislamiento, concurrencia, paginación y consistencia de exportaciones.

No se incorporan informes programados ni envíos recurrentes automáticos a v1. No se inventan fórmulas de rentabilidad, reglas fiscales ni métricas no aprobadas: cada indicador deberá tener definición verificable antes del DDL.

## 12. Documentos relacionados

- `MODELO_DE_DATOS.md`
- `MATRIZ_ENTIDADES_POSTGRESQL.md`
- `INVENTARIO_FISICO_Y_PERFILES_RLS.md`
- `MATRIZ_ROLES_PERMISOS.md`
- `MATRIZ_POLITICAS_RLS.md`
- `SEGURIDAD_AUTENTICACION_SESIONES_RLS.md`
- Diccionarios físicos de ventas/clientes/cobros, compras/proveedores, inventario, catálogo/precios/costos, cajas/fondos y Club de Beneficios.

**Estado final:** especificación física preliminar. No crea tablas, migraciones, consultas SQL, informes funcionales ni archivos descargables en producción.

## 12. Cierre físico relacional de archivos, ejecuciones y exportaciones

La revisión [REVISION_FISICA_RELACIONAL_ARCHIVOS_INFORMES_EXPORTACIONES.md](REVISION_FISICA_RELACIONAL_ARCHIVOS_INFORMES_EXPORTACIONES.md) identifica 16 hallazgos FILE/REP y 34 casos de aceptación. Se mantienen las entidades existentes, pero antes del DDL deben cerrarse las claves y restricciones siguientes:

- `stored_files`: PK `(id)), UNIQUE `(business_id,id)), unicidad del objeto físico por proveedor/bucket/object key/versión y vínculo propietario tipado o FK concreta. El object key es opaco y nunca autorización.
- `report_runs`: PK `(id)), UNIQUE `(business_id,id)) y UNIQUE `(business_id,idempotency_key)); actor/membresía tenant-safe; definición, parámetros, corte y alcance inmutables.
- `report_exports`: FK compuestas a ejecución y archivo del mismo tenant; clave idempotente propia. La misma ejecución puede producir distintos formatos o una nueva solicitud explícita, sin sobrescritura silenciosa.
- `account_statement_exports`: FK compuestas a cliente y ejecución; cuando hay archivo, la FK debe demostrar que el artefacto corresponde a la misma ejecución, no solo al mismo tenant. NULL de exportación solo para consulta en pantalla.
- Los estados de ejecución y artefacto son independientes. Un run completado puede tener una exportación fallida. `ready` exige objeto verificado.
- Los snapshots de sucursales se validan en servidor, se conservan inmutables y no conceden acceso permanente; cada página, impresión y descarga revalida permisos actuales.
- Los cortes multifuente requieren snapshot DB consistente o manifiesto de watermarks/secuencias por dominio. Un timestamp aislado no garantiza reproducibilidad.
- Los workers necesitan claim/lease/heartbeat/reintentos idempotentes; se reutilizan las entidades existentes, sin cola paralela.
- La impresión queda sujeta a los mismos permisos de exportación y columnas sensibles para evitar eludir controles desde el navegador.
- Storage privado, metadatos y objeto tienen controles separados. Las URLs firmadas son capacidades portadoras; si no hay revocación inmediata del proveedor, se documenta el TTL residual o se usa proxy.

La expiración del binario no elimina la ejecución ni la auditoría. `stored_files` solo purga tras comprobar todas las referencias, dependencias de importación, holds legales y backups. La restauración valida manifiesto/hash entre base y objetos. Se mantienen pendientes proveedor/región, cifrado/llaves, antimalware, TTL, retención, watermarks, RLS SQL y pruebas. No es DDL ni implementación.


## 12. Aprobaciones condicionales de exportación

Cuando el volumen, sensibilidad o alcance active una regla, la aprobación se conserva en el registro tipado `report_exports`, no solo en `audit_events`. Debe vincular ejecución, filtros, sucursales, columnas, destinatario y hash del artefacto con solicitante, aprobador, versión/regla, vencimiento y consumo. La descarga vuelve a validar permiso y alcance vigentes; la aprobación no amplía el permiso ni convierte una URL en autorización. El cotejo físico se documenta en [COTEJO_FISICO_CAMPOS_APROBACION_POR_DOMINIO.md](COTEJO_FISICO_CAMPOS_APROBACION_POR_DOMINIO.md).
