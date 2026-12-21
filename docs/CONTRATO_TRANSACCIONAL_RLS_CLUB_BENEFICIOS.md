# Contrato transaccional y de autorización — Club de Beneficios

**Fecha:** 18 de diciembre de 2026.  
**Estado:** especificación documental de cierre previo al DDL. No contiene SQL ejecutable ni acredita implementación o pruebas PostgreSQL.

## 1. Alcance y criterio

Este documento reúne las reglas de ejecución atómica, concurrencia, idempotencia, autorización y aislamiento del Club. Complementa:

- `DICCIONARIO_FISICO_CLUB_BENEFICIOS.md` (§20 y §21).
- `REVISION_FISICA_RELACIONAL_CLUB_BENEFICIOS.md`.
- `MATRIZ_POLITICAS_RLS.md` (§17).
- `MATRIZ_ROLES_PERMISOS.md`.
- `DICCIONARIO_FISICO_VENTAS_CLIENTES_COBROS.md` y el contrato de reversión de devoluciones.

No agrega entidades ni reabre decisiones comerciales ya cerradas.

## 2. Fronteras de seguridad

1. RLS garantiza aislamiento por `business_id`; en entidades de sucursal también exige pertenencia de `branch_id` al mismo comercio.
2. La API resuelve identidad, membresía comercial activa, permisos, sucursales autorizadas y estado contractual SaaS antes de abrir la operación.
3. El contexto se establece localmente a cada transacción. Contexto faltante, inválido o inconsistente falla cerrado.
4. La cuenta runtime no es propietaria de tablas, superusuario ni tiene `BYPASSRLS`. Workers usan roles técnicos mínimos, contexto tenant por trabajo y lease vigente.
5. RLS no decide saldo disponible, vencimiento efectivo, elegibilidad comercial, límites acumulados ni transiciones válidas. Esas reglas se verifican en el procedimiento de dominio dentro de la transacción.
6. No se concede DML directo al runtime comercial sobre ledgers, lotes, consumos ni eventos históricos. Los hechos confirmados son append-only.
7. Las funciones privilegiadas, si fueran imprescindibles, deben tener propietario controlado, `search_path` fijo, privilegios mínimos y validación tenant explícita. Se prefieren procedimientos invocados por API con contexto confiable y grants específicos.

## 3. Lectura y alcance de sucursal

| Recurso | Alcance mínimo | Condición adicional |
|---|---|---|
| Programa y recompensas | Comercio | Permiso de consulta o administración correspondiente |
| Membresía y ficha Club | Comercio | Permiso de consulta/gestión; datos sensibles del cliente conservan su permiso propio |
| Eventos de programa/membresía | Comercio | Permiso Club; historial según autorización |
| Ledger, lotes y consumos | Comercio + sucursal del movimiento | Movimiento sin sucursal es de ámbito comercio; no se expone como si perteneciera a cualquier sucursal |
| Canjes y eventos de canje | Comercio + sucursal registrada en cada evento | La sucursal de entrega o recepción se autoriza por separado de la sucursal de origen |
| Ejecuciones de vencimiento | Servicio/worker | No visibles a roles comerciales ordinarios |

El saldo consolidado compartido puede mostrarse solo mediante una consulta de dominio que aplique el permiso correspondiente. No habilita la lectura de movimientos de otras sucursales. La consulta consolidada exige autorización explícita y calcula exactamente el conjunto de sucursales permitido. Un UUID, teléfono o identificador conocido no amplía el alcance.

## 4. Matriz de comandos y permisos

Los nombres entre código representan identificadores propuestos para el catálogo atómico; deben conciliarse con el catálogo definitivo de permisos sin ampliar privilegios implícitos.

