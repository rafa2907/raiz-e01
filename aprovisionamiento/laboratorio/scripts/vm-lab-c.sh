#!/usr/bin/env bash
# Crea, verifica y destruye por código las VMs del Integrante C en VirtualBox.
# Fuente única: aprovisionamiento/laboratorio/red-y-vms.yml
#
# Uso:
#   vm-lab-c.sh crear     [vm...]   instala desde ISO sin intervención (idempotente)
#   vm-lab-c.sh verificar [vm...]   comprueba configuración, huella SSH e IP fija
#   vm-lab-c.sh estado    [vm...]   muestra estado y red
#   vm-lab-c.sh destruir  <vm>      requiere CONFIRMAR_BORRADO_VM=SI y RAIZ_C_VM_UUID
# Sin [vm...] se usan las VMs con `habilitada: true`.
#
# Solo gestiona VMs con la marca raiz/owner=integrante-c (la pone `crear`).
# Cualquier otra VM con el mismo nombre se deja intacta y se informa.
set -euo pipefail

RAIZ=$(cd -- "$(dirname -- "$0")/../../.." && pwd)
DEF="$RAIZ/aprovisionamiento/laboratorio/red-y-vms.yml"
PRINCIPAL="$RAIZ/inventario/group_vars/all/principal.yml"
POST="$RAIZ/aprovisionamiento/laboratorio/postinstall"
SEC="$RAIZ/.secrets/lab-c"
LLAVE="$SEC/ssh/raiz_lab_ed25519"
KNOWN="$SEC/known_hosts"
MARCA_CLAVE="raiz/owner"
MARCA_VALOR="integrante-c"
ESPERA_MIN=${RAIZ_C_ESPERA_MIN:-60}

log() { printf '[%(%H:%M:%S)T] %s\n' -1 "$*"; }
error() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }

# --- Lectura de la definición --------------------------------------------
# Imprime variables VM_* listas para eval (valores escapados con shlex).
leer_vm() {
  python3 -I - "$DEF" "$PRINCIPAL" "$1" <<'PY'
import glob, os, shlex, sys, yaml
defn, principal, nombre = sys.argv[1:]
d = yaml.safe_load(open(defn))
vm = next((v for v in d["lab_vms"] if v["name"] == nombre), None)
if vm is None:
    sys.exit(f"ERROR: {nombre} no está en {defn}")
red, base = d["lab_network"], d["lab_defaults"]
# La IP debe coincidir con el plan de Xalapa (solo lectura de principal.yml).
if os.path.exists(principal):
    nodos = (yaml.safe_load(open(principal)) or {}).get("nodos", {})
    if nombre in nodos and nodos[nombre]["ip"] != vm["ip"]:
        sys.exit(f"ERROR: IP de {nombre} difiere: {vm['ip']} (red-y-vms) "
                 f"vs {nodos[nombre]['ip']} (principal.yml)")
iso_dir = os.path.expanduser(os.environ.get("RAIZ_C_ISO_DIR") or base["iso_dir"])
isos = sorted(glob.glob(os.path.join(iso_dir, vm["iso"])))
ssh = [r["host"] for r in vm.get("reenvios", []) if r["nombre"] == "ssh"]
valores = {
    "NOMBRE": vm["name"], "HABILITADA": str(vm.get("habilitada", False)).lower(),
    "OS": vm["os"], "OSTYPE": vm["ostype"], "ISO": isos[-1] if isos else "",
    "ISO_PATRON": os.path.join(iso_dir, vm["iso"]),
    "IP": vm["ip"], "PREFIJO": red["prefijo"], "IFACE": red["iface_lan"],
    "INTNET": red["intnet"], "MAC_NAT": vm["mac_nat"], "MAC_LAN": vm["mac_lan"],
    "CPU": vm["vcpu"], "RAM": vm["ram_mb"], "DISCO_GB": vm["disk_gb"],
    "NICTIPO": base["nic_tipo"], "USUARIO": base["usuario"],
    "DOMINIO": base["dominio"], "TZ": base["zona_horaria"],
    "MARGEN": base["margen_ram_mb"], "SSH": ssh[0] if ssh else "",
    "REENVIOS": " ".join(f'{r["nombre"]},{r["host"]},{r["guest"]}'
                         for r in vm.get("reenvios", [])),
}
for k, v in valores.items():
    print(f"VM_{k}={shlex.quote(str(v))}")
PY
}

