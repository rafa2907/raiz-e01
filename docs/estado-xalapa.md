# Estado de Xalapa y dependencias del equipo

## Cierre del 11 de diciembre de 2026

El [registro del ciclo](evidencias/xalapa/ciclo-2026-12-11.md) contiene los dos ensayos del día. En la continuación autorizada se comprobó `/dev/kvm`, se liberó VT-x y se creó Xalapa desde cero con VirtualBox. La repetición del punto de entrada mantuvo los recursos y obtuvo cero cambios. También se comprobó SSO entre el portal y Tienda del Integrante D en un entorno local y MFA TOTP en la VM. Quedan pendientes el portal público y su VPN, así como el ciclo de las demás sedes.

| Responsable | Servicio y ubicación | Bloqueo y causa | Corrección a acordar | Impacto |
|---|---|---|---|---|
| B | Correo y NAS, [Makefile líneas 130–135](https://github.com/rafa2907/raiz-e01/blob/e51835ed0810ad9fd3a154802a322c90deb7829d/Makefile#L130-L135) | `coatepec-up` inicia dominios libvirt preexistentes y requiere `.secrets/coatepec_hosts.ini`. Los inventarios de libvirt `qemu:///system` y `qemu:///session` estaban vacíos y el inventario privado no existía. | Proporcionar aprovisionamiento desde cero, inventario con credenciales protegidas, verificación SSH y UUID de medios RAID antes de aplicar roles. | U3, U4 y U8 pendientes en el ciclo. |
| C | Windows 2025 y Debian, [provisionar_lab.sh líneas 7–8, 25–38 y 48–52](https://github.com/rafa2907/raiz-e01/blob/e51835ed0810ad9fd3a154802a322c90deb7829d/aprovisionamiento/laboratorio/scripts/provisionar_lab.sh#L25-L52) | Busca Windows 2025 por patrón y declara `Windows2022_64` como perfil; monta la ISO sin automatizar el arranque, instalación ni el acceso remoto. La ficha de C identifica Windows 2022 en su prueba. Solo se localizó una ISO de Windows 2022 en el Acer. | Validar ISO/licencia oficial, automatizar instalación Windows 2025 y Debian, agregar WinRM con TLS o SSH y registrar UUID para limpiar. | U6 y U8 pendientes en Córdoba y Huatusco. |
| C | Monitoreo y alertas, [monitoreo/tasks/main.yml líneas 92–96](https://github.com/rafa2907/raiz-e01/blob/e51835ed0810ad9fd3a154802a322c90deb7829d/configuracion/monitoreo/tasks/main.yml#L92-L96) | El alta API requiere token y una instancia de Zabbix alcanzable. Faltan Windows, nube, ruta intersedes y correo verificado. | Generar inventario real, proporcionar token protegido y verificar alta y alerta por SMTP en el entorno del equipo. | U1 y correlación U2 quedan pendientes. |
| D | Azure, portal OIDC y cercado de recursos, [Makefile líneas 56–69](https://github.com/rafa2907/raiz-e01/blob/e51835ed0810ad9fd3a154802a322c90deb7829d/Makefile#L56-L69) y [ejemplo_hosts.ini líneas 1–11](https://github.com/rafa2907/raiz-e01/blob/e51835ed0810ad9fd3a154802a322c90deb7829d/configuracion/inventarios/ejemplo_hosts.ini#L1-L11) | OpenTofu y Azure CLI ausentes, cuenta educativa y créditos sin autorización para este ciclo. El inventario usa una IP documental y deshabilita OIDC. El [registro reciente de D](https://github.com/rafa2907/raiz-e01/blob/8bb7be1/docs/evidencias/destruccion_nube_20261211_070538.log) documenta la destrucción de 12 recursos. La consulta HTTPS a la URL de esa ficha agotó el tiempo. El código del portal y de Tienda sí pasó la prueba de OIDC sobre TLS en el invitado local. | Aislar el estado por ejecución, autorizar cuenta y costo, comprobar ruta privada al IdP, CA y callback exacto. Ejecutar pruebas reales y destruir solo recursos registrados del ciclo. | U2, U4, U5, U7 y U8 integrales pendientes. |
| Equipo | README raíz, sección Xalapa | La sección publicada en main aún describe un clon con huella de plantilla. | Revisar el enlace a la [guía canónica propia](xalapa.md) y el alcance de los comandos al integrar. | Instrucciones iniciales U8 incompletas en la rama integral. |

## Archivo histórico

La sección siguiente corresponde a la ejecución de noviembre. Las instrucciones operativas vigentes están en la [guía de Xalapa](xalapa.md).


**28 de noviembre de 2026, America/Mexico_City.** El código local pasó revisión
de sintaxis. El despliegue se detuvo en el control de VirtualBox. El registro
XML local contiene 11 VM, incluida `original` con tipo Debian13_64, 2048 MiB,
VDI y NAT. `hq-xal-idp01` no figura en ese registro. El estado en vivo, la
configuración SSH de la plantilla y las redes y puertos activos no se pudieron
confirmar desde esta sesión.

| Hito | Último resultado comprobado |
|---|---|
| Inventario | El XML registró 11 VM. `VBoxManage --version` dio 7.2.22r175245. Los listados y la consulta en vivo de `original` agotaron el tiempo. El módulo `vboxdrv` figura cargado y el dispositivo `/dev/vboxdrv` está ausente en la sesión. `ss` no tuvo acceso a netlink. |
| Referencias U5 | `coa-ldap01` y `coa-ws01` aparecen registradas. Sus archivos muestran una segunda NIC en `intnet`. No se encontró una VM registrada como `sso-raiz`. Queda pendiente comparar la configuración de los servicios de U5. |
| Herramientas | Verificado `~/.venvs/raiz-ansible`: Ansible 15.0.0, core 2.22.0, Vault 2.22.0, community.general 14.0.1 y community.crypto 3.5.1. Existe `id_ed25519.pub`; queda pendiente comprobar acceso de la llave al clon. |
| Código | Se conserva `Makefile.txt` y se agregó `Makefile`. Se ajustaron diagnóstico de VM, conservación de Vault, controles destructivos, validación LDAP y TLS, y exclusiones de Git. `make revisar`, `bash -n`, AST de Python y grafo de inventario aprobados. |
| Dos intentos históricos bloqueados | Mismo comando `make crear`, ambos rc=2 antes de crear la VM. No hubo recap de Ansible, servicios, pruebas desde cliente ni medición de idempotencia. IP declarada `10.10.1.11/16`; IP en vivo pendiente. |
| GitHub | La carpeta previa carece de un checkout utilizable. `git ls-remote` y `git clone --no-checkout` al destino autorizado terminaron con rc=128 por DNS de GitHub. Historia, credenciales, permisos, rama, commits y push sin verificar. Gitleaks ausente de PATH. |
| Capturas | `scrot` y `xwd` devolvieron error de acceso a `:1`. Sin VM activa comprobada no hubo consola de la cual extraer captura. Las pruebas sin ejecutar carecen de capturas. |

## Evidencias locales

Raíz de ejecución `/home/pamela/adminServ/raiz-e00/Evidencias/raiz-xalapa/2026-11-28_18-54-02/`.
Se usó esta ruta porque la ruta solicitada en `~/Evidencias` es de solo lectura
desde la sesión. El índice local (ruta histórica `~/adminServ/raiz-e00/Evidencias/raiz-xalapa/2026-11-28_18-54-02/indice-evidencias.md`)
y los archivos enumerados son para uso local y se excluyen de Git.

| ID | Archivo bajo la raíz de ejecución |
|---|---|
| E1 | `logs/01-inventario.log` |
| E2 | `logs/02-preflight.log` |
| E3 | `logs/03-recuperacion-accesos.log` |
| E4a | `logs/04-despliegue-intento-1.log` |
| E4b | `logs/04-despliegue-intento-2.log` |
| E5 | `logs/05-pruebas-locales.log` |
| E6 | `logs/06-verificacion-final.log` |
| E7 | `logs/07-parche-local.log` y `respaldo/xalapa.patch` |

## Siguiente sesión

1. Desde una terminal del Acer con acceso nativo a VirtualBox y red, ejecutar
   `test -c /dev/vboxdrv && VBoxManage list vms && VBoxManage list runningvms`.
   Si el dispositivo falta también allí, diagnosticar en el anfitrión. Cualquier
   cambio con sudo requiere autorización. Confirmar procedencia si aparece el
   destino y comprobar disponibilidad de TCP 2211.
2. Ejecutar `GIT_TERMINAL_PROMPT=0 git ls-remote https://github.com/rafa2907/raiz-e01.git refs/heads/main refs/heads/feat/xalapa-identidad`.
   Si la resolución funciona y Git pide autenticación, usar el mecanismo Git
   autorizado en la terminal. Clonar en otra carpeta, inspeccionar la historia
   y comparar el material de Xalapa antes de aplicar `respaldo/xalapa.patch` con `git apply --check`. El parche cubre los cambios de esta sesión sobre el código local previo. Continuar sobre la
   rama existente si está disponible.
3. Activar `source "$HOME/.venvs/raiz-ansible/bin/activate"`. Confirmar que la
   plantilla ya permite SSH o preparar una copia y seleccionar `XAL_BASE`.
   Ejecutar `make crear` dos veces con el mismo entorno. Guardar los recaps,
   red y capturas en la ruta autorizada de evidencias.
4. Completar la [matriz](matriz-xalapa.md), la [integración](integracion-oidc.md)
   y el [ensayo aislado](runbook-xalapa.md). Escanear el historial y los commits
   con Gitleaks antes de publicar. Verificar la referencia con `git ls-remote`.

## Reanudación del 28 de noviembre, 19:04–19:08

Evidencias locales en `~/adminServ/raiz-e00/Evidencias/raiz-xalapa/2026-11-28_19-04-51/`.
La ruta solicitada bajo `~/Evidencias` siguió montada en solo lectura.

| ID | Archivo | Resultado |
|---|---|---|
| R1 | `logs/01-acceso.log` | Dispositivo ausente, tres comandos de VirtualBox agotaron el tiempo, DNS falló antes de autenticación, checkout local sin metadatos Git utilizables |
| R2 | `logs/02-alternativas.log` | Módulo registrado como 10:261 en sysfs, clon privado bloqueado por DNS y pantalla inaccesible tanto con scrot como con xwd |
| R3 | `logs/03-pruebas-locales.log` | Requisitos, sintaxis y formato de llave pública aprobados. Los objetivos de borrado rechazaron el destino principal. Ensayo local de PKI bloqueado por RPC de Ansible |
| R4 | `logs/04-aislamiento.log` | AF_INET no permitido en la sesión. Guarda de UUID verificada con metadatos simulados, sin borrado |
| R5 | `logs/05-cierre.log` | Revisión de código final, plantillas y parche acumulado |

Sin VM desplegada, recaps, capturas, pruebas SSO ni tiempos de recuperación.
La autenticación Git y los permisos de escritura quedaron sin comprobar.
El UUID real, la llave instalada en la plantilla, el identificador del equipo
y la plantilla as-built U6 todavía necesitan confirmación.

Diagnóstico mínimo desde una terminal nativa del Acer, sin sudo:

```bash
test -c /dev/vboxdrv && VBoxManage list vms && VBoxManage list runningvms &&
  VBoxManage showvminfo original --machinereadable
getent ahosts github.com &&
  GIT_TERMINAL_PROMPT=0 git ls-remote https://github.com/rafa2907/raiz-e01.git \
    refs/heads/main refs/heads/feat/xalapa-identidad
```

Si ambos bloques funcionan en la terminal nativa, continuar allí o en una
sesión con acceso equivalente: clonar a otra carpeta, comparar con la rama
existente y revisar el parche acumulado antes de aplicar. Si falla el primer
bloque también allí, falta diagnosticar dispositivo o permisos del anfitrión;
pedir autorización antes de cualquier sudo. Si falla el segundo, distinguir
resolución de autenticación por el punto en que cae. Consultar la
[matriz](matriz-xalapa.md) para las pruebas pendientes.

## Reanudación desde el Acer, 19:19

El diagnóstico dentro del sandbox devolvió `vboxdrv=1`,
`VBoxManage=124` y `socket=1` (AF_INET denegado). Las tres
comprobaciones pasaron fuera del sandbox con aprobación. VirtualBox listó
11 VM y ninguna activa. `original` estaba apagada, con Debian 13, disco
VDI y NAT. `hq-xal-idp01` no figuraba registrada y TCP 2211 estaba
disponible en loopback. GitHub respondió por HTTPS y Git pidió
autenticación. Se mantiene `e00` provisional.

Inventario nativo (ruta histórica `~/adminServ/raiz-e00/Evidencias/raiz-xalapa/2026-11-28_19-19-10/logs/01-inventario.log`)

### Copia de diagnóstico y arranque

Se creó `hq-xal-base-prueba` (UUID
`4e502f5b-52a0-4268-8803-b2eb9f1ab3b5`) a partir de `original`, con
reenvío SSH local de prueba en 3210. La copia quedó apagada tras
`VERR_VMX_IN_VMX_ROOT_MODE`. `kvm_intel` estaba cargado,
`enable_virt_at_load` devolvió `Y` y la inspección sin privilegios no
mostró procesos usando KVM. `sudo -n modprobe -r kvm_intel` requirió
contraseña y no aplicó el cambio. Quedan pendientes el acceso SSH, ambos
despliegues y las pruebas. No se ejecutó `make crear` en esta reanudación.

Índice de la reanudación (ruta histórica `~/adminServ/raiz-e00/Evidencias/raiz-xalapa/2026-11-28_19-19-10/indice-evidencias.md`)

## Retoma e01

GitHub respondió por SSH/443. Checkout separado en `~/adminServ/raiz-e01`, rama `feat/xalapa-identidad` desde main `5a360eb`. Se integró el árbol local actualizado tras comparar el inventario de archivos y el parche acumulado con el repositorio del equipo.

La base de trabajo tiene UUID `4e502f5b-52a0-4268-8803-b2eb9f1ab3b5`. Se verificaron Debian 13.7, Python 3.13.5, SSH habilitado, llave de ansible y sudo sin interacción. VirtualBox creó el destino final `c8d24402-7b3c-45b8-acef-893b5c46921c`. Se retiró el reenvío 3210 heredado en el destino. Ante el timeout de banner SSH se reinició el clon con NAT únicamente, se verificó la huella inicial contra la base y se rotaron las llaves host y el machine-id antes de volver a conectar la NIC interna.

Evidencia privada en `~/Evidencias/raiz-xalapa/2026-11-28_20-03-49`. Consultar `logs/clonado.txt`, `logs/identidad-idp.txt` y `logs/idp-reinicio.txt`.

### Despliegue y aceptación de servicios

- Primer despliegue con `XAL_BASE=hq-xal-base-prueba make crear` sobre el invitado limpio, con Debian y acceso de gestión preparados: `ok=87 changed=50 unreachable=0 failed=0 skipped=3`, salida 0. Los dos intentos previos con salida 2 siguen archivados como bloqueados.
- Se comprobó tanto en la VM como desde `hq-xal-ws01`. El cliente obtuvo A/PTR y SSO por UDP y TCP, validó TLS de OpenLDAP y Keycloak y verificó el emisor. LDAPS autenticado devolvió las OU y el grupo esperado. Anónimo: código LDAP 48. Bind simple sin TLS: código LDAP 13.
- En el ensayo de ciclo de vida, `cprueba` pasó de alta a cambio de atributos/grupo y luego a baja. `tmp-verifica` pasó a expirado. Las dos cuentas negaron el bind final con código 49.
- Dos ejecuciones consecutivas con el mismo comando y entorno devolvieron `ok=83 changed=0 unreachable=0 failed=0 skipped=3` cada una. La configuración de la VM, hashes de configuración y Vault cifrado, CA y certificados coincidieron.
- Se comprobó el SSO en dos clientes aislados mediante navegador. Ambos usaron `uprueba`, el grupo `calidad-exportacion`, Authorization Code con S256 y callbacks distintos. El segundo reutilizó la sesión del primero.

Consultar `logs/crear-1.txt`, `logs/idempotencia-{1,2}.txt`, `logs/diff-idempotencia.txt`, `logs/validacion-cliente-2.txt`, `logs/ciclo-resultados.txt` y `logs/navegador-sso-2.txt`. Siguiente acción: terminar la evidencia de reto y acceso administrativo y ensayar la recuperación en copia aislada.

### MFA

Una sesión nueva de Chromium presentó el reto TOTP a la identidad LDAP `mprueba` tras la contraseña. Completó el acceso a la consola del realm. La semilla de esa identidad existe solo en almacenamiento cifrado local para el ensayo de recuperación. Se dejó de baja la primera cuenta de enrolamiento, `aprueba`, tras perderse el resultado de ese intento. La selección de capturas omite el enrolamiento y los códigos. Siguiente acción: verificar UUID, red y puerto de la copia, detener únicamente su contenedor de Keycloak y cronometrar hasta que `mprueba` acceda de nuevo con TOTP.

### Alcance de red y respaldos

El cliente tiene `10.10.1.11` como resolutor efectivo. Con las entradas estáticas de LDAP y SSO retiradas del cliente, se repitió su validación y devolvió 0. Las rutas hacia Coatepec, Huatusco, Córdoba y nube siguen saliendo por el NAT y los sondeos ICMP no obtuvieron respuesta, al igual que el sondeo de la puerta prevista `10.10.1.1`. Fuente local: `logs/cliente-resolver.txt`, `logs/validacion-cliente-dns-efectivo.txt` y `logs/rutas-sedes.txt`.

Se generaron respaldos cifrados del directorio y PostgreSQL. La lectura descifrada de LDAP contó 34 entradas y `pg_restore --list` enumeró tablas de realm, usuarios, grupos, clientes, federación y credenciales. Los archivos se conservan en el directorio local `respaldos/`. La lectura de archivo es una comprobación de integridad previa a restauración.

### Recuperación y cierre de aceptación

Copia `hq-xal-rec01`, UUID `a9a8edf1-9223-46b2-a7ff-6239c2cbf45c`, NAT `127.0.0.1:3222`, intnet `raiz-rec-e01`. Tras detener Keycloak en esa copia, el descubrimiento falló con salida 7 a las 22:11:00. Volvió a los 16 s y a los 23 s se comprobó acceso administrativo con el TOTP previamente enrolado. El estado por API coincidió antes y después. `make validar` en la copia devolvió `ok=12 changed=0 unreachable=0 failed=0`.

El respaldo se restauró a una base nueva de PostgreSQL dentro de la copia. `pg_restore` devolvió 0; se verificaron el realm, el componente LDAP, ambos clientes, los grupos y la presencia de la credencial TOTP de `mprueba`. Queda preparado el procedimiento para una reconstrucción destructiva y para la restauración integral en otra instancia, según el runbook.

B debe suministrar VM/IP final y DN de las aplicaciones, confirmar webmail y callback, y acordar el destino cifrado de respaldo. C debe suministrar el gateway de Xalapa, VLAN o red virtual de tránsito, rutas de ida y vuelta, filtros, destino AD y frontal de monitoreo. D debe confirmar el callback del portal y su ruta VPN, resolución, CA y soporte PKCE. La plantilla as-built de U6 queda pendiente de localizar. El inventario de VM históricas corresponde a VirtualBox y las observaciones en vivo corresponden a Xalapa.

Consulte `logs/recuperacion-ensayo.txt`, `logs/recuperacion-restaurar-pg.txt`, `logs/cuentas-servicio-final.txt` y el [índice publicado](evidencias/xalapa/README.md). Siguiente acción conjunta: probar B, C y D contra el laboratorio encaminado y grabar la defensa con la secuencia del guion. La publicación del trabajo se verifica en la rama `feat/xalapa-identidad` del remoto autorizado.

El IdP principal volvió a iniciar con el FQDN, la huella SSH y la IP interna esperados. La validación posterior al reinicio devolvió `ok=12 changed=0 unreachable=0 failed=0`.

### Permisos de ejecución

Se detectó que el UID 1000 de la cuenta local heredada coincidía con el UID que lee archivos en el contenedor Keycloak. El rol establece el directorio de ejecución de la VM con modo 0700 y propietario root. Se confirmó la denegación de lectura de la llave TLS y del archivo de importación como `pam` en el IdP, además de la continuidad de los servicios. En la copia de recuperación se aplicó el mismo permiso y se comprobó la denegación de lectura. Los archivos de ejecución siguen en discos privados del laboratorio, fuera de Git.

El auxiliar `preparar-base.sh` agrega la llave pública sin sobrescribir otras autorizadas y conserva la configuración SSH existente. La identidad de máquina se asigna en el clon. El auxiliar pasó revisión de sintaxis. La base registrada ya estaba preparada.

## Integración revisada el 14 de diciembre de 2026

El PR #6 estaba abierto como borrador, con `58410f6` en la rama de A y `87a6c8d` en `main`. GitHub devolvió 404 para `fix/integrante-c-monitoreo-lab`. Para C se revisó la rama visible `integrante-c` (`ff42396`) y lo integrado a `main`. Para B se revisó también `feat/coatepec-vbox` (`70b4abd`).

| Responsable | Resultado de la revisión | Coordinación que afecta a Xalapa |
|---|---|---|
| C | El inventario y los defaults de monitoreo indican `10.10.1.12`. Sus notas aún mencionan `10.10.1.20`. Su alta API usa `zabbix_monitored_hosts`, necesita credencial y carece de enlace de plantilla. El script visible prepara hardware y monta ISO de Windows Server 2025, sin completar instalación desatendida, transporte Windows ni enrutamiento. | Confirmar IP, agregar `hq-xal-idp01`, asociar la plantilla, aportar métricas y tablero, acordar gateways y confirmar el DNS de Córdoba. |
| D | Inventario en `.12`. Plantilla, Compose y documentación aún contienen `.20`. OIDC progresa por Authorization Code y PKCE, pero el inventario lo desactiva y la plantilla fuerza el fallback. WireGuard genera el perfil de laboratorio. Existen generador k6, respaldo y subida a Blob en código, así como arquitectura y estimación de costos. No se comprobó una nueva exportación k6, un respaldo Blob restaurado, facturación ni una declaración específica de IA para D. | Entregar salidas HTTPS vigentes, ruta de laboratorio activa, CA y emisor alcanzable. Activar OIDC sin fallback, alinear Zabbix y validar Portal/Tienda. |
| B | Coatepec define A/PTR, MX, SPF, DMARC y selector `raiz2026`. El .txt de DKIM se genera en la VM. Hay evidencia histórica de SMTP por relay, no una alerta disparada y recibida en esta ejecución. El NAS referencia `/etc/raiz/backup_ed25519`, con `nas_remote_backup_enabled: false`. En su rol visible no se observó instalación de esa llave ni Agent 2 de correo/NAS. La restauración de D invoca `raiz_app` en su contenedor; la restauración cruzada vía NAS quedó sin comprobar. | Entregar el TXT público DKIM desde la instancia real y confirmar DNS/SMTP. Coordinar con C el agente en los hosts de Coatepec y el ensayo de alerta. |

El primer arranque se detuvo en `VERR_VMX_IN_VMX_ROOT_MODE`. Después de la intervención autorizada sobre KVM, VirtualBox creó y arrancó un invitado limpio. El agente quedó activo y habilitado. El filtro de nftables bloqueó un origen distinto de `10.10.1.12` y la conexión a `10.10.1.12:10051` agotó el tiempo en el laboratorio aislado. Ansible validó DNS, LDAPS y descubrimiento de Keycloak, y PostgreSQL devolvió disponibilidad. Portal y Tienda se ejecutaron con el Compose de D en el invitado y compartieron una sesión LDAP bajo HTTPS y PKCE. La aceptación del portal público y del tablero de C sigue pendiente. Véanse la captura en el [informe técnico](Informe-tecnico-evidencias-Xalapa.docx) y el [índice de evidencia](evidencias/xalapa/README.md).

## Seguimiento de correo de Coatepec

La integración DKIM queda disponible como objetivo independiente posterior a `coatepec-up`. El ensayo aislado usó OpenDKIM y BIND locales con llaves desechables. Verificó igualdad de `p=`, recarga tras rotación, ausencia de cambios al repetir y conservación del apex al aplicar DNS base. El DNS real de Córdoba, la firma y validación de un correo SMTP en Coatepec y el intercambio de paquetes entre las dos VMs esperan la disponibilidad de las sedes. El [runbook](runbook-xalapa.md) contiene la propuesta de orquestación y el [as-built](as-built-xalapa.md) documenta el perfil `/16`.

## Cierre del contrato de Xalapa para RAÍZ

Xalapa usa `/16` de forma predeterminada, con `/24` explícito para una VM de prueba nueva. `main` en `3a68339` incorpora el `/16` de B. C conserva el servidor Zabbix en `10.10.1.12`, destino del Agent 2 y del filtro de Xalapa. El alta de Xalapa y los últimos datos en el servidor siguen siendo la comprobación pendiente del equipo. D mantiene el emisor y los callbacks compatibles con los clientes de Xalapa. Su inventario de ejemplo declara `oidc_enabled=false` y su plantilla activa `OIDC_DEMO_FALLBACK`. La aceptación pública requiere los orígenes de la ejecución, el enlace WireGuard, DNS y la confianza de CA.

Se mantiene el play independiente de DKIM. La fase posterior al correo de B usa el TXT confirmado de OpenDKIM. DNS base conserva la publicación existente. Consulta el [contrato integral](runbook-xalapa.md#contrato-de-orquestación-integral) y las [rutas que D debe confirmar](as-built-xalapa.md#red-aprobada-para-raíz). Se verificaron los ISO NoCloud y el inventario generado con ambos prefijos, la compatibilidad con manifiestos históricos y el uso del inventario compuesto sin `-K`. Se verificó sintaxis y se conservaron las tres VMs personales. Las referencias públicas revisadas aún no tienen un punto de entrada que ejecute el ciclo completo.