| Comando | Permiso funcional mínimo | Validaciones adicionales |
|---|---|---|
| Consultar ficha/saldo | Lectura Club | Tenant, sucursal/alcance y permisos de datos sensibles |
| Consultar historial consolidado | `club.read_consolidated` | Alcance explícito de todas las sucursales incluidas |
| Administrar membresía | `club.membership.manage` | Cliente del mismo tenant, unicidad del cliente y teléfono normalizado, transición válida y evento |
| Administrar programa | `club.program.manage` | Comercio, versión, vigencia y no solapamiento |
| Administrar recompensas | `club.rewards.manage` | Comercio, código único, vigencia y estado |
| Acreditar manualmente | Permiso especial de acreditación manual | Socio/programa activos, cantidad positiva, motivo, sucursal, actor y autorización cuando corresponda |
| Confirmar canje | `club.redeem` | Programa, socio y recompensa activos; sucursal; saldo; FEFO; entrega y stock si aplica |
| Revertir canje | `club.redeem.cancel` | Motivo, referencia al canje/débito/consumos, unidades elegibles, cancelación o recuperación acreditada |
| Ejecutar ajuste manual | Permiso especial de ajuste Club | Motivo, fuente/autorización, límites y auditoría; nunca edición directa del saldo |
| Expirar lotes | Rol técnico del worker | Claim/lease vigente, tenant del trabajo, fecha efectiva y clave idempotente |

Consultar saldo no concede administrar el programa, acreditar manualmente, canjear, revertir, exportar ni consultar movimientos de otras sucursales. Administrar reglas no concede operar canjes. Operar canjes no concede revertirlos.

## 5. Contratos transaccionales obligatorios

### 5.1 Acreditación por venta

Una única transacción de confirmación o un consumidor posterior estrictamente idempotente debe:

1. Bloquear/serializar la operación de confirmación de la venta y validar tenant, cliente, membresía activa y programa activo.
2. Leer snapshots inmutables de renglones, descuentos, impuestos y versión de regla aplicable.
3. Calcular la base elegible y los puntos con la fórmula versionada ya definida.
4. Insertar como máximo un `sale_earn` por comercio, membresía y venta.
5. Aplicar primero los puntos a la deuda existente y crear lote únicamente por el excedente.
6. Insertar ledger y lote, si corresponde, en la misma transacción que confirma el efecto Club.
7. Confirmar todo junto o revertir todo. Una venta sin elegibilidad no crea asiento ni lote.

Los cobros, reintentos de cobro, sincronizaciones y aplicaciones de crédito no son disparadores de acumulación.

### 5.2 Acreditación manual

Bloquear primero el documento y contexto; si se afecta inventario/costo, adquirir esas clases; luego bloquear la membresía Club antes de calcular deuda y asignación. Validar permiso especial, motivo no vacío, actor, sucursal, socio/programa activos y clave idempotente. Insertar un asiento positivo con desglose deuda/lote; crear lote solo por excedente. No se permite corregir saldo mediante UPDATE.

### 5.3 Canje

Orden obligatorio conforme al contrato global: reclamar idempotencia y validar contexto; bloquear documento de canje/recompensa y maestros necesarios; si hay inventario/costo, adquirir esas clases antes del Club; luego bloquear programa/membresía Club y lotes candidatos en orden FEFO: vencimiento, creación e ID. Nunca tomar primero un lote y después volver a inventario/costo.
3. Recalcular disponibilidad y vencimiento efectivo en servidor, descontando consumos, recuperaciones, expiraciones y restauraciones previas.
4. Si el saldo es insuficiente, abortar sin dejar débito ni consumo parcial.
5. Insertar un débito único, consumos por lote y evento de confirmación; actualizar solo proyecciones de estado permitidas.
6. Si hay entrega/inventario, incluir el movimiento correspondiente en la misma transacción o usar un patrón de outbox idempotente con estado explícito que impida declarar entregado antes de confirmar el efecto.

### 5.4 Devolución o anulación de venta

La transacción comercial de devolución conserva su independencia de la disponibilidad de puntos: nunca se rechaza una devolución por deuda Club. Dentro de la misma unidad atómica de dominio:

