#!/usr/bin/env bash
set -euo pipefail

URL="${1:-}"
if [[ -z "${URL}" ]]; then
  echo "Uso: $0 <URL_HTTPS_O_HTTP>"
  exit 1
fi

echo "=== Verificando salud del portal en ${URL} ==="
curl -fsS "${URL}/api/health" | python3 -m json.tool

echo "=== Verificando listado de lotes ==="
curl -fsS "${URL}/api/lotes" | python3 -c "import sys,json; d=json.load(sys.stdin); print('Total lotes:', d['total'])"

echo "=== Verificando integridad SHA-256 de lote semilla ==="
curl -fsS "${URL}/api/lotes/GLC-2026-COA-001" | python3 -c "import sys,json; d=json.load(sys.stdin); assert d['integridad_valida'] is True; print('Integridad SHA-256 OK:', d['codigo_lote'])"

echo "=== Verificando métricas ==="
curl -fsS "${URL}/metrics" | head -n 6
echo "VERIFICACION_COMPLETA_OK"
