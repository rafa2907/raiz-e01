# Declaración de Uso de Fuentes e Inteligencia Artificial

- **Fuentes técnicas consultadas:** Documentación oficial de OpenTofu, Ansible, FastAPI, PostgreSQL, Caddy, WireGuard, Grafana k6 y Microsoft Azure.
- **Uso de asistencia de IA:** Se utilizó asistencia de IA para estructurar el repositorio `raiz-e01`, redactar los manifiestos OpenTofu/Ansible, la aplicación FastAPI del portal de trazabilidad y los scripts de pruebas de carga.
- **Verificación:** Todo el código generado fue validado mediante `tofu validate`, `ansible-playbook --syntax-check`, despliegue local con `podman-compose`, pruebas de carga con `k6` y auditoría de secretos (`make audit-secrets`).

## Anexo — Sede Coatepec (Integrante B: NAS y Correo)
- **Fuentes técnicas consultadas:** Documentación oficial de Debian 13, `mdadm`, XFS (`xfs_quota`), Samba, NFSv4, Postfix 3.10, Dovecot 2.4, OpenDKIM y Ansible (`ansible-lint`).
- **Uso de asistencia de IA:** Se empleó asistencia de IA para estructurar los roles Ansible `configuracion/almacenamiento` y `configuracion/correo`, sus plantillas Jinja2, los scripts de validación E2E/respaldos y la documentación operativa (`as-built-coatepec.md`, `runbook-coatepec.md`, `matriz-coatepec.md` y `ADR-B01`).
- **Verificación:** Todo el código fue validado en laboratorio QEMU/KVM con `ansible-lint` (perfil `production`, 0 fallos), idempotencia (`changed=0`), falla y reconstrucción en caliente de RAID 5, montaje SMB `3.1.1` desde Windows Server Core, NFSv4 (`vers=4.2`) desde Linux, envío E2E con firma DKIM, alerta SMTP de Zabbix y `make audit-secrets` en `OK`.
