# Guía de Integración Final del Equipo (A, B, C y D)

1. **Preparar entorno y secretos locales:**
   ```bash
   make deps
   make secrets
   ```
2. **Matriz de IPs y servicios unificados:**
   - `hq-xal-idp01` (`10.10.1.11`): BIND DNS, OpenLDAP, Keycloak (`https://sso.litoralcafe.mx/realms/litoralcafe`), PKI (`pki/ca.crt`).
   - `hq-xal-mon01` (`10.10.1.12`): Zabbix Server 7.0 (`http://127.0.0.1:18012/zabbix`), alertas SMTP vía `ben-coa-mail01`.
   - `ben-coa-mail01` (`10.10.17.10`): Postfix, Dovecot, OpenDKIM (`raiz2026`), buzón de alertas `rsolis@litoralcafe.mx`.
   - `ben-coa-nas01` (`10.10.17.11`): NAS RAID 5 (Samba/NFSv4) + `zabbix-agent2`.
   - `ben-hua-srv01` (`10.10.33.10`): Nodo Huatusco + `zabbix-agent2`.
   - `ben-cor-dc01` (`10.10.49.10`): Windows Server 2025 AD DS (`ad.litoralcafe.mx`) + `zabbix-agent2`.
   - `nube-app01` (`10.20.1.10` / túnel `10.10.240.1`): Portal + Tienda (FastAPI, PG 16, Caddy 2 HTTPS), `zabbix-agent2` ligado a `10.10.240.1:10050`.
3. **Flujo integrado de despliegue y sincronización SSO:**
   ```bash
   make up              # Levanta Xalapa -> Coatepec -> DKIM -> Huatusco/Monitoreo -> Córdoba
   make nube-up         # Aprovisiona Azure y configura Portal + Tienda + WireGuard
   sudo make lab-vpn      # Activa WireGuard en el laboratorio y rutas en hq-xal-mon01
   sudo make lab-sso-tunel # Expone Keycloak (443) en 127.0.0.1 y 10.10.240.2 hacia hq-xal-idp01
   make nube-sso-sync     # Sincroniza secretos, CA activa y orígenes HTTPS en Keycloak y nube
   make nube-validate   # Valida HTTPS, SHA-256 y métricas
   make nube-backup     # Respaldo PG + --restore-test + subida a Azure Blob
   ```
4. **Validación estática y de portabilidad:**
   ```bash
   make check-all
   ```
