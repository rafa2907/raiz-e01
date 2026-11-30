# Inventario de Xalapa e01

Lectura de VirtualBox y comprobaciones por SSH del 28 de noviembre de 2026. Las filas históricas recogen el tipo de invitado configurado en VirtualBox y los adaptadores registrados. En la sesión, esas VM estaban apagadas y sus datos de invitado (hostname, SO efectivo, IP, rutas, usuario, paquetes, servicios activos y prueba funcional) quedan sin confirmar. El informe anterior menciona una NIC interna Coatepec en las prácticas. El registro actual de ambos invitados Coatepec indica vboxnet0 y tiene precedencia.

| VM | UUID | Tipo registrado | vCPU / MiB | Adaptadores | Decisión de reutilización |
|---|---|---|---|---|---|
| hq-xal-base-prueba | `4e502f5b-52a0-4268-8803-b2eb9f1ab3b5` | Debian 13 Trixie (64-bit) | 1 / 2048 | NIC 1 nat | Base de clonado verificada antes de apagar. |
| original | `7d4abe91-df51-415a-a8b2-5df0d2ae36af` | Debian 13 Trixie (64-bit) | 1 / 2048 | NIC 1 nat | Preservar la plantilla histórica. Usar su copia de trabajo. |
| server_dns | `c5c7bb9f-adf5-490a-bb37-c682fa4f9956` | Debian (64-bit) | 2 / 2048 | NIC 1 nat, NIC 2 hostonly (vboxnet0) | Referencia histórica. El DNS actual se aprovisiona por código. |
| server_debian | `235cdfd8-50e6-40a7-ac11-9d8e5bb427ea` | Debian (64-bit) | 2 / 2048 | NIC 1 nat, NIC 2 hostonly (vboxnet0) | Referencia histórica. El sistema actual parte de la base verificada. |
| coa-ldap01 | `af857ec8-4014-43cb-8131-7705040ca4f0` | Debian 13 Trixie (64-bit) | 1 / 2048 | NIC 1 nat, NIC 2 hostonly (vboxnet0) | Referencia de LDAP de U5. Comparación pendiente con B. |
| coa-ws01 | `646ea562-42e3-4309-8e7c-db97650a30b0` | Debian 13 Trixie (64-bit) | 1 / 2048 | NIC 1 nat, NIC 2 hostonly (vboxnet0) | Referencia de cliente de U5. Prueba cruzada pendiente con B. |
| correo | `e6b0c469-1a4b-444d-a860-5b1dc629b1ee` | Debian 13 Trixie (64-bit) | 2 / 2048 | NIC 1 nat, NIC 2 hostonly (vboxnet0) | B confirma configuración de correo, bind y migración de red. |
| coatep | `1a72df0f-a038-4053-ace5-b44521b85c2c` | Debian 13 Trixie (64-bit) | 2 / 2048 | NIC 1 bridged | B confirma almacenamiento y respaldo, interfaz y red final. |
| objeto | `689f6ec1-ea4d-4bc3-b569-dc628e401112` | Debian 13 Trixie (64-bit) | 1 / 2048 | NIC 1 nat | B confirma papel y destino de respaldo. NAT registrado. |
| coa-hv01 | `a5e8247d-1f29-471d-81b6-95ccbfbb738e` | Debian 13 Trixie (64-bit) | 4 / 6144 | NIC 1 nat, NIC 2 hostonly (vboxnet0), NIC 3 bridged | C debe comprobar inventario libvirt y redes desde el invitado; inaccesible al estar apagado. |
| cordoba | `c49e0891-8c79-428d-acd8-ee626f3e71da` | Windows Server 2022 (64-bit) | 2 / 4096 | NIC 1 hostonly (vboxnet0), NIC 2 nat | C confirma edición real de Windows, papel de AD y red/rutas. |
| cordoba01 | `ce3bcecc-cc84-479d-8cf7-e9f82446077c` | Debian 13 Trixie (64-bit) | 1 / 2048 | NIC 1 bridged | C confirma papel, IP y cambio de red al segmento de Córdoba. |

## Observación en vivo

| Nodo | Hostname y SO | Rutas y acceso | Servicios y prueba |
|---|---|---|---|
| Base de trabajo | `original`, Debian 13.7, Python 3.13.5 | `enp0s3` en `10.0.2.15/24`, default por `10.0.2.2`; NAT 3210; usuario `ansible` y `sudo -n`. Apagada ordenadamente tras verificar el acceso. | SSH activo y habilitado, NetworkManager y networking activos, escritorio GNOME entre los servicios observados. SSH y sudo devolvieron 0. |
| IdP | `hq-xal-idp01.int.litoralcafe.mx`, Debian 13.7 | NAT 2211, `enp0s8 10.10.1.11/24`. Acceso `ansible` con huella verificada tras reinicio. | BIND, slapd y Docker activos, PostgreSQL healthy y descubrimiento HTTPS con el emisor esperado. |
| Cliente | `hq-xal-ws01.int.litoralcafe.mx`, Debian 13.7 | NAT 2212, `enp0s8 10.10.1.40/24`. `ansible` por llave, ruta directa a Xalapa y default por NAT. | Herramientas DNS y LDAP, pruebas desde invitado separado, puerto TCP y cadena TLS validada. |

`vboxnet0` figura con `192.168.56.1/24`, DHCP desactivado y enlace inicialmente abajo. Se verificó IP interna de Xalapa desde su cliente y SSH desde el Acer mediante reenvío NAT. Las otras sedes y los invitados anidados de libvirt quedan pendientes de prueba viva con B y C. Sus registros A y PTR, cuando existen en BIND, representan el plan de direcciones.

[Captura del inventario VirtualBox](evidencias/xalapa/04-inventario.png) · [Ficha as-built](as-built-xalapa.md)
