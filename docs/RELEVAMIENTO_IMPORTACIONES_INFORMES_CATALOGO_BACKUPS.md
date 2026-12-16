# Relevamiento funcional — importaciones, informes, catálogo y copias de seguridad

**Proyecto:** NaturalGestion  
**Estado:** especificación funcional preliminar para validación.  
**Fuente de referencia:** auditoría estática de Natural Claus Android 0.20.7 (versionCode 38), archivo `NaturalClaus_Android_Proyecto(9).zip`.  
**Alcance objetivo:** SaaS multiempresa y multisucursal, con web y Android offline-first.

> Separación de fuentes: “Observado en Natural Claus” describe únicamente lo identificado en el código fuente examinado. “Propuesta para NaturalGestion” define el comportamiento recomendado y todavía no implementado. No se copiarán código, secretos, tokens, claves de firma ni mecanismos de publicación del proyecto Natural Claus.

---

## 1. Importaciones

### 1.1 Alcance desde la primera versión

NaturalGestion contemplará cuatro importaciones:

1. Productos y sus datos comerciales.
2. Clientes.
3. Proveedores.
4. Stock inicial por sucursal.

Se admitirán archivos Excel (.xlsx) y CSV. Cada tipo tendrá una plantilla descargable con encabezados, formatos y ejemplos. La importación deberá funcionar desde la web; Android podrá importar archivos cuando el dispositivo tenga acceso a ellos y guardar el resultado como operación pendiente de sincronización.

### 1.2 Importación de productos

**Campos propuestos para la plantilla:**

- Código interno o SKU (recomendado y único dentro del comercio).
- Código de barras (opcional).
- Nombre (obligatorio).
- Categoría.
- Descripción.
- Unidad base y unidad de venta.
- Costo unitario y moneda.
- Precio de venta o lista de precios.
- Presentaciones y precios específicos, si se utilizan.
- Indicador de seguimiento de stock.
- Estado activo/inactivo.
- Visibilidad en catálogo.
- Identificador externo de origen, si se importa desde otro sistema.

La plantilla no debe imponer kg, 500 g y 100 g como únicas presentaciones: NaturalGestion utilizará unidades y presentaciones configurables.

**Reglas de coincidencia:**

1. Si se informa SKU, se busca coincidencia exacta dentro del comercio.
2. Si no hay SKU, podrá utilizarse código de barras exacto.
3. Si tampoco hay identificador, el nombre normalizado sirve para advertir posibles coincidencias, pero no debe fusionar registros automáticamente.
4. Si dos filas del mismo archivo apuntan al mismo producto, se informa el conflicto y se solicita resolverlo.
5. Los productos nuevos se crean sin existencias; el stock se carga mediante el proceso separado de stock inicial.

**Actualización de productos existentes:**

- La vista previa indicará qué campos cambiarán y mostrará valor actual y valor importado.
- No se modificarán campos que la plantilla deje vacíos, salvo que el usuario elija explícitamente una modalidad de reemplazo que permita vaciarlos.
- No se cambiarán existencias desde la importación de productos.
- No se cambiarán ventas, compras ni precios históricos.
- Los cambios de costo y precio conservarán autoría, fecha y registro de auditoría.

### 1.3 Importación de clientes

**Campos propuestos:**

- Código externo (opcional).
- Nombre o razón social (obligatorio).
- Teléfono.
- Email.
- Dirección.
- Localidad y provincia.
- Identificación fiscal (opcional).
- Observaciones.
- Estado activo/inactivo.

Los clientes serán compartidos por el comercio y no se duplicarán por sucursal. La importación debe permitir relacionar el cliente con un identificador externo para futuras actualizaciones.

La coincidencia por teléfono o email puede señalar posibles duplicados, pero no debe fusionar clientes automáticamente. Si hay homónimos o datos contradictorios, se enviarán a revisión.

### 1.4 Importación de proveedores

**Campos propuestos:**

- Código externo (opcional).
- Nombre o razón social (obligatorio).
- CUIT/identificación fiscal (opcional).
- Contacto.
- Teléfono y email.
- Dirección, localidad y provincia.
- Condiciones comerciales y observaciones (opcionales).
- Estado activo/inactivo.

La agenda de proveedores será común al comercio. La sucursal receptora de cada compra se determina en la operación de compra, no en la ficha global del proveedor.

### 1.5 Carga de stock inicial por sucursal

Esta importación se realizará con una sucursal seleccionada de forma explícita. La plantilla incluirá:

- Código SKU o código de barras (preferido).
- Producto.
- Cantidad.
- Unidad de medida.
- Costo unitario inicial (opcional, sujeto a permiso y política de costos).
- Fecha efectiva.
- Motivo o referencia del inventario inicial.

**Reglas obligatorias:**

- La importación genera un lote de apertura de inventario para la sucursal seleccionada.
- No reemplaza directamente el saldo ni borra movimientos anteriores.
- Si ya existe stock, se advierte y se solicita confirmación del ajuste inicial o de la carga incremental.
- Las cantidades se convierten a la unidad base del producto con la precisión definida para esa unidad.
- Las cantidades negativas, unidades incompatibles y productos inexistentes se rechazan o se derivan a corrección; nunca se interpretan silenciosamente.
- Se registra un movimiento de inventario por producto, vinculado al lote, usuario, sucursal, fecha y motivo.
- Reintentar la misma importación no puede duplicar los movimientos: cada lote y fila tendrá una clave idempotente.
- La vista previa muestra saldo previo, cantidad a incorporar y saldo resultante estimado.

La importación de stock de una sucursal no afecta a ninguna otra sucursal del comercio.

### 1.6 Flujo común de importación

1. Seleccionar comercio y, cuando corresponda, sucursal.
2. Elegir tipo de importación y descargar plantilla.
3. Seleccionar archivo.
4. Detectar hoja y encabezados, o permitir mapear columnas.
5. Validar estructura, tipos, campos obligatorios, unidades, moneda y permisos.
6. Mostrar vista previa: filas nuevas, filas que se actualizarán, filas sin cambios, advertencias y errores.
7. Permitir descargar el detalle de errores para corregir el archivo.
8. Confirmar explícitamente la ejecución.
9. Procesar de manera transaccional por lote o en bloques controlados, con resultado inequívoco ante interrupciones.
10. Mostrar resumen y conservar el historial del lote.

**Estados sugeridos:** borrador, validando, listo para confirmar, procesando, completado, completado con observaciones, rechazado y cancelado.

**Registro mínimo por lote:** comercio, sucursal si aplica, tipo, nombre y huella del archivo, usuario, fechas, estado, cantidades procesadas, errores, advertencias y resultado. Por fila: número de fila, identificador relacionado, acción, estado y mensaje de validación.

No se almacenará el archivo completo indefinidamente por defecto. Se conservará el resultado y, si se habilita retención del archivo original, se aplicarán permisos y plazos de conservación.

### 1.7 Referencia observada en Natural Claus

El archivo `XlsxImport.kt` implementa un lector específico de XLSX y extracción de productos/precios. Busca encabezados como producto/nombre, costo, precio por kg, 500 g y 100 g; normaliza nombres sin acentos, en minúsculas y con espacios normalizados; detecta duplicados y elige entre filas duplicadas la que tiene más campos numéricos informados. La auditoría de la pantalla de importación también identificó vista previa, advertencias y actualización de costo/precios sin reemplazar stock.

Esta capacidad es más limitada que el alcance definido para NaturalGestion. No acredita importación de clientes, proveedores ni stock inicial por sucursal.

---

## 2. Informes

### 2.1 Objetivo y alcance

Los informes deben servir tanto para la gestión diaria de una sucursal como para el análisis consolidado del comercio. El sistema debe respetar el alcance de sucursales autorizado para cada usuario.

**Dimensiones generales de consulta:**

- Período y fechas.
- Comercio y una, varias o todas las sucursales autorizadas.
- Producto, categoría y proveedor.
- Cliente.
- Usuario responsable.
- Estado de operación o cobro.
- Caja, medio de pago y tipo de movimiento, cuando corresponda.

Los filtros seleccionados, la fecha/hora de generación, la zona horaria, la moneda y el alcance de sucursales deben quedar visibles en el informe exportado.

### 2.2 Catálogo inicial de informes

| Informe | Contenido principal |
|---|---|
| Ventas | Operaciones y renglones, cantidades, importes, descuentos y totales |
| Ventas cobradas y pendientes | Estado de cobro, pagos recibidos y saldos pendientes |
| Compras | Compras por proveedor, sucursal, productos, cantidades y costos |
| Gastos | Gastos generales y gastos asociados a compras |
| Resultado comercial | Ventas, costo de mercadería y gastos según reglas contables/gerenciales definidas |
| Productos y precios | Catálogo, unidades, presentaciones y precios vigentes |
| Valorización de stock | Existencias y valor según método de costo aprobado |
| Stock mínimo y reposición | Productos por debajo del mínimo o punto de reposición |
| Movimientos de inventario | Entradas, salidas, ajustes, transferencias y reversas |
| Historial de precios | Versiones, diferencias por producto, fecha y autor |
| Clientes | Actividad, compras e historial comercial |
| Proveedores | Compras y actividad por proveedor |
| Caja y medios de pago | Aperturas, cierres, ingresos, egresos y diferencias |
| Transferencias | Origen, destino, estado, cantidades y diferencias |
| Club de Beneficios | Socios, puntos, acreditaciones, débitos, vencimientos y canjes |

