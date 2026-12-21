# Auditoría física monetaria de suscripciones y facturación SaaS

**Fecha:** 20/12/2026  
**Estado:** auditoría documental pre-DDL; no es DDL, migración ni implementación.

## 1. Dictamen ejecutivo

El dominio SaaS está conceptualmente separado de las finanzas de cada comercio y dispone de reglas de ciclo contractual, idempotencia, conciliación y acceso. Sin embargo, el diccionario físico disponible es preliminar: no contiene columnas SQL completas, tipos, nulabilidad, defaults ni snapshots monetarios verificables para las entidades de facturación.

La revisión relacional define claves candidatas y relaciones necesarias, pero varias son requisitos de diseño y no demuestran que las columnas o constraints existan en un esquema ejecutable. No se puede certificar aún la estructura monetaria columna por columna ni preparar DDL seguro.

## 2. Separación de planos confirmada

Las entidades SaaS pertenecen al plano de control de plataforma (G/H), asociadas contractualmente a un comercio. No son ledgers tenant ni se registran en receivable_payments, supplier_payments, cash_movements, fund_movements, settlements, cuentas corrientes, créditos comerciales o costos de inventario del tenant.

El comercio consulta una proyección/API filtrada y autorizada; no accede directamente a las tablas de plataforma. Los cobros SaaS no conceden al personal de plataforma acceso ordinario a productos, clientes, ventas, saldos o costos del tenant.

## 3. Inventario monetario por entidad

| Entidad | Evidencia documental | Campos monetarios físicos comprobados | Cierre pendiente |
|---|---|---|---|
| subscription_plans / versiones | Precio, moneda, periodicidad, prestaciones y límites por versión | Ninguno con nombre y tipo SQL confirmados | Definir tabla canónica frente a plans; columnas precio/moneda/periodicidad, tipos, vigencia y versionado |
| subscriptions | Contrato por comercio y estado autoritativo | No se identifica importe monetario propio confirmado | Definir si solo referencia plan/período o conserva snapshot contractual; claves/estados |
| subscription_periods | Precio, moneda, periodicidad y prestaciones snapshot | No se identifican nombres de columnas ni tipos SQL monetarios | Importe snapshot, código moneda, precisión, fecha de precio, versión plan y reglas de ciclo |
| subscription_invoices | Número/referencia, emisor/destinatario, conceptos, base/impuestos cuando aplique, total, moneda, fechas, estado y snapshot | Ningún nombre/tipo SQL de importes o moneda confirmado | Columnas y tipos de base, impuestos, total, moneda, vencimiento, emisión, numeración, emisor y snapshot |
| subscription_payments | Importe/moneda, fecha, canal/proveedor, referencia externa, confirmación, idempotencia y conciliación | Ningún nombre/tipo SQL de importe/moneda confirmado | Columnas, tipos, cuenta/ambiente proveedor, estado, referencia, conciliación, reversión/contracargo |
| subscription_payment_applications | Importe aplicado, moneda, fecha, actor/proceso y clave idempotente | Ningún nombre/tipo SQL de importe/moneda confirmado | Columnas, tipos, FK compuestas, moneda heredada/propia, locks y acumulados |
| subscription_adjustments | Entidad opcional; tipo, motivo, autorización, moneda, importe y documento afectado | Ningún nombre/tipo SQL confirmado | Decidir si se habilita; no permitir importes negativos libres ni crearla sin política |
| subscription_events | Eventos append-only de estados y transiciones | No es ledger monetario; debe referenciar el hecho contractual sin duplicar importes | FK/evento de origen y evidencia de cambios de precio/pago |

La tabla diferencia conceptos funcionales de columnas físicas demostradas. El diccionario actual no permite afirmar que existan campos amount, currency_code, total_amount, tax_amount o equivalentes en estas tablas.

## 4. Reglas financieras y contractuales ya documentadas

