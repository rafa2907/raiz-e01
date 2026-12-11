# Runbook de recuperación — BEN-COA (Almacenamiento NAS y Correo)

Regla: nada se corrige a mano en los servidores. Se diagnostica y se reconstruye con Ansible desde `configuracion/site.yml`.

| Componente | Cómo se detecta | Diagnóstico (causa raíz) | Reconstrucción | RTO objetivo |
|---|---|---|---|---|
| RAID 5 (`/dev/md0`) | Degradación `[UU_]` en `/proc/mdstat` o alerta Zabbix | `cat /proc/mdstat` · `sudo mdadm --detail /dev/md0` | Reemplazar disco y ejecutar `sudo mdadm /dev/md0 --add /dev/vdX` | 5 min (reconstrucción en caliente verificada) |
| Samba / NFSv4 | Falla montaje `:445` o `:2049` | `systemctl status smbd nfs-kernel-server` · `sudo exportfs -v` · `testparm -s` | `ansible-playbook -i <inv> configuracion/site.yml --tags almacenamiento` | 5 min |
| Postfix / Dovecot / OpenDKIM | Falla `:587`, `:993` o firma DKIM | `journalctl -u postfix -u dovecot -u opendkim -n 50` · `sudo postqueue -p` | `ansible-playbook -i <inv> configuracion/site.yml --tags correo` | 5 min |
| Respaldos PostgreSQL | Error en `raiz-nas-backup.service` | `systemctl status raiz-nas-backup.timer` · `journalctl -u raiz-nas-backup.service` | `sudo /usr/local/sbin/nas_sync_respaldos.sh --restore-test` | 10 min |
| VM completa | Host sin respuesta | En el anfitrión: `virsh list --all` | Aprovisionar VM Debian 13 limpia y correr `site.yml --tags coatepec` | 20 min |

## Qué se pierde y qué no al reconstruir

| Dato | ¿Se recupera del código? |
|---|---|
| Estructura RAID/XFS, cuotas, permisos/ACLs, recursos Samba/NFS, Postfix, Dovecot y tablas OpenDKIM | Sí, 100% idempotente con Ansible (`changed=0`). |
| Archivos en `/srv/nas` y buzones `Maildir` | No: dependen de la redundancia RAID 5 y de la copia externa (Azure Blob / WireGuard con Integrante D). |
| Llave privada DKIM `raiz2026` | Si se regenera, se debe actualizar el registro TXT en BIND9 (Integrante A). |

## Operaciones frecuentes (TI)

| Operación | Dónde | Comando |
|---|---|---|
| Validar idempotencia NAS | Nodo de control | `ANSIBLE_CONFIG=configuracion/ansible.cfg ansible-playbook -i .secrets/coatepec_hosts.ini configuracion/site.yml --tags almacenamiento -K` |
| Validar idempotencia Correo | Nodo de control | `ANSIBLE_CONFIG=configuracion/ansible.cfg ansible-playbook -i .secrets/coatepec_hosts.ini configuracion/site.yml --tags correo -K` |
| Prueba E2E de correo + DKIM | `ben-coa-mail01` | `sudo env MAIL_TEST_FROM_PASS=... MAIL_TEST_TO_PASS=... /usr/local/sbin/mail_validar_e2e.sh imendoza rsolis` |
| Revisar cuotas XFS | `ben-coa-nas01` | `sudo xfs_quota -x -c 'report -gh' /srv/nas` |
| Verificar cola de Postfix | `ben-coa-mail01` | `sudo postqueue -p` |
