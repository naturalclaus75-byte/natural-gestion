# Matriz de cierre monetario SaaS — pre-DDL

**Fecha:** 21 de diciembre de 2026.  
**Estado:** conciliación documental; decisiones comerciales/fiscales y contrato físico incompletos.  
**Ámbito:** facturación de la plataforma NaturalGestion, separada de las finanzas de cada comercio.  
**Dependencias revisadas:** diccionario físico SaaS, auditoría monetaria SaaS, matriz de cobertura física, revisión relacional y matriz de ciclo de vida.

## 1. Dictamen

El modelo funcional define de forma suficiente la separación de responsabilidades entre plan, contrato, período, factura, pago y aplicación. Sin embargo, no hay nombres ni tipos SQL monetarios confirmados en las entidades de suscripción. No se puede declarar una moneda de facturación, precisión, escala, redondeo, fiscalidad ni proveedor de pagos como decisión cerrada.

La plataforma no debe heredar la moneda funcional de cada comercio ni registrar los cobros SaaS en sus ledgers de caja/fondos. La especificación continúa siendo pre-DDL y M06 permanece bloqueado.

## 2. Entidades y responsabilidad monetaria

| Entidad | Responsabilidad monetaria | Estado de cierre |
|---|---|---|
| `subscription_plans` | Precio publicado, moneda contractual, periodicidad, prestaciones y límites por versión | Lógica definida; columnas, tipos, moneda, precisión y vigencia no cerrados. Usar este nombre canónico; no crear una tabla paralela `plans`. |
| `subscriptions` | Contrato vigente asociado al comercio | No se confirma importe propio; debe referenciar plan/versionado y períodos. |
| `subscription_periods` | Snapshot del precio, moneda, versión, prestaciones y límites aplicables al período | Snapshot exigido; columnas, escala, zona horaria y regla de anclaje mensual pendientes. |
| `subscription_invoices` | Documento de cargo con conceptos, base, impuestos si aplican, total, moneda, emisor, destinatario y fechas | Bloqueada por moneda, precisión, fiscalidad, emisor, numeración y columnas físicas. Inmutable una vez emitida. |
| `subscription_payments` | Hecho de dinero recibido por la plataforma, con moneda, referencia, proveedor/canal, estado y conciliación | Bloqueada por proveedor/cuenta/ambiente, moneda, columnas, verificación, comisiones, reversos y conciliación. |
| `subscription_payment_applications` | Aplicación parcial/total de un pago a una factura | Bloqueada por columnas, moneda, precisión, FK, idempotencia y límites agregados concurrentes. |
| `subscription_adjustments` | Ajustes/créditos/descuentos/documentos correctivos | Opcional y no habilitada; no crear hasta aprobar política, catálogo de tipos, autorización y tratamiento fiscal. |
| `subscription_events` | Historia de transiciones contractuales | Append-only; no debe duplicar importes ni sustituir documentos/pagos/aplicaciones. |

La existencia de una fila en la matriz maestra no prueba que la tabla esté desplegada ni que los campos lógicos sean columnas SQL.

## 3. Separación de moneda y ledgers

1. La moneda funcional de un comercio pertenece a su configuración tenant.
2. La moneda contractual de NaturalGestion pertenece al plano de control de la plataforma.
3. No inferir ARS como moneda de plataforma porque sea el valor predeterminado para comercios argentinos.
4. No asumir una única moneda de plataforma ni multimoneda: la decisión sigue pendiente.
5. No aplicar un pago a una factura de moneda distinta hasta que exista política aprobada de conversión, tasa, fuente, fecha, comisiones, diferencias y tratamiento contable.
6. Los pagos SaaS no se insertan en `cash_movements`, `fund_movements`, `receivable_payments`, `supplier_payments`, créditos ni cuentas corrientes del comercio.
7. Los remanentes de pagos SaaS quedan no aplicados en el plano de control. No se convierten automáticamente en crédito del comercio ni se trasladan a otro contrato.
8. La moneda y el importe aplicados deben quedar trazables en cada documento y aplicación, sin reinterpretar historia por cambio de catálogo.

## 4. Invariantes monetarias ya respaldadas por el modelo lógico

### 4.1 Plan y período

- La versión publicada del plan contiene las condiciones económicas y comerciales que acepta el contrato.
- Cada período conserva el snapshot del plan/versionado, precio, moneda, periodicidad, prestaciones y límites.
- Publicar una nueva versión no modifica períodos iniciados ni facturas emitidas.
- La suscripción no debe duplicar importes que ya se conservan como snapshot de período/factura, salvo que se apruebe una necesidad contractual concreta.

