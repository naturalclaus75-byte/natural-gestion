# Auditoría de cierre relacional SaaS — 21/12/2026

**Estado:** auditoría documental pre-DDL. No es DDL, migración, implementación ni certificación PostgreSQL.  
**Ámbito:** `subscription_plans`, `subscriptions`, `subscription_periods`, `subscription_invoices`, `subscription_payments`, `subscription_payment_applications`, `subscription_events` y dependencias contractuales de plataforma.

## 1. Dictamen

El modelo conceptual y las relaciones de negocio están suficientemente descritos para identificar las integridades necesarias, pero no para afirmar que existan columnas, claves o constraints físicas completas. La revisión relacional aporta claves candidatas y reglas tenant-safe; el diccionario físico controlado advierte expresamente que no demuestra el esquema SQL completo ni los campos monetarios. No se encontraron migraciones/DDL ejecutables que permitan verificar tipos, nulabilidad, defaults, índices o constraints desplegadas.

**Resultado:** cierre conceptual parcial; cierre físico relacional no alcanzado. M06 continúa bloqueado.

## 2. Inventario de relaciones y estado de evidencia

| Hija → padre | Relación requerida | Clave/constraint requerida | Estado documental |
|---|---|---|---|
| `subscriptions` → comercio | Un contrato pertenece a un comercio, no a una sucursal | FK a comercio y UNIQUE tenant-safe `(business_id,id)` | Relación conceptual documentada; columnas y FK no verificadas |
| `subscriptions` → `subscription_plans` | Referencia a versión publicada e inmutable | UNIQUE por código/versión; referencia a versión exacta | Candidata documentada; contrato físico de versión pendiente |
| `subscription_periods` → `subscriptions` | Muchos períodos históricos por contrato | FK compuesta que preserve comercio; UNIQUE `(subscription_id,period_number)` | Candidata documentada; columnas/FK no verificadas |
| `subscription_periods` → versión de plan | Snapshot de versión contratada | Referencia exacta a plan/version; integridad de snapshot | Requisito documentado; forma física no cerrada |
| `subscription_invoices` → comercio/contrato/período | Factura del período del mismo contrato y comercio | FK compuesta sobre la tupla comercio+suscripción+período | Requisito explícito; campos físicos no demostrados |
| `subscription_payments` → comercio/contrato | Pago recibido por la plataforma para un contrato | FK tenant-safe y vínculo de cuenta/ambiente del proveedor | Requisito documentado; referencias físicas pendientes |
| `subscription_payment_applications` → pago | Aplicación pertenece al pago del mismo comercio | FK compuesta por comercio y pago | Requisito explícito; campos físicos no demostrados |
| `subscription_payment_applications` → factura | Aplicación afecta factura del mismo comercio | FK compuesta por comercio y factura | Requisito explícito; campos físicos no demostrados |
| `subscription_events` → suscripción | Evento pertenece a la suscripción y comercio | FK compuesta, idempotencia y secuencia por contrato | Requisito documentado; columnas físicas pendientes |
| `subscription_events` → actor/origen | Actor humano o principal de servicio tipado | Referencia tipada; no UUID humano ficticio ni polimorfismo libre | Contrato de actor descrito; FK concreta pendiente |

La tabla expresa relaciones exigidas por el modelo, no relaciones ya desplegadas. No deben generarse FK hasta identificar las columnas reales y sus tipos compatibles en ambos extremos.

## 3. Claves candidatas e índices requeridos

La revisión de continuidad propone las siguientes claves, sujetas a materialización y cotejo con las columnas autoritativas:

- `subscription_plans`: PK `(id)`; UNIQUE `(plan_code, version)`; UNIQUE `(id, version)` cuando sea necesario referenciar ambas partes.
- `subscriptions`: PK `(id)`; UNIQUE `(business_id, id)`; índice UNIQUE parcial por comercio para el conjunto de estados contractuales operativos, no solo `active`.
- `subscription_periods`: PK `(id)`; UNIQUE `(subscription_id, id)`, `(business_id, id)` y `(subscription_id, period_number)`; control de no solapamiento temporal por comercio.
- `subscription_invoices`: PK `(id)`; UNIQUE `(business_id, id)`; unicidad documental por emisor/serie/tipo/número; una factura base por período/tipo.
- `subscription_payments`: PK `(id)`; UNIQUE `(business_id, id)`; referencia externa única por proveedor/cuenta/ambiente cuando aplique; clave idempotente.
- `subscription_payment_applications`: PK `(id)`; UNIQUE `(business_id, id)`; UNIQUE por comercio/clave idempotente y protección de referencias de aplicación/reversión.
- `subscription_events`: PK `(id)`; UNIQUE `(business_id, id)`; clave idempotente y secuencia única por suscripción.

**Índices hijos:** deben existir índices sobre las columnas de FK para evitar escaneos y bloquear borrados/actualizaciones de padres de forma costosa. La selección final depende de las columnas físicas y del orden de las FK compuestas; no se declaran índices con columnas supuestas.

## 4. Integridad temporal y agregada

Las FK y los CHECK de fila no resuelven por sí solos:

1. No solapamiento de períodos entre contratos del mismo comercio. Se requiere una estrategia temporal compatible con el motor y las columnas reales, con exclusión o serialización transaccional.
2. Un único contrato operativo por comercio considerando todos los estados vigentes documentados (`active`, `grace_period`, `suspended_nonpayment`, `cancel_at_period_end`).
3. Aplicaciones acumuladas que no superen el pago confirmado ni el saldo exigible de la factura, incluso bajo concurrencia.
4. Igualdad de moneda entre pago, factura y aplicación mientras no exista conversión multimoneda aprobada.
5. La confirmación del pago, su aplicación, el saldo derivado y la transición contractual deben ser atómicos y procesarse idempotentemente.
6. Los reversos/contracargos deben compensar hechos previos sin borrar pagos ni aplicaciones contabilizadas.

Estos controles requieren transacciones, locks/serialización, validación server-side y pruebas de concurrencia. No son sustituibles por una FK ni por un CHECK aislado.

## 5. Segregación G/H, G/X y acceso

- Suscripciones, períodos, facturas, pagos, aplicaciones y eventos contractuales son datos del plano de control G/H. El `business_id` representa la relación contractual, no convierte la fila en recurso tenant-owned.
- Avisos, grants offline y jobs operativos pertenecen al plano G/X según los documentos de continuidad; no deben recibir acceso directo mediante RLS comercial.
- El runtime tenant consulta una proyección/API autorizada. No debe leer ni escribir tablas G/H directamente.
- La escritura de pagos confirmados, aplicaciones y transiciones corresponde a servicios confiables. Los webhooks deben validar firma, cuenta, ambiente, importe, moneda y referencia.
- Una FK válida no autoriza acceso. GRANT/REVOKE, ownership, RLS/FORCE RLS, vistas/funciones privilegiadas y pruebas negativas siguen pendientes.
- Los cobros SaaS no se registran en caja, fondos, cuentas corrientes ni ledgers de los comercios.

## 6. Dependencias y brechas no relacionales que afectan el cierre

1. No hay columnas físicas monetarias demostradas para precio, moneda, bases, impuestos, total, pago ni aplicación.
2. La moneda contractual de la plataforma y su política de una o varias monedas siguen pendientes; no se infiere de la moneda funcional tenant.
3. Precisión, escala, redondeo, prorrateos y distribución de residuos no están aprobados.
4. Emisor legal, jurisdicción, régimen, impuestos, numeración y documentos correctivos requieren definición legal/contable.
5. El proveedor de pagos sigue diferido; el adaptador neutral no acredita cuenta, ambiente, webhook ni conciliación implementados.
6. `subscription_adjustments` sigue opcional y no debe crearse hasta aprobar su política.
7. El contrato de evidencia temporal para operaciones offline frente a una suspensión requiere resolución antes de prometer aceptación automática de operaciones recibidas tardíamente.

## 7. Pruebas relacionales y transaccionales pendientes

