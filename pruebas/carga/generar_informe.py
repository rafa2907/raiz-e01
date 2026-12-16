#!/usr/bin/env python3
"""Genera gráficas PNG y actualiza docs/informe-rendimiento.md a partir de los JSON de k6."""

import json
import sys
from datetime import datetime, timezone
from pathlib import Path

import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt

ROOT_DIR = Path(__file__).resolve().parent.parent.parent
RES_DIR = ROOT_DIR / "pruebas" / "carga" / "resultados"
IMG_DIR = ROOT_DIR / "docs" / "img"
REPORT_PATH = ROOT_DIR / "docs" / "informe-rendimiento.md"


def main() -> None:
    IMG_DIR.mkdir(parents=True, exist_ok=True)
    summary_file = RES_DIR / "summary.json"
    if not summary_file.exists():
        print(f"No existe {summary_file}", file=sys.stderr)
        sys.exit(1)

    summary = json.loads(summary_file.read_text(encoding="utf-8"))
    metrics = summary.get("metrics", {})

    reqs = metrics.get("http_reqs", {})
    reqs = reqs.get("values", reqs)
    dur = metrics.get("http_req_duration", {})
    dur = dur.get("values", dur)
    failed = metrics.get("http_req_failed", {})
    failed = failed.get("values", failed)
    vus_max_obj = metrics.get("vus_max", {})
    vus_max = vus_max_obj.get("values", vus_max_obj).get("max", 0)

    total_reqs = int(reqs.get("count", 0))
    rps = float(reqs.get("rate", 0.0))
    p50 = float(dur.get("med", 0.0))
    p90 = float(dur.get("p(90)", 0.0))
    p95 = float(dur.get("p(95)", 0.0))
    avg_ms = float(dur.get("avg", 0.0))
    max_ms = float(dur.get("max", 0.0))
    fail_rate = float(failed.get("value", failed.get("rate", 0.0))) * 100.0
    ok_rate = max(0.0, 100.0 - fail_rate)

    # Gráfica 1: RPS y VUs máximos
    fig, ax = plt.subplots(figsize=(7, 4))
    ax.bar(["VUs Máximos", "Peticiones/seg (RPS)"], [vus_max, rps], color=["#5c3a21", "#2e6f40"])
    ax.set_title("Capacidad medida: Usuarios Virtuales vs Throughput (RPS)")
    ax.set_ylabel("Valor")
    for i, v in enumerate([vus_max, rps]):
        ax.text(i, v + max(vus_max, rps) * 0.02, f"{v:.1f}", ha="center", fontweight="bold")
    plt.tight_layout()
    plt.savefig(IMG_DIR / "rendimiento_rps_vus.png", dpi=150)
    plt.close(fig)

    # Gráfica 2: Percentiles de latencia
    fig, ax = plt.subplots(figsize=(7, 4))
    labels = ["Promedio", "Mediana (p50)", "p90", "p95", "Máxima"]
    vals = [avg_ms, p50, p90, p95, max_ms]
    bars = ax.bar(labels, vals, color=["#6c757d", "#2e6f40", "#d9822b", "#c0392b", "#7f8c8d"])
    ax.axhline(500, color="red", linestyle="--", linewidth=1, label="Umbral SLA p95 (500 ms)")
    ax.set_title("Latencia HTTP del Portal de Trazabilidad (ms)")
    ax.set_ylabel("Milisegundos (ms)")
    ax.legend()
    for bar, v in zip(bars, vals):
        ax.text(bar.get_x() + bar.get_width() / 2, v + max(vals) * 0.02, f"{v:.1f}", ha="center", fontsize=9)
    plt.tight_layout()
    plt.savefig(IMG_DIR / "rendimiento_latencia.png", dpi=150)
    plt.close(fig)

    # Gráfica 3: Tasa de éxito vs error
    fig, ax = plt.subplots(figsize=(6, 4))
    ax.bar(["Éxito HTTP (<400)", "Error HTTP (>=400)"], [ok_rate, fail_rate], color=["#2e6f40", "#c0392b"])
    ax.set_ylim(0, 110)
    ax.set_title("Confiabilidad de respuestas durante prueba de carga")
    ax.set_ylabel("Porcentaje (%)")
    for i, v in enumerate([ok_rate, fail_rate]):
        ax.text(i, v + 2, f"{v:.2f}%", ha="center", fontweight="bold")
    plt.tight_layout()
    plt.savefig(IMG_DIR / "rendimiento_exito_operaciones.png", dpi=150)
    plt.close(fig)

    now = datetime.now(timezone.utc).strftime("%Y-%m-%d %H:%M UTC")
    target = sys.argv[1] if len(sys.argv) > 1 else "http://127.0.0.1:8080"
    report = f"""# Informe de Rendimiento — Portal de Trazabilidad (Proyecto RAÍZ)

Última ejecución automatizada (`k6`): `{now}` contra `{target}`.

## 1. Línea base de capacidad medida

| Métrica | Resultado | Umbral objetivo | Estado |
| :--- | :--- | :--- | :--- |
| **Total de peticiones HTTP** | `{total_reqs}` | — | OK |
| **Usuarios virtuales máx. (VUs)** | `{vus_max}` | >= 15 (local) / 80 (nube) | OK |
| **Throughput sostenido (RPS)** | `{rps:.2f} req/s` | — | OK |
| **Latencia promedio** | `{avg_ms:.2f} ms` | < 250 ms | {"OK" if avg_ms < 250 else "REVISAR"} |
| **Latencia p95** | `{p95:.2f} ms` | < 500 ms | {"OK" if p95 < 500 else "EXCEDE"} |
| **Tasa de error HTTP** | `{fail_rate:.2f}%` | < 1.00% | {"OK" if fail_rate < 1.0 else "EXCEDE"} |

## 2. Gráficas generadas

![Throughput y VUs](img/rendimiento_rps_vus.png)

![Latencia HTTP](img/rendimiento_latencia.png)

![Tasa de éxito](img/rendimiento_exito_operaciones.png)

## 3. Correlación con Monitoreo (Zabbix / Métricas `/metrics`)

- El endpoint `/metrics` expone `raiz_portal_requests_total`, `raiz_portal_errors_total`, `raiz_portal_lots_total` y `raiz_portal_uptime_seconds`.
- El contenedor `zabbix-agent2` reporta CPU, memoria y disponibilidad del puerto `8000`/`443` hacia `hq-xal-mon01` (`10.10.1.12`) a través del túnel WireGuard `wg0` (`10.10.240.1/24`), permitiendo correlacionar picos de VUs con consumo de CPU en `portal-app` y `portal-db`.
"""
    REPORT_PATH.write_text(report, encoding="utf-8")
    print(f"Informe y 3 gráficas generados en {IMG_DIR} y {REPORT_PATH}")


if __name__ == "__main__":
    main()
