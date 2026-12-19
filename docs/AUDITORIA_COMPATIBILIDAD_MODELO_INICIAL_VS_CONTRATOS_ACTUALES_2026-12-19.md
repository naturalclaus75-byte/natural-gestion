# Auditoría de compatibilidad: modelo inicial vs. contratos actuales

**Fecha:** 19 de diciembre de 2026.  
**Fuente histórica:** rama `docs/modelo-datos-inicial`, documentos `docs/MODELO_DE_DATOS.md`, `docs/ARQUITECTURA.md`, `docs/REGLAS_DE_DESARROLLO.md` y `docs/RELEVAMIENTO_FUNCIONAL.md`.  
**Destino de esta auditoría:** rama `main`.  
**Estado:** cotejo documental; no es migración ni implementación.

## 1. Dictamen

El modelo inicial es un borrador útil para recuperar intención funcional, pero no es compatible en forma directa con los contratos físicos y decisiones de arquitectura más recientes. No debe copiarse a main ni usarse como fuente de DDL sin normalización y aprobación.

La rama histórica se conserva sin modificaciones. Este documento registra qué ideas se mantienen, cuáles deben reemplazarse y qué información falta.

## 2. Matriz de compatibilidad

| Área | Modelo inicial | Contrato/documentación actual | Dictamen |
|---|---|---|---|
| Precisión cantidades | `numeric(18,3)` punto de partida | Cantidades base con precisión de ledger, actualmente se reconstruyen con NUMERIC(24,9) | Obsoleto como tipo físico; no copiar |
| Precisión dinero/costos | `numeric(19,4)` | Costos unitarios documentados NUMERIC(20,6), valores de movimientos/eventos con precisiones distintas y problemas de moneda/redondeo aún abiertos | Obsoleto/incompleto; no reducir precisión |
| Inventario | Saldo disponible y reservado en `inventory_balances` | Separación de ledger físico, proyección, reservas por eventos y estado de costos por producto/sucursal | Concepto de proyección se conserva; definición de campos requiere contrato actual |
| Stock negativo | Política configurable por comercio | Flujos y regularización de stock negativo aún bloqueados por reglas monetarias/FIFO/costo provisional; alertas no sustituyen las invariantes | No reutilizar como decisión habilitante |
| Movimientos | `source_type/source_id` polimórficos | Fuentes tipadas, FKs compuestas tenant/branch/product, cardinalidades y triggers explícitos | Reemplazar el polimorfismo genérico |
| Ventas | Cabecera `sales` con tipos sale/order/gift y estados simplificados | Diccionarios físicos separan venta, pedidos, entregas, devoluciones, pagos y puentes; contratos append-only/idempotentes | No trasladar estados ni agregados sin reconciliar |
| Consumidor final | `customer_id` nullable o política explícita | Decisión funcional posterior requiere identidad explícita del consumidor final sin crear duplicados accidentales | Requiere contrato específico; NULL genérico no basta |
| Pagos/crédito | `payments` y `customer_account_entries` en modelo simple | Ledger de obligaciones, aplicaciones, cobros, créditos y compensaciones con locks/idempotencia | Esquema inicial insuficiente |
| Caja/fondos | Campos simples en pagos | Sesiones, movimientos y fondos con efecto único por componente y controles de cierre | Esquema inicial insuficiente |
| Reservas/entregas | No modeladas con detalle | Reservas por pedido/renglón, eventos append-only, remanentes, expiración, entrega y puente venta | Ausencia crítica; usar contratos actuales |
| Costos | `unit_cost` nullable en movimiento | Eventos de costo, política versionada, capas negativas y estado por sucursal; fórmula monetaria aún parcialmente bloqueada | No usar campo simple como subledger |
| Club | `loyalty_point_transactions` simple | Membresías, ledger, lotes, expiraciones, consumos FEFO, ajustes y compensaciones | Conservar el concepto de ledger, reemplazar el diseño simplificado |
| Offline | `sync_operations` mezcla cola y recepción | Cola durable de comandos, idempotencia, ACK/cursor, grants/ventana 72h y validación servidor | Separar comando local, recepción, resultado y cursor |
| Outbox | Incluido dentro de `sync_operations` | Outbox transaccional separado para efectos posteriores al commit; publicación al menos una vez e idempotencia consumidora | Separación obligatoria |
| Auditoría | `audit_log` genérico | `audit_events` y expedientes/eventos tipados según dominio; no duplicar auditoría universal | Revisar contra contrato vigente |
| Permisos | Roles y permisos iniciales simples | Catálogo de permisos, políticas de segregación versionadas, titular operativo protegido y alcance por sucursal | Reemplazar roles/permisos iniciales |
| Suscripción SaaS | Estados básicos y sección breve | Contrato comercial con gracia de 7 días, suspensión/cancelación, retención 90 días y backup/PITR definidos | Conservar dominio; actualizar reglas |
| Seguridad multiempresa | `business_id`, API y RLS | Contexto autenticado, límites de GUC, no SQL arbitrario desde clientes, RLS y pruebas de spoofing | Principios compatibles, controles posteriores más estrictos |

