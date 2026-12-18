# Diccionario físico — Club de Beneficios

**Estado:** especificación física preliminar.  
**Ámbito:** un programa por comercio, compartido por todas sus sucursales.  
**No implica:** DDL ejecutable, migraciones, API ni funcionalidades implementadas.

## 1. Objetivo y principios

El Club permite identificar clientes socios, acumular puntos por compras, consultar su saldo y canjear beneficios en cualquiera de las sucursales del mismo comercio.

Principios obligatorios:

- El programa, sus reglas y la membresía pertenecen al comercio; no se duplican por sucursal.
- La ficha de cliente es única por comercio. Una membresía vincula a ese cliente con el Club.
- El saldo es compartido entre sucursales y se deriva de un ledger inmutable.
- Cada movimiento conserva el comercio, la sucursal de origen cuando exista, el actor, la fecha, el motivo y las referencias de negocio pertinentes.
- Los movimientos confirmados no se editan ni eliminan. Los errores se corrigen con movimientos compensatorios.
- La acumulación, los canjes, las expiraciones y las reversiones deben ser transaccionales e idempotentes.
- Los puntos no son dinero, no se convierten en efectivo, no se transfieren entre clientes y no reemplazan créditos comerciales por devoluciones.
- Las reglas comunes se configuran a nivel comercio; una sucursal no puede alterar unilateralmente el programa.

## 2. Decisiones funcionales consolidadas

1. Programa compartido entre todas las sucursales del comercio.
2. Identificación del socio mediante el teléfono del cliente, sujeto a normalización y unicidad dentro del comercio. El teléfono no reemplaza la identidad interna del cliente.
3. Un cliente puede ser socio o no socio. La membresía se activa/desactiva sin duplicar ni borrar la ficha del cliente.
4. Categorías de socios automáticas conforme a las reglas del programa; no se incorpora clasificación manual en esta etapa.
5. Acreditación automática conforme a reglas comunes, además de acreditación manual habilitada solo para usuarios con permiso especial.
6. Los puntos vencen por lote. El plazo predeterminado es de 12 meses y puede configurarse por comercio; el plazo aplicado y la fecha de vencimiento quedan fijados en cada lote.
7. Los canjes consumen primero los lotes con vencimiento más próximo (FEFO); ante igual vencimiento, se consume primero el lote más antiguo.
8. Las ventas offline pueden producir puntos solo al ser aceptadas por el servidor durante la sincronización. No se concede saldo utilizable localmente ni se permite canjear offline en v1.
9. En devoluciones y anulaciones se revierten los puntos correspondientes. Si ya fueron consumidos, la reversión puede dejar saldo negativo. Las futuras acreditaciones compensan primero ese saldo negativo.
10. Promociones, campañas y reglas avanzadas quedan para una etapa posterior; la estructura no debe anticipar complejidad innecesaria.

## 3. Modelo de entidades

| Entidad propuesta | Ámbito | Función y restricciones principales |
|---|---|---|
| loyalty_programs | T | Configuración única vigente del programa por comercio; activación, reglas, expiración y parámetros generales. |
| loyalty_program_events | H/T | Historial append-only de cambios relevantes de configuración, actor, vigencia y motivo. |
| loyalty_memberships | T | Relación única entre comercio y cliente; alta, estado, identificador normalizado y fechas. UNIQUE(business_id, client_id). |
| loyalty_membership_events | H/T | Alta, activación, suspensión y baja lógica de membresía; historial no destructivo. |
| loyalty_point_lots | H/T | Lotes de puntos acreditados, con cantidad original, cantidad disponible derivada/conciliada, fecha y vencimiento fijado. |
| loyalty_point_ledger | H/T | Libro inmutable de créditos, débitos, vencimientos, reversiones y ajustes autorizados. |
| loyalty_lot_consumptions | H/T | Distribución de cada débito entre lotes consumidos en orden FEFO. |
| loyalty_redemptions | B/H | Cabecera de canje online, sucursal, socio, recompensa o concepto, puntos, estado e idempotencia. |
| loyalty_redemption_events | H/B | Confirmación, rechazo, reversión o cancelación autorizada del canje. |
| loyalty_rewards | T | Catálogo común de recompensas, requisitos en puntos, vigencia y estado. |
| loyalty_point_expiration_runs | X/T | Control de procesos de expiración, cursor/ventana procesada, resultado e idempotencia; evita ejecuciones duplicadas. |

No se propone una tabla independiente de saldo autoritativo. Tampoco se crea una tabla separada de categorías automáticas en esta etapa: la categoría se calcula a partir de las reglas y datos válidos del programa, salvo que una necesidad posterior justifique materializar snapshots.

## 4. Configuración del programa

loyalty_programs deberá representar, como mínimo:

- Comercio propietario y estado (activo/inactivo).
- Regla de acumulación y su versión: base de cálculo, tasa o equivalencia, redondeo de puntos y condiciones de elegibilidad.
- Regla de vencimiento y duración en meses, con valor predeterminado de 12 meses.
- Reglas de canje: recompensas habilitadas, puntos requeridos y restricciones.
- Regla de categorías automáticas, si el programa las utiliza.
- Fecha de vigencia y actor que autorizó cada versión.

Los cambios de configuración se versionan y auditan. Cada acreditación conserva snapshot de la regla aplicada, tasa, base elegible, redondeo y versión. Los cambios no recalculan movimientos históricos ni modifican lotes existentes.

Una desactivación impide nuevas altas, acreditaciones y canjes ordinarios según política; no borra socios, lotes ni historial. La política de consulta del historial debe permitir atender consultas autorizadas aun con el programa inactivo.

## 5. Membresías e identificación

- Cada membresía referencia exactamente un cliente del mismo comercio.
- La unicidad principal es UNIQUE(business_id, client_id); el identificador telefónico normalizado debe ser único entre membresías activas del mismo comercio, salvo que una política futura contemple explícitamente excepciones.
- Normalización del teléfono debe conservar el valor original y el normalizado; no asumir que números visualmente distintos son personas diferentes sin validación.
- Alta, activación, suspensión y baja lógica registran actor, fecha, motivo y sucursal cuando corresponda.
- Desactivar una membresía no elimina puntos ni movimientos. El tratamiento de un saldo al suspender o dar de baja debe ser explícito y auditable; no se confiscan puntos silenciosamente.
- Si se corrige el teléfono de un cliente, se registra el cambio en el historial de identidad/contacto del cliente y se actualiza la proyección de identificación del Club bajo controles de unicidad.
- La consulta de ficha consolidada del socio requiere permiso de Club y alcance del comercio/sucursales correspondiente.

## 6. Ledger de puntos y lotes

### 6.1 loyalty_point_ledger

Cada asiento debe contener:

- Identificador, comercio, socio y membresía.
- `entry_type`: `sale_earn`, `manual_earn`, `redemption_debit`, `expiration_debit`, `sale_return_reversal`, `redemption_reversal`, `manual_adjustment_credit` o `manual_adjustment_debit`.
- `points_delta BIGINT` firmado y distinto de cero; unidad entera, no monetaria.
- Desglose no negativo y obligatorio: `points_applied_to_debt`, `points_allocated_to_new_lots`, `points_recovered_from_lots`, `points_debt_created` y `points_restored_to_existing_lots`. El CHECK por tipo define qué campos pueden ser distintos de cero y concilia su suma con `points_delta`.
- Fecha efectiva y fecha de registro del servidor.
- Sucursal de origen cuando la operación se origina en una sucursal.
- Usuario/actor, dispositivo/origen técnico cuando aplique y motivo.
- Referencia concreta al origen: venta, devolución/anulación, canje, lote expirado o autorización de ajuste.
- Clave idempotente y referencia a asiento revertido cuando corresponda.
- Snapshot de la regla de acumulación para créditos automáticos.

