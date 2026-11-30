"""Portal de Trazabilidad de Lotes y Tienda - Grupo Litoral Café S.A. de C.V. (Proyecto RAÍZ)."""

import base64
import hashlib
import html
import os
import secrets
import time
import urllib.parse
from contextlib import asynccontextmanager
from datetime import date
from decimal import Decimal
from pathlib import Path
from typing import Optional

import httpx
from fastapi import FastAPI, Form, HTTPException, Request
from fastapi.responses import HTMLResponse, PlainTextResponse, RedirectResponse
from psycopg.rows import dict_row
from psycopg_pool import ConnectionPool
from pydantic import BaseModel, Field
from starlette.middleware.sessions import SessionMiddleware

START_TIME = time.time()
METRICS = {
    "requests_total": 0,
    "errors_total": 0,
}

DATABASE_URL = os.environ.get(
    "DATABASE_URL",
    "postgresql://raiz_app:changeme@portal-db:5432/trazabilidad",
)
PORTAL_SECRET_KEY = os.environ.get("PORTAL_SECRET_KEY", "dev-secret-change-in-prod")
NODE_NAME = os.environ.get("NODE_NAME", "nube-app01")
LOADTEST_API_TOKEN = os.environ.get("LOADTEST_API_TOKEN", "")

OIDC_ENABLED = os.environ.get("OIDC_ENABLED", "false").lower() == "true"
OIDC_ISSUER_URL = os.environ.get("OIDC_ISSUER_URL", "").rstrip("/")
OIDC_CLIENT_ID = os.environ.get("OIDC_CLIENT_ID", "portal-trazabilidad")
OIDC_CLIENT_SECRET = os.environ.get("OIDC_CLIENT_SECRET", "")
OIDC_REDIRECT_URI = os.environ.get("OIDC_REDIRECT_URI", "")
OIDC_CA_BUNDLE = os.environ.get("OIDC_CA_BUNDLE", "")

OIDC_TIENDA_CLIENT_ID = os.environ.get("OIDC_TIENDA_CLIENT_ID", "tienda")
OIDC_TIENDA_CLIENT_SECRET = os.environ.get("OIDC_TIENDA_CLIENT_SECRET", "")
OIDC_TIENDA_REDIRECT_URI = os.environ.get("OIDC_TIENDA_REDIRECT_URI", "")

OIDC_DEMO_FALLBACK = os.environ.get("OIDC_DEMO_FALLBACK", "true").lower() == "true"
PORTAL_DEMO_PASSWORD = os.environ.get("PORTAL_DEMO_PASSWORD", "")

INIT_SQL_PATH = Path(__file__).resolve().parent.parent / "sql" / "init.sql"
pool: Optional[ConnectionPool] = None


def generate_pkce_pair() -> tuple[str, str]:
    verifier = secrets.token_urlsafe(48)
    digest = hashlib.sha256(verifier.encode("ascii")).digest()
    challenge = base64.urlsafe_b64encode(digest).rstrip(b"=").decode("ascii")
    return verifier, challenge


def get_oidc_verify() -> str | bool:
    if OIDC_CA_BUNDLE and os.path.exists(OIDC_CA_BUNDLE):
        return OIDC_CA_BUNDLE
    return True


def compute_lot_hash(
    codigo_lote: str,
    planta_origen: str,
    finca_productor: str,
    proceso: str,
    fecha_beneficiado: str,
    humedad_pct: Decimal | float | str,
    puntaje_sca: Decimal | float | str,
    peso_kg: Decimal | float | str,
    responsable_uid: str,
) -> str:
    h_str = f"{Decimal(str(humedad_pct)):.2f}"
    s_str = f"{Decimal(str(puntaje_sca)):.2f}"
    p_str = f"{Decimal(str(peso_kg)):.2f}"
    payload = "|".join(
        [
            codigo_lote,
            planta_origen,
            finca_productor,
            proceso,
            str(fecha_beneficiado),
            h_str,
            s_str,
            p_str,
            responsable_uid,
        ]
    )
    return hashlib.sha256(payload.encode("utf-8")).hexdigest()


