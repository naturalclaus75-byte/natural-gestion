# Auditoría monetaria de ajustes, transferencias y transición de costeo

**Fecha:** 19 de diciembre de 2026.  
**Estado:** análisis documental de reglas monetarias; no es aprobación contable, DDL ni implementación.  
**Fuentes cotejadas:** `DICCIONARIO_FISICO_CATALOGO_PRECIOS_COSTOS.md`, `DICCIONARIO_FISICO_INVENTARIO_MOVIMIENTOS.md`, `REVISION_FISICA_RELACIONAL_COSTOS_Y_STOCK_NEGATIVO.md`, `AUDITORIA_INVARIANTES_CUANTITATIVOS_LEDGERS_COSTOS_2026-12-18.md` y `AUDITORIA_CUANTITATIVA_AJUSTES_TRANSFERENCIAS_REVERSOS_2026-12-18.md`.

## 1. Dictamen ejecutivo

La documentación permite identificar la política de costeo vigente (`last_cost` o `weighted_average`), el estado monetario por producto/sucursal y los snapshots de costo de origen para transferencias. Sin embargo, no especifica el algoritmo monetario completo para ajustes, transferencias con stock negativo ni transición entre métodos.

Se separan tres resultados:

1. **Reglas seguras ya documentadas:** snapshots históricos inmutables; política única por comercio; estado de valuación por sucursal/producto; transferencia con costo snapshot de origen; ledger append-only; proyecciones reconstruibles.
2. **Relaciones algebraicas candidatas:** ecuaciones de salida/entrada de transferencia y actualización del promedio ponderado cuando no hay capas negativas ni diferencias.
3. **Decisiones no aprobadas:** método de costo para cada tipo de ajuste, tratamiento de tránsito y diferencias, transferencia entrante contra capas negativas, inicialización del método al cambiar política, moneda/escala y redondeo.

No se convierte ninguna candidata monetaria en regla productiva sin aprobación explícita.

## 2. Semántica de la política vigente

El diccionario establece:
- `costing_policies.method` ∈ `last_cost`, `weighted_average`.
- Una única política vigente por comercio, uniforme para todas sus sucursales.
- `product_branch_cost_state` es por comercio/sucursal/producto y contiene `current_unit_cost`, `last_valid_average_cost`, `inventory_value_positive`, `provisional_negative_value` y secuencia.
- Con stock negativo, el último promedio válido se conserva como costo provisional; no se promedia una cantidad negativa como si fuera stock positivo.
- Cambiar el método exige permiso, aprobación, fecha efectiva y transición versionada; no recalcula documentos ni snapshots históricos.

**Límite detectado:** la documentación no define cómo inicializar `current_unit_cost` ni `last_valid_average_cost` en el método destino, qué valor abre la transición cuando el producto no tiene stock positivo, ni cómo se resuelven capas negativas existentes. El campo `transition_strategy` pertenece a un catálogo controlado, pero el catálogo de estrategias y sus ecuaciones no está cerrado.

## 3. Ajustes físicos: reglas monetarias por motivo

El contrato físico ya determina que:
- `quantity_delta_base = counted_quantity - system_quantity_at_confirmation`;
- el costo snapshot es evidencia y el servicio aplica la política vigente;
- no se permite seleccionar libremente un costo arbitrario;
- diferencia cero no genera movimiento;
- cada renglón confirmado genera un movimiento y, cuando corresponda, un evento de costo.

Esto no alcanza para fijar el evento monetario. Los motivos deben distinguirse al menos en sobrante, faltante, merma/daño y ajuste puramente valuatorio.

### 3.1 Candidatas y bloqueos

