# Proyecto Integrador Final — "RAÍZ como Código" (`raiz-e01`)

Infraestructura como Código reproducible para **Grupo Litoral Café S.A. de C.V.**, integrando las sedes locales (`HQ-XAL`, `BEN-COA`, `BEN-HUA`, `BEN-COR`) y la sede en nube pública (`NUBE`).

## Requisitos previos

- Linux (Debian 13 recomendado) o WSL2 con `make`, `git`, `python3`, `curl`, `ssh-keygen`.
- Para pruebas locales: `podman` + `podman-compose` (o `docker` + `docker compose`).
- Para despliegue en nube: `tofu` (OpenTofu >= 1.6), `ansible-playbook`, `az` (Azure CLI autenticado con `az login`) y `k6`.

## Requisitos previos del anfitrión

El laboratorio local (Xalapa, Coatepec, Huatusco, Córdoba y monitoreo en VirtualBox) se levanta en una máquina limpia con:

```bash
make deps && make up
```

`make deps` deja listo un anfitrión Debian o Ubuntu:

1. Instala con `apt-get` (pide `sudo` si no eres root) solo los paquetes que falten: `genisoimage` y `xorriso` (semillas cloud-init de Coatepec y Xalapa), `curl`, `gnupg` (bases cifradas de Córdoba/Huatusco), `openssh-client`, `openssl`, `coreutils`, `python3`, `python3-yaml`, `python3-winrm` (Ansible hacia el DC Windows), `make` y `git`.
2. Comprueba que existan `VBoxManage` con el módulo `vboxdrv` cargado y `ansible-playbook` (más `ansible-galaxy`, `ansible-inventory`, `ansible-vault` y `ansible-doc`). No los instala porque dependen del repositorio y la versión de cada quien:
   - VirtualBox 7.x: <https://www.virtualbox.org/wiki/Linux_Downloads>; si falta `vboxdrv`, `sudo /sbin/vboxconfig`.
   - Ansible: `sudo apt install ansible-core` (>= 2.17) o `pipx install ansible-core`.
3. Instala las colecciones de Ansible de los cuatro integrantes desde `configuracion/requirements.yml` (no reinstala las que ya cumplen la versión).
4. Verifica arquitectura x86_64 y al menos 8 GB de RAM.

`make deps-verificar` hace las mismas comprobaciones sin instalar nada.

Recomendado: 16 GB de RAM y unos 40 GB libres en `$HOME`. Con menos RAM, `make up` pausa (`savestate`) las VMs que cada fase no necesita; `make lab-estado` muestra cuáles quedaron pausadas y `make lab-reanudar` las reanuda. `make lab-preflight` revisa herramientas, puertos NAT, disco, RAM y VMs ajenas en `raiz-lan` sin tocar ninguna VM.

Operación diaria, rutas de logs, tiempos medidos y guion del simulacro: [docs/runbook-laboratorio.md](docs/runbook-laboratorio.md).

El laboratorio local no usa la nube ni pide `az login`. La nube (Integrante D) va aparte con `make nube-up`, o junto con lo local con `make up-todo`.

## Punto de entrada único

```bash
# 1. Probar en local (sin consumir créditos de nube)
make local-up
make local-validate
make local-loadtest
make local-down

# 2. Desplegar en Azure desde entorno vacío (requiere az login)
make nube-up

# 3. Validar HTTPS, integridad SHA-256 y ejecutar pruebas de carga
make nube-validate
make nube-loadtest

# 4. Destruir toda la infraestructura en nube y guardar evidencia
make nube-destroy

# 5. Auditar que no existan secretos en Git
make audit-secrets

# Laboratorio local completo en VirtualBox (A, B y C), desde cero
make deps && make up
make destroy CONFIRMAR_BORRADO_VM=SI
```

## Tiempos esperados

- **Prueba local (`make local-up`)**: ~45–90 segundos.
- **Aprovisionamiento Azure + Ansible (`make nube-up`)**: ~3 minutos desde entorno vacío (61 s de configuración tras aprovisionamiento).
- **Destrucción limpia de la nube (`make nube-destroy`)**: ~1–2 minutos.

## Documentación

- [Arquitectura lógica y de red](docs/arquitectura.md)
- [ADR-001: Aprovisionamiento con OpenTofu](docs/adr/ADR-001-aprovisionamiento-opentofu.md)
- [ADR-002: Configuración con Ansible](docs/adr/ADR-002-configuracion-ansible.md)
- [ADR-003: Contenedores con Docker / Podman Compose](docs/adr/ADR-003-contenedores-docker-podman.md)
- [ADR-004: Nube pública con Azure for Students](docs/adr/ADR-004-nube-publica-azure.md)
- [Ficha técnica As-Built](docs/as-built.md)
- [Runbook de recuperación y RTO](docs/runbook-recuperacion.md)
- [Runbook operativo del laboratorio local (make up, logs, tiempos, Zabbix y simulacro)](docs/runbook-laboratorio.md)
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
| `make up` / `make destroy` | Laboratorio local completo, Xalapa incluida (`scripts/raiz-lab.sh`). La nube va en `make nube-up` / `make nube-destroy`. |

Consulta el [procedimiento y las variables de Xalapa](docs/xalapa.md), la [matriz](docs/matriz-xalapa.md), el [estado comprobado](docs/estado-xalapa.md) y las [evidencias](docs/evidencias/xalapa/README.md).
