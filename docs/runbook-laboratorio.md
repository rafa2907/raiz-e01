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

Con VirtualBox, Ansible y una fuente válida para las VMs de C ya preparados,
ejecuta estos comandos desde la raíz del repositorio:

```bash
make deps                     # una vez por anfitrión: paquetes apt y colecciones Ansible
make lab-preflight            # herramientas, puertos NAT, disco, RAM y VMs ajenas en raiz-lan (no toca VMs)
make lab-preparar             # prepara/valida bases y secretos o verifica ISOs antes de desplegar
make up                       # crea/configura y verifica TODO: Xalapa -> Coatepec -> DKIM -> Huatusco/monitoreo -> Córdoba -> verificación
make lab-verificar            # solo la verificación integral (≈ 4 min)
make lab-estado               # estado de las 6 VMs, RAM libre y VMs pausadas
make lab-reanudar             # reanuda las VMs pausadas por RAM (ajusta su reloj)
make reconstruir CONFIRMAR_BORRADO_VM=SI   # preflight + fuentes listas + destroy + up
make destroy CONFIRMAR_BORRADO_VM=SI       # borra las VMs de A, B y C (no toca Azure)
```

Retomar desde una fase concreta (las anteriores quedan como estén):

```bash
RAIZ_FASES="huatusco cordoba verificar" make up 2>&1 | tee pruebas/resultados/make-up-$(date +%F-%H%M).log
```

Fases válidas para `RAIZ_FASES`: `xalapa coatepec dkim huatusco cordoba verificar`.
Todas son idempotentes: repetir una fase ya aplicada no cambia nada
(`changed=0`).

`make up` comprueba las fuentes de Integrante C antes de la fase Xalapa.
`make reconstruir` realiza la misma comprobación **antes de borrar**. Si la
máquina no tiene bases cifradas compatibles ni las ISOs correctas, el comando
se detiene sin modificar las VMs. `make lab-preparar` permite resolver esa
dependencia con anticipación.

En un clon nuevo, las claves privadas y contraseñas de las bases no vienen en
Git. Para restaurar desde las bases, recibe del equipo el archivo completo
`lab-c.tar` por un canal privado e impórtalo antes de generar secretos locales:

```bash
umask 077
mkdir -p .secrets
tar -xf ~/Descargas/lab-c.tar -C .secrets
find .secrets/lab-c -type d -exec chmod 700 {} +
find .secrets/lab-c -type f -exec chmod 600 {} +
make lab-preparar
```

No guardes el archivo ni `.secrets/` en Git. Si el equipo no puede proporcionar
ese paquete, descarga las ISOs oficiales definidas en `red-y-vms.yml` y
`bases.yml` y prepara el laboratorio con `RAIZ_C_MODO=iso make lab-preparar`
y `RAIZ_C_MODO=iso make up`. El modo `auto` usa bases compatibles y recurre a
ISOs verificadas cuando las bases no corresponden a los secretos locales.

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

## 10. Observación en vivo de alertas y diagnósticos rápidos

### Accesos SSH (desde la raíz del repositorio)

Llaves y `known_hosts` fuera de Git; la huella del host se verifica siempre
(`StrictHostKeyChecking`), nunca se acepta a ciegas.

```bash
# hq-xal-mon01 (C) — Zabbix
ssh -i .secrets/lab-c/ssh/raiz_lab_ed25519 -o IdentitiesOnly=yes \
    -o UserKnownHostsFile=.secrets/lab-c/known_hosts -o HostKeyAlgorithms=ssh-ed25519 \
    -p 2212 ansible@127.0.0.1

# ben-hua-srv01 (C)
ssh -i .secrets/lab-c/ssh/raiz_lab_ed25519 -o IdentitiesOnly=yes \
    -o UserKnownHostsFile=.secrets/lab-c/known_hosts -o HostKeyAlgorithms=ssh-ed25519 \
    -p 2233 ansible@127.0.0.1

# ben-coa-mail01 (B) — correo
ssh -i .secrets/ssh/raiz_nube_ed25519 -o IdentitiesOnly=yes \
    -o UserKnownHostsFile=.secrets/lab/known_hosts_coatepec -o StrictHostKeyChecking=yes \
    -p 2213 orison@127.0.0.1

# hq-xal-idp01 (A) — DNS, LDAP, Keycloak (o: ./aprovisionamiento/lab/xalapa-vm.sh ssh)
ssh -i ~/.local/state/raiz-e01/xalapa/ansible_ed25519 -o IdentitiesOnly=yes \
    -o GlobalKnownHostsFile=/dev/null \
    -o UserKnownHostsFile=$HOME/.local/state/raiz-e01/xalapa/known_hosts \
    -p 2211 ansible@127.0.0.1
```

