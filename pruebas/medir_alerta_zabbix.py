#!/usr/bin/env python3
"""Mide tiempos de detección, notificación y recuperación de Zabbix en el lab.

  python3 pruebas/medir_alerta_zabbix.py estado
      Hosts y disponibilidad, problemas abiertos, medio Email, acciones y si
      sigue el host de fábrica "Zabbix server". Solo lectura.

  python3 pruebas/medir_alerta_zabbix.py prueba ben-hua-srv01 [--modo servicio|vm]
      1. Detiene Zabbix Agent 2 (modo servicio) o apaga la VM con ACPI (modo vm)
         y anota T0.
      2. Espera el problema "Zabbix agent is not available"      -> a) T0 -> Problem
      3. Espera el alert de Zabbix (enviado al relay)            -> Problem -> envío SMTP
         y el correo en /home/rsolis/Maildir de ben-coa-mail01   -> b) Problem -> buzón
      4. Vuelve a levantar el agente/VM, anota T2 y espera la
         recuperación y su correo                                -> c) T2 -> Resolved
      Guarda el resultado en pruebas/resultados/zabbix_tiempos_<host>_<fecha>.json.

Requiere el laboratorio levantado (make up): API en 127.0.0.1:18012 y, para el
buzón, el inventario de Coatepec con su known_hosts (.secrets/lab/).
Todas las marcas de tiempo son epoch UTC en el reloj de hq-xal-mon01 (el de
Zabbix). T0 y T2 se toman en el anfitrión y se corrigen con el desfase medido
contra hq-xal-mon01 al empezar (el anfitrión puede no tener NTP). El buzón
usa el reloj de ben-coa-mail01, que sincroniza por NTP igual que mon01.
"""
import argparse
import datetime
import json
import os
import shlex
import subprocess
import sys
import time
import urllib.request
from pathlib import Path

RAIZ = Path(__file__).resolve().parents[1]
API = os.environ.get("RAIZ_ZBX_API", "http://127.0.0.1:18012/zabbix/api_jsonrpc.php")
INV_C = RAIZ / "configuracion/inventarios/integrante_c.yml"
INV_COA = RAIZ / "configuracion/inventarios/coatepec_lab.yml"
BUZON = os.environ.get("RAIZ_BUZON", "/home/rsolis/Maildir")
TRIGGER = "Zabbix agent is not available"
WINDOWS = {"ben-cor-dc01"}
PERMITIDOS = {"ben-hua-srv01", "ben-cor-dc01"}


def clave_admin():
    for linea in (RAIZ / ".secrets/monitoreo.yml").read_text().splitlines():
        if linea.startswith("zabbix_admin_password:"):
            return linea.split(":", 1)[1].strip().strip("'\"")
    raise SystemExit("No encontré zabbix_admin_password en .secrets/monitoreo.yml")


class Zabbix:
    def __init__(self):
        self.token = None
        self.token = self.llamar("user.login", {"username": "Admin", "password": clave_admin()})

    def llamar(self, metodo, params):
        cabeceras = {"Content-Type": "application/json-rpc"}
        if self.token and metodo != "apiinfo.version":
            cabeceras["Authorization"] = f"Bearer {self.token}"
        cuerpo = json.dumps({"jsonrpc": "2.0", "method": metodo, "params": params, "id": 1}).encode()
        with urllib.request.urlopen(urllib.request.Request(API, cuerpo, cabeceras), timeout=20) as r:
            datos = json.load(r)
        if "error" in datos:
            raise SystemExit(f"API {metodo}: {datos['error']}")
        return datos["result"]

    def cerrar(self):
        self.llamar("user.logout", [])


def ansible(inventario, host, modulo, argumentos, become=False):
    cmd = ["ansible", "-i", str(inventario), host, "-m", modulo, "-a", argumentos, "-o"]
    if become:
        cmd.append("-b")
    entorno = dict(os.environ, ANSIBLE_CONFIG=str(RAIZ / "configuracion/ansible.cfg"))
    r = subprocess.run(cmd, cwd=RAIZ, env=entorno, capture_output=True, text=True)
    if r.returncode != 0:
        raise SystemExit(f"Falló: {shlex.join(cmd)}\n{r.stdout}{r.stderr}")
    return r.stdout


