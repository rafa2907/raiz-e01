#!/usr/bin/env python3
"""Posconfiguración idempotente del realm por la API de administración de Keycloak.

Hace lo que la importación del realm no cubre de forma segura:
  1. Flujo de navegador con OTP obligatorio para el rol administrativo.
  2. Flujo de concesión directa que niega el acceso a cuentas administrativas
     (evita saltarse el MFA con usuario/contraseña por API).
  3. Roles del grupo administrador (rol del realm + realm-admin de realm-management).
  4. Scopes por omisión en los clientes OIDC.
  5. Sincronización completa de usuarios y grupos desde LDAP.

Solo usa la biblioteca estándar. Imprime "CAMBIO: ..." por cada modificación o "SIN CAMBIOS".
Variables: KC_URL KC_REALM KC_CLIENT_ID KC_CLIENT_SECRET KC_ROL_ADMIN KC_GRUPO_ADMIN KC_CLIENTES [KC_CAFILE] [KC_CONFIG_CLIENTES]
"""
import json
import os
import ssl
import sys
import urllib.error
import urllib.parse
import urllib.request

URL = os.environ["KC_URL"].rstrip("/")
REALM = os.environ["KC_REALM"]
ROL = os.environ.get("KC_ROL_ADMIN", "admin-infra")
GRUPO = os.environ.get("KC_GRUPO_ADMIN", "ti")
CLIENTES = [c for c in os.environ.get("KC_CLIENTES", "").split(",") if c]
CTX = ssl.create_default_context(cafile=os.environ.get("KC_CAFILE") or None)
ADMIN = f"{URL}/admin/realms/{REALM}"
SCOPES = ["basic", "profile", "email", "roles", "web-origins", "acr"]
TOKEN = None
cambios = []


def q(texto):
    return urllib.parse.quote(texto, safe="")


def http(metodo, url, datos=None, formulario=False):
    cabeceras = {"Accept": "application/json"}
    cuerpo = None
    if datos is not None:
        if formulario:
            cuerpo = urllib.parse.urlencode(datos).encode()
            cabeceras["Content-Type"] = "application/x-www-form-urlencoded"
        else:
            cuerpo = json.dumps(datos).encode()
            cabeceras["Content-Type"] = "application/json"
    if TOKEN:
        cabeceras["Authorization"] = "Bearer " + TOKEN
    pet = urllib.request.Request(url, data=cuerpo, method=metodo, headers=cabeceras)
    try:
        with urllib.request.urlopen(pet, context=CTX, timeout=60) as r:
            crudo = r.read()
            try:
                return r.headers, json.loads(crudo) if crudo else None
            except ValueError:
                return r.headers, None
    except urllib.error.HTTPError as e:
        raise RuntimeError(f"{metodo} {url} -> HTTP {e.code}") from None


def api(metodo, ruta, datos=None):
    return http(metodo, ADMIN + ruta, datos)


def obtener(ruta):
    return api("GET", ruta)[1]


# ---------------------------------------------------------------- flujos
def fijar_requisito(flujo, coincide, requisito):
    for e in obtener(f"/authentication/flows/{q(flujo)}/executions"):
        if coincide(e):
            e["requirement"] = requisito
            api("PUT", f"/authentication/flows/{q(flujo)}/executions", e)
            return
    raise RuntimeError(f"No se encontró la ejecución recién creada en el flujo {flujo}")


def construir(flujo, padre, pasos):
    for p in pasos:
        if "subflujo" in p:
            api("POST", f"/authentication/flows/{q(padre)}/executions/flow",
                {"alias": p["subflujo"], "type": "basic-flow",
                 "provider": "registration-page-form", "description": p.get("desc", "")})
            fijar_requisito(flujo, lambda e, a=p["subflujo"]:
                            e.get("authenticationFlow") and e.get("displayName") == a, p["req"])
            construir(flujo, p["subflujo"], p["pasos"])
        else:
            cab, _ = api("POST", f"/authentication/flows/{q(padre)}/executions/execution",
                         {"provider": p["proveedor"]})
            eid = cab["Location"].rstrip("/").split("/")[-1]
            fijar_requisito(flujo, lambda e, i=eid: e.get("id") == i, p["req"])
            if "config" in p:
                api("POST", f"/authentication/executions/{eid}/config",
                    {"alias": f"{flujo}-{p['proveedor']}", "config": p["config"]})


