# Auditoría cruzada del modelo de datos — NaturalGestion

**Fecha:** 16 de diciembre de 2026  
**Estado:** auditoría conceptual completada; requiere incorporar correcciones al modelo antes de aprobar DDL PostgreSQL.  
**Alcance revisado:** `MODELO_DE_DATOS.md`, `REGLAS_OPERATIVAS.md`, `ARQUITECTURA.md`, `RELEVAMIENTO_FUNCIONAL.md`, `RELEVAMIENTO_OPERACIONES_COMERCIALES.md`, `RELEVAMIENTO_IMPORTACIONES_INFORMES_CATALOGO_BACKUPS.md` y la matriz de referencia SQLite de Natural Claus.

> Esta auditoría valida coherencia y cobertura conceptual. No se ejecutó PostgreSQL, no se creó DDL y no se implementó ningún módulo. Natural Claus se utilizó únicamente como referencia funcional; NaturalGestion continúa siendo un proyecto independiente.

## 1. Resultado ejecutivo

El modelo actual cubre correctamente los principios fundamentales: tenant por comercio, sucursales desde la primera versión, catálogo/clientes compartidos, saldos operativos por sucursal, costos por sucursal con método único por comercio, libro de movimientos, historial inmutable, RLS, sincronización idempotente y operaciones offline acotadas.

**Resultado:** la dirección arquitectónica es válida, pero el documento actual todavía es un inventario conceptual y no un modelo relacional completo. Antes de aprobarlo deben cerrarse las relaciones, claves compuestas, restricciones de concurrencia y varias entidades de soporte que hoy aparecen descritas en prosa o en documentos separados.

No corresponde generar todavía el SQL definitivo.

## 2. Hallazgos críticos — resolver antes del DDL

### C1. Membresías, roles y alcance de sucursales incompletos

El modelo define `roles`, `permissions`, `role_permissions`, `business_memberships` y `membership_branch_scopes`, pero no termina de definir:
- la asignación de uno o más roles a cada membresía;
- si los roles son propios del comercio o plantillas globales;
- la tabla `membership_branches` mencionada como relación, sus claves y FK;
- cómo se representa el alcance `all_branches` sin duplicar filas de sucursales;
- la unicidad y vigencia de las asignaciones.

**Corrección requerida:** incorporar entidades de asignación de roles a membresías y alcance explícito de sucursales; usar FK compuestas para garantizar que la membresía, el rol y la sucursal pertenezcan al mismo comercio. Definir permisos por acción y ámbito. Las verificaciones deberán existir tanto en backend como en RLS, sin confiar en identificadores enviados por el cliente.

### C2. Falta una especificación relacional común para claves e integridad multiempresa

El principio `business_id` en toda tabla comercial está establecido, pero no existe todavía un inventario exhaustivo que indique para cada entidad:
- si es global, propia del comercio o propia de sucursal;
- si requiere `business_id`, `branch_id`, ambos o ninguno;
- su clave primaria y restricciones `UNIQUE`;
- las FK simples/compuestas y reglas `ON DELETE`;
- política de baja lógica y retención.

**Corrección requerida:** crear una matriz entidad por entidad antes del DDL. Toda relación entre registros comerciales debe impedir referencias cruzadas entre tenants. Las entidades de sucursal deben impedir referencias a sucursales de otro comercio. Las tablas globales de identidad/autenticación deben quedar diferenciadas de los datos comerciales.

### C3. Reservas de stock y mercadería en tránsito no tienen representación física suficiente

Las reglas ya aprobadas requieren:
- stock disponible y reservado por sucursal/producto;
- reservas opcionales al aceptar pedidos, con vencimiento predeterminado de 48 horas;
- consumo de reservas por entregas/ventas;
- liberación por cancelación o expiración;
- transferencias entre sucursales con despacho y recepción obligatorios, recepción parcial y diferencias;
- mercadería en tránsito separada del stock disponible.

El modelo menciona transferencias y reservas en texto, pero no define tablas/relaciones suficientes para reservar y liberar cantidades, registrar eventos de despacho/recepción ni conciliar el saldo en tránsito.

**Corrección requerida:** definir reservas y renglones/eventos de reserva; movimientos o ledger de tránsito; despachos, recepciones parciales y diferencias de transferencia; restricciones que impidan reservar más de lo disponible bajo concurrencia. La confirmación debe ser transaccional e idempotente.

### C4. Caja, pagos y exclusividad de sesión requieren restricciones de concurrencia

