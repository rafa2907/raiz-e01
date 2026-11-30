#!/usr/bin/env bash
# Ejecutar como root mediante SSH autenticado, únicamente dentro de un clon nuevo.
# El operador debe verificar el UUID en VirtualBox antes de invocar el script.
set -euo pipefail
nombre=${1:?Indica el hostname del clon}
[[ $nombre =~ ^hq-xal-[a-z0-9]+$ ]] || exit 2
[[ $(systemd-detect-virt) == oracle ]] || exit 2

respaldo=/var/backups/raiz-identidad-"$nombre"
if [[ ! -f "$respaldo/completo" ]]; then
    install -d -m 0700 "$respaldo"
    for archivo in /etc/hostname /etc/hosts /etc/machine-id /var/lib/dbus/machine-id /etc/ssh/ssh_host_*; do
        [[ -e $archivo ]] || continue
        cp -an --parents "$archivo" "$respaldo"
    done
    for clave in /etc/ssh/ssh_host_*_key; do
        mv "$clave" "$respaldo/${clave##*/}.anterior"
        [[ ! -e "$clave.pub" ]] || mv "$clave.pub" "$respaldo/${clave##*/}.pub.anterior"
    done
    ssh-keygen -A
    systemd-id128 new > /etc/machine-id
    ln -sfn /etc/machine-id /var/lib/dbus/machine-id
    touch "$respaldo/completo"
fi
hostnamectl set-hostname "$nombre"
sed -i -E "s/^127[.]0[.]1[.]1[[:space:]]+.*/127.0.1.1 ${nombre}.int.litoralcafe.mx ${nombre}/" /etc/hosts
if ! grep -qE '^127[.]0[.]1[.]1[[:space:]]' /etc/hosts; then
    printf '127.0.1.1 %s.int.litoralcafe.mx %s\n' "$nombre" "$nombre" >> /etc/hosts
fi
hostname -f
ssh-keygen -lf /etc/ssh/ssh_host_ed25519_key.pub
echo 'Reiniciar para aplicar machine-id y llaves host. Verificar la nueva huella antes del siguiente acceso.'