def asegurar_flujo(alias, descripcion, pasos):
    if any(f["alias"] == alias for f in obtener("/authentication/flows")):
        return
    api("POST", "/authentication/flows",
        {"alias": alias, "description": descripcion, "providerId": "basic-flow",
         "topLevel": True, "builtIn": False})
    try:
        construir(alias, alias, pasos)
    except Exception:
        # Un flujo a medias es peor que ninguno: se elimina para que la siguiente corrida lo rehaga.
        for f in obtener("/authentication/flows"):
            if f["alias"] == alias:
                api("DELETE", f"/authentication/flows/{f['id']}")
        raise
    cambios.append(f"flujo {alias} creado")


FLUJO_NAVEGADOR = [
    {"proveedor": "auth-cookie", "req": "ALTERNATIVE"},
    {"subflujo": "raiz-navegador-formularios", "req": "ALTERNATIVE", "pasos": [
        {"proveedor": "auth-username-password-form", "req": "REQUIRED"},
        {"subflujo": "raiz-navegador-mfa-admin", "req": "CONDITIONAL",
         "desc": "OTP obligatorio si la cuenta es administrativa", "pasos": [
             {"proveedor": "conditional-user-role", "req": "REQUIRED", "config": {"condUserRole": ROL}},
             {"proveedor": "auth-otp-form", "req": "REQUIRED"},
         ]},
    ]},
]

FLUJO_DIRECTO = [
    {"proveedor": "direct-grant-validate-username", "req": "REQUIRED"},
    {"proveedor": "direct-grant-validate-password", "req": "REQUIRED"},
    {"subflujo": "raiz-directo-niega-admin", "req": "CONDITIONAL",
     "desc": "Las cuentas administrativas no pueden usar usuario/contraseña por API", "pasos": [
         {"proveedor": "conditional-user-role", "req": "REQUIRED", "config": {"condUserRole": ROL}},
         {"proveedor": "deny-access-authenticator", "req": "REQUIRED"},
     ]},
]


def asegurar_enlace_flujos():
    realm = obtener("")
    deseado = {"browserFlow": "raiz-navegador", "directGrantFlow": "raiz-directo"}
    if any(realm.get(k) != v for k, v in deseado.items()):
        api("PUT", "", deseado)
        cambios.append("flujos enlazados al realm")


# ---------------------------------------------------------------- roles del grupo administrador
def asegurar_roles_grupo():
    grupos = [g for g in obtener(f"/groups?search={q(GRUPO)}&exact=true") if g["name"] == GRUPO]
    if not grupos:
        raise RuntimeError(f"No existe el grupo {GRUPO} en el realm")
    gid = grupos[0]["id"]

    rol = obtener(f"/roles/{q(ROL)}")
    if not any(r["name"] == ROL for r in obtener(f"/groups/{gid}/role-mappings/realm") or []):
        api("POST", f"/groups/{gid}/role-mappings/realm", [rol])
        cambios.append(f"rol {ROL} asignado al grupo {GRUPO}")

    cid = obtener("/clients?clientId=realm-management")[0]["id"]
    radmin = obtener(f"/clients/{cid}/roles/realm-admin")
    if not any(r["name"] == "realm-admin" for r in obtener(f"/groups/{gid}/role-mappings/clients/{cid}") or []):
        api("POST", f"/groups/{gid}/role-mappings/clients/{cid}", [radmin])
        cambios.append(f"realm-admin asignado al grupo {GRUPO}")