Está confirmada una sola sesión abierta por caja, incluso entre dispositivos. El modelo nombra `cash_registers`, `cash_sessions` y `cash_movements`, pero no fija cómo impedir dos aperturas simultáneas ni cómo coordinar operaciones concurrentes.

**Corrección requerida:** definir una restricción única parcial o mecanismo equivalente a nivel PostgreSQL para una sesión abierta por caja; las operaciones de apertura/cierre deben usar transacción y bloqueo apropiado. Definir cómo se representa una sesión/cobro offline y qué ocurre si la caja fue cerrada o abierta desde otro dispositivo mientras el dispositivo estaba desconectado.

## 3. Hallazgos altos — completar para un modelo implementable

### A1. Costos e historial de valuación

La política está confirmada: último costo o promedio ponderado móvil, elegido una sola vez por comercio y aplicado a todas sus sucursales; el costo y sus movimientos son propios de cada sucursal. Sin embargo, `product_costs` no especifica claramente:
- estado vigente/proyección por producto y sucursal;
- historial de cambios de método con vigencia y autorización;
- cantidades y valor de inventario utilizados para calcular el promedio;
- costo transferido entre sucursales y costo de entrada en destino;
- imputaciones de gastos de adquisición a recepciones y productos.

**Corrección requerida:** separar política de costeo del saldo/costo vigente y del historial de eventos de costo. Definir la fórmula de promedio ponderado y el tratamiento de stock negativo, devoluciones, transferencias, mermas y gastos atribuibles.

### A2. Ventas, cobros, cuentas corrientes y aplicaciones

El documento describe cobros parciales, pagos con múltiples medios, anticipos y créditos de clientes, pero el núcleo del modelo aún deja `sale_payments` ambiguo y no identifica claramente:
- documento de deuda/cuenta por cobrar;
- cobro y sus componentes por medio de pago;
- aplicaciones de cobros a una o varias obligaciones;
- ledger de anticipos/créditos y sus aplicaciones/reintegros;
- reversiones y notas de crédito;
- pagos recibidos en una sucursal distinta de la venta.

**Corrección requerida:** modelar documentos, cobros/pagos, componentes, aplicaciones y ledgers como entidades separadas. La suma de componentes debe coincidir con la cabecera y las aplicaciones no pueden superar saldos disponibles. No inferir el saldo desde un booleano.

### A3. Cuenta corriente de proveedores y gastos

Las reglas confirman cuenta corriente única por proveedor/comercio, pagos parciales desde distintas sucursales, anticipos/créditos y gastos pagados o pendientes. El modelo principal solo enumera algunas tablas y el detalle aparece más adelante como prosa.

**Corrección requerida:** incorporar entidades para obligaciones, pagos, componentes de pago, aplicaciones, créditos de proveedor, gastos, pagos de gastos e imputaciones de costo de adquisición. Evitar duplicar un gasto cuando parte de su importe se asigna al costo de inventario.

### A4. Medios de pago y conciliación

Se aprobaron medios configurados por comercio y habilitados por sucursal, incluidos fondos de acreditación inmediata y diferida, liquidaciones de operadores, comisiones, retenciones y diferencias. No existe aún un conjunto de entidades definido para cuentas/fondos, liquidaciones, detalle de liquidación y conciliación.

**Corrección requerida:** separar el medio de pago utilizado, la cuenta/caja que recibe fondos, el cobro registrado y la liquidación/acreditación posterior. Las comisiones y diferencias serán asientos independientes, no cambios sobre el cobro original.

### A5. Club de Beneficios: consumo de lotes y reversión

El modelo incorpora ledger y lotes FEFO, pero debe precisar la relación entre cada débito de puntos y los lotes consumidos. También debe cubrir canjes, vencimientos y devoluciones de ventas cuando los puntos ya se consumieron o vencieron.

**Corrección requerida:** agregar detalle de asignación de consumos a lotes, vínculo entre canje y movimientos de ledger, idempotencia y reglas de reversión. El saldo compartido entre sucursales debe protegerse frente a canjes concurrentes. Los canjes offline siguen excluidos de la primera versión.

### A6. Pedidos, entregas y ventas parciales

El relevamiento confirma estados, aceptación/rechazo, propuesta parcial, una o más entregas, reserva opcional y conversión de cada entrega en una venta independiente. Las entidades del catálogo/pedido no aparecen suficientemente desarrolladas en el núcleo del modelo.

**Corrección requerida:** definir catálogo/publicaciones, pedidos y renglones, historial de estados, propuestas de atención parcial, respuesta del cliente, entregas y renglones, reservas, liberaciones, costos de envío y vínculo único entrega-venta. Una entrega no debe generar dos ventas ante reintentos.

