# ADR-A01 — Directorio, proveedor de identidad y DNS interno (HQ-XAL)

- Estado: propuesto (pendiente de revisión del equipo en H1)
- Responsable: Integrante A — firma: ____________________
- Fecha: 2026-11-17

## Contexto

La auditoría del importador exige cuentas centralizadas, MFA en cuentas administrativas y que todo se reconstruya desde código. La ficha maestra fija el árbol `dc=litoralcafe,dc=mx`, el realm `litoralcafe`, la zona `int.litoralcafe.mx` y los hosts `hq-xal-ldap01` / `hq-xal-idp01`. El laboratorio dispone de equipos de 8–16 GB de RAM.

## Decisiones y opciones consideradas

| Tema | Opciones | Decisión | Criterio decisivo |
|---|---|---|---|
| Directorio | OpenLDAP nativo · OpenLDAP en contenedor · Samba AD/389-DS | **OpenLDAP nativo (paquete Debian 13)** | Es la raíz de confianza: no debe depender del motor de contenedores; parches por `apt`; las imágenes comunitarias de OpenLDAP están sin mantenimiento. |
| Proveedor de identidad | Keycloak · Authentik · Authelia | **Keycloak 26.8 en contenedor + PostgreSQL** | Federación LDAP nativa, OIDC y SAML, flujos condicionales por rol para MFA; es el que nombra la ficha. |
| Configuración de Keycloak | Importación de realm · API de administración · consola | **Importación del realm + script idempotente por API** | La importación crea realm, federación y clientes; lo que la importación no garantiza (flujos, roles de grupo, scopes) lo asegura `kc_posconfig.py`. La consola permite el enrolamiento y las operaciones de TI. |
| MFA administrativo | Acción requerida por usuario · flujo condicional por rol | **Flujo `raiz-navegador` con OTP obligatorio si el usuario tiene el rol `admin-infra`** (grupo LDAP `cn=ti`) | Se aplica por pertenencia a grupo, no por cuenta: un alta en `ti` queda protegida sin pasos extra. |
| DNS | BIND9 · dnsmasq · CoreDNS/Unbound | **BIND9 nativo** | Autoritativo + recursivo + horizonte dividido + reenvío condicional a AD en un solo servicio; validable con `named-checkzone` antes de aplicar. |
| TLS interno | Autofirmados por servicio · CA interna | **CA interna en el nodo de control** | Un solo ancla de confianza; destruir una VM no invalida a las demás. |
| Secretos | Variables de entorno · Ansible Vault · gestor de nube | **Ansible Vault con valores generados** | Sin dependencia externa; El Vault cifrado y su llave residen en el nodo de control, fuera de Git. |

## Consecuencias aceptadas

- Todo HQ-XAL vive en **una** VM (`hq-xal-idp01`, alias `hq-xal-ldap01` y `hq-xal-ns01`) por límite de RAM: es un punto único de falla. Mitigación: reconstrucción completa por código.
- La importación de archivo ocurre al crear el realm. Los cambios sobre el realm existente se aplican mediante migraciones por API y se reflejan también en la definición inicial.
- Las contraseñas se administran en LDAP (federación `READ_ONLY`); Keycloak no las modifica.
- El cliente `validacion-raiz` permite usuario/contraseña por API para la validación automática. Riesgo acotado: no da acceso a ninguna aplicación y el flujo `raiz-directo` niega ese camino a las cuentas administrativas. Se desactiva con `idp_cliente_validacion: false`.
- La cuenta de servicio de arranque `raiz-automatizacion` administra Keycloak sin segundo factor (es una credencial de máquina guardada en Vault).
- Xalapa usa 10.10.1.0/24. La conectividad intersedes requiere rutas y filtros que debe confirmar C.
- Zabbix no habla OIDC de forma nativa: el cliente `monitoreo` sirve si se usa Grafana u otro frontal OIDC; si se usa Zabbix se integrará por SAML o LDAP (decisión del Integrante C).

## Fuentes consultadas

