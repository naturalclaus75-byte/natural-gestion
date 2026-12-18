\set ON_ERROR_STOP on
-- Demostración deliberada: una GUC personalizada puede cambiarse desde SQL arbitrario.
BEGIN;
SET LOCAL ROLE ng_rls_harness_runtime;
SELECT pg_catalog.set_config('ng_test.business_id','bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb',true);
SELECT pg_catalog.set_config('ng_test.branch_id','bbbbbbbb-1111-1111-1111-111111111111',true);
SELECT count(*) AS spoof_visible_rows_expected_1
FROM ng_rls_harness.inventory_history;
ROLLBACK;