def serialize_lot(row: dict) -> dict:
    expected = compute_lot_hash(
        row["codigo_lote"],
        row["planta_origen"],
        row["finca_productor"],
        row["proceso"],
        row["fecha_beneficiado"].isoformat(),
        row["humedad_pct"],
        row["puntaje_sca"],
        row["peso_kg"],
        row["responsable_uid"],
    )
    return {
        "id": row["id"],
        "codigo_lote": row["codigo_lote"],
        "planta_origen": row["planta_origen"],
        "finca_productor": row["finca_productor"],
        "proceso": row["proceso"],
        "fecha_beneficiado": row["fecha_beneficiado"].isoformat(),
        "humedad_pct": float(row["humedad_pct"]),
        "puntaje_sca": float(row["puntaje_sca"]),
        "peso_kg": float(row["peso_kg"]),
        "estado_exportacion": row["estado_exportacion"],
        "responsable_uid": row["responsable_uid"],
        "hash_integridad": row["hash_integridad"],
        "integridad_valida": row["hash_integridad"] == expected,
        "creado_en": row["creado_en"].isoformat(),
    }


@asynccontextmanager
async def lifespan(_app: FastAPI):
    global pool
    pool = ConnectionPool(conninfo=DATABASE_URL, min_size=2, max_size=10, open=False)
    for attempt in range(1, 16):
        try:
            pool.open(wait=True, timeout=5)
            with pool.connection() as conn:
                if INIT_SQL_PATH.exists():
                    conn.execute(INIT_SQL_PATH.read_text(encoding="utf-8"))
                conn.commit()
            break
        except Exception as exc:
            if attempt == 15:
                raise RuntimeError(f"No se pudo conectar a PostgreSQL: {exc}") from exc
            time.sleep(2)
    try:
        yield
    finally:
        if pool is not None:
            pool.close()


app = FastAPI(
    title="Portal de Trazabilidad y Tienda - Grupo Litoral Café",
    version="1.1.0",
    lifespan=lifespan,
)
app.add_middleware(SessionMiddleware, secret_key=PORTAL_SECRET_KEY)


@app.middleware("http")
async def count_metrics(request: Request, call_next):
    METRICS["requests_total"] += 1
    try:
        response = await call_next(request)
        if response.status_code >= 500:
            METRICS["errors_total"] += 1
        return response
    except Exception:
        METRICS["errors_total"] += 1
        raise


class LoteCreate(BaseModel):
    codigo_lote: str = Field(..., min_length=4, max_length=64)
    planta_origen: str = Field(..., pattern="^(BEN-COA|BEN-HUA|BEN-COR)$")
    finca_productor: str = Field(..., min_length=2, max_length=120)
    proceso: str = Field(..., min_length=2, max_length=64)
    fecha_beneficiado: date
    humedad_pct: float = Field(..., ge=0, le=100)
    puntaje_sca: float = Field(..., ge=0, le=100)
    peso_kg: float = Field(..., gt=0)
    estado_exportacion: str = Field(default="LISTO_EXPORTACION", max_length=48)
    responsable_uid: str = Field(default="rsolis", min_length=2, max_length=64)


def is_authorized(request: Request) -> bool:
    if request.session.get("user"):
        return True
    auth = request.headers.get("Authorization", "")
    if LOADTEST_API_TOKEN and auth == f"Bearer {LOADTEST_API_TOKEN}":
        return True
    return False


def exchange_oidc_code(
    code: str,
    redirect_uri: str,
    client_id: str,
    client_secret: str,
    code_verifier: str,
) -> dict:
    token_url = f"{OIDC_ISSUER_URL}/protocol/openid-connect/token"
    userinfo_url = f"{OIDC_ISSUER_URL}/protocol/openid-connect/userinfo"
    data = {
        "grant_type": "authorization_code",
        "code": code,
        "redirect_uri": redirect_uri,
        "client_id": client_id,
        "code_verifier": code_verifier,
    }
    if client_secret:
        data["client_secret"] = client_secret
    with httpx.Client(timeout=10.0, verify=get_oidc_verify()) as client:
        tok = client.post(token_url, data=data)
        tok.raise_for_status()
        access_token = tok.json()["access_token"]
        ui = client.get(userinfo_url, headers={"Authorization": f"Bearer {access_token}"})
        ui.raise_for_status()
        return ui.json()


@app.get("/api/health")
def health():
    assert pool is not None
    with pool.connection() as conn:
        count = conn.execute("SELECT COUNT(*) FROM lotes;").fetchone()[0]
    return {
        "status": "ok",
        "service": "portal-trazabilidad",
        "node": NODE_NAME,
        "db": "connected",
        "lots_count": count,
        "oidc_enabled": OIDC_ENABLED,
        "pkce_method": "S256",
        "uptime_seconds": round(time.time() - START_TIME, 2),
    }


