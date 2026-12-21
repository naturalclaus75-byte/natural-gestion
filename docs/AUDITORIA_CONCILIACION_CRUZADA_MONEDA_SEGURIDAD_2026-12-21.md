# Auditoría de conciliación cruzada de moneda y seguridad — 21/12/2026

**Estado:** revisión documental transversal pre-DDL.  
**Ámbito:** moneda funcional tenant, catálogo global de monedas, documentos comerciales/financieros, moneda contractual SaaS, gastos y puente de avisos entre plataforma y comercios.  
**Límite:** no certifica columnas ni constraints desplegadas; no crea DDL ni ejecuta PostgreSQL.

## 1. Dictamen

La documentación es conceptualmente compatible en dos separaciones esenciales:

1. La moneda funcional de un comercio pertenece a `business_settings` y, en v1, los documentos comerciales/financieros confirmados conservan `currency_code` igual a esa moneda funcional al confirmar.
2. La moneda contractual de NaturalGestion pertenece al plano de control G/H y no se deriva de la moneda funcional tenant. Los pagos SaaS no entran en ledgers comerciales.

Sin embargo, permanecen brechas de materialización y dos fronteras de seguridad que requieren un cierre explícito:
- Las FK al catálogo global `currency_definitions` y la cobertura de todas las columnas monetarias documentales no están formalizadas en los diccionarios fuente.
- La transición de `subscription_notices` G/X a `notifications` X/T debe ser una materialización autorizada y trazable, no una exposición directa de tablas G/X.
- El permiso `subscription.payment_review.request_own` habilita únicamente una solicitud self vía servicio/proyección; debe conservarse fuera de cualquier camino de lectura o escritura directa de G/H.

## 2. Matriz de conciliación monetaria

| Ámbito | Fuente de moneda | Regla documentada | Estado |
|---|---|---|---|
| Comercio | `business_settings.functional_currency_code` | ISO 4217; ARS predeterminado para comercios argentinos | Concepto documentado; FK a catálogo global pendiente de formalización |
| Catálogo de monedas | `currency_definitions.code` | Catálogo global G; clave candidata UNIQUE por código | Clave candidata documentada; FK de consumidores no certificadas en DDL |
| Precios y listas tenant | `product_prices`, `branch_product_prices` e historiales | Referencia al catálogo; coincidencia con moneda funcional al publicar versión | Regla documentada; FK y validación transaccional pendientes |
| Documentos comerciales/financieros | Columnas `currency_code` de entidades T/B/H | Snapshot; en v1 coincide con moneda funcional vigente al confirmar | Regla documentada; inventario completo de columnas/FK pendiente |
| Gastos y pagos de gastos | Gasto, pago, componentes y asignaciones | Monedas compatibles; sin conversión implícita. Componentes conocidos incluyen `currency_code`, pero la cabecera del gasto/pago está incompleta | Brecha física y de conciliación pendiente |
| SaaS plataforma | Plan/versionado, período, factura, pago y aplicación G/H | Moneda contractual independiente de la funcional tenant; igualdad entre factura/pago/aplicación hasta aprobar conversión | Decisión de moneda plataforma y columnas físicas pendientes |

### 2.1 Distinción importante

El valor predeterminado ARS de `business_settings.functional_currency_code` no define la moneda de `subscription_plans`, `subscription_periods`, `subscription_invoices` ni `subscription_payments`. No hay contradicción entre ambas reglas porque pertenecen a dominios y propietarios distintos.

El redondeo comercial de precios tenant a múltiplos de $0,50 tampoco define precisión fiscal/contable de facturas SaaS. No trasladar esa regla al plano de plataforma.

### 2.2 Cierre de integridad monetaria requerido

- Formalizar FK de `business_settings.functional_currency_code` a `currency_definitions(code)`.
- Formalizar FK de las columnas `currency_code` identificadas en catálogo/precios/historiales y documentos monetarios.
- Completar el inventario de todas las entidades que almacenan importes: ventas, compras, cobros, pagos, gastos, asignaciones, créditos, caja/fondos y devoluciones.
- Validar en la misma transacción la coincidencia con moneda funcional vigente al confirmar/publicar.
- Para SaaS, definir moneda contractual por separado y no reutilizar el FK/valor de configuración tenant como sustituto de esa decisión.
- Cualquier conversión entre monedas requiere política expresa de tasa, fuente, fecha, precisión, diferencias y registro; mientras tanto, rechazar cruces.

## 3. Conciliación de gastos con caja/fondos y costos

La auditoría relacional de gastos y la matriz maestra coinciden en que:
- `expense_payment_components` es la fuente tipada de los movimientos de caja/fondos.
- `cash_movements` y `fund_movements` no deben registrar dos veces el mismo efecto económico.
- La cabecera de `expenses`, `expense_payments` y `expense_allocations` no tiene aún contrato físico completo.
- El componente contiene campos monetarios parciales, incluido `currency_code`, pero esto no demuestra la moneda autoritativa del gasto ni del pago.
- `expense_allocations` y `acquisition_cost_allocations` tienen propósitos diferentes; no se deben fusionar ni usar una para completar semánticamente la otra.

**Brecha detectada:** la regla “moneda de gasto, pago, componente, asignación y recepción debe coincidir cuando el dominio lo requiera” es correcta, pero todavía no puede convertirse en FK/constraint verificable porque faltan las columnas y claves candidatas de las cabeceras. La aceptación debe quedar como validación transaccional/trigger diferible y prueba de reconciliación, no como supuesto de que el campo ya existe.

