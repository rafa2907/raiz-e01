# Informe de Rendimiento — Portal de Trazabilidad (Proyecto RAÍZ)

Última ejecución automatizada (`k6`): `2026-12-14 22:48 UTC` contra `https://trazabilidad.52-237-174-120.sslip.io`.

## 1. Línea base de capacidad medida

| Métrica | Resultado | Umbral objetivo | Estado |
| :--- | :--- | :--- | :--- |
| **Total de peticiones HTTP** | `21786` | — | OK |
| **Usuarios virtuales máx. (VUs)** | `80` | >= 15 (local) / 80 (nube) | OK |
| **Throughput sostenido (RPS)** | `180.65 req/s` | — | OK |
| **Latencia promedio** | `102.83 ms` | < 250 ms | OK |
| **Latencia p95** | `162.10 ms` | < 500 ms | OK |
| **Tasa de error HTTP** | `0.00%` | < 1.00% | OK |

## 2. Gráficas generadas

![Throughput y VUs](img/rendimiento_rps_vus.png)

![Latencia HTTP](img/rendimiento_latencia.png)

![Tasa de éxito](img/rendimiento_exito_operaciones.png)

## 3. Correlación con Monitoreo (Zabbix / Métricas `/metrics`)

- El endpoint `/metrics` expone `raiz_portal_requests_total`, `raiz_portal_errors_total`, `raiz_portal_lots_total` y `raiz_portal_uptime_seconds`.
- El contenedor `zabbix-agent2` reporta CPU, memoria y disponibilidad del puerto `8000`/`443` hacia `hq-xal-mon01` (`10.10.1.12`) a través del túnel WireGuard `wg0` (`10.10.240.1/24`), permitiendo correlacionar picos de VUs con consumo de CPU en `portal-app` y `portal-db`.
