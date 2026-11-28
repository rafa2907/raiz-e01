# ADR-002: Gestión de Configuración con Ansible

- **Estado:** Aceptado
- **Responsable:** Integrante D (Nube) — Rafael García Aguilar

## Contexto
Tras aprovisionar la VM Debian en Azure y las VMs del laboratorio (Debian 13 y Windows Server 2025), se requiere configurar firewall, WireGuard, Docker Compose, respaldos y servicios de forma idempotente.

## Opciones consideradas
1. **Ansible (GPLv3, sin agente, SSH/WinRM)**
2. **Puppet / OpenVox (requiere agente y servidor maestro)**
3. **Scripts Bash imperativos**

## Criterios de comparación
- **Idempotencia:** Ejecutar dos veces seguidas no debe provocar cambios ni errores.
- **Complejidad operativa:** Sin agentes previos en los nodos destino.
- **Soporte mixto:** Linux (SSH) y Windows Server 2025 (WinRM).

## Decisión
Se adopta **Ansible** con roles por servicio (`configuracion/portal/`) y secretos inyectados desde `.secrets/` fuera de Git.

## Consecuencias aceptadas
- Requiere Python y acceso SSH/WinRM desde el nodo de control.

## Fuentes consultadas
- Documentación oficial de Ansible (`docs.ansible.com`) y Actividad 8.1 del curso.
