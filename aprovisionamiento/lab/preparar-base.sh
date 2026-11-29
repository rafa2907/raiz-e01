#!/usr/bin/env bash
# DÓNDE: dentro de la VM base Debian 13 ("original"), como root, UNA sola vez.
# QUÉ: la deja lista para clonarse y administrarse con Ansible (SSH con llave, sudo sin contraseña).
# USO: bash preparar-base.sh "ssh-ed25519 AAAA... usuario@equipo"
set -euo pipefail
[ "$(id -u)" = 0 ] || { echo "Ejecuta como root"; exit 1; }
[ -n "${1:-}" ] || { echo "Falta la llave pública como argumento"; exit 1; }
apt-get update
apt-get install -y openssh-server python3 sudo
id ansible >/dev/null 2>&1 || useradd -m -s /bin/bash ansible
install -d -m 700 -o ansible -g ansible /home/ansible/.ssh
printf '%s\n' "$1" > /home/ansible/.ssh/authorized_keys
chown ansible:ansible /home/ansible/.ssh/authorized_keys; chmod 600 /home/ansible/.ssh/authorized_keys
printf 'ansible ALL=(ALL) NOPASSWD:ALL\n' > /etc/sudoers.d/ansible; chmod 440 /etc/sudoers.d/ansible
sed -i 's/^#\?PasswordAuthentication.*/PasswordAuthentication no/' /etc/ssh/sshd_config
: > /etc/machine-id   # cada clon genera el suyo al arrancar
echo "Lista. Apaga la VM (poweroff) antes de clonar."
