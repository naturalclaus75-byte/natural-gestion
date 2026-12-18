\set ON_ERROR_STOP on
-- Debe terminar con SQLSTATE 42501: el trigger falla cerrado sin tenant en contexto.
BEGIN;
SET LOCAL ROLE ng_rls_harness_runtime;
UPDATE ng_rls_harness.products
SET base_unit_id='aaaaaaaa-0000-0000-0000-000000000005'
WHERE business_id='aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'
  AND id='33333333-3333-3333-3333-333333333333';
SET CONSTRAINTS ALL IMMEDIATE;
COMMIT;
