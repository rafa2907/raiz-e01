# Runbook de recuperación — Xalapa

El simulacro oficial concede 15 min para detectar y recuperar el componente que elija el auditor. En el Acer, verifica el alcance con `make estado SEDE=xalapa`. Usa `./aprovisionamiento/lab/xalapa-vm.sh ssh` para ejecutar las consultas de diagnóstico en el invitado. Aplica correcciones desde el código del repositorio.

| Componente | Detección y diagnóstico en la VM | Recuperación desde el Acer | Objetivo |
|---|---|---|---|
| DNS | `systemctl status named`, `sudo named-checkconf -z`, `dig @10.10.1.11 hq-xal-ldap01.int.litoralcafe.mx A` | `make xalapa SEDE=xalapa`; el ensayo controlado usa `make recuperar SEDE=xalapa COMPONENTE=dns`. | 3 min |
| LDAP | `systemctl status slapd`, `sudo ldapsearch -Q -Y EXTERNAL -H ldapi:/// -b cn=config -s base dn`; verificar TLS, bind de servicio y grupos con el objetivo `validar`. | `make xalapa SEDE=xalapa`; para el ensayo usa `make recuperar SEDE=xalapa COMPONENTE=ldap`. | 5 min |
| Keycloak | `sudo docker compose -f /opt/raiz/identidad/compose.yml ps`; consulta descubrimiento HTTPS y `docker logs --tail 80 raiz-identidad-keycloak-1` si el acceso está autorizado. | `make recuperar SEDE=xalapa COMPONENTE=keycloak` elimina y recrea el contenedor conservando PostgreSQL. Finaliza con `make validar SEDE=xalapa`. | 10 min |
| PostgreSQL | Compose muestra estado; compara `pg_isready` con el resultado del descubrimiento HTTPS. | `make recuperar SEDE=xalapa COMPONENTE=db` recrea el contenedor conservando el volumen. Si se pierde el volumen, restaura un dump cifrado sobre una base de prueba y valida antes de una migración. | Por acordar |
| VM | `make estado SEDE=xalapa`, `VBoxManage list runningvms`, SSH con huella fija. Revisa VT-x y los registros de la VM del manifiesto. | Con una copia protegida de los datos cuando apliquen, `make destruir SEDE=xalapa CONFIRMAR_BORRADO_VM=SI`, `make crear SEDE=xalapa` y `make validar SEDE=xalapa`. La destrucción requiere autorización. | 25 min de objetivo. Observado 406.8 s en VirtualBox |
| Certificados | `sudo journalctl -u slapd -u named -n 30`; `openssl s_client -connect 10.10.1.11:636 -servername hq-xal-ldap01.int.litoralcafe.mx -verify_hostname hq-xal-ldap01.int.litoralcafe.mx -verify_return_error </dev/null`. | `make xalapa SEDE=xalapa` vuelve a aplicar PKI y servicios. Verifica la CA y SAN después de la emisión. Una rotación de CA exige actualizar clientes. | Por medir |
| Red entre sedes | Revisa IP, puerta de enlace, ruta de retorno y reglas para DNS TCP/UDP 53, LDAPS 636 y HTTPS 443. | Coordina con C el enrutamiento y con D el túnel de nube. Para aislamiento de causa, repite primero las pruebas de Xalapa. | Depende del equipo |

El cronómetro del objetivo `recuperar` empieza tras confirmar el fallo de la sonda y termina cuando la sonda vuelve a responder. La validación funcional posterior es una comprobación separada. El reinicio de BIND y LDAP conserva sus datos. Reconstruir el contenedor de Keycloak o PostgreSQL conserva el volumen. Reconstruir una VM recrea la configuración declarada, pero requiere restaurar datos para recuperar LDAP modificado y enrolamientos TOTP.

## Operaciones de TI

- **Cambio de contraseña** dentro de la VM: `ldappasswd -H ldapi:/// -D cn=admin,dc=litoralcafe,dc=mx -W -S uid=<uid>,ou=<sede>,ou=personas,dc=litoralcafe,dc=mx`. Pausa capturas al introducir credenciales.
- **Alta, cambio o baja** en [directorio.yml](../inventario/group_vars/all/directorio.yml). Aplica `make xalapa SEDE=xalapa`. Tras la baja, cierra sesiones del usuario en la consola del realm con una cuenta TI.
- **Bloqueo por intentos** consulta `pwdAccountLockedTime`. Si TI autoriza liberarlo, elimina ese atributo de la entrada con `ldapmodify` por LDAPI y autenticación administrativa.
- **Segundo factor perdido** en la consola `https://sso.litoralcafe.mx/admin/litoralcafe/console`, verifica la identidad y retira la credencial OTP a través de TI. Confirma el enrolamiento en un acceso nuevo.
- **Respaldo** cifra `slapcat`, `pg_dump -Fc`, la CA, Vault e inventarios antes de enviar a un destino protegido. Un volcado de Keycloak puede contener datos de autenticación. Para restaurar, prepara el esquema LDAP con código, importa las entradas y valida LDAPS, OIDC y TOTP con un usuario autorizado.

## Ensayos

Consulta [los resultados de diciembre](estado-xalapa.md) y la [matriz](matriz-xalapa.md). El ensayo del 28 de noviembre midió 16 s hasta el descubrimiento HTTPS y 23 s hasta completar un acceso con TOTP tras reiniciar Keycloak en un clon de laboratorio. También se restauró un dump de PostgreSQL en una base separada y se verificaron el realm, la federación, los clientes, grupos y una credencial OTP de prueba. Se verificó la integridad de un respaldo LDAP de 34 entradas. El ensayo histórico cubre reinicio y restauración aislada de datos, con tiempos de reconstrucción de VM y restauración integral aún por medir. [Evidencias históricas](evidencias/xalapa/README.md).


### Mediciones del 11 de diciembre de 2026

| Escenario | Tiempo de sonda o verificación |
|---|---:|
| Reinicio BIND9 | 0.4 s |
| Reinicio OpenLDAP | 0.4 s |
| Recreación Keycloak | 17.2 s |
| Recreación PostgreSQL | 0.6 s |
| Restauración PostgreSQL en base temporal | 1.6 s |
| Restauración LDAP en directorio separado | 0.2 s |

Se midieron en el mismo invitado de pruebas con QEMU/KVM. El tiempo de restauración incluye las consultas de aceptación de una copia pequeña. El [registro](evidencias/xalapa/ciclo-2026-12-11.md) documenta el método y la validación posterior. La restauración conjunta desde NAS o nube permanece pendiente. En la continuación con VirtualBox, la reconstrucción de Xalapa desde la limpieza hasta validación completa tomó **406.8 s**. La limpieza inicial tomó 5.6 s y la creación de VM nueva y sus servicios 401.2 s. Se reconstruyó desde código con caché Debian y sin importar datos anteriores. Consulta los [UUID y recaps](evidencias/xalapa/ciclo-2026-12-11.md#continuación-en-virtualbox).
