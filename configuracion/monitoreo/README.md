# Monitoreo (Integrante C) — rol `monitoreo`

Configura Zabbix 7.0 LTS en `hq-xal-mon01` (`10.10.1.12`): PostgreSQL, Zabbix
Server, frontend (Apache) y Zabbix Agent 2. Lo aplica `configuracion/monitoreo.yml`,
y dentro de `make up`, `configuracion/laboratorio_c.yml`.

| Archivo | Qué hace |
|---------|----------|
| `defaults/main.yml` | Versión, IP del servidor, nodos a registrar (`zabbix_monitored_hosts`), destinatario de alertas y servicios Windows que no alertan |
| `tasks/main.yml` | Paquetes, base de datos, servidor, frontend y agente local |
| `tasks/secretos.yml`, `tasks/bootstrap_admin.yml` | Lee `.secrets/monitoreo.yml` y fija la contraseña de `Admin` |
| `tasks/api.yml` | Por API (`community.zabbix`): registra los nodos con plantilla y grupo por sede, borra el host de fábrica `Zabbix server` y configura el correo (medio *Email* → `10.10.17.10:25`, acción *RAIZ alertas por correo*) |
| `files/validar_recuperar_monitoreo.sh` | Reinicia `postgresql`, `zabbix-server` o `zabbix-agent2` si están caídos |
| `notas-zabbix.md` | Notas de diseño |

Los agentes de los nodos los instala el rol `configuracion/agente_zabbix/`.
Operación, interfaz web y diagnóstico en vivo: `docs/runbook-laboratorio.md`
(§4–§6 y §10). Decisión de diseño: `docs/adr/ADR-C01-hipervisor-y-monitoreo.md`.
