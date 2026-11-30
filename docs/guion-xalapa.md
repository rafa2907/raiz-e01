# Guion continuo de la demostración de Xalapa

Ensayar primero en un entorno limpio de despliegue y reservar un cliente ya
conectado a `raiz-lan`. Preparar credenciales fuera de cámara. Para evitar
mostrar secretos, usar formularios con campos enmascarados, enrolar TOTP
previamente y ocultar la barra de URL en pantallas con parámetros OIDC. No
mostrar las herramientas de red del navegador ni la respuesta del token.
La grabación final del equipo se entrega sin cortes.

1. Mostrar inventario, plantilla, destino ausente y commit. Activar el entorno
   de Ansible y ejecutar `make crear`. Mostrar la VM, las dos NIC y SSH.
2. Ejecutar exactamente `make crear` con el mismo entorno. Mostrar el resumen
   completo y si hubo cambios, fallos o nodos inaccesibles.
3. En el cliente, mostrar DNS A y PTR, cadena de confianza y consulta LDAPS.
   En Keycloak, mostrar la federación en solo lectura y los grupos del usuario.
4. Iniciar con una cuenta administrativa de prueba ya enrolada. Mostrar el
   reto antes de cargar el código y el acceso al panel después de completarlo.
5. En un perfil limpio de navegador, iniciar como usuario LDAP de prueba en
   el portal y abrir el segundo servicio en el mismo perfil. Mostrar el
   usuario activo en ambas aplicaciones y registrar si fueron servicios reales
   o clientes de laboratorio.
6. Abrir el cronómetro y provocar una falla reversible en la copia. Registrar
   detección, restauración y primer acceso válido. Verificar clientes,
   federación y OTP. Informar el tiempo medido y compararlo con 15 minutos.

Estado de ejecución y evidencias disponibles en la [matriz](matriz-xalapa.md).

En el ensayo del Acer el reinicio tomó 23 segundos desde detección hasta acceso administrativo con TOTP. Comparar con 10 minutos de objetivo y explicar que la copia y el cliente estaban preparados. Para mostrar restauración de datos, abrir solo las consultas del ensayo PostgreSQL. Usar el tramo en la grabación continua que preparará el equipo.
