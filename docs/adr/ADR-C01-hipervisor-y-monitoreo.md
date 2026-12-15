# ADR-C01: Hipervisor del laboratorio (VirtualBox) y monitoreo (Zabbix)

- **Estado:** Aceptado
- **Fecha:** 2026-12-15
- **Responsable:** Integrante C (Córdoba / Huatusco / monitoreo)

## Contexto

El laboratorio on-premise tiene que levantar desde código las seis VMs de las
sedes (Xalapa, Coatepec, Huatusco y Córdoba), con al menos un Debian 13 y un
Windows Server 2025 (`ben-cor-dc01`), y un monitoreo que registre todos los
nodos y avise por el correo de Coatepec (U1 y U6 del proyecto).

Restricciones reales del equipo:

- No hay servidor dedicado: cada integrante trabaja en su portátil, con
  16 GB de RAM y, en algún caso, disco mecánico.
- Las seis VMs piden ~13.8 GB de RAM: no caben juntas en 16 GB.
- Los cuatro integrantes tienen que poder correr el mismo `make up` en su
  equipo, sin reinstalar el sistema operativo.

La ficha del caso sugiere un hipervisor tipo 1 (`hq-xal-hv01`) "a elección del
equipo". Esta decisión justifica por qué usamos otro.

---

## Decisión 1: hipervisor del laboratorio

### Opciones consideradas

1. **VirtualBox 7.x** (tipo 2), orquestado por línea de comandos con `VBoxManage`.
2. **Proxmox VE** (tipo 1, basado en KVM), con su API o un proveedor de OpenTofu.
3. **KVM/libvirt** directamente sobre el Linux del portátil (`virsh`, `virt-install`).

### Criterios

| Criterio | VirtualBox | Proxmox VE | KVM/libvirt |
|----------|-----------|------------|-------------|
| Corre en los portátiles que ya tenemos, sin reinstalar | Sí | No: es un sistema operativo completo; necesita una máquina dedicada | Sí, solo en Linux |
| Mismo hipervisor para los cuatro integrantes | Sí | No hay máquina común | Depende del sistema de cada uno |
| Automatizable desde código | Sí: `VBoxManage` (crear, red, reenvíos NAT, `savestate`, exportar OVA) | Sí: API REST / OpenTofu | Sí: `virsh` / XML |
| Windows Server 2025 sin pasos manuales | Sí (`VBoxManage unattended install`; caché de E/S del anfitrión en el controlador para discos lentos) | Sí | Sí, pero necesita los controladores VirtIO |
| Rendimiento | Menor (tipo 2) | El mejor | Muy bueno |
| Pausar VMs para ahorrar RAM | `savestate` en un comando | Suspensión | `virsh managedsave` |

### Decisión

**VirtualBox**, orquestado con `VBoxManage` en tres scripts, uno por
responsable, y un orquestador común:

- `aprovisionamiento/laboratorio/scripts/vm-lab-c.sh` + `red-y-vms.yml` (C).
- `aprovisionamiento/lab/control-xalapa.py` (A).
- `aprovisionamiento/laboratorio/scripts/coatepec_vbox.sh` (B).
- `scripts/raiz-lab.sh` (`make up`): ejecuta las fases en orden y pausa con
  `savestate` las VMs que la fase no necesita cuando falta RAM.

Todas comparten la red interna `raiz-lan` (`10.10.0.0/16`). Ansible entra por
reenvíos NAT en `127.0.0.1`, verificando siempre la huella del host.

Para que reconstruir sea rápido, C publica **bases cifradas** (`.ova.gpg`,
AES-256; hashes en `aprovisionamiento/laboratorio/bases.yml`). Restaurar
tarda ~2 min (`ben-hua-srv01`) y ~20 min (`ben-cor-dc01`). Si no hay bases o
llave, `RAIZ_C_MODO=auto` instala desde ISO sin intervención.

El papel de `hq-xal-hv01` lo cumple el portátil de cada integrante.

### Consecuencias aceptadas

- **No caben todas las VMs juntas en 16 GB.** `make up` pausa VMs con
  `savestate`. Mientras está pausada, una VM sale en rojo en Zabbix y no
  responde.
- **El reloj se queda atrás al reanudar.** Una VM reanudada vuelve con la hora
  de la pausa: apt rechaza firmas y Kerberos falla. Se corrige solo: el
  orquestador y los roles `red_lab_c`/`red_win` ajustan la hora si difiere
  más de 60 s. La verificación del DNS cruzado vacía cachés y reintenta.
- **Menor rendimiento que un tipo 1**, sobre todo con disco mecánico. El
  healthcheck de Keycloak necesitó `start_period: 180s`.
