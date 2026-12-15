# Ficha Técnica As-Built — Integrante C (Córdoba, Huatusco y Monitoreo)

## 1. Alcance y componentes en el repositorio
- **Monitoreo centralizado (`configuracion/monitoreo.yml` y rol `configuracion/monitoreo/`):** Configura PostgreSQL, Zabbix Server, Zabbix Frontend y Zabbix Agent 2 (`hq-xal-mon01`, IP por defecto `10.10.1.12` en el rol y `10.10.1.12` en `ben-cor-lab.md`), registra hosts en `/etc/zabbix/hosts_raiz.json` (`nube-app01` en `10.10.240.1:10050`, `ben-cor-dc01` en `10.10.49.10:10050`, `ben-hua-srv01` en `10.10.33.10:10050`), guarda parámetros SMTP en `/etc/zabbix/alertas_correo.conf` (`ben-coa-mail01:25`, `monitoreo@litoralcafe.mx`) e instala `/usr/local/bin/validar_recuperar_monitoreo.sh`.
- **Aprovisionamiento de laboratorio (`aprovisionamiento/laboratorio/`):**
- `red-y-vms.yml` y `scripts/provisionar_lab.sh`: Definen `ben-cor-dc01` (`10.10.49.10`, 2 vCPU, 4096 MB RAM, 60 GB) y `ben-hua-srv01` (`debian-13`, `10.10.33.10`, 2 vCPU, 2048 MB RAM, 30 GB) sobre VirtualBox (`provisionar_lab.sh` busca un ISO de Windows Server 2025 y crea VMs Windows con `--ostype Windows2022_64`).
- `windows/setup-ben-cor-dc01.ps1`: Renombra el host a `ben-cor-dc01`, instala `AD-Domain-Services` y `DNS` (con `Install-ADDSForest` comentado y `DomainName = "cor.int.litoralcafe.mx"` por defecto) y crea la regla de firewall `Zabbix Agent 10050` para `10.10.1.12` en `10050/TCP`.

## 2. Entorno de prueba y restricciones
- **Versión de Windows Server:** En las pruebas del entorno de Córdoba se empleó **Windows Server 2022**, a diferencia de la referencia a Windows Server 2025 en la documentación y en el patrón de ISO de `provisionar_lab.sh`.
- **Restricción de memoria (16 GB RAM):** El equipo anfitrión dispone de 16 GB de RAM, por lo que no se mantienen encendidas simultáneamente todas las VMs del proyecto ni ambas VMs de `red-y-vms.yml` en operación continua; la validación del rol de monitoreo se ejecutó en entorno local (`debiany`).
- **Puntos pendientes / de integración conjunta:** El alta automática de hosts vía API JSON-RPC permanece omitida (`skipping`) sin token; la integración OIDC del cliente `monitoreo` (`https://hq-xal-mon01.int.litoralcafe.mx`), el envío real de alertas hacia `ben-coa-mail01:25` y las pruebas de rutas/filtros (`DNS` 53, `LDAPS` 636, `OIDC/HTTPS` 443) dependen de la integración con los demás nodos/integrantes.

## 3. Evidencia de ejecución e idempotencia
- **Simulación (`--check --diff`):** `ok=9 changed=7 unreachable=0 failed=0 skipped=3`.
- **Ejecución real #1:** `ok=11 changed=9 unreachable=0 failed=0 skipped=1` (reinicio de `zabbix-server` y `zabbix-agent2`).
- **Ejecución real #2 (idempotencia):** `ok=9 changed=0 unreachable=0 failed=0 skipped=1`.
- **Verificación de servicios:** `/usr/local/bin/validar_recuperar_monitoreo.sh` reporta `postgresql`, `zabbix-server` y `zabbix-agent2` activos.
- **Prueba de caída y RTO medido:** Al detener `zabbix-agent2` y ejecutar `/usr/local/bin/validar_recuperar_monitoreo.sh`, se detectó la caída y se recuperó en `0.046 s` (`real 0m0.046s`).
