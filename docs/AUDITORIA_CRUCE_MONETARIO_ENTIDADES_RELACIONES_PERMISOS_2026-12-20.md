# Auditoría cruzada monetaria: entidades, relaciones, RLS y permisos — 20/12/2026

**Estado:** revisión documental cruzada; no es DDL, migración, implementación ni certificación PostgreSQL.  
**Alcance:** cotejo del inventario monetario global con la matriz maestra de entidades, la matriz de relaciones/FK/restricciones, los perfiles RLS y el catálogo atómico de permisos.  
**Corte:** rama `main`, documentación consultada el 20/12/2026.

## 1. Dictamen

La documentación es **coherente en la separación de dominios y responsabilidades**, pero no alcanza un cierre físico ni autoriza M06.

Se confirman cuatro planos que no deben mezclarse:

1. Finanzas comerciales del tenant: ventas, compras, cuentas corrientes, gastos, caja y fondos.
2. Valuación de inventario: eventos/capas de costo, separados de precios y de movimientos de dinero.
3. Control SaaS de plataforma: contratos, períodos, facturas, pagos y aplicaciones de suscripción.
4. Autorización y seguridad: RLS limita filas; los permisos atómicos y la API autorizan operaciones; ninguno sustituye a las FK ni a los controles transaccionales.

La matriz maestra mantiene 202 entidades documentales. Ese número no significa que existan 202 tablas desplegadas. No se encontraron migraciones productivas ni evidencia de ejecución PostgreSQL en este alcance.

## 2. Conciliación por dominio

### 2.1 Moneda global y configuración tenant

- `currency_definitions` es catálogo global (G), sin `business_id`; `code` es clave candidata UNIQUE.
- `business_settings.functional_currency_code` define una sola moneda funcional por comercio en v1. ARS es el valor inicial previsto para comercios argentinos.
- La matriz relacional exige FK hacia `currency_definitions(code)`, pero la FK exacta sigue pendiente de formalización en los diccionarios fuente.
- Precios e historiales referencian la moneda global; la igualdad con la moneda funcional debe validarse al publicar.
- La moneda funcional tenant no determina la moneda de facturación SaaS.

**Resultado:** regla funcional consistente; falta materializar y cotejar FK, tipos, nulabilidad, índices y tratamiento de catálogo deshabilitado.

### 2.2 Costos de inventario

- `product_cost_events` es ledger append-only de valuación y se vincula mediante fuentes tipadas y movimientos de inventario.
- `negative_stock_cost_layers` conserva capas de costo provisional.
- Las FK tipadas y la relación evento de costo → movimiento están descritas; la validación de sucursal/producto/unidad/cantidad y los controles diferibles siguen siendo pre-DDL.
- Ninguna de las dos entidades tiene moneda histórica inequívoca demostrada. No se puede interpretar su valor con la moneda funcional actual.
- Fórmulas de valuación, devoluciones, ajustes, transferencias, transición de método, precisión y redondeo permanecen parcialmente abiertas.

**Resultado:** bloqueo crítico. No asignar `currency_code` por inferencia ni habilitar conciliación monetaria final hasta definir snapshot o referencia inmutable de moneda histórica.

### 2.3 Gastos, pagos y asignaciones

Entidades de la matriz maestra:
- `expenses`: documento de gasto, de comercio o imputado a sucursal; fuente financiera única.
- `expense_payments`: pagos parciales por sucursal.
- `expense_payment_components`: componentes multimedio vinculados a caja/fondos.
- `expense_allocations`: distribución del gasto, sin crear un segundo egreso.
- `acquisition_cost_allocations`: asignación de costo de adquisición, distinta de `expense_allocations`.

Conciliación física:
- El diccionario de gastos ya identifica parcialmente `expense_payment_components`; el ordinal canónico es `component_sequence`, no `component_number`.
- El componente tiene `amount` y `currency_code`; sus componentes deben sumar exactamente el importe del pago.
- Los ledgers de caja/fondos apuntan al componente. El componente no mantiene FK inversa y no puede producir doble efecto.
- No están cerradas las columnas físicas de `expenses`, `expense_payments` y `expense_allocations`, ni la moneda de cabecera, impuestos, fechas, estados, reversos, tipos, FK e índices.
- La capitalización de gastos permanece deshabilitada por defecto hasta que exista política explícita.
- La exclusión cruzada entre `cash_movements` y `fund_movements`, y los acumulados de pagos/asignaciones, requieren control transaccional y concurrencia.

Conciliación RLS/permisos:
- El inventario RLS clasifica `expenses` como T/B, con ámbito por fila; `expense_payments` como B/H y `expense_allocations` como H/T.
- El catálogo dispone de `expenses.read`, `expenses.manage`, `expenses.pay` y `expenses.allocate`.
- El permiso no reemplaza el alcance de sucursal. Los pagos confirmados y asignaciones históricas requieren inmutabilidad y reversión compensatoria.

**Brecha abierta:** el catálogo no identifica una capacidad específica de reversión/aprobación de reversos de gastos, aunque el dominio exige reversos compensatorios. No crear un permiso por analogía: resolverlo expresamente en el catálogo y las matrices antes del DDL.

### 2.4 Compras, proveedores, caja y fondos