1. Bloquear primero documentos fuente/destino y detalles según el rango global, luego cliente/productos, inventario/costo si corresponde, obligaciones/crédito comercial y finalmente programa/membresía Club, ledger y lotes en orden estable.
2. Validar cantidades e importes acumulados devueltos contra snapshots originales.
3. Calcular la base elegible revertida acumulada y el objetivo acumulado de puntos a revertir.
4. Insertar solo la diferencia aún no revertida, con unicidad por renglón de devolución.
5. Recuperar disponibilidad exclusivamente de lotes originales; la parte no disponible crea deuda.
6. Mantener el crédito monetario en `customer_credit_ledger`, separado del ledger Club.
7. Confirmar documento, crédito comercial, inventario aplicable y reversión Club juntos; si un componente falla, rollback integral.

La anulación total de venta debe producir el mismo efecto de una devolución total sin duplicar reversiones.

### 5.5 Reversión de canje

Bloquear primero documentos de canje/reversión y maestros; adquirir inventario/costo si corresponde; luego membresía Club, débito original, consumos y lotes originales en orden estable. Verificar autorización, motivo, estado de entrega y límite acumulado. Restaurar solo al mismo lote original si continúa vigente; los puntos vencidos se registran como no restaurables y nunca se reactivan ni sustituyen. La reversión de beneficio físico exige recepción/aceptación cuando corresponda; los beneficios digitales emitidos, activados o consumidos son irreversibles por el flujo ordinario. El evento, ledger y movimientos de inventario aplicables se confirman atómicamente.

### 5.6 Expiración

El worker reclama lotes con lease, procesa cada lote con clave idempotente y lock compatible con canje/devolución/reversión. El vencimiento efectivo deriva de la fecha almacenada en el lote, no de la hora local ni del momento tardío del worker. Solo expira remanente positivo. Un canje no puede consumir puntos cuyo vencimiento efectivo ya ocurrió aunque el worker aún no haya contabilizado el débito.

## 6. Orden de locks y prevención de interbloqueos

Todas las operaciones Club se ajustan a la precedencia global de [CONTRATO_GLOBAL_ORDEN_LOCKS_PUBLICACION_EVENTOS_2026-12-21.md](CONTRATO_GLOBAL_ORDEN_LOCKS_PUBLICACION_EVENTOS_2026-12-21.md): idempotencia/contexto; documentos fuente/destino; maestros; inventario; costo; obligaciones/crédito; caja/fondos; Club (programa, membresía, ledger y lotes); cierre técnico.

- Dentro de la clase Club, bloquear programa/membresía y después lotes FEFO por vencimiento, creación e ID.
- Si canje, devolución o reversión toca inventario/costo, esos recursos se bloquean antes de la membresía/lotes Club.
- Los workers de expiración reclaman el trabajo técnico sin conservar locks de dominio; la transacción de cada lote sigue el orden global y no bloquea lotes antes de adquirir una clase anterior.
- Las lecturas previas sin lock son orientativas; toda cantidad se vuelve a validar después de adquirir locks.
- Ante deadlock o serialization failure, reintentar la transacción completa con la misma clave idempotente y límites operativos; nunca reintentar solo una parte del ledger.
- Las constraints únicas son la última barrera contra duplicados, no sustituyen locks ni validaciones agregadas.

## 7. Idempotencia y resultados

- Clave idempotente única por comercio y operación; almacenar hash canónico del comando y resultado terminal.
- Misma clave y mismo hash: devolver el resultado persistido sin repetir efectos.
- Misma clave y hash diferente: conflicto explícito; no reinterpretar la operación.
- Unicidad por fuente: venta/membresía para `sale_earn`; renglón de devolución para reversión; canje para débito; lote/ventana para expiración; consumo original para restauración.
- La clave, asiento de ledger, consumos/lotes y efecto de dominio se confirman en una misma transacción. Timeout posterior al commit se recupera consultando/reintentando la misma clave.
- No se permite que un worker genere una nueva clave al recuperar un trabajo ya procesado.

## 8. Restricciones declarativas y controles agregados

CHECK y FK compuestas deben cubrir: signos y desglose por tipo de asiento; coherencia comercio/membresía/cliente/sucursal; referencias tipadas compatibles; puntos positivos consumidos; límites por lote; fuente única; cantidades no negativas; estados válidos.