Los cuatro usuarios tienen `sudo` sin contraseña. `ben-coa-nas01` es igual
que `ben-coa-mail01` con `-p 2214`. Si la VM está pausada, SSH no responde:
`make lab-estado`.

### Logs en tiempo real (dos terminales)

```bash
# Terminal 1 — servidor Zabbix (ojo: la ruta es zabbix-server, no zabbix)
ssh <opciones de hq-xal-mon01> 'sudo tail -F /var/log/zabbix-server/zabbix_server.log'

# Terminal 2 — correo. ben-coa-mail01 no tiene /var/log/mail.log (sin
# rsyslog): Postfix, OpenDKIM y Dovecot escriben en journald, en UTC.
ssh <opciones de ben-coa-mail01> 'sudo journalctl -f -o short-iso \
    -t postfix/smtpd -t postfix/qmgr -t postfix/local -t opendkim'
```

Qué se ve en cada uno durante una caída:

| Momento | `zabbix_server.log` (mon01) | journal de `ben-coa-mail01` |
|---------|-----------------------------|-----------------------------|
| Caída del agente (T0 + ~1 min) | `temporarily disabling Zabbix agent checks on host "ben-hua-srv01": interface unavailable` | — |
| Problem (T0 + ~3–4 min) | Nada: los envíos, buenos o fallidos, no se escriben aquí (ver *Reports → Action log*) | `connect from unknown[10.10.1.12]` |
| Firma y entrega (≈ 1 s después) | — | `DKIM-Signature field added (s=raiz2026, d=litoralcafe.mx)` → `from=<monitoreo@litoralcafe.mx>` → `to=<rsolis@litoralcafe.mx>, relay=local, … status=sent (delivered to maildir)` |
| Recuperación | `enabling Zabbix agent checks on host …: interface became available` | Segundo correo igual (asunto `Resolved …`) |

Para provocar la caída a la vista del profesor, en una tercera terminal:

```bash
python3 pruebas/medir_alerta_zabbix.py prueba ben-hua-srv01   # mide y levanta el agente al final
# o a mano, dentro de ben-hua-srv01:  sudo systemctl stop zabbix-agent2  (y luego start)
```

### Qué mostrar en la interfaz web de Zabbix

`http://127.0.0.1:18012/zabbix`, usuario `Admin`.

1. **Monitoring → Problems.** Filtrar por host `ben-hua-srv01`. A los 3–4
   min aparece *Linux: Zabbix agent is not available (for 3m)*, severidad
   *Average*. La columna **Actions** muestra un icono de sobre: al pasar el
   cursor, el correo a `rsolis@litoralcafe.mx` con estado *Sent*.
2. **Reports → Action log.** Una fila por envío: hora, acción
   *RAIZ alertas por correo*, medio *Email*, destinatario, estado (*Sent* /
   *Failed* con el error) e intentos. Es la prueba del envío del lado de Zabbix.
3. **Alerts → Actions → Trigger actions → RAIZ alertas por correo.** Condición
   (severidad ≥ Warning), operación (enviar a Admin por Email) y operación de
   recuperación.
4. **Alerts → Media types → Email.** Servidor `10.10.17.10:25`, remitente
   `monitoreo@litoralcafe.mx`, 3 intentos cada 10 s.
5. **Monitoring → Latest data**, host `ben-hua-srv01`, ítem
   *Zabbix agent availability*: pasa a 0 y explica la espera de 3 minutos.
6. En el buzón (prueba de entrega): `ssh <opciones de ben-coa-mail01> 'sudo ls -lt /home/rsolis/Maildir/new | head -3'`.

### Errores probables en vivo

