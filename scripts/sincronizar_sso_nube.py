#!/usr/bin/env python3
"""Sincroniza secretos, CA activa y orígenes OIDC entre Xalapa (Keycloak) y Nube (portal/tienda)."""

import argparse
import json
import os
import shutil
import subprocess
import sys
from pathlib import Path

import yaml

ROOT_DIR = Path(__file__).resolve().parent.parent
TF_DIR = ROOT_DIR / "aprovisionamiento" / "nube"
SECRETS_DIR = ROOT_DIR / ".secrets"
ISSUER_URL = "https://sso.litoralcafe.mx/realms/litoralcafe"


def resolve_xalapa_paths() -> tuple[Path, Path, Path]:
    state_base = Path(os.environ.get("XDG_STATE_HOME") or (Path.home() / ".local" / "state")).resolve()
    xal_state = state_base / "raiz-e01" / "xalapa"
    state_pass = xal_state / "vault-pass"
    state_vault = xal_state / "inventario" / "group_vars" / "all" / "vault.yml"
    state_ca = xal_state / "pki" / "ca.crt"
    if state_pass.exists() and state_vault.exists() and state_ca.exists():
        return state_pass, state_vault, state_ca
    return (
        ROOT_DIR / ".vault_pass",
        ROOT_DIR / "inventario" / "group_vars" / "all" / "vault.yml",
        ROOT_DIR / "pki" / "ca.crt",
    )


def read_tofu_domains() -> tuple[str, str, str, str]:
    res = subprocess.run(
        ["tofu", f"-chdir={TF_DIR}", "output", "-json"],
        capture_output=True,
        text=True,
    )
    if res.returncode != 0:
        raise RuntimeError(f"Error leyendo outputs de OpenTofu: {res.stderr.strip()}")
    data = json.loads(res.stdout)
    portal_domain = data.get("portal_domain", {}).get("value", "")
    tienda_domain = data.get("tienda_domain", {}).get("value", "")
    portal_url = data.get("portal_https_url", {}).get("value", "")
    tienda_url = data.get("tienda_https_url", {}).get("value", "")
    if not portal_domain or not tienda_domain:
        raise RuntimeError("Faltan portal_domain o tienda_domain en outputs de OpenTofu.")
    return portal_domain, tienda_domain, portal_url, tienda_url


def read_vault_oidc_secrets(vault_pass: Path, vault_file: Path) -> tuple[str, str]:
    res = subprocess.run(
        [
            "ansible-vault",
            "view",
            "--vault-password-file",
            str(vault_pass),
            str(vault_file),
        ],
        capture_output=True,
        text=True,
    )
    if res.returncode != 0:
        raise RuntimeError(f"Error leyendo Vault de Xalapa: {res.stderr.strip()}")
    vault_data = yaml.safe_load(res.stdout) or {}
    oidc_secretos = vault_data.get("vault_oidc_secretos", {})
    portal_sec = oidc_secretos.get("portal-trazabilidad", "")
    tienda_sec = oidc_secretos.get("tienda", "")
    if not portal_sec or not tienda_sec:
        raise RuntimeError("Faltan secretos 'portal-trazabilidad' o 'tienda' en vault_oidc_secretos.")
    return str(portal_sec), str(tienda_sec)


def write_secret_yaml(path: Path, payload: dict) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(yaml.safe_dump(payload, sort_keys=False, allow_unicode=True), encoding="utf-8")
    os.chmod(path, 0o600)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--if-available", action="store_true", help="No fallar si falta Vault/PKI de Xalapa")
    parser.add_argument("--portal-domain", default="", help="Dominio HTTPS del portal (opcional)")
    parser.add_argument("--tienda-domain", default="", help="Dominio HTTPS de la tienda (opcional)")
    parser.add_argument("--sso-ip", default="10.10.240.2", help="IP alcanzable desde nube-app01 hacia Keycloak:443")
    args = parser.parse_args()

    vault_pass, vault_file, pki_ca = resolve_xalapa_paths()
    missing = [str(p) for p in (vault_pass, vault_file, pki_ca) if not p.exists()]
    if missing:
        msg = f"Faltan insumos de Xalapa para SSO ({', '.join(missing)})."
        if args.if_available:
            print(f"AVISO: {msg} Se mantiene modo local/demo en la nube.")
            return
        print(f"ERROR: {msg}", file=sys.stderr)
        sys.exit(1)

    if args.portal_domain and args.tienda_domain:
        portal_domain = args.portal_domain.strip()
        tienda_domain = args.tienda_domain.strip()
        portal_url = f"https://{portal_domain}"
        tienda_url = f"https://{tienda_domain}"
    else:
        portal_domain, tienda_domain, portal_url, tienda_url = read_tofu_domains()

    portal_sec, tienda_sec = read_vault_oidc_secrets(vault_pass, vault_file)

    SECRETS_DIR.mkdir(parents=True, exist_ok=True)
    synced_ca = SECRETS_DIR / "xalapa_ca.crt"
    shutil.copyfile(pki_ca, synced_ca)
    os.chmod(synced_ca, 0o644)

    nube_oidc_path = SECRETS_DIR / "nube_oidc.yml"
    xalapa_oidc_path = SECRETS_DIR / "xalapa_nube_oidc.yml"

    write_secret_yaml(
        nube_oidc_path,
        {
            "oidc_enabled": True,
            "oidc_demo_fallback": False,
            "oidc_issuer_url": ISSUER_URL,
            "oidc_client_id": "portal-trazabilidad",
            "oidc_client_secret": portal_sec,
            "oidc_tienda_client_id": "tienda",
            "oidc_tienda_client_secret": tienda_sec,
            "tienda_domain": tienda_domain,
            "sso_internal_ip": args.sso_ip,
        },
    )
    write_secret_yaml(
        xalapa_oidc_path,
        {
            "idp_oidc_produccion": True,
            "idp_portal_origen": portal_url,
            "idp_tienda_origen": tienda_url,
        },
    )

    print(f"SSO sincronizado desde {pki_ca.parent.parent.name} para {portal_url} y {tienda_url}")
    print(f"Archivos generados: {nube_oidc_path.relative_to(ROOT_DIR)}, {xalapa_oidc_path.relative_to(ROOT_DIR)}, {synced_ca.relative_to(ROOT_DIR)}")


if __name__ == "__main__":
    main()
