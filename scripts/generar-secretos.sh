#!/usr/bin/env bash
# Genera secretos aleatorios y los cifra con Ansible Vault. No sobrescribe los existentes.
set -euo pipefail
cd "$(dirname "$0")/.."
VAULT=${RAIZ_VAULT_FILE:-inventario/group_vars/all/vault.yml}
PASS=${VAULT_PASS_FILE:-.vault_pass}
umask 077
if [ -e "$VAULT" ]; then
  [ -s "$PASS" ] || { echo "Existe el Vault y falta su clave; restaura la clave original." >&2; exit 1; }
  ansible-vault view --vault-password-file "$PASS" "$VAULT" >/dev/null
  echo "$VAULT ya existe y es legible: se conserva"
  exit 0
fi
[ -s "$PASS" ] || (set -o noclobber; openssl rand -hex 32 > "$PASS")
s() { openssl rand -hex 16; }   # solo [0-9a-f]: sin problemas de comillas en .env ni JSON
TMP=$(mktemp "${VAULT}.XXXXXX")
trap 'rm -f "$TMP"' EXIT
cat <<YAML | ansible-vault encrypt --vault-password-file "$PASS" --output "$TMP" >/dev/null
vault_ldap_admin_clave: "$(s)"
vault_ldap_svc:
  keycloak: "$(s)"
  correo: "$(s)"
  nas: "$(s)"
  monitoreo: "$(s)"
  portal: "$(s)"
vault_usuarios_clave_inicial: "Raiz-$(openssl rand -hex 6)"
vault_kc_db_clave: "$(s)"
vault_kc_admin_cliente_secreto: "$(s)"
vault_oidc_secretos:
  portal-trazabilidad: "$(s)"
  tienda: "$(s)"
  monitoreo: "$(s)"
  webmail: "$(s)"
YAML
# Publicar el archivo cifrado sin sobrescribir un Vault que apareció en paralelo.
ln "$TMP" "$VAULT"
echo "Creado y cifrado $VAULT"
