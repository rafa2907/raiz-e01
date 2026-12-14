# Matriz de aceptación · Parte A · Xalapa e01

## Evidencia histórica del 28 de noviembre de 2026

| Punto | Implementación | Prueba y resultado observado | Evidencia | Pendiente |
|---|---|---|---|---|
| 1. OpenLDAP | Debian/slapd, árbol de OUs, grupos, cuentas técnicas y políticas como código. | Los cinco binds técnicos y la lectura de OU y `memberOf` respondieron correctamente. La escritura como `svc-keycloak` devolvió 50. `cprueba` cambió atributos y grupo, y se dio de baja. `tmp-verifica` expiró. Ambos binds finales devolvieron 49. | [Ciclo de vida](evidencias/xalapa/16-ciclo-ldap.png), [consulta autenticada](evidencias/xalapa/15-ldap-cliente.png) | B debe comprobar los binds de sus servicios cuando tengan ruta. |
| 2. Keycloak | Keycloak 26.8.2 y PostgreSQL 17.12 en Compose, TLS de la CA interna. | PostgreSQL healthy, emisor HTTPS esperado, SAN y cadena válidos desde la VM y el cliente. | [Ficha as-built](as-built-xalapa.md), [validación cliente](evidencias/xalapa/15-ldap-cliente.png) | Acordar política de actualización y respaldo con el equipo. |
| 3. Federación | LDAPS `READ_ONLY`, `svc-keycloak`, mapper de atributos y grupos. | API mostró origen LDAP, correo y grupo `calidad-exportacion` de `uprueba`. El usuario fue creado por Ansible y se autenticó en Keycloak. | [Federación y grupos](evidencias/xalapa/14-federacion-grupos.png) | Integrar las cuentas de servicio de B, C y D según su solicitud. |
| 4. MFA y SSO | Flujo obligatorio por rol `admin-infra` de `ti`. | Navegador nuevo: contraseña de `mprueba` aceptada, reto TOTP y acceso al realm completado. Se comprobó el rechazo administrativo de acceso directo por contraseña. | [Reto](evidencias/xalapa/08-mfa-reto.png), [consola](evidencias/xalapa/09-mfa-acceso.png) | Mantener enrolamiento, baja y recuperación de segundo factor según la política. |
| 5. DNS y TLS | BIND9 interno con A/PTR, zona de SSO y salida 53 TCP/UDP; servicio LDAPS. | Desde `hq-xal-ws01`: A, PTR y SSO correctos en UDP y TCP, DNS efectivo y cadena TLS/nombre válidos. Bind LDAPS exitoso, anónimo 48, bind sin TLS 13. | [DNS y TLS](evidencias/xalapa/06-dns-ldaps.png), [bind y políticas](evidencias/xalapa/15-ldap-cliente.png) | C debe habilitar la ruta intersedes y verificar delegación AD. |
| 6. Automatización | Objetivos Make de VM, Vault, Ansible y validación; recursos del equipo se mantienen accesibles mediante sus objetivos. | VM limpia: `ok=87 changed=50 unreachable=0 failed=0`. Dos pasadas consecutivas: `ok=83 changed=0 unreachable=0 failed=0` en cada una. Identidad VM, configuración, CA, certificados y Vault coincidentes. | [Recaps](evidencias/xalapa/07-idempotencia.png) | Repetir validación integrada cuando B, C y D aporten sus servicios. |
| 7. OIDC | Dos clientes aislados, callbacks exactos y Code + PKCE S256. | `uprueba` inició el portal de laboratorio; el panel abrió en el mismo contexto sin pedir otra contraseña. Los dos backends verificaron identidad y grupos por HTTPS. | [Portal](evidencias/xalapa/10-oidc-portal-lab.png), [panel](evidencias/xalapa/11-oidc-panel-lab.png), [guía](integracion-oidc.md) | D confirma callback/VPN/CA y S256 para el portal real. B y C identifican aplicaciones y callbacks. |
| 8. Recuperación | Ensayo de reinicio en copia aislada; respaldo cifrado de PostgreSQL y LDAP con lectura comprobada. | HTTPS a los 16 s y acceso administrativo con TOTP a los 23 s (objetivo: 10 min). Restauración PostgreSQL a otra base con realm, federación, clientes, grupos y una credencial TOTP de prueba. | [RTO](evidencias/xalapa/18-recuperacion-rto.png), [restauración PostgreSQL](evidencias/xalapa/19-restauracion-pg.png), [runbook](runbook-xalapa.md) | Reconstrucción destructiva del volumen y restauración integral desde archivos quedan pendientes. |

