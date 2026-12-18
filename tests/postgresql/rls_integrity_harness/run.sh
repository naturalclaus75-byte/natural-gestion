#!/usr/bin/env bash
set -euo pipefail
: "${DATABASE_URL:?Definí DATABASE_URL apuntando a una base PostgreSQL descartable}"
command -v psql >/dev/null 2>&1 || { echo "Falta psql" >&2; exit 2; }
base="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
out="$(mktemp)"
trap 'rm -f "$out"' EXIT

echo "[1/5] Instalando fixture aislada..."
psql "$DATABASE_URL" -X -v ON_ERROR_STOP=1 -f "$base/00_setup.sql"
echo "[2/5] Ejecutando pruebas positivas..."
psql "$DATABASE_URL" -X -v ON_ERROR_STOP=1 -f "$base/01_positive.sql"
echo "[3/5] Verificando rechazo diferido esperado..."
if psql "$DATABASE_URL" -X -v ON_ERROR_STOP=1 -v VERBOSITY=verbose -f "$base/02_expected_rejection.sql" >"$out" 2>&1; then
  cat "$out"; echo "ERROR: operación inválida aceptada." >&2; exit 1
fi
if ! grep -Fq "23514" "$out" || ! grep -Fq "NG_RLS_HARNESS_EXPECTED_REJECTION: cross-branch history exists for same tenant" "$out"; then
  cat "$out"; echo "ERROR: rechazo por SQLSTATE o causa distinta." >&2; exit 1
fi
echo "REJECTION_TEST_OK"
echo "[4/5] Verificando rechazo por contexto ausente..."
if psql "$DATABASE_URL" -X -v ON_ERROR_STOP=1 -v VERBOSITY=verbose -f "$base/04_expected_missing_context_rejection.sql" >"$out" 2>&1; then
  cat "$out"; echo "ERROR: operación sin contexto fue aceptada." >&2; exit 1
fi
if ! grep -Fq "42501" "$out" || ! grep -Fq "NG_RLS_HARNESS_REJECTED: tenant context missing or inconsistent" "$out"; then
  cat "$out"; echo "ERROR: contexto ausente rechazado por SQLSTATE o causa distinta." >&2; exit 1
fi
echo "MISSING_CONTEXT_TEST_OK"
echo "[5/5] Demostrando el límite de confianza de la GUC..."
psql "$DATABASE_URL" -X -v ON_ERROR_STOP=1 -f "$base/03_guc_spoof_boundary.sql"
echo "HARNESS_OK. Ejecutá 90_cleanup.sql para retirar schema y roles."
