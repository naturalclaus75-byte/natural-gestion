# Diccionario físico preliminar — suscripciones y facturación SaaS

**Fecha:** 20/12/2026  
**Estado:** ficha física de alcance controlado; incompleta y no ejecutable. No es DDL, migración, implementación ni certificación PostgreSQL.  
**Ámbito:** plano de control de la plataforma NaturalGestion y su relación contractual con los comercios.  
**Fuente normativa complementaria:** `DICCIONARIO_FISICO_SUSCRIPCIONES_FACTURACION_SAAS_CONTINUIDAD.md`, `REVISION_FISICA_RELACIONAL_SUSCRIPCIONES_FACTURACION_CONTINUIDAD.md` y `AUDITORIA_FISICA_MONETARIA_SUSCRIPCIONES_SAAS_2026-12-20.md`.

## 1. Dictamen y límite de evidencia

La documentación define entidades, responsabilidades, reglas de negocio, claves candidatas y relaciones necesarias. No demuestra las columnas SQL monetarias ni el esquema físico completo de las entidades de facturación. En la revisión de los documentos fuente no se encontraron migraciones ni DDL ejecutable que permitan confirmar nombre físico, tipo, precisión, nulabilidad, default o constraint de las columnas monetarias.

Por lo tanto:

- **No hay columnas monetarias físicas confirmadas en esta ficha.**
- Los conceptos de precio, importe, moneda, base imponible, impuesto, total, pago y aplicación son requisitos funcionales, no nombres de columnas aprobados.
- No se afirma que existan columnas llamadas `amount`, `currency_code`, `total_amount`, `tax_amount`, `price` ni equivalentes.
- No se asignan tipos `NUMERIC(p,s)`, defaults, nulabilidad ni precisión por inferencia.
- Las claves y relaciones de la revisión relacional son requisitos pre-DDL, no constraints materializadas.
- M06 permanece bloqueado para este dominio.

## 2. Separación del plano de control

Las entidades de suscripciones, períodos, facturas, pagos, aplicaciones, ajustes y eventos pertenecen al plano de control de plataforma (G/H). Los avisos, grants y jobs operativos pertenecen a G/X. El `business_id` en una entidad contractual identifica al comercio asociado; no transforma la fila en un recurso tenant-owned ni concede acceso directo.

Los pagos SaaS no se registran en:

- `receivable_payments` ni `supplier_payments`;
- `cash_movements` ni `fund_movements`;
- `settlements`, cuentas corrientes o créditos comerciales del tenant;
- ledgers de inventario, costos o caja de cada sucursal.

El comercio consulta una proyección autorizada por API. No debe consultar ni modificar directamente tablas del plano de control.

## 3. Inventario de entidades y cobertura física

| Entidad conceptual | Ámbito | Responsabilidad documentada | Evidencia de columnas SQL monetarias |
|---|---|---|---|
| `subscription_plans` y versiones | G | Catálogo global versionado: precio, moneda, periodicidad, prestaciones y límites | Ninguna columna monetaria con nombre/tipo confirmado |
| `subscriptions` | G/H | Contrato vigente e historial asociado a un comercio | No se confirma importe monetario propio |
| `subscription_periods` | G/H | Períodos contractuales con precio, moneda, periodicidad y prestaciones snapshot | Ninguna columna monetaria con nombre/tipo confirmado |
| `subscription_invoices` | G/H | Documento de cargo: emisor, destinatario, conceptos, base, impuestos si aplican, total, moneda, fechas y estado | Ninguna columna de importe/moneda con nombre/tipo confirmado |
| `subscription_payments` | G/H | Pago recibido por plataforma, proveedor/canal, referencia, confirmación y conciliación | Ninguna columna de importe/moneda con nombre/tipo confirmado |
| `subscription_payment_applications` | G/H | Aplicación parcial/total de pago a factura | Ninguna columna de importe/moneda con nombre/tipo confirmado |
| `subscription_adjustments` | G/H opcional | Créditos, descuentos o documentos compensatorios de plataforma, si se aprueban | Entidad y columnas no habilitadas; no crear hasta decidir su política |
| `subscription_events` | G/H | Historial append-only de transiciones contractuales | No es ledger monetario; no duplicar importes |
| `subscription_notices` | G/X | Planificación/deduplicación de avisos | No es entidad financiera |
| `subscription_access_grants` | G/X | Grants de acceso offline emitidos por control de plataforma | No es entidad financiera |
| `subscription_retention_jobs` / `subscription_retention_events` | G/X y G/H | Ejecución y evidencia de retención/cierre | No son entidades financieras |
| `subscription_backup_jobs` | G/X opcional | Backup/restauración si no existe motor genérico de jobs | No es entidad financiera |

