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

## Continuación del 28 de noviembre de 2026

Fuentes de requisitos: *Proyecto Integrador Final — RAÍZ como Código*,
apartados 5, 7 y 8, y *Ficha Maestra del Caso RAÍZ v2*, apartados 6.3–6.5,
ambos proporcionados por el equipo. Fuente de implementación: archivos locales
del proyecto y configuración registrada de VirtualBox.

Codex asistió en el diagnóstico, ajustes al punto de entrada y validación,
documentación y pruebas estáticas. Se ejecutaron la comprobación de sintaxis,
la lectura del inventario y una prueba de cifrado y conservación de Vault en
una copia temporal. Dos intentos de despliegue se detuvieron antes del arranque.
El [estado](estado-xalapa.md) distingue pruebas locales y despliegue pendiente.

En la reanudación, Codex asistió en el diagnóstico de acceso, las guardas de
destrucción, los callbacks exactos, las pruebas del cliente y la documentación.
Los casos de UUID se ejercitaron con una salida de VirtualBox simulada y las
pruebas de servicio siguen pendientes. El ensayo local de Ansible para PKI
no pudo iniciar el servidor RPC.


## Retoma e01

Se contrastaron la consigna del Proyecto Integrador Final y la Ficha Maestra v2.0 con el repositorio del equipo y las salidas locales de VirtualBox, Debian, Ansible, BIND, OpenLDAP y Keycloak. El parche histórico se revisó contra el árbol previo y el checkout del equipo. Se usó asistencia de IA para integrar las piezas de Xalapa, ajustar clonado y red, elaborar el cliente de prueba OIDC y organizar la documentación. Cada conclusión de aceptación se verificó en el laboratorio por comandos o navegador. Los recaps, los resultados de LDAP y las capturas proceden de la ejecución. La IA no generó las capturas.


## Sesión del 11 de diciembre de 2026

Se usó OpenAI Codex para revisar el PDF oficial y los árboles Git, sustituir el clon por Debian Cloud y NoCloud, automatizar el registro de UUID, adaptar el inventario y ejecutar pruebas de alcance, identidad, recuperación y limpieza. Las fuentes primarias de aprovisionamiento fueron el [manifiesto Debian Cloud](https://cloud.debian.org/images/cloud/trixie/20261209-2687/SHA512SUMS), [NoCloud](https://docs.cloud-init.io/en/26.1/reference/datasources/nocloud.html) y [VBoxManage](https://docs.oracle.com/en/virtualization/virtualbox/7.2/user/vboxmanage.html). Se reutilizaron los roles Ansible, los clientes de laboratorio y capturas históricas revisadas de Xalapa.

Los cambios se comprobaron con lectura de inventario, sintaxis, el invitado real y Gitleaks. La ejecución de servicios usó QEMU/KVM tras el conflicto de VT-x en VirtualBox. El [registro de evidencia](evidencias/xalapa/ciclo-2026-12-11.md) documenta qué pruebas pasaron y qué dependencias quedaron pendientes. La revisión académica y las firmas corresponden a sus responsables.


En la continuación del 11 de diciembre, Codex asistió con el diagnóstico de VT-x, el procedimiento reversible autorizado, las pruebas de entrada completa, la sincronización de callbacks en el realm existente y la medición de reconstrucción. Para verificar OIDC se reutilizaron el portal y Tienda del Integrante D y se comprobó TLS, PKCE, sesión y TOTP sin modificar sus archivos. El registro mantiene separados el primer ensayo con QEMU/KVM y las pruebas posteriores en VirtualBox.
