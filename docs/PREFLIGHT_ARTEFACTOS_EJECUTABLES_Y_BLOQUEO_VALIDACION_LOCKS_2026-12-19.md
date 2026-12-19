# Preflight de artefactos ejecutables y bloqueo de validación de locks

**Fecha:** 19 de diciembre de 2026.  
**Estado:** inspección de estructura GitHub; no se ejecutó código ni SQL.

## 1. Resultado de inspección del repositorio

Se inspeccionó el árbol de la rama `main` de `naturalclaus75-byte/natural-gestion`.

En la raíz aparecen:
- `README.md`
- `docs/`
- `tests/`

No aparecen directorios de implementación o migraciones como `supabase/`, `migrations/`, `src/`, `app/`, `backend/` o `database/` en la raíz inspeccionada. La carpeta `tests/postgresql/rls_integrity_harness/` contiene un harness sintético acotado:
- `00_setup.sql`
- `01_positive.sql`
- `02_expected_rejection.sql`
- `03_guc_spoof_boundary.sql`
- `04_expected_missing_context_rejection.sql`
- `90_cleanup.sql`
- `run.sh`
- `README.md`

El harness se diseñó para un escenario RLS de prueba, no implementa los procedimientos de ventas, cobros, caja, inventario, reservas, Club ni outbox descritos en los diccionarios.

## 2. Consecuencia para la auditoría de locks

No es posible inspeccionar el orden real de `SELECT ... FOR UPDATE`, bloqueos de cabeceras/detalles, triggers, constraint triggers, FKs, índices, funciones PL/pgSQL ni transacciones de aplicación porque esos artefactos de implementación no están presentes en el árbol inspeccionado.

Por tanto:
- No se puede demostrar ni descartar un ciclo de deadlock real.
- No se puede verificar el lock implícito de FKs/índices ni el orden que genera un trigger.
- No se puede comprobar si los servicios reentran en clases anteriores de locks.
- No se puede ejecutar una prueba de concurrencia representativa de los flujos comerciales.
- Las matrices y jerarquías actuales siguen siendo contratos de diseño, no evidencia de implementación.

Este resultado no afirma que no exista código en otro repositorio, servicio remoto o entorno; solo describe el contenido visible de este repositorio y rama.

## 3. Separación de etapas requerida

Antes de certificar locks:
1. Incorporar al repositorio objetivo las migraciones versionadas y funciones/procedimientos reales, o identificar el repositorio/artefacto autoritativo donde residen.
2. Identificar versión PostgreSQL y extensiones efectivas.
3. Mapear para cada operación las tablas leídas/escritas y cada lock explícito/implícito.
4. Construir grafo de espera por camino: venta directa, entrega web, cobro/aplicación, devolución, caja/cierre, canje, expiración y reversión.
5. Ejecutar pruebas de dos o más sesiones con barreras sincronizadas, timeouts, rollback, deadlock y reintento idempotente.
6. Guardar logs SQLSTATE, query/función, locks observados y resultado de invariantes sin exponer datos sensibles.

## 4. Próximo entregable técnico cuando existan fuentes

Crear un inventario de funciones/operaciones con:
- nombre y versión de migración;
- tabla/índice/constraint afectado;
- orden de locks explícitos;
- locks implícitos relevantes;
- recursos retenidos al llamar otros servicios;
- eventos/outbox escritos;
- estrategia de rollback/reintento;
- pruebas concurrentes asociadas.

No escribir una jerarquía SQL ficticia para llenar el vacío de fuentes. No generar DDL productivo hasta disponer del modelo ejecutable y aprobar los contratos pendientes.

## 5. Dictamen

La documentación de outbox y orden candidato está actualizada, pero la validación real queda bloqueada por ausencia de migraciones/procedimientos de dominio en el repositorio inspeccionado. El harness RLS existente no cubre esos flujos y no se ejecutó.

**No se generó DDL, no se modificó PostgreSQL, no se ejecutaron pruebas. M06 permanece bloqueado.**
