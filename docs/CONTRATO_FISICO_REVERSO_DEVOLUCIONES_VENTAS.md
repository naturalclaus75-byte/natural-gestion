# Contrato físico de reversión de devoluciones de ventas — NaturalGestion

**Fecha:** 18 de diciembre de 2026.  
**Estado:** especificación documental propuesta para integrar los diccionarios de dominio; no es DDL ni implementación.  
**Dependencias:** `DICCIONARIO_FISICO_VENTAS_CLIENTES_COBROS.md`, `DICCIONARIO_FISICO_INVENTARIO_MOVIMIENTOS.md`, `DICCIONARIO_FISICO_CATALOGO_PRECIOS_COSTOS.md`, `DICCIONARIO_FISICO_CLUB_BENEFICIOS.md`, `DICCIONARIO_FISICO_CAJAS_FONDOS_ARQUEOS.md` y matriz relacional.  
**Alcance:** reversión total o parcial de una devolución de cliente ya confirmada, con compensación coordinada de crédito monetario, recepción física/inventario, costo y puntos del Club.  
**Fuera de alcance:** devolución de dinero, reembolso al medio de pago, comprobantes fiscales, reversión de la venta original y ajustes comerciales ajenos a la devolución.

## 1. Principios no negociables

1. Una devolución confirmada es un hecho histórico inmutable. Revertirla crea un nuevo documento compensatorio; nunca cambia ni elimina el documento original.
2. La reversión puede ser total o parcial por renglón y cantidad, siempre limitada al saldo neto aún no revertido.
3. El crédito aprobado por la devolución permanece como crédito para futuras compras del mismo cliente y comercio. No se devuelve efectivo ni se revierte al medio de pago original.
4. Revertir una devolución revierte ese crédito, no crea un cobro ni un movimiento de caja.
5. La recepción física es independiente del crédito. Solo se compensa inventario/costo si hubo una recepción física aceptada y el bien puede ser físicamente restituido al cliente desde la sucursal receptora.
6. El ledger del Club se compensa de forma independiente del crédito monetario. No se mezclan puntos y dinero.
7. Todos los efectos que correspondan se confirman en una sola transacción de dominio, con locks, clave idempotente y correlación común. Si una parte no puede compensarse de forma segura, se rechaza la reversión completa; no se confirman efectos parciales.
8. Las reversiones requieren permiso específico, motivo controlado, actor identificable y auditoría. Una autorización no sustituye las validaciones de saldo, titularidad, existencia física ni concurrencia.

## 2. Modelo físico sin nuevas entidades

Se conservan las 193 entidades existentes. La reversión se representa mediante documentos compensatorios en entidades ya inventariadas:

### 2.1 `sale_returns`

Incorporar al contrato físico de la entidad existente:

- `document_kind TEXT NOT NULL`: `customer_return` o `customer_return_reversal`.
- `reversal_of_sale_return_id UUID NULL`: autorreferencia tenant-safe a la devolución original; obligatorio cuando `document_kind = customer_return_reversal`, NULL en una devolución ordinaria.
- `reversal_reason_code TEXT NULL` y `reversal_reason TEXT NULL`.
- Actor y timestamp de autorización/confirmación de reversión, reutilizando los campos de auditoría existentes o incorporando los campos equivalentes que el diccionario de gobierno defina.

Reglas:
- FK `(business_id,reversal_of_sale_return_id)` a `sale_returns(business_id,id)`.
- El documento referenciado debe ser una devolución ordinaria confirmada, no otra reversión; debe pertenecer al mismo comercio, cliente (incluido NULL de forma NULL-safe), venta original y moneda.
- No se permite revertir una reversión en cadena. Para corregir una reversión errónea se requiere un nuevo evento compensatorio autorizado con referencia al asiento/documento afectado; no se altera el original.
- La reversión es un documento nuevo con número propio, estado y clave idempotente propios. El importe reconocido se expresa como magnitud positiva en el documento; el signo negativo se aplica en el ledger monetario por el tipo de evento.
- Un documento de reversión no origina crédito positivo ni nueva devolución comercial.

### 2.2 `sale_return_items`

Incorporar:

- `reversal_of_sale_return_item_id UUID NULL`: referencia al renglón de la devolución original.
- Para un renglón de reversión, este vínculo es obligatorio y debe coincidir con el documento padre indicado por `reversal_of_sale_return_id`.
- La cantidad e importe revertidos son magnitudes positivas; el efecto económico lo determina `document_kind` y el asiento compensatorio, nunca un signo ambiguo en el detalle.

