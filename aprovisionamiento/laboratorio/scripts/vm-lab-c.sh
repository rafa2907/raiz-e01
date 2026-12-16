#!/usr/bin/env bash
# Bases y VMs del Integrante C en VirtualBox, por código.
# Fuente única: aprovisionamiento/laboratorio/red-y-vms.yml
# Manifiesto de bases exportadas: aprovisionamiento/laboratorio/bases.yml
#
# Uso:
#   vm-lab-c.sh crear [vm...]          crea o reutiliza; restaura desde la base
#                                      (caché local -> Google Drive) y, si no
#                                      hay base utilizable, instala desde ISO
#   vm-lab-c.sh verificar [vm...]      configuración, huella SSH/WinRM, IP
#   vm-lab-c.sh estado [vm...]         estado y red
#   vm-lab-c.sh destruir <vm>          requiere CONFIRMAR_BORRADO_VM=SI y RAIZ_C_VM_UUID
#   vm-lab-c.sh base-construir [base...]  instala desde ISO, sella, exporta
#                                      cifrada a la caché y borra la VM temporal
#   vm-lab-c.sh bases-obtener [base...]   deja las bases en caché (baja de Drive)
#   vm-lab-c.sh bases-verificar        comprueba el sha256 de la caché
#   vm-lab-c.sh preparar               verifica secretos y fuentes antes de desplegar
#   vm-lab-c.sh habilitadas            nombres de las VMs habilitadas (a,b)
# Sin [vm...] se usan las VMs con `habilitada: true`; sin [base...], todas.
#
# Variables: RAIZ_C_MODO=auto|base|iso (def. auto), RAIZ_C_BASES_DIR,
# RAIZ_C_ISO_DIR, RAIZ_C_ESPERA_MIN.
#
# Solo gestiona VMs con la marca raiz/owner=integrante-c (la pone este
# script). Cualquier otra VM con el mismo nombre se deja intacta y se informa.
set -euo pipefail

RAIZ=$(cd -- "$(dirname -- "$0")/../../.." && pwd)
LAB="$RAIZ/aprovisionamiento/laboratorio"
DEF="$LAB/red-y-vms.yml"
MANIFIESTO="$LAB/bases.yml"
PRINCIPAL="$RAIZ/inventario/group_vars/all/principal.yml"
POST="$LAB/postinstall"
SEC="$RAIZ/.secrets/lab-c"
LLAVE="$SEC/ssh/raiz_lab_ed25519"
KNOWN="$SEC/known_hosts"
PASE_BASES="$SEC/bases.pass"
CLAVE_WIN="$SEC/windows_admin_password"
PLANTILLA_WIN=/usr/share/virtualbox/UnattendedTemplates/win_nt6_unattended.xml
MARCA_CLAVE="raiz/owner"
MARCA_VALOR="integrante-c"
MODO=${RAIZ_C_MODO:-auto}
DRIVE_URL="https://drive.usercontent.google.com/download?export=download&confirm=t&id="

log() { printf '[%(%H:%M:%S)T] %s\n' -1 "$*"; }
aviso() { printf '[%(%H:%M:%S)T] AVISO: %s\n' -1 "$*" >&2; }
error() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }

# --- Lectura de la definición --------------------------------------------
# Imprime variables VM_* (de una VM o de una base) listas para eval.
leer_vm() {
  python3 -I - "$DEF" "$PRINCIPAL" "$1" <<'PY'
import glob, os, shlex, sys, yaml
defn, principal, nombre = sys.argv[1:]
d = yaml.safe_load(open(defn))
vm = next((v for v in d["lab_vms"] if v["name"] == nombre), None)
tipo = "vm"
if vm is None:
    vm = next((b for b in d.get("lab_bases", []) if b["name"] == nombre), None)
    tipo = "base"
if vm is None:
    sys.exit(f"ERROR: {nombre} no está en {defn}")
red, base = d["lab_network"], d["lab_defaults"]
# La IP debe coincidir con el plan de Xalapa (solo lectura de principal.yml).
if tipo == "vm" and os.path.exists(principal):
    nodos = (yaml.safe_load(open(principal)) or {}).get("nodos", {})
    if nombre in nodos and nodos[nombre]["ip"] != vm["ip"]:
        sys.exit(f"ERROR: IP de {nombre} difiere: {vm['ip']} (red-y-vms) "
                 f"vs {nodos[nombre]['ip']} (principal.yml)")
iso_dir = os.path.expanduser(os.environ.get("RAIZ_C_ISO_DIR") or base["iso_dir"])
isos = sorted(glob.glob(os.path.join(iso_dir, vm["iso"])))
def puerto(n):
    p = [r["host"] for r in vm.get("reenvios", []) if r["nombre"] == n]
    return p[0] if p else ""
espera = 90 if vm["os"].startswith("windows") else 60
valores = {
    "NOMBRE": vm["name"], "TIPO": tipo, "BASE": vm.get("base", ""),
    "HABILITADA": str(vm.get("habilitada", False)).lower(),
    "OS": vm["os"], "OSTYPE": vm["ostype"], "ISO": isos[-1] if isos else "",
    "ISO_PATRON": os.path.join(iso_dir, vm["iso"]),
    "IMAGEN": vm.get("image_index", ""),
    "HOSTNAME": vm.get("hostname", vm["name"]),
    "IP": vm.get("ip", ""), "PREFIJO": red["prefijo"], "IFACE": red["iface_lan"],
    "INTNET": red["intnet"], "MAC_NAT": vm["mac_nat"], "MAC_LAN": vm["mac_lan"],
    "CPU": vm["vcpu"], "RAM": vm["ram_mb"], "DISCO_GB": vm["disk_gb"],
    "NICTIPO": base["nic_tipo"], "USUARIO": base["usuario"],
    "ADMIN_WIN": base["windows_admin"],
    "DOMINIO": base["dominio"], "TZ": base["zona_horaria"],
    "MARGEN": base["margen_ram_mb"], "SSH": puerto("ssh"), "WINRM": puerto("winrm"),
    "PRECARGA": " ".join(vm.get("precarga", [])),
    "ESPERA_MIN": os.environ.get("RAIZ_C_ESPERA_MIN") or espera,
    "CACHE": os.path.expanduser(os.environ.get("RAIZ_C_BASES_DIR") or base["cache_bases"]),
    "REENVIOS": " ".join(f'{r["nombre"]},{r["host"]},{r["guest"]}'
                         for r in vm.get("reenvios", [])),
}
for k, v in valores.items():
    print(f"VM_{k}={shlex.quote(str(v))}")
PY
}

