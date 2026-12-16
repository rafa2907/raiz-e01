# HQ-XAL · ficha técnica e01

Consulta la [matriz de aceptación](matriz-xalapa.md) y el [inventario histórico](inventario-xalapa.md).

## Configuración de la ejecución de diciembre

| Elemento | Configuración |
|---|---|
| VM y disco | `hq-xal-idp01`, 2 vCPU, 3072 MiB, VDI dinámico de 20 GiB. Debian Cloud genericcloud amd64 `20261209-2687`. |
| Interfaces | `raiznat` usa DHCP y reenvío SSH local `127.0.0.1:2211`; `raizlan` usa `10.10.1.11/24`. El hipervisor configura ambas como virtio. |
| Gestión | Usuario `ansible`, llave ED25519 exclusiva y PIN de host en `known_hosts` privado. |
| Directorio e IdP | DN `dc=litoralcafe,dc=mx`; LDAPS 636; emisor `https://sso.litoralcafe.mx/realms/litoralcafe`; Keycloak y PostgreSQL unidos por la red Compose. |
| Versiones observadas | Debian 13.8, BIND9 9.20.30, Docker 26.1.5, Compose 2.26.1, PostgreSQL 17.12 y Keycloak 26.8.2. |
| Dependencias | La conexión de las otras sedes requiere el enrutamiento de C. La identificación OIDC del portal requiere el despliegue y el callback del equipo D. |

```mermaid
flowchart LR
    A[Acer y Ansible] -->|SSH 127.0.0.1:2211| N[raiznat]
    N --- V[hq-xal-idp01]
    V --- I[raizlan 10.10.1.11/24]
    I --- R[raiz-lan]
    R -.->|Rutas por confirmar| S[Coatepec, Córdoba y Huatusco]
    R -.->|VPN por comprobar| D[Portal en nube]
```

El primer ensayo usó QEMU/KVM tras un conflicto de VT-x. En la continuación se descargó temporalmente `kvm_intel` tras verificar que el dispositivo no tenía usuarios. Xalapa arrancó por código en VirtualBox 7.2.22, con Debian 13.8, NAT `10.0.2.15/24` y red interna `10.10.1.11/24`. Los UUID, la configuración y la verificación de limpieza están en el [registro del ciclo](evidencias/xalapa/ciclo-2026-12-11.md).

La composición fija los digests de las dos imágenes que corrieron en el invitado. Se cotejaron los identificadores con Quay y Docker Hub después de la limpieza. Los próximos despliegues cargarán esas mismas imágenes.

## Ficha histórica del 28 de noviembre de 2026

Los identificadores, imágenes y salidas siguientes corresponden a la prueba anterior con clon y cliente dedicado. Se conservan como evidencia histórica.

| Elemento | Valor comprobado |
|---|---|
| VM | `hq-xal-idp01`, UUID `c8d24402-7b3c-45b8-acef-893b5c46921c`; clon de `hq-xal-base-prueba`, 2 vCPU, 3072 MiB, Debian 13.7. |
| NIC 1 | `enp0s3`, MAC `08:00:27:09:c1:c2`, NAT, `10.0.2.15/24`, puerta `10.0.2.2`, SSH `127.0.0.1:2211` como `ansible`. |
| NIC 2 | `enp0s8`, MAC `08:00:27:16:80:85`, VirtualBox intnet `raiz-lan`, `10.10.1.11/24` persistente con ifupdown. |
| Cliente | `hq-xal-ws01`, UUID `ba99f7e3-93e7-4df2-ad9a-441db7c09bdb`, `10.10.1.40/24` por NetworkManager, NAT SSH `127.0.0.1:2212`. |
| SSH | ED25519 servidor `SHA256:atMQQGrfAnIGbAUQoPJPnE3y8IDEroQHTTJUaCR2Sgc`; cliente `SHA256:mPqSpixhmkGnU6t2eoUUFfaIpJy7v3WaJf6MZmN9bSc`. Los machine-id son distintos entre la base y ambos invitados. |
| DNS | BIND 9.20.30, zona `int.litoralcafe.mx`, zonas inversas /24 y respuestas de horizonte dividido. UDP y TCP 53 comprobados. |
| LDAP | OpenLDAP 2.6.10; `hq-xal-ldap01.int.litoralcafe.mx:636`; base `dc=litoralcafe,dc=mx`; es obligatorio cifrar el bind simple. |
| IdP | Keycloak 26.8.2, Docker 26.1.5, Compose 2.26.1, PostgreSQL 17.12; el volumen `kc-db` persiste en el invitado. |
| Emisor | `https://sso.litoralcafe.mx/realms/litoralcafe`, verificado por HTTPS desde servidor y cliente. |
| CA interna | SHA-256 `D5:D2:AF:36:DD:8A:71:BC:43:BB:31:9C:F8:DD:63:35:29:40:72:2C:B1:5F:3E:79:CF:89:EF:EA:78:75:E5:75`. |
| Certificados | SAN LDAP: `hq-xal-ldap01.int.litoralcafe.mx`, `hq-xal-idp01.int.litoralcafe.mx`, `10.10.1.11`. SAN SSO: `sso.litoralcafe.mx`, FQDN del IdP y la misma IP. |

