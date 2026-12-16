# Xalapa corporativo

Xalapa publica DNS interno, OpenLDAP y el proveedor de identidad de RAÍZ. La VM `hq-xal-idp01` usa 2 vCPU, 3072 MiB, un VDI dinámico de 20 GiB y dos interfaces virtio. El control entra por SSH en `127.0.0.1:2211`. DNS, LDAPS y HTTPS se sirven en `10.10.1.11` por la red interna `raiz-lan`.

## Requisitos

En el Acer o en otro Linux x86_64 con VirtualBox 7.2, comprueba el controlador `vboxdrv` y la disponibilidad de VT-x. Reserva 4096 MiB de RAM disponibles y 12 GiB libres como mínimo de arranque. Conserva espacio adicional para datos hasta la capacidad del VDI. Se requiere salida HTTPS a Debian, Quay y Docker Hub desde el anfitrión o la VM según el componente.

En Debian 13, además de VirtualBox instalado:

```bash
sudo apt update
sudo apt install ansible make python3 openssl openssh-client curl xorriso
ansible-doc -t module community.general.ldap_attrs >/dev/null
ansible-doc -t module community.crypto.x509_certificate >/dev/null
ansible-doc -t module community.docker.docker_compose_v2 >/dev/null
```

Si la distribución de Ansible carece de alguna colección, instálala como usuario con `ansible-galaxy collection install community.general community.crypto community.docker`. Xalapa genera sus credenciales. El acceso al repositorio privado requiere permiso de GitHub. La nube requiere autorización y cuenta educativa del equipo.

### Si VirtualBox devuelve VERR_VMX_IN_VMX_ROOT_MODE

Comprueba qué módulo de KVM está cargado con `lsmod`. En el Acer con Intel, TI usó `sudo fuser -v /dev/kvm` para confirmar que ningún proceso utilizaba el dispositivo. El resultado sin procesos fue código 1. Si cuenta con autorización y `kvm_intel` tiene cero referencias, puede liberar VT-x temporalmente con `sudo modprobe -r kvm_intel`. Tras limpiar la instancia, restaura el módulo con `sudo modprobe kvm_intel` y compara `lsmod` con su estado inicial. El flujo no cambia configuración persistente del anfitrión.

## Comandos desde la raíz del repositorio

| Operación | Xalapa | Punto de entrada integral |
|---|---|---|
| Crear | `make crear SEDE=xalapa` | `make crear` |
| Validar | `make validar SEDE=xalapa` | `make validar` |
| Destruir | `make destruir SEDE=xalapa CONFIRMAR_BORRADO_VM=SI` | `make destruir CONFIRMAR_BORRADO_VM=SI` |
| Diagnóstico | `make requisitos SEDE=xalapa` y `make revisar SEDE=xalapa` | Consulta los bloqueos en [estado](estado-xalapa.md) |

La rama incluye el Makefile propio desde el Makefile del equipo. También puedes usar los mismos comandos con `make -f aprovisionamiento/lab/Makefile.xalapa`. La ejecución integral intenta el componente Xalapa y devuelve un error mientras falten los contratos de aprovisionamiento y validación de B, C y D. La destrucción cubre los recursos registrados por el controlador. Una opción `SEDE` desconocida se rechaza.

```bash
make estado SEDE=xalapa
./aprovisionamiento/lab/xalapa-vm.sh ssh
```

## Creación e identidad del servidor

[El controlador](../aprovisionamiento/lab/control-xalapa.py) toma Debian Cloud genericcloud amd64 del directorio publicado `20261209-2687`, valida el SHA-512 fijado antes de usarlo y conserva el archivo verificado en `$XDG_CACHE_HOME/raiz-e01/imagenes` (por omisión `~/.cache/raiz-e01/imagenes`). El manifiesto de esa publicación se sirve por HTTPS. Después convierte el disco a VDI y adjunta una ISO NoCloud. Cloud-init configura DHCP en `raiznat`, la IP fija en `raizlan`, el usuario `ansible` y las llaves SSH. El control conoce la llave ED25519 pública del invitado porque generó el par antes del primer arranque. El archivo `known_hosts` del proyecto se usa con `StrictHostKeyChecking=yes`.

Ansible aplica [xalapa.yml](../configuracion/xalapa.yml) exclusivamente a `hq-xal-idp01` con el inventario generado. La primera aplicación descarga paquetes e imágenes. En la segunda se conserva el UUID y se vuelven a verificar los servicios. Consulta las mediciones de esta ejecución y el ensayo histórico en la [matriz](matriz-xalapa.md).

## Secretos y propiedad

El directorio privado de la instancia es `${XDG_STATE_HOME:-$HOME/.local/state}/raiz-e01/xalapa`. Guarda el inventario, `inventario/group_vars/all/vault.yml` cifrado, el archivo `vault-pass` de modo 0600, las llaves SSH y la PKI. La CA pública está en `pki/ca.crt` dentro de ese directorio. Los secretos externos se transfieren por un canal autorizado. Una copia de seguridad de la CA, Vault y datos requiere almacenamiento cifrado independiente de la instancia. Consulta las [políticas de acceso](politicas-identidad.md) y los [clientes OIDC](integracion-oidc.md).

`recursos.json` registra UUID de VM, VDI e ISO. La limpieza comprueba la ubicación y las referencias de medios. Si detecta snapshots o medios sin registrar, detiene la operación. El cache oficial y el directorio de datos previo del usuario quedan disponibles para otros despliegues. `make estado SEDE=xalapa` permite confirmar que terminó la limpieza.

## Referencias operativas

- [Ficha as-built y diagramas](as-built-xalapa.md)
- [ADR de Xalapa](adr/ADR-A01-directorio-identidad-dns.md)
- [Runbook](runbook-xalapa.md)
- [Políticas y ciclo de vida](politicas-identidad.md)
- [Evidencias](evidencias/xalapa/README.md)
- [Declaración de IA](declaracion-ia.md)

## Entrada independiente e integración

`make xalapa-up` y `make xalapa-destroy CONFIRMAR_BORRADO_VM=SI` usan el mismo controlador de Xalapa. Conserva los objetivos `validar`, `estado` y `recuperar` con `SEDE=xalapa`. Consulta el [runbook](runbook-xalapa.md) para pasar ajustes de producción, habilitar la zona privada de correo y coordinar el registro con C. El [estado de integración](estado-xalapa.md#integración-revisada-el-14-de-diciembre-de-2026) contiene el alcance de la última prueba.