## 4. Conciliación de seguridad SaaS → notificaciones tenant

### 4.1 Flujo autorizado

1. Un evento contractual append-only de G/H origina una intención lógica `subscription_notices` G/X.
2. Un servicio de plataforma valida evento, contrato, tenant, tipo, versión y destinatario autorizado.
3. El servicio materializa una notificación en `notifications` X/T con identidad de origen y clave idempotente.
4. `notification_deliveries` registra intentos por canal; reintentar la entrega no crea una segunda notificación lógica.
5. La notificación no modifica el estado contractual, no confirma pagos y no extiende/revoca grants.
6. El tenant solo lee la notificación ya materializada dentro de su propio ámbito y según permiso de destinatario.

### 4.2 Controles obligatorios

- No FK/RLS tenant genérica sobre `subscription_notices` ni acceso directo del runtime comercial a G/H o G/X.
- Materialización idempotente por evento/tenant/tipo/destinatario/versión.
- Destinatario resuelto server-side contra membresía vigente, permiso, alcance y estado contractual pertinente.
- No incluir secretos, referencias sensibles de cuenta, payloads crudos de webhook ni notas internas de plataforma.
- Las entregas son independientes del estado de atención y del estado contractual.
- La proyección tenant no es autoridad para reactivar, cancelar ni cambiar el contrato.
- Los grants offline siguen siendo G/X, emitidos por servicio, vinculados a dispositivo registrado y con vigencia máxima de 72 horas; la notificación no puede extenderlos.

**Estado:** separación conceptual documentada en matriz de entidades y políticas RLS; materialización física, grants, servicio, RLS/GRANT y pruebas reales pendientes.

## 5. Solicitud de revisión de pago propio

La regla de seguridad incorporada para `subscription.payment_review.request_own` es compatible con el plano G/H únicamente si se mantiene como capacidad limitada de solicitud:

- ámbito `self`: el comercio puede iniciar revisión de una discrepancia de su propio pago;
- evidencia y referencias permitidas se presentan mediante API autenticada;
- el comercio consulta una proyección pública y filtrada del caso;
- no hay acceso JIT, lectura de notas internas, acceso a webhooks crudos, confirmación, conciliación, aplicación, reembolso ni reactivación;
- la identidad/tenant se deriva server-side; no se acepta `business_id` del cliente como autoridad;
- el caso interno y su historial permanecen bajo control de plataforma.

**Punto de control:** este permiso no debe aparecer en plantillas como permiso financiero general ni ampliar los grants de runtime. Debe figurar como permiso tenant de autoservicio, separado de los permisos de operación del plano de control. Su inclusión final en el catálogo, perfiles y pruebas de autorización debe cotejarse antes de DDL.

## 6. Pruebas transversales pendientes

| ID | Caso | Resultado esperado |
|---|---|---|
| XMON-01 | Comercio con moneda funcional ARS publica precio tenant | La moneda se valida contra catálogo global; no altera moneda SaaS |
| XMON-02 | Cambio de moneda funcional tenant | No reescribe documentos confirmados ni períodos/facturas SaaS históricos |
| XMON-03 | Documento comercial confirmado en moneda distinta a la funcional vigente | Rechazo en v1 salvo política explícita aprobada |
| XMON-04 | Gasto/pago/componente/asignación con moneda divergente | Rechazo transaccional; no movimiento parcial de caja/fondos |
| XMON-05 | Pago SaaS aplicado a factura tenant o pago tenant aplicado a factura SaaS | Rechazo estructural y de servicio |
| XMON-06 | Factura/pago/aplicación SaaS con monedas distintas | Rechazo hasta aprobar conversión explícita |
| XSEC-01 | Runtime tenant consulta directamente `subscription_notices` o G/H/G/X | Denegado |
| XSEC-02 | Worker materializa el mismo aviso dos veces | Una sola notificación lógica; entregas idempotentes |
| XSEC-03 | Destinatario fue revocado antes de materialización | No se entrega a membresía no elegible |
| XSEC-04 | Notificación SaaS leída/entregada | No cambia suscripción ni grant |
| XSEC-05 | Tenant solicita revisión de pago ajeno | Denegado/sin filtración |
| XSEC-06 | Tenant solicita revisión de su pago | Crea caso self limitado; no confirma ni aplica pago |
| XSEC-07 | Restauración tenant antigua intenta restaurar estado contractual/grant revocado | Se conserva la autoridad del plano de control actual |

**Estado:** casos propuestos; no ejecutados.

## 7. Acciones de cierre

1. Añadir la cobertura de FK al catálogo global de monedas al inventario de bloqueantes físicos.
2. Completar el diccionario de columnas monetarias de gastos y documentos tenant.
3. Mantener separadas las políticas monetarias tenant y SaaS hasta que se apruebe la moneda contractual de plataforma.
4. Incorporar el flujo de materialización de avisos y el permiso self de revisión de pago al checklist de autorización y pruebas.
5. Conciliar las vistas/proyecciones con el catálogo de permisos y RLS antes de cualquier DDL.
6. Ejecutar pruebas PostgreSQL reales solo después de completar las fuentes físicas y decisiones necesarias.

## 8. Declaración de ejecución

Auditoría documental solamente. No se crearon columnas, FK, políticas, permisos ejecutables, workers ni endpoints. No se ejecutó SQL/PostgreSQL ni se corrieron pruebas. M06 permanece bloqueado.