El informe “Resultado comercial” deberá diferenciarse de un balance contable o liquidación fiscal. No se presentará como informe contable certificado ni como cálculo impositivo sin un alcance fiscal específico.

### 2.3 Reglas de consolidación multisucursal

- Cada operación conserva su sucursal de origen.
- Un informe de una sucursal no incluye operaciones de otra.
- El informe consolidado suma las sucursales seleccionadas y autorizadas, sin mezclar sus saldos de caja o inventario.
- Los traslados entre sucursales no se contabilizan como compras ni ventas.
- Las devoluciones, anulaciones y reversas deben reflejarse con sus movimientos compensatorios.
- Los totales monetarios se agrupan por moneda; no se suman monedas distintas sin una regla de conversión explícita.
- La zona horaria determina los límites del período consultado.

### 2.4 Exportación y presentación

**Formatos propuestos:** PDF para lectura/impresión y XLSX/CSV para análisis y tratamiento posterior.

Las exportaciones deberán:

- Respetar exactamente los filtros y permisos de la consulta.
- Incluir encabezado del comercio, sucursal o alcance consolidado, período y fecha de generación.
- Incluir totales y subtotales coherentes con las filas exportadas.
- Identificar moneda y unidades.
- Evitar fórmulas o contenido importado que pueda ejecutarse como fórmula peligrosa en hojas de cálculo.
- Registrar quién generó una exportación cuando contenga información comercial sensible.

Los informes extensos podrán generarse como tarea en segundo plano y ofrecerse para descarga cuando estén listos.

### 2.5 Referencia observada en Natural Claus

La navegación de informes identificada incluye ventas, compras, gastos, informe general, productos y precios, valorización de stock, stock mínimo, ventas no cobradas y lista de precios anterior. El README de la versión 0.20.4 documenta exportación PDF/XLSX e impresión. El archivo `GeneralReportPdf.kt` contiene un informe general con resumen de período, ventas, estados de cobro, compras y gastos asociados y otros gastos. La fuente también incluye utilidades de marca para encabezados PDF.

NaturalGestion debe ampliar este alcance para filtros de sucursal, consolidación, permisos, trazabilidad y exportaciones reproducibles.

---

## 3. Catálogo online

### 3.1 Objetivo

Cada comercio podrá publicar un catálogo propio, independiente de los demás comercios, con su identidad visual, productos habilitados y datos de contacto. El catálogo será una vista de publicación del catálogo comercial, no una base de productos separada.

### 3.2 Configuración del catálogo por comercio

- Activar/desactivar publicación.
- Nombre comercial, logo, colores y datos de contacto.
- URL o subdominio propio dentro del dominio de NaturalGestion; dominio personalizado como capacidad configurable.
- Sucursal o sucursales que atienden pedidos online.
- WhatsApp de contacto.
- Información de entrega/retiro y zonas de cobertura.
- Medios e instrucciones de pago que el comercio decida mostrar.
- Texto de presentación, horarios y condiciones comerciales.
- Política de visibilidad y disponibilidad.

Los secretos de publicación y credenciales se gestionarán en el backend o proveedor seguro. No se guardarán tokens personales en la configuración del cliente ni se utilizarán credenciales de GitHub del comerciante para publicar.

### 3.3 Productos publicados

Cada producto podrá tener:

- Visibilidad pública activada/desactivada.
- Nombre, descripción, categoría e imagen.
- Presentaciones y precios vigentes.
- Disponibilidad de compra.
- Indicador de disponibilidad, sin exponer necesariamente el saldo exacto de stock.

La publicación debe respetar la lista de precios y las reglas de la sucursal que atiende el pedido. Si varias sucursales pueden atenderlo, debe existir una regla de asignación clara antes de confirmar disponibilidad.

Los productos ocultos, inactivos o no habilitados para catálogo no se publicarán.

### 3.4 Experiencia del comprador y pedidos

El catálogo podrá permitir:

- Buscar y filtrar productos.
- Consultar imágenes, descripciones y presentaciones.
- Seleccionar cantidades.
- Armar un carrito.
- Informar datos de contacto y modalidad de entrega/retiro.
- Enviar una solicitud de pedido al comercio.
- Consultar datos de pago publicados por el comercio, si este los habilita.

