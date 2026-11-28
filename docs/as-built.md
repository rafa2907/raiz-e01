# Ficha Técnica As-Built — Proyecto RAÍZ (Sede NUBE)

Actualizado automáticamente desde OpenTofu el `2026-11-28 03:33 UTC`.

## 1. Recursos aprovisionados en Azure

| Parámetro | Valor |
| :--- | :--- |
| **Grupo de recursos** | `raiz-e01-nube-rg` |
| **Región** | `northcentralus` |
| **VM / Hostname** | `raiz-e01-nube-app01` (`nube-app01`) |
| **IP Pública** | `52.237.174.120` |
| **IP Privada (VNet 10.20.0.0/16)** | `10.20.1.10` |
| **URL Pública HTTPS** | https://trazabilidad.52-237-174-120.sslip.io |
| **FQDN Azure** | `raiz-e01-nube-2df1e4a0.northcentralus.cloudapp.azure.com` |
| **Endpoint WireGuard** | `52.237.174.120:51820` |
| **IP Túnel Nube / Lab** | `10.10.240.1` / `10.10.240.2` |
| **Storage Account (Respaldos)** | `raize01nube2df1e4a0` |
| **Contenedor Blob** | `respaldos-trazabilidad` |

## 2. Servicios en ejecución (`nube-app01`)

| Contenedor / Servicio | Imagen / Tecnología | Red / Puerto |
| :--- | :--- | :--- |
| `portal-proxy` | `caddy:2-alpine` | `80/tcp`, `443/tcp` (HTTPS automático Let's Encrypt) |
| `portal-app` | `FastAPI + Gunicorn/Uvicorn` | Interno `8000/tcp` |
| `portal-db` | `postgres:16-alpine` | Interno `5432/tcp` (solo `backend_net`) |
| `zabbix-agent` | `zabbix-agent2:alpine-7.0-latest` | `10050/tcp` (filtrado por UFW a `wg0`) |
| `wg-quick@wg0` | WireGuard | `51820/udp` (`10.10.240.1/24`) |