listar() {  # $1 = vms|bases|habilitadas
  python3 -I - "$DEF" "$1" <<'PY'
import sys, yaml
d = yaml.safe_load(open(sys.argv[1]))
if sys.argv[2] == "bases":
    print("\n".join(b["name"] for b in d.get("lab_bases", [])))
else:
    print("\n".join(v["name"] for v in d["lab_vms"] if v.get("habilitada")))
PY
}

# Imprime variables B_* de una base en bases.yml (vacías si no está).
leer_manifiesto() {
  python3 -I - "$MANIFIESTO" "$1" <<'PY'
import shlex, sys, yaml
b = ((yaml.safe_load(open(sys.argv[1])) or {}).get("bases") or {}).get(sys.argv[2]) or {}
for k in ("archivo", "sha256", "ova_sha256", "drive_id", "llave_ansible", "iso_sha256"):
    print(f"B_{k.upper()}={shlex.quote(str(b.get(k) or ''))}")
PY
}

# --- Utilidades de VirtualBox ---------------------------------------------
existe() { VBoxManage showvminfo "$1" >/dev/null 2>&1; }
info() { VBoxManage showvminfo "$1" --machinereadable; }
estado_vm() { info "$1" | sed -n 's/^VMState="\(.*\)"$/\1/p'; }
marcada() {
  [[ "$(VBoxManage getextradata "$1" "$MARCA_CLAVE" 2>/dev/null)" == "Value: $MARCA_VALOR" ]]
}
exigir_propia() {
  marcada "$1" || error "Existe una VM '$1' que no creó este script (sin $MARCA_CLAVE=$MARCA_VALOR). No se toca."
}
es_windows() { [[ "$VM_OS" == windows-* ]]; }

comprobar_config() {
  local i valor r nombre host guest fallos=0
  i=$(info "$VM_NOMBRE")
  for valor in "memory=$VM_RAM" "cpus=$VM_CPU" 'nic1="nat"' 'nic2="intnet"' \
      "intnet2=\"$VM_INTNET\"" "macaddress1=\"$VM_MAC_NAT\"" "macaddress2=\"$VM_MAC_LAN\""; do
    grep -Fxq -- "$valor" <<<"$i" || { echo "  falta: $valor" >&2; fallos=1; }
  done
  for r in $VM_REENVIOS; do
    IFS=, read -r nombre host guest <<<"$r"
    grep -Eq "^Forwarding\([0-9]+\)=\"$nombre,tcp,127\.0\.0\.1,$host,,$guest\"$" <<<"$i" ||
      { echo "  falta reenvío: $nombre 127.0.0.1:$host -> $guest" >&2; fallos=1; }
  done
  return "$fallos"
}

comprobar_recursos() {
  local r nombre host guest disponible
  for r in $VM_REENVIOS; do
    IFS=, read -r nombre host guest <<<"$r"
    ! ss -Hltn "sport = :$host" | grep -q . || error "El puerto 127.0.0.1:$host ya está en uso."
  done
  disponible=$(awk '/^MemAvailable:/ {print int($2/1024)}' /proc/meminfo)
  (( disponible >= VM_RAM + VM_MARGEN )) || error "RAM insuficiente: disponibles ${disponible} MB, \
se necesitan $((VM_RAM + VM_MARGEN)) MB (${VM_RAM} de la VM + ${VM_MARGEN} de margen). \
Apaga alguna VM y vuelve a intentarlo."
}

exigir_secretos() {
  local f
  for f in "$@"; do
    [[ -s "$f" ]] || error "Falta $f. Copia el .secrets/ del equipo o ejecuta scripts/generar-secretos-lab-c.sh"
  done
}

# Hardware, red y reenvíos según la definición (también tras importar una base).
configurar_vm() {
  local r nombre host guest f graficos=vmsvga utc=on firmware=bios
  # Windows con UEFI: con BIOS la plantilla de VirtualBox crea la partición
  # sin formatearla y el instalador de WS2025 (24H2) se detiene a preguntar.
  es_windows && { graficos=vboxsvga; utc=off; firmware=efi; }
  VBoxManage modifyvm "$VM_NOMBRE" --firmware "$firmware" \
    --memory "$VM_RAM" --cpus "$VM_CPU" --ioapic on \
    --graphicscontroller "$graficos" --vram 64 --rtc-use-utc "$utc" --audio-enabled off \
    --usb-ohci off --usb-ehci off --usb-xhci off \
    --boot1 disk --boot2 dvd --boot3 none --boot4 none \
    --nic1 nat --nic-type1 "$VM_NICTIPO" --mac-address1 "$VM_MAC_NAT" \
    --nic2 intnet --nic-type2 "$VM_NICTIPO" --mac-address2 "$VM_MAC_LAN" --intnet2 "$VM_INTNET" \
    --nic3 none --nic4 none
  # Reenvíos heredados (p. ej. el de construcción de la base) fuera.
  while IFS= read -r f; do
    VBoxManage modifyvm "$VM_NOMBRE" --nat-pf1 delete "$f"
  done < <(info "$VM_NOMBRE" | sed -n 's/^Forwarding([0-9]*)="\([^,]*\),.*/\1/p')
  for r in $VM_REENVIOS; do
    IFS=, read -r nombre host guest <<<"$r"
    VBoxManage modifyvm "$VM_NOMBRE" --nat-pf1 "$nombre,tcp,127.0.0.1,$host,,$guest"
  done
}

# --- Acceso a las VMs -------------------------------------------------------
# $1 = alias de huella en known_hosts (vacío = [127.0.0.1]:puerto)
ssh_alias() {
  local alias=$1; shift
  ssh -o BatchMode=yes -o ConnectTimeout=5 -o IdentitiesOnly=yes \
      -o StrictHostKeyChecking=yes -o UserKnownHostsFile="$KNOWN" \
      ${alias:+-o HostKeyAlias="$alias"} \
      -o HostKeyAlgorithms=ssh-ed25519 -i "$LLAVE" -p "$VM_SSH" \
      "$VM_USUARIO@127.0.0.1" "$@"
}
# Las bases se reconocen por su alias; las VMs, por su puerto.
ssh_vm() {
  if [[ "$VM_TIPO" == base ]]; then ssh_alias "$VM_NOMBRE" "$@"; else ssh_alias "" "$@"; fi
}

# Ejecuta PowerShell por WinRM (NTLM con cifrado de mensajes). La contraseña
# se lee del archivo de secretos dentro de Python: no pasa por la línea de
# comandos ni por el entorno.
winrm_ps() {
  python3 -I - "$VM_WINRM" "$VM_ADMIN_WIN" "$CLAVE_WIN" "$1" <<'PY'
import sys
import winrm
puerto, usuario, archivo, script = sys.argv[1:]
clave = open(archivo).read().strip()
s = winrm.Session(f"http://127.0.0.1:{puerto}/wsman", auth=(usuario, clave),
                  transport="ntlm", server_cert_validation="ignore",
                  read_timeout_sec=120, operation_timeout_sec=100)
r = s.run_ps(script)
sys.stdout.write(r.std_out.decode(errors="replace"))
sys.exit(r.status_code)
PY
}

