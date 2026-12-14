#!/usr/bin/env bash
# Genera .secrets/monitoreo.yml (Integrante C: Zabbix) con contraseñas aleatorias.
# No sobrescribe un archivo existente. .secrets/ está excluido de Git.
# Uso: scripts/generar-secretos-monitoreo.sh
set -euo pipefail
cd "$(dirname "$0")/.."
DEST=.secrets/monitoreo.yml
umask 077
mkdir -p .secrets

if [[ -e "$DEST" ]]; then
  echo "$DEST ya existe: se conserva"
  exit 0
fi

command -v openssl >/dev/null || { echo "Falta openssl" >&2; exit 1; }
s() { openssl rand -hex 24; }   # 48 caracteres [0-9a-f]: sin problemas de comillas

TMP=$(mktemp "${DEST}.XXXXXX")
trap 'rm -f "$TMP"' EXIT
cat >"$TMP" <<YAML
# Generado por scripts/generar-secretos-monitoreo.sh. NO subir a Git.
zabbix_db_password: "$(s)"
zabbix_admin_password: "$(s)"
YAML
# ln falla si el destino apareció en paralelo: nunca se pisa un archivo existente.
ln "$TMP" "$DEST"
echo "Creado $DEST (permisos 0600)"