| Caso | Relación candidata | Decisión que falta |
|---|---|---|
| Sobrante físico sobre stock positivo | Valuar unidades incorporadas con el costo de referencia definido por el método vigente | En `last_cost`, confirmar si se usa último costo de referencia o costo de reposición; en `weighted_average`, confirmar el promedio vigente como costo de entrada |
| Faltante físico dentro de stock positivo | Reducir valor por unidades retiradas al costo de referencia vigente, si la política de ajuste es costo promedio/último costo | Confirmar si merma, daño y faltante inexplicado comparten el mismo tratamiento |
| Sobrante que compensa saldo físico negativo | No se puede tratar automáticamente como alta positiva: primero debe resolverse su relación con capas negativas y su valor provisional | Definir si el conteo positivo liquida capas FIFO, y cómo se asigna costo real |
| Ajuste que deja saldo negativo | No crear automáticamente una capa de venta provisional: el origen no es una venta | Definir si se bloquea, se registra una capa de ajuste o se admite saldo negativo sin capa |
| Ajuste solo valuatorio | `quantity_delta = 0`; evento tipado sin movimiento físico, con fuente/motivo | Definir motivos autorizados, ecuación de valor y segregación/aprobación |

### 3.2 Recomendación técnica no aprobada

Para un ajuste positivo o negativo que opere íntegramente sobre stock positivo, una regla consistente sería usar el costo de referencia vigente del método y aplicar el valor firmado por cantidad. En promedio ponderado, un sobrante a costo promedio no altera el promedio; un faltante a costo promedio tampoco debería alterarlo. En último costo, el ajuste a costo vigente tampoco cambia el último costo de compra. Esta es una candidata simple y reversible, pero no puede fijarse como decisión contable porque los diccionarios no distinguen motivo ni definen qué significa `cost_snapshot` para cada caso.

No se debe usar esta regla para ajustes que crucen saldo cero ni para correcciones exclusivamente valuatorias.

## 4. Transferencias: costo de origen, tránsito y sucursal destino

### 4.1 Cierres documentales

- El despacho crea salida negativa en origen por cantidad despachada y congela `origin_unit_cost_snapshot`.
- La recepción parcial conserva ese snapshot; no lo sustituye por el costo previo del destino.
- `transfer_out` y `transfer_in` son eventos de costo correlacionados con sus movimientos.
- Flete y otros cargos no se capitalizan automáticamente.
- La cantidad en tránsito es derivada; no integra stock disponible de ninguna sucursal.
- Las diferencias se resuelven mediante eventos tipados; no se cierra una transferencia con cantidad inexplicada.

### 4.2 Candidata algebraica en ausencia de diferencias y stock negativo

Para una transferencia de cantidad `q`, con costo de origen congelado `c_o`, sin daños/diferencias ni capas negativas:

- Salida de origen: `quantity_delta = -q`; valor candidato `-q × c_o`.
- Entrada de destino: `quantity_delta = +q`; valor candidato `+q × c_o`.
- A nivel consolidado de comercio, ambos impactos se cancelan; el valor se traslada entre sucursales, no se crea ni destruye valor por el mero traslado.

Esto no decide el valor en tránsito. Entre despacho y recepción el stock físico de origen ya disminuyó y el de destino todavía no aumentó. El esquema descrito no identifica una proyección/subledger monetario de tránsito con moneda, saldo y conciliación propios. Por eso la ecuación anterior solo sirve como candidata de conciliación al completar la recepción, no como especificación completa del período en tránsito.

### 4.3 Efecto en destino según método

Si destino tiene stock positivo previo `Q_d`, valor `V_d`, y recibe `q` unidades con costo origen `c_o`:

- **Promedio ponderado:** candidata `new_average = (V_d + q × c_o) / (Q_d + q)`, siempre que `Q_d + q > 0`, no existan capas negativas y la cantidad recibida sea totalmente inventariable.
- **Último costo:** el diccionario no especifica si el costo vigente del destino pasa a `c_o` por ser la última entrada física, o si la transferencia conserva un costo de referencia separado. El snapshot de origen debe preservarse en el evento independientemente de esta decisión.

La fórmula del promedio se limita al caso simple descrito. No se aplica si destino está en stock negativo, si hay recepciones parciales con diferencias pendientes, si la cantidad neta queda cero, o si el método cambió entre despacho y recepción.