vms_habilitadas() {
  python3 -I - "$DEF" <<'PY'
import sys, yaml
for v in yaml.safe_load(open(sys.argv[1]))["lab_vms"]:
    if v.get("habilitada"):
        print(v["name"])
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

ssh_vm() {
  ssh -o BatchMode=yes -o ConnectTimeout=5 -o IdentitiesOnly=yes \
      -o StrictHostKeyChecking=yes -o UserKnownHostsFile="$KNOWN" \
      -o HostKeyAlgorithms=ssh-ed25519 -i "$LLAVE" -p "$VM_SSH" \
      "$VM_USUARIO@127.0.0.1" "$@"
}

esperar_ssh() {
  local limite=$((SECONDS + ESPERA_MIN * 60)) est
  log "Esperando SSH con huella verificada en 127.0.0.1:$VM_SSH (máx. ${ESPERA_MIN} min)..."
  until ssh_vm true 2>/dev/null; do
    est=$(estado_vm "$VM_NOMBRE")
    [[ "$est" == running ]] || error "La VM quedó en estado '$est' durante la instalación."
    (( SECONDS < limite )) || error "Tiempo agotado esperando SSH en $VM_NOMBRE."
    sleep 20
  done
  log "SSH disponible ($(( SECONDS / 60 )) min desde el inicio)."
}

# Saca los ISO (instalación y auxiliar) de las unidades de DVD.
expulsar_dvds() {
  local linea clave ruta ctl puerto disp
  while IFS= read -r linea; do
    clave=${linea%%=*}; clave=${clave//\"/}
    ruta=${linea#*=}; ruta=${ruta//\"/}
    [[ "$ruta" == *.iso || "$ruta" == *.viso ]] || continue
    ctl=${clave%-*-*}; puerto=${clave#"$ctl"-}; disp=${puerto#*-}; puerto=${puerto%-*}
    VBoxManage storageattach "$VM_NOMBRE" --storagectl "$ctl" --port "$puerto" \
      --device "$disp" --type dvddrive --medium emptydrive --forceunmount >/dev/null 2>&1 || true
    [[ "$ruta" == *.viso ]] && VBoxManage closemedium dvd "$ruta" >/dev/null 2>&1 || true
  done < <(info "$VM_NOMBRE" | grep -E '^"[^"]+-[0-9]+-[0-9]+"=')
}

# Archivos auxiliares de la instalación: contienen la llave de host y el hash
# de la contraseña. Se borran siempre al salir, haya éxito o error.
AUX=""
limpiar_aux() {
  if [[ -n "$AUX" && -d "$AUX" ]]; then
    existe "$VM_NOMBRE" && expulsar_dvds
    # El instalador puede desconectar el ISO auxiliar por su cuenta y dejarlo
    # registrado: se cierra cualquier medio que siga apuntando a $AUX.
    VBoxManage list dvds | sed -n 's/^Location: *//p' | grep -F -- "$AUX/" |
      while IFS= read -r m; do VBoxManage closemedium dvd "$m" >/dev/null 2>&1 || true; done
    rm -rf -- "$AUX"
    log "Archivos temporales de instalación eliminados."
  fi
}

# Si `crear` falla, la VM recién creada (nunca una previa) se elimina para que
# el siguiente intento empiece limpio en lugar de reutilizar una VM a medias.
RECIEN=""
al_salir() {
  local rc=$?
  limpiar_aux
  if (( rc != 0 )) && [[ -n "$RECIEN" ]] && existe "$RECIEN" && marcada "$RECIEN"; then
    log "La creación de $RECIEN falló: se elimina la VM a medias."
    VBoxManage controlvm "$RECIEN" poweroff >/dev/null 2>&1 || true
    sleep 3
    VBoxManage unregistervm "$RECIEN" --delete >/dev/null 2>&1 || true
  fi
}

# --- Comandos ---------------------------------------------------------------
crear_debian() {
  local cfgdir puerto r nombre host guest disponible plantilla cmd b64
  [[ -n "$VM_ISO" ]] || error "No se encontró la ISO: $VM_ISO_PATRON"
  for f in "$LLAVE" "$LLAVE.pub" "$KNOWN" "$SEC/ansible_password" \
      "$SEC/hostkeys/$VM_NOMBRE/ssh_host_ed25519_key"; do
    [[ -s "$f" ]] || error "Falta $f. Ejecuta scripts/generar-secretos-lab-c.sh"
  done
  for r in $VM_REENVIOS; do
    IFS=, read -r nombre host guest <<<"$r"
    ! ss -Hltn "sport = :$host" | grep -q . || error "El puerto 127.0.0.1:$host ya está en uso."
  done
  disponible=$(awk '/^MemAvailable:/ {print int($2/1024)}' /proc/meminfo)
  (( disponible >= VM_RAM + VM_MARGEN )) || error "RAM insuficiente: disponibles ${disponible} MB, \
se necesitan $((VM_RAM + VM_MARGEN)) MB (${VM_RAM} de la VM + ${VM_MARGEN} de margen). \
Apaga alguna VM y vuelve a intentarlo."

  log "Creando $VM_NOMBRE ($VM_OSTYPE, ${VM_CPU} vCPU, ${VM_RAM} MB, ${VM_DISCO_GB} GB)..."
  VBoxManage createvm --name "$VM_NOMBRE" --ostype "$VM_OSTYPE" --register >/dev/null
  RECIEN=$VM_NOMBRE
  VBoxManage setextradata "$VM_NOMBRE" "$MARCA_CLAVE" "$MARCA_VALOR"
  cfgdir=$(dirname "$(info "$VM_NOMBRE" | sed -n 's/^CfgFile="\(.*\)"$/\1/p')")

  VBoxManage modifyvm "$VM_NOMBRE" --memory "$VM_RAM" --cpus "$VM_CPU" \
    --graphicscontroller vmsvga --vram 16 --rtc-use-utc on \
    --boot1 disk --boot2 dvd --boot3 none --boot4 none \
    --nic1 nat --nic-type1 "$VM_NICTIPO" --mac-address1 "$VM_MAC_NAT" \
    --nic2 intnet --nic-type2 "$VM_NICTIPO" --mac-address2 "$VM_MAC_LAN" --intnet2 "$VM_INTNET" \
    --nic3 none --nic4 none
  for r in $VM_REENVIOS; do
    IFS=, read -r nombre host guest <<<"$r"
    VBoxManage modifyvm "$VM_NOMBRE" --nat-pf1 "$nombre,tcp,127.0.0.1,$host,,$guest"
  done
  VBoxManage storagectl "$VM_NOMBRE" --name SATA --add sata --controller IntelAhci --portcount 4
  VBoxManage createmedium disk --filename "$cfgdir/$VM_NOMBRE.vdi" \
    --size $((VM_DISCO_GB * 1024)) --format VDI >/dev/null
  VBoxManage storageattach "$VM_NOMBRE" --storagectl SATA --port 0 --device 0 \
    --type hdd --medium "$cfgdir/$VM_NOMBRE.vdi"

  AUX=$(mktemp -d "$cfgdir/raiz-aux.XXXXXX")
  chmod 700 "$AUX"
  tr -d '\n' <"$SEC/ansible_password" >"$AUX/clave"

  # Script de arranque con los valores de esta VM, embebido en base64.
  b64=$(python3 -I - "$POST/debian-bootstrap.sh.tpl" <<PY
import base64, string, sys
t = string.Template(open(sys.argv[1]).read())
priv = open("$SEC/hostkeys/$VM_NOMBRE/ssh_host_ed25519_key", "rb").read()
s = t.substitute(
    usuario="$VM_USUARIO", iface="$VM_IFACE", ip="$VM_IP", prefijo="$VM_PREFIJO",
    nombre="$VM_NOMBRE", dominio="$VM_DOMINIO", llave_pub=open("$LLAVE.pub").read().strip(),
    hostkey_pub=open("$SEC/hostkeys/$VM_NOMBRE/ssh_host_ed25519_key.pub").read().strip(),
    hostkey_priv_b64=base64.b64encode(priv).decode())
print(base64.b64encode(s.encode()).decode())
PY
)
  cmd="chroot /target /bin/bash -c 'printf %s $b64 | base64 -d >/root/raiz-bootstrap.sh && /bin/bash /root/raiz-bootstrap.sh; rc=\$?; rm -f /root/raiz-bootstrap.sh; exit \$rc'"

  log "Instalación desatendida desde $(basename "$VM_ISO")..."
  VBoxManage unattended install "$VM_NOMBRE" --iso="$VM_ISO" \
    --user="$VM_USUARIO" --user-password-file="$AUX/clave" --full-user-name="Ansible RAIZ" \
    --hostname="$VM_NOMBRE.$VM_DOMINIO" --time-zone="$VM_TZ" --locale=en_US --country=MX \
    --script-template="$POST/debian-preseed.cfg" --post-install-command="$cmd" \
    --auxiliary-base-path="$AUX/" --start-vm=headless >/dev/null
  rm -f -- "$AUX/clave"
  unset b64 cmd

  esperar_ssh
}

cmd_crear() {
  local vm
  for vm in "$@"; do
    eval "$(leer_vm "$vm")"
    [[ "$VM_OS" == debian-* ]] || error "$vm ($VM_OS): la creación de Windows llega en la Fase 3.3."
    trap al_salir EXIT
    if existe "$vm"; then
      exigir_propia "$vm"
      log "$vm ya existe y es de este script: se comprueba y reutiliza."
      comprobar_config || error "$vm no coincide con red-y-vms.yml (ver arriba)."
      [[ "$(estado_vm "$vm")" == running ]] || VBoxManage startvm "$vm" --type headless >/dev/null
      esperar_ssh
    else
      crear_debian
    fi
    limpiar_aux
    AUX=""
    RECIEN=""
    trap - EXIT
    verificar_guest
  done
}

verificar_guest() {
  local salida
  salida=$(ssh_vm "hostname; ip -4 -o addr show $VM_IFACE | awk '{print \$4}'; sudo -n true && echo SUDO_OK")
  log "Comprobación en $VM_NOMBRE:"
  sed 's/^/    /' <<<"$salida"
  grep -Fxq "$VM_NOMBRE" <<<"$salida" || error "Hostname inesperado."
  grep -Fxq "$VM_IP/$VM_PREFIJO" <<<"$salida" || error "La IP de $VM_IFACE no es $VM_IP/$VM_PREFIJO."
  grep -Fxq SUDO_OK <<<"$salida" || error "sudo sin contraseña no disponible."
  log "$VM_NOMBRE OK: huella verificada, $VM_IP/$VM_PREFIJO en $VM_IFACE, sudo listo."
}

cmd_verificar() {
  local vm
  for vm in "$@"; do
    eval "$(leer_vm "$vm")"
    existe "$vm" || error "$vm no existe."
    exigir_propia "$vm"
    comprobar_config || error "$vm no coincide con red-y-vms.yml."
    [[ "$(estado_vm "$vm")" == running ]] || error "$vm no está encendida."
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
  if [[ "$(estado_vm "$vm")" != poweroff ]]; then
    log "Apagando $vm..."
    VBoxManage controlvm "$vm" poweroff >/dev/null 2>&1 || true
    sleep 3
  fi
  VBoxManage unregistervm "$uuid" --delete
  log "$vm eliminada."
}

accion=${1:-}
shift || true
command -v VBoxManage >/dev/null || error "VBoxManage no está disponible."
if [[ $# -eq 0 && "$accion" != destruir ]]; then
  mapfile -t vms < <(vms_habilitadas)
  set -- "${vms[@]}"
fi
case "$accion" in
  crear) cmd_crear "$@" ;;
  verificar) cmd_verificar "$@" ;;
  estado) cmd_estado "$@" ;;
  destruir) cmd_destruir "$@" ;;
  *) echo "Uso: $0 crear|verificar|estado [vm...] | destruir <vm>"; exit 2 ;;
esac
