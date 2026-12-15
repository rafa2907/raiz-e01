# Runbook operativo del laboratorio local integrado (A, B y C)

Cómo levantar, verificar, pausar, reconstruir y medir el laboratorio local en
VirtualBox con un solo comando, y guion del simulacro. La nube (D) va aparte
(`make nube-up`, ver [runbook de recuperación](runbook-recuperacion.md)).

| VM | Integrante | IP en `raiz-lan` | RAM | SSH/WinRM (127.0.0.1) |
|----|-----------|------------------|-----|------------------------|
| hq-xal-idp01 | A | 10.10.1.11 | 3072 MB | 2211 |
| hq-xal-mon01 | C | 10.10.1.12 | 2048 MB | 2212 (Zabbix web: 18012) |
| ben-coa-mail01 | B | 10.10.17.10 | 2048 MB | 2213 |
| ben-coa-nas01 | B | 10.10.17.11 | 2048 MB | 2214 |
| ben-hua-srv01 | C | 10.10.33.10 | 1536 MB | 2233 |
| ben-cor-dc01 | C | 10.10.49.10 | 3072 MB | 55985 (WinRM) |

## 1. Comandos

Todos desde la raíz del repositorio, sin pasos manuales intermedios:

```bash
make deps                     # una vez por anfitrión: paquetes apt y colecciones Ansible
make lab-preflight            # herramientas, puertos NAT, disco, RAM y VMs ajenas en raiz-lan (no toca VMs)
make up                       # crea/configura y verifica TODO: Xalapa -> Coatepec -> DKIM -> Huatusco/monitoreo -> Córdoba -> verificación
make lab-verificar            # solo la verificación integral (≈ 4 min)
make lab-estado               # estado de las 6 VMs, RAM libre y VMs pausadas
make lab-reanudar             # reanuda las VMs pausadas por RAM (ajusta su reloj)
make reconstruir CONFIRMAR_BORRADO_VM=SI   # preflight + destroy + up: prueba desde cero
make destroy CONFIRMAR_BORRADO_VM=SI       # borra las VMs de A, B y C (no toca Azure)
```

Retomar desde una fase concreta (las anteriores quedan como estén):

```bash
RAIZ_FASES="huatusco cordoba verificar" make up 2>&1 | tee pruebas/resultados/make-up-$(date +%F-%H%M).log
```

Fases válidas para `RAIZ_FASES`: `xalapa coatepec dkim huatusco cordoba verificar`.
Todas son idempotentes: repetir una fase ya aplicada no cambia nada
(`changed=0`).

**RAM.** Con 16 GB no caben las seis VMs a la vez. `make up` pausa con
`savestate` las que cada fase no necesita (orden: nas, hua, mail, idp, dc;
`hq-xal-mon01` nunca se pausa) y las reanuda cuando hacen falta. Al reanudar
una VM le ajusta el reloj al del anfitrión si difiere más de 60 s (sin esto
apt rechaza las firmas de Debian y Kerberos falla). Margen libre:
`RAIZ_MARGEN_RAM_MB` (1024 por defecto).

## 2. Logs, estado y secretos

| Qué | Dónde | En Git |
|-----|-------|--------|
| Salida de `make up` (si se usa `tee`) | `pruebas/resultados/make-up-*.log` | No |
| Mediciones de Zabbix | `pruebas/resultados/zabbix_tiempos_<host>_<fecha>.json` | No |
| VMs pausadas por RAM | `.secrets/lab/pausadas` | No |
| known_hosts de Coatepec | `.secrets/lab/known_hosts_coatepec` | No |
| Secretos de C (bases cifradas, SSH, Windows) | `.secrets/lab-c/` | No |
| Credenciales de Zabbix | `.secrets/monitoreo.yml` | No |
| Estado de Xalapa (manifiesto, vault, llave) | `~/.local/state/raiz-e01/xalapa/` | No |
| Inventario de Coatepec generado | `.secrets/coatepec_vbox_hosts.ini` | No |

