# Proyecto Integrador Final — "RAÍZ como Código" (`raiz-e01`)

Infraestructura como Código reproducible para **Grupo Litoral Café S.A. de C.V.**, integrando las sedes locales (`HQ-XAL`, `BEN-COA`, `BEN-HUA`, `BEN-COR`) y la sede en nube pública (`NUBE`).

## Requisitos previos

- Linux (Debian 13 recomendado) o WSL2 con `make`, `git`, `python3`, `curl`, `ssh-keygen`.
- Para pruebas locales: `podman` + `podman-compose` (o `docker` + `docker compose`).
- Para despliegue en nube: `tofu` (OpenTofu >= 1.6), `ansible-playbook`, `az` (Azure CLI autenticado con `az login`) y `k6`.

## Requisitos previos del anfitrión

El laboratorio local (Xalapa, Coatepec, Huatusco, Córdoba y monitoreo en VirtualBox) se levanta desde un anfitrión preparado con:

```bash
make deps
make lab-preparar
make up
```

`make deps` deja listo un anfitrión Debian o Ubuntu:

1. Instala con `apt-get` (pide `sudo` si no eres root) solo los paquetes que falten: `genisoimage` y `xorriso` (semillas cloud-init de Coatepec y Xalapa), `curl`, `gnupg` (bases cifradas de Córdoba/Huatusco), `openssh-client`, `openssl`, `coreutils`, `python3`, `python3-yaml`, `python3-winrm` (Ansible hacia el DC Windows), `make` y `git`.
2. Comprueba que existan `VBoxManage` con el módulo `vboxdrv` cargado y `ansible-playbook` (más `ansible-galaxy`, `ansible-inventory`, `ansible-vault` y `ansible-doc`). No los instala porque dependen del repositorio y la versión de cada quien:
   - VirtualBox 7.x: <https://www.virtualbox.org/wiki/Linux_Downloads>; si falta `vboxdrv`, `sudo /sbin/vboxconfig`.
   - Ansible: `sudo apt install ansible-core` (>= 2.17) o `pipx install ansible-core`.
3. Instala las colecciones de Ansible de los cuatro integrantes desde `configuracion/requirements.yml` (no reinstala las que ya cumplen la versión).
4. Verifica arquitectura x86_64 y al menos 8 GB de RAM (mínimo técnico; se recomiendan 16 GB, ver abajo).

VirtualBox y Ansible se instalan según sus instrucciones oficiales antes de `make deps`; `make deps` los comprueba, pero no instala VirtualBox ni el módulo del kernel. `make lab-preparar` valida los insumos específicos de las VMs C y descarga las bases cifradas cuando las credenciales coinciden. `make up` repite esta comprobación antes de iniciar cualquier fase.

### Primera ejecución en otra máquina

Las bases Debian y Windows de Integrante C están cifradas y no incluyen sus claves en este repositorio público. Para restaurarlas, un integrante debe entregar por un canal privado el archivo completo `lab-c.tar` con `.secrets/lab-c/`. No lo subas a Git ni pegues sus contenidos en un chat. Impórtalo **antes** de `make lab-preparar`; si primero generas secretos locales, el script los conserva y no puede descifrar las bases del equipo:

```bash
cd ~/adminServ/raiz-e01
umask 077
mkdir -p .secrets
tar -xf ~/Descargas/lab-c.tar -C .secrets
find .secrets/lab-c -type d -exec chmod 700 {} +
find .secrets/lab-c -type f -exec chmod 600 {} +
```

Si no se dispone del paquete privado, prepara las ISOs oficiales indicadas en `aprovisionamiento/laboratorio/red-y-vms.yml` y `bases.yml`. Instala desde ISO así:

```bash
RAIZ_C_MODO=iso make lab-preparar
RAIZ_C_MODO=iso make up
```

`make lab-preparar` comprueba las huellas de las claves, la compatibilidad de las bases, los SHA-256 y la disponibilidad de las ISOs necesarias. En modo `auto`, acepta una base compatible o una ISO verificada para cada VM. Si no hay una ruta válida para todas, termina antes de crear o borrar VMs y explica qué insumo falta. `make reconstruir CONFIRMAR_BORRADO_VM=SI` también ejecuta esta preparación antes de borrar el laboratorio.

