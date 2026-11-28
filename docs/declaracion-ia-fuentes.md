# Declaración de Uso de Fuentes e Inteligencia Artificial

- **Fuentes técnicas consultadas:** Documentación oficial de OpenTofu, Ansible, FastAPI, PostgreSQL, Caddy, WireGuard, Grafana k6 y Microsoft Azure.
- **Uso de asistencia de IA:** Se utilizó asistencia de IA para estructurar el repositorio `raiz-e01`, redactar los manifiestos OpenTofu/Ansible, la aplicación FastAPI del portal de trazabilidad y los scripts de pruebas de carga.
- **Verificación:** Todo el código generado fue validado mediante `tofu validate`, `ansible-playbook --syntax-check`, despliegue local con `podman-compose`, pruebas de carga con `k6` y auditoría de secretos (`make audit-secrets`).
