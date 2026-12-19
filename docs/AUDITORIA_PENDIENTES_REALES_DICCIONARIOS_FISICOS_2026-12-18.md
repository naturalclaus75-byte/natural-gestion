# Auditoría de pendientes reales de diccionarios físicos — NaturalGestion

**Fecha:** 18 de diciembre de 2026  
**Estado:** revisión documental focalizada; no es auditoría SQL ni prueba ejecutada en PostgreSQL.  
**Objetivo:** separar decisiones ya cerradas de definiciones que todavía requieren trabajo, evitando repetir etapas previas o reabrir decisiones aprobadas.

## 1. Dictamen

La revisión confirma que varias áreas ya tienen un nivel importante de detalle físico: columnas, tipos, nulabilidad, claves candidatas, FK compuestas, índices mínimos, reglas de mutabilidad y perfiles RLS. Por tanto, no corresponde volver a diseñarlas desde cero.

Sin embargo, el cierre de un dominio en documentación no equivale a una validación columna por columna de todas las 201 entidades, ni a que las FK, índices, restricciones agregadas, RLS y transacciones hayan sido ejecutadas y probadas en PostgreSQL.

El trabajo pendiente se divide en:
- **A. Limpieza de contradicciones documentales:** ya se corrigieron dos referencias históricas que presentaban como abiertas decisiones cerradas.
- **B. Cierre físico específico:** completar tuplas exactas de FK/UNIQUE/índices y reconciliar detalles entre diccionarios.
- **C. Implementación y prueba:** DDL, RLS SQL, servicios, locks, triggers y pruebas reales. Esta categoría no debe presentarse como diseño ya cerrado.

## 2. Decisiones que ya estaban cerradas y no deben volver a preguntarse

1. **Club — fórmula de acumulación:** la sección 21 de `DICCIONARIO_FISICO_CLUB_BENEFICIOS.md` fija base elegible, momento de devengamiento, fórmula FLOOR, cobros parciales, exclusiones y reversión proporcional. La nota antigua de §20.13 que decía que la fórmula seguía pendiente era contradictoria. Se actualizó para que §21 prevalezca.
2. **Venta mostrador sin cliente:** §33 de `DICCIONARIO_FISICO_VENTAS_CLIENTES_COBROS.md` establece que no se crea cliente ficticio ni cuenta corriente nominativa y que la venta debe quedar totalmente pagada. Se marcó resuelto en la lista de pendientes.
3. **Crédito a favor de proveedor:** el importe que el proveedor reconoce para futuras compras se registra como crédito utilizable en `supplier_credit_ledger`; no se inventa entrada de caja/fondos. El reintegro efectivo sí genera movimiento de entrada; el pago no liquidado se cierra sin simular reintegro.
4. **Cancelación integral vs. devolución:** son expedientes y contratos separados. La cancelación integral exige evidencia autoritativa de no entrega; la devolución atiende mercadería ya entregada/retornada.
5. **Evidencia de entrega:** los eventos fallidos no se acumulan como cantidades entregadas; solo `handover_confirmed` acumula entrega. Una entrega parcial bloquea cancelación integral. La cancelación parcial del remanente permanece fuera de v1.
6. **Conteos globales:** se mantiene la conciliación previamente verificada de 201 entidades y 202 permisos. Esta revisión no altera esos inventarios.

## 3. Pendientes físicos reales identificados

### 3.1 Catálogo, precios y costos

Documento: `DICCIONARIO_FISICO_CATALOGO_PRECIOS_COSTOS.md`, §24.

Pendientes reales:
- Fijar nomenclatura/unidades iniciales, precisión por dimensión y tolerancias de conversión.
- Cerrar fórmula y redondeo de precio sugerido, recargos por presentación y ámbito de porcentajes.
- Decidir política de múltiples listas comerciales simultáneas.
- Especificar transición determinista entre último costo y promedio ponderado, incluyendo stock negativo existente.
- Cerrar FK concretas a detalles de inventario/recepción, constraints agregadas y pruebas.
- Aprobar tratamiento contable de regularizaciones de stock negativo.

### 3.2 Inventario, conteos y transferencias