La clasificación funcional de entidades se conserva según el diccionario de continuidad. Este inventario no declara que todas las tablas existan físicamente.

## 4. Contrato funcional monetario conocido

### 4.1 Planes y versiones

La versión publicada del plan debe definir precio, moneda, periodicidad, prestaciones y límites. La versión contratada debe ser inmutable para los períodos ya iniciados. Un cambio de precio no reescribe períodos ni facturas históricos.

**Sin cierre físico:** nombre de columnas, tipos, precisión, nulabilidad, defaults, vigencia, clave de versión y relación exacta entre precio y moneda.

### 4.2 Períodos

Cada período conserva el plan/versionado, importe, moneda, periodicidad, prestaciones, límites, inicio/fin, zona horaria y estado de facturación/pago. El precio aplicado es snapshot.

**Sin cierre físico:** columnas concretas, tipos, escala monetaria, instante de snapshot, regla de anclaje contractual mensual para días 29–31 y zona horaria contractual.

### 4.3 Facturas

La factura emitida es inmutable. Debe conservar emisor, destinatario contractual, período/contrato de origen, conceptos, base imponible, impuestos cuando correspondan, total, moneda, fechas, numeración y snapshots. Las correcciones se documentan mediante documentos compensatorios tipados conforme al régimen legal.

**Sin cierre físico:** columnas, tipos, cálculo de bases/impuestos/totales, emisor legal, jurisdicción, régimen, numeración, serie/punto, tipos documentales y reglas de nota de crédito/débito.

### 4.4 Pagos

El pago es un hecho recibido por la plataforma. Requiere importe/moneda, fecha, canal/proveedor, cuenta/ambiente, referencia externa, estado de confirmación, idempotencia y conciliación. No almacenar datos completos de tarjetas ni secretos del proveedor.

**Sin cierre físico:** columnas y tipos, proveedor, cuenta, ambiente, referencia externa, estados, evidencia de webhook, comisión, conciliación manual, reversos y contracargos.

### 4.5 Aplicaciones

Un pago puede aplicarse a varias facturas y una factura puede recibir varias aplicaciones. La suma aplicada no supera el pago confirmado ni el saldo exigible de la factura. Se admiten aplicaciones parciales. El remanente no se convierte automáticamente en crédito comercial del tenant ni se aplica a otro comercio. Hasta definir política multimoneda, solo se aplican pagos y facturas de la misma moneda.

**Sin cierre físico:** columnas, tipo de importe, moneda propia o heredada, FK compuestas, clave idempotente, estrategia de locks y validación agregada concurrente.

### 4.6 Ajustes

`subscription_adjustments` permanece opcional. No se deben simular descuentos, créditos, notas o compensaciones mediante importes negativos libres en facturas o pagos. No crear la entidad hasta aprobar catálogo de tipos, autorización, documento afectado, tratamiento fiscal y política del saldo remanente.

## 5. Claves y relaciones requeridas antes del DDL

La revisión relacional propone, sin demostrar materialización:

1. `subscription_plans`: unicidad por código y versión; referencias a una versión publicada e inmutable.
2. `subscriptions`: referencia contractual al comercio y a una versión de plan; unicidad parcial de contrato operativo vigente por comercio.
3. `subscription_periods`: pertenencia a una suscripción; unicidad de período dentro del contrato; intervalos semiabiertos sin solapamiento por comercio.
4. `subscription_invoices`: FK compuesta que demuestre coincidencia de comercio, suscripción y período; unicidad de numeración por emisor/serie/tipo/número cuando se defina el régimen.
5. `subscription_payments`: referencia a comercio/contrato y cuenta/ambiente del proveedor; referencia externa única por proveedor/cuenta/ambiente cuando exista; idempotencia.
6. `subscription_payment_applications`: FK compuestas al pago y factura del mismo comercio; aplicación positiva; misma moneda; límites agregados concurrentes.
7. `subscription_events`: FK que demuestre correspondencia con la suscripción y el comercio; secuencia/idempotencia; append-only.
8. Ajustes, si se aprueban: referencia al documento/contrato afectado, tipo compensatorio y clave idempotente.

Una FK válida no concede acceso. La identidad, autorización y estado contractual se verifican mediante servicios confiables. Las restricciones agregadas de aplicaciones requieren transacción y locks/serialización; no se resuelven con un CHECK de fila aislado.

## 6. Moneda, precisión y fiscalidad: bloqueantes

### Moneda de plataforma

