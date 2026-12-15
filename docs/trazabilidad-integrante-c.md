# Trazabilidad — Integrante C (Córdoba, Huatusco y monitoreo)

Rama: `fix/integrante-c-monitoreo-lab` · Base de comparación: `main` (`8bb7be1`) · Corte: 2026-12-14.

Este documento registra qué se cambió respecto a `main`, por qué, cómo se
verificó y qué queda pendiente antes y durante la integración con A, B y D.
No contiene secretos: todos viven en `.secrets/` (ignorado por Git).

## 1. Alcance del bloque C

| Entregable | Nodo / artefacto | Valor del plan |
|---|---|---|
| Monitoreo centralizado | `hq-xal-mon01` (Debian 13, Zabbix 7.0.22 + PostgreSQL + Apache) | `10.10.1.12/16` |
| Agente Zabbix Linux / Windows | rol `configuracion/agente_zabbix` | Server/ServerActive `10.10.1.12`, `HostMetadata=RAIZ-<sede> <SO>` |
| Nodo Huatusco | `ben-hua-srv01` (Debian 13) | `10.10.33.10/16` |
| Controlador de dominio Córdoba | `ben-cor-dc01` (Windows Server 2025) | `10.10.49.10/16`, bosque `ad.litoralcafe.mx`, NetBIOS `LITORAL`, DNS |
| Aprovisionamiento por código | `aprovisionamiento/laboratorio/` (VirtualBox) | VMs desde ISO o restauradas de bases |
| Imágenes base cifradas | `raiz-base-debian13`, `raiz-base-ws2025` (`.ova.gpg`) | sha256 + `drive_id` en `bases.yml` |
| Hora | `systemd-timesyncd` (Linux), `w32tm` (DC) | `pool.ntp.org` |
| Secretos fuera de Git | `.secrets/lab-c/`, `.secrets/monitoreo.yml` | generados por script, nunca sobrescritos |
| Idempotencia | `make -f aprovisionamiento/laboratorio/Makefile.cordoba lab-c-up` | `changed=0` en la segunda pasada |

## 2. Estructura de archivos

```
aprovisionamiento/laboratorio/
├── Makefile.cordoba            # punto de entrada: lab-c-up, -crear, -config, -check, -verificar,
│                               #   -estado, -destruir, -bases, -bases-obtener, -bases-verificar
├── red-y-vms.yml               # fuente única: red raiz-lan /16, bases y VMs (IP, MAC, RAM, reenvíos)
├── bases.yml                   # manifiesto de bases: sha256 (.ova.gpg y .ova), tamaño, drive_id, ISO
├── requirements.yml            # colecciones Ansible (zabbix, postgresql, general, posix, windows, ad)
├── postinstall/
│   ├── debian-preseed.cfg      # instalación desatendida de Debian 13
│   ├── debian-bootstrap.sh.tpl # identidad: llave de host, machine-id, nombre, IP fija
│   └── windows-bootstrap.ps1   # WinRM NTLM cifrado, sin Basic ni autologon, sin unattend
├── scripts/vm-lab-c.sh         # crea/restaura/verifica/destruye VMs; construye, cifra y baja bases
├── windows/setup-ben-cor-dc01.ps1   # OBSOLETO (ver §6, P3): sustituido por red_win + dc_cordoba
└── ben-cor-lab.md              # OBSOLETO (ver §6, P3)

configuracion/
├── laboratorio_c.yml           # play: red_lab_c → agente_zabbix (Linux) → red_win/dc_cordoba/agente (Windows) → monitoreo.yml
├── monitoreo.yml               # play: servidor Zabbix + registro por API (httpapi)
├── inventarios/integrante_c.yml# hosts por reenvíos NAT 127.0.0.1, huella SSH estricta, WinRM NTLM
├── monitoreo/                  # PostgreSQL, Zabbix server/frontend/agent2, bootstrap de Admin, API
├── agente_zabbix/              # tasks/linux.yml (apt) · tasks/windows.yml (ZIP oficial)
├── red_lab_c/                  # Linux: nombre, /etc/hosts, IP fija en enp0s8, NTP
├── red_win/                    # Windows: adaptadores por MAC, IP fija, DNS sin NAT, w32tm
└── dc_cordoba/                 # AD DS + DNS, reenviadores, limpieza de registros del NAT

scripts/
├── generar-secretos-lab-c.sh   # llave Ansible, llaves de host, known_hosts, claves Windows/DSRM, bases.pass
└── generar-secretos-monitoreo.sh   # .secrets/monitoreo.yml (BD y Admin de Zabbix)

.secrets/ (fuera de Git)
├── lab-c/{ssh/, hostkeys/, known_hosts, ansible_password, windows_admin_password,
│          ad_safe_mode_password, bases.pass}
└── monitoreo.yml
```