- Los diccionarios de compras/proveedores y caja/fondos identifican importes y monedas en documentos, obligaciones, pagos, componentes y movimientos.
- Las matrices relacionales describen FK tenant-safe, fuentes tipadas, sumas de componentes, aplicaciones y reversos.
- La moneda de cabecera debe gobernar los renglones/componentes que no tengan snapshot independiente.
- Persisten constraints agregadas, índices hijos definitivos, serialización de reversos, pruebas concurrentes y decisiones de capitalización/valuación de devoluciones.
- No confundir crédito de proveedor o cliente con efectivo de caja.

**Resultado:** cobertura física documental amplia, pero no lista para producción ni para DDL sin completar constraints y pruebas.

### 2.5 Facturación SaaS

- `subscription_plans`, `subscriptions`, `subscription_periods`, `subscription_invoices`, `subscription_payments` y `subscription_payment_applications` pertenecen al plano de control G/H de plataforma.
- No deben crear movimientos en caja/fondos ni pagos, créditos o cuentas corrientes del tenant.
- El inventario RLS los mantiene fuera del acceso directo comercial; el comercio recibe una proyección/API autorizada.
- La matriz relacional exige coincidencia de comercio/contrato/período, idempotencia, moneda compatible y límites agregados de aplicaciones.
- El diccionario físico controlado declara que no hay columnas monetarias SQL confirmadas para este dominio. Precio, moneda, base, impuestos, total, pago y aplicación son requisitos conceptuales hasta contar con fuente física.
- La moneda contractual de plataforma, precisión, redondeo, fiscalidad, emisor y proveedor de pagos siguen abiertos. El proveedor se difirió expresamente; se conserva el adaptador neutral.
- El catálogo separa permisos de plataforma, entre ellos `platform.plans.manage`, `platform.subscriptions.manage` y `platform.billing.reconcile`. La familia `platform.*` es reservada y no se asigna a membresías comerciales.

**Resultado:** separación de planos coherente; cobertura física monetaria todavía conceptual. No inferir ARS ni la moneda funcional tenant para facturación de plataforma.

## 3. Conciliación transversal de controles

| Eje | Estado | Brecha que impide cierre |
|---|---|---|
| Identidad de moneda | Regla v1 definida | FK global exacta y catálogo/versionado |
| Herencia de moneda | Definida conceptualmente por cabecera en varias cadenas | FK/trigger/servicio y pruebas por cadena |
| Precisión y redondeo | No existe NUMERIC universal; redondeo comercial ARS a $0,50 confirmado | Precisión interna por dominio y reglas contables pendientes |
| Costos históricos | No cerrado | Snapshot/referencia de moneda inequívoca |
| Gastos | Componente parcialmente definido | Cabeceras, pagos, asignaciones y reversos columna por columna |
| SaaS | Separación de plano confirmada | Columnas monetarias, moneda, fiscalidad y proveedor |
| FK/UNIQUE/índices | Relaciones ampliamente descritas | Cotejo columna real ↔ clave padre ↔ índice hijo |
| RLS | Perfiles por entidad documentados | Políticas SQL, FORCE RLS, grants y pruebas negativas |
| Permisos | Catálogo atómico y segregación documentados | Cerrar autorización de reversos de gastos y conciliar matrices |
| Agregados/concurrencia | Contratos conceptuales definidos | Triggers/servicios/locks y pruebas ejecutadas |
| Auditoría/reversión | Append-only y compensación como principio | Contratos físicos completos por dominio |

## 4. Inconsistencias y correcciones a mantener

1. `component_sequence` es el ordinal único de `expense_payment_components`; retirar toda referencia residual a `component_number` en matrices, índices y resúmenes.
2. Mantener separados `expense_allocations` y `acquisition_cost_allocations`; no tratarlos como sinónimos.
3. No introducir FK inversa desde componentes a movimientos de caja/fondos; la dirección normativa es ledger → componente fuente.
4. Mantener separadas las finanzas tenant y la facturación SaaS de plataforma.
5. No usar el redondeo comercial de $0,50 para redondear costos internos.
6. No inferir moneda histórica de costos desde `business_settings.functional_currency_code`.
7. La existencia de un permiso `expenses.pay` no concede automáticamente reversión ni aprobación de reversos.

## 5. Secuencia de cierre recomendada

1. Completar el diccionario físico de gastos con fuente autoritativa para las columnas ausentes; cotejar tipos, nulabilidad, defaults, claves candidatas e índices.
2. Resolver autorización de reversos de gastos y reflejarla en catálogo, clasificación técnica, segregación y plantillas de roles.
3. Completar el manifiesto monetario por columna y herencia de moneda de gastos/pagos/componentes/asignaciones.
4. Cerrar la moneda histórica de eventos y capas de costo antes de aprobar fórmulas/precisión.
5. Definir moneda contractual, fiscalidad y precisión SaaS cuando se retome la definición comercial; el proveedor de pagos puede seguir diferido.
6. Conciliar cada FK/UNIQUE/índice con columnas físicas y perfiles RLS; luego generar pruebas de aislamiento, sumas, reversos e idempotencia.
7. Ejecutar harness y pruebas PostgreSQL solo después de completar las fuentes físicas y los bloqueantes anteriores.

## 6. Límites y estado de implementación

- Esta auditoría no modifica decisiones comerciales ni contables ya aprobadas.
- No inventa columnas ni tipos para gastos o SaaS.
- No crea DDL, migraciones, triggers, políticas RLS, grants, API ni workers.
- No se ejecutó SQL ni PostgreSQL.
- **M06 continúa bloqueado.**
- NaturalClaus permanece independiente y sin modificaciones.