acceso_ok() {
  if es_windows; then winrm_ps 'hostname' >/dev/null 2>&1; else ssh_vm true 2>/dev/null; fi
}

esperar_acceso() {  # $1 = descripción
  local limite=$((SECONDS + VM_ESPERA_MIN * 60)) est inicio=$SECONDS
  log "Esperando $1 (máx. ${VM_ESPERA_MIN} min)..."
  until acceso_ok; do
    est=$(estado_vm "$VM_NOMBRE")
    [[ "$est" == running ]] || error "$VM_NOMBRE quedó en estado '$est'."
    (( SECONDS < limite )) || error "Tiempo agotado esperando acceso a $VM_NOMBRE."
    sleep 15
  done
  log "Acceso listo en $(( (SECONDS - inicio) / 60 )) min."
}

esperar_apagado() {
  local limite=$((SECONDS + 600))
  until [[ "$(estado_vm "$VM_NOMBRE")" == poweroff ]]; do
    (( SECONDS < limite )) || error "$VM_NOMBRE no se apagó en 10 min."
    sleep 5
  done
}

# --- Limpieza ---------------------------------------------------------------
expulsar_dvds() {
  local linea clave ruta ctl puerto disp
  while IFS= read -r linea; do
    clave=${linea%%=*}; clave=${clave//\"/}
    ruta=${linea#*=}; ruta=${ruta//\"/}
    [[ "$ruta" == *.iso || "$ruta" == *.viso ]] || continue
    ctl=${clave%-*-*}; puerto=${clave#"$ctl"-}; disp=${puerto#*-}; puerto=${puerto%-*}
    # Con timeout: una VM con el controlador colgado bloquearía la limpieza.
    timeout 60 VBoxManage storageattach "$VM_NOMBRE" --storagectl "$ctl" --port "$puerto" \
      --device "$disp" --type dvddrive --medium emptydrive --forceunmount >/dev/null 2>&1 || true
    [[ "$ruta" == *.viso ]] && timeout 60 VBoxManage closemedium dvd "$ruta" >/dev/null 2>&1 || true
  done < <(info "$VM_NOMBRE" | grep -E '^"[^"]+-[0-9]+-[0-9]+"=')
}

# Temporales con secretos: auxiliares de la instalación (llave de host, hash
# o texto de la contraseña) y .ova descifrados. Se borran siempre al salir.
AUX=""
TMP_OVA=""
limpiar_tmp() {
  if [[ -n "$AUX" && -d "$AUX" ]]; then
    # Primero los archivos con secretos: nada de VirtualBox puede impedirlo.
    rm -rf -- "$AUX"
    log "Archivos temporales de instalación eliminados."
    existe "$VM_NOMBRE" && expulsar_dvds
    # El instalador puede desconectar el ISO auxiliar y dejarlo registrado.
    VBoxManage list dvds | sed -n 's/^Location: *//p' | grep -F -- "$AUX/" |
      while IFS= read -r m; do timeout 60 VBoxManage closemedium dvd "$m" >/dev/null 2>&1 || true; done
  fi
  AUX=""
  if [[ -n "$TMP_OVA" && -d "$TMP_OVA" ]]; then
    rm -rf -- "$TMP_OVA"
    log "Archivos .ova temporales eliminados."
  fi
  TMP_OVA=""
}

# Si la creación falla, la VM recién creada (nunca una previa) se elimina
# para que el siguiente intento empiece limpio.
RECIEN=""
al_salir() {
  local rc=$?
  trap '' INT TERM
  if (( rc != 0 )) && [[ -n "$RECIEN" ]] && existe "$RECIEN" && marcada "$RECIEN"; then
    log "La creación de $RECIEN falló: se apaga y elimina la VM a medias."
    rm -rf -- "${AUX:-/nonexistent}" "${TMP_OVA:-/nonexistent}"
    timeout 60 VBoxManage controlvm "$RECIEN" poweroff >/dev/null 2>&1 || true
    sleep 3
    limpiar_tmp
    timeout 120 VBoxManage unregistervm "$RECIEN" --delete >/dev/null 2>&1 ||
      aviso "No se pudo eliminar $RECIEN; se eliminará en el próximo intento."
  else
    limpiar_tmp
  fi
}

eliminar_vm() {  # VM propia, sin preguntar (solo para VMs temporales o recién creadas)
  if [[ "$(estado_vm "$1")" != poweroff ]]; then
    VBoxManage controlvm "$1" poweroff >/dev/null 2>&1 || true
    sleep 3
  fi
  VBoxManage unregistervm "$1" --delete >/dev/null
}

# --- Instalación desde ISO ----------------------------------------------------
crear_maquina() {
  local cfgdir
  log "Creando $VM_NOMBRE ($VM_OSTYPE, ${VM_CPU} vCPU, ${VM_RAM} MB, ${VM_DISCO_GB} GB)..."
  VBoxManage createvm --name "$VM_NOMBRE" --ostype "$VM_OSTYPE" --register >/dev/null
  RECIEN=$VM_NOMBRE
  VBoxManage setextradata "$VM_NOMBRE" "$MARCA_CLAVE" "$MARCA_VALOR"
  configurar_vm
  cfgdir=$(dirname "$(info "$VM_NOMBRE" | sed -n 's/^CfgFile="\(.*\)"$/\1/p')")
  # Windows (24H2) satura la cola AHCI de VirtualBox 7.x sin caché de E/S
  # del anfitrión ("more than 32 requests active" y reinicios del puerto):
  # caché activada y sin discard. En Linux, discard libera en el VDI lo que
  # fstrim libera en el invitado, y la base exportada pesa menos.
  local cache=off discard=on
  if es_windows; then cache=on; discard=off; fi
  VBoxManage storagectl "$VM_NOMBRE" --name SATA --add sata --controller IntelAhci \
    --portcount 4 --hostiocache "$cache"
  VBoxManage createmedium disk --filename "$cfgdir/$VM_NOMBRE.vdi" \
    --size $((VM_DISCO_GB * 1024)) --format VDI >/dev/null
  VBoxManage storageattach "$VM_NOMBRE" --storagectl SATA --port 0 --device 0 \
    --type hdd --medium "$cfgdir/$VM_NOMBRE.vdi" --discard "$discard" --nonrotational on
  AUX=$(mktemp -d "$cfgdir/raiz-aux.XXXXXX")
  chmod 700 "$AUX"
}

bootstrap_debian_b64() {  # script de arranque de esta VM/base, en base64
  python3 -I - "$POST/debian-bootstrap.sh.tpl" "$SEC" "$VM_NOMBRE" "$VM_USUARIO" \
      "$VM_IFACE" "$VM_IP" "$VM_PREFIJO" "$VM_DOMINIO" "$LLAVE.pub" <<'PY'
import base64, string, sys
tpl, sec, nombre, usuario, iface, ip, prefijo, dominio, pub = sys.argv[1:]
hk = f"{sec}/hostkeys/{nombre}/ssh_host_ed25519_key"
s = string.Template(open(tpl).read()).substitute(
    usuario=usuario, iface=iface, ip=ip, prefijo=prefijo, nombre=nombre,
    dominio=dominio, llave_pub=open(pub).read().strip(),
    hostkey_pub=open(hk + ".pub").read().strip(),
    hostkey_priv_b64=base64.b64encode(open(hk, "rb").read()).decode())
print(base64.b64encode(s.encode()).decode())
PY
}

instalar_debian() {
  local cmd b64
  exigir_secretos "$LLAVE" "$LLAVE.pub" "$KNOWN" "$SEC/ansible_password" \
    "$SEC/hostkeys/$VM_NOMBRE/ssh_host_ed25519_key"
  crear_maquina
  tr -d '\n' <"$SEC/ansible_password" >"$AUX/clave"
  b64=$(bootstrap_debian_b64)
  cmd="chroot /target /bin/bash -c 'printf %s $b64 | base64 -d >/root/raiz-bootstrap.sh && /bin/bash /root/raiz-bootstrap.sh; rc=\$?; rm -f /root/raiz-bootstrap.sh; exit \$rc'"
  log "Instalación desatendida desde $(basename "$VM_ISO")..."
  VBoxManage unattended install "$VM_NOMBRE" --iso="$VM_ISO" \
    --user="$VM_USUARIO" --user-password-file="$AUX/clave" --full-user-name="Ansible RAIZ" \
    --hostname="$VM_NOMBRE.$VM_DOMINIO" --time-zone="$VM_TZ" --locale=en_US --country=MX \
    --script-template="$POST/debian-preseed.cfg" --post-install-command="$cmd" \
    --auxiliary-base-path="$AUX/" --start-vm=headless >/dev/null
  rm -f -- "$AUX/clave"
  unset b64 cmd
  esperar_acceso "SSH con huella verificada en 127.0.0.1:$VM_SSH"
}

# Unattend de Windows a partir de la plantilla instalada de VirtualBox, con
# tres cambios comprobados: cuenta integrada localizada (Administrador) sin
# cuentas locales extra, inicio automático solo una vez, y sin clave de
# producto (la ISO es de evaluación).
plantilla_windows() {
  python3 -I - "$PLANTILLA_WIN" "$AUX/unattend.xml" "$VM_ADMIN_WIN" <<'PY'
import re, sys
origen, destino, admin = sys.argv[1:]
s = open(origen).read()
def cambiar(patron, nuevo):
    global s
    s, n = re.subn(patron, nuevo, s, flags=re.S)
    if n != 1:
        sys.exit(f"ERROR: la plantilla de VirtualBox cambió ({patron!r}: {n})")
cambiar(r"<UserAccounts>.*?</UserAccounts>",
        "<UserAccounts><AdministratorPassword>"
        "<Value>@@VBOX_INSERT_USER_PASSWORD_ELEMENT@@</Value><PlainText>true</PlainText>"
        "</AdministratorPassword></UserAccounts>")
cambiar(r"<Username>@@VBOX_INSERT_USER_LOGIN_ELEMENT@@</Username>",
        f"<Username>{admin}</Username><LogonCount>1</LogonCount>")
cambiar(r"\s*<ProductKey>.*?</ProductKey>", "")
open(destino, "w").write(s)
PY
}

bootstrap_windows_cmd() {
  python3 -I - "$POST/windows-bootstrap.ps1" <<'PY'
import base64, sys
lineas = [l for l in open(sys.argv[1]).read().splitlines()
          if l.strip() and not l.lstrip().startswith("#")]
e = base64.b64encode("\n".join(lineas).encode("utf-16-le")).decode()
print(f"powershell.exe -NoProfile -ExecutionPolicy Bypass -EncodedCommand {e}")
PY
}

instalar_windows() {
  local cmd
  exigir_secretos "$CLAVE_WIN"
  [[ -r "$PLANTILLA_WIN" ]] || error "No está la plantilla de VirtualBox $PLANTILLA_WIN"
  python3 -I -c 'import winrm' 2>/dev/null || error "Falta pywinrm (python3-winrm) para hablar con Windows."
  crear_maquina
  plantilla_windows
  tr -d '\n' <"$CLAVE_WIN" >"$AUX/clave"
  cmd=$(bootstrap_windows_cmd)
  (( ${#cmd} < 7800 )) || error "El script de arranque de Windows excede el límite de cmd."
  log "Instalación desatendida desde $(basename "$VM_ISO") (imagen $VM_IMAGEN)..."
  VBoxManage unattended install "$VM_NOMBRE" --iso="$VM_ISO" --image-index="$VM_IMAGEN" \
    --user="$VM_ADMIN_WIN" --user-password-file="$AUX/clave" --full-user-name="$VM_ADMIN_WIN" \
    --hostname="$VM_HOSTNAME.$VM_DOMINIO" --time-zone="$VM_TZ" \
    --locale=es_MX --country=MX --language=es-ES \
    --script-template="$AUX/unattend.xml" --post-install-command="$cmd" \
    --auxiliary-base-path="$AUX/" --start-vm=headless >/dev/null
  rm -f -- "$AUX/clave"
  esperar_acceso "WinRM en 127.0.0.1:$VM_WINRM"
  # WinRM responde antes de que termine el script de arranque.
  local limite=$((SECONDS + 900))
  until winrm_ps 'Test-Path C:\Windows\Temp\raiz-bootstrap.ok' 2>/dev/null | grep -q True; do
    (( SECONDS < limite )) || error "WinRM no confirmó el arranque de $VM_NOMBRE en 15 min. Si \
$CLAVE_WIN no es la del equipo, la base rechaza la autenticación. $(pista_secretos)"
    sleep 15
  done
}

instalar_iso() {
  [[ -n "$VM_ISO" ]] || error "No hay base utilizable para $VM_NOMBRE (ver avisos arriba) ni ISO en \
$VM_ISO_PATRON. $(pista_secretos)"
  comprobar_recursos
  if es_windows; then instalar_windows; else instalar_debian; fi
}

# --- Verificación -------------------------------------------------------------
verificar_guest() {
  local salida
  if es_windows; then
    salida=$(winrm_ps '$env:COMPUTERNAME; (Get-CimInstance Win32_OperatingSystem).Caption; (Get-Item WSMan:\localhost\Service\AllowUnencrypted).Value; (Get-Item WSMan:\localhost\Service\Auth\Basic).Value; (Get-ItemProperty "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Winlogon").AutoAdminLogon; Get-NetIPAddress -InterfaceAlias raiz-lan -AddressFamily IPv4 -ErrorAction SilentlyContinue | ForEach-Object { "$($_.IPAddress)/$($_.PrefixLength)" }') ||
      error "WinRM no responde en $VM_NOMBRE."
    log "Comprobación en $VM_NOMBRE (WinRM, NTLM):"
    sed 's/^/    /' <<<"$salida"
    grep -q 'Windows Server 2025' <<<"$salida" || error "No es Windows Server 2025."
    [[ "$(sed -n 3p <<<"$salida" | tr -d '\r')" == false ]] || error "WinRM acepta tráfico sin cifrar."
    [[ "$(sed -n 4p <<<"$salida" | tr -d '\r')" == false ]] || error "WinRM acepta Basic."
    [[ "$(sed -n 5p <<<"$salida" | tr -d '\r')" == 0 ]] || error "El inicio de sesión automático sigue activo."
    if [[ "$VM_TIPO" == vm ]]; then
      [[ "$(sed -n 1p <<<"$salida" | tr -d '\r')" == "${VM_HOSTNAME^^}" ]] || error "Nombre inesperado (se esperaba ${VM_HOSTNAME^^})."
      if [[ -n "$VM_IP" ]]; then
        tr -d '\r' <<<"$salida" | grep -Fxq "$VM_IP/$VM_PREFIJO" || error "La IP de raiz-lan no es $VM_IP/$VM_PREFIJO."
      fi
    fi
    log "$VM_NOMBRE OK: WinRM con NTLM, sin Basic ni tráfico sin cifrar, sin inicio automático."
    return
  fi
  salida=$(ssh_vm "hostname; ip -4 -o addr show $VM_IFACE | awk '{print \$4}'; sudo -n true && echo SUDO_OK")
  log "Comprobación en $VM_NOMBRE:"
  sed 's/^/    /' <<<"$salida"
  grep -Fxq "$VM_NOMBRE" <<<"$salida" || error "Hostname inesperado."
  if [[ -n "$VM_IP" ]]; then
    grep -Fxq "$VM_IP/$VM_PREFIJO" <<<"$salida" || error "La IP de $VM_IFACE no es $VM_IP/$VM_PREFIJO."
  fi
  grep -Fxq SUDO_OK <<<"$salida" || error "sudo sin contraseña no disponible."
  log "$VM_NOMBRE OK: huella verificada${VM_IP:+, $VM_IP/$VM_PREFIJO en $VM_IFACE}, sudo listo."
}

# --- Bases: caché, Drive y restauración ------------------------------------
sha256() { sha256sum "$1" | cut -d' ' -f1; }

# Deja la base cifrada en la caché con su sha256 verificado. Devuelve 1 si no
# es posible (sin manifiesto, sin caché ni Drive, o hash distinto).
obtener_base() {  # $1 = nombre de la base
  local base=$1 archivo parcial
  eval "$(leer_manifiesto "$base")"
  [[ -n "$B_ARCHIVO" && -n "$B_SHA256" ]] || { aviso "$base no está en bases.yml."; return 1; }
  archivo="$VM_CACHE/$B_ARCHIVO"
  mkdir -p -m 700 "$VM_CACHE"
  if [[ -f "$archivo" ]]; then
    log "Verificando $B_ARCHIVO en caché..."
    [[ "$(sha256 "$archivo")" == "$B_SHA256" ]] && { log "Caché OK."; return 0; }
    aviso "$B_ARCHIVO en caché no coincide con bases.yml; se descarta."
    rm -f -- "$archivo"
  fi
  [[ -n "$B_DRIVE_ID" ]] || { aviso "$base no está en caché y no tiene drive_id en bases.yml."; return 1; }
  command -v curl >/dev/null || { aviso "Falta curl para bajar $base de Drive."; return 1; }
  parcial=$(mktemp "$VM_CACHE/.$B_ARCHIVO.XXXXXX")
  log "Bajando $B_ARCHIVO de Google Drive..."
  if ! curl -fL --retry 3 --retry-delay 5 --progress-bar -o "$parcial" "$DRIVE_URL$B_DRIVE_ID"; then
    rm -f -- "$parcial"; aviso "No se pudo bajar $base de Drive."; return 1
  fi
  if [[ "$(sha256 "$parcial")" != "$B_SHA256" ]]; then
    rm -f -- "$parcial"
    aviso "El archivo bajado de Drive no coincide con el sha256 de bases.yml (¿ID equivocado o enlace no público?)."
    return 1
  fi
  chmod 600 "$parcial"
  mv -- "$parcial" "$archivo"
  log "$B_ARCHIVO descargado y verificado."
}

# ¿La base sirve con los secretos de esta máquina?
# Las bases quedan ligadas al .secrets/lab-c/ con el que se construyeron:
# bases.pass las cifra, la llave de Ansible y hostkeys/ (known_hosts) van
# dentro de la base Debian y windows_admin_password es la del Administrador de
# la base Windows. generar-secretos-lab-c.sh crea secretos NUEVOS si faltan,
# que no sirven para las bases publicadas.
pista_secretos() {
  printf '%s' "Para restaurar desde las bases, copia en $SEC/ la carpeta .secrets/lab-c/ \
completa del equipo (por un canal privado, nunca en Git): bases.pass, ssh/, hostkeys/, \
known_hosts, ansible_password y windows_admin_password. Sin ella, la alternativa es \
instalar desde ISO: RAIZ_C_MODO=iso con la ISO $(basename "$VM_ISO_PATRON") en \
$(dirname "$VM_ISO_PATRON") (o en RAIZ_C_ISO_DIR)."
}

# Comprueba bases.pass sin descifrar toda la base: con la clave correcta lo
# primero que sale es la cabecera tar del .ova ("ustar" en el byte 257); se
# leen 512 bytes y se corta gpg. Con otra clave no sale nada válido.
pase_bases_valido() {
  local dir pid cabecera
  dir=$(mktemp -d)
  mkfifo "$dir/salida"
  LC_ALL=C gpg --batch --quiet --pinentry-mode loopback --no-symkey-cache \
      --passphrase-file "$PASE_BASES" --decrypt "$VM_CACHE/$B_ARCHIVO" \
      >"$dir/salida" 2>/dev/null &
  pid=$!
  cabecera=$(timeout 30 head -c 512 "$dir/salida" | tail -c +258 | head -c 5) || true
  kill "$pid" 2>/dev/null || true
  wait "$pid" 2>/dev/null || true
  rm -rf -- "$dir"
  [[ "$cabecera" == ustar ]]
}

base_compatible() {  # usa B_* de obtener_base
  if [[ ! -s "$PASE_BASES" ]]; then
    aviso "Falta $PASE_BASES: las bases van cifradas con la clave del equipo. $(pista_secretos)"
    return 1
  fi
  if ! pase_bases_valido; then
    aviso "$PASE_BASES no descifra $B_ARCHIVO: no es la clave con que el equipo cifró las bases \
(¿la generó generar-secretos-lab-c.sh en esta máquina?). $(pista_secretos)"
    return 1
  fi
  if [[ "$VM_OS" == debian-* ]]; then
    [[ -s "$LLAVE.pub" ]] || { aviso "Falta $LLAVE.pub. $(pista_secretos)"; return 1; }
    if [[ "$(ssh-keygen -lf "$LLAVE.pub" | cut -d' ' -f2)" != "$B_LLAVE_ANSIBLE" ]]; then
      aviso "La base $VM_BASE se construyó con otra llave de Ansible. $(pista_secretos)"
      return 1
    fi
  fi
}

# La copia de la base de Windows recibe nombre e IP del plan y se reinicia.
# Va antes de cualquier rol: un controlador de dominio no se renombra.
# Los adaptadores se reconocen por MAC y quedan como "nat" y "raiz-lan".
identidad_windows() {
  local objetivo=${VM_HOSTNAME^^} limite
  log "Aplicando identidad propia de $VM_NOMBRE ($VM_HOSTNAME, $VM_IP/$VM_PREFIJO)..."
  winrm_ps "\$ErrorActionPreference = 'Stop'
function Por-Mac(\$m) { Get-NetAdapter | Where-Object { (\$_.MacAddress -replace '-', '') -eq \$m } }
\$nat = Por-Mac '$VM_MAC_NAT'; \$lan = Por-Mac '$VM_MAC_LAN'
if (-not \$nat -or -not \$lan) { throw 'No se encontraron los adaptadores por MAC.' }
if (\$nat.Name -ne 'nat') { Rename-NetAdapter -Name \$nat.Name -NewName 'nat' }
if (\$lan.Name -ne 'raiz-lan') { Rename-NetAdapter -Name \$lan.Name -NewName 'raiz-lan' }
Set-NetIPInterface -InterfaceAlias 'raiz-lan' -AddressFamily IPv4 -Dhcp Disabled
Get-NetIPAddress -InterfaceAlias 'raiz-lan' -AddressFamily IPv4 -ErrorAction SilentlyContinue |
  Where-Object { \$_.IPAddress -ne '$VM_IP' } | Remove-NetIPAddress -Confirm:\$false
if (-not (Get-NetIPAddress -InterfaceAlias 'raiz-lan' -IPAddress '$VM_IP' -ErrorAction SilentlyContinue)) {
  New-NetIPAddress -InterfaceAlias 'raiz-lan' -IPAddress '$VM_IP' -PrefixLength $VM_PREFIJO | Out-Null
}
if (\$env:COMPUTERNAME -ne '$objetivo') {
  Rename-Computer -NewName '$VM_HOSTNAME' -Force -WarningAction SilentlyContinue
}
shutdown.exe /r /t 5 /f /d p:4:1 | Out-Null" >/dev/null ||
    error "No se pudo aplicar la identidad de $VM_NOMBRE por WinRM."
  # Se espera el nombre nuevo: el viejo responde hasta que el reinicio empieza.
  limite=$((SECONDS + VM_ESPERA_MIN * 60))
  log "Esperando a que $VM_NOMBRE reinicie como $objetivo..."
  sleep 30
  until [[ "$(winrm_ps '$env:COMPUTERNAME' 2>/dev/null | tr -d '\r\n')" == "$objetivo" ]]; do
    (( SECONDS < limite )) || error "$VM_NOMBRE no volvió como $objetivo."
    sleep 10
  done
  log "$VM_NOMBRE con identidad propia."
}

restaurar() {
  local base=$VM_BASE b64 ova cfg
  comprobar_recursos
  TMP_OVA=$(mktemp -d "$VM_CACHE/.import.XXXXXX")
  chmod 700 "$TMP_OVA"
  ova="$TMP_OVA/$base.ova"
  log "Descifrando $B_ARCHIVO..."
  gpg --batch --quiet --pinentry-mode loopback --passphrase-file "$PASE_BASES" \
      --output "$ova" --decrypt "$VM_CACHE/$B_ARCHIVO" || error "No se pudo descifrar $B_ARCHIVO. $(pista_secretos)"
  [[ "$(sha256 "$ova")" == "$B_OVA_SHA256" ]] || error "El .ova descifrado no coincide con bases.yml."
  log "Importando $base como $VM_NOMBRE..."
  VBoxManage import "$ova" --vsys 0 --vmname "$VM_NOMBRE" --ostype "$VM_OSTYPE" >/dev/null
  RECIEN=$VM_NOMBRE
  rm -rf -- "$TMP_OVA"; TMP_OVA=""
  VBoxManage setextradata "$VM_NOMBRE" "$MARCA_CLAVE" "$MARCA_VALOR"
  configurar_vm
  VBoxManage startvm "$VM_NOMBRE" --type headless >/dev/null
  if es_windows; then
    esperar_acceso "WinRM en 127.0.0.1:$VM_WINRM"
    identidad_windows
    return
  fi
  # Primera conexión: huella de la base. Luego la copia recibe su identidad
  # (llave de host, machine-id, nombre e IP) y se reinicia con ella.
  local limite=$((SECONDS + 600))
  log "Esperando SSH de la copia (huella de $base)..."
  until ssh_alias "$base" true 2>/dev/null; do
    (( SECONDS < limite )) || error "La copia de $base no respondió por SSH."
    sleep 5
  done
  log "Aplicando identidad propia de $VM_NOMBRE..."
  b64=$(bootstrap_debian_b64)
  printf '%s' "$b64" | ssh_alias "$base" 'base64 -d | sudo bash >/dev/null'
  unset b64
  ssh_alias "$base" 'sudo systemctl reboot' 2>/dev/null || true
  sleep 10
  esperar_acceso "SSH con la huella propia de $VM_NOMBRE en 127.0.0.1:$VM_SSH"
}

# --- Comandos ---------------------------------------------------------------
cmd_crear() {
  local vm
  for vm in "$@"; do
    eval "$(leer_vm "$vm")"
    [[ "$VM_TIPO" == vm ]] || error "$vm es una base; usa base-construir."
    trap al_salir EXIT
    if existe "$vm"; then
      exigir_propia "$vm"
      log "$vm ya existe y es de este script: se comprueba y reutiliza."
      comprobar_config || error "$vm no coincide con red-y-vms.yml (ver arriba)."
      [[ "$(estado_vm "$vm")" == running ]] || VBoxManage startvm "$vm" --type headless >/dev/null
      esperar_acceso "acceso a $vm"
    elif [[ "$MODO" != iso ]] && obtener_base "$VM_BASE" && base_compatible; then
      log "$vm: restauración desde la base $VM_BASE."
      restaurar
    elif [[ "$MODO" == base ]]; then
      error "RAIZ_C_MODO=base y la base $VM_BASE no está disponible o no corresponde a $SEC (ver avisos arriba)."
    else
      log "$vm: sin base utilizable, instalación desde ISO."
      instalar_iso
      if es_windows; then identidad_windows; fi
    fi
    limpiar_tmp
    RECIEN=""
    trap - EXIT
    verificar_guest
  done
}

# Limpia, precarga paquetes (Linux) y apaga la base antes de exportarla.
sellar_base() {
  if es_windows; then
    log "Sellando $VM_NOMBRE: liberando bloques del disco y apagando..."
    winrm_ps 'Remove-Item -Recurse -Force -ErrorAction SilentlyContinue $env:TEMP\*, C:\Windows\Temp\*.tmp; Optimize-Volume -DriveLetter C -ReTrim | Out-Null; Stop-Computer -Force' >/dev/null 2>&1 || true
  else
    log "Precargando paquetes en la caché de apt: $VM_PRECARGA"
    ssh_vm "sudo apt-get -q update >/dev/null && sudo DEBIAN_FRONTEND=noninteractive apt-get -q -y --download-only install $VM_PRECARGA >/dev/null"
    log "Sellando $VM_NOMBRE: machine-id vacío, registros y temporales fuera, fstrim, apagado..."
    ssh_vm 'sudo bash -s' <<'SH' || true
set -e
: >/etc/machine-id
journalctl --rotate >/dev/null 2>&1 || true
journalctl --vacuum-time=1s >/dev/null 2>&1 || true
rm -rf /tmp/* /var/tmp/* /var/lib/apt/lists/*_Packages 2>/dev/null || true
fstrim -a >/dev/null 2>&1 || true
systemctl poweroff
SH
  fi
  esperar_apagado
  expulsar_dvds
}

exportar_base() {
  local dir ova cifrado sha_ova sha_gpg tam iso_sha commit llave=""
  dir=$(mktemp -d "$VM_CACHE/.export.XXXXXX"); chmod 700 "$dir"
  TMP_OVA=$dir
  ova="$dir/$VM_NOMBRE.ova"
  cifrado="$VM_CACHE/$VM_NOMBRE.ova.gpg"
  commit=$(git -C "$RAIZ" rev-parse --short HEAD 2>/dev/null || echo desconocido)
  git -C "$RAIZ" diff --quiet HEAD -- aprovisionamiento/laboratorio 2>/dev/null || commit="$commit+cambios"
  log "Exportando $VM_NOMBRE..."
  VBoxManage export "$VM_NOMBRE" --output "$ova" --options manifest,nomacs \
    --vsys 0 --product "RAIZ $VM_NOMBRE" --version "$commit" >/dev/null
  sha_ova=$(sha256 "$ova")
  log "Cifrando con bases.pass (AES-256)..."
  gpg --batch --quiet --yes --pinentry-mode loopback --passphrase-file "$PASE_BASES" \
      --symmetric --cipher-algo AES256 --compress-algo none --output "$cifrado.tmp" "$ova"
  chmod 600 "$cifrado.tmp"
  mv -- "$cifrado.tmp" "$cifrado"
  rm -rf -- "$dir"; TMP_OVA=""
  sha_gpg=$(sha256 "$cifrado")
  tam=$(stat -c %s "$cifrado")
  log "Calculando sha256 de la ISO de origen..."
  iso_sha=$(sha256 "$VM_ISO")
  [[ "$VM_OS" == debian-* ]] && llave=$(ssh-keygen -lf "$LLAVE.pub" | cut -d' ' -f2)
  python3 -I - "$MANIFIESTO" "$VM_NOMBRE" "$VM_NOMBRE.ova.gpg" "$sha_gpg" "$tam" "$sha_ova" \
      "$(basename "$VM_ISO")" "$iso_sha" "$commit" "$llave" <<'PY'
import datetime, sys, yaml
(ruta, nombre, archivo, sha, tam, sha_ova, iso, iso_sha, commit, llave) = sys.argv[1:]
cabecera = "".join(l for l in open(ruta) if l.startswith("#") or l.startswith("---"))
d = yaml.safe_load(open(ruta)) or {}
bases = d.get("bases") or {}
bases[nombre] = {
    "archivo": archivo, "sha256": sha, "tamano_bytes": int(tam),
    "ova_sha256": sha_ova,
    # Archivo nuevo: hay que subirlo a Drive y anotar su ID.
    "drive_id": "",
    "iso": iso, "iso_sha256": iso_sha, "commit": commit,
    "fecha": datetime.date.today().isoformat(),
}
if llave:
    bases[nombre]["llave_ansible"] = llave
with open(ruta, "w") as f:
    f.write(cabecera)
    yaml.safe_dump({"bases": bases}, f, sort_keys=False, allow_unicode=True)
PY
  log "Base lista: $cifrado ($((tam / 1048576)) MB)"
  log "  sha256 $sha_gpg"
}

cmd_base_construir() {
  local base inicio
  for base in "$@"; do
    inicio=$SECONDS
    eval "$(leer_vm "$base")"
    [[ "$VM_TIPO" == base ]] || error "$base no es una base."
    exigir_secretos "$PASE_BASES"
    command -v gpg >/dev/null || error "Falta gpg."
    mkdir -p -m 700 "$VM_CACHE"
    if existe "$base"; then
      exigir_propia "$base"
      log "Queda una VM de construcción anterior de $base: se elimina."
      eliminar_vm "$base"
    fi
    trap al_salir EXIT
    instalar_iso
    limpiar_tmp
    verificar_guest
    sellar_base
    exportar_base
    log "Eliminando la VM temporal de construcción $base..."
    eliminar_vm "$base"
    RECIEN=""
    trap - EXIT
    log "$base terminada en $(( (SECONDS - inicio) / 60 )) min."
  done
}

cmd_bases_obtener() {
  local base fallos=0
  for base in "$@"; do
    eval "$(leer_vm "$base")"
    obtener_base "$base" || fallos=1
  done
  return "$fallos"
}

# Prepara y valida todas las fuentes de C antes de iniciar o destruir VMs.
# En modo auto/base, descarga y valida las bases solo si la llave local de
# Ansible coincide con la que quedó dentro de la base Debian. Si una base no
# sirve, auto exige la ISO correspondiente antes de permitir el despliegue.
cmd_preparar() {
  local base vm huella modo_base=1
  local -A compatible=()
  exigir_secretos "$LLAVE" "$LLAVE.pub" "$KNOWN" "$SEC/ansible_password" \
    "$CLAVE_WIN" "$SEC/ad_safe_mode_password"

  if [[ "$MODO" != iso ]]; then
    eval "$(leer_vm raiz-base-debian13)"
    eval "$(leer_manifiesto raiz-base-debian13)"
    huella=$(ssh-keygen -lf "$LLAVE.pub" 2>/dev/null | awk '{print $2}')
    if [[ -n "$B_LLAVE_ANSIBLE" && "$huella" != "$B_LLAVE_ANSIBLE" ]]; then
      aviso "La llave local de Ansible no corresponde a las bases del equipo; se omite su descarga."
      modo_base=0
    else
      for base in $(listar bases); do
        eval "$(leer_vm "$base")"
        eval "$(leer_manifiesto "$base")"
        if obtener_base "$base" && base_compatible; then
          compatible[$base]=si
          log "$base: base y secretos compatibles."
        else
          compatible[$base]=no
          modo_base=0
          aviso "$base no se puede restaurar con los secretos actuales."
        fi
      done
    fi
  fi

  for vm in $(listar habilitadas); do
    eval "$(leer_vm "$vm")"
    if [[ "$MODO" == base ]]; then
      [[ "${compatible[$VM_BASE]:-no}" == si ]] ||
        error "$vm requiere una base compatible. Importa el .secrets/lab-c/ original del equipo y ejecuta make lab-preparar."
      log "$vm: lista para restaurarse desde $VM_BASE."
      continue
    fi
    if [[ "$MODO" != iso && "${compatible[$VM_BASE]:-no}" == si ]]; then
      log "$vm: lista para restaurarse desde $VM_BASE."
      continue
    fi
    [[ -n "$VM_ISO" && -r "$VM_ISO" ]] ||
      error "$vm no tiene una base compatible ni se encontró su ISO ($VM_ISO_PATRON). No se inició ni destruyó ninguna VM. Importa los secretos originales o consigue las ISOs oficiales."
    eval "$(leer_manifiesto "$VM_BASE")"
    if [[ -n "$B_ISO_SHA256" && "$(sha256 "$VM_ISO")" != "$B_ISO_SHA256" ]]; then
      error "La ISO de $vm no coincide con el SHA-256 publicado en bases.yml: $VM_ISO"
    fi
    log "$vm: ISO disponible y verificada ($VM_ISO)."
  done

  if [[ "$MODO" == base && "$modo_base" -eq 0 ]]; then
    error "RAIZ_C_MODO=base, pero no todas las bases son compatibles con .secrets/lab-c/."
  fi
  log "Fuentes de Integrante C listas; el despliegue puede continuar."
}

cmd_bases_verificar() {
  local base
  for base in $(listar bases); do
    eval "$(leer_vm "$base")"
    eval "$(leer_manifiesto "$base")"
    if [[ -z "$B_ARCHIVO" ]]; then printf '%-20s sin construir (no está en bases.yml)\n' "$base"; continue; fi
    if [[ ! -f "$VM_CACHE/$B_ARCHIVO" ]]; then
      printf '%-20s no está en caché%s\n' "$base" "${B_DRIVE_ID:+ (disponible en Drive)}"; continue
    fi
    if [[ "$(sha256 "$VM_CACHE/$B_ARCHIVO")" == "$B_SHA256" ]]; then
      printf '%-20s OK  %s  %s\n' "$base" "$B_SHA256" "$VM_CACHE/$B_ARCHIVO"
    else
      printf '%-20s SHA256 DISTINTO  %s\n' "$base" "$VM_CACHE/$B_ARCHIVO"; return 1
    fi
  done
}

cmd_verificar() {
  local vm
  for vm in "$@"; do
    eval "$(leer_vm "$vm")"
    existe "$vm" || error "$vm no existe."
    exigir_propia "$vm"
    comprobar_config || error "$vm no coincide con red-y-vms.yml."
    [[ "$(estado_vm "$vm")" == running ]] || error "$vm no está encendida."
    # Una VM recién encendida o restaurada tarda unos segundos en responder.
    VM_ESPERA_MIN=2 esperar_acceso "acceso a $vm"
    verificar_guest
  done
}

cmd_estado() {
  local vm
  for vm in "$@"; do
    eval "$(leer_vm "$vm")"
    if ! existe "$vm"; then echo "$vm: no existe"; continue; fi
    printf '%s: %s, marca=%s\n' "$vm" "$(estado_vm "$vm")" "$(marcada "$vm" && echo sí || echo NO)"
    info "$vm" | grep -E '^(UUID|memory|cpus|nic[12]|intnet2|macaddress[12]|Forwarding\([0-9]+\))=' | sed 's/^/    /'
  done
}

cmd_destruir() {
  local vm=${1:?Indica la VM a destruir} uuid
  eval "$(leer_vm "$vm")"
  [[ "${CONFIRMAR_BORRADO_VM:-}" == SI ]] || error "Requiere CONFIRMAR_BORRADO_VM=SI"
  existe "$vm" || error "$vm no existe."
  exigir_propia "$vm"
  uuid=$(info "$vm" | sed -n 's/^UUID="\(.*\)"$/\1/p')
  [[ "${RAIZ_C_VM_UUID:-}" == "$uuid" ]] || error "RAIZ_C_VM_UUID debe ser $uuid (UUID de $vm)."
  log "Eliminando $vm..."
  eliminar_vm "$uuid"
  log "$vm eliminada."
}

# Una interrupción (Ctrl+C, kill) sale con error para que al_salir limpie.
trap 'exit 130' INT
trap 'exit 143' TERM

accion=${1:-}
shift || true
command -v VBoxManage >/dev/null || error "VBoxManage no está disponible."
[[ "$MODO" =~ ^(auto|base|iso)$ ]] || error "RAIZ_C_MODO debe ser auto, base o iso."
case "$accion" in
  crear|verificar|estado)
    if [[ $# -eq 0 ]]; then mapfile -t vms < <(listar habilitadas); set -- "${vms[@]}"; fi ;;
  base-construir|bases-obtener)
    if [[ $# -eq 0 ]]; then mapfile -t vms < <(listar bases); set -- "${vms[@]}"; fi ;;
esac
case "$accion" in
  crear) cmd_crear "$@" ;;
  verificar) cmd_verificar "$@" ;;
  estado) cmd_estado "$@" ;;
  destruir) cmd_destruir "$@" ;;
  base-construir) cmd_base_construir "$@" ;;
  bases-obtener) cmd_bases_obtener "$@" ;;
  bases-verificar) cmd_bases_verificar ;;
  preparar) cmd_preparar ;;
  habilitadas) listar habilitadas | paste -sd, ;;
  *) sed -n '2,22p' "$0" | sed 's/^# \{0,1\}//'; exit 2 ;;
esac
