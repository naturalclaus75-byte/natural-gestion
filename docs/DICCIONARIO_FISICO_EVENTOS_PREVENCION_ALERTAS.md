# Diccionario físico preliminar — eventos de prevención de alertas de seguridad

**Estado:** especificación preliminar; no es DDL, migración ni funcionalidad implementada.  
**Entidad:** `security_alert_prevention_events` (H/T).  
**Entidad correlacionada:** `security_alert_preventions` (X/T).  
**Dependencias:** diccionario físico de auditoría/alertas, matriz maestra, matriz de relaciones, inventario RLS y manifiesto de cobertura.

## 1. Dictamen de separación

Se conserva `security_alert_prevention_events` como ledger histórico separado de `security_alert_preventions`.

- `security_alert_preventions` representa el episodio preventivo y su estado/proyección vigente: riesgo de pérdida de cobertura de destinatarios, política y etapa afectadas, causa/disparador, evaluación, detección y resolución/recurrencia.
- `security_alert_prevention_events` registra los hechos inmutables que explican la evolución de ese episodio: detección, reevaluación, resolución y reapertura.
- La separación evita que una actualización del estado actual destruya la secuencia histórica. No debe duplicar cada hecho en `security_alert_events` ni copiar el contenido completo a `audit_events`: estos registros conservan sus propósitos propios. Si una transición es relevante para auditoría general, se registra allí una referencia/correlación mínima, no una segunda narración completa.

Esta decisión es documental y preliminar: la matriz relacional actual no declara todavía las tuplas FK ni las restricciones físicas de estas dos entidades.

## 2. Identidad, ámbito y clave

- Ámbito: H/T, append-only y siempre dentro de un `business_id`.
- PK propuesta: `id` UUID.
- Relación lógica obligatoria: cada evento pertenece a un único episodio `security_alert_preventions` del mismo comercio.
- Clave candidata recomendada para orden: UNIQUE (`business_id, prevention_id, event_sequence`).
- Idempotencia recomendada: UNIQUE (`business_id, idempotency_key`), con hash canónico de la solicitud para distinguir reintento idéntico de reutilización conflictiva.
- `event_sequence` debe asignarse de forma transaccional por episodio bajo bloqueo del padre; no usar timestamps como orden concurrente.
- No se propone `branch_id`: la prevención se define sobre política/etapa y cobertura de destinatarios del comercio; incorporar sucursal requiere una regla de alcance explícita.

## 3. Columnas lógicas

| Campo lógico | Tipo candidato | Regla / estado |
|---|---|---|
| `id` | UUID | PK propuesta |
| `business_id` | UUID | Obligatorio; tenant |
| `prevention_id` | UUID | Obligatorio; episodio padre |
| `event_sequence` | BIGINT | Obligatorio; > 0, secuencia por episodio |
| `event_type` | texto/catálogo cerrado | `detected`, `reevaluated`, `resolved`, `reopened`; validar contra transición autorizada |
| `occurred_at` | TIMESTAMPTZ | Hora de servidor UTC |
| `cause_code` | texto/catálogo | Causa tipificada; valores por cerrar |
| `trigger_reference` | UUID/texto tipado | Referencia al cambio/disparador, sin FK polimórfica libre |
| `evaluation_summary` | JSONB minimizado | Resultado estructurado de elegibilidad/cobertura; no copiar datos personales ni payloads completos |
| `previous_state` / `resulting_state` | texto/catálogo | Snapshot de transición; catálogo de estados aún no formalizado |
| `policy_version_id` / `stage_id` | UUID nullable | Snapshot contextual; FK exactas pendientes de cotejo |
| `actor_type` / `actor_id` | texto + UUID nullable | Sistema/worker o actor autorizado; no atribuir acción automática a persona ficticia |
| `idempotency_key` | texto | Clave de operación del worker/servicio |
| `payload_hash` | texto/hash | Integridad del contenido lógico del evento |

Los nombres, tipos, nulabilidad, defaults y campos de esta tabla son candidatos de diseño, no columnas ya existentes ni aprobadas. Deben cotejarse con el contrato del episodio padre antes de DDL.

## 4. Relaciones y restricciones pendientes

