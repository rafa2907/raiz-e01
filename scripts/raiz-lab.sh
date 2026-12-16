#!/usr/bin/env bash
# Orquestador del laboratorio local RAÍZ en VirtualBox (make up / make destroy).
#
#   scripts/raiz-lab.sh up          preflight + fases + verificación
#   scripts/raiz-lab.sh verificar   solo la verificación integral
#   scripts/raiz-lab.sh preflight   comprobaciones sin tocar ninguna VM
#   scripts/raiz-lab.sh estado      VMs del laboratorio, RAM y pausas
#   scripts/raiz-lab.sh reanudar    reanuda VMs pausadas mientras haya RAM
#   scripts/raiz-lab.sh inventario  grafo del inventario unificado
#   scripts/raiz-lab.sh destroy     borra las VMs de A, B y C (CONFIRMAR_BORRADO_VM=SI)
#
# Fases de up, en el orden acordado por el equipo (RAIZ_FASES para acotar):
#   xalapa    A: hq-xal-idp01 con DNS base, LDAP y Keycloak (make crear SEDE=xalapa)
#   coatepec  B: ben-coa-nas01 y ben-coa-mail01 con correo y OpenDKIM (make coatepec-up)
#   dkim      A+B: p= de raiz2026.txt -> zona apex de BIND (make xalapa-dns-correo)
#   huatusco  C: hq-xal-mon01 (Zabbix) y ben-hua-srv01 (make lab-c-up)
#   cordoba   C: ben-cor-dc01, AD DS ad.litoralcafe.mx (make lab-c-up)
#   verificar validaciones de cada sede y resolución DNS cruzada Xalapa<->Córdoba
#
# RAM: las seis VMs piden ~13.8 GB. Antes de encender o crear una VM se exige
# su RAM + RAIZ_MARGEN_RAM_MB (1024) libres en MemAvailable; si no alcanza se
# pausan con savestate, en este orden, VMs que la fase no necesita:
# ben-coa-nas01, ben-hua-srv01, ben-coa-mail01, hq-xal-idp01, ben-cor-dc01.
# hq-xal-mon01 nunca se pausa. Las pausas quedan en .secrets/lab/pausadas.
#
# Solo toca VMs con los nombres del plan y, en destroy, solo las que cada
# integrante reconoce como propias (manifiesto de A, marca de C, nombres de B).
# La nube (D) es un paso aparte: make nube-up / make nube-destroy.
set -euo pipefail
cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.."
RAIZ=$PWD

MAKE_CMD=${MAKE:-make}
MARGEN_MB=${RAIZ_MARGEN_RAM_MB:-1024}
ESTADO=.secrets/lab
PAUSADAS=$ESTADO/pausadas
KNOWN_COA=$ESTADO/known_hosts_coatepec
VARS_INTEGRACION=$RAIZ/configuracion/vars/integracion.yml
INV_C=configuracion/inventarios/integrante_c.yml
INV_COA=configuracion/inventarios/coatepec_lab.yml
XALAPA_DIR=${XDG_STATE_HOME:-$HOME/.local/state}/raiz-e01/xalapa
XALAPA_INV=$XALAPA_DIR/inventario/hosts.yml
FASES=${RAIZ_FASES:-xalapa coatepec dkim huatusco cordoba verificar}
RED_LAN=${RAIZ_INTNET:-raiz-lan}
export ANSIBLE_CONFIG=$RAIZ/configuracion/ansible.cfg