## 3. Cambios respecto a `main` y justificación

### 3.1 Monitoreo (`hq-xal-mon01`)

| Commit | Cambio | Justificación técnica |
|---|---|---|
| `020b3a8` | Tareas de BD (usuario PostgreSQL, importación del esquema si falta, `DBPassword`), handlers y variables | El rol de `main` no creaba la BD ni el esquema. Las contraseñas por defecto que agregó este commit se quitaron en `cabef78`. |
| `7aa6e62` | Esquema SQL, login a la API y frontend en Debian 13 | Debian 13 trae el esquema en `/usr/share/zabbix-server-pgsql/{schema,images,data}.sql.gz` (se importa con `ON_ERROR_STOP`); `register/retries/until` de `user.login` eran parámetros inválidos del módulo `uri`; el frontend de Debian lee `/etc/zabbix/zabbix.conf.php`; Apache y el módulo PHP son solo "Recommends". |
| `565184d` | Inventario de pruebas del Integrante C | Entorno reproducible propio sin tocar inventarios de otros. |
| `cabef78` | Credenciales a `.secrets/monitoreo.yml`; se dejan de generar `/etc/zabbix/hosts_raiz.json` y `alertas_correo.conf` (y se borran) | Sin contraseñas por defecto en Git; el rol se detiene si faltan. `bootstrap_admin.yml` cambia la clave de fábrica de Admin una sola vez. Esos dos archivos no los lee Zabbix. |
| `7752793` | Registro de grupos, nodos con plantilla y autorregistro de respaldo con `community.zabbix` (`tasks/api.yml`) | El registro real de hosts en Zabbix es por API; antes solo existía un JSON que Zabbix no lee. |
| `f84d7e0` | ansible-lint (perfil production) y yamllint | Calidad base exigida por el proyecto. |
| `ecb57ca` | BD de Zabbix con el usuario `zabbix` como dueño; se elimina `provisionar_lab.sh` | En PostgreSQL ≥ 15 (Debian 13 trae 17) solo el dueño puede crear tablas en `public`: la importación fallaba con *permission denied*. El script viejo (creaba VMs como `Windows2022_64`/`Debian12_64` sin instalar) lo sustituye `vm-lab-c.sh`. |
| `60cce43` | `httpapi` solo en las tareas de API; `esc_period` fijo | Como variable de play, `httpapi` también afectaba a las tareas delegadas; `community.zabbix` 4.1 falla sin `esc_period` en autorregistro. |
| `87fefac` | El autorregistro de respaldo excluye los hosts del registro estático | Cada reinicio de un agente ya registrado lo metía en `RAIZ-Autoregistro` y el registro estático lo sacaba: `changed` en cada pasada. |

### 3.2 Laboratorio, bases y VMs

| Commit | Cambio | Justificación técnica |
|---|---|---|
| `77f29d2` | VMs por código desde ISO (`vm-lab-c.sh`, preseed, bootstrap) | Reconstrucción sin pasos manuales; solo toca VMs con la marca `raiz/owner=integrante-c`. |
| `532c5b6` | Rol `red_lab_c` e inventario por reenvíos NAT con huella estricta | IP del plan en `raiz-lan`; `known_hosts` generado desde llaves de host pregeneradas: nunca se acepta una huella a ciegas. |
| `4a441a9` | Identidad propia al restaurar desde base | Cada copia recibe su llave de host, machine-id, nombre e IP: no hay clones idénticos en la red. |
| `b238a98` | Bases limpias cifradas (`gpg`, AES-256) y restauración en minutos | El RTO desde ISO era de decenas de minutos; restaurar de base Debian tarda ~2 min. Paquetes precargados para no depender del mirror. |
| `1f1dca6` | sha256 de las bases en `bases.yml` | Integridad verificable del `.ova.gpg` y del `.ova` descifrado. |
| `8f9b7b7` | `drive_id` de ambas bases | Descarga desde Google Drive verificada: Debian bajada completa y sha256 OK; WS2025 comprobada por tamaño (12 393 810 788 B) y primer KB idéntico, sin bajar 12,4 GB. |
| `1c7bf3f` | Fase 3.2: `ben-hua-srv01` y rol `agente_zabbix` (Linux) | El sellado de la base borra los índices de apt: el rol hace `update_cache` (solo índices) y el `.deb` sale de la caché. `zabbix_server_ip` pasa a `all.vars` para que lo lean los agentes. |
| `5d915b8` | NTP con `systemd-timesyncd` en `red_lab_c` | `hq-xal-mon01` iba ~2 h 10 min atrasado y ninguna VM tenía NTP (dispara "System time is out of sync"). |
| `c0c61e7` | Identidad de Windows al restaurar (`identidad_windows`) | La copia conservaba `raiz-base-ws25` y no tenía IP. Se renombra antes de cualquier rol porque un DC no se renombra; adaptadores identificados por MAC (`nat`, `raiz-lan`). |
| `769250c` | Fase 3.3: `ben-cor-dc01` (roles `red_win`, `dc_cordoba`, agente Windows) | Ver §3.3. |

