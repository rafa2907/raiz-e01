# Guía de Integración para el Equipo (A, B, C y D)

1. **Clonar y preparar secretos locales:**
   ```bash
   make secrets
   ```
2. **Integrante A (HQ-XAL - Keycloak / OIDC / DNS):**
   - Crear cliente `portal-trazabilidad` en el realm `litoralcafe`.
   - Pasar `oidc_enabled=true`, `oidc_issuer_url` y `oidc_client_secret` en el inventario de Ansible.
3. **Integrante B (BEN-COA - NAS / Respaldos):**
   - Conectar al túnel WireGuard usando `.secrets/wireguard/wg-raiz-lab.conf` (`10.10.240.2/24`).
   - Recolectar respaldos de `/var/backups/raiz-trazabilidad/` o del contenedor Blob `respaldos-trazabilidad`.
4. **Integrante C (HQ-XAL - Zabbix):**
   - Registrar el host `nube-app01` (`10.10.240.1:10050`) en Zabbix Server (`10.10.1.20`).
