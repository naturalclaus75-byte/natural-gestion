# Especificación neutral del núcleo contractual y períodos SaaS — pre-DDL

**Fecha:** 20/12/2026  
**Estado:** especificación lógica; no es DDL, migración, implementación ni aprobación de M06.  
**Ámbito:** contrato plataforma–comercio, períodos mensuales, renovación, cargos exigibles y dimensiones de estado.  
**Pagos:** independiente del proveedor; no selecciona ni presupone uno.

## 1. Propósito y límites

Consolida el contrato lógico mínimo que debe preservarse antes de convertirlo en columnas y constraints. Complementa el diccionario físico, la matriz de transiciones, la auditoría integral de conciliación, el cierre de seguridad y el contrato neutral del adaptador.

No define tipos PostgreSQL, nombres físicos definitivos, precisión monetaria, moneda, redondeo, impuestos, numeración documental, zona horaria contractual ni algoritmo calendario para anclajes en días 29–31. Tampoco acredita que las entidades estén implementadas.

## 2. Entidades y autoridad

| Entidad lógica | Autoridad y responsabilidad | Mutabilidad |
|---|---|---|
| Plan y versión publicada | Plataforma; catálogo de prestaciones, límites y precio ofertado | Versión publicada inmutable; los cambios crean versión nueva |
| Suscripción | Plataforma; contrato vigente asociado a un comercio | Proyección de estado mutable solo por transición validada; historia append-only |
| Período | Plataforma; intervalo contratado y snapshot de plan/precio/prestaciones | Inmutable una vez iniciado; corrección mediante hecho compensatorio documentado |
| Cargo exigible | Plataforma; obligación económica asociada a período/concepto | Creación por flujo autorizado; no se recalcula retroactivamente |
| Factura/documento | Emisor/plataforma según régimen pendiente | Documento emitido inmutable; corrección mediante documento compensatorio |
| Pago | Plataforma; recepción de fondos y evidencia | Hecho confirmado inmutable; reversos/contracargos son hechos compensatorios |
| Aplicación | Plataforma; asignación de importe disponible a cargo | Registro transaccional; reversión por compensación, nunca borrado |
| Evento contractual | Servicio de suscripciones | Append-only; secuencia por suscripción |
| Intención de cancelación | Plataforma; solicitud y fecha efectiva prevista | Dimensión separada del estado principal; cada solicitud/retirada deja evento |

Los pagos SaaS no pertenecen a cajas, cuentas corrientes, créditos ni ledgers comerciales de los comercios. El business_id identifica la contraparte contractual, pero no otorga acceso tenant directo a entidades G/H.

## 3. Atributos semánticos por entidad

Los siguientes son atributos candidatos, no nombres de columnas aprobados.

### 3.1 Plan y versión publicada

- Identidad estable y código comercial no reutilizable.
- Número/identificador de versión.
- Estado de publicación y vigencia de oferta.
- Precio, código de moneda y periodicidad, sujetos a política monetaria aprobada.
- Prestaciones y límites versionados con representación estructurada validable.
- Fecha/hora de publicación y actor de plataforma.
- Referencia a versión anterior cuando corresponda.

Invariantes:
1. Una versión publicada no se modifica ni elimina.
2. Un período conserva la versión exacta contratada aunque el catálogo cambie.
3. La retirada de una versión impide nuevas contrataciones, pero no invalida contratos existentes.

### 3.2 Suscripción

- Identidad de suscripción y comercio contractual.
- Versión de plan vigente para nuevas condiciones.
- Estado principal de servicio.
- Fecha/hora de alta, activación y última transición.
- Referencia al período actual, si existe.
- Origen de alta y actor/servicio responsable.
- Versión de política contractual aplicada.
- Clave idempotente de alta/transición.

Invariantes:
1. La suscripción pertenece al comercio, no a una sucursal.
2. Un comercio no mantiene dos suscripciones operativas superpuestas, salvo decisión comercial explícita futura.
3. El estado principal expresa disponibilidad del servicio, no estado de pago ni intención de cancelar.
4. Cada transición valida estado origen, precondiciones, actor autorizado y versión esperada.
5. Misma clave idempotente y mismo hash devuelve el resultado previo; misma clave con contenido distinto se rechaza y audita.
6. Actualización de proyección e inserción del evento son atómicas.

