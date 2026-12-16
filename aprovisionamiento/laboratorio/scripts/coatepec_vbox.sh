#!/usr/bin/env bash
set -euo pipefail

RED_INTERNA="${RAIZ_INTNET:-raiz-lan}"
USUARIO_SSH="orison"
LLAVE_PUBLICA=".secrets/ssh/raiz_nube_ed25519.pub"
ARCHIVO_INVENTARIO=".secrets/coatepec_vbox_hosts.ini"

# 2212 es de hq-xal-mon01 (red-y-vms.yml); 2211 Xalapa, 2233 Huatusco, 55985 Córdoba.
PUERTO_SSH_NAS="${RAIZ_COA_NAS_SSH:-2214}"
PUERTO_SSH_MAIL="${RAIZ_COA_MAIL_SSH:-2213}"

CARPETA_IMAGENES="${XDG_CACHE_HOME:-$HOME/.cache}/raiz-e01/imagenes"
CARPETA_DISCOS="${XDG_DATA_HOME:-$HOME/.local/share}/raiz-e01/coatepec-vbox"

NOMBRE_IMAGEN="debian-13-genericcloud-amd64.raw"
URL_IMAGEN="https://cloud.debian.org/images/cloud/trixie/latest/${NOMBRE_IMAGEN}"
RUTA_IMAGEN_RAW="${CARPETA_IMAGENES}/${NOMBRE_IMAGEN}"
RUTA_DISCO_BASE="${CARPETA_IMAGENES}/debian-13-base.vdi"

preparar_imagen_base() {
  mkdir -p "$CARPETA_IMAGENES" "$CARPETA_DISCOS"
  chmod 700 "$(dirname "$CARPETA_IMAGENES")" "$CARPETA_IMAGENES"

  if [[ -f "$RUTA_DISCO_BASE" ]]; then
    echo "Disco base VDI ya disponible en caché: $RUTA_DISCO_BASE"
    return 0
  fi

  if [[ ! -f "$RUTA_IMAGEN_RAW" ]]; then
    echo "Descargando Debian 13 Cloud (.raw)..."
    curl -fL "$URL_IMAGEN" -o "${RUTA_IMAGEN_RAW}.tmp"
    mv "${RUTA_IMAGEN_RAW}.tmp" "$RUTA_IMAGEN_RAW"
  fi

  echo "Convirtiendo imagen .raw a disco VirtualBox (.vdi)..."
  VBoxManage convertfromraw "$RUTA_IMAGEN_RAW" "$RUTA_DISCO_BASE" --format VDI
}

crear_semilla_cloud_init() {
  local nombre_vm="$1"
  local ip_interna="$2"
  local mac_nat="$3"
  local mac_lan="$4"
  local ruta_iso="${CARPETA_DISCOS}/${nombre_vm}-semilla.iso"
  local carpeta_tmp
  local contenido_llave

  if [[ ! -f "$LLAVE_PUBLICA" ]]; then
    echo "Falta la llave pública: $LLAVE_PUBLICA (ejecuta primero: make secrets)" >&2
    exit 1
  fi

  contenido_llave="$(cat "$LLAVE_PUBLICA")"
  carpeta_tmp="$(mktemp -d)"

  cat > "${carpeta_tmp}/meta-data" <<META
instance-id: ${nombre_vm}
local-hostname: ${nombre_vm}
META

  cat > "${carpeta_tmp}/user-data" <<USER
#cloud-config
hostname: ${nombre_vm}
manage_etc_hosts: true
users:
  - name: ${USUARIO_SSH}
    sudo: ALL=(ALL) NOPASSWD:ALL
    groups: sudo
    shell: /bin/bash
    ssh_authorized_keys:
      - ${contenido_llave}
USER

  cat > "${carpeta_tmp}/network-config" <<NET
version: 2
ethernets:
  raiznat:
    match:
      macaddress: "${mac_nat}"
    set-name: raiznat
    dhcp4: true
  raizlan:
    match:
      macaddress: "${mac_lan}"
    set-name: raizlan
    addresses:
      - ${ip_interna}
    optional: true
NET

  genisoimage -quiet -output "$ruta_iso" -volid cidata -joliet -rock \
    "${carpeta_tmp}/user-data" "${carpeta_tmp}/meta-data" "${carpeta_tmp}/network-config"

  rm -rf "$carpeta_tmp"
}

