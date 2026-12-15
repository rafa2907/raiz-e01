# Ficha Técnica As-Built — Integrante C (Córdoba, Huatusco y Monitoreo)

Estado en `feat/integracion-unificada`. Operación y tiempos:
[`runbook-laboratorio.md`](runbook-laboratorio.md). Decisiones:
[`ADR-C01`](adr/ADR-C01-hipervisor-y-monitoreo.md). Detalle por fase:
[`trazabilidad-integrante-c.md`](trazabilidad-integrante-c.md).

## 1. Nodos desplegados

Definidos en `aprovisionamiento/laboratorio/red-y-vms.yml`, en VirtualBox
sobre la red interna `raiz-lan` (`10.10.0.0/16`):

| VM | SO | IP | vCPU / RAM / disco | Acceso desde el anfitrión | Función |
|----|----|----|--------------------|---------------------------|---------|
| `hq-xal-mon01` | Debian 13 | `10.10.1.12` | 2 / 2048 MB / 20 GB | SSH `127.0.0.1:2212`, web `127.0.0.1:18012` | Zabbix Server 7.0 + PostgreSQL + frontend |
| `ben-hua-srv01` | Debian 13 | `10.10.33.10` | 1 / 1536 MB / 20 GB | SSH `127.0.0.1:2233` | Nodo de Huatusco con Zabbix Agent 2 |
| `ben-cor-dc01` | Windows Server 2025 | `10.10.49.10` | 2 / 3072 MB / 60 GB | WinRM `127.0.0.1:55985` | DC de `ad.litoralcafe.mx` (NetBIOS `LITORAL`), DNS y Zabbix Agent 2 |

## 2. Componentes en el repositorio

- **Aprovisionamiento:** `aprovisionamiento/laboratorio/scripts/vm-lab-c.sh`
  (`VBoxManage`). Por defecto restaura bases cifradas (`bases.yml`, `.ova.gpg`);
  sin bases ni llave instala desde ISO sin intervención (`RAIZ_C_MODO=auto|base|iso`).
  Punto de entrada propio: `aprovisionamiento/laboratorio/Makefile.cordoba`
  (`lab-c-up`); integrado: `make up` (`scripts/raiz-lab.sh`).
- **Configuración** (`configuracion/laboratorio_c.yml`, inventario
  `configuracion/inventarios/integrante_c.yml`):
  - `red_lab_c` / `red_win`: IP del plan, DNS y hora (se corrige si difiere > 60 s).
  - `agente_zabbix`: Zabbix Agent 2 en Linux y Windows (ZIP oficial con sha256 fijado).
  - `dc_cordoba`: bosque `ad.litoralcafe.mx`, DNS con reenvío de `int.litoralcafe.mx` a Xalapa (`10.10.1.11`).
  - `monitoreo`: servidor Zabbix y, por API (`tasks/api.yml`), registro de todos los nodos con plantilla y grupo por sede, borrado del host de fábrica y alertas por correo.
- **Alertas:** medio *Email* hacia el relay de Coatepec `10.10.17.10:25`, de
  `monitoreo@litoralcafe.mx` a `rsolis@litoralcafe.mx`; acción
  *RAIZ alertas por correo* (severidad ≥ Warning, problema y recuperación).
  Credenciales en `.secrets/monitoreo.yml`, fuera de Git.
- **Recuperación local:** `/usr/local/bin/validar_recuperar_monitoreo.sh`
  reinicia `postgresql`, `zabbix-server` o `zabbix-agent2` si están caídos.

## 3. Restricciones conocidas

- **16 GB de RAM:** las seis VMs del laboratorio no caben a la vez; `make up`
  pausa con `savestate` las que una fase no usa (runbook §9).
- **Coatepec:** `ben-coa-mail01` y `ben-coa-nas01` llevan Zabbix Agent 2 (rol
  `agente_zabbix` en `correo.yml`/`almacenamiento.yml`) y resuelven
  `litoralcafe.mx` por Xalapa (rol `dns_interno`) desde el 2026-12-15.
- **Sin agente alcanzable:** `nube-app01` (`10.10.240.1`) solo es alcanzable por WireGuard, cuyo extremo
  en el laboratorio no está automatizado.
- **Base WS2025 sin `sysprep`:** válida para un único DC (trazabilidad, P4).

## 4. Evidencia

- **Verificación integrada (2026-12-15):** `make up` → «Laboratorio RAÍZ
  verificado», `changed=0` en la segunda pasada y DNS cruzado Xalapa ↔ Córdoba
  en ambos sentidos (`pruebas/resultados/make-up-verificar-2026-12-15-0817.log`).
- **Alerta por correo (2026-12-15):** agente de `ben-hua-srv01` detenido →
  Problem en 225 s, correo firmado con DKIM en el buzón 1.1 s después,
  *Resolved* 55.6 s tras levantarlo
  (`pruebas/resultados/zabbix_tiempos_ben-hua-srv01_20261215_084246.json`).
- **Primera fase del rol de monitoreo (noviembre, solo `hq-xal-mon01`):**
  segunda ejecución `changed=0`; recuperación local de `zabbix-agent2` con
  `validar_recuperar_monitoreo.sh` en `0.046 s`.