`make deps-verificar` hace las mismas comprobaciones sin instalar nada.

### Equipo recomendado

| Recurso | Recomendado (mínimo práctico) | Cómo comprobarlo |
|---------|-------------------------------|------------------|
| RAM | **16 GB** | `free -g` |
| Disco libre en `$HOME` | **40 GB** (VMs, bases cifradas e imágenes) | `df -h ~` |
| CPU | **x86_64 con virtualización `VT-x` / `AMD-V` activada en el BIOS/UEFI** | `grep -cE 'vmx\|svm' /proc/cpuinfo` (mayor que 0) |
| Sistema | Debian 13 o Ubuntu reciente, VirtualBox 7.x, Ansible ≥ 2.17 | `make deps-verificar` |

**Con menos de 16 GB no se recomienda.** Las seis VMs piden ~13.8 GB y no caben juntas ni con 16 GB: `make up` pausa (`savestate`) las que cada fase no necesita. La fase más exigente es la de Córdoba, que necesita **~6.1 GB libres a la vez** (`hq-xal-mon01` 2 GB + `ben-cor-dc01` 3 GB + 1 GB de margen). `make deps-verificar` acepta desde 8 GB, pero con 8 GB y un escritorio abierto esa fase suele fallar con «Faltan N MB de RAM».

`make lab-preflight` revisa herramientas, puertos NAT, disco, RAM y VMs ajenas en `raiz-lan` sin tocar ninguna VM. `make lab-estado` muestra qué VMs quedaron pausadas y `make lab-reanudar` las reanuda.

### Ajustes opcionales según el equipo

Variables que ya existen; ninguna es obligatoria:

| Situación | Ajuste |
|-----------|--------|
| Disco mecánico o equipo lento (una VM de Córdoba/Huatusco agota la espera) | `RAIZ_C_ESPERA_MIN=120 make up` (60 min Linux / 90 min Windows por defecto) |
| RAM justa | `RAIZ_MARGEN_RAM_MB=512 make up` y `margen_ram_mb: 512` en `aprovisionamiento/laboratorio/red-y-vms.yml` (el margen se comprueba en los dos sitios) |
| Más RAM o SSD | Sin cambios: si hay RAM libre no pausa nada. Opcional: más `vcpu`/`ram_mb` para las VMs de C en `red-y-vms.yml` |
| Retomar sin repetir lo hecho | `RAIZ_FASES="huatusco cordoba verificar" make up` |
| ISOs o bases en otra carpeta | `RAIZ_C_ISO_DIR=/ruta`, `RAIZ_C_BASES_DIR=/ruta` |
| Puertos NAT ocupados por otro programa | Coatepec: `RAIZ_COA_MAIL_SSH`, `RAIZ_COA_NAS_SSH`. C: `reenvios` en `red-y-vms.yml` **y** `RAIZ_C_MON_PORT` / `RAIZ_C_HUA_PORT` / `RAIZ_C_COR_PORT` |

RAM, CPU y disco de Xalapa (A) y Coatepec (B) son fijos en sus scripts. Detalle en el [runbook del laboratorio](docs/runbook-laboratorio.md#9-requisitos-y-ajustes-por-equipo).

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

# 3. Validar HTTPS, integridad SHA-256, respaldos y pruebas de carga
make nube-validate
make nube-backup
make nube-loadtest

# 4. Conectar túnel WireGuard y sincronizar SSO Keycloak <-> Nube
sudo make lab-vpn
sudo make lab-sso-tunel
make nube-sso-sync

# 5. Destruir toda la infraestructura en nube y guardar evidencia
make nube-destroy

# 6. Auditar secretos, portabilidad entre redes y sintaxis completa
make check-red
make check-all

# Laboratorio local completo en VirtualBox (A, B y C), desde cero
make deps && make lab-preparar && make up
make destroy CONFIRMAR_BORRADO_VM=SI
make reconstruir CONFIRMAR_BORRADO_VM=SI  # verifica insumos antes de borrar y luego ejecuta make up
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
