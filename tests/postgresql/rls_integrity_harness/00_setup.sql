\set ON_ERROR_STOP on
-- FIXTURE DE PRUEBA AISLADA. Ejecutar solo en una base PostgreSQL descartable.
-- Requiere una identidad administradora capaz de crear roles, esquemas y funciones.
DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM pg_catalog.pg_roles WHERE rolname IN
      ('ng_rls_harness_runtime','ng_rls_harness_validator')) THEN
    RAISE EXCEPTION 'Los roles ng_rls_harness_* ya existen. Ejecutar 90_cleanup.sql o elegir una base descartable limpia.';
  END IF;
END
$$;
CREATE ROLE ng_rls_harness_runtime NOLOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE NOINHERIT NOREPLICATION NOBYPASSRLS;
CREATE ROLE ng_rls_harness_validator NOLOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE NOINHERIT NOREPLICATION NOBYPASSRLS;
CREATE SCHEMA ng_rls_harness;
GRANT USAGE ON SCHEMA ng_rls_harness TO ng_rls_harness_runtime, ng_rls_harness_validator;
GRANT CREATE ON SCHEMA ng_rls_harness TO ng_rls_harness_validator;

CREATE TABLE ng_rls_harness.products (
  business_id uuid NOT NULL, id uuid NOT NULL, base_unit_id uuid NOT NULL,
  PRIMARY KEY (business_id, id)
);
CREATE TABLE ng_rls_harness.inventory_history (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  business_id uuid NOT NULL, branch_id uuid NOT NULL, product_id uuid NOT NULL
);

INSERT INTO ng_rls_harness.products (business_id,id,base_unit_id) VALUES
('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa','11111111-1111-1111-1111-111111111111','aaaaaaaa-0000-0000-0000-000000000001'),
('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa','33333333-3333-3333-3333-333333333333','aaaaaaaa-0000-0000-0000-000000000003'),
('bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb','22222222-2222-2222-2222-222222222222','bbbbbbbb-0000-0000-0000-000000000002');
INSERT INTO ng_rls_harness.inventory_history (business_id,branch_id,product_id) VALUES
('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa','aaaaaaaa-1111-1111-1111-111111111111','11111111-1111-1111-1111-111111111111'),
('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa','aaaaaaaa-2222-2222-2222-222222222222','11111111-1111-1111-1111-111111111111'),
('bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb','bbbbbbbb-1111-1111-1111-111111111111','22222222-2222-2222-2222-222222222222');

ALTER TABLE ng_rls_harness.products ENABLE ROW LEVEL SECURITY;
ALTER TABLE ng_rls_harness.products FORCE ROW LEVEL SECURITY;
ALTER TABLE ng_rls_harness.inventory_history ENABLE ROW LEVEL SECURITY;
ALTER TABLE ng_rls_harness.inventory_history FORCE ROW LEVEL SECURITY;

CREATE POLICY products_runtime_allow ON ng_rls_harness.products
  AS PERMISSIVE FOR SELECT TO ng_rls_harness_runtime
  USING (business_id = NULLIF(pg_catalog.current_setting('ng_test.business_id', true),'')::uuid);
CREATE POLICY products_runtime_guard ON ng_rls_harness.products
  AS RESTRICTIVE FOR ALL TO ng_rls_harness_runtime
  USING (business_id = NULLIF(pg_catalog.current_setting('ng_test.business_id', true),'')::uuid)
  WITH CHECK (business_id = NULLIF(pg_catalog.current_setting('ng_test.business_id', true),'')::uuid);
CREATE POLICY products_runtime_update_allow ON ng_rls_harness.products
  AS PERMISSIVE FOR UPDATE TO ng_rls_harness_runtime
  USING (business_id = NULLIF(pg_catalog.current_setting('ng_test.business_id', true),'')::uuid)
  WITH CHECK (business_id = NULLIF(pg_catalog.current_setting('ng_test.business_id', true),'')::uuid);

CREATE POLICY history_runtime_branch_allow ON ng_rls_harness.inventory_history
  AS PERMISSIVE FOR SELECT TO ng_rls_harness_runtime
  USING (branch_id = NULLIF(pg_catalog.current_setting('ng_test.branch_id', true),'')::uuid);
CREATE POLICY history_runtime_tenant_guard ON ng_rls_harness.inventory_history
  AS RESTRICTIVE FOR SELECT TO ng_rls_harness_runtime
  USING (business_id = NULLIF(pg_catalog.current_setting('ng_test.business_id', true),'')::uuid);

