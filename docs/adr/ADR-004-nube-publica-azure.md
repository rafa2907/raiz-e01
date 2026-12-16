# ADR-004: Nube Pública con Azure for Students

- **Estado:** Aceptado
- **Responsable:** Integrante D (Nube) — Rafael García Aguilar

## Contexto
El portal de trazabilidad debe estar disponible públicamente por HTTPS para el importador neerlandés y conectado de forma segura al laboratorio (`10.10.0.0/16`) sin traslapes de IP.

## Opciones consideradas
1. **Microsoft Azure for Students (IaaS VM `Standard_B2als_v2` + Storage Account LRS; `Standard_B1s` descartada por política)**
2. **AWS Academy**

## Criterios de comparación
- **Disponibilidad inmediata:** Suscripción educativa ya activa (`Azure for Students`).
- **Política de regiones:** La suscripción restringe despliegues a `northcentralus`, `chilecentral`, `belgiumcentral`, `norwayeast` y `swedencentral`; se elige **`northcentralus`** por menor latencia desde México.
- **Tamaño e imagen:** `Standard_B2als_v2` (2 vCPU, 4 GB RAM, x64) sin restricciones en la región, ejecutando **Debian 13 (`Debian:debian-13:13-gen2:latest`)** alineado con la Ficha Maestra v2.0.
- **Costo estimado mensual:** `Standard_B2als_v2` (~$15–20 USD/mes) + IP estática (~$3.60 USD/mes) + disco 30 GB (~$2.40 USD/mes) ≈ **$21–26 USD/mes** (cubierto por créditos educativos; costo real en 1–2 semanas < $8 USD y $0 tras `make destroy`).
- **Riesgo de dependencia:** Mitigado al empaquetar toda la aplicación en contenedores estándar (`compose.yaml`) y OpenTofu.

## Decisión
Se adopta **Azure for Students** en `northcentralus` (`Standard_B2als_v2`, Debian 13) con VNet `10.20.0.0/16` y destrucción automatizada mediante `make nube-destroy`.

## Consecuencias aceptadas
- Uso de `sslip.io` + Caddy para HTTPS automático sin costo adicional de dominio DNS.

## Fuentes consultadas
- Calculadora de precios de Azure y Actividad 7.2 del curso.