### 3.3 Decisiones de la Fase 3.3 (`ben-cor-dc01`)

- **IP `10.10.49.10`, dominio `ad.litoralcafe.mx`, NetBIOS `LITORAL`:** coinciden con
  `principal.yml` (`nodos`), con el reenvío condicional del DNS de Xalapa
  (`configuracion/dns/defaults`) y con el registro de Zabbix. El script viejo
  usaba `cor.int.litoralcafe.mx`, que nadie reenviaba.
- **3072 MB de RAM:** permiten crear la VM con el margen de 1024 MB del anfitrión
  sin tocar las VMs de otros integrantes.
- **DNS solo en la LAN:** aunque el adaptador `nat` no se registre, el servicio
  DNS publicaba `10.0.2.15`. Se fija con `dnscmd /ResetListenAddresses`
  (`Set-DnsServerSetting` no lo cambia) y se borran los A ajenos al plan.
- **A de la raíz:** Netlogon falla al registrar en el primer arranque como DC
  (el DNS aún no responde); el rol ejecuta `nltest /dsregdns` si falta.
- **`::1` en el cliente DNS:** lo pone la promoción en IPv6; sin incluirlo,
  `win_dns_client` cambiaba en cada pasada.
- **Agente Windows: de MSI a ZIP.** En este DC `msiexec` se quedaba colgado al
  arrancar, sin escribir siquiera su log (`/L*V`), igual por WinRM con
  `Administrador`, con `become: SYSTEM` y desde una tarea programada como
  `SYSTEM` fuera de WinRM. Por tanto el problema es Windows Installer de la VM,
  no Ansible. El ZIP oficial 7.0.22 (sha256 fijado: Zabbix no publica `.sha256`)
  no usa Windows Installer: se extrae en `C:\Program Files\Zabbix Agent 2` y
  `zabbix_agent2.exe -i` registra el servicio. Ventaja adicional: no queda la
  regla de firewall que crea el MSI; la única es la nuestra (10050/TCP solo
  desde `10.10.1.12`).
- **Recuperación del servicio del agente:** reinicio automático a los 60 s. El
  anfitrión con poca RAM llegó a congelar el DC ~18 s y el agente se cerró.
- **DSRM:** `.secrets/lab-c/ad_safe_mode_password`, generado con la misma
  complejidad que la clave de Windows.

## 4. Verificación (2026-12-14)

| Prueba | Resultado |
|---|---|
| `lab-c-up` (segunda pasada, 3 VMs) | `rc=0`; `changed=0` en `hq-xal-mon01`, `ben-hua-srv01` y `ben-cor-dc01` |
| Lint | `yamllint` OK; `ansible-lint` perfil production sin fallos |
| Restauración desde base | `ben-hua-srv01` ~2 min; `ben-cor-dc01` ~20 min (descifrado de 12,4 GB) |
| AD | `Get-ADDomain`: `ad.litoralcafe.mx` / `LITORAL`, nivel `Windows2025Domain`, PDC `ben-cor-dc01` |
| DNS del DC | A de la raíz y del DC = `10.10.49.10` (sin `10.0.2.15`); SRV `_ldap` 389, `_kerberos` 88, `_gc` 3268; resolución a internet por 1.1.1.1/9.9.9.9 |
| `dcdiag /test:dns /test:advertising /test:services /test:netlogons /test:sysvolcheck` | sin errores |
| Hora | Linux `NTPSynchronized=yes`; DC con origen `pool.ntp.org` |
| Zabbix | `hq-xal-mon01`, `ben-hua-srv01`, `ben-cor-dc01` con interfaz disponible y `agent.ping=1`; grupos `RAIZ-Xalapa/Huatusco/Cordoba` |
| Firewall DC | `RAIZ Zabbix Agent 2 (10050)` solo desde `10.10.1.12` |
| Secretos | `.secrets/` en `.gitignore`, 0 archivos versionados; sin claves ni llaves en el diff contra `main` |

