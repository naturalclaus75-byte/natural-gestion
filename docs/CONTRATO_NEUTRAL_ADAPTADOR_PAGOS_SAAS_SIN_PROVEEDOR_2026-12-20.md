# Contrato neutral del adaptador de pagos SaaS — sin proveedor seleccionado

**Fecha:** 20/12/2026  
**Decisión:** el proveedor de pagos se difiere expresamente. No se selecciona ni se presupone uno.  
**Estado:** contrato de arquitectura independiente del proveedor; no es integración, DDL, API desplegada ni aprobación de M06.

## 1. Decisión registrada

La selección del proveedor de cobros de suscripciones SaaS se realizará más adelante. Esta decisión no detiene el diseño del núcleo contractual, la gestión de períodos, los estados de facturas, las reglas de conciliación ni la arquitectura de integración.

Hasta que exista una elección explícita:
- no se incorporan SDK, endpoints, webhooks, nombres de estados ni campos específicos de un proveedor;
- no se crean cuentas, credenciales, secretos ni configuración productiva;
- no se asume que autorización equivale a captura/recepción;
- no se aprueba una tabla inbox específica ni se duplica una inbox genérica sin cotejar infraestructura;
- el adaptador queda como puerto de arquitectura, sin implementación concreta.

La decisión pendiente sí bloquea la integración automatizada real, pruebas de contrato con sandbox, recepción de webhooks del proveedor y conciliación automática específica. No bloquea las reglas provider-neutral ni el diseño de estados internos.

## 2. Separación de responsabilidades

El dominio SaaS es dueño de:
- suscripción y su estado contractual;
- períodos y cargos exigibles;
- documentos de facturación y sus estados;
- asignación de pagos a cargos;
- política de gracia, suspensión y reactivación;
- auditoría, idempotencia y conciliación interna.

El adaptador externo solo traduce el protocolo de un proveedor al contrato interno:
- iniciar una solicitud de cobro cuando el flujo comercial lo autorice;
- consultar o recibir el resultado externo;
- verificar autenticidad y contexto del evento;
- normalizar estados y referencias externas;
- comunicar hechos observados al servicio interno de pagos;
- solicitar conciliación, nunca modificar por sí mismo la suscripción.

El proveedor externo no decide el estado contractual de NaturalGestion. El servicio de suscripciones calcula el efecto contractual a partir de hechos internos confirmados y aplicados.

## 3. Contrato lógico neutral

### 3.1 Solicitud de cobro

Entrada lógica:
- identificador interno idempotente de la solicitud;
- comercio contractual y suscripción;
- cargo/período exigible;
- importe y código de moneda, una vez aprobados por política monetaria;
- concepto/descriptor interno;
- URL/canal de retorno solo si el flujo elegido lo requiere;
- metadatos mínimos de correlación, sin datos sensibles innecesarios.

Salida lógica:
- identificador interno de intento;
- referencia externa opaca, si ya existe;
- estado normalizado inicial;
- fecha server-side;
- instrucciones de continuación que no contengan secretos persistentes.

No se fijan nombres de campos físicos ni se permite que la respuesta externa altere importes o moneda del cargo interno.

### 3.2 Hechos externos normalizados

El adaptador puede informar hechos tipados, por ejemplo:
- solicitud iniciada;
- autorización observada;
- captura/recepción confirmada;
- rechazo;
- expiración;
- reverso;
- reembolso;
- contracargo;
- disputa abierta/cerrada.

Estos hechos no son equivalentes. En particular:
- autorización no equivale a dinero recibido;
- evento recibido no equivale a evento autenticado;
- evento autenticado no equivale a pago identificado;
- pago identificado no equivale a pago conciliado;
- pago conciliado no equivale a aplicación contabilizada;
- ningún estado externo reactiva directamente una suscripción.

### 3.3 Servicio interno de conciliación

El servicio interno valida:
1. comercio contractual, suscripción y cargo esperado;
2. proveedor, cuenta y ambiente habilitados cuando se elija proveedor;
3. referencia externa y correlación idempotente;
4. autenticidad y versión del evento;
5. importe, moneda, estado efectivo y evidencia autoritativa;
6. duplicados, eventos fuera de orden y conflictos de hash;
7. disponibilidad de pago y saldo exigible;
8. aplicación transaccional a factura/cargo;
9. efecto contractual posterior, si corresponde.

Solo una operación confirmada, conciliada y aplicada suficientemente puede regularizar la deuda y habilitar la reactivación conforme a la matriz de estados.

## 4. Interfaz lógica del puerto