### 4.4 Transferencia entrante y capas negativas

Hay una inconsistencia de estado entre documentos:
- La revisión relacional de costos dice que el contrato “propone permitir” que una transferencia entrante regularice stock negativo conservando costo de origen.
- Las auditorías cuantitativas posteriores mantienen explícitamente esa posibilidad como pendiente/no aprobada.

**Resolución de esta auditoría:** prevalece el estado más restrictivo. Permitir que `transfer_in` consuma capas negativas queda como propuesta histórica, no como regla aprobada. No se implementará ni se generará DDL hasta definir:
1. si el costo provisional se compara contra el costo de origen transferido;
2. si se crean los mismos detalles de regularización o una variante tipada para transferencia;
3. cómo se reparte la cantidad entre capas negativas y stock positivo;
4. cómo se representa el valor de tránsito durante la espera;
5. qué pasa si el costo provisional supera o es inferior al costo origen.

### 4.5 Diferencias de transferencia

La cantidad resuelta puede ser:
- recepción tardía: debe terminar en entrada de destino, con vínculo a la recepción efectiva;
- pérdida/daño reconocido: no debe aumentar stock destino;
- devolución a origen: debe generar una entrada compensatoria en origen, no una entrada ficticia en destino.

No se fija el evento monetario ni el destino del valor en tránsito para ninguno de esos casos. Una resolución no puede simplemente borrar el valor histórico de la salida ni duplicar la cantidad recibida.

## 5. Transición entre `last_cost` y `weighted_average`

### 5.1 Hechos ya cerrados

- La política se cambia a nivel comercio, no por sucursal.
- La proyección monetaria es por sucursal/producto.
- Las políticas e historial son versionados; los eventos históricos y snapshots no se reescriben.
- La transición debe tener fecha efectiva, estrategia, motivo, actor y aprobación cuando corresponda.
- La transición puede generar eventos `policy_transition` sin movimiento físico.

### 5.2 Preguntas algorítmicas que no están resueltas

| Estado del producto/sucursal al corte | Pregunta necesaria |
|---|---|
| Stock positivo, método anterior `last_cost` | ¿El promedio inicial se reconstruye con capas históricas disponibles o se inicializa como cantidad × último costo? |
| Stock positivo, método anterior `weighted_average` | ¿El nuevo último costo se toma de la última recepción elegible, del costo vigente promedio o de otra fuente histórica? |
| Stock cero | ¿Se conserva el último costo como referencia o queda NULL hasta la próxima entrada? |
| Stock negativo con capas abiertas | ¿Se mantienen las capas y su costo provisional histórico, se congelan, o se regularizan antes de la transición? |
| Recepción concurrente en la fecha efectiva | ¿Qué secuencia define si opera con método viejo o nuevo? |
| Varias sucursales | ¿Se confirma la transición global atómicamente para todos los pares afectados o se permite avance parcial? |
| Producto sin historial de costo | ¿Se deja costo NULL, se usa snapshot de apertura o se exige carga inicial autorizada? |

### 5.3 Requisitos de control

Antes de publicar una nueva política deben definirse:
- instante efectivo único y zona/semántica de corte;
- barrera de secuencia por comercio para ordenar eventos anteriores/posteriores;
- conjunto de productos/sucursales afectados y tratamiento de productos sin estado;
- transacción o protocolo de transición global que impida mezcla de métodos;
- regla para stock negativo/capas abiertas;
- ecuaciones de inicialización de costo y valor;
- evento de transición por producto/sucursal afectado, con idempotencia y trazabilidad;
- conciliación de saldos antes/después y reconstrucción determinista.

No se debe permitir que una transición global se publique mientras algunos productos operan con método viejo y otros con nuevo sin una estrategia de corte explícita. La política efectiva por comercio no puede interpretarse como una transición parcial silenciosa.

## 6. Moneda, precisión y redondeo

