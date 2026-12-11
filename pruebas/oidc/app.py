#!/usr/bin/env python3
"""Cliente OIDC de laboratorio. Ejecutar dos instancias en el invitado aislado."""
import argparse
import base64
import hashlib
import html
import json
import secrets
import ssl
import time
import urllib.error
import urllib.parse
import urllib.request
from http import HTTPStatus
from http.cookies import SimpleCookie
from http.server import BaseHTTPRequestHandler, HTTPServer

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("cliente", choices=["lab-portal", "lab-panel"])
parser.add_argument("ca")
parser.add_argument("cert")
parser.add_argument("llave")
parser.add_argument("--listen", default="10.10.1.40", help="IP de escucha en el invitado de pruebas")
args = parser.parse_args()
puerto = {"lab-portal": 8443, "lab-panel": 8444}[args.cliente]
titulo = {"lab-portal": "Portal de trazabilidad de laboratorio",
          "lab-panel": "Panel de identidad de laboratorio"}[args.cliente]
origen = f"https://{args.cliente}.lab.litoralcafe.mx:{puerto}"
callback = f"{origen}/callback"
emisor = "https://sso.litoralcafe.mx/realms/litoralcafe"
tls = ssl.create_default_context(cafile=args.ca)


def consultar(url, datos=None, token=None):
    headers = {"Authorization": f"Bearer {token}"} if token else {}
    cuerpo = urllib.parse.urlencode(datos).encode() if datos else None
    req = urllib.request.Request(url, data=cuerpo, headers=headers)
    with urllib.request.urlopen(req, context=tls, timeout=10) as response:
        return json.load(response)


oidc = consultar(f"{emisor}/.well-known/openid-configuration")
if oidc["issuer"] != emisor or any(
    not oidc[campo].startswith(emisor + "/protocol/openid-connect/")
    for campo in ("authorization_endpoint", "token_endpoint", "userinfo_endpoint")
):
    raise SystemExit("Descubrimiento OIDC inesperado")

pendientes = {}
sesiones = {}


class Aplicacion(BaseHTTPRequestHandler):
    def log_message(self, formato, *argumentos):
        # Las URLs de callback contienen códigos y estados de un solo uso.
        pass

    def responder(self, estado, cuerpo="", destino=None, cookie=None):
        datos = cuerpo.encode()
        self.send_response(estado)
        self.send_header("Content-Length", str(len(datos)))
        self.send_header("Cache-Control", "no-store")
        self.send_header("Referrer-Policy", "no-referrer")
        self.send_header("Content-Type", "text/html; charset=utf-8")
        if destino:
            self.send_header("Location", destino)
        if cookie:
            self.send_header("Set-Cookie", cookie + "; Path=/; Secure; HttpOnly; SameSite=Lax")
        self.end_headers()
        if datos:
            self.wfile.write(datos)

    def do_GET(self):
        url = urllib.parse.urlsplit(self.path)
        cookie = SimpleCookie(self.headers.get("Cookie", ""))
        ahora = time.monotonic()
        for registro in (pendientes, sesiones):
            for clave, (vence, _) in list(registro.items()):
                if vence < ahora:
                    del registro[clave]

        if url.path == "/entrar":
            estado = secrets.token_urlsafe(32)
            verificador = secrets.token_urlsafe(48)
            huella = hashlib.sha256(verificador.encode()).digest()
            reto = base64.urlsafe_b64encode(huella).decode().rstrip("=")
            pendientes[estado] = (ahora + 180, verificador)
            params = urllib.parse.urlencode({
                "response_type": "code", "client_id": args.cliente,
                "redirect_uri": callback, "scope": "openid profile email",
                "state": estado, "code_challenge": reto, "code_challenge_method": "S256",
            })
            self.responder(HTTPStatus.FOUND, destino=f"{oidc['authorization_endpoint']}?{params}",
                           cookie=f"estado={estado}")
            return

        if url.path == "/callback":
            params = urllib.parse.parse_qs(url.query)
            estado = params.get("state", [""])[0]
            codigo = params.get("code", [""])[0]
            if "estado" not in cookie or cookie["estado"].value != estado or estado not in pendientes or not codigo:
                self.responder(HTTPStatus.BAD_REQUEST, "Callback OIDC inválido")
                return
            _, verificador = pendientes.pop(estado)
            try:
                token = consultar(oidc["token_endpoint"], {
                    "grant_type": "authorization_code", "client_id": args.cliente,
                    "redirect_uri": callback, "code": codigo, "code_verifier": verificador,
                })["access_token"]
                persona = consultar(oidc["userinfo_endpoint"], token=token)
                usuario = persona["preferred_username"]
                grupos = ", ".join(persona.get("groups", []))
            except (urllib.error.URLError, KeyError, ValueError):
                self.responder(HTTPStatus.BAD_GATEWAY, "No se pudo verificar la identidad")
                return
            sesion = secrets.token_urlsafe(32)
            sesiones[sesion] = (ahora + 900, (usuario, grupos))
            self.responder(HTTPStatus.FOUND, destino="/", cookie=f"sesion={sesion}")
            return

        if url.path != "/":
            self.responder(HTTPStatus.NOT_FOUND)
            return
        sesion = sesiones.get(cookie["sesion"].value) if "sesion" in cookie else None
        contenido = '<a href="/entrar">Iniciar sesión con Keycloak</a>'
        if sesion:
            _, (usuario, grupos) = sesion
            contenido = f"<p>Sesión OIDC: {html.escape(usuario)}</p><p>Grupos: {html.escape(grupos)}</p>"
        self.responder(HTTPStatus.OK, f'<!doctype html><html lang="es"><meta charset="utf-8">'
                       f"<title>{titulo}</title><main><h1>{titulo}</h1>{contenido}</main>")


servidor = HTTPServer((args.listen, puerto), Aplicacion)
servidor_tls = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
servidor_tls.load_cert_chain(args.cert, args.llave)
servidor.socket = servidor_tls.wrap_socket(servidor.socket, server_side=True)
servidor.serve_forever()
