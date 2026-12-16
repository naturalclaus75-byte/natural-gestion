# Relevamiento funcional y técnico de referencia

**Fuente examinada:** `NaturalClaus_Android_Proyecto(8).zip`  
**Proyecto fuente:** Natural Clau's para Android  
**Versión identificada:** 0.20.7 (`versionCode 38`)  
**Esquema SQLite declarado:** versión 14  
**Fecha del relevamiento:** 14 de diciembre de 2026  
**Estado:** auditoría estática inicial; no se ejecutó la aplicación ni se probaron operaciones sobre una base real.

> Este documento registra lo que se pudo verificar en el código y README del ZIP. No significa que NaturalGestion ya implemente estas funciones. Natural Claus se utiliza exclusivamente como referencia y no se modifica.

## 1. Identificación técnica de la fuente

| Elemento | Valor verificado |
|---|---|
| Plataforma | Android nativo |
| Lenguaje | Kotlin |
| Namespace / applicationId | `ar.com.naturalclaus` |
| Android Gradle Plugin | 8.7.3 |
| Kotlin Gradle Plugin | 2.0.21 |
| compileSdk / targetSdk | 35 / 35 |
| minSdk | 26 |
| versionName / versionCode | 0.20.7 / 38 |
| Persistencia | SQLite mediante `SQLiteOpenHelper` |
| Versión de base | 14 |
| Archivo principal de interfaz | `MainActivity.kt` |
| Archivo de persistencia y reglas | `Database.kt` |

La lógica de interfaz está concentrada principalmente en `MainActivity.kt` (aprox. 302 KB) y el acceso a datos/reglas en `Database.kt` (aprox. 58 KB). También existen archivos separados para precios, historial de precios, importación XLSX, generación de PDF, catálogo HTML, publicación del catálogo, lectura de pedidos y copias automáticas.

## 2. Módulos y capacidades observadas

La navegación de la aplicación contiene accesos a:

- Productos y stock.
- Compras.
- Clientes.
- Club de Beneficios.
- Informes.
- Configuración.
- Funciones de catálogo y operaciones relacionadas.

### 2.1 Productos y precios

El modelo de producto observado contiene, entre otros, nombre, costo por kilogramo, precio por kilogramo, existencia en gramos, recargo individual, imagen, precios manuales de 500 g y 100 g, indicadores de ocultamiento y marca de combo.

Reglas verificadas:
- El stock se expresa en gramos.
- El precio de 500 g puede ser manual; si no existe, se calcula como la mitad del precio por kg.
- El precio de 100 g puede ser manual; si no existe, se calcula desde el precio por kg y el recargo aplicable.
- Existe un recargo general y puede existir un recargo individual.
- Existe un margen general de configuración para calcular referencias sugeridas.
- Las referencias sugeridas son informativas; el README de la versión 0.19.5 declara que no reemplazan los precios manuales.
- Los productos pueden ocultarse de la lista de precios o del catálogo.
- La baja de productos conserva referencias históricas para consultas e informes.

**Definición para NaturalGestion:** separar costo, precio de venta, reglas de cálculo, presentaciones/unidades y visibilidad comercial. Las referencias sugeridas y los precios efectivamente cobrados deben ser conceptos distintos.

### 2.2 Compras, proveedores y gastos

Se verifican entidades de compras, proveedores, movimientos de inventario y gastos. Una compra tiene proveedor opcional, comprobante, fecha y total. Los movimientos pueden asociarse a una compra y a un proveedor. Los gastos pueden vincularse a una compra o quedar como gastos independientes.

La operación de movimiento de compra actualiza stock y costo del producto y registra el movimiento correspondiente dentro de una transacción SQLite.

**Pendiente de especificar:** reglas completas de costo de compra, gastos imputables, devoluciones, compras parcialmente recibidas, pagos a proveedores y edición/anulación de compras. No deben suponerse equivalentes a lo que hace la aplicación actual hasta revisar cada flujo de interfaz.

### 2.3 Ventas, pedidos y cobros