La interfaz debe expresar capacidades, no copiar la API de un proveedor:

- `create_payment_intent(command, idempotency_key)`
- `get_payment_status(external_reference)`
- `verify_incoming_event(headers, raw_body, account_context)`
- `normalize_incoming_event(verified_event)`
- `request_refund(command, idempotency_key)` — solo cuando la política de reembolsos y documentos compensatorios esté aprobada.
- `verify_reconciliation_evidence(reference)` — mediante evidencia del proveedor o conciliación manual autorizada.

Los nombres anteriores son operaciones conceptuales de interfaz, no nombres de endpoints, funciones SQL ni API pública aprobada. La implementación concreta podrá adaptar nombres, capacidades y flujos del proveedor elegido.

No todos los proveedores implementarán todas las capacidades. El adaptador debe declarar capacidades soportadas; el dominio no debe simular una capacidad ausente.

## 5. Idempotencia, eventos y seguridad

- Cada comando saliente posee clave idempotente interna estable.
- Cada evento entrante se identifica por proveedor + cuenta + ambiente + ID externo cuando se elija proveedor.
- Mismo identificador y mismo hash: devolver resultado ya registrado.
- Mismo identificador y hash diferente: conflicto/cuarentena, alerta y revisión; nunca sobrescribir.
- Validar firma/autenticidad, cuenta, ambiente, emisor, estructura y referencias antes de producir efectos.
- Persistir la recepción de forma durable antes de confirmar aceptación al emisor, si el protocolo del proveedor lo permite.
- Tolerar duplicados, reintentos y eventos fuera de orden.
- No almacenar secretos, PAN completo, CVV ni credenciales de autenticación.
- Secretos del proveedor, cuando se contrate, se guardan fuera del repositorio y se administran mediante un gestor de secretos.
- Las llamadas externas ocurren fuera de transacciones que mantienen locks de dominio.
- Efectos posteriores se publican mediante outbox común, si se confirma su implementación física; consumidores idempotentes, entrega at-least-once.

## 6. Estados internos y transición contractual

El dominio conserva su máquina de estados propia. Los estados externos se normalizan a hechos de pago, pero no se reflejan uno a uno en `subscriptions.status`.

La transición contractual se ejecuta solo después de:
- confirmación autoritativa de recepción/captura;
- conciliación de importe, moneda, cuenta/ambiente y referencia;
- aplicación suficiente a deuda exigible;
- validación transaccional de las reglas de gracia/suspensión y del período.

Los reembolsos, reversos y contracargos generan hechos compensatorios y evaluación contractual posterior; no borran el pago ni los eventos históricos.

## 7. Criterios de aceptación del adaptador futuro

Cuando se elija proveedor, la integración no se acepta hasta demostrar:
1. sandbox y credenciales segregados de producción;
2. autenticidad de notificaciones entrantes;
3. idempotencia de comandos y eventos;
4. eventos duplicados, tardíos y fuera de orden;
5. discrepancias de importe/moneda/cuenta/referencia;
6. autorización sin captura y captura efectiva;
7. fallos de red, timeouts, reintentos y consulta de estado;
8. conciliación automática y procedimiento manual autorizado;
9. reembolso, reverso y contracargo, si están soportados;
10. trazabilidad, observabilidad, alertas y rotación de secretos;
11. ausencia de acceso del proveedor o runtime comercial a tablas G/H/G/X;
12. pruebas de no reactivación hasta pago confirmado, conciliado y aplicado.

## 8. Decisiones que siguen abiertas y no se inventan

Este contrato no decide:
- proveedor, cuenta, país, moneda ni ambiente;
- medios de pago, cuotas, comisiones ni calendario de liquidación;
- captura automática/manual y expiración de autorizaciones;
- reembolsos, disputas, contracargos y política de riesgo;
- emisor legal, régimen fiscal, numeración ni documentos compensatorios;
- moneda contractual de plataforma, precisión, redondeo y prorrateo;
- inbox/outbox físico, motor de jobs y almacenamiento de payload;
- retención legal de eventos y evidencia.

Estas decisiones deberán resolverse con el proveedor y responsables comerciales/legales, sin alterar el núcleo contractual.

## 9. Estado de implementación

No hay proveedor elegido ni adaptador implementado. No se crearon endpoints, SDK, webhooks, secretos, tablas, migraciones ni procesos de conciliación. No se ejecutó PostgreSQL. Este contrato reduce acoplamiento y permite continuar el diseño provider-neutral; no habilita cobros reales ni M06.
