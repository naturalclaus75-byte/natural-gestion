# Harness PostgreSQL: RLS y validador diferido de integridad

**Tipo:** fixture sintética de pruebas; no es migración de NaturalGestion ni DDL productivo.  
**Estado:** scripts preparados; no ejecutados contra PostgreSQL en este entorno.  
**Requisito:** PostgreSQL 15+ y `psql`; ejecutar solo en una base descartable con una identidad administradora capaz de crear roles y esquemas.

## Objetivo

Validar por separado:
1. Runtime de tenant A/sucursal A no ve otras sucursales ni otro tenant con el contexto legítimo de API.
2. El rol técnico puede revisar todas las sucursales del mismo tenant, pero no otro tenant.
3. El trigger diferido rechaza el cambio estructural de producto si existe historia en otra sucursal del mismo tenant; lo permite si no hay historia.
4. El validador no puede modificar el ledger y runtime no recibe EXECUTE directo sobre la función.

La fixture usa solo dos tablas mínimas (`products` e `inventory_history`). **No reproduce las siete tablas, columnas ni constraints físicas de NaturalGestion**. Tampoco valida todavía las FK, locks ni los 32 casos funcionales del diseño principal.

## Ejecución

No apuntar a producción, staging compartido ni una base con datos reales.

```bash
export DATABASE_URL='postgresql://.../base_descartable'
chmod +x tests/postgresql/rls_integrity_harness/run.sh
tests/postgresql/rls_integrity_harness/run.sh
psql "$DATABASE_URL" -X -v ON_ERROR_STOP=1 -f tests/postgresql/rls_integrity_harness/90_cleanup.sql
```

El runner ejecuta las dos pruebas negativas con `VERBOSITY=verbose` y exige simultáneamente el SQLSTATE exacto y el mensaje esperado: `02_expected_rejection.sql` debe fallar con `23514` y `NG_RLS_HARNESS_EXPECTED_REJECTION`; `04_expected_missing_context_rejection.sql`, con `42501` y `NG_RLS_HARNESS_REJECTED`. Si cualquiera falla por permisos, resolución de objetos u otra causa, la prueba se considera fallida. La prueba de contexto ausente ejecuta la actualización como administrador de la fixture para que RLS no filtre la fila antes de encolar el trigger; así se prueba específicamente la guarda fail-closed de la función.

## Archivos

- `00_setup.sql`: crea roles NOLOGIN, tablas sintéticas, RLS/FORCE RLS, políticas permisivas/restrictivas, grants mínimos, función SECURITY DEFINER y constraint trigger diferido.
- `01_positive.sql`: alcance runtime, limpieza del contexto entre transacciones, lectura transversal del validador, ausencia de DML y operación válida sin historia.
- `02_expected_rejection.sql`: operación inválida que debe rechazarse al forzar el constraint trigger.
- `04_expected_missing_context_rejection.sql`: verifica que el trigger falle cerrado si no hay tenant en contexto.
- `03_guc_spoof_boundary.sql`: demostración deliberada de que una GUC personalizada puede cambiarse desde SQL arbitrario.
- `90_cleanup.sql`: elimina el esquema y roles exclusivos de la fixture.

## Límite de confianza importante y decisión vigente

`SET LOCAL` evita que el contexto quede en la conexión al devolverla al pool, pero una GUC personalizada no es una credencial criptográfica. `03_guc_spoof_boundary.sql` demuestra que un rol con capacidad de ejecutar SQL puede sustituir el tenant y consultar las filas correspondientes a ese valor.

El responsable del producto ya adoptó como requisito que el aislamiento resista SQL arbitrario bajo el rol runtime común mientras el proceso/host API no esté comprometido. Por tanto, el patrón GUC simple descrito por esta fixture queda descartado como única barrera. `03_guc_spoof_boundary.sql` se conserva como demostración del fallo de la alternativa descartada, no como prueba del diseño vigente.

La primera candidata documental es contexto HMAC verificado dentro de PostgreSQL, vinculado a backend PID y transaction ID. El contrato se encuentra en `docs/CONTRATO_VERIFICADOR_CONTEXTO_HMAC_RLS_PRE_DDL.md`. La candidata aún debe superar, entre otros gates, la disponibilidad de pgcrypto y de una comparación MAC constant-time mantenida y soportada por el proveedor. Se compara con firma asimétrica aceptable y roles/credenciales por tenant.

No se ha implementado ni ejecutado el prototipo. Esta fixture no demuestra aislamiento ante SQL arbitrario bajo runtime. M06 sigue bloqueado.

## Interpretación

- `POSITIVE_TESTS_OK`: pasaron las aserciones positivas sintéticas.
- `REJECTION_TEST_OK`: el trigger diferido bloqueó el cambio por historia de otra sucursal del mismo tenant.
- `spoof_visible_rows_expected_1 = 1`: observación deliberada del límite de confianza; no es aprobación de seguridad.
- `HARNESS_OK`: runner completó las comprobaciones sintéticas. No significa que NaturalGestion haya superado pruebas reales.

## Criterio para avanzar

Después de revisar los resultados en PostgreSQL real, adaptar la matriz a las tablas físicas del proyecto. Antes resolver fuente autenticada del contexto tenant/actor/sucursal, amenaza de SQL arbitrario, propietario físico y ACL de la función, alcance de las siete tablas y composición de políticas.

No se ejecuta migración productiva, no se crea ningún objeto fuera de `ng_rls_harness` y M06 sigue bloqueado.
