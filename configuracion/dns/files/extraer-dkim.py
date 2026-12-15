"""Lee un único TXT de OpenDKIM y emite solo su clave pública."""
import re
import sys


def extraer(registro, selector, dominio):
    tokens = re.findall(r'"[^"\\\r\n]*"|;[^\n]*|[()]|[^\s();"\\]+|\S', registro)
    tokens = [token for token in tokens if not token.startswith(";")]
    if not tokens:
        raise ValueError("El TXT público está vacío")
    owner = tokens.pop(0).lower()
    relative = f"{selector.lower()}._domainkey"
    if owner not in {relative, f"{relative}.{dominio.lower()}."}:
        raise ValueError("El selector o dominio del TXT no coincide")
    if tokens and tokens[0].isdigit():
        tokens.pop(0)
    if tokens and tokens[0].upper() == "IN":
        tokens.pop(0)
    if not tokens or tokens.pop(0).upper() != "TXT":
        raise ValueError("Se esperaba un registro TXT")
    if tokens and tokens[0] == "(" and tokens[-1] == ")":
        tokens = tokens[1:-1]
    if not tokens or any(not re.fullmatch(r'"[^"\\]*"', token) for token in tokens):
        raise ValueError("Fragmentos TXT inválidos")
    tags = {}
    for part in "".join(token[1:-1] for token in tokens).split(";"):
        if not part.strip():
            continue
        name, separator, value = part.partition("=")
        name = name.strip().lower()
        if not separator or name in tags:
            raise ValueError("Etiquetas DKIM inválidas o duplicadas")
        tags[name] = re.sub(r"\s+", "", value)
    key = tags.get("p", "")
    if (tags.get("v", "DKIM1") != "DKIM1" or tags.get("k", "rsa") != "rsa"
            or not re.fullmatch(r"[A-Za-z0-9+/]+={0,2}", key)):
        raise ValueError("El TXT no contiene una clave pública RSA DKIM")
    return key


if __name__ == "__main__":
    try:
        print(extraer(sys.stdin.read(), *sys.argv[1:]))
    except ValueError as exc:
        sys.exit(str(exc))