La estructura diferencia:
- `sales`: cabecera de la venta, cliente, medio de pago, estado de cobro, fechas y marca de obsequio.
- `movements`: renglones de productos, cantidades, importes y vínculos a la cabecera.

Reglas verificadas:
- Una venta puede contener varios artículos.
- La creación de una venta guarda cabecera y renglones dentro de una transacción.
- La operación verifica que se hayan guardado todos los renglones antes de confirmar.
- El stock se descuenta al registrar los renglones.
- Se contemplan ventas cobradas, pendientes y obsequios.
- Al cobrar una venta pendiente se actualiza su estado y fecha de cobro.
- La anulación puede restaurar el stock y elimina la cabecera y sus renglones en la implementación actual.
- Existe una rutina de reconciliación de ventas históricas para reparar vínculos incompletos sin duplicar movimientos.

**Definición para NaturalGestion:** la venta debe tener cabecera, detalle, estado, pagos y movimientos de inventario relacionados, con identificadores estables. Para la versión SaaS se deberá conservar la trazabilidad de anulaciones; no se debe replicar automáticamente la eliminación física de registros de la app actual.

### 2.4 Clientes

La ficha de cliente observada incluye nombre, teléfono, dirección y baja lógica. Las ventas se relacionan con el cliente; también existe la posibilidad de ventas sin cliente identificado, mostradas como “Consumidor final”. Se contempla historial de ventas y reasignación de ventas entre clientes.

**Definición para NaturalGestion:** cliente como entidad del comercio, con historial y referencias comerciales. La identidad del cliente no debe confundirse con la identidad de usuario que inicia sesión en el sistema.

### 2.5 Stock y movimientos

El inventario se representa mediante existencias en gramos y movimientos que identifican tipo, producto, cantidad, precio unitario, total, fecha y referencias opcionales a cliente, proveedor, compra, venta o combo.

Se observan operaciones de compra, venta y armado de combos, además de ajustes de stock. La ficha del producto permite consultar el historial de movimientos.

**Definición para NaturalGestion:** adoptar un libro de movimientos auditable. Las existencias visibles podrán mantenerse como saldo derivado o proyección transaccional, pero cada cambio deberá tener un movimiento con origen, actor, fecha y motivo. La sincronización no debe enviar simplemente “stock = X” sin contexto.

### 2.6 Combos

Los combos tienen componentes y cantidades por componente. El armado:
- Calcula el peso total y costo de la unidad armada.
- Descuenta de stock la cantidad consumida de cada componente.
- Registra un movimiento individual por componente, asociado al combo.
- Incrementa el stock del producto combo.
- Actualiza el costo del combo mediante promedio ponderado entre stock previo y producción nueva.
- Ejecuta el proceso dentro de una transacción.

La versión 0.20.7 documenta que el consumo de componentes puede dejar existencias negativas.

**Definición para NaturalGestion:** representar receta, producción/armado, consumo de componentes y entrada del producto terminado como una operación compuesta y atómica.

### 2.7 Informes e historial de precios

La pantalla de informes enumera ventas, compras, gastos, informe general, productos y precios, valorización de stock, stock mínimo, ventas no cobradas y lista de precios anterior. El README de la versión 0.20.4 documenta exportación de informes a PDF y XLSX e impresión.

El historial de precios:
- Guarda una instantánea cuando la lista cambia.
- Compara la nueva lista con la última versión.
- Conserva hasta 60 versiones.
- Permite recuperar filas de versiones anteriores.

**Definición para NaturalGestion:** los informes deberán tener filtros reproducibles y exportación. El historial de precios debe conservar fecha, autor y cambios por producto, además de la instantánea necesaria para reconstruir cada versión.

### 2.8 Club de Beneficios