Cada línea `[raiz-lab HH:MM:SS]` del log lleva la hora, y `make up` termina con
la duración de cada fase:

```text
[raiz-lab 08:21:19] make up terminado en 3 min 57 s.
  verificar    3 min 54 s
```

Para ubicar un fallo: `grep -n -E '^fatal|FAILED|AVISO|ERROR' <log>` y leer
las ~20 líneas anteriores (nombre de la tarea y `Origin:` con archivo y línea).

## 3. Tiempos medidos (anfitrión de C)

Anfitrión: 16 núcleos, 15.7 GB de RAM, disco mecánico de 5400 rpm.

| Operación | Tiempo | Fecha / log |
|-----------|--------|-------------|
| Fases 1–3 (Xalapa, Coatepec con descarga de la imagen Debian de ~3 GB, DKIM) e inicio de la 4 | ≈ 50 min | 2026-12-15, `make-up-2026-12-15-0158.log` |
| Fases 4–5 y verificación con las VMs ya creadas | ≈ 18 min | `make-up-2026-12-15-0733.log` |
| Verificación integral (`RAIZ_FASES=verificar`) | 3 min 57 s | `make-up-verificar-2026-12-15-0817.log` |
| Caída del agente → Problem en Zabbix | 3 min 10 s – 3 min 45 s (2 pruebas) | 2026-12-15 08:23 y 08:37 |
| Problem → correo entregado al relay (SMTP) | < 1 s | `zabbix_tiempos_ben-hua-srv01_20261215_084246.json` |
| Problem → correo en el buzón de `rsolis` | 1.1 s | ídem |
| Agente levantado → Resolved | 55.6 s (correo de recuperación 1.4 s después) | ídem |

Pendiente: `make reconstruir` completo desde cero con el desglose por fase
(la línea final del log ya lo imprime). Medirlo antes del simulacro.

## 4. Monitoreo: qué significa cada color y cada alerta

URL: `http://127.0.0.1:18012/zabbix` (usuario `Admin`, contraseña en
`.secrets/monitoreo.yml`). Resumen en terminal, solo lectura:

```bash
python3 pruebas/medir_alerta_zabbix.py estado
```

**Hosts en rojo que son esperados:**

| Host | Por qué está en rojo | Qué hacer |
|------|----------------------|-----------|
| VM pausada por RAM (p. ej. `ben-cor-dc01`) | Con `savestate` la VM está congelada: el agente no responde y a los 3 min se abre "Zabbix agent is not available". | Nada; al reanudarla (`make lab-reanudar` o la fase que la use) vuelve a verde en 1–2 min. |
| `ben-coa-mail01`, `ben-coa-nas01` | El rol de B no instala Zabbix Agent 2: el host está registrado pero nadie responde en 10050. | Decisión de B: instalar el agente (rol `agente_zabbix`) o quitar los dos hosts de `zabbix_monitored_hosts`. |
| `nube-app01` (10.10.240.1) | Está en Azure y solo se alcanza por el túnel WireGuard de D, que el laboratorio local no levanta. | Esperado sin `make nube-up` y el túnel; no es un fallo del laboratorio. |