## 3. Precisiones y ledger cuantitativo

El tipo de una columna no debe inferirse por una precisión inicial genérica. Las cantidades físicas se normalizan a unidad base y los ledgers deben poder reconstruirse con la precisión declarada por sus contratos. La auditoría cuantitativa actual utiliza NUMERIC(24,9) para reconstrucción física; costos unitarios y valores monetarios tienen precisiones distintas.

Sigue pendiente cerrar moneda histórica, escala por moneda, precisión intermedia, reglas de redondeo y residual. No aprobar un único tipo numérico para todas las magnitudes ni convertir NUMERIC(19,4) en estándar.

## 4. Inventario: separar cuatro conceptos

1. **Movimiento físico:** evento inmutable de entrada/salida/ajuste/transferencia/devolución/producción.
2. **Saldo físico:** proyección reconstruible por comercio, sucursal y producto.
3. **Reserva:** compromiso de cantidad, separado del stock físico, con ledger de eventos y remanente.
4. **Valuación:** eventos/capas de costo y estado de costo por producto/sucursal.

El modelo inicial mezcla saldo disponible/reservado y movimiento genérico. La estructura actual separa esos contratos. La proyección no sustituye la fuente histórica.

## 5. Ventas, crédito, cobros y caja

No trasladar el esquema inicial de `sales`/`payments`/`customer_account_entries` como tres tablas suficientes. Los contratos posteriores distinguen documentos, obligaciones, pagos, aplicaciones, movimientos de caja/fondos, devoluciones y compensaciones. Las relaciones deben preservar tenant, sucursal, fuente y cardinalidad.

La conversión de entrega exige coordinación transaccional de entrega probatoria, venta, puente, consumo de reserva e inventario/costos. Los efectos internos que el contrato declara atómicos no deben posponerse a un worker outbox.

## 6. Club y lotes

El ledger de puntos es un concepto válido y se conserva. Sin embargo, no alcanza con sumar transacciones para soportar vencimiento y canje concurrente. El diseño actual necesita lotes acreditados, consumo FEFO, movimientos de expiración y reversión compensatoria vinculados a fuentes. No se deben reconstruir lotes históricos ficticios a partir de un saldo agregado sin una política explícita de migración.

## 7. Sincronización y outbox: dos límites distintos

- La cola offline del dispositivo conserva comandos pendientes del usuario.
- El servidor recibe, autentica, valida, aplica o rechaza esos comandos y persiste el resultado idempotente.
- El outbox transaccional registra hechos ya confirmados que deben comunicarse a sistemas externos o consumidores posteriores.

No compartir una única tabla/estado para los tres límites. Cursor de descarga, ACK local, idempotencia del comando y lease del worker son mecanismos distintos.

## 8. Elementos históricos que se conservan como intención

- SaaS multiempresa, multiusuario y multisucursal.
- PostgreSQL central y API autenticada.
- Aplicación web y Android offline-first.
- Separación entre cliente comercial y usuario de acceso.
- Movimientos inmutables y compensaciones en lugar de borrado financiero.
- Snapshot histórico de precio/descripción de renglón.
- Pagos parciales y múltiples medios.
- Trazabilidad, idempotencia y pruebas de aislamiento.
- Almacenamiento privado de archivos y separación de Natural Claus.

Estas ideas son compatibles en nivel conceptual, pero deben implementarse con los contratos actuales.

## 9. Acciones de saneamiento documental

1. Mantener la rama histórica intacta.
2. Marcar `docs/MODELO_DE_DATOS.md` como referencia histórica no normativa cuando se integre el índice documental.
3. Mantener como normativos los diccionarios físicos y decisiones actuales de `main`.
4. Para cada entidad del modelo inicial, mapear a uno o varios agregados actuales antes de cualquier DDL.
5. No copiar campos polimórficos, estados genéricos, precisiones numéricas ni relaciones de caja/Club sin contrato físico.

## 10. Bloqueos

Esta auditoría no resuelve las fórmulas monetarias pendientes, el orden global real de locks, el contrato físico definitivo del outbox ni la implementación de procedimientos. Tampoco valida datos de producción ni realiza migración.

**No se generó DDL, no se modificó PostgreSQL, no se alteró la rama histórica y no se ejecutaron pruebas. M06 continúa bloqueado.**
