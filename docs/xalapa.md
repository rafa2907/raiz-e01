# RAÍZ como Código — Grupo Litoral Café (equipo e01)

Infraestructura de Litoral Café reconstruible desde este repositorio.
La Parte A define DNS interno, OpenLDAP y Keycloak para HQ-XAL. Consulta el [estado comprobado](estado-xalapa.md) y la [matriz de pruebas](matriz-xalapa.md).

## Requisitos (nodo de control)

| Requisito | Para qué |
|---|---|
| VirtualBox con la VM base Debian 13 `hq-xal-base-prueba` preparada (ver abajo) | Clonar las VM |
| Ansible con `community.general` y `community.crypto`, OpenSSL, GNU Make y OpenSSH | Configuración y secretos |
| Llave SSH del operador (`~/.ssh/id_ed25519`) | Acceso a las VM |
| Salida a internet desde las VM (NAT) | Paquetes Debian e imágenes de contenedor |

Si el entorno de Ansible ya existe, actívalo. Si falta, créalo como usuario:

```bash
test -x "$HOME/.venvs/raiz-ansible/bin/ansible-playbook" || {
  python3 -m venv "$HOME/.venvs/raiz-ansible" &&
  "$HOME/.venvs/raiz-ansible/bin/python" -m pip install ansible==15.0.0
}
source "$HOME/.venvs/raiz-ansible/bin/activate"
make requisitos
test -c /dev/vboxdrv
VBoxManage list vms
```

Usa una plantilla Debian 13 apagada con SSH, Python 3, el usuario de automatización
y su llave pública. Si falta alguno, prepara una **copia** de la plantilla
como root con `aprovisionamiento/lab/preparar-base.sh` y selecciona esa copia mediante
`XAL_BASE`. Obtén su huella ED25519 en una sesión autenticada o desde su consola y exporta `XAL_BASE_SSH_FINGERPRINT` antes de clonar. La creación arranca el invitado con NAT, verifica la huella de la base, configura hostname, machine-id y llaves host propios y luego arranca con la NIC interna. El control verifica la nueva huella antes de usar SSH.
Si se selecciona una plantilla distinta, usa exactamente el mismo valor de
`XAL_BASE` en ambas ejecuciones.

## Uso

Desde la raíz del proyecto con el entorno activado:

```bash
make revisar    # sintaxis y escaneo de historial cuando Gitleaks está disponible
XAL_BASE=hq-xal-base-prueba make crear # VM Xalapa → Vault → DNS, LDAP, Keycloak → validación desde la VM
make validar    # repite las comprobaciones de servicio desde la VM
make xalapa     # configura una VM Xalapa ya accesible por SSH
make help
```

El clon completo requiere espacio para el disco base. El destino declarado tiene
2 vCPU, 3072 MiB, NAT con SSH en `127.0.0.1:2211` y una NIC en `raiz-lan`.
Para recuperar y medir el IdP en una copia desechable, sigue el
[runbook](runbook-xalapa.md). Para las pruebas desde otro nodo consulta
la [ficha de Xalapa](as-built-xalapa.md).

El inventario corresponde al equipo e01. Variables de entorno: `XAL_BASE`, `XAL_BASE_SSH_FINGERPRINT`, `XAL_VM`, `XAL_SSH_PORT`, `RAIZ_INTNET`, `XAL_SSH_USER` y `VAULT_PASS_FILE`.

## Destrucción de una copia

Con autorización para borrar y en un checkout de ensayo, configura las
variables de la copia. El ejemplo usa un nombre y un puerto distintos a los
del despliegue principal. Conserva el mismo entorno de variables al validar.

```bash
export XAL_VM=hq-xal-rec01 XAL_SSH_PORT=3211 RAIZ_INTNET=raiz-rec
export XAL_VM_UUID='<UUID previamente registrado de la copia>'
./aprovisionamiento/lab/xalapa-vm.sh verificar-aislada
make destruir CONFIRMAR_BORRADO_VM=SI
```

Apaga la copia limpiamente antes del borrado. El objetivo desregistra la VM
verificada por UUID y elimina los archivos asociados que VirtualBox puede
borrar, incluidos sus discos propios y snapshots. El Vault, su clave y la CA
del nodo de control se conservan. La destrucción real sigue pendiente de
ensayo. Para simular solo la pérdida de PostgreSQL, consulta el
[runbook](runbook-xalapa.md).

## Secretos

- `make secretos` genera valores aleatorios en `inventario/group_vars/all/vault.yml`, **cifrado con Ansible Vault**.
- La clave por defecto está en `.vault_pass` (ignorado por Git). Puedes indicar otra ruta con `VAULT_PASS_FILE`. Resguarda la clave, el Vault y la CA en almacenamiento protegido fuera de Git.
- La CA interna vive en `pki/` (ignorado por git) en el nodo de control.
- Usa el Vault desde el playbook. Para una inspección autorizada en una terminal fuera de grabación, pasa `--vault-password-file .vault_pass` a `ansible-vault view`.

## Estructura

```
Makefile                      punto de entrada único
inventario/                   hosts y variables (plan de IP, directorio, clientes OIDC)
aprovisionamiento/lab/        creación de VM (puente hasta integrar el del Integrante C)
configuracion/<rol>/          base, pki, dns, directorio, docker, identidad
configuracion/*.yml           playbooks: sitio, xalapa, validar-xalapa, destruir-idp
docs/                         ADR, políticas, runbook, guía de integración OIDC, declaración de IA
```

## Tiempos esperados (pendiente de medir en el laboratorio)

| Operación | Objetivo |
|---|---|
| `make crear` (solo Xalapa) | por medir |
| `make reconstruir-idp` | por medir (RTO declarado en `docs/runbook-xalapa.md`) |

## Documentos

- [Ficha y diagramas](as-built-xalapa.md)
- [Guion de defensa](guion-xalapa.md)

- `docs/adr/ADR-A01-directorio-identidad-dns.md` — decisiones y alternativas.
- `docs/politicas-identidad.md` — acceso, ciclo de vida, seguridad y recuperación.
- `docs/integracion-oidc.md` — cómo conecta cada servicio con el SSO.
- `docs/runbook-xalapa.md` — detección de fallas y reconstrucción.
- `docs/declaracion-ia.md` — uso de IA y cómo se verificó.