El ledger es append-only. No se permiten UPDATE ni DELETE ordinarios. Los saldos se derivan de los asientos válidos y de la relación con lotes/consumos. Si se mantiene una proyección para acelerar consultas, debe ser reconstruible desde el ledger y no constituir fuente de verdad.

### 6.2 loyalty_point_lots

Cada crédito que genere puntos disponibles crea un lote, vinculado al asiento de acreditación. Como mínimo conserva:

- Comercio, socio, membresía y asiento de origen.
- Cantidad acreditada originalmente.
- Fecha de acreditación y fecha de vencimiento calculada al crear el lote.
- Plazo aplicado y versión de configuración.
- Cantidad consumida, recuperada por reversión de venta, restaurada por reversión de canje y expirada como resultados derivados de movimientos relacionados.
- Estado derivado: disponible, parcialmente consumido, agotado, vencido o revertido.

No se modifica la fecha de vencimiento de un lote existente cuando cambie la configuración. Un lote vencido no se reactiva. Las porciones consumidas y las porciones revertidas deben poder rastrearse sin sobrescribir la cantidad original.

### 6.3 Consumos FEFO

Cada débito por canje genera uno o varios registros `record_kind=redemption_consumption` en `loyalty_lot_consumptions`. La misma entidad registra recuperaciones y restauraciones compensatorias mediante nuevos registros append-only tipados. La selección se ordena determinísticamente por:

1. Fecha de vencimiento ascendente.
2. Fecha de creación del lote ascendente.
3. Identificador del lote ascendente como desempate estable.

Solo se consumen lotes vigentes y con saldo disponible positivo. La suma de consumos debe coincidir exactamente con el débito del ledger. La operación bloquea los lotes seleccionados y el recurso de saldo del socio en una transacción; si el saldo disponible no alcanza, el canje completo se rechaza.

## 7. Acreditación automática por ventas

La acreditación se ejecuta como parte del flujo de confirmación de venta o como proceso posterior idempotente ligado al evento de venta confirmada, según el contrato técnico que se adopte. En ambos casos:

- Solo participan ventas confirmadas y elegibles según la regla vigente.
- La base de cálculo se determina con snapshots de la venta; no se recalcula usando precios o reglas actuales.
- La política de base elegible y momento de devengamiento queda cerrada en §21: importe neto elegible de venta confirmada, independientemente de pagos; no se infiere del estado de cuenta.
- Los cobros parciales, pagos posteriores y aplicaciones de crédito no generan nuevas acreditaciones; la venta confirmada es el único evento de acumulación, con unicidad e idempotencia según §21.
- El asiento de puntos referencia venta, sucursal, versión de regla y cálculo detallado.
- La acreditación crea lote con el vencimiento fijado por la configuración vigente al momento del crédito.
- Una venta sin cliente asociado o cuyo cliente no sea socio no genera puntos.
- Si la venta se sincronizó desde Android, la fecha de aceptación del servidor gobierna la confirmación del efecto Club. La hora local del dispositivo no puede adelantar ni alterar la elegibilidad.

La regla comercial exacta de cálculo (base, tasa, redondeo, exclusiones y relación con pagos parciales) debe quedar representada como configuración versionada y validada en los casos de aceptación, sin duplicar lógica distinta en Web y Android.

## 8. Acreditaciones manuales

La acreditación manual está permitida únicamente con permiso especial explícito. Debe exigir:

- Socio activo y programa habilitado, salvo flujo administrativo excepcional documentado.
- Cantidad positiva, motivo obligatorio y sucursal de origen.
- Actor que solicita y, cuando la política de permisos lo requiera, autorizador distinto.
- Clave idempotente, fecha del servidor y asiento compensable.
- Creación de lote con vencimiento según regla vigente, excepto que una autorización excepcional permita una fecha distinta con motivo y auditoría reforzada.

No se permite editar el saldo directamente ni acreditar sin motivo. La acreditación manual no debe simular una venta ni alterar ventas, caja, créditos comerciales o inventario.

## 9. Canjes y recompensas

- El canje es exclusivamente online en v1.
- La solicitud identifica socio, sucursal, recompensa o concepto, puntos requeridos, actor y clave idempotente.
- El servidor valida programa activo, membresía habilitada, recompensa vigente, permiso, saldo disponible y reglas de canje.
- La reserva/consumo de puntos, el asiento de débito, la distribución FEFO y la confirmación del canje se ejecutan atómicamente.
- Reintentar la misma clave idempotente devuelve el resultado original y nunca descuenta puntos nuevamente.
- Dos canjes concurrentes del mismo socio se serializan o bloquean de forma equivalente; no pueden consumir los mismos puntos.
- Un canje rechazado no deja débito ni consumos parciales.
- Si la entrega de una recompensa falla después de confirmar el canje, se registra una reversión compensatoria autorizada y vinculada al canje; no se borra el asiento original.
- No se permite canjear puntos por efectivo ni transferirlos a otro socio.
- La recompensa se define a nivel comercio y puede entregarse en cualquier sucursal habilitada.

## 9.1 Reversión de canjes

La reversión de canjes se rige por [CONTRATO_FISICO_REVERSO_CANJES_CLUB.md](CONTRATO_FISICO_REVERSO_CANJES_CLUB.md). Es append-only y solo restaura puntos de los consumos originales, en el mismo lote y hasta la cantidad no revertida. Si el lote original sigue vigente, conserva su vencimiento original; si venció, esa porción no vuelve al saldo disponible y no se crea lote sustituto. Acreditaciones posteriores no sustituyen lotes vencidos. La reversión exige cancelación efectiva de la entrega o recuperación física verificable; beneficios digitales emitidos/activados/consumidos son irreversibles por el flujo ordinario. La representación usa `loyalty_redemptions`, `loyalty_redemption_events`, `loyalty_point_ledger` y `loyalty_lot_consumptions`; no se agrega entidad. Las filas originales no se actualizan ni eliminan. La porción no restaurable se conserva trazable, pero no computa como puntos disponibles.

## 10. Devoluciones, anulaciones y saldo negativo

Las devoluciones parciales/totales y anulaciones de ventas deben revertir los puntos asociados a los renglones y cantidades efectivamente devueltos/anulados, usando los snapshots de la acreditación original. La reversión se vincula a la devolución, venta, asiento de acreditación y lotes afectados.

Orden de tratamiento:

1. Identificar la cantidad de puntos originalmente generada por la porción devuelta.
2. Recuperar primero puntos todavía disponibles de los lotes originales, sin consumir puntos de otros lotes del socio.
3. Si una parte ya fue consumida o no está disponible, registrar la porción no recuperable como débito compensatorio, que puede llevar el saldo total a negativo.
4. No bloquear ni impedir la devolución comercial por falta de puntos disponibles.
5. Las futuras acreditaciones compensan primero el saldo negativo pendiente. Solo el excedente genera un lote nuevo disponible con vencimiento calculado desde esa nueva acreditación.
6. Los puntos que ya vencieron no se reactivan. La reversión de una devolución no debe borrar vencimientos ni reescribir lotes: se registra un movimiento compensatorio explícito conforme a la política de reversión.