def desfase_mon01():
    """Segundos que hq-xal-mon01 va por delante del anfitrión (punto medio del ida y vuelta)."""
    antes = time.time()
    salida = ansible(INV_C, "hq-xal-mon01", "ansible.builtin.command", "date -u +%s.%N")
    despues = time.time()
    remoto = float(salida.split("(stdout)", 1)[-1].strip().split()[-1])
    return round(remoto - (antes + despues) / 2, 1)


def hora(t):
    return datetime.datetime.fromtimestamp(float(t)).strftime("%H:%M:%S.%f")[:-3]


def esperar(descripcion, funcion, limite_s, cada_s=2):
    inicio = time.time()
    while time.time() - inicio < limite_s:
        valor = funcion()
        if valor:
            return valor
        print(f"\r  esperando {descripcion}... {int(time.time() - inicio)} s", end="", flush=True)
        time.sleep(cada_s)
    print()
    raise SystemExit(f"Tiempo agotado ({limite_s} s) esperando {descripcion}")


def estado():
    z = Zabbix()
    disp = {"0": "desconocido", "1": "VERDE", "2": "ROJO"}
    print(f"Zabbix {z.llamar('apiinfo.version', {})} en {API}\n\nHosts:")
    hosts = z.llamar("host.get", {"output": ["host", "status"], "selectInterfaces": ["ip", "available"],
                                   "selectHostGroups": ["name"]})
    for h in sorted(hosts, key=lambda x: x["host"]):
        iface = h["interfaces"][0] if h["interfaces"] else {"ip": "-", "available": "0"}
        grupos = ",".join(g["name"] for g in h["hostgroups"])
        print(f"  {h['host']:16} {iface['ip']:13} {disp[iface['available']]:11} {grupos}")
    fabrica = [h for h in hosts if h["host"] == "Zabbix server"]
    print(f"\nHost de fábrica 'Zabbix server': {'SIGUE (P2 no aplicado)' if fabrica else 'eliminado'}")
    medios = z.llamar("mediatype.get", {"output": ["name", "status", "smtp_server", "smtp_email"],
                                         "filter": {"name": "Email"}})
    for m in medios:
        print(f"Medio Email: {'habilitado' if m['status'] == '0' else 'DESHABILITADO'} "
              f"-> {m['smtp_server']} desde {m['smtp_email']}")
    admin = z.llamar("user.get", {"output": ["username"], "filter": {"username": "Admin"},
                                   "selectMedias": ["sendto", "active"]})
    print(f"Correo de Admin: {[m['sendto'] for m in admin[0]['medias']] if admin else '-'}")
    acciones = z.llamar("action.get", {"output": ["name", "status"], "filter": {"eventsource": 0}})
    print("Acciones de disparadores:", ", ".join(
        f"{a['name']} ({'activa' if a['status'] == '0' else 'inactiva'})" for a in acciones))
    problemas = z.llamar("problem.get", {"output": ["name", "clock", "severity"],
                                          "recent": False, "sortfield": ["eventid"], "sortorder": "DESC"})
    print(f"\nProblemas abiertos: {len(problemas)}")
    for p in problemas[:20]:
        print(f"  {hora(p['clock'])}  sev={p['severity']}  {p['name']}")
    z.cerrar()


# Se ejecuta en ben-coa-mail01: Zabbix envía el cuerpo en base64, así que se
# decodifica cada mensaje antes de buscar el host.
LEER_BUZON = r"""
import email, os, sys
buzon, desde, host = sys.argv[1], float(sys.argv[2]), sys.argv[3]
for sub in ("new", "cur"):
    d = os.path.join(buzon, sub)
    for n in (os.listdir(d) if os.path.isdir(d) else []):
        f = os.path.join(d, n)
        t = os.path.getmtime(f)
        if t < desde:
            continue
        with open(f, "rb") as fh:
            m = email.message_from_binary_file(fh)
        texto = "".join((p.get_payload(decode=True) or b"").decode("utf-8", "replace")
                        for p in m.walk() if not p.is_multipart())
        if host in texto or host in str(m.get("Subject", "")):
            print("%s|%s" % (t, m.get("Subject", "").replace("\n", " ")))
"""


