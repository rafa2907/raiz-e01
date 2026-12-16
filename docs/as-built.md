# Ficha Técnica As-Built — Proyecto RAÍZ (Sede NUBE)

Actualizado desde el último despliegue verificado el `2026-12-16 05:46 UTC` (destruido limpiamente en `docs/evidencias/destruccion_nube_20261216_054655.log`).

## 1. Recursos aprovisionados en Azure

| Parámetro | Valor |
| :--- | :--- |
| **Grupo de recursos** | `raiz-e01-nube-rg` |
| **Región** | `northcentralus` |
| **VM / Tamaño / SO** | `raiz-e01-nube-app01` (`nube-app01`, `Standard_B2als_v2`, Debian 13) |
| **IP Pública** | `135.232.236.245` |
| **IP Privada (VNet 10.20.0.0/16)** | `10.20.1.10` |
| **URL Pública Portal HTTPS** | https://trazabilidad.135-232-236-245.sslip.io |
| **URL Pública Tienda HTTPS** | https://tienda.135-232-236-245.sslip.io |
| **FQDN Azure** | `raiz-e01-nube-2df1e4a0.northcentralus.cloudapp.azure.com` |
| **Endpoint WireGuard** | `135.232.236.245:51820` |
| **IP Túnel Nube / Lab** | `10.10.240.1` / `10.10.240.2` |
| **Storage Account (Respaldos)** | `raize01nube2df1e4a0` |
| **Contenedor Blob** | `respaldos-trazabilidad` |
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