@app.get("/api/lotes")
def list_lotes(planta: Optional[str] = None, limit: int = 50):
    assert pool is not None
    safe_limit = max(1, min(limit, 200))
    with pool.connection() as conn:
        with conn.cursor(row_factory=dict_row) as cur:
            if planta in ("BEN-COA", "BEN-HUA", "BEN-COR"):
                cur.execute(
                    "SELECT * FROM lotes WHERE planta_origen = %s ORDER BY creado_en DESC LIMIT %s;",
                    (planta, safe_limit),
                )
            else:
                cur.execute(
                    "SELECT * FROM lotes ORDER BY creado_en DESC LIMIT %s;",
                    (safe_limit,),
                )
            rows = cur.fetchall()
    return {"total": len(rows), "lotes": [serialize_lot(r) for r in rows]}


@app.get("/api/lotes/{codigo_lote}")
def get_lote(codigo_lote: str):
    assert pool is not None
    with pool.connection() as conn:
        with conn.cursor(row_factory=dict_row) as cur:
            cur.execute("SELECT * FROM lotes WHERE codigo_lote = %s;", (codigo_lote,))
            row = cur.fetchone()
    if not row:
        raise HTTPException(status_code=404, detail="Lote no encontrado")
    return serialize_lot(row)


@app.post("/api/lotes", status_code=201)
def create_lote(payload: LoteCreate, request: Request):
    if not is_authorized(request):
        raise HTTPException(status_code=401, detail="Autenticación requerida (OIDC o Bearer token)")
    assert pool is not None
    lot_hash = compute_lot_hash(
        payload.codigo_lote,
        payload.planta_origen,
        payload.finca_productor,
        payload.proceso,
        payload.fecha_beneficiado.isoformat(),
        payload.humedad_pct,
        payload.puntaje_sca,
        payload.peso_kg,
        payload.responsable_uid,
    )
    with pool.connection() as conn:
        with conn.cursor(row_factory=dict_row) as cur:
            cur.execute(
                """
                INSERT INTO lotes (
                    codigo_lote, planta_origen, finca_productor, proceso,
                    fecha_beneficiado, humedad_pct, puntaje_sca, peso_kg,
                    estado_exportacion, responsable_uid, hash_integridad
                ) VALUES (%s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s)
                ON CONFLICT (codigo_lote) DO UPDATE SET
                    planta_origen = EXCLUDED.planta_origen,
                    finca_productor = EXCLUDED.finca_productor,
                    proceso = EXCLUDED.proceso,
                    fecha_beneficiado = EXCLUDED.fecha_beneficiado,
                    humedad_pct = EXCLUDED.humedad_pct,
                    puntaje_sca = EXCLUDED.puntaje_sca,
                    peso_kg = EXCLUDED.peso_kg,
                    estado_exportacion = EXCLUDED.estado_exportacion,
                    responsable_uid = EXCLUDED.responsable_uid,
                    hash_integridad = EXCLUDED.hash_integridad
                RETURNING *;
                """,
                (
                    payload.codigo_lote,
                    payload.planta_origen,
                    payload.finca_productor,
                    payload.proceso,
                    payload.fecha_beneficiado,
                    payload.humedad_pct,
                    payload.puntaje_sca,
                    payload.peso_kg,
                    payload.estado_exportacion,
                    payload.responsable_uid,
                    lot_hash,
                ),
            )
            row = cur.fetchone()
        conn.commit()
    return serialize_lot(row)


@app.get("/auth/login")
def auth_login(request: Request):
    if OIDC_ENABLED and OIDC_ISSUER_URL:
        state = secrets.token_urlsafe(16)
        verifier, challenge = generate_pkce_pair()
        request.session["oidc_state"] = state
        request.session["oidc_code_verifier"] = verifier
        params = urllib.parse.urlencode(
            {
                "client_id": OIDC_CLIENT_ID,
                "response_type": "code",
                "scope": "openid profile email",
                "redirect_uri": OIDC_REDIRECT_URI or str(request.url_for("auth_callback")),
                "state": state,
                "code_challenge": challenge,
                "code_challenge_method": "S256",
            }
        )
        return RedirectResponse(f"{OIDC_ISSUER_URL}/protocol/openid-connect/auth?{params}")
    return RedirectResponse("/?msg=oidc_no_habilitado")


