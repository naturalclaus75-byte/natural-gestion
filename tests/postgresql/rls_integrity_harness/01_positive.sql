\set ON_ERROR_STOP on
BEGIN;
SET LOCAL ROLE ng_rls_harness_runtime;
SELECT pg_catalog.set_config('ng_test.business_id','aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa',true);
SELECT pg_catalog.set_config('ng_test.branch_id','aaaaaaaa-1111-1111-1111-111111111111',true);
DO $$
DECLARE v_count integer;
BEGIN
  SELECT count(*) INTO v_count FROM ng_rls_harness.inventory_history;
  IF v_count <> 1 THEN RAISE EXCEPTION 'Esperaba 1 fila de historial; obtuvo %',v_count; END IF;
  SELECT count(*) INTO v_count FROM ng_rls_harness.products;
  IF v_count <> 2 THEN RAISE EXCEPTION 'Esperaba 2 productos tenant A; obtuvo %',v_count; END IF;
  BEGIN
    UPDATE ng_rls_harness.inventory_history SET product_id=product_id;
    RAISE EXCEPTION 'FALLO: runtime pudo modificar ledger';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
  BEGIN
    TRUNCATE ng_rls_harness.inventory_history;
    RAISE EXCEPTION 'FALLO: runtime pudo truncar ledger';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
END
$$;
COMMIT;

BEGIN;
SET LOCAL ROLE ng_rls_harness_runtime;
DO $$
DECLARE v_count integer;
BEGIN
  SELECT count(*) INTO v_count FROM ng_rls_harness.inventory_history;
  IF v_count <> 0 THEN RAISE EXCEPTION 'Contexto sobrevivió a transacción anterior'; END IF;
END
$$;
COMMIT;

BEGIN;
SET LOCAL ROLE ng_rls_harness_validator;
SELECT pg_catalog.set_config('ng_test.business_id','aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa',true);
DO $$
DECLARE v_count integer;
BEGIN
  SELECT count(*) INTO v_count FROM ng_rls_harness.inventory_history;
  IF v_count <> 2 THEN RAISE EXCEPTION 'Validador debía ver 2 sucursales; obtuvo %',v_count; END IF;
  BEGIN
    UPDATE ng_rls_harness.inventory_history SET product_id=product_id;
    RAISE EXCEPTION 'FALLO: validador pudo modificar ledger';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
END
$$;
COMMIT;

BEGIN;
SET LOCAL ROLE ng_rls_harness_runtime;
SELECT pg_catalog.set_config('ng_test.business_id','aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa',true);
UPDATE ng_rls_harness.products
SET base_unit_id='aaaaaaaa-0000-0000-0000-000000000004'
WHERE business_id='aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'
  AND id='33333333-3333-3333-3333-333333333333';
COMMIT;

SELECT 'POSITIVE_TESTS_OK' AS result;