### 4.2 Factura

- La factura emitida es inmutable.
- Debe conservar conceptos, base, impuestos cuando correspondan, total, moneda, fechas, emisor, destinatario y snapshots.
- El saldo exigible es derivado de la factura y de las aplicaciones/compensaciones contabilizadas; no es un campo editable que pueda contradecir los hechos.
- Las correcciones requieren documentos compensatorios tipados y política fiscal aprobada. No usar importes negativos libres como sustituto de notas de crédito/débito.
- La factura base de un período debe emitirse una sola vez, con idempotencia.

### 4.3 Pago

- Un pago iniciado, pendiente, rechazado o no conciliado no equivale a dinero recibido confirmado y no reactiva una suscripción.
- La confirmación requiere verificación de fuente, cuenta/ambiente, referencia, importe y moneda.
- La referencia externa debe ser única en el contexto del proveedor/cuenta/ambiente cuando el proveedor la distinga; el procesamiento debe ser idempotente.
- El pago confirmado es un hecho histórico; reversos, reembolsos y contracargos se registran como hechos compensatorios sin borrar el original.
- El proveedor de pagos SaaS está diferido por decisión del titular; el contrato interno debe permanecer neutral a proveedor. No agregar SDK, webhook específico, credenciales ni nombres de campos de un proveedor no elegido.

### 4.4 Aplicación

- Una aplicación es positiva y referencia un pago confirmado y una factura del mismo comercio contractual.
- Una aplicación debe conservar moneda compatible con pago y factura.
- La suma de aplicaciones/compensaciones no puede superar el pago confirmado disponible ni el saldo exigible de la factura.
- Se admiten aplicaciones parciales y un pago puede distribuirse entre varias facturas, siempre dentro del mismo comercio contractual y moneda.
- Locks y transacción serializada protegen los límites concurrentes.
- El remanente queda no aplicado; no se asigna automáticamente a otra factura ni se transforma en crédito comercial del tenant.
- El saldo de factura se deriva de total exigible menos aplicaciones/compensaciones válidas.

## 5. Precisión y redondeo: no confundir escalas

No existe precisión SQL aprobada para este dominio. Antes de DDL se deben definir separadamente:

1. precisión de precio unitario publicado;
2. precisión intermedia de prorrateos/cálculos;
3. escala final de base imponible e impuesto;
4. escala del total documental;
5. escala de pagos y aplicaciones;
6. modo de redondeo y regla de empates;
7. distribución determinista de residuos cuando un importe se divide entre conceptos/facturas;
8. tolerancia cero o criterio explícito de conciliación entre importe confirmado, aplicado y saldo.

No reutilizar el redondeo comercial tenant de ARS a múltiplos de $0,50 ni las escalas de costos/compras. El redondeo comercial de precios de comercios no define el redondeo fiscal/contable de facturas SaaS.

## 6. Fiscalidad y numeración

Permanecen sin definir:
- entidad legal emisora;
- jurisdicción y régimen aplicable;
- condición fiscal de emisor y destinatario;
- impuestos, alícuotas, exenciones y momento imponible;
- tipo de comprobante, serie/punto de venta y numeración;
- documentos correctivos, notas de crédito/débito y su vinculación;
- conservación legal y evidencia de emisión.

No asumir que la plataforma está exenta, que emitirá comprobantes internos únicamente, ni que debe integrarse con ARCA. Es una definición propia del plano SaaS y requiere revisión legal/contable antes de materializar el documento fiscal.

## 7. Integridad relacional y seguridad

Las relaciones lógicas requeridas son:
- plan/versionado publicado → suscripción y período;
- suscripción/comercio → período;
- factura → mismo comercio, suscripción y período;
- pago → comercio/contrato y contexto de cuenta/ambiente;
- aplicación → pago y factura del mismo comercio y moneda;
- evento → suscripción y comercio.

Las tuplas exactas, columnas, claves candidatas e índices no están demostrados en todos los diccionarios. Las FK deben ser tenant-safe y probar pertenencia al mismo comercio; los límites agregados de aplicación requieren servicio/locks y no se resuelven con CHECK de fila.

Las entidades G/H pertenecen al plano de control. El runtime comercial no recibe acceso SQL directo. El comercio consulta una proyección/API autorizada y filtrada. Los servicios de plataforma tienen identidades separadas, privilegio mínimo y auditoría. Ninguna aplicación SaaS debe abrir movimientos en ledgers tenant.