Requieren validación agregada transaccional, constraint trigger diferible o procedimiento equivalente con rollback: deuda no negativa; disponibilidad de lote no negativa; suma de consumos/recuperaciones/expiraciones/restauraciones dentro de puntos originales; reversión acumulada no superior al crédito o consumo original; igualdad exacta entre débito y distribución FEFO; una sola expiración efectiva; y consistencia de evento/entrega/inventario.

No se debe duplicar una misma regla en triggers independientes que produzcan orden no determinista. El mecanismo final debe documentar qué se valida declarativamente y qué se serializa en el procedimiento.

## 9. Auditoría

Registrar actor/servicio, comercio, sucursal cuando corresponda, permiso evaluado, motivo, operación fuente, clave idempotente/correlation ID, fecha server-side, versión de regla y resultado. Registrar denegaciones sensibles sin almacenar secretos ni datos personales innecesarios. Los eventos confirmados son append-only. La auditoría no concede acceso a los datos comerciales subyacentes.

## 10. Casos de aceptación adicionales

1. Contexto tenant ausente o alterado deniega lectura y escritura.
2. Un usuario de sucursal consulta saldo solo mediante proyección autorizada, pero no ve movimientos ajenos.
3. Permiso consolidado devuelve exactamente las sucursales autorizadas.
4. Runtime no puede insertar, editar ni borrar ledger/lotes/consumos directamente.
5. Dos ventas concurrentes del mismo socio compensan deuda sin duplicarla ni crear lotes excesivos.
6. Dos canjes simultáneos no consumen los mismos puntos.
7. Canje concurrente con expiración respeta vencimiento efectivo y no produce saldo negativo accidental.
8. Devolución fragmentada en varios documentos revierte exactamente el objetivo acumulado, cualquiera sea el orden.
9. Devolución total posterior a devoluciones parciales completa la reversión una sola vez.
10. Reversión concurrente de canje no restaura dos veces un mismo consumo.
11. Restauración y porción no restaurable nunca superan el consumo original.
12. Timeout después de commit recupera el resultado sin duplicar efectos.
13. Misma clave con hash diferente se rechaza.
14. Error al insertar cualquier efecto asociado produce rollback integral.
15. Worker con lease vencido no confirma ni modifica el lote reclamado por otro worker.
16. Una membresía suspendida/inactiva o un programa inactivo bloquea nueva acumulación/canje, pero no detiene vencimientos ni elimina historial.
17. Restauración de backup no reabre membresías, reglas, lotes ni permisos que fueron revocados posteriormente por la autoridad vigente.

## 11. Pendientes técnicos antes de DDL

- Cerrar catálogo final de códigos de permisos y autoridad para conceder cada permiso especial.
- Elegir mecanismo concreto de contexto PostgreSQL, roles, grants, funciones/procedimientos y políticas por tabla.
- Implementar DDL, índices únicos parciales, FK, CHECK y triggers/procedimientos agregados.
- Definir niveles de aislamiento y política de reintento operacional, verificándolos en PostgreSQL.
- Implementar y probar transacciones con venta, devolución, inventario y crédito monetario.
- Ejecutar pruebas con rol runtime real, sin propietario ni `BYPASSRLS`, además de pruebas concurrentes y de rollback.

**Conclusión:** el contrato funcional del Club está cerrado; la traducción a seguridad ejecutable, SQL y pruebas continúa pendiente. Este documento no habilita todavía el inicio del DDL ni acredita funcionalidades implementadas.


## 8. Disparadores de aprobación y persistencia

La acreditación manual, los ajustes de puntos, la reversión de canjes y los cambios de programa se rigen por [MATRIZ_DISPARADORES_APROBACIONES_POR_OPERACION.md](MATRIZ_DISPARADORES_APROBACIONES_POR_OPERACION.md). El disparador de puntos usa cantidad de puntos y lotes afectados; solo se evalúa importe monetario si la recompensa posee un valor/costo snapshot explícito. No se convierte saldo de puntos a dinero por una cotización implícita.

La aprobación se vincula al evento de acreditación/ajuste o reversión de canje, socio, programa, sucursal, fuente y lotes afectados. Se conserva el hash del contenido y la versión de regla. La aprobación no permite editar saldos: los efectos siguen siendo asientos append-only y transacciones atómicas.
