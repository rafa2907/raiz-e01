# Arquitectura del Sistema — Proyecto RAÍZ

## 1. Diagrama lógico y de red (Laboratorio ↔ Nube)

```mermaid
flowchart LR
  subgraph LAB["Laboratorio On-Premise (10.10.0.0/16)"]
    A["HQ-XAL (10.10.1.0/24)<br/>OpenLDAP + Keycloak + DNS"]
    B["BEN-COA (10.10.16.0/20)<br/>Correo + NAS RAID 5"]
    C["BEN-COR / HUA (10.10.48.0/20)<br/>Win2025 AD + Zabbix"]
  end

  subgraph VPN["Túnel WireGuard (10.10.240.0/24 · UDP 51820)"]
    WG["Enlace cifrado sitio-a-nube"]
  end

  subgraph AZ["Azure for Students (10.20.0.0/16)"]
    CADDY["portal-proxy (Caddy 2)<br/>HTTPS 443 / Let's Encrypt"]
    APP["portal-app (FastAPI)<br/>OIDC + SHA-256"]
    DB["portal-db (PostgreSQL 16)<br/>10.20.2.0/24 / backend_net"]
    ZBX["zabbix-agent2<br/>10050/tcp por wg0"]
    BLOB["Azure Blob Storage<br/>respaldos-trazabilidad"]
  end

  EXT["Importador Neerlandés / Internet"] -->|HTTPS 443| CADDY
  CADDY --> APP
  APP --> DB
  A <-->|OIDC / DNS| WG
  C <-->|Monitoreo 10050| WG
  WG <-->|10.10.240.1| APP
  WG <--> ZBX
  DB -->|Respaldo cifrado| BLOB
```

## 2. Reglas de red mínimas (NSG + UFW)

| Puerto / Protocolo | Origen | Destino | Propósito |
| :--- | :--- | :--- | :--- |
| `443/tcp` | Internet (`*`) | `nube-app01` | Acceso público HTTPS al portal de trazabilidad |
| `80/tcp` | Internet (`*`) | `nube-app01` | Validación ACME Let's Encrypt y redirección a HTTPS |
| `51820/udp` | Laboratorio | `nube-app01` | Túnel VPN WireGuard (`10.10.240.0/24`) |
| `22/tcp` | IP/32 del operador | `nube-app01` | Administración SSH con llave Ed25519 |
| `10050/tcp` | Solo interfaz `wg0` | `zabbix-agent2` | Recolección de métricas por Zabbix (`10.10.1.20`) |