**Regla de integridad:** enviar un pedido desde el catálogo no equivale automáticamente a confirmar una venta ni a descontar stock. La solicitud se registra como pedido pendiente de revisión. La venta se genera cuando el comercio acepta y confirma el pedido, aplicando validación de precio, disponibilidad y sucursal.

El sistema conservará el precio y la descripción mostrados al comprador como referencia de la solicitud, pero al aceptar el pedido se verificará el precio vigente y se informarán diferencias antes de confirmarlo.

### 3.5 Sincronización y operación offline

- Los cambios del catálogo se originan en los datos del comercio y se publican mediante un proceso controlado.
- Una actualización pendiente de sincronización no se presentará como publicada.
- Se mostrará fecha/hora de última publicación exitosa y estado de publicación.
- La recepción de pedidos online requiere conectividad con el backend.
- Android offline podrá seguir administrando el catálogo local, pero no prometerá recepción online ni disponibilidad actualizada mientras no sincronice.

### 3.6 Referencia observada en Natural Claus

La fuente incluye `CatalogHtml.kt` y `catalogo_template.html`. El HTML presenta productos, imágenes, buscador, precios por kg/500 g/100 g, carrito, formulario de datos del comprador, envío del pedido por WhatsApp y datos de pago como alias o enlace. El carrito utiliza almacenamiento local del navegador. La publicación del catálogo está implementada en archivos separados de la generación HTML.

NaturalGestion conservará la idea de catálogo público y pedido asistido, pero reemplazará la dependencia de publicación y credenciales personales por un servicio multiempresa administrado.

---

## 4. Copias de seguridad, restauración y continuidad

### 4.1 Objetivo

Proteger los datos de cada comercio y permitir recuperar el servicio ante errores humanos, fallos de infraestructura, corrupción de datos o incidentes de seguridad.

En un SaaS, las copias completas de la base de datos son responsabilidad operativa del servicio. No dependerán de que cada usuario mantenga el teléfono encendido o seleccione una carpeta.

### 4.2 Capas de respaldo propuestas

1. **Respaldo de infraestructura:** copias administradas de PostgreSQL, con cifrado, control de acceso y retención definida.
2. **Recuperación a un punto en el tiempo (PITR):** habilitar recuperación a un instante anterior dentro de la ventana de retención que se defina.
3. **Archivos y objetos:** respaldar imágenes, logos, documentos y adjuntos con versiones o mecanismo equivalente de recuperación.
4. **Exportación por comercio:** permitir al propietario autorizado solicitar una exportación lógica de sus datos y archivos, en formato documentado.
5. **Datos locales Android:** mantener protección de la base local y cola offline; su respaldo no reemplaza al respaldo central y debe evitar duplicaciones al restaurar y sincronizar.

### 4.3 Contenido que debe quedar cubierto

- Datos maestros: productos, unidades, categorías, clientes, proveedores y configuración.
- Operaciones: compras, ventas, pagos, cajas, gastos, movimientos de inventario y transferencias.
- Club de Beneficios: socios, movimientos de puntos, recompensas y canjes.
- Historiales y auditoría.
- Archivos: imágenes de productos, logos, documentos y adjuntos.
- Configuración de catálogo y referencias necesarias para reconstruir la publicación.
- Metadatos necesarios para sincronización y recuperación consistente.

Los secretos de autenticación, claves privadas y credenciales no se incluirán en exportaciones comerciales ordinarias. Se administrarán mediante mecanismos seguros separados.

### 4.4 Retención, cifrado y aislamiento

- Cifrado en tránsito y en reposo.
- Acceso restringido por roles operativos específicos.
- Separación lógica y autorización por comercio.
- Retención por capas: respaldos de corto plazo, respaldos de mayor plazo y exportaciones solicitadas por el cliente.
- Política de eliminación al vencer la retención y al cerrar una cuenta, sujeta a obligaciones legales y contractuales.
- Registro de accesos, restauraciones y exportaciones.
- Las copias no deben quedar accesibles mediante enlaces públicos permanentes.

### 4.5 Restauración

Se distinguirán dos operaciones:

**Recuperación de plataforma:** restauración de la base o infraestructura por el equipo autorizado del servicio. Requiere procedimiento documentado, evaluación de impacto y verificación de integridad.

**Restauración/exportación de un comercio:** recuperación de datos de un único comercio sin afectar a otros tenants. Antes de ejecutar, se mostrará alcance, fecha del respaldo y consecuencias. La restauración sobre datos productivos requerirá confirmación reforzada y registro de auditoría.

