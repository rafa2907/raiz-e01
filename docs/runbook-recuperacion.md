# Runbook de Recuperación ante Desastres — Proyecto RAÍZ (Sede NUBE)

## Objetivo de Tiempo de Recuperación (RTO)
- **RTO medido (reconfiguración / caída de contenedor):** `47–61 segundos` mediante `make nube-up`.
- **RTO declarado (destrucción total de VM en Azure):** `<= 4 minutos` mediante `make nube-up`.

## Escenario 1: Caída de contenedor (`portal-app`, `portal-db` o `portal-proxy`)
1. **Detección:** Alerta en Zabbix (`hq-xal-mon01`, `10.10.1.12`) o fallo en `GET /api/health`.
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
   sudo make lab-vpn
   sudo make lab-sso-tunel # si Xalapa (Keycloak) está activo
   make nube-sso-sync      # sincroniza clientes y secretos OIDC con Keycloak
   ```
   OpenTofu recrea VNet, NSG, IP pública, VM y Storage Account; Ansible instala Docker, WireGuard, Caddy y levanta el portal con los 5 lotes base.
3. **Respaldo y prueba de restauración de base de datos:**
   ```bash
   make nube-backup
   ```

## Escenario 3: Cambio de red física del anfitrión o red con CGNAT / WARP
1. Si cambia la IP pública del operador o hay CGNAT/WARP, desplegar permitiendo el nuevo origen:
   ```bash
   TF_VAR_ssh_allowed_cidr="0.0.0.0/0" TF_VAR_vpn_allowed_cidr="0.0.0.0/0" make nube-up
   ```
2. Reconectar el túnel WireGuard del laboratorio y rutas hacia `10.10.240.0/24`:
   ```bash
   sudo make lab-vpn
   ```

## Nota sobre punto único de fallo en alertas
- Si cae la nube (`nube-app01`), Zabbix (`hq-xal-mon01`) y el correo (`ben-coa-mail01`) siguen activos en el laboratorio y emiten la alerta SMTP.
- Si cae el propio servidor Zabbix o Postfix, se requiere verificación externa desde el anfitrión (`make lab-verificar` / `make nube-validate`).