### A7. Importaciones, informes, archivos y notificaciones

Estos procesos están aprobados funcionalmente, pero el modelo no define tablas de ejecución, resultados, preferencias, entrega ni versiones de archivos.

**Corrección requerida:** incorporar:
- lotes de importación, filas/resultados, mapeos, errores y resumen;
- ejecuciones de informes, parámetros, estado y archivos exportados;
- metadatos de archivos con propietario/tenant, hash, versión, ubicación privada y retención;
- notificaciones, destinatarios, preferencias por usuario/canal, intentos y estados;
- auditoría de acceso/exportación y límites de permisos.

### A8. Sincronización: dispositivos y conflictos

La política offline está bien descrita, pero hay que separar explícitamente:
- dispositivo registrado y su estado;
- versión de datos/configuración recibida;
- operación local/outbox;
- recepción del servidor y resultado de aplicación;
- conflictos que requieren revisión.

**Corrección requerida:** definir identificadores únicos e índices de idempotencia con alcance claro; versión del payload/protocolo; secuencia por dispositivo; estado y respuesta de sincronización. La sincronización no debe aplicar «última escritura gana» a ventas, caja, stock o finanzas.

## 4. Hallazgos medios — calidad, consistencia y operación

### M1. Configuración general y excepciones por sucursal

La jerarquía general/sucursal se describe como regla general, pero algunas políticas aprobadas son obligatoriamente únicas por comercio (método de costo y permitir/bloquear stock negativo). Otras pueden tener excepción por sucursal (por ejemplo, precio o disponibilidad).

**Corrección requerida:** clasificar cada parámetro por ámbito permitido; no crear una fila de excepción por sucursal para configuraciones exclusivamente comerciales.

### M2. Moneda, precisión, impuestos y redondeos

Se menciona moneda por comercio y `NUMERIC`, pero falta una especificación común de moneda por documento, precisión de cantidades por unidad, precisión de importes, regla de redondeo, impuestos informativos/fiscales y tratamiento de cambios de configuración.

**Corrección requerida:** definir snapshots monetarios por documento y renglón, códigos de moneda, escalas, reglas de redondeo y alcance fiscal antes de implementar comprobantes.

### M3. Catálogo y precio publicado

Hay que distinguir precio general, excepción por sucursal, lista/versiones, presentación, precio mostrado en catálogo y precio aceptado en pedido. Los cambios posteriores no deben alterar el pedido ni la venta histórica.

**Corrección requerida:** definir vigencias, versiones, snapshots y restricciones de unicidad/no solapamiento de precios por producto y alcance.

### M4. Ciclo de vida de comercio y suscripción

Se describen planes, suscripciones, pagos, suspensión, cancelación, exportación y eliminación, pero falta el modelo físico y una política completa para operaciones offline pendientes al suspender/cancelar.

**Corrección requerida:** separar plan, suscripción, períodos, eventos de estado, pagos y límites; definir conciliación de operaciones pendientes, exportación, retención legal y borrado verificable por tenant.

### M5. Respaldos y restauración por comercio

La política centralizada aprobada fija respaldos diarios, PITR de 7 días, retención diaria de 30 días y restauración selectiva por comercio. La documentación de backup conserva algunos parámetros como pendientes y no concreta RPO/RTO, región, proveedor y recuperación coordinada de objetos.

**Corrección requerida:** distinguir parámetros ya aprobados de decisiones de infraestructura pendientes; definir manifiesto/consistencia de archivos y procedimiento de exportación/restauración por tenant.

### M6. Índices, unicidad e invariantes

No hay todavía matriz de índices ni restricciones para:
- una sesión abierta por caja;
- códigos/SKU/barcodes dentro del comercio;
- membresías y socios únicos;
- idempotencia;
- una conversión por entrega;
- cantidades recibidas/devueltas/entregadas no superiores a las pendientes;
- reservas y aplicaciones de saldos no concurrentemente duplicadas.

**Corrección requerida:** crear una matriz de invariantes con la restricción PostgreSQL que los garantiza y pruebas concurrentes asociadas.

## 5. Inconsistencias documentales detectadas