No se permitirá que un usuario restaure una copia completa de PostgreSQL ni que una restauración de su comercio altere datos de otros comercios.

### 4.6 Pruebas y criterios de aceptación

- Restauraciones de prueba periódicas en un entorno aislado.
- Verificación de integridad referencial y consistencia de archivos.
- Comprobación de que las rutas y permisos de archivos se conservan.
- Comprobación de aislamiento entre comercios.
- Registro de duración y resultado de cada prueba.
- Procedimiento de recuperación documentado y actualizado.

### 4.7 Parámetros aún por decidir

Antes de contratar infraestructura y fijar costos del servicio se deberán aprobar:

- RPO (máxima pérdida de datos tolerable).
- RTO (tiempo objetivo de recuperación).
- Retención diaria, semanal y mensual.
- Frecuencia de puntos de recuperación.
- Ubicación geográfica y proveedor de almacenamiento.
- Exportación descargable por comercio y límites de tamaño.
- Procedimiento y alcance de restauración solicitada por el cliente.
- Política de conservación y eliminación de datos al cancelar una suscripción.

### 4.8 Referencia observada en Natural Claus

El archivo `AutoBackup.kt` programa copias automáticas con JobScheduler en Android, permite frecuencia diaria o semanal y una hora configurada, guarda una copia de la base SQLite en una carpeta elegida por el usuario y conserva las últimas siete copias automáticas identificadas por prefijo. También registra el resultado de la última copia. La implementación examinada copia la base de datos; no incluye las fotografías de productos ni define un respaldo integral de archivos.

NaturalGestion no replicará este mecanismo como estrategia principal de SaaS. Se conservará, si resulta útil, una exportación local complementaria en Android, pero la protección principal será centralizada.

---

## 5. Entidades y datos a considerar en el modelo PostgreSQL

Este relevamiento identifica necesidades funcionales; no aprueba todavía un DDL definitivo.

| Área | Entidades/capacidades a evaluar |
|---|---|
| Importaciones | lotes, filas/resultados, plantillas/versiones, mapeos, errores y claves idempotentes |
| Informes | definiciones/versiones de informes, ejecuciones, parámetros, archivos exportados y estado de generación |
| Catálogo | configuración por comercio, sucursales atendidas, publicaciones/versiones, productos publicados, pedidos entrantes |
| Archivos | metadatos, propietario lógico, comercio, tipo, versión, hash, ubicación privada y retención |
| Backups | políticas, ejecuciones, puntos de recuperación, exportaciones por comercio, pruebas de restauración y auditoría |

Las tablas que contengan información de un comercio deberán incluir `business_id`; las operaciones específicas de sucursal deberán incluir `branch_id`. Las referencias entre entidades deberán impedir cruces entre comercios. El diseño final debe contemplar RLS, permisos del backend y claves foráneas compuestas.

---

## 6. Decisiones y criterios que quedan asentados

1. Las cuatro importaciones (productos, clientes, proveedores y stock inicial) forman parte del alcance inicial.
2. El stock inicial se importa por sucursal y se registra como movimientos auditables; nunca se reemplaza el saldo silenciosamente.
3. Las importaciones siempre presentan validación y vista previa antes de confirmar.
4. Los duplicados potenciales se informan; no se fusionan automáticamente.
5. Los informes contemplan sucursal individual y consolidación autorizada.
6. Los informes exportados incluyen filtros, período, moneda y alcance de sucursales.
7. Cada comercio dispone de catálogo independiente, marca propia y configuración de atención de pedidos.
8. Una solicitud de catálogo no descuenta stock ni crea una venta confirmada automáticamente.
9. La publicación del catálogo no depende de tokens personales del comerciante.
10. El respaldo principal de NaturalGestion es centralizado y cubre datos y archivos.
11. La restauración de un comercio debe estar aislada y no afectar a otros tenants.
12. Política mínima aprobada: backups diarios, PITR de 7 días y retención de copias diarias durante 30 días, con restauración selectiva por comercio. Los RPO/RTO objetivo, proveedor, región, cifrado, costo y procedimiento de recuperación coordinada de objetos se definirán antes de seleccionar la infraestructura definitiva.

## 7. Próximo paso

Con este bloque documentado, completar el cierre del relevamiento revisando las decisiones funcionales aún abiertas y luego validar el modelo PostgreSQL definitivo contra todos los flujos y entidades identificados. No crear tablas productivas hasta aprobar esa revisión.
