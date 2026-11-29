# Almacenamiento RAID 5, NAS y Respaldos (Integrante B — BEN-COA)

Rol de Ansible idempotente para configurar el nodo `ben-coa-nas01.int.litoralcafe.mx` (`10.10.17.11`) sobre Debian 13 "trixie".

## Alcance implementado
- **RAID 5 por software (`mdadm`):** Arreglo `/dev/md0` sobre 3 discos virtuales (`/dev/vdb`, `/dev/vdc`, `/dev/vdd`), persistido en `/etc/mdadm/mdadm.conf` e `initramfs`, formateado en XFS y montado por UUID en `/srv/nas` con `uquota,gquota`.
- **Control de acceso y cuotas por área:** Grupos oficiales (`ti`, `calidad-exportacion`, `planta-coatepec`, `planta-huatusco`, `planta-cordoba`, `respaldos`), ACLs POSIX de solo lectura heredables para `calidad-exportacion` en `/srv/nas/evidencias/*` y cuotas XFS por grupo (`1G/1.5G` por planta; `2G/2.5G` para `ti` y `respaldos`).
- **Recursos compartidos multiplataforma:** Samba con protocolo mínimo `SMB2_10` (compatible con Windows Server 2025 y clientes Linux) y NFSv4 para clientes Linux del laboratorio.
- **Respaldos automatizados y restauración:** Servicio y temporizador `systemd` (`raiz-nas-backup.timer`) ejecutando `/usr/local/sbin/nas_sync_respaldos.sh` para recolectar `trazabilidad_*.sql.gz` + `.sha256` desde `10.10.240.1` vía WireGuard, verificar integridad SHA-256, replicar hacia Azure Blob (`respaldos-trazabilidad` con `rclone`) y validar restauración real en PostgreSQL (`--restore-test`).

## Secretos externos requeridos
Las contraseñas Samba y credenciales opcionales de nube se leen desde `.secrets/coatepec.yml` (excluido por `.gitignore`). Nunca almacenar secretos en `defaults/main.yml`.

## Ejecución y validación local
```bash
ANSIBLE_CONFIG=configuracion/ansible.cfg \
ANSIBLE_ROLES_PATH=configuracion \
  ansible-playbook -i .secrets/coatepec_hosts.ini configuracion/almacenamiento/local_test.yml -K
```

## Pruebas operativas en el nodo
```bash
cat /proc/mdstat
sudo xfs_quota -x -c 'report -g -b -h' /srv/nas
sudo /usr/local/sbin/nas_sync_respaldos.sh --local-sample
sudo /usr/local/sbin/nas_sync_respaldos.sh --restore-test
systemctl list-timers raiz-nas-backup.timer
```