## 8. Dependencias del ciclo de vida

El ciclo contractual ya define que:
- la gracia por impago es de siete días corridos;
- el pago conciliado/aplicado que regulariza deuda exigible permite reactivar;
- un pago pendiente o un comprobante aportado por el comercio no basta;
- la cancelación programada no borra deuda ni acorta el período abonado;
- la retención posterior a cancelación es de 90 días;
- los grants offline tienen una vigencia máxima de 72 horas.

Estas reglas de acceso no determinan moneda, precio, impuesto ni precisión. El worker de vencimientos solo puede evaluar saldo exigible derivado de documentos y aplicaciones confirmadas; no debe tratar una intención de pago o un callback sin verificar como cancelación de deuda.

## 9. Matriz de bloqueantes y dependencias

| Bloqueante | Estado | Qué habilita su cierre |
|---|---|---|
| Nombre canónico de catálogo | Resuelto documentalmente: `subscription_plans` | No crear tabla paralela `plans`. |
| Modelo de precio/versionado | Parcial | Fuente física, columnas, vigencia y snapshot por versión. |
| Moneda de plataforma | Pendiente | Decisión de una o varias monedas y moneda contractual de plan/período/factura/pago. |
| Precisión y redondeo | Pendiente | Especificación por precio, documento, impuesto, pago, aplicación y residuo. |
| Fiscalidad/emisor/numeración | Pendiente | Definición legal/contable y contrato documental. |
| Proveedor de pago | Diferido | Adaptador neutral mientras tanto; no integrar proveedor. |
| Pago y conciliación | Parcial | Estados, evidencia, idempotencia, referencias, reembolso/contracargo y proceso manual. |
| Aplicaciones concurrentes | Lógica definida; físico pendiente | Columnas, FK, claves, índices, locks y pruebas. |
| Ajustes | No habilitados | Política y catálogo de documentos compensatorios. |
| Diccionario físico columna a columna | Pendiente | Fuente autoritativa de diseño para todas las entidades monetarias. |
| RLS/GRANT y proyección | Documental | Implementación y pruebas negativas del plano G/H. |

## 10. Pruebas de aceptación monetaria (planificadas, no ejecutadas)

- SaaS-MON-01: publicar nuevo precio no altera período ni factura histórica.
- SaaS-MON-02: factura, período y versión contractual conservan el mismo snapshot de precio/moneda.
- SaaS-MON-03: una aplicación con moneda distinta se rechaza.
- SaaS-MON-04: suma aplicada no supera pago confirmado disponible.
- SaaS-MON-05: suma aplicada no supera saldo exigible de factura.
- SaaS-MON-06: aplicaciones concurrentes no generan sobreaplicación.
- SaaS-MON-07: callback duplicado no duplica pago, aplicación ni reactivación.
- SaaS-MON-08: pago pendiente/rechazado/no conciliado no reactiva contrato.
- SaaS-MON-09: reversión/contracargo compensa sin borrar pago original.
- SaaS-MON-10: remanente permanece no aplicado y no migra a crédito tenant.
- SaaS-MON-11: pagos SaaS no crean movimientos en caja/fondos ni cuentas corrientes tenant.
- SaaS-MON-12: numeración documental no colisiona por emisor/serie/tipo/número.
- SaaS-MON-13: redondeo y distribución de residuos son deterministas y conciliables.
- SaaS-MON-14: tenant no consulta ni modifica tablas G/H de otro comercio.
- SaaS-MON-15: factura emitida no admite UPDATE/DELETE ordinario.

## 11. Próxima secuencia de trabajo

1. Obtener una fuente autoritativa de columnas/tipos o una aprobación de diseño lógico a físico para las entidades monetarias SaaS.
2. Cerrar moneda contractual de plataforma; si la decisión se difiere, mantenerla como bloqueante y no asignar valor por defecto.
3. Cerrar fiscalidad, emisor, documentos y numeración.
4. Cerrar precisión/redondeo por moneda y documento.
5. Completar pagos/aplicaciones neutrales a proveedor, sin activar integración externa.
6. Conciliar matriz maestra, FK, índices, RLS/grants y proyecciones.
7. Preparar DDL y pruebas solo tras cerrar los bloqueantes.

## 12. Estado de implementación

Esta matriz es documental. No se agregaron columnas, tipos, moneda, precisión, impuestos, proveedor ni reglas no aprobadas. No se generó DDL, no se ejecutó PostgreSQL, no se conectó una pasarela ni se emitieron facturas. M06 permanece bloqueado.