### 3.3 Período contractual

- Identidad y número secuencial dentro de la suscripción.
- Comercio y suscripción de pertenencia.
- Versión de plan y snapshots de prestaciones/límites.
- Inicio inclusivo y fin exclusivo.
- Zona horaria/regla de calendario efectivamente aplicada.
- Anclaje contractual original y regla de renovación.
- Precio, moneda y periodicidad snapshot, una vez aprobada la política monetaria.
- Instantes server-side de creación, emisión y activación.
- Estado de ciclo/facturación, separado del estado de servicio.

Invariantes:
1. Intervalo semiabierto [starts_at, ends_at), con inicio anterior al fin.
2. No hay solapamiento de períodos para un mismo comercio.
3. El período siguiente comienza en el límite definido del anterior; no se deriva sumando una cantidad fija de días.
4. Renovar crea un período nuevo; no modifica el histórico.
5. Los snapshots sobreviven a cambios o retiro del plan.
6. Los límites se evalúan contra la versión snapshot, no contra el catálogo mutable actual.
7. Regla exacta para anclajes 29–31 y zona horaria/corte siguen bloqueadas para DDL.

### 3.4 Cargo y documento de facturación

- Identidad del cargo y período/concepto de origen.
- Comercio deudor y sujeto emisor.
- Fechas de emisión, exigibilidad y vencimiento.
- Importe, moneda, desgloses tributarios y redondeo solo con política aprobada.
- Estado documental independiente del saldo cobrado.
- Relación con factura y documentos compensatorios.
- Snapshot de descripción, plan y período facturado.

Invariantes:
1. La emisión documental no cambia por pagos posteriores.
2. El saldo de cobranza deriva de cargos, aplicaciones y compensaciones; no reemplaza el estado legal/documental.
3. No se emite documento fiscal ni se asigna numeración hasta definir jurisdicción, emisor, régimen y secuencia.
4. No se inventan importes, impuestos ni monedas por inferencia.
5. Una corrección posterior utiliza documento compensatorio cuando la política legal/documental lo exija.

### 3.5 Pago y aplicación

El pago conserva por separado recepción externa, autenticación, identificación, confirmación de fondos, conciliación y aplicación. Ninguna etapa se deduce automáticamente de otra.

La aplicación conserva pago de origen, cargo/factura de destino, importe, moneda, instante, actor/servicio, clave idempotente y evidencia de conciliación.

Invariantes:
1. La suma aplicada no supera el importe disponible del pago.
2. La suma aplicada no supera el saldo exigible del cargo.
3. Pago y cargo pertenecen al mismo ámbito contractual y moneda.
4. Aplicación y actualización de saldo derivado son atómicas y serializadas bajo concurrencia.
5. Remanente no aplicado permanece en el plano de control de plataforma; no se convierte automáticamente en crédito comercial del tenant.
6. Reembolso, reverso y contracargo no borran pago ni aplicación originales.
7. La selección del proveedor no altera estas reglas neutrales.

## 4. Dimensiones de estado: no colapsar

| Dimensión | Ejemplos | Qué gobierna |
|---|---|---|
| Estado principal de suscripción | pending_activation, active, grace_period, suspended_nonpayment, cancelled_read_only, retention_expired, closed | Capacidad del comercio para operar |
| Intención de cancelación | no solicitada, programada, retirada, efectiva | Intención contractual y fecha futura |
| Estado del período | programado, vigente, finalizado, compensado | Intervalo contratado |
| Estado documental | borrador, emitido, anulado/compensado según régimen | Validez y ciclo del documento |
| Situación de cobranza | sin saldo, pendiente, parcialmente cubierto, cubierto, disputado/compensado | Saldo derivado |
| Estado del pago | recibido, autenticado, identificado, confirmado, conciliado, aplicado, rechazado, revertido/disputado | Evidencia del dinero y su destino |

Una suscripción puede estar suspendida por impago y tener cancelación programada simultáneamente. La suspensión prevalece para permisos de escritura. Retirar cancelación no borra el evento ni regulariza deuda. La cancelación efectiva no convierte deuda impaga en pagada.