La moneda funcional tenant no define la moneda contractual de NaturalGestion. Debe decidirse si la plataforma factura en una sola moneda o en varias, qué moneda rige planes/períodos/facturas/pagos/aplicaciones, cómo se conserva el snapshot y cómo se tratan pagos en moneda distinta, comisiones, diferencias y reembolsos. No se infiere ARS como decisión de plataforma.

### Precisión y redondeo

No existe precisión SQL monetaria aprobada para este dominio. La escala de la moneda no define por sí sola precisión intermedia, escala final ni redondeo. Deben definirse por documento, impuesto, pago y aplicación, incluidos prorrateos y distribución determinista de residuos. No reutilizar escalas de dominios tenant por analogía.

### Fiscalidad

Pendientes: entidad legal emisora, jurisdicción, régimen, impuestos, numeración, documentos correctivos, conservación y revisión legal/contable. No se presume exención ni integración con ARCA.

### Proveedor de pagos

Pendientes: proveedor, cuenta, ambiente, medios aceptados, verificación criptográfica de webhooks, conciliación, comisiones, reembolsos, contracargos, credenciales y contingencia manual.

## 7. Acceso, RLS y privacidad

- Catálogo y cuentas de plataforma: solo roles/servicios de plataforma.
- Facturas y pagos visibles al comercio: proyección/API filtrada por comercio y permisos específicos.
- Escritura/confirmación de pagos y aplicaciones: servicios confiables; el tenant no puede crear pagos confirmados ni cambiar su estado contractual.
- Datos de tarjetas, tokens y secretos: fuera de las tablas accesibles por RLS comercial; nunca en claro.
- No aplicar mecánicamente una política RLS tenant genérica a las tablas G/H/G/X.
- Definir grants por tabla, rol y operación, vistas/proyecciones autorizadas, y pruebas negativas de aislamiento antes de DDL.

No se consideran cerradas las políticas RLS ni los grants ejecutables.

## 8. Pruebas mínimas propuestas (no ejecutadas)

- Precio/moneda/versionado snapshot no cambia al publicar una nueva versión de plan.
- Una factura emitida no se modifica; correcciones crean documentos/eventos compensatorios.
- Aplicación entre monedas distintas se rechaza mientras no exista política aprobada.
- Aplicaciones concurrentes no exceden pago confirmado ni saldo exigible de factura.
- Callback duplicado no duplica pago, aplicación ni reactivación.
- Pago pendiente/rechazado/no conciliado no reactiva la suscripción.
- Contracargo/reembolso compensa sin borrar el pago original.
- Un pago SaaS no crea movimientos en caja/fondos ni créditos del tenant.
- Un tenant no consulta ni modifica tablas de control de otro comercio.
- La numeración no colisiona entre emisores/series/tipos.
- Redondeo y distribución de residuos son deterministas y conciliables.
- La proyección visible al comercio no expone secretos ni datos de otros tenants.

## 9. Secuencia de cierre

1. Aprobar modelo comercial, moneda contractual de plataforma y precios/planes.
2. Definir entidad emisora, jurisdicción, régimen fiscal, impuestos y numeración con revisión legal/contable.
3. Seleccionar proveedor de pago y cerrar cuenta/ambiente, webhooks y conciliación.
4. Cerrar precisión, redondeo, prorrateos, pagos parciales, remanentes, comisiones y reembolsos.
5. Completar columnas físicas por entidad con nombre, tipo, precisión, nulabilidad, default y semántica, a partir de una fuente autoritativa.
6. Conciliar PK/UNIQUE/FK/índices, RLS/grants y restricciones agregadas.
7. Preparar DDL solo después de las decisiones anteriores y ejecutar pruebas reales en PostgreSQL aislado.

## 10. Estado de implementación

Esta ficha es documental y deliberadamente parcial. No se generó DDL, no se ejecutó SQL/PostgreSQL, no se conectó una pasarela, no se emitieron facturas y no se implementaron suscripciones, pagos, webhooks, RLS ni jobs. La etapa general del proyecto sigue siendo Etapa 2. M06 permanece bloqueado.


## 11. Cierre de seguridad del plano de control

El contrato detallado de roles funcionales, GRANT/REVOKE, RLS, proyecciones tenant, funciones privilegiadas, soporte JIT y pruebas negativas se registra en [CIERRE_SEGURIDAD_PLANO_CONTROL_SAAS_PRE_DDL.md](CIERRE_SEGURIDAD_PLANO_CONTROL_SAAS_PRE_DDL.md).

Regla esencial: `business_id` en una fila G/H identifica el comercio contratado, pero no convierte esa fila en tenant-owned ni habilita acceso SQL directo. El runtime comercial consulta mediante API/proyección autorizada. Los roles de servicio y privilegios PostgreSQL reales aún no están definidos ni implementados.