1. FK compuesta candidata: (`business_id, prevention_id`) → (`business_id, id`) de `security_alert_preventions`. La tabla padre debe declarar UNIQUE (`business_id,id`) si aún no existe.
2. FK a política/versión/etapa solo después de verificar las claves candidatas y la vigencia; el evento debe conservar el contexto histórico aunque la asignación actual cambie.
3. No crear FK polimórfica desde `trigger_reference`. Si se requiere referencia a cambios de membresía, rol, grupo o alcance, usar columnas tipadas por origen o una referencia auditada validada por servicio.
4. CHECK: `event_sequence > 0`; `event_type` pertenece al catálogo cerrado; campos requeridos dependen del tipo mediante validación transaccional.
5. UNIQUE por episodio/secuencia e idempotencia tenant-scoped.
6. El evento no puede pertenecer a un episodio de otro comercio ni modificar el estado del padre sin una transacción de dominio que inserte el evento y actualice la proyección de forma atómica.
7. No definir cascada de borrado desde el episodio. La retención y privacidad deben preservar la trazabilidad histórica.

No se certifican estas FK/UNIQUE como existentes: la matriz de relaciones no contiene todavía sus tuplas completas.

## 5. Flujo transaccional

- **Detección:** crear o correlacionar el episodio preventivo y registrar `detected` en la misma transacción.
- **Reevaluación:** registrar `reevaluated` con la evidencia mínima de la evaluación y actualizar la proyección si corresponde.
- **Resolución:** cuando una evaluación válida confirme cobertura suficiente, registrar `resolved` y actualizar el estado del episodio atómicamente.
- **Recurrencia:** si el riesgo reaparece, registrar `reopened` en el episodio correlacionado o crear un episodio nuevo conforme a la regla de correlación del padre. La documentación actual permite ambas formas en términos conceptuales, pero no define el criterio exacto; queda pendiente fijarlo para evitar episodios duplicados.
- Reintentos: misma clave + mismo hash devuelve el resultado ya registrado; misma clave + hash distinto se rechaza como conflicto.
- Concurrencia: bloquear el episodio padre al asignar secuencia y cambiar su proyección. La deduplicación debe cubrir workers concurrentes.
- La verificación de destinatarios vuelve a ejecutarse al iniciar cada escalamiento; una prevención no sustituye esa validación en tiempo real.

## 6. Mutabilidad, RLS y privacidad

- INSERT solo por worker/servicio confiable con contexto tenant validado.
- SELECT por permisos de consulta de alertas preventivas y alcance del comercio; la matriz actual limita la consulta a administradores responsables.
- UPDATE y DELETE ordinarios denegados; correcciones mediante nuevo evento compensatorio tipado, si se define tal necesidad.
- El evento no concede permisos ni modifica asignaciones por sí mismo.
- Minimizar `evaluation_summary`; no incluir email/teléfono ni datos personales completos de destinatarios. Guardar IDs y códigos de causa estrictamente necesarios.
- Retención: conservar el historial conforme al régimen de alertas/auditoría; el plazo legal y el procedimiento excepcional de anonimización/purga siguen pendientes.

## 7. Pruebas de aceptación propuestas

- SPE-01: evento de detección crea/correlaciona un episodio en el mismo tenant.
- SPE-02: FK impide asociar evento a episodio de otro comercio.
- SPE-03: secuencia por episodio es única y monotónica bajo concurrencia.
- SPE-04: reintento idéntico no duplica evento.
- SPE-05: misma idempotency_key con hash distinto produce conflicto.
- SPE-06: reevaluación conserva evidencia mínima y no sobrescribe eventos previos.
- SPE-07: resolución exige evaluación válida con cobertura suficiente.
- SPE-08: reapertura conserva el historial de resolución anterior.
- SPE-09: evento append-only rechaza UPDATE/DELETE ordinarios.
- SPE-10: actor sin permiso no puede consultar eventos del tenant.
- SPE-11: payload minimizado no contiene datos personales ni secretos.
- SPE-12: transición del episodio y evento se confirman o revierten juntos.
- SPE-13: reejecución concurrente del worker no duplica una transición.
- SPE-14: la prevención no cancela ni cierra la alerta crítica original.
- SPE-15: cada escalamiento revalida destinatarios aunque exista prevención previa.
- SPE-16: cambio de política/etapa no altera el snapshot histórico del evento.

## 8. Pendientes para cierre físico

- Cotejar la clave candidata real de `security_alert_preventions` y declarar UNIQUE tenant-safe.
- Cerrar taxonomías de causa, estados, disparadores y regla episodio-nuevo vs. reapertura.
- Definir qué contexto de política/etapa se replica como snapshot y sus FK.
- Definir retención legal, secuencia y hashing canónico.
- Incorporar tuplas FK, índices hijos, grants, políticas `USING/WITH CHECK`, funciones permitidas y pruebas con roles PostgreSQL reales.
- Validar que `audit_events` y `security_alert_events` no reciban duplicación de payload.

**Conclusión:** mantener el ledger separado está justificado por la necesidad explícita de conservar detección, reevaluación, resolución y reapertura sin sobrescribir el episodio. La definición física sigue preliminar. No se genera DDL ni se habilita M06.