Documento: `DICCIONARIO_FISICO_INVENTARIO_MOVIMIENTOS.md`, §16 y complementos.

Pendientes reales:
- Cerrar contrato físico de reservas en conjunto con pedidos, ventas y transiciones de consumo/liberación.
- Terminar FK/adaptadores concretos entre recepciones, entregas, devoluciones y movimientos.
- Definir umbrales de aprobación y catálogos controlados de motivos/condiciones/diferencias.
- Resolver política de congelamiento/corte durante inventarios físicos.
- Cerrar granularidad de numeración documental.
- Definir retención/particionado y reconstrucción del ledger para volumen alto.
- Verificar transacción conjunta de movimiento de inventario y evento de costo.
- Añadir los campos de aprobación identificados en el cotejo: fecha y evidencia de política/hash/consumo donde falten.

### 3.3 Compras y proveedores

Documento: `DICCIONARIO_FISICO_COMPRAS_PROVEEDORES_RECEPCIONES.md`, §25 y complementos.

Pendientes reales:
- Cerrar catálogo de tipos de documento de compra y cuáles producen efecto financiero.
- Decidir si v1 incluye pedido de compra separado de compra confirmada.
- Cerrar catálogos de motivos y resolución de diferencias de recepción.
- Definir tratamiento de mercadería dañada/rechazada que queda físicamente en sucursal (cuarentena/stock no vendible, si aplica).
- Aprobar fórmula contable de valuación de devoluciones a proveedor para último costo y promedio ponderado.
- Definir gastos capitalizables y prorrateo.
- Completar correspondencia exacta de componentes de pago con caja/fondos y sus FK.
- Cerrar relaciones entre devolución, nota de crédito, gastos y conciliación de fondos.
- Formalizar constraints agregadas y pruebas de no sobreaplicación/no sobrerreversión.

### 3.4 Ventas, cobros y cuentas corrientes

Documento: `DICCIONARIO_FISICO_VENTAS_CLIENTES_COBROS.md`, §27 y complementos.

Pendientes reales:
- Confirmar catálogo de estados/códigos de documentos, cobros, devoluciones y promesas.
- Cerrar semántica operativa del límite de crédito nulo/general y el permiso cuando la operación iguala o supera el límite, manteniendo el disparador ya aprobado.
- Definir proyecciones de saldos de obligaciones/créditos, reconstrucción y conciliación con ledgers.
- Completar FK y adaptadores outbox para inventario, costo, caja y Club.
- Completar el vínculo exacto de componentes de cobro con sesiones/caja/fondos.
- Terminar la integración transaccional de la reversión proporcional de puntos por devoluciones.
- Completar el diccionario de notificaciones y aprobación individual de WhatsApp.
- No reabrir la regla de ventas sin cliente: ya está cerrada en §33.

### 3.5 Caja, fondos y arqueos

Documento: `DICCIONARIO_FISICO_CAJAS_FONDOS_ARQUEOS.md`, §26.

Pendientes reales:
- Umbrales de aprobación y segregación para ingresos/retiros, ajustes de arqueo, diferencias de transferencias y reaperturas.
- Catálogos de motivos y evidencia requerida.
- Política de cuentas de operadores: central por comercio o separada por sucursal, según contrato.
- Correspondencia de `expense_payment_components` con el futuro diccionario físico de gastos.
- Contratos outbox entre caja, ventas, cobros, proveedores, gastos, inventario y auditoría.
- Si transferencias intersucursal requieren aprobación previa siempre o según umbral.
- Retención de comprobantes y evidencias.
- Revisión contable de clasificaciones de fondos, liquidaciones y ajustes antes de contabilidad formal.

### 3.6 Club de Beneficios

Documento: `DICCIONARIO_FISICO_CLUB_BENEFICIOS.md`.

Pendientes reales:
- Catálogo inicial de recompensas y semántica de entrega/cancelación.
- Zona horaria y límite exacto de fecha/hora de vencimiento, manteniendo fecha efectiva inequívoca.
- Pruebas automatizadas de concurrencia, reintentos, devoluciones parciales, expiración y sincronización.
- SQL/grants y funciones transaccionales.
- La fórmula de acumulación no está pendiente: está cerrada en §21.

