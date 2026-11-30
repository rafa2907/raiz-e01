#!/usr/bin/env bash
# Ejecutar dentro de una copia nueva de Debian 13 cuando falte la cuenta de control.
# Uso: sudo -n bash preparar-base.sh "$(cat ~/.ssh/id_ed25519.pub)"
set -euo pipefail
[[ $(id -u) == 0 ]] || { echo 'Ejecuta como root dentro de la copia de trabajo.' >&2; exit 1; }
llave=${1:?Indica la llave pública del control.}
[[ "$llave" != *$'\n'* ]] || { echo 'Indica una sola llave pública.' >&2; exit 1; }
printf '%s\n' "$llave" | ssh-keygen -lf - >/dev/null

export DEBIAN_FRONTEND=noninteractive
apt-get update
apt-get install -y openssh-server python3 sudo
id ansible >/dev/null 2>&1 || useradd -m -s /bin/bash ansible

casa=$(getent passwd ansible | cut -d: -f6)
grupo=$(id -gn ansible)
install -d -m 700 -o ansible -g "$grupo" "$casa/.ssh"
autorizadas="$casa/.ssh/authorized_keys"
touch "$autorizadas"
chown "ansible:$grupo" "$autorizadas"
chmod 600 "$autorizadas"
if ! grep -Fxq -- "$llave" "$autorizadas"; then
    printf '%s\n' "$llave" >>"$autorizadas"
fi

regla=/etc/sudoers.d/raiz-ansible
if [[ ! -e "$regla" ]]; then
    temporal=$(mktemp)
    trap 'unlink "$temporal"' EXIT
    printf 'ansible ALL=(ALL) NOPASSWD:ALL\n' >"$temporal"
    visudo -cf "$temporal" >/dev/null
    install -m 440 "$temporal" "$regla"
fi
runuser -u ansible -- sudo -n true
systemctl enable --now ssh
echo 'Verifica SSH por llave desde el control y apaga la base antes de clonar.'
