#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "${ROOT_DIR}"

FAIL=0

echo "=== 1. Verificando archivos prohibidos rastreados por Git ==="
if git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  FORBIDDEN="$(git ls-files | grep -E '(\.env$|\.secrets/|terraform\.tfstate|\.tfvars$|_ed25519$|\.pem$|\.key$)' || true)"
  if [[ -n "${FORBIDDEN}" ]]; then
    echo "ERROR: Archivos sensibles rastreados por Git:"
    echo "${FORBIDDEN}"
    FAIL=1
  else
    echo "OK: Ningún archivo sensible rastreado."
  fi

  echo "=== 2. Buscando patrones de secretos en el código rastreado ==="
  PATTERNS='(BEGIN (OPENSSH|RSA|EC) PRIVATE KEY|AZURE_CLIENT_SECRET=[A-Za-z0-9]|ghp_[A-Za-z0-9]{20,}|AKIA[0-9A-Z]{16})'
  if git grep -nE "${PATTERNS}" -- ':!pruebas/auditar_secretos.sh' >/dev/null 2>&1; then
    echo "ERROR: Se encontraron posibles secretos en archivos rastreados:"
    git grep -nE "${PATTERNS}" -- ':!pruebas/auditar_secretos.sh'
    FAIL=1
  else
    echo "OK: Sin patrones de secretos en archivos actuales."
  fi

  if git log -n 1 >/dev/null 2>&1; then
    echo "=== 3. Buscando secretos en historial de commits ==="
    if git log -p -S "PRIVATE KEY" --oneline -- ':!pruebas/auditar_secretos.sh' | grep -q "BEGIN .* PRIVATE KEY"; then
      echo "ERROR: Se encontró llave privada en el historial de Git."
      FAIL=1
    else
      echo "OK: Historial limpio."
    fi
  fi
else
  echo "AVISO: Aún no es un repositorio Git; ejecutando revisión básica de archivos."
fi

exit "${FAIL}"
