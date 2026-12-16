# Declaración de Uso de Fuentes e Inteligencia Artificial

## Sede Nube y Portal (Integrante D — Rafael García Aguilar)
- **Fuentes técnicas consultadas:** Documentación oficial de OpenTofu (`opentofu.org`), Ansible, FastAPI, PostgreSQL 16, Caddy 2, WireGuard, Grafana k6, Zabbix 7.0 y Microsoft Azure for Students.
- **Uso de asistencia de IA:** Se utilizó asistencia de IA para estructurar el repositorio `raiz-e01`, redactar los manifiestos OpenTofu/Ansible, la aplicación FastAPI del portal de trazabilidad y tienda (`/tienda`, OIDC PKCE `S256`, SHA-256), los scripts de pruebas de carga (`k6`) y la documentación técnica.
- **Verificación:** Todo el código fue validado mediante `make check-all` (`tofu validate`, `ansible-playbook --syntax-check`, `bash -n`, `make audit-secrets`, `make check-red`), idempotencia Ansible (`changed=0`), despliegue y destrucción limpia en Azure (`docs/evidencias/destruccion_nube_20261216_054655.log`), prueba de carga `k6` (`21,786` peticiones, `p95 = 162.10 ms`, `0.00%` errores) y monitoreo en vivo en Zabbix a través de WireGuard.

## Anexo — Sede Coatepec (Integrante B: NAS y Correo)
- **Fuentes técnicas consultadas:** Documentación oficial de Debian 13, `mdadm`, XFS (`xfs_quota`), Samba, NFSv4, Postfix 3.10, Dovecot 2.4, OpenDKIM y Ansible (`ansible-lint`).
- **Uso de asistencia de IA:** Se empleó asistencia de IA para estructurar los roles Ansible `configuracion/almacenamiento` y `configuracion/correo`, sus plantillas Jinja2, los scripts de validación E2E/respaldos y la documentación operativa (`as-built-coatepec.md`, `runbook-coatepec.md`, `matriz-coatepec.md` y `ADR-B01`).
- **Verificación:** Todo el código fue validado en laboratorio QEMU/KVM con `ansible-lint` (perfil `production`, 0 fallos), idempotencia (`changed=0`), falla y reconstrucción en caliente de RAID 5, montaje SMB `3.1.1` desde Windows Server Core, NFSv4 (`vers=4.2`) desde Linux, envío E2E con firma DKIM, alerta SMTP de Zabbix y `make audit-secrets` en `OK`.
