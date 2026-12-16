# Arquitectura del Sistema — Proyecto RAÍZ

## 1. Diagrama lógico y de red (Laboratorio ↔ Nube)

```mermaid
flowchart LR
  subgraph LAB["Laboratorio On-Premise (10.10.0.0/16 · VirtualBox raiz-lan)"]
    A["hq-xal-idp01 (10.10.1.11)<br/>BIND DNS + OpenLDAP + Keycloak"]
    B["ben-coa-mail01 / nas01<br/>10.10.17.10 / 10.10.17.11"]
    C1["ben-hua-srv01 (10.10.33.10)<br/>ben-cor-dc01 (10.10.49.10)"]
    MON["hq-xal-mon01 (10.10.1.12)<br/>Zabbix Server 7.0 + Alertas SMTP"]
  end

  subgraph VPN["Túnel WireGuard (10.10.240.0/24 · UDP 51820)"]
    WG["wg-raiz (10.10.240.2) ↔ wg0 (10.10.240.1)"]
  end

  subgraph AZ["Azure for Students (10.20.0.0/16 · northcentralus)"]
    CADDY["portal-proxy (Caddy 2)<br/>HTTPS 443 / Let's Encrypt"]
    APP["portal-app (FastAPI)<br/>OIDC PKCE S256 + Tienda + SHA-256"]
    DB["portal-db (PostgreSQL 16)<br/>backend_net"]
    ZBX["zabbix-agent2<br/>10.10.240.1:10050 (solo wg0)"]
    BLOB["Azure Blob Storage<br/>respaldos-trazabilidad"]
  end

  EXT["Importador Neerlandés / Internet"] -->|HTTPS 443| CADDY
  CADDY --> APP
  APP --> DB
  A <-->|OIDC / DNS| WG
  MON <-->|Monitoreo 10050| WG
  WG <-->|10.10.240.1| APP
  WG <--> ZBX
  DB -->|Respaldo .sql.gz + .sha256| BLOB
```

## 2. Reglas de red mínimas (NSG + UFW)

| Puerto / Protocolo | Origen | Destino | Propósito |
| :--- | :--- | :--- | :--- |
| `443/tcp` | Internet (`*`) | `nube-app01` | Acceso público HTTPS al portal y tienda |
| `80/tcp` | Internet (`*`) | `nube-app01` | Validación ACME Let's Encrypt y redirección a HTTPS |
| `51820/udp` | `var.vpn_allowed_cidr` (`IP/32` por defecto) | `nube-app01` | Túnel VPN WireGuard (`10.10.240.0/24`) |
| `22/tcp` | `var.ssh_allowed_cidr` (`IP/32` por defecto) | `nube-app01` | Administración SSH con llave Ed25519 |
| `10050/tcp` | Solo `10.10.240.1` (`wg0`) | `zabbix-agent2` | Recolección de métricas por Zabbix (`10.10.1.12`) |

## 3. Portabilidad entre redes

- **Laboratorio independiente de la LAN física:** Las 6 VMs usan VirtualBox NAT para salir a Internet y una red interna aislada (`raiz-lan`, `10.10.0.0/16`), sin depender de IPs ni DHCP de la red local del anfitrión.
- **Dominios y TLS sin DNS fijo:** OpenTofu + `sslip.io` + Caddy generan certificados Let's Encrypt válidos automáticamente para cualquier IP pública asignada en Azure.
- **Redes con CGNAT o VPN externa (WARP):** `make nube-up` detecta la IP pública actual para `ssh_allowed_cidr` y `vpn_allowed_cidr`, y permite sobreescribirlas explícitamente (`TF_VAR_ssh_allowed_cidr="0.0.0.0/0" TF_VAR_vpn_allowed_cidr="0.0.0.0/0" make nube-up`).
- **Reconexión al cambiar de red o IP:** `sudo make lab-vpn` actualiza el endpoint de WireGuard en el laboratorio y `make nube-sso-sync` resincroniza los orígenes HTTPS de Keycloak y el portal.
