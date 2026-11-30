# Guía de Integración Final del Equipo (A, B, C y D)

1. **Clonar y preparar secretos locales:**
   ```bash
   make secrets
   ```
2. **Integrante A (HQ-XAL — Keycloak / OIDC PKCE S256 / DNS):**
   - En `inventario/group_vars/all/directorio.yml`, registrar las URLs reales de `portal-trazabilidad` y `tienda` (sin comodines, PKCE `S256` obligatorio).
   - Callbacks HTTPS exactos del portal en la nube:
     - `https://trazabilidad.<IP-guiones>.sslip.io/auth/callback`
     - `https://tienda.<IP-guiones>.sslip.io/tienda/callback`
   - Pasar `oidc_enabled=true`, `oidc_issuer_url`, `oidc_client_secret` y `oidc_tienda_client_secret` al despliegue de nube; Ansible copiará automáticamente `pki/ca.crt` si existe en el nodo de control.
3. **Integrante B (BEN-COA — Correo / NAS RAID 5 / Respaldos):**
   - Conectar al túnel WireGuard usando `.secrets/wireguard/wg-raiz-lab.conf` (`10.10.240.2/24`).
   - Recolectar respaldos de `10.10.240.1:/var/backups/raiz-trazabilidad/` o del contenedor Blob `respaldos-trazabilidad`.
4. **Integrante C (BEN-COR / BEN-HUA — Virtualización / Zabbix):**
   - Alinear la IP de Zabbix (`10.10.1.20` en `monitoreo/defaults/main.yml` vs `10.10.1.12` en `principal.yml`) y las subredes de Córdoba/Huatusco (`10.10.49.x`/`10.10.33.x` vs `10.10.30.x`).
   - Registrar el host `nube-app01` (`10.10.240.1:10050`) en Zabbix Server.
5. **Validación de sintaxis de todo el equipo:**
   ```bash
   make check-all
   ```
