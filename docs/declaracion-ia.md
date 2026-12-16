# Declaración de uso de fuentes e IA — parte del Integrante A

| Elemento | Origen | Verificación realizada |
|---|---|---|
| Estructura del repositorio, `Makefile`, `ansible.cfg`, inventario, `scripts/generar-secretos.sh` | Generado con asistencia de IA (Claude, Anthropic), 2026-11-17 | Sintaxis revisada (`ansible-playbook --syntax-check`, `bash -n`); generación y cifrado del Vault ejecutados. |
| Roles `pki` y `dns` | Generado con IA | Ejecutados dos veces contra BIND 9.18 real: segunda pasada sin cambios; consultas directas, inversas y de horizonte dividido comprobadas con `dig`. |
| Rol `directorio` | Generado con IA | Ejecutado contra OpenLDAP 2.6.10 real: idempotente; comprobados LDAPS, rechazo de anónimo y de binds sin TLS, `memberOf`, política de contraseñas, baja y expiración de temporales. |
| Rol `identidad` (Compose, realm, `kc_posconfig.py`) y parte OIDC/MFA de la validación | Generado con IA | Plantillas renderizadas y ejecución posterior contra Keycloak real. El 14 de diciembre se verificaron callbacks, SSO local y MFA. |
| Scripts de VM (`aprovisionamiento/lab/`) | Generado con IA | Sintaxis y ejecución en VirtualBox desde Debian Cloud, incluida una segunda aplicación de Ansible y destrucción por UUID. |
| Documentos de `docs/` | Redactados con IA a partir de la ficha maestra y del enunciado | Revisión del integrante: pendiente. |

La revisión académica y la decisión de integrar en la rama principal corresponden al equipo.


## Actualización del Integrante A, 14 de diciembre de 2026

Se usó Codex para comparar la rúbrica, las ramas de B, C y D y el PR #6, adaptar Ansible y el controlador de Xalapa, y registrar el resultado. Las comprobaciones iniciales de BIND, Agent 2 y plantillas se realizaron en Debian. Tras resolver el conflicto VT-x con autorización, se comprobó en VirtualBox el agente, el firewall, DNS, LDAPS y los clientes habilitados en Keycloak. Se observó SSO con el código de D en el invitado. Las capturas del informe proceden del terminal y del navegador del ensayo. El [estado](estado-xalapa.md) y la [matriz](matriz-xalapa.md) documentan lo observado y las dependencias externas.