1. `MODELO_DE_DATOS.md` mantiene frases antiguas que dicen que anticipos/saldos a favor están pendientes o fuera de alcance, aunque las secciones posteriores ya confirman el ledger de anticipos y créditos de clientes y proveedores. Deben reconciliarse.
2. El modelo describe algunas decisiones del catálogo, entregas, reservas y conversión como pendientes en secciones iniciales, aunque apartados posteriores ya confirman estados, entregas parciales, reservas de 48 horas y conversión por entrega. Hay que sustituir los textos obsoletos.
3. La sección «Decisiones funcionales pendientes de aprobación» enumera decisiones que aparecen resueltas; debe renombrarse como resumen de decisiones confirmadas o conservar solo pendientes reales.
4. `ARQUITECTURA.md` todavía deja como pendiente la política de conciliación offline frente a suspensión de suscripción; debe alinearse con las reglas comerciales que se aprueben para ese escenario.
5. `RELEVAMIENTO_IMPORTACIONES_INFORMES_CATALOGO_BACKUPS.md` marca RPO/RTO, retención y restauración como decisiones por aprobar, pero las reglas operativas ya fijan PITR 7 días, retención diaria 30 días y restauración selectiva. Debe separar estos mínimos aprobados de parámetros de infraestructura aún abiertos.
6. La descripción de configuración heredada por sucursal debe aclarar que no todas las opciones admiten excepción: costeo y política de stock insuficiente son exclusivamente por comercio.

## 6. Decisiones de comportamiento aún necesarias antes de cerrar el modelo

Estas cuestiones no invalidan el modelo conceptual, pero deben definirse en casos de uso o como restricciones de diseño:

1. **Stock bloqueado y ventas offline concurrentes:** si el comercio activa el bloqueo, dos dispositivos desconectados podrían vender la misma existencia. Definir si la venta offline se impide cuando el stock no puede validarse con seguridad, o si queda pendiente de revisión al sincronizar.
2. **Caja offline:** definir si se permite registrar cobros en efectivo u otros medios sin poder verificar en tiempo real que la sesión de caja siga abierta, y cómo se reconcilia si otro dispositivo cerró la sesión.
3. **Suspensión/cancelación con cola offline:** definir qué operaciones pendientes se aceptan, rechazan o preservan para revisión si la suscripción o la membresía cambia mientras el dispositivo está desconectado.
4. **Devolución y puntos insuficientes:** definir el tratamiento cuando el socio ya gastó o perdió por vencimiento los puntos que se deberían revertir.
5. **Stock negativo y costo promedio:** definir el cálculo del promedio ponderado cuando el saldo anterior es negativo o la recepción no cubre el déficit.
6. **Transferencias y costo:** confirmar si el destino recibe el costo de origen como costo de entrada y cómo se registran diferencias, fletes y mermas en tránsito.

## 7. Plan de corrección recomendado

Orden de trabajo para la siguiente iteración:

1. Reconciliar los textos contradictorios y los estados de decisiones en los documentos existentes.
2. Crear una matriz maestra de entidades con ámbito (global/comercio/sucursal), PK, FK compuestas, unicidad, borrado/retención y RLS.
3. Completar las entidades que faltan: autorización; stock/reservas/tránsito; documentos y aplicaciones financieras; caja y liquidaciones; Club por lotes; pedidos/entregas; importaciones/informes/archivos/notificaciones; suscripciones; dispositivos/sincronización.
4. Crear una matriz de invariantes y restricciones PostgreSQL, incluyendo concurrencia e idempotencia.
5. Resolver las seis cuestiones de comportamiento enumeradas en la sección 6.
6. Realizar una segunda auditoría cruzada y recién entonces aprobar el modelo relacional.
7. Generar DDL en una rama de desarrollo, revisarlo y probarlo con escenarios multiempresa/multisucursal y concurrencia antes de cualquier despliegue.

## 8. Criterio de aprobación para pasar a DDL

El modelo podrá considerarse listo cuando:
- toda entidad tenga ámbito, PK, FK y política de retención definidos;
- ninguna FK permita cruces entre comercios o sucursales no autorizadas;
- RLS y autorización backend tengan pruebas negativas de aislamiento;
- todas las operaciones confirmadas sean inmutables y reversibles por compensación;
- los saldos de stock, caja, deuda, crédito y puntos sean derivables o proyecciones reconciliables;
- concurrencia e idempotencia estén respaldadas por restricciones/transacciones y pruebas;
- los flujos offline tengan reglas explícitas para conflictos y sesiones;
- los documentos no mantengan contradicciones entre decisiones confirmadas y pendientes.

---
**Conclusión:** el diseño tiene una base funcional sólida y multisucursal coherente, pero requiere completar la matriz relacional y las invariantes antes de transformarse en PostgreSQL. No se ha creado ni modificado ninguna base de datos.
