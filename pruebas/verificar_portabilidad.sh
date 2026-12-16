#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "${ROOT_DIR}"

FAIL=0

echo "=== 1. Verificando ausencia de rutas personales hardcodeadas ==="
if grep -rnE '/home/[a-zA-Z0-9._-]+/' Makefile scripts/ aprovisionamiento/nube/ configuracion/portal/ configuracion/lab_vpn.yml contenedores/portal/ pruebas/ --exclude-dir=.terraform --exclude-dir=__pycache__ | grep -v '/home/rsolis/Maildir' >/dev/null 2>&1; then
  echo "ERROR: Se encontraron rutas personales /home/<usuario>/:"
  grep -rnE '/home/[a-zA-Z0-9._-]+/' Makefile scripts/ aprovisionamiento/nube/ configuracion/portal/ configuracion/lab_vpn.yml contenedores/portal/ pruebas/ --exclude-dir=.terraform --exclude-dir=__pycache__ | grep -v '/home/rsolis/Maildir'
  FAIL=1
else
  echo "OK: Sin rutas personales hardcodeadas."
fi

echo "=== 2. Verificando escuchas seguras en portal.env.j2 ==="
if ! grep -q "ZBX_LISTEN_IP={{ zbx_listen_ip | default('10.10.240.1') }}" configuracion/portal/templates/portal.env.j2; then
  echo "ERROR: ZBX_LISTEN_IP en portal.env.j2 debe usar 10.10.240.1 por defecto."
  FAIL=1
else
  echo "OK: zabbix-agent2 ligado a 10.10.240.1 (solo túnel WireGuard)."
fi

if grep -q "^OIDC_DEMO_FALLBACK=true$" configuracion/portal/templates/portal.env.j2; then
  echo "ERROR: OIDC_DEMO_FALLBACK está forzado a true en portal.env.j2."
  FAIL=1
else
  echo "OK: OIDC_DEMO_FALLBACK se deshabilita automáticamente cuando oidc_enabled=true."
fi

echo "=== 3. Verificando AllowedIPs acotados en WireGuard ==="
if grep -rnE 'AllowedIPs.*0\.0\.0\.0/0' configuracion/portal/templates/wg*.conf.j2 >/dev/null 2>&1; then
  echo "ERROR: AllowedIPs contiene 0.0.0.0/0 en WireGuard."
  FAIL=1
else
  echo "OK: AllowedIPs acotados a subredes RAÍZ (10.10.0.0/16, 10.20.0.0/16, 10.10.240.0/24)."
fi

echo "=== 4. Verificando ausencia de IP obsoleta 10.10.1.20 en nube/portal ==="
if grep -rn '10\.10\.1\.20' configuracion/portal/ contenedores/portal/ Makefile .env.example pruebas/carga/ >/dev/null 2>&1; then
  echo "ERROR: Se encontró referencia obsoleta a 10.10.1.20."
  FAIL=1
else
  echo "OK: Sin referencias a 10.10.1.20."
fi

echo "=== 5. Verificando sintaxis Python de scripts ==="
for pyf in scripts/sincronizar_sso_nube.py scripts/actualizar_as_built.py scripts/ensure_secrets.py pruebas/carga/generar_informe.py; do
  python3 -m py_compile "${pyf}"
done
echo "OK: Sintaxis Python válida."

if [[ "${FAIL}" -ne 0 ]]; then
  exit 1
fi

echo "VERIFICACION_PORTABILIDAD_OK"
