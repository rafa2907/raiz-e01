# Proyecto Integrador Final — "RAÍZ como Código" (`raiz-e01`)

Infraestructura como Código reproducible para **Grupo Litoral Café S.A. de C.V.**, integrando las sedes locales (`HQ-XAL`, `BEN-COA`, `BEN-HUA`, `BEN-COR`) y la sede en nube pública (`NUBE`).

## Requisitos previos

- Linux (Debian 13 recomendado) o WSL2 con `make`, `git`, `python3`, `curl`, `ssh-keygen`.
- Para pruebas locales: `podman` + `podman-compose` (o `docker` + `docker compose`).
- Para despliegue en nube: `tofu` (OpenTofu >= 1.6), `ansible-playbook`, `az` (Azure CLI autenticado con `az login`) y `k6`.

## Punto de entrada único

```bash
# 1. Probar en local (sin consumir créditos de nube)
make local-up
make local-validate
make local-loadtest
make local-down

# 2. Desplegar en Azure desde entorno vacío
make up

# 3. Validar HTTPS, integridad SHA-256 y ejecutar pruebas de carga
make nube-validate
make nube-loadtest

# 4. Destruir toda la infraestructura en nube y guardar evidencia
make destroy

# 5. Auditar que no existan secretos en Git
make audit-secrets
```

## Tiempos esperados

- **Prueba local (`make local-up`)**: ~45–90 segundos.
- **Aprovisionamiento Azure + Ansible (`make up`)**: ~3 minutos desde entorno vacío (61 s de configuración tras aprovisionamiento).
- **Destrucción limpia (`make destroy`)**: ~1–2 minutos.

## Documentación

- [Arquitectura lógica y de red](docs/arquitectura.md)
- [ADR-001: Aprovisionamiento con OpenTofu](docs/adr/ADR-001-aprovisionamiento-opentofu.md)
- [ADR-002: Configuración con Ansible](docs/adr/ADR-002-configuracion-ansible.md)
- [ADR-003: Contenedores con Docker / Podman Compose](docs/adr/ADR-003-contenedores-docker-podman.md)
- [ADR-004: Nube pública con Azure for Students](docs/adr/ADR-004-nube-publica-azure.md)
- [Ficha técnica As-Built](docs/as-built.md)
- [Runbook de recuperación y RTO](docs/runbook-recuperacion.md)
- [Informe de rendimiento](docs/informe-rendimiento.md)
- [Guía de integración para el equipo](docs/guia-equipo-integracion.md)
- [Declaración de uso de fuentes e IA](docs/declaracion-ia-fuentes.md)

## Xalapa corporativo

Xalapa (Parte A, equipo e01) requiere VirtualBox, una base Debian 13 clonable, una llave SSH y Ansible con `community.general` y `community.crypto`.

| Objetivo | Alcance |
|---|---|
| `XAL_BASE=hq-xal-base-prueba make crear` | Crea o reutiliza la VM de Xalapa, conserva CA y Vault, configura DNS, LDAP y Keycloak y ejecuta la validación. En un clon nuevo, exporta antes `XAL_BASE_SSH_FINGERPRINT`. |
| `make validar` | Lee y verifica los servicios de la VM de Xalapa. |
| `make destruir CONFIRMAR_BORRADO_VM=SI` | Elimina exclusivamente una copia Xalapa de recuperación identificada por UUID, apagada, con nombre, puerto y red separados. Requiere autorización de borrado. |
| `make up` / `make destroy` | Objetivos existentes de nube del equipo. |

Consulta el [procedimiento y las variables de Xalapa](docs/xalapa.md), la [matriz](docs/matriz-xalapa.md), el [estado comprobado](docs/estado-xalapa.md) y las [evidencias](docs/evidencias/xalapa/README.md).