# ---------------------------------------------------------------- scopes por omisión
def asegurar_clientes_lab():
    nombres = []
    for nombre, puerto in (("lab-portal", 8443), ("lab-panel", 8444)):
        origen = f"https://{nombre}.lab.litoralcafe.mx:{puerto}"
        deseado = {
            "clientId": nombre, "protocol": "openid-connect", "enabled": True,
            "publicClient": True, "standardFlowEnabled": True,
            "directAccessGrantsEnabled": False, "implicitFlowEnabled": False,
            "redirectUris": [f"{origen}/callback"],
            "attributes": {"pkce.code.challenge.method": "S256"},
        }
        existentes = obtener(f"/clients?clientId={q(nombre)}")
        if not existentes:
            api("POST", "/clients", deseado)
            cambios.append(f"cliente de laboratorio {nombre} creado")
            existentes = obtener(f"/clients?clientId={q(nombre)}")
        cliente = existentes[0]
        cid = cliente["id"]
        campos = {k: v for k, v in deseado.items() if k != "attributes"}
        atributos = cliente.get("attributes", {})
        pkce = deseado["attributes"]
        if any(cliente.get(k) != v for k, v in campos.items()) or any(
            atributos.get(k) != v for k, v in pkce.items()
        ):
            api("PUT", f"/clients/{cid}", {**cliente, **campos, "attributes": {**atributos, **pkce}})
            cambios.append(f"cliente de laboratorio {nombre} actualizado")
        ruta = f"/clients/{cid}/protocol-mappers/models"
        if not any(m["name"] == "grupos" for m in obtener(ruta)):
            api("POST", ruta, {
                "name": "grupos", "protocol": "openid-connect",
                "protocolMapper": "oidc-group-membership-mapper",
                "config": {"full.path": "false", "claim.name": "groups", "userinfo.token.claim": "true"},
            })
            cambios.append(f"mapper de grupos agregado a {nombre}")
        nombres.append(nombre)
    return nombres


def asegurar_callbacks_configurados():
    """Actualiza los clientes con callbacks explícitos en un realm ya importado."""
    configurados = json.loads(os.environ.get("KC_CONFIG_CLIENTES", "{}"))
    for nombre, configuracion in configurados.items():
        if "redirect_uris" not in configuracion:
            continue
        encontrados = obtener(f"/clients?clientId={q(nombre)}")
        if not encontrados:
            raise RuntimeError(f"El cliente OIDC {nombre} no existe en el realm")
        actual = encontrados[0]
        callbacks = configuracion["redirect_uris"]
        origen = configuracion["url"]
        campos = {"enabled": bool(callbacks), "redirectUris": callbacks, "rootUrl": origen,
                  "baseUrl": origen, "webOrigins": [origen] if origen else [],
                  "standardFlowEnabled": True, "implicitFlowEnabled": False,
                  "directAccessGrantsEnabled": False, "serviceAccountsEnabled": False,
                  "publicClient": False}
        atributos = dict(actual.get("attributes") or {})
        atributos["pkce.code.challenge.method"] = "S256"
        if "post_logout_redirect_uris" in configuracion:
            atributos["post.logout.redirect.uris"] = "##".join(configuracion["post_logout_redirect_uris"])
        campos["attributes"] = atributos
        estado = {k: actual.get(k) for k in campos}
        for k in ("rootUrl", "baseUrl"):
            estado[k] = estado[k] or ""
        if estado != campos:
            actualizado = {**actual, **campos}
            actualizado.pop("secret", None)
            api("PUT", f"/clients/{actual['id']}", actualizado)
            cambios.append(f"callbacks de {nombre} actualizados")