## 5. Estado por entregable

| Entregable | Estado |
|---|---|
| Monitoreo en `hq-xal-mon01` (servidor, BD, frontend, API, registro de nodos) | Cubierto y verificado |
| Agente Zabbix Linux y Windows | Cubierto y verificado en los nodos de C |
| Bases cifradas en Drive con hashes | Cubierto y verificado |
| `ben-hua-srv01` `10.10.33.10/16` | Cubierto y verificado |
| `ben-cor-dc01` `10.10.49.10/16`, AD DS + DNS | Cubierto y verificado, incluido el reenvío DNS con Xalapa (P7) |
| NTP | Cubierto y verificado |
| Secretos fuera de Git | Cubierto y verificado |
| Idempotencia `changed=0` | Cubierto y verificado |
| Alertas por correo de Zabbix | Verificado en vivo (P1): Problem → correo en el buzón de `rsolis` |

## 6. Pendientes del bloque C

| # | Pendiente | Detalle |
|---|---|---|
| P1 | Alertas SMTP — **en código** | `tasks/api.yml`: medio `Email` de fábrica habilitado hacia `10.10.17.10:25` (sin auth, conserva las plantillas), `Admin` con `rsolis@litoralcafe.mx` (grupos y rol actuales) y acción `RAIZ alertas por correo` (severidad ≥ warning, problema y recuperación). **Verificado 2026-12-15:** agente de `ben-hua-srv01` detenido → Problem en 225 s, correo firmado con DKIM en `Maildir` de `rsolis` 1.1 s después, *Resolved* 55.6 s tras levantarlo (`pruebas/resultados/zabbix_tiempos_ben-hua-srv01_20261215_084246.json`, runbook §6 y §10). |
| P2 | Host de fábrica `Zabbix server` — **verificado** | `tasks/api.yml` lo elimina por API (`zabbix_host_fabrica`); `hq-xal-mon01` ya tiene `Zabbix server health`. **Verificado 2026-12-15** por API: `host.get` de `Zabbix server` vacío; `hq-xal-mon01` con *Linux by Zabbix agent* + *Zabbix server health*. |
| P3 | Documentación propia desactualizada | `docs/as-built-cordoba-huatusco-monitoreo.md`, `docs/runbook-cordoba-huatusco-monitoreo.md`, `aprovisionamiento/laboratorio/ben-cor-lab.md`, `configuracion/monitoreo/README.md`, `configuracion/monitoreo/notas-zabbix.md` (IP `10.10.1.20`, `hosts_raiz.json`, `provisionar_lab.sh`, `cor.int`). `windows/setup-ben-cor-dc01.ps1` obsoleto. |
| P4 | Base WS2025 sin sysprep | El SID del dominio salió del SID de la base: otro Windows restaurado de `raiz-base-ws2025` no podría unirse. Reconstruir con sysprep antes de crear servidores miembro. |
| P5 | Windows Installer en el DC | `msiexec` colgado y eventos `WindowsWcpOtherFailure3`. Reparar (`DISM /RestoreHealth`, `sfc /scannow`) si se instala otro MSI. |
| P6 | IP de `nube-app01` | Zabbix la registra en `10.10.240.1` (`red-y-vms.yml: nube_app_target`) y `principal.yml` dice `10.20.1.10`. Confirmar con D (agente por WireGuard). |
| P7 | Reenvío DNS DC ↔ Xalapa — **verificado** | Ida y vuelta con `/16`: Xalapa resuelve `*.ad.litoralcafe.mx` por `static-stub` → `10.10.49.10` (sin pasar por los reenviadores globales, `9aee1e0`) y el DC reenvía `int.litoralcafe.mx` → `10.10.1.11`. Lo comprueba la verificación de `make up` (vacía cachés y reintenta, `ca8c724`): `pruebas/resultados/make-up-verificar-2026-12-15-0817.log`. |
| P8 | Reconstruir bases (menor) | `commit: 532c5b6+cambios` en `bases.yml`; la base Debian aún no trae `systemd-timesyncd` precargado. |