1. El precio aplicado debe quedar snapshot en el período/factura; un cambio del catálogo no reescribe historia.
2. Las facturas emitidas son inmutables; las correcciones se registran mediante documento/ajuste compensatorio conforme al régimen legal.
3. Los pagos son hechos recibidos por la plataforma, con confirmación verificada, idempotencia y referencia externa única por proveedor/cuenta/ambiente cuando exista.
4. Un pago puede aplicarse a varias facturas y una factura recibir varias aplicaciones.
5. La suma aplicada no puede superar el pago confirmado ni el saldo exigible de la factura; el remanente no se convierte automáticamente en crédito comercial del tenant.
6. Aplicaciones entre monedas diferentes están prohibidas hasta definir política explícita. No hay conversión silenciosa.
7. Un pago iniciado, pendiente o no conciliado no reactiva la suscripción.
8. Webhooks se verifican criptográficamente y se procesan idempotentemente; un callback duplicado no duplica pagos ni aplicaciones.
9. Reversos, contracargos y devoluciones se registran como hechos/eventos compensatorios, sin borrar el pago original.
10. Los cobros SaaS nunca se contabilizan en cajas, fondos o cuentas corrientes del tenant.

## 5. Claves y relaciones que requieren materialización

- Plan: UNIQUE por código y versión; referencia a versión inmutable.
- Suscripción: UNIQUE por business_id/id y unicidad parcial por comercio para estados contractuales no finalizados.
- Período: claves compuestas tenant-safe, número único dentro de contrato y exclusión temporal sin solapamiento por comercio, incluso entre contratos diferentes.
- Factura: FK compuesta a comercio, contrato y período; número único por emisor/serie/tipo/número; una factura base por período/tipo.
- Pago: FK tenant-safe; referencia externa única por proveedor/cuenta/ambiente y clave idempotente.
- Aplicación: FK compuesta al pago y factura del mismo comercio; misma moneda; importes positivos; acumulados concurrentes protegidos por locks y validación transaccional.
- Ajuste: solo si se aprueba la funcionalidad, ligado al documento/contrato afectado y con referencia/idempotencia.
- Evento: estado actual y evento append-only en la misma transacción.

Estas claves y restricciones están especificadas como requisitos; no se encontraron migraciones ni DDL ejecutable que prueben su existencia.

## 6. Moneda, precisión y fiscalidad

**Moneda.** La política tenant v1 indica una moneda funcional por comercio. La facturación SaaS pertenece a la plataforma operadora y debe tener una moneda contractual/facturación explícita, no inferida del comercio ni del catálogo actual. Antes del DDL debe definirse si la plataforma tendrá una o varias monedas; moneda de plan, período, factura, pago y aplicación; snapshots y validaciones; tratamiento de pagos en moneda distinta, diferencias, comisiones y reembolsos. Hasta resolverlo: prohibir aplicaciones entre monedas distintas y no convertir automáticamente. La regla tenant de ARS no debe extrapolarse al plano de control.

**Precisión y redondeo.** No hay precisión SQL monetaria definida para estos objetos. No asignar NUMERIC(p,s) universal ni reutilizar por inferencia escalas de compras/ventas del tenant. Definir precisión intermedia, escala de documento, redondeo fiscal/comercial, impuestos, prorrateos y residuo de aplicaciones por moneda y jurisdicción.

**Fiscalidad.** Siguen pendientes entidad legal emisora, jurisdicción, régimen, impuestos, numeración, notas de crédito y revisión legal/contable. No asumir integración ARCA ni exención.

## 7. Riesgos y decisiones pendientes

1. Catálogo canónico: subscription_plans debe formalizar/reemplazar plans sin duplicar tablas.
2. Precio y moneda snapshot: columnas exactas en versión de plan, período y factura.
3. Moneda de plataforma: política de una o varias monedas, separada de moneda funcional tenant.
4. Precisión y redondeo por factura, impuesto, pago y aplicación.
5. Impuestos, jurisdicción, emisor, numeración y documentos correctivos.
6. Proveedor de pagos, cuenta, ambiente, webhooks, conciliación, contracargos y reembolsos.
7. Pagos parciales, remanentes y ajustes/créditos de plataforma.
8. FK/UNIQUE/índices y controles agregados para aplicaciones concurrentes.
9. RLS/grants de plataforma y proyección API; no aplicar RLS tenant genérica a tablas G/H/G/X.
10. Pruebas PostgreSQL reales, incluidas idempotencia, concurrencia, moneda incompatible y reversos.

## 8. Pruebas propuestas

