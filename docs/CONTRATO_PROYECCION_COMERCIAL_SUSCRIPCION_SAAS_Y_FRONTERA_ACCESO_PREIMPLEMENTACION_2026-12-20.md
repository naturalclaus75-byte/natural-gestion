# Contrato de proyección SaaS visible al comercio y frontera de acceso — preimplementación

**Fecha:** 20/12/2026  
**Estado:** contrato lógico de lectura y seguridad; no define endpoints concretos ni acredita implementación.  
**Ámbito:** información contractual que la plataforma puede exponer a usuarios autorizados del comercio.

## 1. Objetivo y principio de seguridad

El comercio necesita consultar su plan, estado de servicio, período vigente, avisos contractuales y documentos propios. Esa necesidad no justifica acceso SQL directo a las entidades del plano de control SaaS.

La plataforma mantiene autoridad sobre suscripciones, períodos, cargos, pagos, aplicaciones, eventos, grants y retención. El comercio recibe una **proyección de lectura** construida por servicios autenticados y autorizados. Las tablas G/H y los procesos G/X no se exponen directamente al runtime comercial.

La proyección no es una fuente de verdad contractual ni permite mutaciones. Toda acción que cambie contrato, pago, cancelación, usuarios o dispositivos pasa por un comando específico, autorización server-side y auditoría.

## 2. Contexto de autorización

Cada consulta debe derivar el comercio desde la identidad autenticada y sus membresías vigentes. No aceptar business_id, branch_id, rol ni alcance privilegiado como autoridad aportada por el cliente.

Validaciones obligatorias:
1. Sesión autenticada y no revocada.
2. Membresía vigente en el comercio solicitado, resuelta desde el servidor.
3. Permiso específico de lectura contractual/documental, no inferido de una lectura genérica de ventas o configuración.
4. Alcance de comercio; una sucursal no puede consultar contratos de otro comercio ni ampliar el alcance de la membresía.
5. Estado de seguridad y suspensión de cuenta considerados por el servicio.
6. Auditoría de acceso a documentos sensibles y de operaciones de exportación/descarga.
7. Respuesta mínima necesaria; no incluir secretos, credenciales, payloads externos ni datos de instrumentos de pago.

La pertenencia al rol titular_operativo no implica permisos platform.* o security.*. Ningún usuario comercial obtiene privilegios de soporte, conciliación o administración de plataforma por consultar su propia suscripción.

## 3. Proyecciones lógicas

Los nombres siguientes describen contratos de datos, no tablas, vistas ni endpoints físicos aprobados.

### 3.1 Resumen contractual del comercio

Puede incluir:
- identificador opaco de suscripción;
- nombre/código comercial del plan y versión contratada;
- estado principal de servicio;
- fecha/hora de inicio y fin del período actual;
- indicación de renovación automática si esa modalidad está aprobada;
- existencia de cancelación programada y fecha efectiva;
- estado de acceso derivado: operación normal, gracia, solo lectura o retención;
- motivo de restricción expresado en código público estable y texto seguro;
- instante de actualización de la proyección y versión de contrato/política.

No debe incluir:
- identificadores internos de roles/servicios de plataforma;
- claves de idempotencia internas, IDs de proveedor ni hashes de payload;
- eventos internos completos, notas de soporte o datos de otros comercios;
- reglas antifraude, señales internas de riesgo ni información de credenciales.

### 3.2 Prestaciones y límites efectivos

Puede incluir el conjunto de prestaciones efectivas, límites contratados y versión snapshot que rige al comercio. El cálculo se hace server-side a partir del período/plan aplicable, nunca combinando de manera implícita el plan actual del catálogo con snapshots históricos.

No se exponen límites internos de plataforma, cuotas operativas globales ni umbrales de riesgo que no formen parte de la oferta comercial.

### 3.3 Resumen de documentos y cobranza

Puede incluir documentos emitidos al comercio, referencia segura para abrir/descargar, fechas relevantes, estado documental y situación de cobranza derivada.

Importes, moneda, impuestos, saldo y datos del emisor solo se exponen cuando la política monetaria y fiscal correspondiente esté aprobada y el documento fuente esté emitido/validado. Hasta entonces, no simular importes ni presentar documentos internos como comprobantes fiscales.

La lista de documentos se filtra por comercio contractual en servidor. La descarga exige permiso específico y URL de acceso temporal o mecanismo equivalente; nunca se entrega una ruta pública permanente por defecto.

### 3.4 Resumen de pagos

Puede mostrar estados internos normalizados necesarios para explicar una cobranza: pendiente, confirmado, conciliado, aplicado, rechazado o en revisión, según el catálogo final.

No se muestran tokens, credenciales, datos completos de tarjetas/cuentas, payloads de webhooks, firmas, IDs externos innecesarios ni datos de otros pagadores. El proveedor y la cuenta de cobro permanecen abstraídos.

Una autorización o pago pendiente no se presenta como pago aplicado ni como reactivación confirmada. La proyección refleja la decisión contractual server-side, no infiere acceso a partir de un mensaje del proveedor.

### 3.5 Avisos contractuales

Puede incluir avisos dirigidos al comercio, fecha de emisión, vencimiento relevante, severidad funcional y estado de lectura si la política lo contempla. Se filtra por destinatario autorizado y versión de aviso.