## 5. Reglas temporales y vencimientos

1. Acceso, vencimiento y suspensión se calculan con reloj de servidor.
2. Se conservan instante exacto de vencimiento, comienzo/fin de gracia e instante efectivo de suspensión.
3. La gracia aprobada es de siete días corridos; durante ella se mantiene operación normal.
4. La suspensión ocurre al finalizar la gracia si la deuda exigible sigue sin regularizarse.
5. Pago pendiente, autorizado o solo autenticado no evita suspensión; debe alcanzar confirmación, conciliación y aplicación suficiente.
6. Los períodos son semiabiertos; la frontera debe ser única y coherente en API, jobs y base.
7. Zona horaria contractual y regla de renovación para meses cortos no están aprobadas; no deben inferirse ni codificarse.

## 6. Contrato de transición

Cada comando valida en una unidad lógica: identidad de suscripción/comercio; estado esperado y versión de concurrencia; precondición temporal server-side; cargo y evidencia de pago cuando aplique; permiso del actor/servicio; idempotencia y hash; ausencia de solapamiento; inserción append-only del evento; actualización de proyección; y outbox transaccional para efectos externos posteriores al commit.

Los efectos externos (correo, push, proveedor de pago y notificación) se despachan después del commit con reintentos e idempotencia. Su fallo no revierte el hecho contractual.

## 7. Secuencia lógica de renovación

1. Identificar contrato y período vigente con control de concurrencia.
2. Comprobar que la suscripción no está cerrada y que la cancelación no impide renovar.
3. Resolver versión de plan aplicable según política contractual.
4. Calcular siguiente límite con regla calendario aprobada (bloqueada para días 29–31 y zona horaria).
5. Crear período nuevo sin modificar el anterior.
6. Crear cargo/documento solo según política monetaria y fiscal aprobada.
7. Iniciar cobro mediante puerto neutral, sin dependencia de proveedor concreto.
8. Registrar eventos y outbox en la transacción interna.
9. Confirmar acceso conforme al estado contractual; una autorización o pago pendiente no acredita renovación pagada.

Mientras falte la regla calendario, la renovación automática no puede declararse lista para producción.

## 8. Criterios de aceptación documental

- [x] Estado de servicio separado de cancelación, período, documento y cobranza.
- [x] Planes publicados y períodos con snapshots inmutables.
- [x] Renovación como período nuevo, no mutación histórica.
- [x] Gracia de siete días corridos y decisión server-side.
- [x] Reactivación condicionada a pago confirmado, conciliado y aplicado suficientemente.
- [x] Factura emitida separada de saldo de cobranza.
- [x] Pagos SaaS fuera de ledgers comerciales tenant.
- [x] Idempotencia y concurrencia como precondiciones.
- [ ] Definir zona horaria contractual y frontera exacta de corte.
- [ ] Aprobar regla calendario para anclajes 29–31 y período inicial.
- [ ] Aprobar moneda, precisión, redondeo e impuestos.
- [ ] Definir emisor, jurisdicción, régimen, numeración y documentos compensatorios.
- [ ] Completar matriz física de columnas, constraints, índices y claves compuestas sobre esquema/migraciones reales.
- [ ] Cerrar roles, grants, RLS, vistas y funciones contra esquema real.
- [ ] Implementar y ejecutar pruebas PostgreSQL de concurrencia, idempotencia y transiciones.

## 9. Bloqueantes y alcance que sí puede continuar

Bloquean materialización física/producción: zona horaria/corte; anclaje 29–31; período inicial; política monetaria; política fiscal/documental; esquema ejecutable y claves reales; inbox durable y motor de jobs; matriz de seguridad materializada; evidencia offline y cierre de retención.

No bloquean diseño neutral: proveedor, SDK, webhooks y credenciales específicos. El proveedor permanece diferido por decisión del responsable; el núcleo no debe acoplarse a su selección.

## 10. Estado de implementación

Entrega exclusivamente lógica y documental. No crea tablas, columnas, índices, constraints, funciones, roles, políticas RLS, endpoints, workers ni adaptadores. No se conectó ni ejecutó PostgreSQL. No se ejecutaron pruebas. M06 continúa bloqueado.
