# BEN-COA · ficha técnica e01

Estado verificado el 29 de noviembre de 2026, hora de Ciudad de México. Consulta el [runbook de recuperación](runbook-coatepec.md) y la [matriz de aceptación](matriz-coatepec.md).

| Elemento | Valor comprobado |
|---|---|
| Hipervisor | QEMU/KVM (`libvirt`), red de laboratorio `default` (`192.168.122.0/24`) y direccionamiento objetivo `10.10.17.0/24`. |
| Nodo NAS | `ben-coa-nas01.int.litoralcafe.mx`, Debian 13 "trixie", IP objetivo `10.10.17.11` (lab `192.168.122.32`). |
| Nodo Correo | `ben-coa-mail01.int.litoralcafe.mx`, Debian 13 "trixie", IP objetivo `10.10.17.10` (lab `192.168.122.141`). |
| Almacenamiento | RAID 5 por software (`mdadm` `/dev/md0` sobre `vdb`, `vdc`, `vdd`, estado `[3/3] [UUU]`), XFS en `/srv/nas` con `usrquota,grpquota`. |
| Servicios NAS | Samba (`>= SMB 2.1`, dialecto `3.1.1` verificado desde Windows Server Core), NFSv4 (`vers=4.2` verificado desde Linux). |
| Permisos y cuotas | `2770` + ACLs POSIX (`planta-*` escritura, `calidad-exportacion` solo lectura); cuotas XFS activas por grupo. |
| Respaldos | `raiz-nas-backup.timer` + `/usr/local/sbin/nas_sync_respaldos.sh` (`--restore-test` sobre PostgreSQL); carpeta `/srv/nas/respaldos/identidad` (`2770`, `svc-respaldos:ti`). |
| Correo (MTA/MDA) | Postfix 3.10 (SMTP 25 relay Zabbix + Submission 587 STARTTLS/SASL) + Dovecot 2.4 (`Maildir`, IMAPS 993). |
| Autenticación correo | OpenDKIM RSA-2048 selector `raiz2026` (`inet:127.0.0.1:8891`); bloque DNS (`MX`, `A`, `SPF`, `DMARC`, `DKIM`) en `/etc/raiz/dns-correo-litoralcafe.mx.zone`. |
| Alineación HQ-XAL | UIDs `10001`–`10007` (`rsolis`, `imendoza`, `preyes`, `turibe`, `uprueba`, `lcampos`, `tmp-jlopez`) + `monitoreo` (`10020`); variables LDAPS preparadas (`svc-nas`, `svc-correo`). |

## Flujo lógico

- **Clientes Windows** → SMB 3.1.1 (`:445`) → `ben-coa-nas01` (`10.10.17.11`) → RAID 5 `/dev/md0` + XFS
- **Clientes Linux** → NFSv4 (`:2049`) → `ben-coa-nas01` (`10.10.17.11`)
- **Usuarios `litoralcafe.mx`** → STARTTLS (`:587`) / IMAPS (`:993`) → `ben-coa-mail01` (`10.10.17.10`) → Milter OpenDKIM (`:8891`, `raiz2026`)
- **Zabbix (`hq-xal-mon01`)** → Relay SMTP (`:25`) → `ben-coa-mail01` (`10.10.17.10`)
