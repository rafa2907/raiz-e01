#!/usr/bin/env python3
"""Genera secretos locales en .secrets/ de forma idempotente (nunca en Git)."""

import base64
import os
import secrets
import stat
import string
import subprocess
from pathlib import Path

ROOT_DIR = Path(__file__).resolve().parent.parent
SECRETS_DIR = ROOT_DIR / ".secrets"
SSH_DIR = SECRETS_DIR / "ssh"
WG_DIR = SECRETS_DIR / "wireguard"
PORTAL_ENV = SECRETS_DIR / "portal.env"

ALPHABET = string.ascii_letters + string.digits


def random_token(length: int = 28) -> str:
    return "".join(secrets.choice(ALPHABET) for _ in range(length))


def ensure_dir(path: Path, mode: int = 0o700) -> None:
    path.mkdir(parents=True, exist_ok=True)
    os.chmod(path, mode)


def ensure_portal_env() -> None:
    if PORTAL_ENV.exists():
        os.chmod(PORTAL_ENV, 0o600)
        return
    content = (
        f"POSTGRES_DB=trazabilidad\n"
        f"POSTGRES_USER=raiz_app\n"
        f"POSTGRES_PASSWORD={random_token(28)}\n"
        f"PORTAL_SECRET_KEY={random_token(36)}\n"
        f"PORTAL_DEMO_PASSWORD={random_token(16)}\n"
        f"LOADTEST_API_TOKEN={random_token(32)}\n"
    )
    PORTAL_ENV.write_text(content, encoding="utf-8")
    os.chmod(PORTAL_ENV, 0o600)


def ensure_ssh_key() -> None:
    priv = SSH_DIR / "raiz_nube_ed25519"
    pub = SSH_DIR / "raiz_nube_ed25519.pub"
    if priv.exists() and pub.exists():
        os.chmod(priv, 0o600)
        return
    subprocess.run(
        [
            "ssh-keygen",
            "-t",
            "ed25519",
            "-N",
            "",
            "-C",
            "raiz-e01-nube",
            "-f",
            str(priv),
        ],
        check=True,
        stdout=subprocess.DEVNULL,
    )
    os.chmod(priv, 0o600)


def generate_wg_keypair() -> tuple[str, str]:
    from cryptography.hazmat.primitives.asymmetric.x25519 import X25519PrivateKey
    from cryptography.hazmat.primitives.serialization import (
        Encoding,
        NoEncryption,
        PrivateFormat,
        PublicFormat,
    )

    priv_obj = X25519PrivateKey.generate()
    priv_b64 = base64.b64encode(
        priv_obj.private_bytes(Encoding.Raw, PrivateFormat.Raw, NoEncryption())
    ).decode("ascii")
    pub_b64 = base64.b64encode(
        priv_obj.public_key().public_bytes(Encoding.Raw, PublicFormat.Raw)
    ).decode("ascii")
    return priv_b64, pub_b64


def ensure_wireguard_keys() -> None:
    for prefix in ("server", "lab"):
        priv_path = WG_DIR / f"{prefix}_private.key"
        pub_path = WG_DIR / f"{prefix}_public.key"
        if priv_path.exists() and pub_path.exists():
            os.chmod(priv_path, 0o600)
            continue
        priv_b64, pub_b64 = generate_wg_keypair()
        priv_path.write_text(priv_b64 + "\n", encoding="utf-8")
        pub_path.write_text(pub_b64 + "\n", encoding="utf-8")
        os.chmod(priv_path, 0o600)


def main() -> None:
    ensure_dir(SECRETS_DIR, 0o700)
    ensure_dir(SSH_DIR, 0o700)
    ensure_dir(WG_DIR, 0o700)
    ensure_portal_env()
    ensure_ssh_key()
    ensure_wireguard_keys()
    print(f"Secretos listos e idempotentes en {SECRETS_DIR}")


if __name__ == "__main__":
    main()
