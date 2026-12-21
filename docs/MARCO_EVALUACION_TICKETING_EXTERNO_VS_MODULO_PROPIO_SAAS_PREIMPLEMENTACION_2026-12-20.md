# Marco de evaluación de ticketing externo frente a módulo propio — NaturalGestion

**Fecha:** 20/12/2026  
**Estado:** criterios de decisión previos; no se seleccionó proveedor ni se aprobó construir un módulo propio.  
**Ámbito:** atención de casos comerciales y solicitudes de revisión de pagos de la suscripción SaaS.

## 1. Propósito

Evitar construir un sistema de tickets redundante o integrar un proveedor que no pueda cumplir el aislamiento multi-tenant, la confidencialidad, la trazabilidad y la segregación financiera requeridos por NaturalGestion.

La decisión compara dos alternativas:
- integrar una plataforma corporativa de casos/tickets existente;
- implementar un módulo propio de atención de casos.

No se presupone que exista una herramienta externa ni que el repositorio permita descubrir contratos, cuentas o sistemas utilizados fuera de GitHub.

## 2. Condiciones eliminatorias

Una alternativa queda descartada si no puede demostrar todos estos puntos:

1. **Aislamiento tenant:** ningún comercio puede consultar, buscar, enumerar o inferir casos, adjuntos, usuarios ni pagos de otro comercio.
2. **Confidencialidad por campo/contenido:** separar mensajes públicos, notas internas, datos financieros sensibles y adjuntos.
3. **Autorización granular:** roles de plataforma separados de miembros tenant; lectura y escritura diferenciadas; acceso JIT para contenido sensible.
4. **Auditoría verificable:** historial no destructivo de lectura privilegiada, cambios, asignaciones, mensajes, exportaciones y adjuntos.
5. **Integridad e idempotencia:** API y webhooks con claves estables, detección de duplicados y conflictos por mismo identificador con payload divergente.
6. **Control financiero:** el sistema de tickets no puede confirmar pagos, conciliar, reembolsar, alterar cargos ni reactivar suscripciones por resolver un caso.
7. **Adjuntos seguros:** almacenamiento privado, inspección antimalware, cuarentena, URLs temporales y trazabilidad de descargas.
8. **Retención y residencia:** capacidad de cumplir retención por clase de dato, legal hold, borrado verificable y residencia/región aprobada.
9. **Portabilidad:** exportar expedientes, mensajes, eventos, metadatos y adjuntos en formato utilizable sin perder trazabilidad.
10. **Operabilidad:** disponibilidad, recuperación, gestión de incidentes, control de accesos de operadores y evidencia contractual suficiente.

Una promesa comercial o una casilla de configuración no sustituye pruebas de aislamiento y autorización.

## 3. Matriz comparativa

| Criterio | Ticketing externo | Módulo propio |
|---|---|---|
| Tiempo inicial | Puede reducir construcción si APIs y controles ya cumplen | Mayor esfuerzo de producto, backend, seguridad y operación |
| Aislamiento multi-tenant | Debe probarse en el plan/licencia concreta y configuración | Control directo, pero responsabilidad completa de diseño y pruebas |
| Modelo de permisos | Mapear roles externos a capacidades canónicas sin confiar en nombres de rol | Implementar catálogo, principales y evaluación server-side |
| Mensajes públicos/privados | Verificar separación real en API, búsqueda, exportación y notificaciones | Implementar visibilidad explícita y pruebas de no filtración |
| Adjuntos | Verificar storage, antimalware, residencia, URLs y borrado | Integrar y operar almacenamiento seguro y escaneo |
| Auditoría | Comprobar granularidad, inmutabilidad, retención y exportación | Definir eventos, almacenamiento append-only y monitoreo |
| Webhooks e idempotencia | Depende de capacidades y límites del proveedor | Diseñar inbox/outbox y consumidores idempotentes |
| Portabilidad y dependencia | Riesgo de lock-in, límites de exportación y costos de salida | Menor lock-in de dominio; mayor mantenimiento propio |
| Costos | Licencias, agentes, volumen, adjuntos, API, automatizaciones y salida | Desarrollo, hosting, guardias, seguridad, mantenimiento y soporte |
| Evolución del workflow | Limitada por extensibilidad y modelo del proveedor | Ajuste completo al workflow de NaturalGestion |
| Recuperación | Depende de RPO/RTO y exportaciones contractuales del proveedor | Responsabilidad de NaturalGestion y su infraestructura |
| Riesgo operativo | Dependencia de tercero y sus cambios | Dependencia del equipo y disciplina de operación propia |

No se asignan puntajes ni se recomienda una alternativa sin conocer herramienta, plan, contrato, arquitectura y volumen esperado.

## 4. Preguntas de diligencia para cualquier proveedor