# nombre -> "RAM_MB puerto_NAT integrante"; la RAM real se lee de VirtualBox si la VM existe.
declare -A PLAN=(
  [hq-xal-idp01]="3072 2211 A"
  [ben-coa-mail01]="2048 ${RAIZ_COA_MAIL_SSH:-2213} B"
  [ben-coa-nas01]="2048 ${RAIZ_COA_NAS_SSH:-2214} B"
  [hq-xal-mon01]="2048 2212 C"
  [ben-hua-srv01]="1536 2233 C"
  [ben-cor-dc01]="3072 55985 C"
)
ORDEN=(hq-xal-idp01 ben-coa-mail01 ben-coa-nas01 hq-xal-mon01 ben-hua-srv01 ben-cor-dc01)
ORDEN_PAUSA=(ben-coa-nas01 ben-hua-srv01 ben-coa-mail01 hq-xal-idp01 ben-cor-dc01)
# Nodos que control-xalapa.py acepta como pares en raiz-lan (PROJECT_PEERS).
PARES_XALAPA=(hq-xal-mon01 ben-coa-mail01 ben-coa-nas01 ben-cor-dc01 ben-hua-srv01 nube-app01)

log() { printf '\n\033[1;36m[raiz-lab %(%H:%M:%S)T]\033[0m %s\n' -1 "$*"; }
aviso() { printf '\033[1;33m[raiz-lab] AVISO:\033[0m %s\n' "$*" >&2; }
error() { printf '\033[1;31m[raiz-lab] ERROR:\033[0m %s\n' "$*" >&2; exit 1; }

# --- VirtualBox ---------------------------------------------------------------
info_vm() { VBoxManage showvminfo "$1" --machinereadable 2>/dev/null || true; }
existe() { VBoxManage showvminfo "$1" >/dev/null 2>&1; }
estado() { info_vm "$1" | sed -n 's/^VMState="\(.*\)"$/\1/p'; }
corre() { [[ "$(estado "$1")" == running ]]; }
uuid_vm() { info_vm "$1" | sed -n 's/^UUID="\(.*\)"$/\1/p'; }
ram_vm() {
  local m
  m=$(info_vm "$1" | sed -n 's/^memory=//p')
  echo "${m:-${PLAN[$1]%% *}}"
}
ram_libre() { awk '/^MemAvailable:/ {print int($2 / 1024)}' /proc/meminfo; }
contiene() { local x=$1; shift; local y; for y in "$@"; do [[ "$x" == "$y" ]] && return 0; done; return 1; }

registrar_pausa() {
  mkdir -p "$ESTADO"
  grep -qxF "$1" "$PAUSADAS" 2>/dev/null || echo "$1" >>"$PAUSADAS"
}
quitar_pausa() { [[ -f "$PAUSADAS" ]] && sed -i "/^$1\$/d" "$PAUSADAS" || true; }

pausar() {
  corre "$1" || return 0
  log "Pausando $1 (savestate, libera $(ram_vm "$1") MB)..."
  VBoxManage controlvm "$1" savestate
  registrar_pausa "$1"
  sleep 3
}

# asegurar_ram MB vm-que-se-conservan...
asegurar_ram() {
  local necesita=$1 vm libre; shift
  while libre=$(ram_libre); ((libre < necesita + MARGEN_MB)); do
    vm=""
    for v in "${ORDEN_PAUSA[@]}"; do
      if corre "$v" && ! contiene "$v" "$@"; then vm=$v; break; fi
    done
    [[ -n "$vm" ]] || error "Faltan $((necesita + MARGEN_MB - libre)) MB de RAM y no queda VM que pausar (se conservan: $*). Cierra programas del anfitrión y reintenta."
    pausar "$vm"
  done
}

