# Runbook de Recuperación ante Desastres — Proyecto RAÍZ (Sede NUBE)

## Objetivo de Tiempo de Recuperación (RTO)
- **RTO medido (reconfiguración / caída de contenedor):** `47–61 segundos` mediante `make nube-up`.
- **RTO declarado (destrucción total de VM en Azure):** `<= 4 minutos` mediante `make nube-up`.

## Escenario 1: Caída de contenedor (`portal-app`, `portal-db` o `portal-proxy`)
1. **Detección:** Alerta en Zabbix (`hq-xal-mon01`) o fallo en `GET /api/health`.
2. **Recuperación automática por código (sin intervención manual):**
   ```bash
   make nube-up
   ```
3. **Verificación:**
   ```bash
   make nube-validate
   ```

## Escenario 2: Destrucción total de la VM `nube-app01` o Resource Group en Azure
1. **Detección:** Pérdida de respuesta HTTPS y caída de enlace WireGuard `wg0` en monitoreo.
2. **Recuperación desde cero:**
   ```bash
   make nube-up
   ```
   OpenTofu recrea VNet, NSG, IP pública, VM y Storage Account; Ansible instala Docker, WireGuard, Caddy y levanta el portal con los 5 lotes base.
3. **Restauración de respaldo de base de datos (si aplica):**
   ```bash
   ssh -i .secrets/ssh/raiz_nube_ed25519 raizadmin@<IP_PUBLICA> "sudo /opt/raiz/portal/backup_trazabilidad.sh --restore-test"
   ```
