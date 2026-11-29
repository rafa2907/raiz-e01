#!/usr/bin/env bash
# Ejecutar desde otra máquina con la CA pública y DNS efectivo de Xalapa.
set -euo pipefail
CA=${1:?Uso: validar-cliente-xalapa.sh CA.crt [--clave-stdin]}
IP=10.10.1.11
ZONA=int.litoralcafe.mx
LDAP=hq-xal-ldap01.$ZONA
SSO=sso.litoralcafe.mx
BASE=dc=litoralcafe,dc=mx
BIND=uid=svc-keycloak,ou=servicios,$BASE
ISSUER=https://$SSO/realms/litoralcafe

for transporte in +notcp +tcp; do
  for nombre in "hq-xal-idp01.$ZONA" "$LDAP" "$SSO"; do
    respuesta=$(dig "$transporte" +time=3 +tries=1 +short "@$IP" "$nombre" A)
    printf 'DNS %s %s A: %s\n' "$transporte" "$nombre" "$respuesta"
    [[ "$respuesta" == "$IP" ]]
  done
  respuesta=$(dig "$transporte" +time=3 +tries=1 +short "@$IP" -x "$IP")
  printf 'DNS %s %s PTR: %s\n' "$transporte" "$IP" "$respuesta"
  [[ "$respuesta" == "hq-xal-idp01.$ZONA." ]]
done

for destino in "$LDAP:636" "$SSO:443"; do
  nombre=${destino%:*}
  printf 'TLS %s\n' "$destino"
  timeout 10 openssl s_client -brief -verify_return_error -CAfile "$CA" \
    -connect "$destino" -servername "$nombre" -verify_hostname "$nombre" </dev/null
done

curl --fail --silent --show-error --max-time 10 --cacert "$CA" \
  "$ISSUER/.well-known/openid-configuration" |
  python3 -c 'import json, sys
issuer = json.load(sys.stdin)["issuer"]
if issuer != sys.argv[1]:
    raise SystemExit("Emisor inesperado")
print("Emisor verificado:", issuer)' "$ISSUER"

export LDAPTLS_CACERT="$CA" LDAPTLS_REQCERT=demand
rc=0
anonimo=$(ldapsearch -LLL -o nettimeout=5 -x -H "ldaps://$LDAP" \
  -b "$BASE" '(uid=uprueba)' dn) || rc=$?
if [[ "$rc" != 0 && "$rc" != 32 && "$rc" != 48 && "$rc" != 50 ]] ||
   grep -q '^dn:' <<<"$anonimo"; then
  echo "Consulta anónima: resultado inesperado ($rc)" >&2
  exit 1
fi
printf 'Consulta anónima sin entradas (LDAP rc=%s)\n' "$rc"

rc=0
ldapwhoami -o nettimeout=5 -x -H "ldap://$LDAP" -D "$BIND" \
  -w marcador-publico-no-valido || rc=$?
[[ "$rc" == 8 || "$rc" == 13 ]]
printf 'Bind simple sin TLS rechazado por política (LDAP rc=%s)\n' "$rc"

opciones_clave=(-W)
if [[ ${2:-} == --clave-stdin ]]; then
  opciones_clave=(-y /dev/stdin)
else
  echo 'Consulta LDAPS autenticada. Detén la captura antes de introducir la clave.'
fi
resultado=$(ldapsearch -LLL -o nettimeout=5 -x -H "ldaps://$LDAP" -D "$BIND" "${opciones_clave[@]}" \
  -b "ou=personas,$BASE" '(|(objectClass=organizationalUnit)(uid=uprueba))' memberOf)
for sede in xalapa coatepec huatusco cordoba; do
  grep -Fxi "dn: ou=$sede,ou=personas,$BASE" <<<"$resultado"
done
grep -Fxi "memberOf: cn=calidad-exportacion,ou=grupos,$BASE" <<<"$resultado"