Reglas:
- La suma de cantidades revertidas confirmadas por renglón no puede superar la cantidad devuelta confirmada menos reversiones previas.
- La suma de importes revertidos no puede superar el crédito originalmente reconocido menos reversiones previas, incluyendo prorrateos de descuentos/impuestos de los snapshots originales.
- La reversión parcial debe referenciar exactamente el renglón original. No se admite reasignar cantidad/importe a otro renglón.
- Un lock por devolución y renglón original serializa confirmaciones concurrentes.

### 2.3 `sale_return_receipts`

Cada recepción física conserva su identidad original. No se edita ni elimina para simular la devolución física al cliente. La salida física de los bienes que regresan al cliente se representa mediante un movimiento compensatorio de inventario que referencia el movimiento de entrada original mediante `reversal_of_movement_id`.

Para rastreabilidad adicional, el contrato de implementación debe asegurar que el movimiento compensatorio pueda vincularse al documento y renglón de reversión mediante correlación y referencia tipada disponible. Si se necesita una FK adicional, deberá añadirse a una entidad existente y reconciliar matrices; no crear una entidad nueva por conveniencia.

## 3. Compensación monetaria — `customer_credit_ledger`

La devolución original genera `return_credit_issued` positivo, vinculado a `source_return_id`, `source_sale_id` y cliente.

La reversión genera un asiento `credit_reversed` negativo en `customer_credit_ledger`:

- `source_return_id` apunta al documento compensatorio de reversión.
- `source_sale_id` mantiene la venta original.
- `reversal_of_entry_id` apunta al asiento positivo original que se compensa.
- `amount_delta` es negativo por el importe efectivamente revertido.
- `idempotency_key`, `correlation_id`, sucursal de ejecución, actor y motivo son obligatorios según el contrato del ledger.

Condiciones:
1. Se bloquea el saldo consolidado del cliente/comercio y los asientos originales implicados.
2. Solo puede revertirse crédito todavía disponible.
3. Si el crédito fue aplicado a una obligación futura, primero debe revertirse esa aplicación mediante el mecanismo vigente de `receivable_applications` y `customer_credit_ledger`, siempre que esa aplicación aún sea legal y técnicamente reversible. Esa reversión restaura la obligación que había sido cancelada.
4. Si el crédito ya fue consumido y la aplicación no puede revertirse de forma íntegra, se rechaza la reversión comercial. No se crea sobregiro de crédito ni deuda monetaria implícita.
5. Una reversión parcial no puede consumir dos veces el mismo crédito. El total de reversiones del asiento fuente nunca supera su importe original.
6. No se crea movimiento de caja/fondos ni pago saliente. El crédito es una obligación comercial del cliente dentro de su cuenta, no efectivo.

## 4. Compensación física y de costo

### 4.1 Inventario

Si una recepción física de devolución generó un movimiento positivo, la reversión física requiere una salida real de los bienes hacia el cliente:

- `inventory_movements.movement_type = reversal`.
- `reversal_of_movement_id` apunta al movimiento positivo original de recepción, en el mismo comercio, sucursal y producto.
- `quantity_delta_base` es negativo y no supera la cantidad del movimiento original menos compensaciones anteriores.
- La sucursal de ejecución es la sucursal donde se encuentra físicamente la mercadería, que puede diferir de la sucursal de venta.
- Se valida stock físico disponible bajo lock; no se permite usar la política de stock negativo para simular una salida física que no existe.
- Si el bien fue vendido, consumido, transferido o ajustado y ya no está disponible, la reversión física se rechaza. No se altera el movimiento histórico ni se crea una salida ficticia.
- Una devolución sin recepción física aceptada no produce compensación de inventario.

### 4.2 Costos

Cuando existió un evento de costo `customer_return` asociado a la recepción original:

- Crear `product_cost_events.event_type = reversal`.
- `reversal_of_event_id` apunta al evento de costo original, mismo comercio/sucursal/producto.
- Si el evento original se correlaciona con movimiento físico, el evento compensatorio referencia el movimiento compensatorio correspondiente.
- La cantidad y el valor compensados no pueden superar el evento original neto de reversiones anteriores.
- Se conserva el costo snapshot del evento original; no se recalcula con el costo actual ni se modifica la venta original.

