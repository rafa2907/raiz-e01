# Evidencia revisada · Parte A · Xalapa e01

28 de noviembre de 2026, hora de Ciudad de México.

| Hito | Captura |
|---|---|
| Registro y arranque | [Inventario de VirtualBox](04-inventario.png), [consola del IdP](02-arranque-idp.png), [consola del cliente](03-arranque-cliente.png) |
| Hostname, red y SSH | [Sesión nueva de administración](05-idp-red-ssh.png) |
| OpenLDAP | [DNS y TLS desde el cliente](06-dns-ldaps.png), [bind y políticas](15-ldap-cliente.png), [ciclo de vida](16-ciclo-ldap.png) |
| Automatización | [Recap de la VM limpia y dos comprobaciones consecutivas](07-idempotencia.png) |
| Federación | [Lectura por API de la federación y grupos](14-federacion-grupos.png) |
| MFA | [Reto TOTP con campo vacío](08-mfa-reto.png), [sesión de administración](09-mfa-acceso.png) |
| Clientes OIDC | [Portal de laboratorio](10-oidc-portal-lab.png), [panel de laboratorio](11-oidc-panel-lab.png) |

El conjunto completo y las salidas con los códigos de retorno se conservan en
`~/Evidencias/raiz-xalapa/2026-11-28_20-03-49/` en el Acer. Las capturas de navegador muestran únicamente el contenido de las páginas y se revisaron antes de incorporarlas.

## Recuperación

- [Reinicio y 23 s hasta el primer acceso válido](18-recuperacion-rto.png)
- [Reto TOTP en la copia](12-recuperacion-reto.png) y [consola después del acceso](13-recuperacion-acceso.png)
- [Restauración del respaldo PostgreSQL en otra base](19-restauracion-pg.png)

## Ejecución del 11 de diciembre

[Registro compacto del aprovisionamiento, idempotencia, SSO, MFA, recuperación y limpieza](ciclo-2026-12-11.md). El registro incluye la continuación en VirtualBox, los UUID, Portal y Tienda con OIDC, y el tiempo de reconstrucción. Los resultados de diciembre se tomaron como texto de terminal. Las capturas anteriores corresponden al entorno de noviembre.

## Ejecución del 14 de diciembre

El [informe técnico](../../Informe-tecnico-evidencias-Xalapa.docx) contiene las capturas de la VM y el navegador. El primer `make xalapa-up` chocó con `VERR_VMX_IN_VMX_ROOT_MODE`. Tras el ajuste autorizado de KVM, el controlador construyó la VM desde la imagen Debian Cloud verificada y preparó SSH automáticamente.

| Comprobación | Resultado |
|---|---|
| Primera aplicación en VM limpia | `ok=82 changed=56 failed=0`. La tabla dedicada de nftables se añadió en una pasada por etiqueta dentro del mismo invitado. También se aplicaron los registros A del Portal y Tienda de laboratorio. |
| Segunda aplicación completa | `ok=81 changed=0 failed=0`. La posconfiguración de Keycloak informó «SIN CAMBIOS». |
| Validación | `ok=18 changed=0 failed=0 ignored=1`. Se comprobó DNS, Agent 2, LDAP, TLS y descubrimiento OIDC. El único timeout fue hacia `10.10.1.12:10051`. |
| Comprobación independiente | `pg_isready` indicó conexiones aceptadas. La API de Keycloak confirmó ambos clientes activos con Code y PKCE S256. El código real de D compartió una sesión LDAP con `uprueba` y la cuenta `mprueba` completó TOTP en una sesión nueva. |
| Limpiar | `make xalapa-destroy CONFIRMAR_BORRADO_VM=SI` retiró VM, VDI e ISO propios. `make estado SEDE=xalapa` devolvió «Sin recursos de Xalapa registrados». Los UUID de las tres VMs personales coincidieron. |

La prueba se ejecutó dentro del Acer, sin un servidor Zabbix disponible, sin la clave DKIM de B y sin recursos nuevos de Azure. Véanse los [resultados y dependencias](../../estado-xalapa.md#integración-revisada-el-14-de-diciembre-de-2026).