### 3.7 Pedidos, reservas, catálogo online y producción

Documento: `DICCIONARIO_FISICO_PEDIDOS_RESERVAS_CATALOGO_ENTREGAS_PRODUCCION.md`, §13.

Pendientes reales:
- Validación con casos de negocio del prorrateo de envío y residuo de redondeo.
- Criterio definitivo para combo `finished_product` frente a `components`, manteniendo components como default.
- Confirmar máximo de vigencia de reservas; default definido de 48 horas y límite de diseño de 720 horas.
- Catálogo final de estados, motivos y permisos atómicos.
- FK/constraint trigger de propietario tipado para archivos.
- Pruebas reales de RLS, constraints diferibles, deadlocks, workers, outbox y rendimiento.
- Proveedores y parámetros de despliegue.

## 4. Pendientes transversales de la matriz relacional

Documento: `MATRIZ_RELACIONES_CLAVES_FORANEAS_RESTRICCIONES.md`, §10 y complementos.

Aún requieren cierre:
- Inventario exacto de cada FK: tabla/columna hija, clave candidata padre, orden, tipo y nulabilidad.
- PK/UNIQUE completas para todas las entidades con clave tenant-safe.
- Referencias tipadas de alertas, auditoría, caja/fondos, archivos y fuentes de ledgers.
- Claves compuestas para operaciones intersucursal.
- Claves exactas para cliente en aplicaciones, crédito, promesas y devoluciones; y para proveedor/obligación/crédito.
- Escala monetaria y moneda funcional en cada documento/componente.
- Constraints diferibles para componentes, descuentos, impuestos y prorrateos.
- Secuencias monotónicas por producto/sucursal y ledger.
- Contrato completo de `sync_operations`.
- Retención de idempotencia, payloads offline y archivos.
- Algoritmos de reconciliación de proyecciones.
- Índices contrastados con consultas y EXPLAIN.
- Predicados RLS SQL por operación/rol y pruebas con rol runtime.
- Pruebas de concurrencia, aislamiento, deadlocks, reintentos y recuperación.

## 5. Orden de trabajo recomendado — sin repetir etapas cerradas

1. **Matriz de cobertura columna por columna:** recorrer las 202 entidades, enlazando cada columna a su diccionario y marcando tipo, nullability, default, PK/UNIQUE, FK, CHECK, índice, mutabilidad y perfil RLS. No volver a contar entidades como sustituto de este control.
2. **Matriz de FK exactas:** cerrar cada tupla hija→padre y su clave candidata, incluida sucursal origen/destino.
3. **Matriz de invariantes agregadas:** identificar cuáles requieren CHECK, UNIQUE parcial, exclusión, trigger diferible, lock o servicio transaccional.
4. **Conciliación de proyecciones y ledgers:** caja/fondos, cuentas corrientes, crédito proveedor/cliente, inventario/costo y Club.
5. **RLS ejecutable:** convertir perfiles documentales en políticas SQL y pruebas con roles reales.
6. **Pruebas transaccionales:** concurrencia, idempotencia, aprobación, reversión, workers y recuperación.
7. Solo al cerrar esos pasos, aprobar inicio de DDL y crear migraciones en rama de trabajo.

## 6. Límites de esta revisión

Esta auditoría detecta pendientes explícitos y contradicciones documentales visibles en los diccionarios revisados. No afirma que cada una de las 201 entidades haya sido todavía verificada campo por campo; ese es precisamente el primer trabajo pendiente. Tampoco afirma que RLS, constraints, índices, triggers o servicios existan en PostgreSQL.

**Estado:** especificación documental. No se generó SQL, no se crearon tablas y no se implementó backend.


### Actualización de denominador — 19/12/2026

La matriz maestra y el inventario físico/RLS vigentes contienen **202 entidades**. La cifra 201 de versiones anteriores corresponde al corte previo a la incorporación de `stock_transfer_discrepancy_events`. El plan de cobertura columna por columna de este documento queda actualizado a 202; no implica que el relevamiento campo por campo esté completado. Ver [auditoría de cobertura cruzada](AUDITORIA_COBERTURA_CRUZADA_MAPA_MATRICES_RLS_2026-12-19.md).