**Ruido corregido.** La plantilla *Windows by Zabbix agent* avisa (severidad
Average, con correo) de todo servicio automático detenido. En Windows Server
2025 `AppXSvc` e `InventorySvc` arrancan por demanda y terminan solos, así que
daban falsos "is not running". El rol `monitoreo` pone en los hosts Windows el
macro `{$SERVICE.NAME.NOT_MATCHES}` = lista de fábrica + 
`zabbix_windows_servicios_ignorar` (`configuracion/monitoreo/defaults/main.yml`).
Para excluir otro servicio, se añade a esa lista y se aplica la fase
`huatusco` (o `cordoba`); la regla de descubrimiento deshabilita el ítem en su
siguiente pasada (cada hora, o *Execute now* en la regla "Windows services
discovery").

Otro aviso frecuente: "Number of installed packages has been changed"
(severidad Warning). Aparece cada vez que Ansible instala paquetes y se
notifica porque `zabbix_alert_severidad_min` es `warning`. Si estorba, subirla
a `average` en los defaults del rol.

## 5. Cómo detecta Zabbix una caída

- **VM apagada o agente detenido.** El servidor consulta cada minuto el
  agente pasivo (`agent.ping`, puerto 10050, `Timeout=4`). Tras fallar, marca
  la interfaz como inalcanzable y, pasado `UnreachablePeriod` (45 s, valor de
  fábrica), como no disponible. El disparador
  `max(/…/zabbix[host,agent,available],3m)=0` ("Zabbix agent is not available
  (for 3m)", severidad Average) se abre cuando lleva 3 minutos sin
  disponibilidad. Medido: **3 min 10 s a 3 min 45 s** desde la caída (la
  variación es el sondeo de 1 min). La recuperación se ve en ≤ 1 min.
- **Servicio Windows caído** (DC): cualquier servicio de inicio automático
  que no esté en la lista de exclusión y lleve 3 lecturas (≈ 3 min) detenido.
  Ejemplos que sí alertan: `DNS`, `NTDS`, `Netlogon`, `Zabbix Agent 2`.
- **Servicio Linux caído:** la plantilla *Linux by Zabbix agent* no vigila
  servicios concretos (Postfix, BIND, Keycloak…); solo detecta la caída del
  agente o de la VM, el reinicio del sistema y recursos (CPU, disco,
  memoria). Si se quiere alertar por servicio, añadir la plantilla *Systemd
  by Zabbix agent 2* o ítems `net.tcp.service` por puerto.
- **Correo.** La acción "RAIZ alertas por correo" (severidad ≥ warning)
  envía con el medio *Email* al relay de Coatepec `10.10.17.10:25`, desde
  `monitoreo@litoralcafe.mx` a `rsolis@litoralcafe.mx`, y otro correo al
  resolverse. Si `ben-coa-mail01` está pausada el envío falla
  ("cannot connect to SMTP server"); Zabbix lo reintenta 3 veces y después lo
  deja como fallido en *Reports → Action log*.

## 6. Medir detección, correo y recuperación

```bash
python3 pruebas/medir_alerta_zabbix.py prueba ben-hua-srv01                 # detiene zabbix-agent2
python3 pruebas/medir_alerta_zabbix.py prueba ben-hua-srv01 --modo vm       # apaga la VM (ACPI)
python3 pruebas/medir_alerta_zabbix.py prueba ben-cor-dc01                  # detiene Zabbix Agent 2 en Windows
```

Requisitos: `hq-xal-mon01`, el host probado y `ben-coa-mail01` encendidos
(`make lab-estado`), y sin el problema abierto en ese host.

Qué hace:

1. Mide el desfase del reloj de `hq-xal-mon01` respecto al anfitrión y lo
   compensa (todas las marcas quedan en el reloj de Zabbix).
2. Detiene el agente o apaga la VM y anota **T0**.
3. Espera el Problem por la API → `a_caida_a_problem`.
4. Espera el envío por `alert.get` → `problem_a_envio_smtp`.
5. Busca el correo en `/home/rsolis/Maildir` de `ben-coa-mail01` (por Ansible)
   → `b_problem_a_buzon`.
6. Levanta el agente o la VM → `c_levantado_a_resolved` y `resolved_a_buzon`.
7. Guarda el JSON en `pruebas/resultados/`.

Si se interrumpe (Ctrl+C o error), vuelve a levantar el agente o la VM.

## 7. Guion del simulacro (miércoles)

| # | Paso | Comando | Esperado |
|---|------|---------|----------|
| 1 | Anfitrión listo | `make deps-verificar && make lab-preflight` | "Preflight OK" |
| 2 | Desde cero | `make reconstruir CONFIRMAR_BORRADO_VM=SI 2>&1 \| tee pruebas/resultados/simulacro-$(date +%F-%H%M).log` | "Laboratorio RAÍZ verificado" y tabla de tiempos por fase |
| 3 | Estado | `make lab-estado` y `python3 pruebas/medir_alerta_zabbix.py estado` | Hosts de A, C y DC en verde al reanudarlos; P1/P2 aplicados |
| 4 | Caída de agente | `python3 pruebas/medir_alerta_zabbix.py prueba ben-hua-srv01` | Problem en 3–4 min, correo en el buzón en ≈ 1 s, Resolved en ≈ 1 min |
| 5 | Caída de VM | `python3 pruebas/medir_alerta_zabbix.py prueba ben-hua-srv01 --modo vm` | Igual que 4; la VM vuelve sola |
| 6 | Idempotencia | `make lab-verificar` | `changed=0` en todos los hosts |

Antes de empezar: `git pull` en `feat/integracion-unificada`, `.secrets/`
completo en el anfitrión, 40 GB libres y 16 GB de RAM (ver la sección 9).

## 8. Fallos conocidos y su arreglo (ya en la rama)

| Síntoma | Causa | Arreglo |
|---------|-------|---------|
| `raiz-identidad-db-1` *unhealthy* en la fase 1 | `initdb` tarda ~2 min en disco mecánico | `start_period: 180s` en el healthcheck (rol `identidad`) |
| apt: "Signature … created after the --not-after date" | VM reanudada con el reloj de la pausa | Ajuste de reloj al reanudar y en `red_lab_c`/`red_win` |
| `lab-c-check` falla en `ben-cor-dc01` (`no attribute 'stdout'`) | Consultas saltadas en `--check` | `check_mode: false` y scripts con `SupportsShouldProcess` |
| Xalapa no resuelve `*.ad.litoralcafe.mx` | Los reenviadores globales se llevaban las zonas *static-stub* | `forwarders { };` en esas zonas (rol `dns`) |
| "BIND no devuelve el TXT DKIM" en la verificación | Se consultaba con `hq-xal-idp01` pausada | La verificación consulta antes de pausarla |
| Córdoba no resuelve Xalapa justo tras reanudar | Fallo en caché del DNS del DC | Vaciado de caché y reintentos en la verificación |

Al reportar un fallo: el log completo, `make lab-estado`, la tarea y el
`Origin:` del error, y `git log --oneline -1`.

## 9. Requisitos y ajustes por equipo

### Requisitos

| Recurso | Recomendado (mínimo práctico) | Notas |
|---------|-------------------------------|-------|
| RAM | **16 GB** | Con menos no se recomienda: la fase de Córdoba necesita ~6.1 GB **libres** a la vez (`hq-xal-mon01` 2048 MB + `ben-cor-dc01` 3072 MB + 1024 MB de margen). `make deps-verificar` acepta desde 8 GB, pero es un mínimo técnico. |
| Disco libre en `$HOME` | **40 GB** | Imagen Debian de Coatepec (~3 GB), bases cifradas de C (Debian y WS2025, ~12.4 GB la de Windows), discos de las seis VMs. `make lab-preflight` avisa por debajo de 40 GB. |
| CPU | **x86_64 con `VT-x`/`AMD-V` activada** | `grep -cE 'vmx\|svm' /proc/cpuinfo` debe dar más de 0. Las VMs usan 1–2 vCPU; cualquier CPU de 4 hilos basta. |
| Disco | SSD recomendado | Con disco mecánico funciona (así se midió la sección 3), pero cada fase tarda más. |

RAM por VM y quién la define:

| VM | RAM | vCPU | Disco | Dónde se define | ¿Ajustable sin tocar código? |
|----|-----|------|-------|-----------------|------------------------------|
| hq-xal-idp01 (A) | 3072 MB | 2 | 20 GB | `aprovisionamiento/lab/control-xalapa.py` | No |
| ben-coa-mail01 (B) | 2048 MB | 2 | 20 GB | `aprovisionamiento/laboratorio/scripts/coatepec_vbox.sh` | No |
| ben-coa-nas01 (B) | 2048 MB | 2 | 20 GB + 3 × 4 GB (RAID) | ídem | No |
| hq-xal-mon01 (C) | 2048 MB | 2 | 20 GB | `aprovisionamiento/laboratorio/red-y-vms.yml` | Sí, editando el YAML |
| ben-hua-srv01 (C) | 1536 MB | 1 | 20 GB | ídem | Sí, editando el YAML |
| ben-cor-dc01 (C) | 3072 MB | 2 | 60 GB | ídem | Sí, editando el YAML |

`disk_gb` de C solo se aplica al crear desde ISO; al restaurar desde una base,
el disco es el de la base (dinámico: ocupa lo usado).

### Variables opcionales (ya existen)

| Variable | Por defecto | Para qué |
|----------|-------------|----------|
| `RAIZ_FASES` | `xalapa coatepec dkim huatusco cordoba verificar` | Correr solo algunas fases de `make up` |
| `RAIZ_MARGEN_RAM_MB` | 1024 | RAM libre que el orquestador deja al anfitrión antes de encender una VM |
| `margen_ram_mb` (en `red-y-vms.yml`) | 1024 | El mismo margen, comprobado por `vm-lab-c.sh`; bájalos juntos |
| `RAIZ_C_ESPERA_MIN` | 60 (Linux) / 90 (Windows) | Minutos que C espera a que una VM responda; súbelo en discos lentos |
| `RAIZ_C_MODO` | `auto` | `base` (solo restaurar de bases cifradas), `iso` (instalar desde ISO) o `auto` (base si está disponible y es compatible; si no, ISO) |
| `RAIZ_C_ISO_DIR` | `~/Descargas` | Carpeta de las ISO de Debian 13 y Windows Server 2025 |
| `RAIZ_C_BASES_DIR` | `~/.cache/raiz-lab-c/bases` | Caché de las bases cifradas |
| `RAIZ_C_MON_PORT`, `RAIZ_C_HUA_PORT`, `RAIZ_C_COR_PORT`, `RAIZ_C_ZBX_API_PORT` | 2212, 2233, 55985, 18012 | Puertos que usa Ansible; si se cambian, cambiar también `reenvios` en `red-y-vms.yml` |
| `RAIZ_COA_MAIL_SSH`, `RAIZ_COA_NAS_SSH` | 2213, 2214 | Puertos SSH de Coatepec |
| `RAIZ_INTNET` | `raiz-lan` | Nombre de la red interna de VirtualBox |
| `RAIZ_ZBX_API` | `http://127.0.0.1:18012/zabbix/api_jsonrpc.php` | API que usa `medir_alerta_zabbix.py` |

### Perfiles

| Anfitrión | Qué esperar | Qué ajustar |
|-----------|-------------|-------------|
| 8–12 GB de RAM | No recomendado. `make up` pausa casi todo; Córdoba puede fallar por RAM | Cerrar el navegador; `RAIZ_MARGEN_RAM_MB=512` y `margen_ram_mb: 512`; correr por fases con `RAIZ_FASES` |
| 16 GB, disco mecánico | Funciona (perfil medido en este runbook) | `RAIZ_C_ESPERA_MIN=120` si una VM de C agota la espera |
| 32 GB o más, SSD | Sin pausas; más rápido | Nada obligatorio; opcional más `vcpu`/`ram_mb` para C |

Valores fijos que hoy no se pueden ajustar sin cambiar código (a coordinar con
su responsable): RAM/CPU/disco/puerto 2211 de Xalapa (`control-xalapa.py`),
RAM/CPU/disco y espera de SSH de 120 s de Coatepec (`coatepec_vbox.sh`), y en
el orquestador las esperas de la verificación (SSH de Xalapa 120 s, revisión
de reloj 60 s, DNS cruzado 45 s) y la RAM mínima de 8192 MB.