### Seguridad y aislamiento
- ¿Cómo se separan tenants en base de datos, búsqueda, caché, exportaciones, adjuntos y logs?
- ¿Puede un operador del proveedor acceder a datos? ¿Con qué JIT, motivo, aprobación, vencimiento y auditoría?
- ¿Qué roles de administrador/soporte existen y cómo se restringen por caso?
- ¿Se puede impedir que notas privadas se filtren por API, correo, búsqueda o exportación?

### API, eventos e integración
- ¿Hay API versionada para crear/consultar/actualizar casos, mensajes, asignaciones y adjuntos?
- ¿Los webhooks están firmados, incluyen ID estable, timestamp/nonce y política de reintentos?
- ¿Se pueden distinguir reintentos de eventos distintos y detectar mismo ID con contenido divergente?
- ¿Hay rate limits, paginación, límites de payload, sandbox y política de cambios incompatibles?
- ¿Se puede evitar que el proveedor modifique el estado financiero o contractual?

### Datos, adjuntos y cumplimiento
- ¿Dónde residen los datos y copias? ¿Qué subprocesadores intervienen?
- ¿Cómo se cifran datos y adjuntos, quién custodia claves y cómo se rotan?
- ¿Cómo se implementan cuarentena, antimalware, URLs temporales y revocación?
- ¿Qué retención, legal hold, borrado, backup y restauración permite?
- ¿Cómo se exporta y verifica la integridad de todo el expediente al terminar el contrato?

### Operación y contrato
- ¿Qué disponibilidad, soporte, tiempos de notificación de incidentes y recuperación se garantizan?
- ¿Qué costos dependen de agentes, volumen, almacenamiento, automatizaciones, API y exportación?
- ¿Qué sucede con los datos al cancelar o migrar?
- ¿Se puede probar el plan exacto antes de comprometer producción?

## 5. Arquitectura si se elige proveedor externo

NaturalGestion conserva la autoridad de:
- identidad del comercio, membresías y permisos;
- suscripción, facturas, pagos, conciliación y estado contractual;
- proyección pública que se muestra al comercio;
- decisión de si un mensaje/evento externo puede publicarse;
- correlación e idempotencia de integración.

El proveedor, si se aprueba, sería un sistema de trabajo operativo, no fuente de verdad financiera ni de identidad tenant. Se requiere:
1. identificador interno opaco y correlación estable con ID externo;
2. adaptador aislado que traduzca estados/categorías a vocabulario canónico;
3. inbox durable o mecanismo equivalente validado para eventos externos;
4. verificación de autenticidad antes de procesar webhooks;
5. reconciliación periódica para detectar eventos perdidos;
6. política de conflictos y fuente autoritativa por campo;
7. minimización de datos enviados; no enviar secretos, PAN/CVV, OTP ni credenciales;
8. exportación/portabilidad y plan de salida probado.

Nunca permitir que un webhook externo cambie directamente el pago, saldo, factura o estado de suscripción.

## 6. Arquitectura si se elige módulo propio

Antes de programar se requiere:
- cerrar matriz de permisos tenant y plataforma;
- confirmar modelo físico y RLS de casos, eventos, mensajes y adjuntos;
- verificar si se pueden reutilizar notificaciones, auditoría, outbox y jobs;
- elegir almacenamiento privado y antimalware;
- definir principales de plataforma, JIT y segregación;
- establecer observabilidad, soporte operativo, backups, retención y recuperación;
- probar aislamiento multi-tenant, visibilidad pública/privada, idempotencia, concurrencia, revocación y fallos de entrega.

No se debe iniciar DDL por el mero hecho de que el proveedor externo no esté identificado.

## 7. Método de decisión

1. Inventariar herramientas que la organización ya utiliza o tiene contratadas.
2. Reunir documentación contractual y técnica del producto/plan concreto.
3. Descartar alternativas que fallen una condición eliminatoria.
4. Ejecutar prueba de concepto con tenants ficticios, roles separados, notas privadas, adjuntos y eventos duplicados.
5. Comparar costo total a 12/36 meses, costo de salida y carga operativa.
6. Elegir sistema de registro autoritativo para cada dato y documentar sincronización.
7. Aprobar la decisión antes de DDL/API productiva.

Si no existe proveedor que cumpla las condiciones, el módulo propio será una decisión explícita con estimación de costo y operación, no una suposición automática.

## 8. Estado y límites

No se inspeccionaron cuentas externas, contratos, proveedores ni planes de ticketing. No se hizo búsqueda comercial ni se seleccionó producto. No se creó módulo propio, integración, API, DDL, webhook ni almacenamiento. La decisión queda pendiente de inventario de herramientas existentes y evaluación con evidencia. M06 permanece bloqueado.
