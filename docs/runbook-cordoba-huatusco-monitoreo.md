# Runbook de Recuperación — Integrante C (Córdoba, Huatusco y Monitoreo)

## 1. Monitoreo centralizado (`postgresql`, `zabbix-server`, `zabbix-agent2`)
- **Detección:** Ejecutar `sudo /usr/local/bin/validar_recuperar_monitoreo.sh` o consultar `systemctl status postgresql zabbix-server zabbix-agent2`.
- **Recuperación automática:** `/usr/local/bin/validar_recuperar_monitoreo.sh` detecta cualquier servicio inactivo y ejecuta `systemctl restart "$svc"`. Para restaurar la configuración declarada, reejecutar `configuracion/monitoreo.yml` con Ansible.
- **RTO medido:** `0.046 s` (`real 0m0.046s`) en recuperación local automática de `zabbix-agent2` mediante `/usr/local/bin/validar_recuperar_monitoreo.sh`.

## 2. Laboratorio y nodo de Córdoba (`aprovisionamiento/laboratorio/`)
- **Creación base en VirtualBox:** Ejecutar `./aprovisionamiento/laboratorio/scripts/provisionar_lab.sh` leyendo `aprovisionamiento/laboratorio/red-y-vms.yml` (respetando la disponibilidad de RAM del host).
- **Configuración base Windows (`ben-cor-dc01`):** Ejecutar `aprovisionamiento/laboratorio/windows/setup-ben-cor-dc01.ps1` en PowerShell con parámetros `-NewComputerName`, `-DomainName` y `-ZabbixServerIp` según corresponda, y validar la regla de firewall en `10050/TCP`.
