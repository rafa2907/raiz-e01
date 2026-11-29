# Runbook de recuperación — HQ-XAL (DNS, directorio, identidad)

Regla: nada se corrige a mano en el servidor. Se diagnostica, y se reconstruye con el código.
Los comandos de diagnóstico se ejecutan **dentro de `hq-xal-idp01`** (`ssh -p 2211 ansible@127.0.0.1`), salvo los `make`, que van en el **nodo de control**, en la raíz del repositorio.
Para invocaciones directas de Ansible con secretos, agrega
`--vault-password-file .vault_pass` o la ruta elegida.

| Componente | Cómo se detecta | Diagnóstico (causa raíz) | Reconstrucción | RTO objetivo |
|---|---|---|---|---|
| DNS (BIND9) | Alerta de monitoreo en 53/udp; `make validar` falla en "DNS" | `systemctl status named` · `journalctl -u named -n 50` · `named-checkconf -z` | `ansible-playbook configuracion/xalapa.yml --tags dns` | 3 min (por medir) |
| Directorio (slapd) | Alerta en 636/tcp; nadie puede iniciar sesión | `systemctl status slapd` · `journalctl -u slapd -n 50` · `sudo ldapsearch -Q -Y EXTERNAL -H ldapi:/// -b cn=config dn` | `ansible-playbook configuracion/xalapa.yml --tags directorio` | 5 min (por medir) |
| Contenedor de Keycloak o su base | Alerta en 443/tcp; `make validar` falla en "OIDC" | `sudo docker ps -a` · `sudo docker logs --tail 80 raiz-identidad-keycloak-1` · `sudo docker logs --tail 40 raiz-identidad-db-1` | Ensayo aislado descrito abajo | 10 min para caída de Keycloak (observado: 23 s) |
| VM completa | Host sin respuesta en el monitoreo | En el anfitrión: `./aprovisionamiento/lab/xalapa-vm.sh estado` | Verificar UUID y preparar un clon sustituto aislado | 25 min (por medir) |

## Qué se pierde y qué no al reconstruir

| Dato | ¿Se recupera del código? |
|---|---|
| Zonas DNS, OUs, grupos, membresías, clientes OIDC, flujos MFA | Sí, mediante importación inicial y posconfiguración. |
| Contraseñas cambiadas por los usuarios | No: vuelven a la inicial. Mitigación pendiente con el Integrante B: respaldo de `slapcat` hacia el NAS. |
| Enrolamiento OTP de administradores | No: se enrola de nuevo en el primer inicio de sesión. Mitigación pendiente: respaldo de la base de Keycloak hacia el NAS. |

## Operaciones frecuentes (TI)

| Operación | Dónde | Comando |
|---|---|---|
| Restablecer contraseña | `hq-xal-idp01` | `ldappasswd -H ldapi:/// -D cn=admin,dc=litoralcafe,dc=mx -W -S uid=<uid>,ou=<sede>,ou=personas,dc=litoralcafe,dc=mx` |
| Liberar bloqueo por intentos | `hq-xal-idp01` | `ldapmodify -H ldapi:/// -D cn=admin,dc=litoralcafe,dc=mx -W` con `changetype: modify` / `delete: pwdAccountLockedTime` |
| Ver quién pertenece a un grupo | `hq-xal-idp01` | `ldapsearch -H ldapi:/// -D cn=admin,dc=litoralcafe,dc=mx -W -b ou=grupos,dc=litoralcafe,dc=mx cn=<grupo> member` |
| Cerrar sesiones tras una baja | Consola `https://sso.litoralcafe.mx/admin/litoralcafe/console` (cuenta del grupo `ti`, con OTP) | Usuarios → persona → Sesiones → Cerrar todas |
| Quitar OTP perdido | Misma consola | Usuarios → persona → Credenciales → eliminar OTP |

## Si `make crear` falla

1. Lee la última tarea `fatal:`; su nombre indica el rol (`DNS |`, `LDAP |`, `IdP |`, `PKI |`).
2. Repite solo ese rol con detalle: `ansible-playbook configuracion/xalapa.yml --tags <rol> -vv`.
3. Sin conexión SSH: `./aprovisionamiento/lab/xalapa-vm.sh estado` y `ssh -p 2211 ansible@127.0.0.1 true`.
4. Keycloak no responde tras 6–7 min: `sudo docker logs --tail 120 raiz-identidad-keycloak-1` (errores de importación del realm aparecen ahí).

