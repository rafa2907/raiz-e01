#!/bin/bash
# Script de arranque de una VM Debian 13 del Integrante C.
# Lo rellena vm-lab-c.sh (marcadores de string.Template; un signo de dólar
# literal se escribe doble) y lo ejecuta el post-instalador
# de VirtualBox DENTRO de la instalación (chroot /target), una sola vez.
# Deja: usuario Ansible con llave y sudo sin contraseña, llave de host
# conocida, SSH solo por llave e IP fija del plan en la red raiz-lan.
set -euo pipefail
umask 022

USUARIO='${usuario}'
IFACE='${iface}'

# 1. Acceso de Ansible por llave
casa=$$(getent passwd "$$USUARIO" | cut -d: -f6)
grupo=$$(id -gn "$$USUARIO")
install -d -m 0700 -o "$$USUARIO" -g "$$grupo" "$$casa/.ssh"
printf '%s\n' '${llave_pub}' >"$$casa/.ssh/authorized_keys"
chown "$$USUARIO:$$grupo" "$$casa/.ssh/authorized_keys"
chmod 0600 "$$casa/.ssh/authorized_keys"

regla=/etc/sudoers.d/raiz-ansible
printf '%s ALL=(ALL) NOPASSWD:ALL\n' "$$USUARIO" >"$$regla.tmp"
chmod 0440 "$$regla.tmp"
visudo -cf "$$regla.tmp" >/dev/null
mv "$$regla.tmp" "$$regla"

# 2. Llave de host pregenerada en el nodo de control (huella verificable)
umask 077
printf '%s' '${hostkey_priv_b64}' | base64 -d >/etc/ssh/ssh_host_ed25519_key
umask 022
printf '%s\n' '${hostkey_pub}' >/etc/ssh/ssh_host_ed25519_key.pub
chmod 0600 /etc/ssh/ssh_host_ed25519_key
chmod 0644 /etc/ssh/ssh_host_ed25519_key.pub
install -d -m 0755 /etc/ssh/sshd_config.d
cat >/etc/ssh/sshd_config.d/10-raiz.conf <<'EOF'
# Administrado por RAIZ (Integrante C)
PasswordAuthentication no
KbdInteractiveAuthentication no
PermitRootLogin no
EOF

# 3. Nombre del nodo (no depender del DNS inverso del anfitrión)
printf '%s\n' '${nombre}' >/etc/hostname
sed -i '/^127\.0\.1\.1[[:space:]]/d' /etc/hosts
sed -i '1a 127.0.1.1\t${nombre}.${dominio}\t${nombre}' /etc/hosts

# 4. IP fija del plan en la red interna (misma plantilla que el rol red_lab_c)
cat >/etc/network/interfaces.d/raiz-lan <<EOF
# Administrado por RAIZ (Integrante C): red interna del laboratorio
auto $$IFACE
iface $$IFACE inet static
    address ${ip}/${prefijo}
EOF

# 5. Huella para el registro y limpieza de rastros con secretos:
#    el post-instalador deja su copia (con este script embebido) y su log.
ssh-keygen -lf /etc/ssh/ssh_host_ed25519_key.pub
rm -f /root/vboxpostinstall.sh
: >/var/log/vboxpostinstall.log
echo "RAIZ_BOOTSTRAP_OK ${nombre}"
