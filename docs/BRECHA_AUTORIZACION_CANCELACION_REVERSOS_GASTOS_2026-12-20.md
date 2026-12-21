# Brecha de autorización: cancelación de gastos y reversión de pagos — 20/12/2026

**Estado:** análisis documental y decisión pendiente; no crea permisos ni cambia su clasificación.  
**Ámbito:** gastos, pagos de gastos, componentes multimedio, caja/fondos y auditoría.

## 1. Hallazgo comprobado

El catálogo atómico contiene:
- `expenses.read`: consultar gastos.
- `expenses.manage`: crear y modificar gastos no pagados.
- `expenses.pay`: registrar pagos de gastos.
- `expenses.allocate`: distribuir gastos entre sucursales.

No contiene un permiso específico de cancelación de gasto confirmado ni de reversión de pago de gasto. La matriz técnica clasifica `expenses.pay` como especial/no delegable y `expenses.allocate` como permiso ordinario de ámbito tenant. Las plantillas iniciales conceden `expenses.pay` al Administrador y no conceden cancelación/reversión de gastos.

El dominio de proveedores sí distingue `supplier_payments.reverse` de `supplier_payments.reverse.approve`. Esa analogía evidencia una asimetría, pero no autoriza a copiar nombres, flags ni reglas al dominio de gastos.

## 2. Operaciones que deben mantenerse separadas

| Operación | Qué modifica/produce | Situación actual |
|---|---|---|
| Editar borrador/no pagado | Documento previo a efecto financiero | Cubierto parcialmente por `expenses.manage` |
| Cancelar gasto confirmado sin pagos | Invalida documento fuente, sin reversar egreso inexistente | Sin permiso específico documentado |
| Revertir pago confirmado | Crea compensación coordinada del pago y su efecto de caja/fondos | Sin permiso específico documentado |
| Revertir asignación | Compensa distribución sin crear ni eliminar otro egreso | Semántica/permiso no definidos |
| Aprobar reversión | Control segregado de segundo actor cuando corresponda | Política para gastos no definida |

No se debe interpretar `expenses.manage` como autoridad para cancelar un gasto confirmado, ni `expenses.pay` como autoridad para revertir un pago ya contabilizado.

## 3. Candidatos de diseño — no aprobados

Se dejan como alternativas para decisión posterior, sin incorporarlos al catálogo:

- Separar `expenses.cancel` para cancelación de documento confirmado aún no pagado.
- Separar `expenses.payments.reverse` (o nombre canónico equivalente) para reversión compensatoria de pagos confirmados.
- Definir un permiso de aprobación separado solo si la política de segregación del dominio exige segundo actor; la ejecución y la aprobación no deben confundirse.
- Determinar si la reversión de asignaciones queda bajo permiso específico o dentro de una operación de gestión con límites explícitos.

No se recomienda un permiso genérico `expenses.reverse` sin especificar si revierte documento, pago, asignación o todos esos efectos. Tampoco se propone que el permiso de ejecución incluya aprobación.

## 4. Reglas de seguridad que no dependen del nombre final

1. Reversión append-only: nunca UPDATE/DELETE del pago, componente o movimiento financiero confirmado.
2. Cada reversión debe apuntar a su hecho original y generar compensaciones vinculadas en los ledgers afectados.
3. No permitir que un mismo componente produzca más de un efecto en caja/fondos.
4. Acumulado de reversos parciales no puede superar el importe/volumen reversible original.
5. Idempotencia por solicitud/operación y serialización bajo concurrencia.
6. Revalidar tenant, sucursal, membresía activa, alcance, medio, sesión/cuenta y permiso en servidor.
7. Segregar solicitante, ejecutor y aprobador cuando la política aplicable exija segundo actor; nunca autoaprobación.
8. La reversión no borra el gasto original ni reescribe el saldo histórico: se deriva de documentos y compensaciones válidas.
9. Toda operación debe registrar actor humano o principal de servicio, motivo, fecha efectiva/registro, correlación e idempotencia en el mecanismo de auditoría definido.
10. RLS protege filas y alcance; no sustituye la autorización de la operación ni las validaciones transaccionales.

## 5. Decisiones pendientes antes de modificar el catálogo

- ¿Cancelar gasto confirmado sin pagos y revertir pago confirmado son dos permisos separados? La recomendación técnica es sí, por tratarse de efectos distintos.
- ¿La reversión de pagos requiere aprobación de segundo actor siempre, solo por umbral/política o nunca? No se extrapola la regla de proveedores.
- ¿Se permite reversión parcial de un pago de gasto o solo total? El modelo de ledger admite compensaciones, pero el contrato de gasto debe fijar límites.
- ¿Qué ocurre con asignaciones a sucursales y capitalización si se cancela/revierte el gasto?
- ¿Qué rol/autoridad puede conceder cada permiso y con qué flags `is_special`, `is_delegable`, ámbito y segregación?
- ¿Qué permisos exactos se agregan a las plantillas, si alguno? No concederlos automáticamente al Administrador.

## 6. Impacto en matrices y pruebas

Una vez tomada la decisión, actualizar de forma coordinada:
1. `CATALOGO_ATOMICO_PERMISOS.md`.
2. `MATRIZ_TECNICA_CLASIFICACION_PERMISOS.md` y su conciliación con el catálogo físico de permisos.
3. `MATRIZ_PERMISOS_INICIALES_PLANTILLAS.md`, manteniendo exclusión por defecto hasta decisión expresa.
4. Contratos de autorización/segregación y matriz RLS por operación.
5. Diccionario físico de gastos, matriz relacional y pruebas de reversión.
6. Pruebas negativas de membresía sin permiso, sucursal ajena, autoaprobación, doble efecto, reversión acumulada excesiva, concurrencia e idempotencia.

## 7. Dictamen

La brecha está confirmada y debe resolverse antes de cerrar autorización física del dominio de gastos. Este documento no decide por el titular la política comercial ni la segregación final. No se agregaron códigos al catálogo, no se modificaron plantillas, no se generó DDL ni se ejecutó PostgreSQL. M06 continúa bloqueado.
