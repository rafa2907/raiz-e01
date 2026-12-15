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

## Enlace entre sedes

Xalapa conserva `10.10.1.11/24` en la red interna de VirtualBox `raiz-lan` y mantiene NAT para administración y salida. El contrato leído en `origin/main` sitúa a `hq-xal-mon01` en `10.10.1.12`. Coatepec usa `10.10.17.0/24` con correo en `.10` y NAS en `.11`. El inventario de referencia asigna `10.10.49.10` a Córdoba y `10.10.33.10` a Huatusco. La rama pública de C aún contiene una referencia divergente a `10.10.30.0/24` en `red-y-vms.yml`. Hay que confirmar redes, NIC LAN, DNS delegado de Córdoba y gateways antes de probar comunicación fuera de Xalapa.

| Diseño | Ventaja | Cambios y límites |
|---|---|---|
| `/24` por sede con enrutamiento | Representa sedes separadas y permite aplicar ACL por enlace | Acordar gateway para cada VLAN o red interna, retorno, reenvío IP y reglas de DNS, LDAPS, SMTP y Zabbix. Compartir `raiz-lan` con prefijos distintos no crea rutas. |
| `/16` en una sola LAN de laboratorio | Simplifica alcance directo en el mismo dominio L2 | Cambiar prefijos de forma coordinada en cada VM, revisar ACL y proteger el segmento compartido. Sigue necesitando ruta a la nube. |

Para la entrega se recomienda conservar los `/24` y acordar el enrutamiento por escrito. D genera la configuración del par WireGuard de laboratorio `10.10.240.2/24`, con túnel a `10.10.240.1` y red Azure `10.20.0.0/16`. Hace falta aplicar el perfil en el router o nodo de laboratorio acordado y comprobar rutas de regreso, reenvío, ACL y resolución de `sso.litoralcafe.mx`. El DNS de Xalapa conserva la resolución de nombres internos y el reenvío condicional existente a Córdoba.

## Perfil de laboratorio acordado entre A y B

`XALAPA_PREFIJO_LAN=16 make xalapa-up SEDE=xalapa` prepara un invitado nuevo con `10.10.1.11/16` en `raiz-lan`. El controlador conserva el prefijo en su registro y la validación comprueba la interfaz activa. El valor predeterminado para el despliegue independiente sigue en `/24`. La rama de B `feat/coatepec-vbox` en `067b00e` ya genera `10.10.17.10/16` y `10.10.17.11/16`. El alcance A+B de la propuesta selecciona `/16` para Xalapa. Verifica que instancias de B creadas antes del cambio tengan aplicado el nuevo prefijo antes de probar conectividad.

C mantiene Córdoba en `10.10.49.0/24` y declara a Huatusco en `10.10.33.10`. El bosque previsto en el script de Windows es `cor.int.litoralcafe.mx`. Cableado virtual, DNS real de AD y rutas de retorno deben confirmarse con C. En D, WireGuard conserva `10.10.240.1/24` y `10.10.240.2/24`, y la nube conserva `10.20.0.0/16`. La ruta conectada hacia `10.10.0.0/16` abarca también el rango del túnel. Coordina una ruta más específica para el túnel a través de su gateway si Xalapa debe alcanzarlo. La ACL de BIND ya permite `10.10.0.0/16` y `10.20.0.0/16`. Las zonas inversas conservan sus límites `/24`.