El saldo negativo es una deuda de puntos interna al Club, no una deuda monetaria ni una cuenta corriente comercial. No genera intereses, mora ni bloqueo de ventas por sí mismo. La deuda pendiente se deriva como `SUM(points_debt_created) - SUM(points_applied_to_debt)`; nunca se guarda como saldo editable.

El crédito monetario reconocido por una devolución permanece exclusivamente en customer_credit_ledger. La reversión de puntos se registra exclusivamente en loyalty_point_ledger. Ningún movimiento de uno de esos ledgers debe duplicar ni sustituir al otro.

## 11. Vencimientos

- El vencimiento se procesa por lote, usando la fecha de vencimiento almacenada en el lote.
- Cada expiración crea un débito append-only en loyalty_point_ledger vinculado al lote y al proceso de expiración.
- Solo se expira el saldo remanente positivo; puntos consumidos o ya revertidos no se vuelven a expirar.
- El procesamiento debe ser idempotente por lote y fecha/ventana de ejecución.
- Los lotes vencidos permanecen disponibles para auditoría e historial, pero no para canje.
- Un retraso del proceso no cambia la fecha real de vencimiento; al reanudarse, procesa los lotes vencidos pendientes una sola vez.
- El historial del socio muestra puntos próximos a vencer, lote, cantidad y fecha, usando la zona horaria del comercio para presentación y las reglas temporales definidas por el servidor.

## 12. Integración con ventas, devoluciones, caja e inventario

- La venta confirmada conserva su sucursal de origen y puede generar el evento de acreditación Club.
- Una devolución se registra en el dominio de ventas y genera su efecto compensatorio en el Club sin mezclar ambos ledgers.
- Un canje no genera ingreso ni egreso de caja por los puntos. Si la recompensa tiene un costo o movimiento de inventario, ese efecto pertenece al flujo específico de entrega/inventario y debe referenciar el canje.
- La aplicación de créditos monetarios de clientes no genera puntos por sí misma ni constituye un cobro nuevo.
- Los puntos no se consideran medio de pago en v1.
- Los informes consolidados pueden agrupar movimientos de todas las sucursales, pero cada asiento conserva la sucursal que originó el evento.

## 13. Seguridad, permisos y RLS

Todas las entidades deben incluir o heredar el identificador del comercio y validar relaciones compuestas para impedir referencias cruzadas entre tenants.

Perfiles mínimos:

- Configuración del programa: lectura/administración a nivel comercio, con permiso explícito.
- Membresías: consultar, alta/activación y baja lógica según permisos.
- Ledger y lotes: lectura según permiso y alcance; escritura solo mediante funciones/transacciones de dominio.
- Acreditación manual: permiso especial independiente.
- Canje: permiso de operar Club en la sucursal activa.
- Reversión de canje y ajustes: permisos específicos y motivo obligatorio.
- Historial/auditoría: permiso explícito de consulta; exportaciones también quedan auditadas.

RLS debe impedir que un usuario de un comercio consulte socios, saldos o movimientos de otro comercio. Un usuario limitado a una sucursal no puede ejecutar canjes ni consultar movimientos de sucursales ajenas salvo que tenga permiso consolidado de Club. Como el saldo es compartido, la validación transaccional se realiza en servidor y no se concede acceso implícito al historial completo por el mero hecho de consultar un saldo.

Los ledgers, lotes históricos, consumos y eventos confirmados son inmutables para operaciones ordinarias. Las políticas RLS no sustituyen las validaciones de negocio ni las restricciones de integridad.

## 14. Concurrencia, idempotencia e integridad

- Una clave idempotente única por operación y comercio evita duplicaciones por reintentos de Android, Web, API o workers.
- La confirmación de un canje bloquea el saldo lógico del socio y los lotes FEFO elegidos hasta completar la transacción.
- La confirmación de acreditación y la compensación de saldo negativo se serializan para evitar que dos procesos asignen simultáneamente el mismo excedente.
- La expiración y el canje concurrentes se resuelven con bloqueo y validación de vigencia dentro de la misma transacción.
- La reversión de venta/devolución y la acreditación original se vinculan mediante referencias únicas para impedir doble reversión.
- Debe existir una sola contabilización del efecto Club por evento de venta elegible, incluso si el mensaje se procesa varias veces.
- Los registros hijos deben validar que socio, membresía, cliente, venta, devolución, sucursal y comercio sean compatibles.
- Las sumas de consumos por lote no pueden superar los puntos disponibles del lote; los débitos no pueden consumir lotes vencidos.
- Los procesos masivos de expiración deben usar lotes de trabajo reanudables, con checkpoint y resultados auditables.

## 15. Historial, consultas e informes

La ficha del socio debe permitir consultar, conforme a permisos:

- Identificación y estado de membresía.
- Saldo total, saldo disponible para canje y saldo negativo, si lo hubiera.
- Puntos próximos a vencer y detalle por lote.
- Historial cronológico de acreditaciones, canjes, vencimientos, devoluciones, anulaciones, ajustes y reversiones.
- Sucursal, fecha, usuario/actor, motivo y documento de origen.
- Recompensas canjeadas y su estado.

Los informes por sucursal se basan en la sucursal de origen del movimiento. Los informes consolidados agregan todas las sucursales del comercio sin duplicar saldos. Los saldos se calculan a una fecha de corte y deben poder conciliarse contra el ledger y los lotes.

## 16. Auditoría y privacidad

Registrar altas y cambios de membresía, cambios de reglas, acreditaciones manuales, canjes, reversiones, expiraciones, consultas sensibles y exportaciones. La auditoría debe identificar actor, comercio, sucursal, fecha del servidor, acción, entidad, referencia y motivo cuando corresponda.

No almacenar datos sensibles innecesarios en metadatos. No registrar tokens, credenciales ni payloads completos de autenticación. La lectura masiva o exportación de información de socios requiere permiso y evento de auditoría.

## 17. Casos de aceptación mínimos

1. Un cliente del comercio puede ser socio una sola vez y utilizar el Club en distintas sucursales.
2. Una venta elegible confirmada genera una sola acreditación, incluso con reintentos de sincronización.
3. Una venta sin cliente socio no genera puntos.
4. Dos canjes concurrentes no pueden consumir más puntos que los disponibles.
5. El canje consume lotes en orden FEFO y deja trazabilidad de cada lote consumido.
6. Un canje offline se rechaza en v1; una venta offline solo genera puntos cuando el servidor la acepta.
7. Un lote vence según su propia fecha fijada, aunque después cambie la configuración del programa.
8. Un vencimiento genera un asiento único y no elimina el lote.
9. Una devolución parcial revierte solo los puntos correspondientes a la porción devuelta.
10. Si los puntos de una venta ya fueron gastados, la devolución se confirma y puede generar saldo negativo de puntos.
11. La próxima acreditación compensa primero el saldo negativo y solo el excedente crea un lote nuevo.
12. El crédito monetario por devolución permanece separado del ledger Club.
13. Un usuario sin permiso especial no puede acreditar puntos manualmente ni alterar el saldo.
14. Un usuario de otro comercio no puede consultar ni modificar membresías, lotes o ledger.
15. Un usuario limitado a una sucursal no obtiene acceso implícito al historial de todas las sucursales.
16. Los ledgers y los lotes históricos no pueden editarse ni eliminarse mediante operaciones ordinarias.
17. Los reportes por sucursal y consolidados concilian con el ledger sin duplicar puntos.

