# ADR-B01: Almacenamiento NAS (RAID 5 + XFS + Samba/NFSv4) y Correo Corporativo (Postfix/Dovecot/OpenDKIM) en BEN-COA

- **Estado:** Aceptado
- **Fecha:** 2026-11-29
- **Responsable:** Integrante B (Coatepec)

## Contexto
La sede Coatepec (`BEN-COA`) requiere almacenamiento compartido tolerante a fallos con cuotas y permisos diferenciados por planta para clientes Windows y Linux, respaldo automatizado de trazabilidad e identidad, y servicio de correo corporativo (`litoralcafe.mx`) con autenticación criptográfica y relay interno para alertas de Zabbix.

## Decisión
1. **Almacenamiento (`ben-coa-nas01`):** RAID 5 por software (`mdadm` `/dev/md0` sobre 3 discos) con sistema de archivos XFS (`usrquota,grpquota`), permisos `2770` + ACLs POSIX, Samba con protocolo mínimo SMB 2.1 (negociado en `3.1.1`) y NFSv4 (`vers=4.2`). Respaldos automatizados con `systemd` timer y prueba de restauración PostgreSQL (`--restore-test`).
2. **Correo (`ben-coa-mail01`):** Postfix 3.10 (SMTP `:25` solo para relay autorizado de Zabbix y Submission `:587` con STARTTLS/SASL), Dovecot 2.4 (`Maildir`, IMAPS `:993`) y firma OpenDKIM RSA-2048 (`raiz2026`) con exportación de registros DNS (`MX`, `A`, `SPF`, `DMARC`, `DKIM`) para BIND9 en HQ-XAL.
3. **Automatización e identidad:** Ambos servicios se despliegan de forma idempotente (`changed=0`) mediante roles Ansible en `configuracion/site.yml`, con UIDs alineados 1:1 a `directorio.yml` de HQ-XAL (`10001`–`10007`) y variables LDAPS preparadas (`svc-nas`, `svc-correo`).

## Consecuencias
- **Positivas:** Tolerancia a pérdida de 1 disco verificada en caliente, control granular de escritura/solo lectura en Windows y Linux, trazabilidad de correo firmada con DKIM y reconstrucción completa por código.
- **Compromisos:** La llave privada DKIM y los datos de `/srv/nas` y `Maildir` dependen de respaldo externo (Azure Blob / WireGuard con Integrante D); la autenticación centralizada final queda sujeta a ruta e integración de CA/LDAPS con HQ-XAL.