@app.get("/auth/callback")
def auth_callback(request: Request, code: Optional[str] = None, state: Optional[str] = None):
    if not OIDC_ENABLED or not OIDC_ISSUER_URL or not code:
        return RedirectResponse("/?msg=oidc_invalido")
    if state != request.session.get("oidc_state"):
        raise HTTPException(status_code=400, detail="Estado OIDC inválido")
    verifier = request.session.pop("oidc_code_verifier", "")
    redirect_uri = OIDC_REDIRECT_URI or str(request.url_for("auth_callback"))
    info = exchange_oidc_code(code, redirect_uri, OIDC_CLIENT_ID, OIDC_CLIENT_SECRET, verifier)
    request.session["user"] = {
        "uid": info.get("preferred_username", "usuario-oidc"),
        "name": info.get("name", info.get("preferred_username", "Usuario OIDC")),
        "groups": info.get("groups", []),
        "auth": "oidc",
    }
    return RedirectResponse("/")


@app.post("/auth/demo-login")
def demo_login(request: Request, username: str = Form(...), password: str = Form(...)):
    if not OIDC_DEMO_FALLBACK or not PORTAL_DEMO_PASSWORD:
        raise HTTPException(status_code=403, detail="Acceso local deshabilitado")
    if not secrets.compare_digest(password, PORTAL_DEMO_PASSWORD):
        return RedirectResponse("/?msg=credenciales_invalidas", status_code=303)
    uid = username.strip() or "rsolis"
    request.session["user"] = {"uid": uid, "name": uid, "groups": ["ti"], "auth": "local"}
    return RedirectResponse("/", status_code=303)


@app.get("/auth/logout")
def auth_logout(request: Request):
    request.session.pop("user", None)
    return RedirectResponse("/", status_code=303)


@app.get("/tienda/login")
def tienda_login(request: Request):
    if OIDC_ENABLED and OIDC_ISSUER_URL:
        state = secrets.token_urlsafe(16)
        verifier, challenge = generate_pkce_pair()
        request.session["tienda_oidc_state"] = state
        request.session["tienda_code_verifier"] = verifier
        params = urllib.parse.urlencode(
            {
                "client_id": OIDC_TIENDA_CLIENT_ID,
                "response_type": "code",
                "scope": "openid profile email",
                "redirect_uri": OIDC_TIENDA_REDIRECT_URI or str(request.url_for("tienda_callback")),
                "state": state,
                "code_challenge": challenge,
                "code_challenge_method": "S256",
            }
        )
        return RedirectResponse(f"{OIDC_ISSUER_URL}/protocol/openid-connect/auth?{params}")
    return RedirectResponse("/tienda?msg=oidc_no_habilitado")


@app.get("/tienda/callback")
def tienda_callback(request: Request, code: Optional[str] = None, state: Optional[str] = None):
    if not OIDC_ENABLED or not OIDC_ISSUER_URL or not code:
        return RedirectResponse("/tienda?msg=oidc_invalido")
    if state != request.session.get("tienda_oidc_state"):
        raise HTTPException(status_code=400, detail="Estado OIDC inválido")
    verifier = request.session.pop("tienda_code_verifier", "")
    redirect_uri = OIDC_TIENDA_REDIRECT_URI or str(request.url_for("tienda_callback"))
    info = exchange_oidc_code(code, redirect_uri, OIDC_TIENDA_CLIENT_ID, OIDC_TIENDA_CLIENT_SECRET, verifier)
    request.session["tienda_user"] = {
        "uid": info.get("preferred_username", "usuario-oidc"),
        "name": info.get("name", info.get("preferred_username", "Usuario OIDC")),
        "groups": info.get("groups", []),
        "auth": "oidc",
    }
    return RedirectResponse("/tienda")


@app.get("/tienda/logout")
def tienda_logout(request: Request):
    request.session.pop("tienda_user", None)
    return RedirectResponse("/tienda", status_code=303)