| ID | Caso de aceptación |
|---|---|
| SaaS-REL-01 | Rechazar una suscripción cuyo comercio no exista o no coincida con la referencia contractual. |
| SaaS-REL-02 | Rechazar una versión de plan inexistente, no publicada o mutable para un período ya iniciado. |
| SaaS-REL-03 | Rechazar un período asociado a una suscripción/comercio distintos. |
| SaaS-REL-04 | Impedir períodos solapados entre contratos del mismo comercio, incluso bajo concurrencia. |
| SaaS-REL-05 | Impedir dos contratos operativos simultáneos del mismo comercio bajo el conjunto completo de estados vigentes. |
| SaaS-REL-06 | Rechazar una factura cuyo período no pertenezca a la suscripción y comercio declarados. |
| SaaS-REL-07 | Impedir colisión de numeración dentro del emisor/serie/tipo definidos. |
| SaaS-REL-08 | Rechazar una aplicación que combine pago y factura de comercios distintos. |
| SaaS-REL-09 | Impedir sobreaplicación concurrente al pago confirmado y al saldo exigible de factura. |
| SaaS-REL-10 | Rechazar aplicaciones entre monedas distintas mientras no exista política aprobada. |
| SaaS-REL-11 | Callback duplicado no duplica pago, aplicación ni transición contractual. |
| SaaS-REL-12 | Un evento no puede referenciar una suscripción de otro comercio ni actor sin tipo/identidad válida. |
| SaaS-REL-13 | Un tenant no puede leer ni modificar filas G/H de otro comercio ni escribir pagos confirmados. |
| SaaS-REL-14 | Un cobro SaaS no produce movimientos en ledgers comerciales del tenant. |
| SaaS-REL-15 | Reverso/contracargo conserva el hecho original y crea compensación idempotente. |

**Estado:** pruebas propuestas; no ejecutadas en PostgreSQL.

## 8. Acciones necesarias para cerrar el dominio

1. Obtener una fuente autoritativa de columnas físicas para cada entidad contractual, incluyendo PK, FK, tipos, nulabilidad y defaults.
2. Completar el diccionario físico sin trasladar conceptos funcionales a nombres de columnas por inferencia.
3. Resolver moneda, precisión, fiscalidad, numeración y proveedor de pagos, manteniendo diferidos los elementos aún no decididos.
4. Conciliar claves candidatas con matriz de entidades, matriz relacional, catálogo de monedas y contratos de seguridad.
5. Definir índices hijos, reglas ON DELETE/UPDATE, restricciones temporales y estrategia de locks.
6. Cerrar GRANT/RLS/proyecciones y ejecutar pruebas negativas, transaccionales y concurrentes en PostgreSQL aislado.
7. Recién entonces evaluar la habilitación de M06 para este dominio.

## 9. Fuentes cotejadas

- `DICCIONARIO_FISICO_SUSCRIPCIONES_FACTURACION_SAAS.md`.
- `AUDITORIA_FISICA_MONETARIA_SUSCRIPCIONES_SAAS_2026-12-20.md`.
- `MATRIZ_COBERTURA_FISICA_PLANO_CONTROL_SAAS_PRE_DDL_2026-12-20.md`.
- `MATRIZ_TRANSICIONES_CICLO_VIDA_SUSCRIPCIONES_SAAS_2026-12-20.md`.
- `REVISION_FISICA_RELACIONAL_SUSCRIPCIONES_FACTURACION_CONTINUIDAD.md`.
- `MATRIZ_RELACIONES_CLAVES_FORANEAS_RESTRICCIONES.md`.
- `MATRIZ_ENTIDADES_POSTGRESQL.md`.
- `CIERRE_SEGURIDAD_PLANO_CONTROL_SAAS_PRE_DDL.md`.
- `MATRIZ_CIERRE_MONETARIO_SAAS_PRE_DDL_2026-12-21.md`.

## 10. Declaración de ejecución

Esta auditoría es documental. No se crearon tablas ni migraciones, no se ejecutó SQL/PostgreSQL, no se conectó una pasarela, no se modificaron permisos ejecutables y no se ejecutaron pruebas. M06 permanece bloqueado.
