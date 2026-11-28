# ADR-003: Contenerización con Docker Compose y Podman Compose

- **Estado:** Aceptado
- **Responsable:** Integrante D (Nube) — Rafael García Aguilar

## Contexto
El portal de trazabilidad de lotes requiere PostgreSQL 16, aplicación FastAPI, proxy inverso HTTPS (Caddy) y agente de monitoreo (Zabbix Agent 2) con aislamiento de red y reconstrucción rápida.

## Opciones consideradas
1. **Docker Compose / Podman Compose (especificación Compose estándar)**
2. **k3s (Kubernetes ligero)**
3. **Instalación directa en el sistema operativo**

## Criterios de comparación
- **Portabilidad:** Mismo `compose.yaml` funciona en local con `podman-compose` rootless y en Azure con `docker compose`.
- **Curva y RTO:** Reconstrucción completa en menos de 2 minutos sin sobrecarga de plano de control Kubernetes.

## Decisión
Se adopta **Docker Compose / Podman Compose** con redes separadas (`frontend_net` y `backend_net`) e imágenes calificadas (`docker.io/...`).

## Consecuencias aceptadas
- La base de datos corre en un único contenedor con volumen persistente `portal_pgdata` y respaldos automáticos `pg_dump`.

## Fuentes consultadas
- Documentación de Docker Compose y Podman (`podman.io`), Taller Guiado Unidad 6.