| Síntoma | Causa | Arreglo inmediato |
|---------|-------|-------------------|
| Host en rojo y SSH no responde | VM pausada por RAM (`savestate`) | `make lab-estado`; `make lab-reanudar` (ajusta el reloj al reanudar). Vuelve a verde en 1–2 min |
| *Action log*: `Failed … cannot connect to SMTP server "10.10.17.10"` | `ben-coa-mail01` pausada o apagada | Reanudarla (`make lab-reanudar`). Zabbix solo reintenta 3 veces en 30 s: para el correo, repetir la caída |
| Journal: `NOQUEUE: reject: RCPT … Relay access denied` | `10.10.1.12` no está en `mynetworks` | Comprobar con `/usr/sbin/postconf -h mynetworks` (debe incluir `10.10.1.12/32`); reaplicar el rol de B: `make coatepec-up` |
| Horas que no cuadran, apt "Signature … not-after", Kerberos falla | Reloj de una VM reanudada | `make lab-reanudar` o la fase de la VM (`RAIZ_FASES=huatusco make up`): los roles lo corrigen si difiere > 60 s |
| "Ya paré el agente y no pasa nada" | Normal: el disparador exige **3 min** sin respuesta (medido: 3 min 10 s – 3 min 45 s) | Esperar; mostrar mientras tanto *Latest data* (paso 5) |
| El script dice que ya hay un problema abierto | Prueba anterior sin recuperar | Esperar al *Resolved* (≈ 1 min tras levantar el agente) |
| Correo en *Sent* pero no en `Maildir/new` | Ya lo movió un cliente IMAP a `cur/` | `sudo ls -lt /home/rsolis/Maildir/cur | head` |

Si hay que intervenir a mano durante el simulacro, se declara en voz alta
(regla del simulacro) y se anota aquí como deuda técnica.

## 11. Prueba en vivo: tirar un servicio y apagar una VM

Dos escenarios con su rastro completo: log del servidor Zabbix, web, journal
de Postfix/OpenDKIM y buzón. Accesos y web como en la §10.

### Preparación (una vez por terminal)

```bash
cd ~/Documentos/raiz-e01
MON='ssh -i .secrets/lab-c/ssh/raiz_lab_ed25519 -o IdentitiesOnly=yes -o UserKnownHostsFile=.secrets/lab-c/known_hosts -o HostKeyAlgorithms=ssh-ed25519 -p 2212 ansible@127.0.0.1'
MAIL='ssh -i .secrets/ssh/raiz_nube_ed25519 -o IdentitiesOnly=yes -o UserKnownHostsFile=.secrets/lab/known_hosts_coatepec -o StrictHostKeyChecking=yes -p 2213 orison@127.0.0.1'
make lab-estado        # qué está encendido y RAM libre
```

Web: `http://127.0.0.1:18012/zabbix`, usuario `Admin`; la contraseña se ve
con `grep zabbix_admin_password .secrets/monitoreo.yml` (solo en pantalla).

Reglas:

- **No apagar** `hq-xal-mon01` (es Zabbix), `ben-coa-mail01` (relay: sin él
  no sale ningún correo) ni `hq-xal-idp01` (DNS).
- **No encender** `ben-cor-dc01` con las otras cinco encendidas: en 16 GB no
  cabe (§9). Para probar el DC, pausar antes `ben-hua-srv01` y `ben-coa-nas01`.
- La plantilla *Linux by Zabbix agent* no vigila servicios systemd (Samba,
  Postfix…): detenerlos no genera alerta. La prueba de servicio se hace con
  el **agente**.

Rastro en vivo (dos terminales más, con las variables de arriba):

```bash
# Terminal 2: servidor Zabbix (hora local)
$MON 'sudo tail -F /var/log/zabbix-server/zabbix_server.log' | grep --line-buffered -E 'ben-coa-mail01|ben-hua-srv01'
# Terminal 3: correo en mail01 (hora UTC, +6 h)
$MAIL 'sudo journalctl -f -t postfix/smtpd -t postfix/cleanup -t postfix/local -t opendkim'
```

### Escenario A: tirar un servicio (agente de `ben-coa-mail01`)

```bash
date +%T                                                     # T0
$MAIL 'sudo systemctl stop zabbix-agent2; systemctl is-active zabbix-agent2'   # inactive
# ~4 min: comprobar web y buzón
date +%T                                                     # T2
$MAIL 'sudo systemctl start zabbix-agent2; systemctl is-active zabbix-agent2'  # active
```

| Momento | `zabbix_server.log` (mon01) | Web de Zabbix | Journal de mail01 |
|---------|-----------------------------|---------------|-------------------|
| T0 + ~1 min | `temporarily disabling Zabbix agent checks on host "ben-coa-mail01": interface unavailable` | *Monitoring → Hosts*: `ZBX` en rojo | — |
| T0 + ~3 min 40 s | (no registra disparadores ni envíos) | *Monitoring → Problems*: `Linux: Zabbix agent is not available (for 3m)` (Average) | `connect from unknown[10.10.1.12]` → `DKIM-Signature field added (s=raiz2026, d=litoralcafe.mx)` → `to=<rsolis@litoralcafe.mx> … status=sent (delivered to maildir)` |
| Problem + ~2 s | — | *Reports → Action log*: acción *RAIZ alertas por correo*, `rsolis@litoralcafe.mx`, **Sent** | correo en el buzón |
| T2 + ~1 min | `enabling Zabbix agent checks on host "ben-coa-mail01": interface became available` | `ZBX` en verde; el problema pasa a RESOLVED (filtro *Show: History*) | segundo correo `Resolved in …` |