## 18. Pendientes de cierre antes del DDL

- [x] Fórmula comercial cerrada en §21: base elegible, cobros parciales, exclusiones, redondeo y reversiones proporcionales.
- Cerrar el catálogo inicial de recompensas y la semántica de entrega/cancelación.
- [x] Política de membresía suspendida/inactiva cerrada en §20.12: conserva puntos e historial, bloquea acumulación/canje y mantiene vencimientos ordinarios.
- Definir la zona horaria y el límite exacto de fecha/hora para el vencimiento, manteniendo una fecha efectiva inequívoca.
- [x] Columnas, tipos, nulabilidad, índices, constraints por fila y FK compuestas documentados en §20; los predicados RLS están en las matrices específicas. Pendientes: SQL/grants y ejecución de funciones transaccionales.
- Diseñar pruebas automatizadas de concurrencia, reintentos, devoluciones parciales, expiración y sincronización offline.

Estos pendientes no autorizan a inventar reglas en la implementación: deben resolverse o quedar parametrizados y aprobados antes de generar DDL. Esta especificación no representa código desplegado ni tablas existentes.


## 19. Contrato relacional físico mínimo

Esta sección concreta las claves y relaciones que deberán materializarse en el DDL. No crea entidades adicionales a las once ya inventariadas.

### 19.1 Claves candidatas

- `loyalty_programs`: UNIQUE `(business_id,id)` y UNIQUE `(business_id)` si se mantiene un solo programa por comercio.
- `loyalty_memberships`: UNIQUE `(business_id,client_id)` y `(business_id,client_id,id)`; UNIQUE parcial `(business_id,identifier_normalized)` para membresías activas.
- `loyalty_point_ledger`: UNIQUE `(business_id,membership_id,id)` y `(business_id,client_id,id)`.
- `loyalty_point_lots`: UNIQUE por asiento de acreditación origen; clave `(business_id,membership_id,id)`.
- `loyalty_lot_consumptions`: clave `(business_id,membership_id,id)`; UNIQUE por asiento débito y lote.
- `loyalty_redemptions`: UNIQUE `(business_id,idempotency_key)` y clave `(business_id,branch_id,id)`.
- `loyalty_point_expiration_runs`: UNIQUE por comercio/ventana de proceso.

### 19.2 Campos de relación y fuentes tipadas

- `loyalty_memberships`: `business_id`, `client_id`, `identifier_normalized`, `status`; FK `(business_id,client_id)` a clients.
- `loyalty_point_ledger`: `business_id`, `membership_id`, `client_id`, `branch_id NULL`, `entry_type`, `points_delta BIGINT`, `points_applied_to_debt BIGINT NOT NULL DEFAULT 0`, `points_allocated_to_new_lots BIGINT NOT NULL DEFAULT 0`, `points_recovered_from_lots BIGINT NOT NULL DEFAULT 0`, `points_debt_created BIGINT NOT NULL DEFAULT 0`, `points_restored_to_existing_lots BIGINT NOT NULL DEFAULT 0`, `occurred_at`, `recorded_at`, actor, `reason`, `idempotency_key`, `correlation_id`, snapshot de regla y referencias tipadas opcionales: `source_sale_id`, `source_sale_item_id`, `source_sale_return_id`, `source_sale_return_item_id`, `source_redemption_id`, `source_expiration_run_id`, `source_point_lot_id`, `reversal_of_ledger_entry_id`.
- `reversal_of_ledger_entry_id` referencia un asiento anterior del mismo comercio y membresía; no se permite revertir una reversión. En `redemption_reversal`, `source_redemption_id` coincide con el canje del débito original.
- `loyalty_point_lots`: `business_id`, `membership_id`, `client_id`, `source_ledger_entry_id`, `points_original`, `credited_at`, `expires_at`, `expiry_months_snapshot`, `rule_version_snapshot`. Solo se crea cuando `points_allocated_to_new_lots > 0`; `points_original` coincide exactamente con ese valor.
- `loyalty_lot_consumptions`: `business_id`, `membership_id`, `client_id`, `point_lot_id`, `ledger_entry_id NULL` solo para porción no restaurable, `redemption_event_id NULL`, `record_kind`, `reverses_consumption_id NULL`, `points_consumed BIGINT`, `reason_code NULL`, `occurred_at`, `recorded_at`. `record_kind`: `redemption_consumption`, `return_recovery`, `redemption_restoration` o `redemption_nonrestorable`. La magnitud siempre es positiva. Las filas de restauración/no restaurable referencian el consumo original y el mismo lote. `redemption_nonrestorable` no tiene asiento de ledger, pero referencia el evento de reversión.
- `loyalty_redemptions`: `business_id`, `branch_id`, `membership_id`, `client_id`, `reward_id NULL`, `points_required`, `status`, `idempotency_key`, actor y timestamps. Una sola cabecera por canje; la reversión se representa en eventos, no mediante otra cabecera.
- `loyalty_redemption_events`: `business_id`, `redemption_id`, `event_type`, `reversal_of_event_id NULL`, `benefit_quantity_affected`, `points_affected`, `points_restored`, `points_not_restored`, `reason_code`, `reason`, `idempotency_key`, `created_by_membership_id`, `authorized_by_membership_id NULL`, `occurred_at`, `recorded_at`. Para eventos de reversión, CHECK `points_affected = points_restored + points_not_restored`; para eventos sin reversión, los tres campos de puntos son cero.
- `loyalty_point_expiration_runs`: `business_id`, ventana/corte, cursor, estado, idempotencia y resultado. Los asientos de expiración apuntan al run y lote correspondientes.
- `loyalty_program_events` y `loyalty_membership_events`: FK al programa/membresía del mismo comercio, actor, evento, snapshots, fecha servidor e idempotencia.

### 19.3 Constraints de consistencia