- Ficha Maestra del Caso RAÍZ v2.0, secciones 6 y 7.1.
- Keycloak Server Administration Guide y Admin REST API (keycloak.org), versión 26.8.
- OpenLDAP 2.6 Administrator's Guide; `slapo-ppolicy(5)`, `slapo-memberof(5)`, `slapd.access(5)`.
- BIND 9 Administrator Reference Manual.
- Documentación de `community.general.ldap_entry`, `ldap_attrs` y `community.crypto`.

## Ajustes locales de la Parte A, 2026-11-28

El despliegue ejecuta primero la comprobación de herramientas y de VirtualBox.
A continuación verifica los parámetros de una VM existente antes de reutilizarla.
Solo después de la etapa VM verifica o genera el Vault. El cifrado recibe el
contenido por stdin y conserva un Vault existente si su clave es válida. La
prueba de LDAP sin TLS utiliza un marcador público y exige un código LDAP de
seguridad, para distinguirlo de un fallo de conexión o contraseña incorrecta.
La validación TLS verifica CA y nombre. Estas decisiones tienen verificación
estática y pruebas locales de Vault. Las pruebas en VM y en otro invitado se registran en la matriz de aceptación.

## Aporte de A a la arquitectura del equipo

ADR-A01 cubre directorio, identidad, PKI interna, DNS y el puente local para
la VM de Xalapa. Para verificar el mínimo de cuatro ADR del equipo, revisar
en el checkout autorizado las decisiones de correo y almacenamiento (B),
virtualización, red y monitoreo (C) y aplicación, VPN y nube (D). La base del equipo consultada contiene ADR de OpenTofu, Ansible, contenedores y Azure. El equipo debe validar el alcance y la firma de sus ADR para la defensa.

## Actualización del 11 de diciembre de 2026 — primer arranque

**Contexto.** La instalación con clon dependía de una plantilla local y de una huella comunicada externamente. El anfitrión de evaluación debe poder partir de un checkout vacío sin crear una plantilla.

| Alternativa | Reproducibilidad y confianza | Coste operativo |
|---|---|---|
| Clon de una plantilla registrada | Depende de la imagen, la identidad y el procedimiento previos del operador. | Inicio rápido con la plantilla disponible. Distribución y mantenimiento separados. |
| Debian Cloud fijada con NoCloud y VirtualBox | Compilación y SHA-512 fijados. Semilla del primer arranque y clave de host controladas por el aprovisionador. | Descarga inicial y conversión. Las siguientes ejecuciones reutilizan imagen y estado. |

Se adopta la segunda alternativa para Xalapa. El aprovisionamiento es imperativo y la configuración de los servicios sigue siendo declarativa en Ansible. El manifiesto privado conserva los UUID. Los cambios de hardware ajenos y los medios desconocidos detienen el borrado. Los paquetes Debian se resuelven contra los repositorios de la distribución y Compose fija los digests observados de Keycloak y PostgreSQL. La compatibilidad del núcleo con virtio es parte del arranque.

Fuentes consultadas: [compilación oficial de Debian Cloud](https://cloud.debian.org/images/cloud/trixie/20261209-2687/), [NoCloud](https://docs.cloud-init.io/en/26.1/reference/datasources/nocloud.html), [referencia de VBoxManage](https://docs.oracle.com/en/virtualization/virtualbox/7.2/user/vboxmanage.html).

Responsable de la decisión: Pamela Ruiz Guzmán, Integrante A. Firma y revisión humana por completar.


Los callbacks OIDC explícitos se aplican también al realm activo por la API de administración. Así, un cambio de FQDN puede reproducirse por Ansible y conservar el volumen, el secreto y las credenciales existentes. Se mantienen S256 y las URI exactas.

### Integración de diciembre

Se mantiene la CA interna y la federación por LDAPS. Los clientes reales se habilitan por origen HTTPS explícito y quedan sujetos a PKCE S256 y al flujo de navegador existente. La zona privada apex de correo requiere activación expresa porque BIND respondería autoritativamente también por los demás nombres de `litoralcafe.mx`. Los nombres de SSO y correo conservan sus zonas específicas y los de Azure bajo `sslip.io` se resuelven aparte. Véanse el [contrato OIDC](../integracion-oidc.md) y el [runbook](../runbook-xalapa.md).