# Una VM reanudada desde savestate vuelve con el reloj de cuando se pausó;
# con horas de atraso apt rechaza las firmas de Debian y Kerberos falla. Se
# ajusta con la hora del anfitrión en cuanto responde (NTP afina después).
# Los roles de C repiten la comprobación por si se reanudan a mano.
ajustar_hora() {
  local vm=$1 i epoch linux windows
  # Solo si el desfase supera 60 s (el anfitrión puede no estar en NTP);
  # después NTP afina con la hora real.
  linux='d=$(( $(date -u +%s) - __EPOCH__ )); if [ "${d#-}" -gt 60 ]; then date -u -s "@__EPOCH__" >/dev/null;
    systemctl restart systemd-timesyncd 2>/dev/null || systemctl restart chrony 2>/dev/null; echo ajustada;
    else echo bien; fi'
  windows='$d = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds() - __EPOCH__; if ([math]::Abs($d) -gt 60) {
    Set-Date -Date ([DateTimeOffset]::FromUnixTimeSeconds(__EPOCH__).LocalDateTime) | Out-Null;
    w32tm /resync /nowait | Out-Null; "ajustada" } else { "bien" }'
  for i in $(seq 1 20); do
    epoch=$(date -u +%s)
    case "$vm" in
      hq-xal-idp01)
        ssh_xalapa sudo -n sh -c "${linux//__EPOCH__/$epoch}" >/dev/null 2>&1 && break ;;
      ben-coa-*)
        ansible -i "$INV_COA" "$vm" -b -m ansible.builtin.shell -a "${linux//__EPOCH__/$epoch}" >/dev/null 2>&1 && break ;;
      ben-cor-dc01)
        ansible -i "$INV_C" "$vm" -m ansible.windows.win_shell -a "${windows//__EPOCH__/$epoch}" >/dev/null 2>&1 && break ;;
      *)
        ansible -i "$INV_C" "$vm" -b -m ansible.builtin.shell -a "${linux//__EPOCH__/$epoch}" >/dev/null 2>&1 && break ;;
    esac
    sleep 3
  done
  if ((i < 20)); then echo "  hora de $vm revisada tras reanudarla (se ajusta si difería > 60 s)"; else
    aviso "No pude revisar la hora de $vm tras reanudarla; NTP la corregirá más tarde."; fi
}

# preparar vm...: libera RAM para las VMs indicadas que no corren y enciende
# las que ya existen; las que no existen las crea el script de su sede.
preparar() {
  local vm necesita=0
  for vm in "$@"; do corre "$vm" || necesita=$((necesita + $(ram_vm "$vm"))); done
  ((necesita == 0)) || asegurar_ram "$necesita" "$@" hq-xal-mon01
  for vm in "$@"; do
    if existe "$vm" && ! corre "$vm"; then
      local antes
      antes=$(estado "$vm")
      log "Encendiendo $vm ($antes)..."
      VBoxManage startvm "$vm" --type headless >/dev/null
      [[ "$antes" != saved ]] || ajustar_hora "$vm"
    fi
    quitar_pausa "$vm"
  done
}

# --- Xalapa (A) -----------------------------------------------------------------
xalapa_uuid_manifiesto() {
  [[ -f "$XALAPA_DIR/recursos.json" ]] || return 0
  python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["vm"])' "$XALAPA_DIR/recursos.json"
}
pares_xalapa() {
  local vm u
  for vm in "${PARES_XALAPA[@]}"; do u=$(uuid_vm "$vm"); [[ -z "$u" ]] || printf '%s ' "$u"; done
}
make_xalapa() {
  XALAPA_PARES_VBOX="$(pares_xalapa)" XALAPA_VARS_FILE="$VARS_INTEGRACION" \
    "$MAKE_CMD" --no-print-directory "$@"
}
ssh_xalapa() { ./aprovisionamiento/lab/xalapa-vm.sh ssh "$@"; }