- Todas las cantidades son `BIGINT`; `points_delta <> 0`; componentes de desglose no negativos.
- `sale_earn`, `manual_earn`, `manual_adjustment_credit`: `points_delta = points_applied_to_debt + points_allocated_to_new_lots`; los otros componentes son cero.
- `sale_return_reversal`, `manual_adjustment_debit`: `-points_delta = points_recovered_from_lots + points_debt_created`; aplicación a deuda, lote nuevo y restauración son cero.
- `redemption_reversal`: `points_delta = points_restored_to_existing_lots`; todos los otros componentes son cero. No crea lote ni compensa deuda.
- `redemption_debit`: `points_delta < 0`; suma de filas `redemption_consumption` asociadas coincide con `-points_delta`.
- `expiration_debit`: `points_delta < 0`; referencia lote y proceso; el débito no supera el remanente positivo.
- Lote: `points_original > 0); vencimiento posterior a acreditación; fuente debe ser asiento positivo ordinario con `points_allocated_to_new_lots = points_original); UNIQUE por asiento fuente.
- Consumo: `points_consumed > 0). `redemption_consumption` exige asiento `redemption_debit`; `return_recovery` exige `sale_return_reversal` o `manual_adjustment_debit`; `redemption_restoration` exige `redemption_reversal`, evento y consumo original; `redemption_nonrestorable` exige evento, consumo original, `reason_code='original_lot_expired'` y `ledger_entry_id IS NULL`.
- En restauración/no restaurable, consumo original y fila compensatoria pertenecen al mismo lote, comercio y membresía. La suma de ambas porciones no supera el consumo original. En cada evento de reversión, `points_affected = points_restored + points_not_restored`, y `points_restored` coincide con el asiento positivo del ledger y la suma de filas `redemption_restoration` vinculadas.
- Canje: puntos requeridos positivos; un solo débito de confirmación e idempotencia única por comercio.
- Expiración: un lote no se expira dos veces; el débito no supera remanente positivo.
- FK compuestas son tenant/socio-safe; no usar `source_type/source_id` polimórfico.

### 19.4 Conciliación de saldo, deuda y vencimientos

- Deuda pendiente = `SUM(points_debt_created) - SUM(points_applied_to_debt)` por comercio/membresía; nunca puede ser negativa.
- Disponibilidad contable de lote = `points_original - redemption_consumption - return_recovery - expiration_debit + redemption_restoration`.
- Puntos disponibles para canje suman solo saldos positivos de lotes cuya vigencia no terminó. Las filas `redemption_nonrestorable` no modifican disponibilidad.
- Saldo neto = puntos disponibles menos deuda pendiente. Para conciliarlo con `SUM(points_delta)`, se descuenta la expiración efectiva aún no contabilizada por el worker: `SUM(points_delta) - expiración_pendiente_no_contabilizada = puntos_disponibles - deuda_pendiente`. Cuando se registra `expiration_debit`, esa expiración pendiente pasa a cero y no se descuenta dos veces.
- La acreditación ordinaria positiva compensa deuda primero y solo el excedente crea lote. La reversión de canje solo restaura el lote original vigente; no crea lote nuevo.
- El saldo y la deuda no son columnas editables. Toda proyección debe ser reconstruible desde ledger, lotes, consumos y expiraciones.

### 19.5 Reglas de reversión de canje y devolución

La reversión de canje se rige por `CONTRATO_FISICO_REVERSO_CANJES_CLUB.md`: `redemption_restoration` crea asiento positivo solo por puntos restaurados al lote original vigente. Si el lote venció, se registra `redemption_nonrestorable` en evento/detalle, sin asiento positivo de ledger.

La reversión de acreditación por devolución crea débito por el total de puntos que se revierten. Primero retira disponibilidad del lote original mediante `return_recovery`; el remanente crea deuda mediante `points_debt_created`. No se usan lotes posteriores. La devolución monetaria permanece separada.

### 19.6 Integridad agregada y concurrencia

Las sumas por lote, consumo original, evento de reversión y deuda no se garantizan con CHECK por fila. Cada operación bloquea membresía y lotes/consumos afectados en orden determinista, calcula remanentes y registra asientos y filas en una única transacción. Se requiere constraint trigger diferible o procedimiento transaccional equivalente para impedir asignación superior a deuda, consumo/recuperación/expiración/restauración excesivos, doble reversión y divergencia de conciliación. Idempotencia y rollback integral son obligatorios.


## 20. Cierre físico columna por columna de las once entidades

Esta sección consolida la definición de columnas. Es la referencia normativa más reciente para el Club y prevalece sobre menciones anteriores que indicaban que faltaba definirlas. Tipos PostgreSQL propuestos: UUID para identificadores; BIGINT para puntos/cantidades enteras; NUMERIC(18,4) para importes o cantidades comerciales cuando correspondan; TIMESTAMPTZ para instantes; DATE para fechas de vigencia; BOOLEAN para indicadores; TEXT para códigos/motivos; JSONB solo para snapshots/configuración versionada. Todas las tablas tienen PK `(business_id,id)`, salvo que se indique una clave adicional. `business_id` e `id` son NOT NULL. No se admiten referencias polimórficas.

### 20.1 `loyalty_programs` — configuración única del comercio

- Columnas: `business_id UUID NOT NULL`, `id UUID NOT NULL`, `status TEXT NOT NULL` (active/inactive), `name TEXT NOT NULL`, `earning_rule_version BIGINT NOT NULL`, `earning_rule_config JSONB NOT NULL`, `expiration_months INTEGER NOT NULL DEFAULT 12`, `redemption_enabled BOOLEAN NOT NULL DEFAULT TRUE`, `category_rule_config JSONB NULL`, `effective_from TIMESTAMPTZ NOT NULL`, `effective_to TIMESTAMPTZ NULL`, `created_at TIMESTAMPTZ NOT NULL`, `updated_at TIMESTAMPTZ NOT NULL`.
- PK `(business_id,id)`; UNIQUE `(business_id)` mantiene un único programa por comercio.
- CHECK: `expiration_months > 0`; `effective_to IS NULL OR effective_to > effective_from`; estado dentro del conjunto indicado.
- Índice: (business_id,status). Los cambios publicados se versionan mediante eventos; no se sobrescriben snapshots históricos.

### 20.2 `loyalty_program_events` — historial de configuración

- Columnas: `business_id UUID NOT NULL`, `id UUID NOT NULL`, `program_id UUID NOT NULL`, `event_type TEXT NOT NULL`, `program_version BIGINT NOT NULL`, `before_snapshot JSONB NULL`, `after_snapshot JSONB NOT NULL`, `reason TEXT NOT NULL`, `created_by_membership_id UUID NOT NULL`, `idempotency_key TEXT NOT NULL`, `occurred_at TIMESTAMPTZ NOT NULL`, `recorded_at TIMESTAMPTZ NOT NULL`.
- FK `(business_id,program_id)` → `loyalty_programs`; FK `(business_id,created_by_membership_id)` → `business_memberships` (mismo comercio).
- UNIQUE `(business_id,idempotency_key)`; UNIQUE `(business_id,program_id,program_version)`. Índice (business_id,program_id,recorded_at DESC).

### 20.3 `loyalty_memberships` — socio vinculado al cliente

- Columnas: `business_id UUID NOT NULL`, `id UUID NOT NULL`, `client_id UUID NOT NULL`, `identifier_original TEXT NOT NULL`, `identifier_normalized TEXT NOT NULL`, `status TEXT NOT NULL` (active/suspended/inactive), `joined_at TIMESTAMPTZ NOT NULL`, `suspended_at TIMESTAMPTZ NULL`, `inactivated_at TIMESTAMPTZ NULL`, `status_reason TEXT NULL`, `created_at TIMESTAMPTZ NOT NULL`, `updated_at TIMESTAMPTZ NOT NULL`.
- FK `(business_id,client_id)` → `clients(business_id,id)`; UNIQUE `(business_id,client_id)`; UNIQUE `(business_id,client_id,id)`.
- UNIQUE parcial `(business_id,identifier_normalized)` WHERE status='active'. CHECK status válido y teléfono normalizado no vacío.
- Índices (business_id,status,joined_at DESC), (business_id,client_id). El valor original se conserva para presentación; el normalizado sirve para búsqueda/unicidad.

### 20.4 `loyalty_membership_events` — historial de estado del socio

- Columnas: `business_id UUID NOT NULL`, `id UUID NOT NULL`, `membership_id UUID NOT NULL`, `event_type TEXT NOT NULL` (joined/activated/suspended/reactivated/inactivated), `previous_status TEXT NULL`, `new_status TEXT NOT NULL`, `reason TEXT NOT NULL`, `created_by_membership_id UUID NOT NULL`, `idempotency_key TEXT NOT NULL`, `occurred_at TIMESTAMPTZ NOT NULL`, `recorded_at TIMESTAMPTZ NOT NULL`.
- FK compuestas a membresía y actor dentro del mismo comercio. UNIQUE `(business_id,idempotency_key)`.
- Índices (business_id,membership_id,recorded_at DESC), (business_id,event_type,recorded_at DESC).

### 20.5 `loyalty_point_ledger` — libro inmutable

- Columnas: `business_id UUID NOT NULL`, `id UUID NOT NULL`, `membership_id UUID NOT NULL`, `client_id UUID NOT NULL`, `branch_id UUID NULL`, `entry_type TEXT NOT NULL`, `points_delta BIGINT NOT NULL`, `points_applied_to_debt BIGINT NOT NULL DEFAULT 0`, `points_allocated_to_new_lots BIGINT NOT NULL DEFAULT 0`, `points_recovered_from_lots BIGINT NOT NULL DEFAULT 0`, `points_debt_created BIGINT NOT NULL DEFAULT 0`, `points_restored_to_existing_lots BIGINT NOT NULL DEFAULT 0`, `occurred_at TIMESTAMPTZ NOT NULL`, `recorded_at TIMESTAMPTZ NOT NULL`, `actor_membership_id UUID NULL`, `reason TEXT NOT NULL`, `idempotency_key TEXT NOT NULL`, `correlation_id UUID NULL`, `rule_version_snapshot BIGINT NULL`, `rule_snapshot JSONB NULL`, `eligible_base_snapshot NUMERIC(18,4) NULL`, `source_sale_id UUID NULL`, `source_sale_item_id UUID NULL`, `source_sale_reversal_id UUID NULL`, `source_sale_return_id UUID NULL`, `source_sale_return_item_id UUID NULL`, `source_redemption_id UUID NULL`, `source_expiration_run_id UUID NULL`, `source_point_lot_id UUID NULL`, `reversal_of_ledger_entry_id UUID NULL`.
- FK compuestas a membresía/cliente, sucursal, actor, venta/renglón, reversión de venta, devolución/renglón, canje, run, lote y asiento revertido; cada FK incluye `business_id` y, cuando aplique, `membership_id/client_id`. FK autorreferente `(business_id,membership_id,reversal_of_ledger_entry_id)` → `(business_id,membership_id,id)`.
- UNIQUE `(business_id,idempotency_key)`; UNIQUE `(business_id,membership_id,id)`; índices (business_id,membership_id,recorded_at DESC), (business_id,client_id,recorded_at DESC), parciales por source IDs no nulos, incluido `source_sale_reversal_id`, y (business_id,source_point_lot_id,entry_type).
- CHECK `points_delta <> 0`; componentes no negativos; ecuaciones por `entry_type` ya definidas en §19.3. UPDATE/DELETE ordinarios denegados.

### 20.6 `loyalty_point_lots` — lotes de crédito

- Columnas: `business_id UUID NOT NULL`, `id UUID NOT NULL`, `membership_id UUID NOT NULL`, `client_id UUID NOT NULL`, `source_ledger_entry_id UUID NOT NULL`, `points_original BIGINT NOT NULL`, `credited_at TIMESTAMPTZ NOT NULL`, `expires_at TIMESTAMPTZ NOT NULL`, `expiry_months_snapshot INTEGER NOT NULL`, `rule_version_snapshot BIGINT NOT NULL`, `created_at TIMESTAMPTZ NOT NULL`.
- FK compuestas a membresía/cliente y al asiento origen del mismo comercio/socio. UNIQUE `(business_id,source_ledger_entry_id)`; UNIQUE `(business_id,membership_id,id)`.
- CHECK `points_original > 0`, `expiry_months_snapshot > 0`, `expires_at > credited_at`. Índices (business_id,membership_id,expires_at,credited_at,id), (business_id,client_id,expires_at), (business_id,source_ledger_entry_id).
- No se almacena saldo disponible editable ni estado autoritativo; ambos se derivan.

### 20.7 `loyalty_lot_consumptions` — distribución y compensaciones por lote

- Columnas: `business_id UUID NOT NULL`, `id UUID NOT NULL`, `membership_id UUID NOT NULL`, `client_id UUID NOT NULL`, `point_lot_id UUID NOT NULL`, `ledger_entry_id UUID NULL`, `redemption_event_id UUID NULL`, `record_kind TEXT NOT NULL`, `reverses_consumption_id UUID NULL`, `points_consumed BIGINT NOT NULL`, `reason_code TEXT NULL`, `occurred_at TIMESTAMPTZ NOT NULL`, `recorded_at TIMESTAMPTZ NOT NULL`.
- FK compuestas a lote, membresía/cliente, asiento del mismo socio y evento de canje; FK autorreferente `(business_id,membership_id,reverses_consumption_id)` → consumo original. `ledger_entry_id` solo puede ser NULL en `redemption_nonrestorable`.
- CHECK `points_consumed > 0`; CHECK de combinaciones permitidas por record_kind. UNIQUE parcial para evitar duplicar la misma asignación débito/lote/record_kind/origen. Índices (business_id,point_lot_id,recorded_at), (business_id,membership_id,recorded_at DESC), (business_id,ledger_entry_id) WHERE ledger_entry_id IS NOT NULL, (business_id,reverses_consumption_id) WHERE reverses_consumption_id IS NOT NULL.
- Las sumas y límites acumulados se validan transaccionalmente, no mediante CHECK aislado.

### 20.8 `loyalty_redemptions` — cabecera del canje

- Columnas: `business_id UUID NOT NULL`, `id UUID NOT NULL`, `branch_id UUID NOT NULL`, `membership_id UUID NOT NULL`, `client_id UUID NOT NULL`, `reward_id UUID NULL`, `reward_description_snapshot TEXT NOT NULL`, `reward_type_snapshot TEXT NOT NULL` (physical/digital/service), `points_required BIGINT NOT NULL`, `benefit_quantity NUMERIC(18,4) NOT NULL DEFAULT 1`, `status TEXT NOT NULL` (confirmed/pending_delivery/partially_delivered/delivered/cancelled/rejected/partially_reversed/reversed), `idempotency_key TEXT NOT NULL`, `created_by_membership_id UUID NOT NULL`, `confirmed_at TIMESTAMPTZ NULL`, `created_at TIMESTAMPTZ NOT NULL`, `updated_at TIMESTAMPTZ NOT NULL`.
- FK compuestas a sucursal, membresía/cliente, recompensa (nullable) y actor, todas tenant-safe. UNIQUE `(business_id,idempotency_key)`; UNIQUE `(business_id,branch_id,id)`.
- CHECK puntos y cantidad positivos. Índices (business_id,membership_id,created_at DESC), (business_id,branch_id,status,created_at DESC), (business_id,reward_id,created_at DESC) WHERE reward_id IS NOT NULL.

### 20.9 `loyalty_redemption_events` — estados, entrega y reversión

- Columnas: `business_id UUID NOT NULL`, `id UUID NOT NULL`, `redemption_id UUID NOT NULL`, `event_type TEXT NOT NULL` (confirmed/delivery_started/delivery_partial/delivered/cancelled/rejected/reversal_requested/reversed), `reversal_of_event_id UUID NULL`, `benefit_quantity_affected NUMERIC(18,4) NOT NULL DEFAULT 0`, `points_affected BIGINT NOT NULL DEFAULT 0`, `points_restored BIGINT NOT NULL DEFAULT 0`, `points_not_restored BIGINT NOT NULL DEFAULT 0`, `reason_code TEXT NULL`, `reason TEXT NOT NULL`, `idempotency_key TEXT NOT NULL`, `created_by_membership_id UUID NOT NULL`, `authorized_by_membership_id UUID NULL`, `branch_id UUID NOT NULL`, `occurred_at TIMESTAMPTZ NOT NULL`, `recorded_at TIMESTAMPTZ NOT NULL`.
- FK compuestas a canje, evento previo del mismo canje, sucursal y actores. UNIQUE `(business_id,idempotency_key)`; UNIQUE `(business_id,redemption_id,id)`.
- CHECK cantidades no negativas; en reversión `points_affected = points_restored + points_not_restored`; evento no reversor tiene puntos de reversión en cero. Índices (business_id,redemption_id,recorded_at), (business_id,branch_id,recorded_at DESC), (business_id,event_type,recorded_at DESC).
- No se crea entidad de entrega: la secuencia de eventos registra cantidades entregadas/canceladas/revertidas. Si la recompensa física mueve inventario, el evento referencia el movimiento existente mediante vínculo tipado incorporado al contrato de integración, sin inventar una tabla Club.

### 20.10 `loyalty_rewards` — catálogo de recompensas

- Columnas: `business_id UUID NOT NULL`, `id UUID NOT NULL`, `code TEXT NOT NULL`, `name TEXT NOT NULL`, `description TEXT NULL`, `reward_type TEXT NOT NULL` (physical/digital/service), `points_cost BIGINT NOT NULL`, `benefit_quantity NUMERIC(18,4) NOT NULL DEFAULT 1`, `status TEXT NOT NULL` (active/inactive), `valid_from TIMESTAMPTZ NULL`, `valid_to TIMESTAMPTZ NULL`, `created_at TIMESTAMPTZ NOT NULL`, `updated_at TIMESTAMPTZ NOT NULL`.
- UNIQUE `(business_id,code)`; UNIQUE `(business_id,id)`. CHECK `points_cost > 0`, cantidad positiva y vigencia coherente. Índices (business_id,status,valid_from,valid_to), (business_id,name).
- Ediciones posteriores no alteran el snapshot de recompensas ya canjeadas.

### 20.11 `loyalty_point_expiration_runs` — worker reanudable

- Columnas: `business_id UUID NOT NULL`, `id UUID NOT NULL`, `window_key TEXT NOT NULL`, `cutoff_at TIMESTAMPTZ NOT NULL`, `cursor_payload JSONB NULL`, `status TEXT NOT NULL` (pending/running/completed/failed), `claimed_at TIMESTAMPTZ NULL`, `heartbeat_at TIMESTAMPTZ NULL`, `completed_at TIMESTAMPTZ NULL`, `processed_lots BIGINT NOT NULL DEFAULT 0`, `expired_points BIGINT NOT NULL DEFAULT 0`, `error_summary TEXT NULL`, `idempotency_key TEXT NOT NULL`, `created_at TIMESTAMPTZ NOT NULL`, `updated_at TIMESTAMPTZ NOT NULL`.
- UNIQUE `(business_id,window_key)`; UNIQUE `(business_id,idempotency_key)`; UNIQUE `(business_id,id)`. CHECK contadores no negativos y transiciones válidas. Índices (business_id,status,heartbeat_at), (business_id,cutoff_at).
- Cada débito de expiración referencia run y lote; unicidad por lote impide repetir el efecto aunque el worker se recupere.

### 20.12 Estados de membresía, entrega y elegibilidad

- `active`: permite acumular y canjear si el programa/recompensa están habilitados y se cumplen las demás validaciones.
- `suspended`: conserva puntos, deuda, lotes y todo el historial; bloquea nuevas acreditaciones ordinarias y canjes. Permite consulta por usuarios internos con permiso Club y alcance. No confisca ni vence anticipadamente puntos por la suspensión; los vencimientos normales por lote continúan.
- `inactive`: baja lógica voluntaria/administrativa; conserva datos y puntos para auditoría, pero bloquea nuevas acreditaciones y canjes. Reactivación explícita y auditada vuelve a habilitar la membresía; no reinicia lotes ni vencimientos.
- La entrega de una recompensa se registra en eventos del canje: confirmada, pendiente, parcial, entregada, cancelada o revertida. Solo se revierten unidades no entregadas/cancelables o unidades físicas recuperadas y aceptadas. Lo digital emitido/activado/consumido no se revierte por el flujo ordinario. Los puntos restaurados se limitan a la porción elegible y al lote original aún vigente; porción vencida queda como no restaurable.
- La suspensión/inactividad no altera un canje ya confirmado ni su entrega en curso; impide nuevos canjes. Una cancelación/reversión posterior requiere autorización específica y sigue el contrato de reversión.

### 20.13 Índices, permisos y límites técnicos

- Toda FK compuesta debe tener índice de soporte en columnas hijas; no crear índices duplicados que compartan prefijo y cubran el mismo patrón.
- Índices parciales por fuentes no nulas para impedir doble contabilización; unicidad idempotente por comercio en cada flujo.
- Lecturas consolidadas requieren permiso Club consolidado; lectura de una sucursal se limita a esa sucursal. El saldo calculado no otorga permiso para ver movimientos de otras sucursales.
- Runtime no recibe INSERT directo en ledger, lotes, consumos ni eventos. Escrituras exclusivamente mediante transacciones de dominio con contexto tenant/sucursal validado. UPDATE/DELETE de hechos confirmados denegados.
- Constraints agregadas, límites por suma y locks se implementarán mediante constraint triggers diferibles o procedimientos transaccionales equivalentes; CHECK/UNIQUE no se presentan como sustituto de esas validaciones.
- La fórmula comercial de acumulación, incluidos base elegible, cobros parciales, exclusiones, redondeo y reversiones proporcionales, quedó cerrada en §21 (decisión 18-12-2026). Esta sección conserva solo los límites técnicos de implementación; §21 prevalece sobre cualquier mención histórica anterior.



## 21. Fórmula comercial de acumulación — decisión cerrada 18-12-2026

### 21.1 Base y momento de devengamiento

1. La acumulación se determina una sola vez al confirmar la venta, usando la membresía activa del cliente y el programa activo en ese instante. El evento de acumulación no espera cobros.
2. La base elegible es la suma, en moneda funcional del comercio, de `sale_items.taxable_base` de los renglones elegibles. Este campo representa el importe neto del renglón después de descuentos de línea y de la asignación del descuento general, antes de impuestos.
3. No forman parte de la base: impuestos, importes no pertenecientes a renglones de producto, cargos/recargos no configurados como productos elegibles, propinas, anticipos, cobros, pagos, intereses de financiación ni crédito monetario del cliente.
4. Los descuentos reducen la base: se premia el importe neto efectivamente vendido, no el precio de lista. Una bonificación del 100 % deja base cero.
5. Solo participan renglones de productos permitidos por la configuración versionada. La configuración puede excluir productos/categorías concretos; si un renglón no tiene clasificación confiable o no cumple una regla explícita de inclusión, se excluye. No se infiere elegibilidad de `tracks_stock_snapshot`.
6. Venta sin cliente, cliente sin membresía, membresía suspendida/inactiva o programa inactivo: no acumula. La activación posterior no genera acreditación retroactiva.
7. Una venta confirmada puede acumular aun cuando esté pendiente de pago o se haya vendido a crédito. El riesgo de incobrabilidad no altera la venta ni genera puntos adicionales al cobrar; la devolución/anulación confirmada revierte los puntos por su propio evento.

### 21.2 Regla matemática, versión y redondeo

La configuración versionada de `loyalty_programs.earning_rule_config` debe contener, como mínimo:
- `currency_amount_unit`: importe positivo de moneda funcional que representa una unidad de acumulación.
- `points_per_amount_unit`: cantidad positiva de puntos por unidad de importe.
- `minimum_eligible_base`: base mínima de venta para acumular; cero si no se exige.
- `included_product_ids` / `excluded_product_ids` y/o categorías incluidas/excluidas, sin contradicciones; exclusión prevalece sobre inclusión.
- `rounding_mode`: v1 fijo `floor`, aplicado una sola vez al total elegible de la venta.

Fórmula v1:
`points_to_earn = FLOOR(eligible_base × points_per_amount_unit / currency_amount_unit)`.
Si la base no alcanza `minimum_eligible_base`, el resultado es cero. No hay redondeo por renglón, cobro ni medio de pago. Los puntos son enteros `BIGINT`; el resultado se valida contra límites técnicos antes de insertar. No se permite configuración con tasa, unidad o mínimo negativos/cero donde deban ser positivos.

### 21.3 Idempotencia y trazabilidad de una venta

- Una venta elegible genera como máximo un asiento `sale_earn` por membresía/venta, con `source_sale_id` informado y `source_sale_item_id NULL`. El asiento conserva `eligible_base_snapshot`, versión y snapshot completo de regla; la suma elegible se calcula sobre los renglones confirmados.
- La clave idempotente y los índices únicos parciales `(business_id,membership_id,source_sale_id) WHERE entry_type='sale_earn'` y `(business_id,source_sale_return_item_id) WHERE entry_type='sale_return_reversal'` impiden duplicación por reintentos, pagos posteriores, sincronización offline o re-procesamiento del evento.
- El crédito positivo cancela primero deuda de puntos previa: `points_applied_to_debt = MIN(points_to_earn,deuda_pendiente)`; solo el excedente se asigna a `points_allocated_to_new_lots` y crea un lote. Una venta que genera puntos pero solo cancela deuda no crea lote.
- El cambio futuro de regla solo afecta ventas confirmadas después de su vigencia. Nunca recalcula ventas, asientos ni lotes históricos.

### 21.4 Cobros parciales, medios mixtos y créditos comerciales

- Cobros parciales, cobros en otra sucursal y cobros con varios medios no generan nuevos asientos Club ni modifican los puntos de la venta.
- Cobrar una venta previamente confirmada, aplicar un anticipo o aplicar crédito a favor del cliente no acumula puntos por segunda vez. El crédito monetario no es un evento de venta nuevo.
- El importe pendiente, el pago posterior o la cancelación de una obligación tampoco recalculan el asiento de acumulación.
- El excedente cobrado registrado como crédito a favor no genera puntos por sí mismo. Cuando ese crédito se aplica a una venta futura, la nueva venta genera sus puntos una sola vez al confirmarse, según su base elegible.
- Una venta de contado y una venta a crédito reciben el mismo cálculo si tienen idéntica base elegible, cliente socio activo y regla vigente.

### 21.5 Devoluciones parciales/totales y anulaciones

- Cada renglón devuelto debe conservar el importe de base elegible revertida en moneda funcional como snapshot `sale_return_items.eligible_base_reversed`. Para devolución parcial se prorratea la base elegible original del renglón por la cantidad devuelta; la última devolución que completa el renglón absorbe el residuo de redondeo monetario para que la suma revierta exactamente la base original. Descuentos e impuestos se toman de snapshots originales, nunca de precios actuales.
- Para cada devolución confirmada, se acumula la base elegible revertida de los renglones, neta de reversiones de devolución. El objetivo acumulado de puntos a revertir es `ROUND_HALF_UP(points_original × eligible_base_reversed_cumulative / eligible_base_original)`, limitado a `points_original`. El asiento de la devolución registra solo la diferencia entre ese objetivo y los puntos ya revertidos. Una devolución total revierte exactamente todos los puntos originales; las devoluciones parciales no dependen del orden ni crean diferencias por fragmentación.
- Si la venta no generó puntos (base cero, no socio, regla inactiva o exclusiones), la devolución no crea reversión Club.
- La reversión retira puntos disponibles de los lotes creados por el asiento original; la porción ya consumida/no disponible crea deuda de puntos. No se usan lotes de compras posteriores. Los lotes vencidos no se reactivan. La devolución comercial no se bloquea por saldo insuficiente.
- La reversión de una devolución confirmada revierte proporcionalmente el efecto Club que esa devolución había producido, usando el mismo snapshot y límites acumulados; no crea puntos nuevos por cobros ni reescribe el ledger original.
- La reversión del documento de venta se procesa mediante el contrato de devolución/anulación aplicable; debe producir el mismo efecto Club que una devolución total de la base elegible, sin doble contabilización.

### 21.6 Casos de aceptación

- Venta elegible neta 10.000, unidad 1.000, 1 punto por unidad: 10 puntos, una vez al confirmar.
- La misma venta cobrada en 2, 3 o más pagos: sigue generando 10 puntos en total.
- Venta pagada con anticipo/crédito de cliente: mismos puntos que otra venta de igual base; la aplicación del crédito no agrega puntos aparte.
- Venta con base elegible 9.999 y unidad 1.000: 9 puntos por `floor`; no se redondea a 10.
- Venta con descuento que reduce base elegible de 10.000 a 8.500: 8 puntos.
- Devolución que revierte el 50 % de la base elegible de una venta de 10 puntos: objetivo acumulado 5 puntos; una devolución total posterior lleva el acumulado a 10, nunca a 11.
- Si los 10 puntos originales ya se consumieron, la devolución completa se confirma y genera deuda por los puntos no recuperables; las futuras acreditaciones cancelan esa deuda antes de crear lotes.



**Alcance de implementación:** la fórmula está cerrada como especificación. No se ha creado SQL, DDL, backend ni pruebas ejecutables; esos trabajos permanecen en el roadmap.


## 21. Cotejo de campos de aprobación

`loyalty_point_ledger` conserva actor, motivo, fecha, idempotencia, correlación y fuentes tipadas, pero no un autorizador uniforme. Para acreditaciones y ajustes manuales que activen la regla, agregar `authorized_by_membership_id`, `authorized_at` y evidencia de versión/regla/hash/vencimiento/consumo. `loyalty_redemption_events.authorized_by_membership_id` ya existe y se reutiliza para reversión/cancelación aprobada, ampliándolo con la evidencia común. El canje ordinario no recibe aprobación doble universal. Ver [COTEJO_FISICO_CAMPOS_APROBACION_POR_DOMINIO.md](COTEJO_FISICO_CAMPOS_APROBACION_POR_DOMINIO.md).


### 20.5.1 Reversión integral de venta

El ledger incorpora `source_sale_reversal_id UUID NULL` como FK tipada tenant-safe a `sale_reversals`, con clave candidata que valida comercio, cliente y venta original. El asiento de reversión conserva `reversal_of_ledger_entry_id` al `sale_earn` original del mismo socio/venta. Índice UNIQUE parcial por `(business_id,membership_id,source_sale_reversal_id)` para el tipo de reversión impide duplicar el débito por reintento o concurrencia. El débito usa las reglas vigentes de deuda de puntos: si el socio ya gastó puntos, el ledger registra deuda y futuras acreditaciones la absorben primero; no se editan lotes ni se reactivan vencidos. Si no hubo acreditación original, no se inserta reversión artificial. La operación se confirma en la misma transacción de cancelación de venta.