El módulo usa clientes existentes; los socios no constituyen una agenda de personas separada. Se observan:
- Activación/desactivación general.
- Alta y baja de socios.
- Libro de movimientos de puntos.
- Recompensas y canjes.
- Promociones por período y multiplicador.
- Estadísticas.
- Categorías Bronce, Plata y Oro calculadas por gasto cobrado de los últimos 90 días.
- Umbrales configurables para Plata y Oro.
- Reversión de puntos cuando una venta deja de estar cobrada o se anula.
- Ajustes manuales con motivo.
- Vencimiento de saldo tras 12 meses sin actividad, registrado como movimiento.

En el código, los multiplicadores de categoría son 1,00× (Bronce), 1,20× (Plata) y 1,50× (Oro). La configuración inicial contempla importe por punto, puntos por importe, límite de canje y umbrales de categoría.

**Observación pendiente:** se almacena el parámetro `club_expiry_months`, con valor inicial 12, pero la rutina de consulta de saldo utiliza directamente un plazo de 12 meses. Hay que decidir si NaturalGestion permitirá configurar el vencimiento y definir exactamente cuándo se ejecutará, sin heredar esta discrepancia.

**Alcance no presente como función completa en esta fuente:** portal de autoservicio para socios, campañas automáticas por cumpleaños/referidos/reactivación y canje como descuento limitado al cobrar una venta.

## 3. Inventario inicial del esquema SQLite

El código declara las siguientes tablas:

| Tabla | Propósito observado |
|---|---|
| `products` | Productos, costos, precios, stock, imagen, baja lógica y atributos de combo |
| `movements` | Renglones/movimientos de inventario y venta, con vínculos a operaciones |
| `settings` | Parámetros generales de la aplicación |
| `clients` | Agenda de clientes |
| `suppliers` | Proveedores |
| `expenses` | Gastos generales o asociados a compras |
| `purchases` | Cabeceras de compras |
| `sales` | Cabeceras de ventas y estado de cobro |
| `combo_items` | Receta de componentes de cada combo |
| `price_history` | Instantáneas históricas de listas de precios |
| `club_members` | Relación entre clientes y socios |
| `club_movements` | Libro de movimientos de puntos |
| `club_rewards` | Recompensas disponibles |
| `club_promotions` | Promociones con período y multiplicador |
| `club_redemptions` | Canjes registrados |

La base se crea y migra mediante `Database : SQLiteOpenHelper`. El código declara versión 14; la migración a esa versión incorpora `combo_id` en `movements`. Las migraciones anteriores agregan progresivamente campos y tablas.

Este inventario es una primera lectura del esquema. Antes de diseñar el modelo PostgreSQL se realizará una matriz completa de columnas, tipos, nulabilidad, claves, relaciones, índices, valores por defecto y transformaciones de cada migración.

## 4. Riesgos y diferencias que NaturalGestion debe resolver

1. **Monolito Android:** la interfaz y gran parte de la lógica se concentran en archivos grandes. NaturalGestion separará interfaz, dominio, persistencia y servicios.
2. **Sin multiempresa:** el esquema local no incluye aislamiento por comercio. Todas las entidades SaaS deberán quedar vinculadas a un comercio y las autorizaciones se validarán en el servidor.
3. **Sin multiusuario operativo:** la app fuente no presenta membresías de usuarios por comercio ni permisos granulares. Se diseñarán desde el inicio.
4. **Sincronización inexistente en el núcleo comercial:** el funcionamiento local actual no equivale a un modelo offline-first sincronizado. Se necesita outbox, idempotencia, control de conflictos y auditoría.
5. **Eliminaciones físicas:** algunas operaciones actuales eliminan registros. NaturalGestion priorizará anulaciones y eventos compensatorios para conservar trazabilidad.
6. **Credenciales y firma:** el ZIP contiene material de firma Android y el archivo Gradle incluye credenciales de firma. También existe una función que guarda un token de publicación de catálogo en la configuración local. Ninguno de esos elementos se copiará al nuevo repositorio. El material de firma debe mantenerse fuera del control de versiones y resguardarse por separado.
7. **Imágenes y backups:** la documentación de la fuente indica que las copias automáticas no incluyen las fotografías de productos. NaturalGestion definirá almacenamiento y restauración conjunta de datos y archivos.
8. **Alcance fiscal:** el README fuente aclara que no es una solución contable/fiscal definitiva y que no incluye facturación electrónica AFIP/ARCA. NaturalGestion no anunciará cumplimiento fiscal sin un relevamiento específico y validación normativa.