Si la devolución fue dañada/no inventariable y no produjo movimiento/costo de entrada, no se inventa un evento de salida o reversión de costo.

## 5. Compensación del Club de Beneficios

El crédito monetario y los puntos se procesan por separado.

- Si la devolución original generó reversión de puntos, el asiento compensatorio del Club referencia el asiento original mediante `reversal_of_ledger_entry_id` y la devolución de reversión mediante la fuente tipada correspondiente.
- Se restaura únicamente la porción que todavía pueda restituirse sin violar la fecha de vencimiento original ni duplicar puntos.
- Los puntos de lotes que ya vencieron no se reactivan ni reciben una nueva fecha de vencimiento por efecto de la reversión.
- Si la devolución había generado saldo negativo por puntos ya consumidos, la reversión puede compensar esa deuda solo en la medida en que siga pendiente. No se vuelven a crear puntos si futuras acreditaciones ya absorbieron esa deuda.
- Los consumos/lotes se bloquean y concilian en la misma transacción. Se prohíbe revertir dos veces el mismo asiento o lote.
- Si no puede calcularse con exactitud la porción restituible por lote, vencimiento y compensación previa, se rechaza la reversión automática y se deriva a ajuste manual autorizado, append-only y auditado. La devolución no se convierte por ello en dinero ni se modifica el crédito monetario.

## 6. Orden transaccional y concurrencia

Se aplica la precedencia global de [CONTRATO_GLOBAL_ORDEN_LOCKS_PUBLICACION_EVENTOS_2026-12-21.md](CONTRATO_GLOBAL_ORDEN_LOCKS_PUBLICACION_EVENTOS_2026-12-21.md). Para la reversión de una devolución, la secuencia es:

1. Reclamar clave idempotente y validar contexto tenant, membresía de usuario, permisos, sucursal y estado SaaS.
2. Bloquear documentos fuente/destino y detalles conforme al rango global: venta/renglones originales, devolución original/renglones y documento de reversión/detalles, en ese orden de tipo de entidad; ordenar IDs dentro de cada rango y no invertirlo por la relación «original/compensatorio».
3. Bloquear cliente y productos maestros necesarios.
4. Bloquear inventory_balances y, cuando corresponda, product_branch_cost_state, por claves ordenadas.
5. Bloquear obligaciones, aplicaciones de cobros/crédito y asientos de customer_credit_ledger pertinentes; revalidar el saldo y el remanente no revertido.
6. Bloquear componentes de reintegro y caja/fondos, si hay efecto monetario real, respetando exclusividad por fuente.
7. Bloquear programa/membresía Club, ledger, lotes y consumos en orden FEFO.
8. Insertar documentos y asientos compensatorios, proyecciones, auditoría, notificación si corresponde y resultado idempotente.

La secuencia anterior reemplaza el orden previo que colocaba crédito/aplicaciones antes de inventario/costo. Ninguna operación puede volver a adquirir una clase anterior. La transacción confirma todos los efectos monetarios, físicos, de costo y Club aplicables o rechaza la reversión integral.

En una sola transacción:
- Insertar documento de reversión y sus renglones.
- Insertar asientos compensatorios monetarios, físicos, de costo y de puntos que correspondan.
- Actualizar proyecciones derivadas.
- Registrar autorización/auditoría y la notificación transaccional que corresponda.
- Confirmar la clave idempotente y la respuesta de dominio.

Si cualquier validación o efecto falla, se revierte todo. Un reintento con la misma clave y mismo payload devuelve el resultado persistido; misma clave con payload distinto es conflicto. Las sumas y acumulados se validan bajo locks/constraints diferibles, no con lecturas sin bloqueo.

## 7. Estados y autorización

- Solo una devolución confirmada y no totalmente revertida puede ser origen.
- Borradores se cancelan por el flujo ordinario; no requieren documento de reversión.
- La reversión confirmada es inmutable.
- La devolución original pasa a estado derivado `partially_reversed` o `reversed` según cantidades/importes netos, sin borrar su estado histórico de confirmación. Si el modelo de estados no permite ese valor, la situación se deriva desde los documentos vinculados y no se reescribe el hecho original.
- Permiso atómico específico para reversión de devolución; debe ser distinto del permiso de crear/confirmar una devolución.
- Aprobación adicional según umbral configurable/segregación de funciones. Quien solicita no debe autoaprobar cuando la política exige doble control.
- Motivo controlado obligatorio, actor, instante servidor y correlación auditables.

