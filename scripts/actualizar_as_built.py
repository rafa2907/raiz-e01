#!/usr/bin/env python3
"""Actualiza docs/as-built.md a partir de la salida JSON de OpenTofu."""

import json
import subprocess
import sys
from datetime import datetime, timezone
from pathlib import Path

ROOT_DIR = Path(__file__).resolve().parent.parent
TF_DIR = ROOT_DIR / "aprovisionamiento" / "nube"
AS_BUILT = ROOT_DIR / "docs" / "as-built.md"


def main() -> None:
    res = subprocess.run(
        ["tofu", f"-chdir={TF_DIR}", "output", "-json"],
        capture_output=True,
        text=True,
    )
    if res.returncode != 0:
        print("Error ejecutando tofu output -json:", res.stderr, file=sys.stderr)
        sys.exit(1)

    outputs = json.loads(res.stdout)
    val = lambda k: outputs.get(k, {}).get("value", "N/D")
    now = datetime.now(timezone.utc).strftime("%Y-%m-%d %H:%M UTC")

    content = f"""# Ficha Técnica As-Built — Proyecto RAÍZ (Sede NUBE)

Actualizado automáticamente desde OpenTofu el `{now}`.

## 1. Recursos aprovisionados en Azure

| Parámetro | Valor |
| :--- | :--- |
| **Grupo de recursos** | `{val("resource_group_name")}` |
| **Región** | `{val("location")}` |
| **VM / Tamaño / SO** | `{val("vm_name")}` (`nube-app01`, `Standard_B2als_v2`, Debian 13) |
| **IP Pública** | `{val("vm_public_ip")}` |
| **IP Privada (VNet 10.20.0.0/16)** | `{val("vm_private_ip")}` |
| **URL Pública Portal HTTPS** | {val("portal_https_url")} |
| **URL Pública Tienda HTTPS** | {val("tienda_https_url")} |
| **FQDN Azure** | `{val("azure_fqdn")}` |
| **Endpoint WireGuard** | `{val("vpn_endpoint")}` |
| **IP Túnel Nube / Lab** | `{val("vpn_cloud_tunnel_ip")}` / `{val("vpn_lab_tunnel_ip")}` |
| **Storage Account (Respaldos)** | `{val("storage_account_name")}` |
| **Contenedor Blob** | `{val("storage_container_name")}` |
| **Etiquetas obligatorias** | `proyecto=raiz`, `equipo=e01`, `sitio=NUBE`, `responsable=zS24013088`, `expira=2026-12-20` |

## 2. Servicios en ejecución (`nube-app01`)

| Contenedor / Servicio | Imagen / Tecnología | Red / Puerto |
| :--- | :--- | :--- |
| `portal-proxy` | `caddy:2-alpine` | `80/tcp`, `443/tcp` (HTTPS automático Let's Encrypt) |
| `portal-app` | `FastAPI + Gunicorn/Uvicorn` | Interno `8000/tcp` (OIDC PKCE `S256` + `/tienda` + `/metrics`) |
| `portal-db` | `postgres:16-alpine` | Interno `5432/tcp` (solo `backend_net`) |
| `zabbix-agent` | `zabbix-agent2:alpine-7.0-latest` | `10.10.240.1:10050/tcp` (ligado exclusivamente a `wg0`) |
| `wg-quick@wg0` | WireGuard | `51820/udp` (`10.10.240.1/24`, NAT `MASQUERADE` hacia lab) |

## 3. Resumen de costos en Azure for Students

| Recurso | Estimado mensual | Costo tras `make nube-destroy` |
| :--- | :--- | :--- |
| VM `Standard_B2als_v2` (2 vCPU, 4 GB RAM) | ~$15.00 – $20.00 USD/mes | **$0.00 USD** |
| Disco `StandardSSD_LRS` (30 GB) | ~$2.40 USD/mes | **$0.00 USD** |
| IP Pública Estática (`Standard`) | ~$3.60 USD/mes | **$0.00 USD** |
| Storage Account LRS (`respaldos-trazabilidad`) | < $0.10 USD/mes | **$0.00 USD** |
"""
    AS_BUILT.write_text(content, encoding="utf-8")
    print(f"As-built actualizado en {AS_BUILT}")


if __name__ == "__main__":
    main()
