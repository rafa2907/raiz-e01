# ADR-004: Nube Pública con Azure for Students

- **Estado:** Aceptado
- **Responsable:** Integrante D (Nube) — Rafael García Aguilar

## Contexto
El portal de trazabilidad debe estar disponible públicamente por HTTPS para el importador neerlandés y conectado de forma segura al laboratorio (`10.10.0.0/16`) sin traslapes de IP.

## Opciones consideradas
1. **Microsoft Azure for Students (IaaS VM `Standard_B1s` + Storage Account LRS)**
2. **AWS Academy**

## Criterios de comparación
- **Disponibilidad inmediata:** Suscripción educativa ya activa.
- **Costo estimado mensual:** `Standard_B1s` (~$7.59 USD/mes) + IP estática (~$3.60 USD/mes) + disco 30 GB (~$2.40 USD/mes) ≈ **$13.60 USD/mes** (cubierto por créditos educativos; costo real de laboratorio en 1–2 semanas < $5 USD y $0 tras `make destroy`).
- **Región y latencia:** `eastus` (~45–65 ms desde México).
- **Riesgo de dependencia:** Mitigado al empaquetar toda la aplicación en contenedores estándar (`compose.yaml`) y OpenTofu.

## Decisión
Se adopta **Azure for Students** en `eastus` con VNet `10.20.0.0/16` y destrucción automatizada mediante `make destroy`.

## Consecuencias aceptadas
- Uso de `sslip.io` + Caddy para HTTPS automático sin costo adicional de dominio DNS.

## Fuentes consultadas
- Calculadora de precios de Azure y Actividad 7.2 del curso.