## Validación del 11 de diciembre de 2026

| Requisito | Estado | Evidencia de diciembre |
|---|---|---|
| DNS, LDAPS, federación y MFA | Cumplido y verificado en Xalapa | Zonas cargadas, 34 entradas LDAP, usuario federado con grupos, contraseña sola rechazada y TOTP completado. |
| U5 y U7, portal real con segundo servicio | Parcialmente verificado | Las implementaciones del portal y Tienda de D compartieron sesión por OIDC PKCE sobre TLS en el invitado de VirtualBox. Queda el portal público y su conexión con Xalapa. |
| U6, Debian y contenedores | Parcialmente verificado | Creación y arranque verificados en VirtualBox. Debian 13.8 y dos contenedores de identidad. Se observaron cinco contenedores durante el ensayo independiente del portal local. Windows 2025 sigue pendiente. |
| U8, creación, idempotencia y destrucción | Parcialmente verificado | Punto de entrada completo de Xalapa repetido con cero cambios, UUID y secretos estables. Se comprobaron las dos limpiezas. Ciclo integral pendiente. |
| U1, monitoreo integral | Bloqueado por dependencia externa | Sin tablero integral ni alerta de este ciclo. |
| Recuperación | Parcialmente verificado | Reconstrucción completa de Xalapa medida: 406.8 s en VirtualBox. El ensayo anterior midió reinicios, contenedores y restauraciones aisladas. Falta restaurar un respaldo externo. |

[Procedimiento vigente](xalapa.md) · [Registro de diciembre](evidencias/xalapa/ciclo-2026-12-11.md).

El juego completo de evidencias locales se conserva en
`~/Evidencias/raiz-xalapa/2026-11-28_20-03-49/`.
[Selección revisada](evidencias/xalapa/README.md).

## Correcciones del 14 de diciembre

| Requisito | Evidencia nueva | Aceptación pendiente |
|---|---|---|
| U1, agente de Xalapa | Agent 2 activo y habilitado en VirtualBox, `agent.ping=1` y escucha en `10.10.1.11:10050`. nftables rechazó un origen ajeno. | C debe ejecutar el alta, asociar la plantilla y confirmar métricas y estado verde. `10.10.1.12:10051` no respondió en este laboratorio. |
| U3, DNS de correo | BIND cargó las zonas del invitado. Consultas a `10.10.1.11` confirmaron A, PTR, MX, SPF y DMARC y resolvieron LDAP, SSO, Portal y Tienda en la vista de laboratorio. | TXT público DKIM de B, acuerdo sobre la zona interna y prueba entre sedes. |
| U7, OIDC de producción | Ambos clientes activos en la API real de Keycloak con callbacks exactos. En el código real de D, `uprueba` abrió Portal y Tienda con una sola sesión LDAP, PKCE S256 y la CA de Xalapa. | D debe aportar orígenes públicos definitivos, ruta VPN y confianza de CA y repetir la prueba fuera del laboratorio. |
| U8, ciclo de vida | VM limpia en VirtualBox. Segunda aplicación `ok=81 changed=0 failed=0` y validación `ok=18 failed=0 ignored=1`. VM, VDI e ISO retirados y UUID personales cotejados. | El único timeout fue al servidor Zabbix ausente. La delegación a `make up` y `make destroy` del equipo queda propuesta. |
