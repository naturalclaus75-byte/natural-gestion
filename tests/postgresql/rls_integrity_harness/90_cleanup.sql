\set ON_ERROR_STOP on
DROP SCHEMA IF EXISTS ng_rls_harness CASCADE;
DROP ROLE IF EXISTS ng_rls_harness_runtime;
DROP ROLE IF EXISTS ng_rls_harness_validator;
SELECT 'HARNESS_CLEANED' AS result;