- SaaS-MON-01: cambio de precio del plan no altera períodos ni facturas históricas.
- SaaS-MON-02: moneda de factura coincide con período/contrato y pago aplicado.
- SaaS-MON-03: aplicación entre monedas diferentes se rechaza.
- SaaS-MON-04: suma de aplicaciones concurrentes no supera el pago confirmado.
- SaaS-MON-05: suma aplicada a factura no supera saldo exigible.
- SaaS-MON-06: callback duplicado no duplica pago ni aplicación.
- SaaS-MON-07: pago pendiente/rechazado no reactiva suscripción.
- SaaS-MON-08: reversión/contracargo compensa sin borrar el pago original.
- SaaS-MON-09: pagos SaaS no generan movimientos de caja/fondos del tenant.
- SaaS-MON-10: tenant no consulta tablas de control de otros comercios ni escribe pagos confirmados.
- SaaS-MON-11: numeración documental no colisiona entre emisores/series/tipos.
- SaaS-MON-12: redondeo y distribución de residuos son deterministas y conciliables.

Pruebas propuestas; no ejecutadas.

## 9. Secuencia de cierre

1. Aprobar modelo comercial, fiscal y moneda de facturación de plataforma.
2. Cerrar catálogo de planes/versiones y precio snapshot.
3. Crear diccionario físico columna por columna de planes, suscripciones, períodos, facturas, pagos, aplicaciones y ajustes opcionales.
4. Conciliarlo con matriz maestra, relaciones, RLS y catálogo de monedas.
5. Formalizar claves candidatas, FK, índices y constraints agregadas.
6. Definir integración de proveedor y conciliación.
7. Preparar DDL solo tras cerrar decisiones; ejecutar pruebas en PostgreSQL aislado.
8. Habilitar el módulo solo tras aprobar pruebas y controles de acceso.

## 10. Conclusión

La separación conceptual y las reglas de negocio del SaaS están bien encaminadas, pero el esquema físico monetario sigue sin cerrar. No se puede declarar inventario monetario completo ni producir DDL seguro con el diccionario actual. Esta auditoría identifica qué campos y decisiones no están demostrados, sin inventarlos.

No se generó DDL, no se ejecutó SQL/PostgreSQL, no se conectó una pasarela ni se implementó facturación. M06 permanece bloqueado.

## Fuentes revisadas

- DICCIONARIO_FISICO_SUSCRIPCIONES_FACTURACION_SAAS_CONTINUIDAD.md §§1–4, 9–11.
- REVISION_FISICA_RELACIONAL_SUSCRIPCIONES_FACTURACION_CONTINUIDAD.md §§3–7, 13–15.
- MATRIZ_ENTIDADES_POSTGRESQL.md; MATRIZ_RELACIONES_CLAVES_FORANEAS_RESTRICCIONES.md §14.
- MATRIZ_POLITICAS_RLS.md §§13–14; DICCIONARIO_FISICO_MONEDAS.md.
- AUDITORIA_INVENTARIO_REFERENCIAS_MONETARIAS_2026-12-20.md.

## 11. Ficha física de alcance controlado — 20/12/2026

Se creó `DICCIONARIO_FISICO_SUSCRIPCIONES_FACTURACION_SAAS.md` para consolidar el inventario por entidad, las reglas monetarias funcionales y los bloqueantes físicos sin convertir conceptos en columnas ficticias. La ficha confirma expresamente que no hay nombres ni tipos SQL monetarios demostrados para planes/versiones, períodos, facturas, pagos, aplicaciones o ajustes. Tampoco asigna precisión, nulabilidad ni defaults.

La nueva ficha no reemplaza este informe ni el diccionario de continuidad: los complementa como registro de alcance controlado. Para completar columnas físicas sigue siendo necesaria una fuente autoritativa de diseño/DDL y las decisiones de moneda contractual, fiscalidad, proveedor y precisión. No se habilita DDL ni M06.


## 12. Matriz de cierre monetario — 21/12/2026

La [Matriz de cierre monetario SaaS pre-DDL](MATRIZ_CIERRE_MONETARIO_SAAS_PRE_DDL_2026-12-21.md) amplía esta auditoría con una tabla de responsabilidad por entidad, invariantes monetarias, dependencias del ciclo contractual y 15 pruebas de aceptación. Mantiene como pendientes la moneda contractual de plataforma, precisión/redondeo, fiscalidad/emisor/numeración y el contrato físico columna por columna. El proveedor de pagos continúa diferido y se conserva el adaptador neutral.

La matriz no agrega columnas, tipos ni valores por defecto; tampoco habilita DDL, integración de pagos o M06.