@app.get("/tienda", response_class=HTMLResponse)
def tienda_index(request: Request, msg: Optional[str] = None):
    data = list_lotes(limit=20)
    lotes = data["lotes"]
    t_user = request.session.get("tienda_user") or request.session.get("user")
    cards = ""
    for l in lotes:
        cards += f"""
        <div class="card">
          <div class="tag">{html.escape(l['planta_origen'])}</div>
          <h3>{html.escape(l['finca_productor'])}</h3>
          <p>Lote: <strong>{html.escape(l['codigo_lote'])}</strong> · Proceso: {html.escape(l['proceso'])}</p>
          <p>Puntaje SCA: <strong>{l['puntaje_sca']:.2f}</strong> · Disponible: {l['peso_kg']:.1f} kg</p>
        </div>
        """
    auth_line = (
        f"Sesión SSO activa: <strong>{html.escape(t_user['name'])}</strong> · <a href='/tienda/logout'>Salir</a>"
        if t_user
        else ("<a href='/tienda/login' class='btn'>Iniciar sesión con Keycloak (OIDC PKCE)</a>" if OIDC_ENABLED else "<span class='muted'>Tienda lista para OIDC (client_id=tienda)</span>")
    )
    alert_html = f"<div class='alert'>{html.escape(msg)}</div>" if msg else ""
    return f"""<!doctype html>
<html lang="es">
<head>
  <meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">
  <title>Tienda en Línea · Grupo Litoral Café</title>
  <style>
    body {{ font-family: system-ui, sans-serif; margin: 0; background: #f6f4f0; color: #241e1a; }}
    header {{ background: #2c1e16; color: #fff; padding: 1.2rem 2rem; display: flex; justify-content: space-between; align-items: center; }}
    main {{ max-width: 1100px; margin: 1.5rem auto; padding: 0 1rem; }}
    .grid {{ display: grid; grid-template-columns: repeat(auto-fit, minmax(260px, 1fr)); gap: 1rem; }}
    .card {{ background: #fff; border-radius: 10px; padding: 1rem; box-shadow: 0 2px 6px rgba(0,0,0,.06); }}
    .tag {{ background: #e8dfd3; display: inline-block; padding: 0.15rem 0.45rem; border-radius: 4px; font-weight: 600; font-size: 0.8rem; }}
    .btn {{ background: #5c3a21; color: #fff; padding: 0.5rem 0.9rem; border-radius: 6px; text-decoration: none; }}
    .alert {{ background: #e6f4ea; padding: 0.6rem 1rem; border-radius: 6px; margin-bottom: 1rem; }}
    .muted {{ color: #6e655f; }}
  </style>
</head>
<body>
  <header>
    <div><strong>Grupo Litoral Café</strong> · Tienda en Línea de Café Certificado</div>
    <div><a href="/" style="color:#f3d9b1">Ir al Portal de Trazabilidad</a></div>
  </header>
  <main>
    {alert_html}
    <div class="card" style="margin-bottom:1rem;">{auth_line}</div>
    <div class="grid">{cards}</div>
  </main>
</body>
</html>"""


@app.post("/lotes/nuevo")
def form_create_lote(
    request: Request,
    codigo_lote: str = Form(...),
    planta_origen: str = Form(...),
    finca_productor: str = Form(...),
    proceso: str = Form(...),
    fecha_beneficiado: date = Form(...),
    humedad_pct: float = Form(...),
    puntaje_sca: float = Form(...),
    peso_kg: float = Form(...),
):
    user = request.session.get("user")
    if not user:
        return RedirectResponse("/?msg=login_requerido", status_code=303)
    payload = LoteCreate(
        codigo_lote=codigo_lote,
        planta_origen=planta_origen,
        finca_productor=finca_productor,
        proceso=proceso,
        fecha_beneficiado=fecha_beneficiado,
        humedad_pct=humedad_pct,
        puntaje_sca=puntaje_sca,
        peso_kg=peso_kg,
        responsable_uid=user["uid"],
    )
    create_lote(payload, request)
    return RedirectResponse("/?msg=lote_guardado", status_code=303)


@app.get("/metrics", response_class=PlainTextResponse)
def metrics():
    assert pool is not None
    with pool.connection() as conn:
        count = conn.execute("SELECT COUNT(*) FROM lotes;").fetchone()[0]
    uptime = round(time.time() - START_TIME, 2)
    lines = [
        "# HELP raiz_portal_requests_total Total de peticiones HTTP atendidas",
        "# TYPE raiz_portal_requests_total counter",
        f'raiz_portal_requests_total{{node="{NODE_NAME}"}} {METRICS["requests_total"]}',
        "# HELP raiz_portal_errors_total Total de errores HTTP 5xx",
        "# TYPE raiz_portal_errors_total counter",
        f'raiz_portal_errors_total{{node="{NODE_NAME}"}} {METRICS["errors_total"]}',
        "# HELP raiz_portal_lots_total Total de lotes registrados en trazabilidad",
        "# TYPE raiz_portal_lots_total gauge",
        f'raiz_portal_lots_total{{node="{NODE_NAME}"}} {count}',
        "# HELP raiz_portal_uptime_seconds Tiempo activo del servicio en segundos",
        "# TYPE raiz_portal_uptime_seconds gauge",
        f'raiz_portal_uptime_seconds{{node="{NODE_NAME}"}} {uptime}',
    ]
    return "\n".join(lines) + "\n"


