\set ON_ERROR_STOP on
-- Debe terminar con SQLSTATE 23514 y el mensaje NG_RLS_HARNESS_EXPECTED_REJECTION.
BEGIN;
SET LOCAL ROLE ng_rls_harness_runtime;
SELECT pg_catalog.set_config('ng_test.business_id','aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa',true);
SELECT pg_catalog.set_config('ng_test.branch_id','aaaaaaaa-1111-1111-1111-111111111111',true);
UPDATE ng_rls_harness.products
SET base_unit_id='aaaaaaaa-0000-0000-0000-000000000099'
WHERE business_id='aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'
  AND id='11111111-1111-1111-1111-111111111111';
SET CONSTRAINTS ALL IMMEDIATE;
COMMIT;