## 7. Checklist de integración

Antes de fusionar:

- [x] P1 y P2 en código y verificados en vivo (2026-12-15).
- [ ] P3: documentación de C alineada con esta rama.
- [x] `lab-c-up` con `changed=0` en la rama de integración (`make-up-verificar-2026-12-15-0817.log`).

Con el equipo (estado en `feat/integracion-unificada`):

- [x] **A:** `/16` en toda `raiz-lan`: `principal.yml` (`lab_prefijo: 16`),
      `control-xalapa.py` (`DEFAULT_LAN_PREFIX = 16`), `coatepec_vbox.sh` y
      `red-y-vms.yml`.
- [x] **A:** reenvío `ad.litoralcafe.mx` → `10.10.49.10` y vuelta (P7):
      verificado por `make up` el 2026-12-15.
- [x] **Puertos NAT:** `ben-coa-nas01` pasa de 2212 a 2214 (2212 es de
      `hq-xal-mon01`). `make lab-preflight` rechaza cualquier VM encendida con
      un puerto del plan que no le corresponde (incluido `hq-xal-ws01`, que
      `docs/inventario-xalapa.md` documenta en 2212).
- [x] **`10.10.1.20` → `10.10.1.12`** en correo (`mail_trusted_networks`),
      portal (`portal.env.j2`, `compose.yaml`, `.env.example`) y documentos
      vigentes.
- [x] **B:** alerta E2E de Zabbix por el relay de Coatepec (P1), en vivo
      (2026-12-15, firmada con DKIM `raiz2026`).
- [ ] **D:** IP de `nube-app01` (P6), ruta WireGuard y FQDN/IP de Portal y
      Tienda en `configuracion/vars/integracion.yml` (`raiz_nube_servicios`).
- [ ] **A/B:** agentes en `hq-xal-idp01` (`zabbix_xalapa` de A),
      `ben-coa-mail01` y `ben-coa-nas01`.
- [x] `Makefile` raíz: `make up` / `make destroy` → `scripts/raiz-lab.sh`
      (orden Xalapa → Coatepec → DKIM → Huatusco/monitoreo → Córdoba, con
      pausas por RAM); la nube queda en `nube-up` / `up-todo`.
- [x] `site.yml` en el orden acordado, con `laboratorio_c.yml` después de
      correo y DKIM.
- [x] Inventario unificado sin `-K`: `integrante_c.yml` + `coatepec_lab.yml`
      + el inventario privado de Xalapa (`make lab-inventario`).

## 8. Operación rápida

```bash
# Todo (requisitos, secretos, VMs, configuración):
make -f aprovisionamiento/laboratorio/Makefile.cordoba lab-c-up
# Solo una VM / solo Ansible acotado:
make -f aprovisionamiento/laboratorio/Makefile.cordoba lab-c-crear VMS=ben-cor-dc01
make -f aprovisionamiento/laboratorio/Makefile.cordoba lab-c-config LIMIT=ben-cor-dc01
# Bases (ligadas a .secrets/lab-c/ completo del equipo; vm-lab-c.sh comprueba
# bases.pass en ~1 s y explica qué falta antes de intentar restaurar):
make -f aprovisionamiento/laboratorio/Makefile.cordoba lab-c-bases-verificar
RAIZ_C_BASES_DIR=/ruta/temporal make -f aprovisionamiento/laboratorio/Makefile.cordoba lab-c-bases-obtener
```

Zabbix: estado y tiempos de alerta (Problem, correo en `ben-coa-mail01`, recuperación):

```bash
python3 pruebas/medir_alerta_zabbix.py estado
python3 pruebas/medir_alerta_zabbix.py prueba ben-hua-srv01 [--modo vm]
python3 pruebas/medir_alerta_zabbix.py prueba ben-cor-dc01
```

Respaldo fuera del repo: `~/respaldos-raiz/ben-cor-dc01.vbox.respaldo` (VM previa
renombrada a `ben-cor-dc01-ws2022-old`, UUID `96f88bcf-a0fe-4b8e-b362-d4db2686fb71`).
