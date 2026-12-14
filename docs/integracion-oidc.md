# Guía de integración con el SSO (para Integrantes B, C y D)

## Datos del proveedor

| Dato | Valor |
|---|---|
| Emisor (issuer) | `https://sso.litoralcafe.mx/realms/litoralcafe` |
| Descubrimiento | `<emisor>/.well-known/openid-configuration` |
| Flujo | Authorization Code con PKCE (S256) |
| Scopes | `openid profile email` |
| Claims útiles | `preferred_username`, `email`, `groups` (lista de grupos LDAP) |
| IP interna del SSO | 10.10.1.11 (respuesta esperada del DNS interno) |
| CA a confiar | `pki/ca.crt` del estado privado de Xalapa en el nodo de control (el rol `base` la instala en cada nodo Debian) |

## Clientes

| Aplicación | client_id | URL registrada | Responsable |
|---|---|---|---|
| Portal de trazabilidad | `portal-trazabilidad` | `https://trazabilidad.litoralcafe.mx` | D |
| Tienda | `tienda` | `https://tienda.litoralcafe.mx` | D |
| Monitoreo | `monitoreo` | `https://hq-xal-mon01.int.litoralcafe.mx` | C |
| Webmail | `webmail` | `https://mail.litoralcafe.mx` | B |

- Cada responsable entrega el callback HTTPS exacto que usa su aplicación.
  Agrega la lista `redirect_uris` a su entrada en `oidc_clientes`
  (`inventario/group_vars/all/directorio.yml`). Para el cierre de sesión se
  puede registrar `post_logout_redirect_uris` con las URI exactas acordadas.
- Las nuevas importaciones mantienen deshabilitados los clientes sin callback
  confirmado. La validación de configuración exige HTTPS, URI sin comodines
  y PKCE S256 para los clientes con callback. Al aplicar un callback explícito, la posconfiguración también actualiza el cliente del realm existente por la API.
- El secreto de tu cliente se usa desde tus roles como `{{ vault_oidc_secretos['<client_id>'] }}`. No lo copies a ningún archivo del repositorio.
- Aplica la configuración con `make xalapa SEDE=xalapa`. El rol conserva el secreto del cliente y sincroniza las URI explícitas con el realm activo. Una lista `redirect_uris: []` explícita deshabilita el cliente; una entrada sin ese campo conserva el estado del cliente existente.

## Otros servicios que da HQ-XAL

| Necesidad | Cómo |
|---|---|
| Resolver nombres | Usa 10.10.1.11 como DNS. Para agregar un host, añádelo a `nodos` en `principal.yml`. |
| Bind LDAP (NAS, correo) | `ldaps://hq-xal-ldap01.int.litoralcafe.mx`, DN `uid=svc-<servicio>,ou=servicios,dc=litoralcafe,dc=mx`, secreto `{{ vault_ldap_svc['<servicio>'] }}`. El puerto 389 sin TLS rechaza contraseñas. |
| Certificado TLS para tu servicio | `include_role: {name: pki, tasks_from: emitir}` con `pki_nombre` y `pki_sans`; obtienes `pki/<nombre>.crt` y `.key` dentro del directorio de PKI en el nodo de control. |
| Nube (Integrante D) | El portal debe alcanzar 10.10.1.11:443 por la VPN y resolver `sso.litoralcafe.mx` hacia esa IP. |

## Cierre por integrante

| Integrante | Dato pendiente | Prueba de cierre conjunta |
|---|---|---|
| B | Resolver y ruta entre Coatepec y el IdP, soporte OIDC y callback exacto de webmail; destino protegido de respaldos | Registrar callback si hay soporte, abrir webmail después del portal en el mismo perfil y verificar usuario. Probar su bind dedicado por LDAPS si corresponde. Probar lectura de un respaldo sin exponer su contenido. |
| C | Gateway HQ, rutas de todas las sedes, filtros DNS/LDAPS/OIDC y URL del frontal de monitoreo | Desde otra sede, verificar ida y vuelta, A/PTR, DNS TCP y UDP, y TLS 636/443. Si el frontal admite OIDC definir su callback y probar reutilización de sesión. |
| D | Portal desplegado, ruta VPN a Xalapa, DNS privado, CA confiable y callback HTTPS del portal; identificar si tienda es el segundo servicio | Validar emisor desde el contenedor y el navegador, iniciar Authorization Code con PKCE S256, verificar grupos en la app y abrir el segundo servicio en el mismo perfil. |

## Validación de laboratorio

`lab-portal` y `lab-panel` son clientes públicos de laboratorio con Authorization Code y PKCE S256. Los callbacks exactos son `https://lab-portal.lab.litoralcafe.mx:8443/callback` y `https://lab-panel.lab.litoralcafe.mx:8444/callback`. El invitado `hq-xal-ws01` ejecuta dos instancias de `pruebas/oidc/app.py` con certificados de la CA interna y resuelve el emisor a `10.10.1.11`. Un navegador con la CA de laboratorio, conectado por SOCKS SSH al invitado, autenticó `uprueba` una vez y abrió la segunda aplicación en el mismo contexto sin otro formulario. El backend consultó el descubrimiento, intercambió el código por HTTPS y obtuvo el grupo `calidad-exportacion` mediante userinfo.

