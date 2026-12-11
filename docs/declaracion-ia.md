# Declaración de uso de fuentes e IA — parte del Integrante A

| Elemento | Origen | Verificación realizada |
|---|---|---|
| Estructura del repositorio, `Makefile`, `ansible.cfg`, inventario, `scripts/generar-secretos.sh` | Generado con asistencia de IA (Claude, Anthropic), 2026-11-17 | Sintaxis revisada (`ansible-playbook --syntax-check`, `bash -n`); generación y cifrado del Vault ejecutados. |
| Roles `pki` y `dns` | Generado con IA | Ejecutados dos veces contra BIND 9.18 real: segunda pasada sin cambios; consultas directas, inversas y de horizonte dividido comprobadas con `dig`. |
| Rol `directorio` | Generado con IA | Ejecutado contra OpenLDAP 2.6.10 real: idempotente; comprobados LDAPS, rechazo de anónimo y de binds sin TLS, `memberOf`, política de contraseñas, baja y expiración de temporales. |
| Rol `identidad` (Compose, realm, `kc_posconfig.py`) y parte OIDC/MFA de la validación | Generado con IA | **Solo verificación estática**: plantillas renderizadas y JSON/YAML validados; el script se probó contra un servidor simulado, no contra Keycloak. **Pendiente: primera ejecución real en el laboratorio.** |
| Scripts de VM (`aprovisionamiento/lab/`) | Generado con IA | Solo `bash -n`. **Pendiente: ejecución real con VirtualBox.** |
| Documentos de `docs/` | Redactados con IA a partir de la ficha maestra y del enunciado | Revisión del integrante: pendiente. |

Pendiente del integrante antes de integrar a la rama principal: ejecutar `make crear` y `make validar` en el laboratorio, leer y poder explicar cada rol, y actualizar esta tabla con el resultado.