CREATE POLICY history_validator_allow ON ng_rls_harness.inventory_history
  AS PERMISSIVE FOR SELECT TO ng_rls_harness_validator USING (true);
CREATE POLICY history_validator_tenant_guard ON ng_rls_harness.inventory_history
  AS RESTRICTIVE FOR SELECT TO ng_rls_harness_validator
  USING (business_id = NULLIF(pg_catalog.current_setting('ng_test.business_id', true),'')::uuid);

GRANT SELECT ON ng_rls_harness.products TO ng_rls_harness_runtime;
GRANT UPDATE (base_unit_id) ON ng_rls_harness.products TO ng_rls_harness_runtime;
GRANT SELECT ON ng_rls_harness.inventory_history TO ng_rls_harness_runtime;
GRANT SELECT ON ng_rls_harness.inventory_history TO ng_rls_harness_validator;

CREATE FUNCTION ng_rls_harness.guard_product_base_unit()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER
SET search_path = pg_catalog, ng_rls_harness, pg_temp
AS $function$
DECLARE v_tenant uuid; v_has_history boolean;
BEGIN
  v_tenant := NULLIF(pg_catalog.current_setting('ng_test.business_id', true),'')::uuid;
  IF v_tenant IS NULL OR NEW.business_id IS DISTINCT FROM v_tenant THEN
    RAISE EXCEPTION USING ERRCODE='42501',
      MESSAGE='NG_RLS_HARNESS_REJECTED: tenant context missing or inconsistent';
  END IF;
  IF NEW.base_unit_id IS DISTINCT FROM OLD.base_unit_id THEN
    SELECT EXISTS (
      SELECT 1 FROM ng_rls_harness.inventory_history AS h
      WHERE h.business_id=NEW.business_id AND h.product_id=NEW.id
    ) INTO v_has_history;
    IF v_has_history THEN
      RAISE EXCEPTION USING ERRCODE='23514',
        MESSAGE='NG_RLS_HARNESS_EXPECTED_REJECTION: cross-branch history exists for same tenant';
    END IF;
  END IF;
  RETURN NEW;
END
$function$;
ALTER FUNCTION ng_rls_harness.guard_product_base_unit() OWNER TO ng_rls_harness_validator;
REVOKE CREATE ON SCHEMA ng_rls_harness FROM ng_rls_harness_validator;
CREATE CONSTRAINT TRIGGER ng_test_product_base_unit_guard
AFTER UPDATE ON ng_rls_harness.products
DEFERRABLE INITIALLY DEFERRED FOR EACH ROW
EXECUTE FUNCTION ng_rls_harness.guard_product_base_unit();
REVOKE ALL ON FUNCTION ng_rls_harness.guard_product_base_unit() FROM PUBLIC;
REVOKE ALL ON FUNCTION ng_rls_harness.guard_product_base_unit() FROM ng_rls_harness_runtime;

DO $$
DECLARE v_owner text; v_bypass boolean;
BEGIN
  SELECT r.rolname,r.rolbypassrls INTO v_owner,v_bypass
  FROM pg_catalog.pg_proc p JOIN pg_catalog.pg_roles r ON r.oid=p.proowner
  WHERE p.oid='ng_rls_harness.guard_product_base_unit()'::regprocedure;
  IF v_owner <> 'ng_rls_harness_validator' OR v_bypass THEN
    RAISE EXCEPTION 'Propietario/BYPASSRLS incorrecto';
  END IF;
  IF pg_catalog.has_function_privilege(
       'ng_rls_harness_runtime',
       'ng_rls_harness.guard_product_base_unit()',
       'EXECUTE'
     ) THEN
    RAISE EXCEPTION 'Runtime recibió EXECUTE directo sobre la función';
  END IF;
  IF EXISTS (
    SELECT 1 FROM pg_catalog.pg_class c
    WHERE c.oid IN (
      'ng_rls_harness.products'::regclass,
      'ng_rls_harness.inventory_history'::regclass
    )
    AND pg_catalog.pg_get_userbyid(c.relowner) = 'ng_rls_harness_validator'
  ) THEN
    RAISE EXCEPTION 'El validador es propietario de una tabla protegida';
  END IF;
  IF NOT (SELECT relrowsecurity AND relforcerowsecurity FROM pg_catalog.pg_class
          WHERE oid='ng_rls_harness.inventory_history'::regclass) THEN
    RAISE EXCEPTION 'RLS/FORCE RLS no quedó activo';
  END IF;
END
$$;