En `main`, el [portal del Integrante D](../contenedores/portal/app/main.py) incluye Authorization Code, state y PKCE S256. El inventario de ejemplo deja `oidc_enabled=false`. D debe habilitarlo para el despliegue autorizado, acordar callback HTTPS exacto, comprobar conectividad VPN, resolución y confianza de CA en navegador y backend, y validar el portal real. B y C deben identificar la aplicación y el protocolo de integración donde corresponda.


## Continuación en VirtualBox

Se reutilizaron `portal-app` y `portal-db` del [Compose de D](../contenedores/portal/compose.yaml) en la VM de Xalapa. Un proxy temporal en la VM sirvió los dos nombres de verificación por TLS con la CA interna. Se suministraron secretos desde Vault, `OIDC_ENABLED=true` y `OIDC_DEMO_FALLBACK=false`. Se configuraron estos callbacks explícitos mediante Ansible en el realm que ya existía.

| Cliente | Callback verificado |
|---|---|
| `portal-trazabilidad` | `https://trazabilidad.lab.litoralcafe.mx/auth/callback` |
| `tienda` | `https://tienda.lab.litoralcafe.mx/tienda/callback` |

`uprueba` abrió el portal y luego Tienda con la misma sesión de Keycloak. Se observó el callback de cada cliente y `code_challenge_method=S256`. `mprueba` completó su primer TOTP. Las dos aplicaciones tienen nombres y clientes OIDC distintos y comparten el despliegue FastAPI. El ensayo fue local, sin la URL pública ni la conexión por VPN. Para el cierre, D debe proporcionar el nuevo despliegue público, DNS y CA verificables, callbacks exactos y una ruta de ida y vuelta hacia el emisor interno.

## Configuración de los clientes reales

En `origin/main` (`87a6c8d`), Azure calcula los dominios `trazabilidad.<IP con guiones>.sslip.io` y `tienda.<IP con guiones>.sslip.io` en `aprovisionamiento/nube/outputs.tf`. Usa los *outputs* HTTPS del despliegue vigente. Un cambio de IP requiere actualizar los dos orígenes y volver a aplicar Ansible. El emisor debe ser `https://sso.litoralcafe.mx/realms/litoralcafe`, resoluble y accesible por TLS tanto desde el navegador como desde el backend.

En el archivo privado indicado por `XALAPA_VARS_FILE`, define `idp_oidc_produccion: true` y asigna los *outputs* reales a `idp_portal_origen` e `idp_tienda_origen`. Usa solo esquema, host y puerto HTTPS si aplica. Un origen vacío deja su cliente deshabilitado.

| ID | Callback | Web Origin |
|---|---|---|
| `portal-trazabilidad` | `<idp_portal_origen>/auth/callback` | `idp_portal_origen` |
| `tienda` | `<idp_tienda_origen>/tienda/callback` | `idp_tienda_origen` |

Los clientes usan Authorization Code, PKCE S256 y secretos distintos de `vault_oidc_secretos`. Entrega los secretos a D por el canal privado del equipo. D debe inyectarlos en `OIDC_CLIENT_SECRET` y `OIDC_TIENDA_CLIENT_SECRET`, cargar la CA de Xalapa en `OIDC_CA_BUNDLE`, habilitar `OIDC_ENABLED` y desactivar `OIDC_DEMO_FALLBACK`. Su inventario de ejemplo aún declara `oidc_enabled=false`, y la plantilla fuerza el fallback a `true`. Las variables `OIDC_CLIENT_ID`, `OIDC_TIENDA_CLIENT_ID`, `OIDC_REDIRECT_URI`, `OIDC_TIENDA_REDIRECT_URI` y `OIDC_ISSUER_URL` deben coincidir con el contrato anterior.

Este perfil deshabilita los clientes de prueba y omite la prueba de concesión directa en `make validar SEDE=xalapa`. La aceptación de producción requiere comprobar desde el navegador ambos callbacks HTTPS con una sola sesión LDAP y el reto TOTP de una cuenta administrativa. La prueba local existente se describe en la sección anterior.


En la prueba del 14 de diciembre se aplicó ese perfil dentro de la VM VirtualBox. Los orígenes locales fueron `https://trazabilidad.lab.litoralcafe.mx:9443` y `https://tienda.lab.litoralcafe.mx:9443`. La API de Keycloak confirmó clientes activos, callbacks y orígenes exactos. El navegador validó la CA de Xalapa, observó PKCE S256 y abrió ambas aplicaciones con una sola autenticación LDAP de `uprueba`. El código real de D se desplegó sin tocar sus archivos en Git, con `OIDC_ENABLED=true` y `OIDC_DEMO_FALLBACK=false` en el entorno temporal. El envío al formulario de acceso local recibió 403. La cuenta administrativa de prueba `mprueba` completó el enrolamiento y respondió al reto TOTP en una nueva sesión.