Imágenes observadas: Keycloak `sha256:7e66a96e4739239070aeaf72e4c5decf0f7f682cfc725b9f7ea2b336eaba38b3` y PostgreSQL `sha256:f9cf3e1f0066f0eb0c48707d864f0ac5941e9ff454a072077d97a4d278d07d73`. La composición usa etiquetas de imagen.

## Diagrama lógico

```mermaid
flowchart LR
    CLI[Navegadores y aplicaciones B C D] -->|DNS UDP y TCP 53| DNS[BIND]
    CLI -->|OIDC HTTPS 443 y retorno a la app| KC[Keycloak realm litoralcafe]
    KC -->|Bind y consultas LDAPS 636| LDAP[OpenLDAP]
    KC -->|TCP 5432 red Compose| DB[(PostgreSQL)]
    TI[TI] -->|HTTPS 443 con MFA| KC
```

## Diagrama de red

```mermaid
flowchart LR
    Acer[Acer y Ansible] -->|SSH 127.0.0.1:2211| NAT[NIC 1 NAT]
    NAT --> XAL[hq-xal-idp01]
    XAL --> NIC[NIC 2 10.10.1.11/24]
    NIC --- LAN[raiz-lan]
    LAN --- Cliente[hq-xal-ws01 10.10.1.40/24]
    LAN -.-> C[Enrutamiento por sedes a acordar con C]
    C -.-> D[VPN hacia portal y servicios en nube]
```

La Ficha Maestra v2.0 define estos bloques. En cada /24, `.1` es la puerta de enlace, `.2–.9` es infraestructura, `.10–.49` es para servidores fijos, `.50–.99` es espacio reservado y `.100–.250` se asigna por DHCP. El invitado de pruebas usa `.40` temporalmente en la LAN de servidores aislada.

| Sede | Bloque | Servidores | Usuarios | Gestión |
|---|---|---|---|---|
| Xalapa | 10.10.0.0/20 | 10.10.1.0/24 | 10.10.2.0/24 | 10.10.15.0/24 |
| Coatepec | 10.10.16.0/20 | 10.10.17.0/24 | 10.10.18.0/24 | 10.10.31.0/24 |
| Huatusco | 10.10.32.0/20 | 10.10.33.0/24 | 10.10.34.0/24 | 10.10.47.0/24 |
| Córdoba | 10.10.48.0/20 | 10.10.49.0/24 | 10.10.50.0/24 | 10.10.63.0/24 |
| Nube | 10.20.0.0/16 | 10.20.1.0/24 (app) | 10.20.2.0/24 (datos) | 10.20.15.0/24 |

Se reserva `10.10.240.0/20` para IaC. La red histórica `vboxnet0 192.168.56.0/24` se conserva. En la LAN actual se comprobó la conectividad IdP ↔ cliente. La salida de paquetes usa el NAT. C debe confirmar el adaptador/red de tránsito, la puerta HQ `10.10.1.1`, rutas de retorno hacia Xalapa y nube con D y reglas para DNS 53 UDP/TCP, LDAPS 636 TCP y HTTPS 443 TCP. También debe probar el reenvío condicional de `ad.litoralcafe.mx` al DC real y confirmar su dirección y edición de Windows.

## Directorio declarado

| OU | Cuentas | Grupos declarados |
|---|---|---|
| xalapa | rsolis, uprueba y cuentas de prueba | ti y planta-xalapa para rsolis; calidad-exportacion para uprueba |
| coatepec | imendoza | planta-coatepec |
| huatusco | preyes | planta-huatusco |
| cordoba | turibe | planta-cordoba, calidad-exportacion |
| itinerantes | lcampos | calidad-exportacion |
| temporales | tmp-jlopez, expira 2027-02-28 | planta-coatepec |