def establecer_cliente_validacion():
    nombre = "validacion-raiz"
    habilitado = os.environ.get("KC_CLIENTE_VALIDACION") == "true"
    clientes = obtener(f"/clients?clientId={q(nombre)}")
    if not clientes and habilitado:
        api("POST", "/clients", {
            "clientId": nombre, "name": "Validación automatizada (sin acceso a aplicaciones)",
            "protocol": "openid-connect", "enabled": True, "publicClient": True,
            "standardFlowEnabled": False, "implicitFlowEnabled": False,
            "directAccessGrantsEnabled": True, "serviceAccountsEnabled": False,
            "redirectUris": [], "webOrigins": [],
        })
        cambios.append("cliente de validación de laboratorio creado")
    elif clientes and clientes[0]["enabled"] != habilitado:
        api("PUT", f"/clients/{clientes[0]['id']}", {"enabled": habilitado})
        cambios.append("estado del cliente de validación actualizado")


def deshabilitar_clientes_lab():
    for nombre in ("lab-portal", "lab-panel"):
        for cliente in obtener(f"/clients?clientId={q(nombre)}"):
            if cliente["clientId"] == nombre and cliente["enabled"]:
                api("PUT", f"/clients/{cliente['id']}", {"enabled": False})
                cambios.append(f"cliente de prueba {nombre} deshabilitado")


def asegurar_scopes(clientes_lab):
    disponibles = {s["name"]: s["id"] for s in obtener("/client-scopes")}
    for nombre in CLIENTES + ["validacion-raiz"] + clientes_lab:
        encontrados = obtener(f"/clients?clientId={q(nombre)}")
        if not encontrados:
            if nombre in CLIENTES:
                raise RuntimeError(f"El cliente OIDC {nombre} no existe en el realm")
            continue
        cid = encontrados[0]["id"]
        actuales = {s["name"] for s in obtener(f"/clients/{cid}/default-client-scopes")}
        for s in SCOPES:
            if s in disponibles and s not in actuales:
                api("PUT", f"/clients/{cid}/default-client-scopes/{disponibles[s]}")
                cambios.append(f"scope {s} agregado a {nombre}")


# ---------------------------------------------------------------- sincronización LDAP
def sincronizar_ldap():
    feds = obtener("/components?type=org.keycloak.storage.UserStorageProvider")
    if not feds:
        raise RuntimeError("El realm no tiene federación LDAP")
    fid = feds[0]["id"]
    _, res = api("POST", f"/user-storage/{fid}/sync?action=triggerFullSync")
    print(f"LDAP usuarios: {res}")
    for m in obtener(f"/components?parent={fid}&type=org.keycloak.storage.ldap.mappers.LDAPStorageMapper"):
        if m.get("providerId") == "group-ldap-mapper":
            _, res = api("POST", f"/user-storage/{fid}/mappers/{m['id']}/sync?direction=fedToKeycloak")
            print(f"LDAP grupos: {res}")


def main():
    global TOKEN
    _, tok = http("POST", f"{URL}/realms/master/protocol/openid-connect/token",
                  {"grant_type": "client_credentials", "client_id": os.environ["KC_CLIENT_ID"],
                   "client_secret": os.environ["KC_CLIENT_SECRET"]}, formulario=True)
    TOKEN = tok["access_token"]

    asegurar_flujo("raiz-navegador", "Navegador RAÍZ: OTP obligatorio para administradores", FLUJO_NAVEGADOR)
    asegurar_flujo("raiz-directo", "Concesión directa RAÍZ: negada a administradores", FLUJO_DIRECTO)
    asegurar_enlace_flujos()
    sincronizar_ldap()
    asegurar_roles_grupo()
    asegurar_callbacks_configurados()
    establecer_cliente_validacion()
    if os.environ.get("KC_PRODUCCION") == "true":
        deshabilitar_clientes_lab()
    clientes_lab = asegurar_clientes_lab() if os.environ.get("KC_CLIENTES_LAB") == "true" else []
    asegurar_scopes(clientes_lab)

    for c in cambios:
        print("CAMBIO: " + c)
    if not cambios:
        print("SIN CAMBIOS")


if __name__ == "__main__":
    try:
        main()
    except (RuntimeError, urllib.error.URLError, KeyError) as e:
        sys.exit(f"ERROR kc_posconfig: {e}")