El diccionario usa NUMERIC(20,6) para costo unitario y NUMERIC(24,6) para valores; los importes comerciales y las listas ya conservan moneda. Sin embargo, `product_cost_events` y `negative_stock_cost_layers` no muestran un `currency_code` propio ni una referencia histórica de moneda inequívoca.

No se debe asumir que la moneda funcional actual del comercio interpreta eventos antiguos. Antes de cerrar ecuaciones monetarias:
1. cada evento/capa debe conservar `currency_code` o una referencia inmutable a la versión de moneda funcional;
2. deben definirse precisión de cálculo intermedio y escala final;
3. se debe elegir redondeo por evento, capa o acumulado;
4. se debe fijar modo de empate;
5. los residuos deben asignarse determinísticamente y reconciliar exactamente con el total;
6. cambios de moneda funcional requieren un contrato separado de conversión/transición, no reinterpretar valores históricos.

El redondeo comercial ARS a múltiplos de $0,50 no se extiende automáticamente a la valuación interna.

## 7. Matriz de decisión

| Dominio | Regla de cantidad/fuente | Candidata monetaria | Estado |
|---|---|---|---|
| Ajuste dentro de stock positivo | Diferencia revalidada; signo según sobrante/faltante | Costo de referencia del método vigente | Requiere aprobación por motivo |
| Ajuste que cruza cero | Cantidad física definida | Capas FIFO/valor de negativo no resueltos | Bloqueado |
| Transferencia simple | Salida y entrada con misma cantidad | Traslado al costo origen; consolidado neto cero al completar | Candidata, no aprobada |
| Promedio destino tras transferencia | Cantidad aceptada | `(V_d + q×c_o)/(Q_d+q)` | Solo caso simple, pendiente |
| Último costo destino | Cantidad aceptada | Posible adopción del costo origen | Sin regla aprobada |
| Transferencia a destino negativo | Cantidad recibida y capas FIFO | Regularización candidata al costo origen | No aprobada |
| Diferencia de transferencia | Tránsito conciliado | Tratamiento de pérdida/daño/devolución a origen | Bloqueado |
| Transición de política | Eventos ordenados y snapshots inmutables | Inicialización del método destino | Bloqueado |
| Moneda/redondeo | Cantidades NUMERIC exactas | Moneda snapshot, escala, empate y residual | Bloqueado |

## 8. Decisiones que pueden prepararse para aprobación

Se recomienda someter a revisión contable/funcional, sin darlas por aprobadas, estas decisiones:

1. Ajustes que no cruzan saldo cero: aplicar el costo de referencia vigente según método, con el mismo costo unitario para sumar/restar valor; distinguir motivo solo para autorización y reporte.
2. Transferencia simple: conservar costo de origen en tránsito y destino; al completar, trasladar exactamente el valor de origen entre sucursales, sin crear ganancia/pérdida interna.
3. Promedio ponderado en destino: combinar el valor positivo existente con el valor recibido al costo origen.
4. Stock negativo: no liquidar capas por transferencia entrante hasta aprobar expresamente el procedimiento.
5. Transición de política: exigir barrera global y conciliación previa; no reescribir eventos/snapshots; resolver capas negativas antes o definir formalmente cómo sobreviven al cambio.

Estas cinco recomendaciones son propuestas para decisión, no políticas adoptadas.

## 9. Criterio de salida hacia DDL

No generar DDL monetario para ajustes, transferencias o transiciones hasta:
- aprobar los criterios de §§3–5;
- resolver moneda/escala/redondeo de §6;
- formalizar catálogo de motivos y estrategias;
- especificar cómo reconstruir valor positivo, valor provisional negativo y tránsito;
- diseñar y probar concurrencia, idempotencia, rollback y reconstrucción desde ledgers.

**Estado real:** auditoría documental. No se generó DDL, no se modificó PostgreSQL, no se ejecutó el harness ni se alteró código de aplicación. M06 permanece bloqueado.