## 8. Constraints y claves mínimas

1. UNIQUE `(business_id,id)` en cada entidad participante.
2. FK tenant-safe y NULL-safe para comercio, cliente, venta, devolución, renglón, sucursal y actor.
3. CHECK de coherencia `document_kind` ↔ `reversal_of_sale_return_id`.
4. CHECK de fuente y signo por tipo de asiento en `customer_credit_ledger`.
5. FK autorreferente tenant/cliente-safe `reversal_of_entry_id`.
6. FK autorreferente tenant/sucursal/producto-safe `reversal_of_movement_id`.
7. FK autorreferente tenant/sucursal/producto-safe `reversal_of_event_id` en costos.
8. FK autorreferente tenant/socio-safe `reversal_of_ledger_entry_id` en puntos.
9. Unicidad parcial para impedir más de una reversión total efectiva del mismo asiento/movimiento; las reversiones parciales requieren acumulado serializado, no una unicidad simple.
10. Constraint trigger diferible o servicio transaccional para validar sumas de cantidades/importes revertidos y coherencia de todas las fuentes.
11. Índices por referencias de reversión, documentos originales, cliente, sucursal, producto y estado neto.

Los CHECK de una fila no sustituyen las restricciones agregadas entre múltiples documentos. Los triggers/servicios deben ser idempotentes y tener pruebas de concurrencia.

## 9. Casos de aceptación obligatorios

1. Revertir devolución íntegra sin crédito aplicado y con mercadería físicamente disponible: acepta todos los efectos correspondientes.
2. Revertir parcialmente un renglón: acepta solo cantidad e importe netos pendientes.
3. Dos reversiones concurrentes que exceden el saldo: solo se confirma la que respeta el saldo; la otra se rechaza.
4. Reintento idéntico: no duplica crédito, inventario, costo ni puntos.
5. Misma clave con payload distinto: conflicto.
6. Crédito aplicado a compra futura: primero debe revertirse la aplicación de manera válida; de lo contrario se rechaza.
7. Crédito consumido/no disponible: rechazo, sin sobregiro ni deuda implícita.
8. Mercadería recibida pero ya vendida/consumida/transferida: rechazo de compensación física y reversión integral; no se crea stock negativo ficticio.
9. Devolución sin recepción física: no genera movimiento de inventario/costo al revertirse.
10. Lote de puntos vigente con porción restituible: se conserva su vencimiento original.
11. Lote de puntos vencido: no se reactiva ni extiende vencimiento.
12. Puntos ya consumidos que originaron saldo negativo: se compensa solo deuda aún pendiente.
13. Deuda de puntos ya absorbida por futuras acreditaciones: no se duplica restauración; requiere revisión si el resultado no es determinable.
14. Venta mostrador sin cliente: no genera ni revierte crédito nominativo.
15. Devolución de un cliente distinto al de la venta: rechazo.
16. Reversión que referencia otro comercio, producto, sucursal, venta o renglón: rechazo.
17. Usuario sin permiso específico o sin aprobación requerida: rechazo.
18. Fallo de cualquier ledger dentro de la transacción: rollback total, sin efectos parciales.

## 10. Pendientes de implementación

- Incorporar las columnas propuestas al diccionario de ventas y reconciliar sus claves en matriz relacional e inventario RLS; no aumenta el número de entidades.
- Precisar el catálogo de estados y el mecanismo de autorización doble según la matriz de permisos.
- Alinear las FK tipadas de Club con las fuentes concretas de devolución y documento compensatorio.
- Confirmar el orden global de locks con los dominios de caja, ventas, inventario y Club.
- Diseñar constraints diferibles/triggers y probarlas con PostgreSQL real.
- Implementar pruebas automatizadas de concurrencia, idempotencia, rollback, reconstrucción de proyecciones y auditoría.

## 11. Dictamen

El contrato define una reversión documental y transaccional, total o parcial, sin borrar hechos, sin devolver efectivo, sin duplicar ledgers y sin ampliar el catálogo de entidades. La reversión integral se admite únicamente cuando los efectos monetarios, físicos, de costo y Club pueden compensarse con seguridad; de lo contrario se rechaza y se deriva a un proceso de ajuste autorizado.

Este documento no es DDL ni implementación. No se crearon tablas, migraciones, API, backend ni pruebas ejecutables.