def correos(host, desde):
    """Correos del buzón que mencionan el host, modificados después de 'desde'."""
    script = (f"python3 -c {shlex.quote(LEER_BUZON)} {shlex.quote(BUZON)} {desde} {shlex.quote(host)}")
    salida = ansible(INV_COA, "ben-coa-mail01", "ansible.builtin.shell", script, become=True)
    texto = salida.split("(stdout)", 1)[-1].replace("\\n", "\n")
    resultado = []
    for linea in texto.splitlines():
        if "|" in linea:
            t, asunto = linea.strip().split("|", 1)
            try:
                resultado.append((float(t.split()[-1]), asunto.strip()))
            except ValueError:
                pass
    return sorted(resultado)


def accion_agente(host, modo, detener):
    if modo == "vm":
        if detener:
            subprocess.run(["VBoxManage", "controlvm", host, "acpipowerbutton"], check=True)
        else:
            subprocess.run(["VBoxManage", "startvm", host, "--type", "headless"], check=True)
        return
    estado_svc = "stopped" if detener else "started"
    if host in WINDOWS:
        ansible(INV_C, host, "ansible.windows.win_service", f"name='Zabbix Agent 2' state={estado_svc}")
    else:
        ansible(INV_C, host, "ansible.builtin.systemd_service", f"name=zabbix-agent2 state={estado_svc}",
                become=True)


def prueba(host, modo, con_correo, limite):
    if host not in PERMITIDOS:
        raise SystemExit(f"Solo se prueba con {sorted(PERMITIDOS)} (VMs del Integrante C).")
    z = Zabbix()
    hostid = z.llamar("host.get", {"output": ["hostid"], "filter": {"host": host}})[0]["hostid"]
    abiertos = z.llamar("problem.get", {"hostids": hostid, "search": {"name": TRIGGER}, "output": ["eventid"]})
    if abiertos:
        raise SystemExit(f"{host} ya tiene abierto '{TRIGGER}'; espera a que se recupere antes de medir.")
    r = {"host": host, "modo": modo, "desfase_mon01_s": desfase_mon01()}
    print(f"Reloj de hq-xal-mon01 respecto al anfitrión: {r['desfase_mon01_s']:+} s (se compensa)")
    ahora = lambda: time.time() + r["desfase_mon01_s"]  # noqa: E731

    print(f"[1/4] Deteniendo {'la VM' if modo == 'vm' else 'Zabbix Agent 2'} en {host}...")
    accion_agente(host, modo, detener=True)
    r["t0_caida"] = ahora()
    try:
        medir(z, host, hostid, modo, con_correo, limite, r, ahora)
    except BaseException:
        if "t3_levantado" not in r:
            print(f"\nPrueba interrumpida: levantando de nuevo {'la VM' if modo == 'vm' else 'el agente'}...")
            accion_agente(host, modo, detener=False)
        raise


