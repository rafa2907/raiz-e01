# ADR-001: Aprovisionamiento de Infraestructura con OpenTofu

- **Estado:** Aceptado
- **Responsable:** Integrante D (Nube) — Rafael García Aguilar

## Contexto
El proyecto RAÍZ requiere aprovisionar y destruir de forma reproducible la infraestructura de nube pública (`10.20.0.0/16`) y convivir con herramientas de laboratorio on-premise, evitando intervención manual y bloqueos por licenciamiento restrictivo.

## Opciones consideradas
1. **OpenTofu (>= 1.6, licencia MPL 2.0)**
2. **Terraform (BUSL 1.1 desde v1.6)**
3. **Azure Bicep (propietario de Azure, sin estado local ni soporte multi-nube)**

## Criterios de comparación
- **Modelo y estado:** Declarativo con archivo de estado explícito para garantizar `destroy` limpio.
- **Licencia y gobernanza:** Open source bajo Linux Foundation / CNCF (MPL 2.0) frente a BUSL 1.1.
- **Alcance:** Soporta Azure (`hashicorp/azurerm`) y también proveedores locales (`lxc/incus`, `libvirt`).

## Decisión
Se adopta **OpenTofu** como herramienta única de aprovisionamiento declarativo en HCL.

## Consecuencias aceptadas
- El archivo `terraform.tfstate` debe excluirse de Git (`.gitignore`) y mantenerse local o en backend cifrado.

## Fuentes consultadas
- Documentación oficial de OpenTofu (`opentofu.org`) y Actividad 8.1 del curso.
