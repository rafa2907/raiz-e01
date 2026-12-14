#!/usr/bin/env bash
set -euo pipefail
for svc in postgresql zabbix-server zabbix-agent2; do
  if systemctl is-active --quiet "$svc"; then
    echo "OK: $svc activo"
  else
    echo "ALERTA: $svc caido, intentando recuperar..."
    systemctl restart "$svc" && echo "RECUPERADO: $svc" || echo "FALLO: $svc"
  fi
done
