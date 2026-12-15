# Runbook de Operación y Recuperación · Sede Coatepec (Integrante B)

## 1. Inventario de nodos y servicios

| Nodo | Rol | IP en `raiz-lan` (`/16`) | Puerto SSH (NAT) | Recursos | Servicios principales |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `ben-coa-nas01` | Almacenamiento y respaldos | `10.10.17.11/16` | `2212` | 2 vCPU, 2 GB RAM, 3 discos RAID | RAID 5 (`mdadm`), XFS con cuotas, ACLs, Samba, NFSv4, PostgreSQL, `systemd` timer |
| `ben-coa-mail01` | Correo corporativo | `10.10.17.10/16` | `2213` | 2 vCPU, 2 GB RAM | Postfix 3.10, Dovecot 2.4, OpenDKIM (`raiz2026`) |

* **Usuario administrativo:** `orison` (`NOPASSWD:ALL`), autenticado con `.secrets/ssh/raiz_nube_ed25519`.
* **Secretos locales (fuera de Git):** `.secrets/coatepec.yml`.
* **Evidencias:** `docs/evidencias/coatepec/README.md` (`01` a `06`).

---

## 2. Requisitos previos en el host anfitrión

Si KVM bloquea la virtualización de VirtualBox (`VT-x`), descargar los módulos temporalmente:

```bash
sudo modprobe -r kvm_intel kvm
```

Los secretos locales se generan de forma idempotente con `make secrets` (invocado automáticamente por `make coatepec-up`).

---

## 3. Procedimiento 1: Reconstrucción total desde cero (Desastre completo)

Utilizar cuando ambas VMs se corrompen o se requiere demostrar un despliegue limpio.

1. Destruir VMs, discos virtuales e inventario dinámico previos:
```bash
cd ~/raiz-e01
make coatepec-destroy
```
2. Aprovisionar y configurar ambos nodos de forma desatendida:
```bash
make coatepec-up
```
   *Verificación:* `PLAY RECAP` con `failed=0` y `unreachable=0` en `ben-coa-nas01` y `ben-coa-mail01`. Una segunda ejecución consecutiva debe cerrar con `changed=0`.
3. Sincronizar nueva clave pública DKIM en BIND9 (Xalapa):
   Al recrear `ben-coa-mail01`, OpenDKIM genera un nuevo par de llaves en `/etc/opendkim/keys/litoralcafe.mx/raiz2026.txt`. Re-ejecutar el rol DNS de Xalapa (o `site.yml` completo) para actualizar automáticamente el registro `raiz2026._domainkey` en `hq-xal-idp01`.

---

## 4. Procedimiento 2: Recuperación de disco degradado en RAID 5 (`ben-coa-nas01`)

Si Zabbix o `cat /proc/mdstat` reportan estado degradado (ejemplo `[3/2] [UU_]`):

1. Identificar el dispositivo fallido:
```bash
ssh -i .secrets/ssh/raiz_nube_ed25519 -p 2212 orison@127.0.0.1 "sudo mdadm --detail /dev/md0"
```
2. Retirar el disco dañado y agregar el reemplazo (ejemplo `/dev/sdd`):
```bash
sudo mdadm --manage /dev/md0 --fail /dev/sdd --remove /dev/sdd
sudo mdadm --manage /dev/md0 --add /dev/sdd
```
3. Supervisar la reconstrucción hasta recuperar `[3/3] [UUU]`:
```bash
watch -n 2 cat /proc/mdstat
```

---

## 5. Procedimiento 3: Restauración y verificación de respaldo PostgreSQL

1. Verificar permisos de llave SSH y configuración activa en `ben-coa-nas01`:
```bash
ls -la /etc/raiz/backup_ed25519
grep -E "REMOTE_BACKUP_ENABLED|REMOTE_BACKUP_HOST" /etc/raiz/nas-backup.env
```
   *Criterio:* Permisos `0600` (`root:root`) y `REMOTE_BACKUP_ENABLED="true"`.
2. Ejecutar sincronización y prueba de restauración bajo demanda:
```bash
sudo systemctl start raiz-nas-backup.service
sudo journalctl -u raiz-nas-backup.service -n 30 --no-pager
```
   *Criterio:* El script `/usr/local/sbin/nas_sync_respaldos.sh` garantiza el rol `raiz_app` (`NOLOGIN`), restaura el `.sql.gz` más reciente en base temporal con `psql -v ON_ERROR_STOP=1`, valida la tabla `lotes` y registra `SYNC_COMPLETADO: <timestamp UTC>`.

---

## 6. Procedimiento 4: Diagnóstico de correo y prueba E2E (`ben-coa-mail01`)

1. Verificar servicios y puertos (`25`, `587`, `143`, `993`, `8891`):
```bash
ssh -i .secrets/ssh/raiz_nube_ed25519 -p 2213 orison@127.0.0.1 \
  "sudo systemctl is-active postfix dovecot opendkim && sudo ss -tlnp | grep -E ':(25|587|143|993|8891)\b'"
```
2. Ejecutar prueba extremo a extremo sin exponer contraseñas en el historial:
```bash
python3 - <<'PY_E2E' | ssh -i .secrets/ssh/raiz_nube_ed25519 -p 2213 orison@127.0.0.1 "sudo bash -s"
import shlex, yaml
pw = yaml.safe_load(open(".secrets/coatepec.yml"))["mail_user_passwords"]
print(f"export MAIL_TEST_FROM_PASS={shlex.quote(pw['imendoza'])}")
print(f"export MAIL_TEST_TO_PASS={shlex.quote(pw['rsolis'])}")
print("/usr/local/sbin/mail_validar_e2e.sh imendoza rsolis")
PY_E2E
```
   *Criterio:* `MAIL_E2E_OK: envio_587=OK entrega_maildir=OK dkim_raiz2026=OK imaps_993=OK`.

---

## 7. Apagado seguro y devolución de recursos al host

```bash
cd ~/raiz-e01
make coatepec-down && sleep 15 && sudo modprobe kvm_intel
```