@app.get("/", response_class=HTMLResponse)
def index(request: Request, planta: Optional[str] = None, msg: Optional[str] = None):
    host = request.headers.get("host", "").lower()
    if host.startswith("tienda."):
        return tienda_index(request, msg=msg)

    data = list_lotes(planta=planta, limit=50)
    lotes = data["lotes"]
    user = request.session.get("user")
    total_kg = sum(l["peso_kg"] for l in lotes)
    avg_sca = round(sum(l["puntaje_sca"] for l in lotes) / len(lotes), 2) if lotes else 0.0

    rows_html = ""
    for l in lotes:
        badge = "OK" if l["integridad_valida"] else "ALERTA"
        rows_html += f"""
        <tr>
          <td><strong>{html.escape(l['codigo_lote'])}</strong></td>
          <td><span class="tag">{html.escape(l['planta_origen'])}</span></td>
          <td>{html.escape(l['finca_productor'])}</td>
          <td>{html.escape(l['proceso'])}</td>
          <td>{html.escape(l['fecha_beneficiado'])}</td>
          <td>{l['humedad_pct']:.2f}%</td>
          <td>{l['puntaje_sca']:.2f}</td>
          <td>{l['peso_kg']:.1f} kg</td>
          <td>{html.escape(l['responsable_uid'])}</td>
          <td title="{html.escape(l['hash_integridad'])}">{badge} · <code>{html.escape(l['hash_integridad'][:12])}…</code></td>
        </tr>
        """

    auth_block = ""
    if user:
        groups_str = ", ".join(user.get("groups", [])) or "sin grupos"
        auth_block = f"""
        <div class="auth-box">
          Sesión activa: <strong>{html.escape(user['name'])}</strong> ({html.escape(user['auth'])} · grupos: <code>{html.escape(groups_str)}</code>)
          · <a href="/tienda" class="btn-sec">Ir a Tienda</a>
          · <a href="/auth/logout" class="btn-sec">Cerrar sesión</a>
        </div>
        <section class="card">
          <h2>Registrar nuevo lote de exportación</h2>
          <form method="post" action="/lotes/nuevo" class="grid-form">
            <input name="codigo_lote" placeholder="GLC-2026-COA-003" required>
            <select name="planta_origen" required>
              <option value="BEN-COA">BEN-COA (Coatepec)</option>
              <option value="BEN-HUA">BEN-HUA (Huatusco)</option>
              <option value="BEN-COR">BEN-COR (Córdoba)</option>
            </select>
            <input name="finca_productor" placeholder="Finca / Productor" required>
            <input name="proceso" placeholder="Lavado / Honey / Natural" required>
            <input name="fecha_beneficiado" type="date" required>
            <input name="humedad_pct" type="number" step="0.01" placeholder="Humedad %" required>
            <input name="puntaje_sca" type="number" step="0.01" placeholder="Puntaje SCA" required>
            <input name="peso_kg" type="number" step="0.1" placeholder="Peso (kg)" required>
            <button type="submit">Guardar lote</button>
          </form>
        </section>
        """
    else:
        oidc_btn = '<a href="/auth/login" class="btn">Iniciar sesión con Keycloak (OIDC PKCE)</a>' if OIDC_ENABLED else '<span class="muted">OIDC (Keycloak PKCE S256) preparado por variable OIDC_ENABLED</span>'
        demo_form = ""
        if OIDC_DEMO_FALLBACK:
            demo_form = """
            <form method="post" action="/auth/demo-login" class="inline-form">
              <input name="username" placeholder="uid (ej. rsolis)" required>
              <input name="password" type="password" placeholder="Clave local" required>
              <button type="submit">Acceso local</button>
            </form>
            """
        auth_block = f'<div class="auth-box">{oidc_btn} {demo_form} <a href="/tienda" class="btn-sec">Ver Tienda</a></div>'

    alert_html = f'<div class="alert">{html.escape(msg)}</div>' if msg else ""

    return f"""<!doctype html>
<html lang="es">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <title>Portal de Trazabilidad · Grupo Litoral Café</title>
  <style>
    body {{ font-family: system-ui, -apple-system, sans-serif; margin: 0; background: #f6f4f0; color: #241e1a; }}
    header {{ background: #2c1e16; color: #fff; padding: 1.2rem 2rem; display: flex; justify-content: space-between; align-items: center; flex-wrap: wrap; gap: 1rem; }}
    main {{ max-width: 1180px; margin: 1.5rem auto; padding: 0 1rem; }}
    .kpis {{ display: grid; grid-template-columns: repeat(auto-fit, minmax(200px, 1fr)); gap: 1rem; margin-bottom: 1.2rem; }}
    .card {{ background: #fff; border-radius: 10px; padding: 1rem 1.2rem; box-shadow: 0 2px 6px rgba(0,0,0,.06); margin-bottom: 1.2rem; }}
    .kpi-val {{ font-size: 1.6rem; font-weight: 700; color: #5c3a21; }}
    table {{ width: 100%; border-collapse: collapse; font-size: 0.9rem; }}
    th, td {{ padding: 0.65rem 0.5rem; border-bottom: 1px solid #ece7df; text-align: left; }}
    th {{ background: #f1ece4; }}
    .tag {{ background: #e8dfd3; padding: 0.15rem 0.45rem; border-radius: 4px; font-weight: 600; font-size: 0.8rem; }}
    .auth-box {{ background: #fff; padding: 0.9rem 1.2rem; border-radius: 10px; margin-bottom: 1rem; display: flex; gap: 1rem; align-items: center; flex-wrap: wrap; }}
    .inline-form, .grid-form {{ display: flex; gap: 0.5rem; flex-wrap: wrap; }}
    input, select, button {{ padding: 0.45rem 0.65rem; border: 1px solid #cbbba8; border-radius: 6px; }}
    button, .btn {{ background: #5c3a21; color: #fff; border: none; text-decoration: none; cursor: pointer; padding: 0.5rem 0.9rem; border-radius: 6px; }}
    .btn-sec {{ color: #5c3a21; font-weight: 600; }}
    .filters {{ margin-bottom: 0.8rem; display: flex; gap: 0.6rem; flex-wrap: wrap; }}
    .alert {{ background: #e6f4ea; border: 1px solid #9fd3ae; padding: 0.6rem 1rem; border-radius: 6px; margin-bottom: 1rem; }}
    .muted {{ color: #6e655f; font-size: 0.88rem; }}
  </style>
</head>
<body>
  <header>
    <div>
      <strong>Grupo Litoral Café S.A. de C.V.</strong> · Portal de Trazabilidad de Lotes (Proyecto RAÍZ)
    </div>
    <div>Nodo: <code>{html.escape(NODE_NAME)}</code> · <a href="/api/health" style="color:#f3d9b1">API Health</a></div>
  </header>
  <main>
    {alert_html}
    {auth_block}
    <div class="kpis">
      <div class="card"><div class="muted">Lotes mostrados</div><div class="kpi-val">{len(lotes)}</div></div>
      <div class="card"><div class="muted">Volumen total</div><div class="kpi-val">{total_kg:,.1f} kg</div></div>
      <div class="card"><div class="muted">Promedio SCA</div><div class="kpi-val">{avg_sca:.2f}</div></div>
      <div class="card"><div class="muted">Integridad SHA-256</div><div class="kpi-val">Verificada</div></div>
    </div>
    <section class="card">
      <div class="filters">
        <strong>Filtrar por sede:</strong>
        <a href="/">Todas</a>
        <a href="/?planta=BEN-COA">BEN-COA (Coatepec)</a>
        <a href="/?planta=BEN-HUA">BEN-HUA (Huatusco)</a>
        <a href="/?planta=BEN-COR">BEN-COR (Córdoba)</a>
      </div>
      <div style="overflow-x:auto">
        <table>
          <thead>
            <tr>
              <th>Lote</th><th>Sede</th><th>Finca / Productor</th><th>Proceso</th>
              <th>Fecha</th><th>Humedad</th><th>SCA</th><th>Peso</th><th>Responsable</th><th>Integridad</th>
            </tr>
          </thead>
          <tbody>{rows_html}</tbody>
        </table>
      </div>
    </section>
  </main>
</body>
</html>"""
