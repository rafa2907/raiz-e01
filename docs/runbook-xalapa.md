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

## Monitoreo y correo

- `make xalapa-up` y `make xalapa-destroy CONFIRMAR_BORRADO_VM=SI` delegan al mismo controlador que `make crear SEDE=xalapa` y `make destruir SEDE=xalapa`. Para un punto de entrada común, se propone que el equipo haga delegar `up` y `destroy` a estos objetivos según el alcance solicitado. En `main`, hoy delegan exclusivamente a Azure. La destrucción de Xalapa conserva la confirmación y el control por UUID.
- `XALAPA_VARS_FILE=/ruta/privada/ajustes.yml make xalapa-up` aplica variables propias en Ansible. Si contiene secretos, usa un archivo cifrado con el mismo Vault del inventario de Xalapa. Reutiliza el archivo al validar y en la segunda pasada.
- Si se va a compartir `raiz-lan`, proporciona en `XALAPA_PARES_VBOX` los UUID de las VMs RAÍZ autorizadas, separados por espacios. El controlador exige también que sus nombres sean nodos previstos del proyecto. Para la prueba aislada, deja la variable vacía.
- El agente escucha en `10.10.1.11:10050`, acepta pasivas de `xal_zabbix_server` y contacta `10.10.1.12:10051` para activas. La NIC NAT queda fuera de la escucha. La unidad `raiz-xal-zabbix-firewall` instala una tabla propia de nftables que descarta entrada a `10.10.1.11:10050/TCP` de cualquier origen distinto del servidor declarado. La tabla no modifica las reglas de Docker. El controlador no abre puertos de Zabbix al anfitrión.
- C debe agregar `{name: hq-xal-idp01, ip: 10.10.1.11, port: 10050, os_type: linux, group: RAIZ-Xalapa}` a `zabbix_monitored_hosts` de su despliegue y ejecutar su mecanismo de registro contra `hq-xal-mon01` con credenciales custodiadas. El alta existente por API no enlaza plantillas y requiere verificar el resultado JSON-RPC. C debe asociar la plantilla Linux acorde a los chequeos activos o pasivos y comprobar el estado y los últimos datos. El alta y estado verde dependen del servidor.
- El DNS mantiene A de `mail.litoralcafe.mx` y A/PTR interno de `ben-coa-mail01`. `dns_correo_zona_apex: true` activa MX, SPF y DMARC en la vista interna de `litoralcafe.mx`. Una zona autoritativa interna oculta los nombres públicos de ese dominio que no se declaren. Úsala en el laboratorio aislado o tras inventariar y reflejar los nombres públicos necesarios. `dns_correo_publicos_adicionales` permite definir los registros A que deban conservarse. Las zonas específicas de SSO y correo y los dominios externos `sslip.io` siguen resolviendo aparte.
- Publica el TXT público mediante el objetivo descrito abajo. Mantén el selector y los datos de MX/SPF/DMARC coordinados con B si su contrato cambia.

## Publicar el DKIM generado por Coatepec

La rama `feat/coatepec-vbox` (`067b00e`) usa `opendkim-genkey` y deja el TXT público en `/etc/opendkim/keys/litoralcafe.mx/raiz2026.txt`. El bloque de exportación de B en `/etc/raiz/dns-correo-litoralcafe.mx.zone` es una salida derivada. Xalapa lee el TXT público original mediante el inventario autorizado de B y sudo del invitado para atravesar el directorio protegido. Verifica la clave pública RSA, compara el propietario con el selector y valida que el `p=` servido coincide exactamente. Tras una rotación que B haya completado, ejecuta de nuevo el mismo objetivo. La publicación queda en el invitado y DNS base la conserva en ejecuciones posteriores. Para retirar el apex de forma explícita, aplica el rol DNS con `dns_correo_zona_apex: false`.

Configura `dns_correo_confirmar_horizonte: true` en el archivo privado de variables. Revisa los nombres que deben existir dentro de `litoralcafe.mx` y agrega sus A reales como nombres relativos en `dns_correo_publicos_adicionales` cuando corresponda. El dominio de Keycloak conserva su zona específica. Active Directory usa stubs para `cor.int.litoralcafe.mx` y el nombre previo `ad.litoralcafe.mx` hacia Córdoba. Se usan stubs porque un reenvío condicional bajo el apex autoritativo puede devolver NXDOMAIN antes de consultar al servidor de C. Los dominios de Azure generados bajo `sslip.io` quedan fuera de la autoridad del apex. Una vez confirmado el inventario, ejecuta:

