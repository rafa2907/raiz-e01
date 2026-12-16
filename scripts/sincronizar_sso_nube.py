#!/usr/bin/env python3
"""Sincroniza secretos y orígenes OIDC entre Xalapa (Keycloak) y Nube (portal/tienda)."""

import argparse
import json
import os
import subprocess
import sys
from pathlib import Path

import yaml

ROOT_DIR = Path(__file__).resolve().parent.parent
TF_DIR = ROOT_DIR / "aprovisionamiento" / "nube"
SECRETS_DIR = ROOT_DIR / ".secrets"
VAULT_FILE = ROOT_DIR / "inventario" / "group_vars" / "all" / "vault.yml"
VAULT_PASS = ROOT_DIR / ".vault_pass"
PKI_CA = ROOT_DIR / "pki" / "ca.crt"
ISSUER_URL = "https://sso.litoralcafe.mx/realms/litoralcafe"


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


def read_vault_oidc_secrets() -> tuple[str, str]:
    res = subprocess.run(
        [
            "ansible-vault",
            "view",
            "--vault-password-file",
            str(VAULT_PASS),
            str(VAULT_FILE),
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
    args = parser.parse_args()

    missing = [str(p.relative_to(ROOT_DIR)) for p in (VAULT_PASS, VAULT_FILE, PKI_CA) if not p.exists()]
    if missing:
        msg = f"Faltan insumos de Xalapa para SSO automático ({', '.join(missing)})."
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

    portal_sec, tienda_sec = read_vault_oidc_secrets()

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

    print(f"SSO sincronizado para {portal_url} y {tienda_url}")
    print(f"Archivos generados (0600): {nube_oidc_path.relative_to(ROOT_DIR)}, {xalapa_oidc_path.relative_to(ROOT_DIR)}")


if __name__ == "__main__":
    main()