asegurar_maquina() {
  local nombre_vm="$1"
  local memoria_mb="$2"
  local cpus="$3"
  local puerto_ssh="$4"
  local ip_interna="$5"
  local mac_nat="$6"
  local mac_lan="$7"
  local incluir_raid="$8"

  if VBoxManage showvminfo "$nombre_vm" >/dev/null 2>&1; then
    echo "VM ya existente en VirtualBox: $nombre_vm (solo se enciende)"
    VBoxManage startvm "$nombre_vm" --type headless >/dev/null 2>&1 || true
    return 0
  fi

  preparar_imagen_base
  crear_semilla_cloud_init "$nombre_vm" "$ip_interna" "$mac_nat" "$mac_lan"

  local disco_sistema="${CARPETA_DISCOS}/${nombre_vm}.vdi"
  local ruta_iso="${CARPETA_DISCOS}/${nombre_vm}-semilla.iso"
  local mac_nat_vbox="${mac_nat//:/}"
  local mac_lan_vbox="${mac_lan//:/}"

  VBoxManage clonemedium disk "$RUTA_DISCO_BASE" "$disco_sistema" --format VDI >/dev/null
  VBoxManage modifymedium disk "$disco_sistema" --resize 20480 >/dev/null

  echo "Creando VM nueva en VirtualBox: $nombre_vm..."
  VBoxManage createvm --name "$nombre_vm" --ostype Debian_64 --register >/dev/null
  VBoxManage modifyvm "$nombre_vm" \
    --memory "$memoria_mb" \
    --cpus "$cpus" \
    --firmware bios \
    --rtc-use-utc on \
    --boot1 disk \
    --nic1 nat \
    --nic-type1 virtio \
    --macaddress1 "$mac_nat_vbox" \
    --natpf1 "ssh,tcp,127.0.0.1,${puerto_ssh},,22" \
    --nic2 intnet \
    --nic-type2 virtio \
    --macaddress2 "$mac_lan_vbox" \
    --intnet2 "$RED_INTERNA"

  VBoxManage storagectl "$nombre_vm" --name "SATA" --add sata --controller IntelAhci --portcount 5
  VBoxManage storageattach "$nombre_vm" --storagectl "SATA" --port 0 --device 0 --type hdd --medium "$disco_sistema"

  if [[ "$incluir_raid" == "si" ]]; then
    for numero in 1 2 3; do
      local disco_raid="${CARPETA_DISCOS}/${nombre_vm}-raid${numero}.vdi"
      VBoxManage createmedium disk --filename "$disco_raid" --size 4096 --format VDI >/dev/null
      VBoxManage storageattach "$nombre_vm" --storagectl "SATA" --port "$numero" --device 0 --type hdd --medium "$disco_raid"
    done
  fi

  VBoxManage storagectl "$nombre_vm" --name "IDE" --add ide
  VBoxManage storageattach "$nombre_vm" --storagectl "IDE" --port 0 --device 0 --type dvddrive --medium "$ruta_iso"

  VBoxManage startvm "$nombre_vm" --type headless
}

esperar_ssh() {
  local nombre_vm="$1"
  local puerto_ssh="$2"
  local llave_privada="${LLAVE_PUBLICA%.pub}"

  echo "Esperando a que $nombre_vm responda por SSH en puerto $puerto_ssh..."
  for intento in $(seq 1 40); do
    if ssh -i "$llave_privada" -p "$puerto_ssh" \
      -o BatchMode=yes -o ConnectTimeout=3 -o StrictHostKeyChecking=no \
      -o UserKnownHostsFile=/dev/null \
      "${USUARIO_SSH}@127.0.0.1" true 2>/dev/null; then
      echo "$nombre_vm listo por SSH."
      return 0
    fi
    sleep 3
  done

  echo "Tiempo agotado esperando SSH en $nombre_vm (puerto $puerto_ssh)." >&2
  return 1
}

generar_inventario() {
  mkdir -p "$(dirname "$ARCHIVO_INVENTARIO")"

  cat > "$ARCHIVO_INVENTARIO" <<INV
[almacenamiento]
ben-coa-nas01 ansible_host=127.0.0.1 ansible_port=${PUERTO_SSH_NAS} ansible_user=${USUARIO_SSH} ansible_ssh_private_key_file=.secrets/ssh/raiz_nube_ed25519 nas_raid_disks='["/dev/sdb","/dev/sdc","/dev/sdd"]'

[correo]
ben-coa-mail01 ansible_host=127.0.0.1 ansible_port=${PUERTO_SSH_MAIL} ansible_user=${USUARIO_SSH} ansible_ssh_private_key_file=.secrets/ssh/raiz_nube_ed25519
INV

  echo "Inventario generado en $ARCHIVO_INVENTARIO"
}

asegurar_maquina "ben-coa-nas01" 2048 2 "$PUERTO_SSH_NAS" "10.10.17.11/16" "08:00:27:17:11:01" "08:00:27:17:11:02" "si"
asegurar_maquina "ben-coa-mail01" 2048 2 "$PUERTO_SSH_MAIL" "10.10.17.10/16" "08:00:27:17:10:01" "08:00:27:17:10:02" "no"
generar_inventario
esperar_ssh "ben-coa-nas01" "$PUERTO_SSH_NAS"
esperar_ssh "ben-coa-mail01" "$PUERTO_SSH_MAIL"
