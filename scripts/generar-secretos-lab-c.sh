#!/usr/bin/env bash
# Genera los secretos del laboratorio del Integrante C en .secrets/lab-c/
# (excluido de Git). Nunca sobrescribe un secreto existente.
#   ssh/raiz_lab_ed25519          llave de Ansible para los nodos Linux
#   hostkeys/<vm|base>/ssh_host_* llave de host pregenerada de cada VM y base
#                                 Linux, para verificar su huella sin confiar
#   known_hosts                   se regenera desde las llaves públicas de host
#                                 (VMs por [127.0.0.1]:puerto, bases por alias)
#   ansible_password              contraseña de consola del usuario ansible
#   windows_admin_password        contraseña del Administrador de Windows
#   ad_safe_mode_password         contraseña del modo de restauración de AD
#                                 (DSRM) de ben-cor-dc01
#   bases.pass                    clave de cifrado gpg de las bases .ova.gpg
# En otra máquina se copia el .secrets/ del equipo: este script no reemplaza
# nada existente, así que las bases y las VMs siguen coincidiendo.
# Uso: scripts/generar-secretos-lab-c.sh
set -euo pipefail
cd "$(dirname "$0")/.."
DEF=aprovisionamiento/laboratorio/red-y-vms.yml
DIR=.secrets/lab-c
umask 077
mkdir -p "$DIR/ssh" "$DIR/hostkeys"

for c in ssh-keygen openssl python3; do
  command -v "$c" >/dev/null || { echo "Falta $c" >&2; exit 1; }
done

# Secretos que quedan dentro de las bases publicadas (ver aviso al final).
LIGADOS_NUEVOS=""
for f in ssh/raiz_lab_ed25519 windows_admin_password bases.pass; do
  [[ -e "$DIR/$f" ]] || LIGADOS_NUEVOS="$LIGADOS_NUEVOS $f"
done
if [[ ! -e "$DIR/ssh/raiz_lab_ed25519" ]]; then
  ssh-keygen -q -t ed25519 -N '' -C "raiz-lab-c-ansible" -f "$DIR/ssh/raiz_lab_ed25519"
  echo "Creada llave de Ansible $DIR/ssh/raiz_lab_ed25519"
fi

secreto() {  # $1 = archivo, $2 = generador
  if [[ ! -e "$1" ]]; then
    local tmp
    tmp=$(mktemp "$1.XXXXXX")
    "$2" >"$tmp"
    ln "$tmp" "$1" && rm -f "$tmp"
    echo "Creado $1"
  fi
}
gen_hex() { openssl rand -hex 24; }
# Windows exige mayúsculas, minúsculas, dígitos y símbolo.
gen_win() { printf 'Rz-%s-%s9a\n' "$(openssl rand -hex 10)" "$(openssl rand -hex 4 | tr a-f A-F)"; }
secreto "$DIR/ansible_password" gen_hex
secreto "$DIR/windows_admin_password" gen_win
secreto "$DIR/ad_safe_mode_password" gen_win
gen_pass() { openssl rand -hex 32; }
secreto "$DIR/bases.pass" gen_pass
if [[ -n "$LIGADOS_NUEVOS" ]]; then
  cat >&2 <<AVISO
AVISO: se generaron secretos nuevos en $DIR:$LIGADOS_NUEVOS. Las bases publicadas en Drive
(bases.yml) se construyeron con el .secrets/lab-c/ del equipo y no funcionan
con estos: copia esa carpeta completa por un canal privado antes de make up,
o instala desde ISO con RAIZ_C_MODO=iso (vm-lab-c.sh lo explica al fallar).
AVISO
fi

# VMs Linux y su puerto SSH reenviado; las bases se identifican por alias.
mapfile -t vms < <(python3 -I - "$DEF" <<'PY'
import sys, yaml
d = yaml.safe_load(open(sys.argv[1]))
for v in d["lab_vms"]:
    if v["os"].startswith("debian"):
        ssh = [r["host"] for r in v.get("reenvios", []) if r["nombre"] == "ssh"]
        print(f'{v["name"]} {ssh[0] if ssh else ""}')
for b in d.get("lab_bases", []):
    if b["os"].startswith("debian"):
        print(f'{b["name"]} alias')
PY
)

KH_TMP=$(mktemp "$DIR/known_hosts.XXXXXX")
trap 'rm -f "$KH_TMP"' EXIT
for linea in "${vms[@]}"; do
  read -r vm puerto <<<"$linea"
  [[ "$vm" =~ ^[a-z0-9-]+$ ]] || { echo "Nombre de VM inválido: $vm" >&2; exit 1; }
  mkdir -p "$DIR/hostkeys/$vm"
  llave="$DIR/hostkeys/$vm/ssh_host_ed25519_key"
  if [[ ! -e "$llave" ]]; then
    ssh-keygen -q -t ed25519 -N '' -C "root@$vm" -f "$llave"
    echo "Creada llave de host de $vm"
  fi
  if [[ "$puerto" == alias ]]; then
    printf '%s %s\n' "$vm" "$(cut -d' ' -f1,2 "$llave.pub")" >>"$KH_TMP"
  elif [[ -n "$puerto" ]]; then
    printf '[127.0.0.1]:%s %s\n' "$puerto" "$(cut -d' ' -f1,2 "$llave.pub")" >>"$KH_TMP"
  fi
done
mv "$KH_TMP" "$DIR/known_hosts"
trap - EXIT
echo "Actualizado $DIR/known_hosts (${#vms[@]} VMs y bases Linux)"