`ou=servicios` contiene los binds declarados de Keycloak, correo, NAS,
monitoreo y portal. Las membresías y el ciclo de vida se definen en
[inventario](../inventario/group_vars/all/directorio.yml).

## Validación desde un cliente con ruta al IdP

Configura `10.10.1.11` como resolver del cliente de prueba, distribuye solo
`pki/ca.crt` y registra su huella por un canal confiable. Ejecuta con la ruta
local a la CA ajustada. Introduce la clave de bind solo en el prompt
interactivo con la captura detenida.

```bash
dig @10.10.1.11 hq-xal-ldap01.int.litoralcafe.mx A
dig @10.10.1.11 -x 10.10.1.11
dig @10.10.1.11 sso.litoralcafe.mx A
for destino in hq-xal-ldap01.int.litoralcafe.mx:636 sso.litoralcafe.mx:443; do
  openssl s_client -brief -verify_return_error -CAfile ./raiz-ca.crt \
    -connect "$destino" -servername "${destino%:*}" -verify_hostname "${destino%:*}" </dev/null
done
LDAPTLS_CACERT="$PWD/raiz-ca.crt" ldapsearch -LLL -x \
  -H ldaps://hq-xal-ldap01.int.litoralcafe.mx \
  -D uid=svc-keycloak,ou=servicios,dc=litoralcafe,dc=mx -W \
  -b ou=personas,dc=litoralcafe,dc=mx '(uid=uprueba)' memberOf
curl --fail --cacert ./raiz-ca.crt \
  https://sso.litoralcafe.mx/realms/litoralcafe/.well-known/openid-configuration
```

Desde el cliente con herramientas DNS, LDAP, OpenSSL, curl y Python 3, la
prueba repetible es `./pruebas/validar-cliente-xalapa.sh ./raiz-ca.crt`.
Comprueba UDP y TCP, cadena y nombre, emisor efectivo, política LDAP y OUs.
Ejecutado desde `hq-xal-ws01` con salida 0. El invitado tenía rutas locales hacia Xalapa. Se repitió la prueba con 10.10.1.11 como resolutor efectivo del cliente y sin sus entradas estáticas para LDAP y SSO.
La plantilla as-built de la Unidad 6 queda pendiente de localizar. Las
plantillas de Proyecto Integrador localizadas pertenecen a Programación en Red.

## Red aprobada para RAÍZ

`raiz-lan` usa `10.10.0.0/16`. Xalapa arranca con `10.10.1.11/16`; Coatepec declara `10.10.17.10/16` y `10.10.17.11/16`. Los nodos previstos de C conservan las IP `10.10.49.10`, `10.10.33.10` y `10.10.1.12` para el DC, Huatusco y Zabbix. Su configuración de interfaz debe adoptar el prefijo acordado. Las secciones anteriores registran los ensayos históricos con `/24`. Un invitado nuevo de prueba aislada se obtiene con `XALAPA_PREFIJO_LAN=24 make xalapa-up SEDE=xalapa`. El controlador conserva el prefijo de VMs existentes y rechaza cambiarlo sobre el manifiesto. La ACL de BIND ya permite `10.10.0.0/16` y `10.20.0.0/16`. Se conservan las zonas inversas `/24`.

| Destino desde Xalapa | Ruta a confirmar con D |
|---|---|
| `10.10.240.1/32` | Via la IP LAN real del equipo que termina WireGuard. El peer de nube `.1` cae dentro del `/16` conectado. La ruta más específica evita que Xalapa lo busque por ARP en `raiz-lan`. Solo anunciar `10.10.240.0/24` si D requiere acceso a todo el segmento del túnel. |
| `10.20.0.0/16` | Via ese mismo equipo de laboratorio. Su perfil WireGuard permite `10.10.240.1/32` y `10.20.0.0/16`. D debe confirmar su IP LAN, interfaz, reenvío y reglas de firewall. |
| Retorno desde Azure | El peer de nube admite `10.10.240.2/32` y `10.10.0.0/16`. Validar retorno hacia `10.10.1.11` y los demás hosts, incluido el enrutamiento de la VNet cuando el tráfico salga de otra máquina Azure. |

Con el enlace disponible, ejecutar `ip route get 10.10.240.1` e `ip route get 10.20.1.10` en Xalapa y comprobar el retorno desde el extremo D. La IP LAN del router aún no está publicada en las ramas revisadas. Xalapa conserva la NIC NAT de administración y no añade rutas con un gateway supuesto. El stub del bosque de Córdoba permanece en `cor.int.litoralcafe.mx`.