## Ensayo cronometrado en una instancia desechable

El 28 de noviembre se generó una copia completa desde el IdP, tras apagarlo ordenadamente, y se volvió a iniciar el IdP principal al registrarse la copia. La copia se preparó con un hostname, machine-id y llave de host propios. Datos para repetir el ensayo en el Acer:

```bash
export XAL_VM=hq-xal-rec01 XAL_BASE=hq-xal-idp01
export XAL_SSH_PORT=3222 RAIZ_INTNET=raiz-rec-e01
export XAL_VM_UUID=a9a8edf1-9223-46b2-a7ff-6239c2cbf45c
./aprovisionamiento/lab/xalapa-vm.sh verificar-aislada
ssh -o BatchMode=yes -o ConnectTimeout=5 -p "$XAL_SSH_PORT" ansible@127.0.0.1
```

Dentro de la copia, el ensayo fue `sudo -n docker compose -f /opt/raiz/identidad/compose.yml stop keycloak` seguido de `start keycloak` con el mismo archivo. El cronómetro se inició al fallar el descubrimiento HTTPS. Un navegador con la CA interna apuntó a la copia mediante un SOCKS por SSH. Desde un perfil nuevo se completó el acceso de `mprueba` con el TOTP previamente enrolado. Después se compararon por API el realm, LDAP de solo lectura, la pertenencia a grupos y los clientes con sus callbacks. También pasó `make validar` usando el puerto 3222.

| Hito medido | Hora local | Desde detección |
|---|---|---|
| Detección, curl rc=7 | 22:11:00 | 0 s |
| Descubrimiento HTTPS responde | 22:11:16 | 16 s |
| Primer acceso administrativo con TOTP | 22:11:23 | 23 s |

El RTO objetivo de este escenario es 10 minutos y el observado fue 23 segundos. En los 15 minutos de defensa caben detección, reinicio y validación con la copia preparada. El clonado previo, la preparación del cliente y el periodo de descarga desde cero quedan fuera de esa medición.

### Reconstrucción desde código y restauración de datos

- **Reinicio probado.** Conserva el volumen de PostgreSQL y el LDAP del invitado. Evidencias [cronómetro y recap](evidencias/xalapa/18-recuperacion-rto.png), [reto TOTP](evidencias/xalapa/12-recuperacion-reto.png) y [acceso](evidencias/xalapa/13-recuperacion-acceso.png).
- **Reconstrucción desde código.** El primer `make crear` construyó un entorno limpio. Para ensayar pérdida total del volumen de una copia se requiere autorización independiente de borrado. En la copia apagada o activa según el objetivo, verifica su UUID, puerto y red. Con la copia activa y la autorización explícita, `make reconstruir-idp CONFIRMAR_BORRADO_IDP=SI` elimina su volumen y vuelve a importar el realm, por lo que se espera un nuevo enrolamiento. La acción queda preparada para la defensa.
- **Restauración de PostgreSQL comprobada.** Se cifró un `pg_dump -Fc` en el nodo de control y se restauró con `pg_restore --no-owner --exit-on-error` desde el flujo descifrado a una base nueva en la copia, `raiz_restore_1795925497`. Las consultas verificaron realm, componente LDAP, clientes, grupos y la fila TOTP de `mprueba`. La instancia activa siguió usando su base existente. [Salida de restauración](evidencias/xalapa/19-restauracion-pg.png).
- **Restauración integral pendiente.** Se verificaron integridad y 34 entradas del respaldo LDAP cifrado. Para recuperar el servicio desde archivos, preparar un LDAP nuevo con el esquema, políticas y overlays del código, importar el respaldo, conectar un Keycloak aislado a la base restaurada y ejecutar las pruebas de LDAPS, OIDC y TOTP. La evidencia del reinicio mide un escenario más corto que la reconstrucción completa.

Los respaldos privados se conservan en `~/Evidencias/raiz-xalapa/2026-11-28_20-03-49/respaldos/`.