def medir(z, host, hostid, modo, con_correo, limite, r, ahora):
    print(f"      T0 = {hora(r['t0_caida'])}")

    def problema():
        ev = z.llamar("problem.get", {"hostids": hostid, "search": {"name": TRIGGER},
                                       "time_from": int(r["t0_caida"]) - 5, "output": ["eventid", "clock", "name"]})
        return ev[0] if ev else None
    ev = esperar("el Problem en Zabbix", problema, limite)
    r["problem_eventid"], r["t1_problem"] = ev["eventid"], float(ev["clock"])
    print(f"\n[2/4] Problem {ev['name']!r} a las {hora(r['t1_problem'])}")

    def alerta(eventid):
        def f():
            # Solo mensajes (con medio); en 7.0 alert.get no filtra por alerttype.
            al = [a for a in z.llamar("alert.get", {"eventids": eventid, "output": [
                "clock", "status", "error", "sendto", "mediatypeid"]}) if a["mediatypeid"] != "0"]
            return al[0] if al and al[0]["status"] in ("1", "2") else None
        return f
    al = esperar("el envío del correo por Zabbix", alerta(r["problem_eventid"]), 300)
    r["t_alerta_enviada"] = float(al["clock"])
    r["alerta_estado"] = "enviada" if al["status"] == "1" else f"FALLÓ: {al['error']}"
    print(f"\n      Alerta a {al['sendto']}: {r['alerta_estado']} a las {hora(r['t_alerta_enviada'])}")

    if con_correo and al["status"] == "1":
        c = esperar("el correo en el buzón de ben-coa-mail01", lambda: correos(host, r["t0_caida"]), 300, 5)
        r["t2_correo_buzon"], r["correo_asunto"] = c[0]
        print(f"\n[3/4] Correo en {BUZON} a las {hora(r['t2_correo_buzon'])}: {c[0][1]}")

    print(f"[4/4] Levantando de nuevo {'la VM' if modo == 'vm' else 'el agente'}...")
    accion_agente(host, modo, detener=False)
    r["t3_levantado"] = ahora()

    def recuperacion():
        ev2 = z.llamar("event.get", {"eventids": r["problem_eventid"], "output": ["r_eventid"]})
        if ev2 and ev2[0]["r_eventid"] != "0":
            return z.llamar("event.get", {"eventids": ev2[0]["r_eventid"], "output": ["eventid", "clock"]})[0]
        return None
    rec = esperar("la recuperación (Resolved)", recuperacion, limite + (600 if modo == "vm" else 0))
    r["t4_resolved"] = float(rec["clock"])
    print(f"\n      Resolved a las {hora(r['t4_resolved'])}")
    if con_correo:
        try:
            c = esperar("el correo de recuperación", lambda: [x for x in correos(host, r["t3_levantado"])], 300, 5)
            r["t5_correo_recuperacion"] = c[-1][0]
        except SystemExit as e:
            print(f"\n      {e}")
    z.cerrar()

    def d(a, b):
        return round(r[b] - r[a], 1) if a in r and b in r else None
    r["delta_s"] = {
        "a_caida_a_problem": d("t0_caida", "t1_problem"),
        "problem_a_envio_smtp": d("t1_problem", "t_alerta_enviada"),
        "b_problem_a_buzon": d("t1_problem", "t2_correo_buzon"),
        "c_levantado_a_resolved": d("t3_levantado", "t4_resolved"),
        "resolved_a_buzon": d("t4_resolved", "t5_correo_recuperacion"),
    }
    print("\nResultados (segundos):")
    for k, v in r["delta_s"].items():
        print(f"  {k:26} {v if v is not None else '-'}")
    salida = RAIZ / "pruebas/resultados" / f"zabbix_tiempos_{host}_{datetime.datetime.now():%Y%m%d_%H%M%S}.json"
    salida.parent.mkdir(parents=True, exist_ok=True)
    salida.write_text(json.dumps(r, indent=2, ensure_ascii=False) + "\n")
    print(f"\nGuardado en {salida.relative_to(RAIZ)}")


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = ap.add_subparsers(dest="accion", required=True)
    sub.add_parser("estado")
    p = sub.add_parser("prueba")
    p.add_argument("host", choices=sorted(PERMITIDOS))
    p.add_argument("--modo", choices=["servicio", "vm"], default="servicio")
    p.add_argument("--sin-correo", action="store_true", help="no revisar el buzón de ben-coa-mail01")
    p.add_argument("--limite", type=int, default=900, help="segundos máximos por espera (900)")
    a = ap.parse_args()
    if a.accion == "estado":
        estado()
    else:
        prueba(a.host, a.modo, not a.sin_correo, a.limite)


if __name__ == "__main__":
    try:
        main()
    except KeyboardInterrupt:
        sys.exit("\nInterrumpido.")