No se exponen notificaciones de otros usuarios, intentos internos de entrega, contenido técnico del canal ni colas de reintentos.

## 4. Comandos separados de las consultas

Las consultas de proyección son de solo lectura. Las acciones requieren comandos separados, cada uno con autorización y validación propia:

| Comando lógico | Condiciones mínimas |
|---|---|
| Solicitar cancelación | Permiso contractual específico; confirmar alcance, fecha efectiva y consecuencias; idempotencia |
| Retirar cancelación programada | Solo antes de la fecha efectiva; no borra solicitud histórica ni regulariza deuda |
| Solicitar cambio de plan | Permiso específico; nueva versión/oferta disponible; efecto temporal/prorrateo pendiente de decisión comercial |
| Descargar documento | Permiso de descarga; documento pertenece al comercio; URL temporal o streaming autorizado |
| Solicitar revisión de pago | Permiso de consulta/gestión definido; adjuntar referencia segura, sin permitir alterar estados de conciliación |
| Gestionar usuarios/dispositivos | Flujos de membresía y dispositivo separados, con permisos propios |

Ningún comando de comercio puede marcar pago como confirmado/conciliado, alterar período, modificar factura emitida, reactivar suscripción por sí mismo, cambiar grants de plataforma ni eliminar eventos históricos.

## 5. Consistencia y caché

1. La proyección se calcula desde hechos autoritativos del plano de control.
2. Cada respuesta incluye un instante de cálculo y una versión/identificador de revisión que permita detectar datos desactualizados.
3. Las decisiones de autorización y escritura no se toman desde caché del cliente.
4. Una caché de lectura debe tener invalidación/TTL definido por la política operativa y no puede prolongar acceso más allá de una suspensión contractual.
5. La app Android puede mostrar la última proyección conocida, claramente identificada como no actual; no puede convertirla en autorización nueva.
6. Offline conserva la regla existente: grant emitido por servidor, vigencia máxima de 72 horas desde confirmación server-side y validación posterior operación por operación. La proyección de suscripción no sustituye al grant.
7. Si no se puede verificar el estado necesario para una operación online, se aplica la política fail-closed correspondiente; no se presume estado activo.

## 6. Auditoría y privacidad

Registrar como mínimo: actor autenticado, comercio resuelto, permiso evaluado, tipo de proyección/comando, recurso afectado, resultado, instante server-side y correlation ID interno. Para documentos/descargas registrar acceso y motivo cuando corresponda.

No registrar secretos, tokens, credenciales, PAN completo, CVV ni payloads íntegros de proveedor. La retención de auditoría y documentos debe respetar el calendario legal que se apruebe; no inferir borrado automático por la retención operativa de 90 días.

El soporte de plataforma usa acceso JIT separado, temporal, con caso, motivo, aprobador, alcance y auditoría. La proyección comercial nunca es una vía de soporte privilegiado.

## 7. Errores y respuestas seguras

- Recurso ajeno al comercio: responder como no disponible/no autorizado sin confirmar datos de existencia de otro tenant.
- Membresía revocada o permiso insuficiente: denegar; no degradar a un rol más amplio.
- Suscripción suspendida: devolver el estado público de solo lectura/exportación conforme política; bloquear comandos de escritura.
- Proyección atrasada: marcar antigüedad; no emitir autorización contractual desde ese dato.
- Documento inexistente o fuera de alcance: respuesta indistinguible de recurso no autorizado cuando revelar existencia sea sensible.
- Servicio de control no disponible: no habilitar nuevas escrituras por fallback de caché.

## 8. Criterios de aceptación

- [x] Lectura comercial mediante proyección; sin acceso SQL directo a G/H/GX.
- [x] Tenant derivado de identidad/membresía server-side.
- [x] Permisos específicos separados para lectura, descarga, cancelación y cambio de plan.
- [x] Datos sensibles de pago y proveedor excluidos.
- [x] Proyección separada de comandos y de autoridad contractual.
- [x] Caché no puede extender autorización ni sustituir grants offline.
- [ ] Mapear permisos lógicos al catálogo físico definitivo.
- [ ] Definir contratos API, autenticación, rate limits, esquemas de respuesta y observabilidad.
- [ ] Materializar GRANT/REVOKE, RLS/FORCE RLS, vistas/funciones y pruebas con roles runtime reales.
- [ ] Definir política de TTL/invalidez de caché y disponibilidad del servicio de control.
- [ ] Aprobar efectos y temporalidad de cambio de plan/prorrateo.
- [ ] Aprobar retención legal de documentos y auditoría.

## 9. Bloqueantes y decisiones no inferidas

La especificación puede avanzar sin proveedor de pagos. Siguen pendientes las decisiones de moneda/fiscalidad/documentos, proveedor, calendario de renovación, esquema PostgreSQL real, permisos físicos, RLS/roles, caché operativa, retención legal y política comercial de cambios de plan.

No se inventan endpoints, códigos de permiso definitivos, nombres de tablas/vistas, TTL, garantías de disponibilidad ni formatos de URL firmada.

## 10. Estado de implementación

Este documento define un contrato lógico de proyección y frontera de acceso. No crea endpoints, vistas, funciones, tablas, roles, grants, políticas RLS, tokens ni mecanismos de descarga. No se conectó PostgreSQL ni se ejecutaron pruebas. M06 continúa bloqueado.