# --- Preflight ----------------------------------------------------------------
preflight() {
  local faltan="" c vm u propia puerto linea propietario nombre nic ajenas=""
  log "Preflight (sin tocar VMs)"
  for c in VBoxManage ansible ansible-playbook ansible-inventory python3 genisoimage xorriso curl \
           ssh ssh-keyscan gpg; do
    command -v "$c" >/dev/null || faltan="$faltan $c"
  done
  [[ -z "$faltan" ]] || error "Faltan herramientas:$faltan (make deps)"

  # 1. La hq-xal-idp01 debe ser la del ciclo de A (manifiesto), no una manual.
  u=$(uuid_vm hq-xal-idp01)
  propia=$(xalapa_uuid_manifiesto)
  if [[ -n "$u" && "$u" != "$propia" ]]; then
    error "Existe una VM hq-xal-idp01 ($u) que no creó control-xalapa.py (manifiesto: ${propia:-ninguno}).
  Este script no la toca. Apágala, renómbrala y sácala de $RED_LAN tú, por ejemplo:
    VBoxManage controlvm hq-xal-idp01 acpipowerbutton
    VBoxManage modifyvm hq-xal-idp01 --name hq-xal-idp01-manual
    VBoxManage modifyvm hq-xal-idp01-manual --intnetN $RED_LAN-manual   (N = NIC en $RED_LAN)
  y vuelve a correr make up."
  fi

  # 2. Puertos NAT: cada puerto del plan solo puede reenviarlo su VM.
  # 3. raiz-lan: solo los seis nodos del plan. control-xalapa.py rechaza
  #    cualquier otra VM conectada, aunque esté apagada; aquí se detecta antes
  #    de crear nada.
  declare -A uso=()
  while IFS= read -r linea; do
    nombre=${linea#\"}; nombre=${nombre%%\"*}
    u=${linea##*\{}; u=${u%\}}
    local info_u
    info_u=$(info_vm "$u")
    while IFS= read -r puerto; do uso[$puerto]="$nombre|$(estado "$u")"; done < <(
      sed -n 's/^Forwarding([0-9]*)="[^,]*,tcp,[^,]*,\([0-9]*\),.*/\1/p' <<<"$info_u")
    nic=$(sed -n "s/^intnet\([0-9]*\)=\"$RED_LAN\"$/\1/p" <<<"$info_u" | head -1)
    if [[ -n "$nic" ]] && ! contiene "$nombre" "${ORDEN[@]}"; then
      ajenas+="    $nombre ($(estado "$u"), NIC $nic):"$'\n'
      ajenas+="      VBoxManage controlvm \"$nombre\" acpipowerbutton   # si está encendida"$'\n'
      ajenas+="      VBoxManage modifyvm \"$nombre\" --intnet$nic $RED_LAN-fuera"$'\n'
    fi
  done < <(VBoxManage list vms)
  if [[ -n "$ajenas" ]]; then
    error "Hay VMs fuera del plan conectadas a la red interna $RED_LAN; Xalapa (A) se negaría a
  arrancar. Este script no las toca: desconéctalas tú (se puede revertir con --intnetN $RED_LAN):
$ajenas"
  fi
  for vm in "${ORDEN[@]}"; do
    puerto=$(cut -d' ' -f2 <<<"${PLAN[$vm]}")
    [[ -n "${uso[$puerto]:-}" ]] || continue
    propietario=${uso[$puerto]%%|*}
    [[ "$propietario" == "$vm" ]] && continue
    if [[ "${uso[$puerto]#*|}" == running ]]; then
      error "El puerto NAT $puerto de $vm lo usa la VM encendida $propietario."
    fi
    aviso "El puerto NAT $puerto de $vm también lo tiene $propietario (apagada); no la enciendas a la vez."
  done

  # 4. Disco y RAM.
  local disco ram_total
  disco=$(df --output=avail -BG "$HOME" | tail -1 | tr -dc 0-9)
  ((disco >= 40)) || aviso "Solo hay ${disco} GB libres en $HOME; un ciclo completo desde cero usa ~40 GB."
  ram_total=$(awk '/^MemTotal:/ {print int($2 / 1024)}' /proc/meminfo)
  # Fase más exigente: Córdoba con mon01 + dc01 (5120 MB) + margen.
  ((ram_total >= 5120 + MARGEN_MB + 2048)) || error "El anfitrión tiene ${ram_total} MB; hacen falta al menos $((5120 + MARGEN_MB + 2048)) MB."
  log "Preflight OK: herramientas, VMs ajenas en $RED_LAN, puertos NAT ($(printf '%s ' "${!uso[@]}" | wc -w) en uso), ${disco} GB en disco, $(ram_libre)/${ram_total} MB de RAM libres."
}

# --- Fases ----------------------------------------------------------------------
fase_xalapa() {
  log "Fase 1/5 · Xalapa (A): DNS base, directorio e identidad en hq-xal-idp01"
  preparar hq-xal-idp01
  make_xalapa crear SEDE=xalapa
}

fase_coatepec() {
  log "Fase 2/5 · Coatepec (B): NAS y correo con OpenDKIM"
  preparar ben-coa-nas01 ben-coa-mail01
  "$MAKE_CMD" --no-print-directory coatepec-up
  mkdir -p "$ESTADO"
  local tmp vm puerto
  tmp=$(mktemp)
  for vm in ben-coa-mail01 ben-coa-nas01; do
    puerto=$(cut -d' ' -f2 <<<"${PLAN[$vm]}")
    ssh-keyscan -T 10 -t ed25519 -p "$puerto" 127.0.0.1 >>"$tmp" 2>/dev/null ||
      error "No se pudo leer la llave SSH de $vm en 127.0.0.1:$puerto"
  done
  install -m 600 "$tmp" "$KNOWN_COA"
  rm -f "$tmp"
}

fase_dkim() {
  log "Fase 3/5 · DKIM dinámico: raiz2026.txt de ben-coa-mail01 -> zona apex de BIND en hq-xal-idp01"
  [[ -s "$KNOWN_COA" ]] || error "Falta $KNOWN_COA: corre antes la fase coatepec."
  preparar hq-xal-idp01 ben-coa-mail01
  RAIZ_INVENTARIO="$RAIZ/$INV_COA" make_xalapa xalapa-dns-correo
}

fase_huatusco() {
  log "Fase 4/5 · Monitoreo (hq-xal-mon01) y Huatusco (ben-hua-srv01)"
  pausar ben-coa-nas01   # ya configurado; no participa en lo que sigue
  preparar hq-xal-mon01 ben-hua-srv01
  "$MAKE_CMD" --no-print-directory lab-c-up VMS="hq-xal-mon01 ben-hua-srv01" \
    LIMIT=hq-xal-mon01,ben-hua-srv01
}

fase_cordoba() {
  log "Fase 5/5 · Córdoba: ben-cor-dc01 (AD DS ad.litoralcafe.mx) y su alta en Zabbix"
  preparar ben-cor-dc01 hq-xal-mon01
  "$MAKE_CMD" --no-print-directory lab-c-up VMS="ben-cor-dc01" LIMIT=ben-cor-dc01,hq-xal-mon01
}

esperar_ssh_xalapa() {
  local i
  for i in $(seq 1 40); do ssh_xalapa true 2>/dev/null && return 0; sleep 3; done
  error "hq-xal-idp01 no responde por SSH."
}

fase_verificar() {
  local fallos=0 r
  log "Verificación · Xalapa (validar-xalapa.yml de A, incluye DKIM publicado)"
  preparar hq-xal-idp01
  esperar_ssh_xalapa
  make_xalapa validar SEDE=xalapa || fallos=$((fallos + 1))
  # Con hq-xal-idp01 encendida: la verificación de Coatepec puede pausarla.
  log "Verificación · registros de correo servidos por BIND en Xalapa"
  r=$(ssh_xalapa dig +short @127.0.0.1 raiz2026._domainkey.litoralcafe.mx TXT || true)
  if [[ "$r" == *p=* ]]; then echo "DKIM raiz2026 publicado: ${r:0:60}..."; else
    aviso "BIND no devuelve el TXT DKIM raiz2026"; fallos=$((fallos + 1)); fi
  ssh_xalapa dig +short @127.0.0.1 litoralcafe.mx MX || fallos=$((fallos + 1))

  log "Verificación · Coatepec (inventario unificado, sin -K)"
  preparar ben-coa-mail01 ben-coa-nas01
  ansible -i "$INV_COA" coatepec -m ansible.builtin.ping || fallos=$((fallos + 1))
  ansible -i "$INV_COA" correo -b -m ansible.builtin.command \
    -a 'systemctl is-active postfix dovecot opendkim' || fallos=$((fallos + 1))

  log "Verificación · Huatusco, Córdoba y monitoreo (idempotencia: --check --diff)"
  pausar ben-coa-nas01
  preparar hq-xal-mon01 ben-hua-srv01 ben-cor-dc01
  "$MAKE_CMD" --no-print-directory lab-c-check || fallos=$((fallos + 1))
  "$MAKE_CMD" --no-print-directory lab-c-verificar || fallos=$((fallos + 1))

  log "Verificación · DNS cruzado Xalapa <-> Córdoba sobre raiz-lan /16"
  pausar ben-hua-srv01
  preparar hq-xal-idp01 ben-cor-dc01
  esperar_ssh_xalapa
  # Recién reanudadas, cada lado puede tener en caché el fallo de cuando el
  # otro estaba pausado: se vacía la caché y se reintenta hasta ~45 s.
  ssh_xalapa sudo -n rndc flush >/dev/null 2>&1 || true
  ansible -i "$INV_C" ben-cor-dc01 -m ansible.windows.win_shell -a 'Clear-DnsServerCache -Force' \
    >/dev/null 2>&1 || true
  for _ in $(seq 1 15); do
    r=$(ssh_xalapa dig +short @127.0.0.1 ben-cor-dc01.ad.litoralcafe.mx A || true)
    [[ "$r" == 10.10.49.10 ]] && break; sleep 3
  done
  if [[ "$r" == 10.10.49.10 ]]; then echo "Xalapa -> Córdoba: ben-cor-dc01.ad.litoralcafe.mx = $r"; else
    aviso "Xalapa no resuelve ben-cor-dc01.ad.litoralcafe.mx (obtuvo: '${r}')"; fallos=$((fallos + 1)); fi
  for _ in $(seq 1 15); do
    r=$(ansible -i "$INV_C" ben-cor-dc01 -o -m ansible.windows.win_shell \
        -a '(Resolve-DnsName hq-xal-idp01.int.litoralcafe.mx -Type A -Server 127.0.0.1 -DnsOnly).IPAddress' 2>&1 || true)
    [[ "$r" == *10.10.1.11* ]] && break; sleep 3
  done
  if [[ "$r" == *10.10.1.11* ]]; then echo "Córdoba -> Xalapa: hq-xal-idp01.int.litoralcafe.mx = 10.10.1.11"; else
    aviso "Córdoba no resuelve hq-xal-idp01.int.litoralcafe.mx: $r"; fallos=$((fallos + 1)); fi

  cmd_estado
  ((fallos == 0)) || error "Verificación con $fallos fallo(s); revisa los mensajes de arriba."
  log "Laboratorio RAÍZ verificado: Xalapa, Coatepec, Huatusco, Córdoba y monitoreo."
}

# --- Comandos -------------------------------------------------------------------
cmd_estado() {
  local vm e
  log "Estado del laboratorio (RAM libre: $(ram_libre) MB)"
  printf '  %-16s %-4s %-10s %7s %6s\n' VM Int. Estado RAM_MB NAT
  for vm in "${ORDEN[@]}"; do
    e=$(estado "$vm"); e=${e:-no-existe}
    printf '  %-16s %-4s %-10s %7s %6s\n' "$vm" "${PLAN[$vm]##* }" "$e" "$(ram_vm "$vm")" \
      "$(cut -d' ' -f2 <<<"${PLAN[$vm]}")"
  done
  if [[ -s "$PAUSADAS" ]]; then
    echo "  Pausadas por RAM: $(tr '\n' ' ' <"$PAUSADAS")(make lab-reanudar)"
  fi
}

cmd_reanudar() {
  local vm
  [[ -s "$PAUSADAS" ]] || { echo "No hay VMs pausadas."; return 0; }
  while IFS= read -r vm; do
    if (($(ram_libre) >= $(ram_vm "$vm") + MARGEN_MB)); then
      log "Reanudando $vm..."
      VBoxManage startvm "$vm" --type headless >/dev/null
      ajustar_hora "$vm"
      quitar_pausa "$vm"
    else
      aviso "Sin RAM para reanudar $vm ($(ram_vm "$vm") MB + margen); sigue pausada."
    fi
  done < <(cat "$PAUSADAS")
  cmd_estado
}

cmd_inventario() {
  local inv=(-i "$INV_C" -i "$INV_COA")
  [[ -f "$XALAPA_INV" ]] && inv+=(-i "$XALAPA_INV")
  [[ -f "$XALAPA_INV" ]] || aviso "Xalapa aún no tiene inventario ($XALAPA_INV): se crea en la fase xalapa."
  ansible-inventory "${inv[@]}" --graph
}

cmd_up() {
  local f inicio=$SECONDS
  preflight
  if [[ "${RAIZ_LAB_INPUTS_READY:-}" != SI ]]; then
    log "Validando secretos y fuentes de las VMs de Integrante C antes del despliegue."
    "$MAKE_CMD" --no-print-directory lab-c-preparar
  fi
  local t resumen=""
  for f in $FASES; do
    declare -F "fase_$f" >/dev/null || error "Fase desconocida: $f"
    t=$SECONDS
    "fase_$f"
    resumen+="$(printf '\n  %-10s %3d min %02d s' "$f" $(((SECONDS - t) / 60)) $(((SECONDS - t) % 60)))"
  done
  log "make up terminado en $(((SECONDS - inicio) / 60)) min $(((SECONDS - inicio) % 60)) s.${resumen}"
}

descartar_pausa() {
  [[ "$(estado "$1")" == saved ]] || return 0
  VBoxManage discardstate "$1"
}

cmd_destroy() {
  local vm u
  [[ "${CONFIRMAR_BORRADO_VM:-}" == SI ]] || error "make destroy requiere CONFIRMAR_BORRADO_VM=SI"
  log "Borrando el laboratorio local (la nube no se toca: make nube-destroy)"
  for vm in ben-cor-dc01 ben-hua-srv01 hq-xal-mon01; do
    existe "$vm" || continue
    if [[ "$(VBoxManage getextradata "$vm" raiz/owner)" != "Value: integrante-c" ]]; then
      aviso "$vm no lleva la marca de C; se conserva."; continue
    fi
    u=$(uuid_vm "$vm"); descartar_pausa "$vm"
    "$MAKE_CMD" --no-print-directory lab-c-destruir VM="$vm" RAIZ_C_VM_UUID="$u"
  done
  for vm in ben-coa-nas01 ben-coa-mail01; do descartar_pausa "$vm"; done
  "$MAKE_CMD" --no-print-directory coatepec-destroy
  u=$(xalapa_uuid_manifiesto)
  if [[ -n "$u" ]]; then descartar_pausa "$u"; fi
  "$MAKE_CMD" --no-print-directory xalapa-destroy
  rm -f "$PAUSADAS" "$KNOWN_COA"
  cmd_estado
}

command -v VBoxManage >/dev/null || error "VBoxManage no está disponible."
accion=${1:-}
case "$accion" in
  up) cmd_up ;;
  verificar) preflight; fase_verificar ;;
  preflight) preflight ;;
  estado) cmd_estado ;;
  reanudar) cmd_reanudar ;;
  inventario) cmd_inventario ;;
  destroy) cmd_destroy ;;
  *) error "Usa: up | verificar | preflight | estado | reanudar | inventario | destroy" ;;
esac