## 5. Principios funcionales propuestos para NaturalGestion

Estos son criterios de diseño derivados del relevamiento, sujetos a aprobación y especificación detallada:

- Separar comercio, sucursal, usuario y cliente.
- Mantener un catálogo de productos con unidades y presentaciones configurables.
- Registrar cada operación comercial con cabecera, detalle y movimientos relacionados.
- No perder historial al corregir o anular operaciones.
- Permitir advertencias de stock configurables sin bloquear ventas, salvo que el comercio decida una política distinta.
- Mantener precios manuales separados de precios sugeridos.
- Conservar historial de costos y precios.
- Ejecutar ventas, compras, cobros, ajustes y producción de combos como operaciones transaccionales.
- Aplicar permisos en servidor y también en las acciones disponibles en cada cliente.
- Permitir operación Android sin conexión, indicando claramente qué cambios están pendientes de sincronización.
- Evitar duplicaciones cuando una operación se reintenta o sincroniza más de una vez.

## 6. Pendientes de relevamiento antes del modelo de datos

- Matriz completa de columnas, claves e índices de SQLite.
- Flujos de interfaz detallados para alta/edición/anulación de compras y gastos.
- Reglas exactas de costo de compra y método de valuación.
- Reglas de devolución, anulación y corrección de ventas.
- Redondeos, monedas y precisión decimal.
- Importaciones: alcance y reglas preliminares documentadas para productos, clientes, proveedores y stock inicial por sucursal. Ver [relevamiento de importaciones, informes, catálogo y copias de seguridad](RELEVAMIENTO_IMPORTACIONES_INFORMES_CATALOGO_BACKUPS.md).
- Informes: catálogo inicial, filtros, consolidación multisucursal y exportación documentados en el mismo relevamiento.
- Catálogo online: publicación por comercio, pedidos entrantes, precios, visibilidad, permisos y tratamiento de credenciales documentados en el mismo relevamiento.
- Copias de seguridad: estrategia centralizada, restauración aislada por comercio, exportaciones y parámetros RPO/RTO pendientes documentados en el mismo relevamiento.
- Club: vencimiento configurable, reglas de canje y reversión.
- Requisitos de sucursales, caja, turnos y medios de pago.
- Requisitos fiscales y de privacidad aplicables a Argentina.

## 7. Próximo entregable

Completar el cierre del relevamiento funcional y validar el **modelo PostgreSQL definitivo** contra todos los módulos, incluyendo importaciones, informes, catálogo, copias de seguridad, multiempresa, multisucursal, permisos y sincronización offline. Las decisiones preliminares de estos cuatro bloques están documentadas en [RELEVAMIENTO_IMPORTACIONES_INFORMES_CATALOGO_BACKUPS.md](RELEVAMIENTO_IMPORTACIONES_INFORMES_CATALOGO_BACKUPS.md).

No crear tablas productivas ni comenzar la implementación comercial hasta aprobar el modelo y las reglas pendientes.

## 8.1. Alcance fiscal confirmado para NaturalGestion v1

La primera versión de NaturalGestion generará exclusivamente documentos internos de gestión. No emitirá comprobantes fiscales electrónicos ni se conectará con ARCA. Los documentos deberán identificarse de manera visible e inequívoca como internos/no fiscales y no podrán presentarse como facturas o comprobantes tributarios autorizados.

Los datos de descuentos, bases e impuestos podrán utilizarse para control comercial/administrativo según las reglas aprobadas, sin que ello represente liquidación fiscal ni cumplimiento normativo. Una futura etapa de facturación fiscal requerirá un relevamiento legal y funcional independiente, definición de comprobantes y numeración, integración, manejo de contingencias y pruebas de autorización.