```bash
XALAPA_VARS_FILE=/ruta/privada/ajustes.yml \
RAIZ_INVENTARIO=.secrets/coatepec_vbox_hosts.ini \
make xalapa-dns-correo SEDE=xalapa
```

La integración necesita DNS base y Coatepec ya configurado. En el inventario visible `mail_ldap_enabled` es falso. Si B habilita LDAPS, Xalapa debe completar identidad antes de configurar correo. La validación SMTP y los registros consultados por OpenDKIM se comprueban al final, cuando B tenga su VM disponible y use Xalapa como DNS.

## Contrato de orquestación integral

`make up` reserva el alcance para todo RAÍZ. La ejecución debe ser secuencial cuando una fase consume salidas de otra. El inventario unificado de ejecución combina la fuente `RAIZ_INVENTARIO` con el fragmento privado generado por Xalapa. La fuente del equipo aporta correo, NAS, Windows, Huatusco, monitoreo y nube con sus credenciales, huellas y transportes autorizados. El fragmento de Xalapa aporta `hq-xal-idp01`, su SSH local con huella fija, prefijo, CA y Vault. No declares el host de Xalapa por segunda vez en `RAIZ_INVENTARIO`. Ansible mantiene `--limit hq-xal-idp01` para los plays de A y alcanza el host de correo solo por delegación. El equipo debe preparar los SSH/WinRM y el escalamiento de cada invitado antes de aplicar configuración. La automatización de A usa el escalamiento no interactivo provisionado por cloud-init y no requiere `-K`.

| Orden | Fase | Contrato |
|---|---|---|
| 1 | Preflight | Comprobar recursos, identidad de las VMs autorizadas, medios, accesos y autorización de Azure. Comprobar que el orquestador dispone de todas las fases y de las rutas acordadas. |
| 2 | Aprovisionar | Ejecutar `make vm SEDE=xalapa` para A. Crear o reutilizar los recursos de Coatepec, Córdoba, Huatusco, monitoreo y Azure mediante los adaptadores de sus responsables. Materializar un inventario común de destinos reales. Si el equipo necesita el fragmento privado de A antes de configurar, ejecutar `make secretos SEDE=xalapa` después de arrancar su VM. Obtener los orígenes HTTPS de Portal y Tienda de las salidas de D para configurar OIDC. |
| 3 | Infraestructura de identidad | Con `RAIZ_INVENTARIO` y `XALAPA_VARS_FILE` disponibles, ejecutar `make xalapa SEDE=xalapa`. Aporta DNS, LDAP, Keycloak, clientes OIDC y Agent 2. Preparar confianza de CA y custodia de secretos para los consumidores. |
| 4 | Coatepec | Configurar almacenamiento y correo con el contrato de B. Esperar a que OpenDKIM haya generado su TXT público. |
| 5 | Publicar DKIM | Ejecutar `make xalapa-dns-correo SEDE=xalapa` con el mismo inventario y la vista privada confirmada. Una aplicación posterior de DNS base conserva el registro publicado. |
| 6 | Servicios y enlaces | Configurar Windows/AD y Huatusco. Conectar la red de laboratorio al túnel de D con las rutas y retornos acordados. Configurar Portal y Tienda con OIDC, callbacks definitivos y CA. Activar el Zabbix de C con SMTP de B, registrar los hosts de A, B, C y D y asociar las plantillas. |
| 7 | Aceptación | Ejecutar `make validar SEDE=xalapa` y las validaciones de las otras sedes. Verificar consultas DNS desde los consumidores, DKIM por SMTP, SSO/MFA y recepción de métricas. La práctica integral empieza con esa aceptación. |

Para `make destroy`, comprobar autorización y propiedad de los recursos de toda la ejecución antes de empezar. Quitar consumidores y recursos de nube, monitoreo y nodos de C, y Coatepec mediante los mecanismos de sus responsables. Xalapa se retira al final con `make xalapa-destroy CONFIRMAR_BORRADO_VM=SI`, que valida los UUID propios. Mantener un inventario de recursos reutilizados y excluirlos de la destrucción.

En `main` (`3a683399d9929f89d4f24180ad72ba2874902029`), `up` y `destroy` todavía delegan solo a Azure. El playbook `configuracion/site.yml` aún inicia con Nube y espera que Xalapa se configure aparte. La rama `feat/integracion-equipo` (`c5da9a9`) tiene el mismo punto de entrada para Azure. El aprovisionador de C prepara VMs y monta ISO, con NIC NAT, pero aún requiere el arranque, la conexión a `raiz-lan` y el transporte automatizado de Windows y Huatusco. Los comandos integrales dependen de que el equipo conecte estas fases en una revisión común. Por ahora `make up` de esas referencias no levanta todo RAÍZ.
