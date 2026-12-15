# Runbook de Recuperación — Integrante C (Córdoba, Huatusco y Monitoreo)

> **Runbook vigente:** [`runbook-laboratorio.md`](runbook-laboratorio.md)
> (`make up`, fases, tiempos medidos, alertas y diagnósticos en vivo, §10).
> Decisiones de diseño: [`ADR-C01`](adr/ADR-C01-hipervisor-y-monitoreo.md).
> Este archivo queda como referencia de la recuperación local de servicios;
> si algo contradice al runbook del laboratorio, manda el runbook del laboratorio.

## 1. Monitoreo centralizado (`postgresql`, `zabbix-server`, `zabbix-agent2`)
- **Detección:** Ejecutar `sudo /usr/local/bin/validar_recuperar_monitoreo.sh` o consultar `systemctl status postgresql zabbix-server zabbix-agent2`.
- **Recuperación automática:** `/usr/local/bin/validar_recuperar_monitoreo.sh` detecta cualquier servicio inactivo y ejecuta `systemctl restart "$svc"`. Para restaurar la configuración declarada, reejecutar `configuracion/monitoreo.yml` con Ansible.
- **RTO medido:** `0.046 s` (`real 0m0.046s`) en recuperación local automática de `zabbix-agent2` mediante `/usr/local/bin/validar_recuperar_monitoreo.sh`.

## 2. Laboratorio y nodo de Córdoba (`aprovisionamiento/laboratorio/`)
- **Creación base en VirtualBox:** `make -f aprovisionamiento/laboratorio/Makefile.cordoba lab-c-up` (o `make up` para todo el laboratorio), que usa `aprovisionamiento/laboratorio/scripts/vm-lab-c.sh` y `aprovisionamiento/laboratorio/red-y-vms.yml`. El antiguo `provisionar_lab.sh` ya no existe.
- **Configuración base Windows (`ben-cor-dc01`):** la aplican por WinRM los roles `red_win` y `dc_cordoba` dentro de `lab-c-up` (AD DS, DNS, Zabbix Agent 2 y regla `10050/TCP`). `windows/setup-ben-cor-dc01.ps1` es el procedimiento manual anterior y no se usa.