El detalle del evento (clic en la hora del problema) muestra disparador y
acciones ejecutadas. El agente deja su propio rastro:
`$MAIL 'sudo tail -5 /var/log/zabbix/zabbix_agent2.log'`.

Medido el 2026-12-15 (DC, modo servicio): Problem 220.5 s, buzón 1.9 s
después, Resolved 47.2 s tras levantar el agente.

### Escenario B: apagar una VM (`ben-hua-srv01`)

```bash
date +%T                                                     # T0
VBoxManage controlvm ben-hua-srv01 acpipowerbutton           # apagado limpio
VBoxManage showvminfo ben-hua-srv01 --machinereadable | grep VMState   # "poweroff"
# ~4 min: misma secuencia que en A (ZBX rojo → Problem → correo)
date +%T                                                     # T2
VBoxManage startvm ben-hua-srv01 --type headless             # arranque en frío (~1 min)
```

- Apagar libera RAM y el arranque en frío la recupera: no hace falta pausar
  otras VMs. No usar `savestate`: eso congela la VM, no la apaga.
- Al arrancar llegan el *Resolved* de «agent is not available» y un problema
  nuevo, `Linux: ben-hua-srv01 has been restarted (uptime < 10m)`: es el
  rastro del reinicio y se cierra solo a los 10 min.

Versión cronometrada (solo `ben-hua-srv01` y `ben-cor-dc01`; si se
interrumpe, levanta de nuevo la VM o el agente; guarda
`pruebas/resultados/zabbix_tiempos_<host>_<fecha>.json`):

```bash
python3 pruebas/medir_alerta_zabbix.py prueba ben-hua-srv01 --modo vm        # escenario B
python3 pruebas/medir_alerta_zabbix.py prueba ben-hua-srv01 --modo servicio  # escenario A
```

### Leer el aviso en el buzón

Maildir de `rsolis` en `ben-coa-mail01` (`/home/rsolis/Maildir`); sin webmail:

```bash
# Fecha (UTC) y asunto de la última hora
$MAIL 'sudo doveadm fetch -u rsolis "date.received hdr.subject" mailbox INBOX SINCE 1h'
# Correo más reciente completo
$MAIL 'f=$(sudo ls -t /home/rsolis/Maildir/new | head -1); sudo cat /home/rsolis/Maildir/new/$f' | less
# Cabeceras clave, DKIM incluido
$MAIL 'f=$(sudo ls -t /home/rsolis/Maildir/new | head -1); sudo grep -E -A2 "^(From|To|Subject|Date|DKIM-Signature):" /home/rsolis/Maildir/new/$f'
# La llave publicada en el DNS de Xalapa coincide con la que firma
$MAIL 'sudo opendkim-testkey -d litoralcafe.mx -s raiz2026 -vvv'             # key OK
```

Esperado: `From: <monitoreo@litoralcafe.mx>`, `Subject: Problem: …` o
`Resolved in …` y `DKIM-Signature: … d=litoralcafe.mx; s=raiz2026`. En
`opendkim-testkey`, «key not secure» solo indica que no hay DNSSEC.
`connect from unknown[10.10.1.12]` en Postfix es la falta de PTR para mon01;
no afecta al envío.

### Cierre

```bash
make lab-estado
$MAIL 'systemctl is-active zabbix-agent2 postfix opendkim dovecot; sudo postqueue -p | tail -1'   # 4× active, "Mail queue is empty"
python3 pruebas/medir_alerta_zabbix.py estado
```

En *Monitoring → Problems* solo deben quedar los rojos esperados de la §4
(`nube-app01` y VMs pausadas por RAM) y, si se apagó `ben-hua-srv01`, su aviso
de reinicio hasta los 10 min. Evidencia en `pruebas/resultados/`: los
`zabbix_tiempos_*.json`, capturas de *Problems* y *Action log* y el rastro del
correo:

```bash
$MAIL 'sudo journalctl --since "-1h" -t postfix/smtpd -t postfix/local -t opendkim --no-pager' > pruebas/resultados/correo-prueba-$(date +%F-%H%M).log
```