- **Sin alta disponibilidad ni clúster.** Para la demo basta: cualquier VM se
  reconstruye desde código (runbook de recuperación).
- **La base de Windows no pasó por `sysprep`.** Con un solo DC no afecta; un
  servidor miembro necesitaría una base regenerada o la instalación desde ISO.

---

## Decisión 2: plataforma de monitoreo

### Opciones consideradas

1. **Zabbix 7.0 LTS**: servidor + PostgreSQL + interfaz web en `hq-xal-mon01`,
   y Zabbix Agent 2 en los nodos.
2. **Prometheus + Alertmanager + Grafana**, con `node_exporter` y
   `windows_exporter`.
3. **Scripts propios** (cron + `systemctl` + correo).

### Criterios

| Criterio | Zabbix | Prometheus + Grafana | Scripts |
|----------|--------|----------------------|---------|
| Linux y Windows con plantillas listas | Sí (*Linux/Windows by Zabbix agent*) | Sí, con dos exportadores distintos | Habría que escribirlo todo |
| Alta de nodos desde código | Sí: API con la colección `community.zabbix`, más autorregistro de respaldo | Por archivo de configuración o descubrimiento | Manual |
| Alertas por correo incluidas | Sí: medio *Email* + acción | Sí, pero Alertmanager es otro componente | Hay que programarlo |
| Tablero y estado de hosts para la demo | Incluido | Grafana, que es otro servicio | No |
| Componentes que operar | 1 servidor + agentes | 3 o más servicios + exportadores | Pocos, pero sin historial |
| Continuidad con el curso (U1) | Ya usado | Nuevo | — |

### Decisión

**Zabbix 7.0 LTS** en `hq-xal-mon01` (10.10.1.12), configurado por Ansible:

- **Roles:** `configuracion/monitoreo/` (servidor y API), `configuracion/agente_zabbix/` (Agent 2 en Linux y en Windows; en Windows, ZIP oficial con sha256 fijado) y `configuracion/dc_cordoba/` (AD DS y DNS del DC).
- **Registro:** `zabbix_monitored_hosts` en `configuracion/monitoreo/defaults/main.yml` registra todos los nodos con su plantilla y grupo por sede, Windows y nube incluidos, y borra el host de fábrica duplicado.
- **Alertas:**
  - La acción *RAIZ alertas por correo* (severidad ≥ Warning, problema y recuperación) envía por el relay de Coatepec `10.10.17.10:25` desde `monitoreo@litoralcafe.mx` a `rsolis@litoralcafe.mx`. El correo sale firmado con DKIM `raiz2026`.
  - Credenciales fuera de Git (`.secrets/monitoreo.yml`).
- **Tiempos medidos** (`pruebas/medir_alerta_zabbix.py`): agente detenido → Problem en 3 min 10 s – 3 min 45 s; correo en el buzón ~1 s después; recuperación en ~1 min.

### Consecuencias aceptadas

- **Detección en ~3 minutos.** El disparador exige 3 minutos sin respuesta
  del agente, para no alertar por cortes de segundos (por ejemplo, una VM
  reanudándose).
- **Los servicios Linux no se vigilan uno por uno.** Se detecta la caída del
  agente o de la VM, el reinicio y los recursos. En Windows sí se vigila cada
  servicio automático; `AppXSvc` e `InventorySvc`, que arrancan por demanda,
  se excluyen con un macro para no generar falsas alertas. Ampliación posible:
  plantilla *Systemd by Zabbix agent 2* o comprobaciones de puerto.
- **Hosts que hoy salen en rojo:**
  - `ben-coa-mail01` y `ben-coa-nas01` no tienen agente (decisión pendiente con B).
  - `nube-app01` solo es alcanzable por el túnel WireGuard, cuyo extremo en el laboratorio no está automatizado.
- **Sin el relay no hay correo.** Si `ben-coa-mail01` está pausada, el envío
  falla tras 3 intentos y queda registrado en *Reports → Action log*.

---

## Fuentes consultadas

- Manual de Oracle VM VirtualBox 7 (cap. 8, `VBoxManage`).
- Documentación de Proxmox VE y de libvirt/KVM.
- Documentación de Zabbix 7.0: plantillas *Linux/Windows by Zabbix agent*, medios de notificación y API.
- Documentación de la colección `community.zabbix` de Ansible.
- Documentación de Prometheus, Alertmanager y `windows_exporter`.
- Prácticas de las Unidades 1 (monitoreo) y 6 (virtualización) del curso.
- Evidencia propia: `docs/runbook-laboratorio.md` (tiempos y fallos
  conocidos) y `docs/trazabilidad-integrante-c.md`.
