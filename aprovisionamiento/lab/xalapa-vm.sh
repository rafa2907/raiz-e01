#!/usr/bin/env bash
# DÓNDE: en el anfitrión con VirtualBox. Puente temporal hasta que el Integrante C
# entregue el aprovisionamiento definitivo de VM.
# USO: xalapa-vm.sh crear|verificar-aislada|destruir|estado
set -euo pipefail
VM=${XAL_VM:-hq-xal-idp01}
BASE=${XAL_BASE:-hq-xal-base-prueba}
PUERTO=${XAL_SSH_PORT:-2211}
RED=${RAIZ_INTNET:-raiz-lan}
USUARIO=${XAL_SSH_USER:-ansible}
LAB_DIR=$(cd -- "$(dirname -- "$0")" && pwd)
destino="$USUARIO@127.0.0.1"
ssh_opciones=(-o BatchMode=yes -o ConnectTimeout=5 -o StrictHostKeyChecking=yes -p "$PUERTO")
existe() { VBoxManage showvminfo "$1" >/dev/null 2>&1; }
comprobar_vm() {
  local info valor
  info=$(VBoxManage showvminfo "$VM" --machinereadable) || return 1
  for valor in 'memory=3072' 'cpus=2' 'nic1="nat"' 'nic2="intnet"' \
      "intnet2=\"$RED\"" 'nic3="none"' 'nic4="none"'; do
    grep -Fxq -- "$valor" <<<"$info" || {
      echo "VM $VM existente: falta la configuración esperada $valor" >&2
      return 1
    }
  done
  grep -Eq '^Forwarding\([0-9]+\)="ssh,tcp,127\.0\.0\.1,'"$PUERTO"',,22"$' <<<"$info" || {
    echo "VM $VM existente: revisar el reenvío SSH esperado en 127.0.0.1:$PUERTO" >&2
    return 1
  }
}
verificar_aislada() {
  [[ -n "${XAL_VM_UUID:-}" && "$VM" == hq-xal-rec* && "$VM" != hq-xal-idp01 &&
     "$VM" != "$BASE" && "$RED" != raiz-lan && "$PUERTO" != 2211 &&
     "${XAL_SSH_HOST:-127.0.0.1}" == 127.0.0.1 ]] || {
    echo "Requiere copia con nombre, red y puerto distintos, NAT local y XAL_VM_UUID" >&2
    return 1
  }
  comprobar_vm || return 1
  local info
  info=$(VBoxManage showvminfo "$VM" --machinereadable) || return 1
  grep -Fxq "UUID=\"$XAL_VM_UUID\"" <<<"$info" || {
    echo "El UUID de $VM difiere del esperado" >&2
    return 1
  }
  printf '%s\n' "$info" | grep -E '^(name|UUID|VMState|intnet2|Forwarding)'
}

esperar_ssh() {
  local i
  for i in $(seq 35); do
    if ssh-keyscan -T 2 -p "$PUERTO" -t ed25519 127.0.0.1 2>/dev/null; then
      return 0
    fi
    sleep 2
  done
  echo "SSH no respondió en 127.0.0.1:$PUERTO para $VM" >&2
  return 1
}

aplicar_identidad() {
  local directorio
  directorio=$(mktemp -d)
  (
    trap 'rm -rf -- "$directorio"' EXIT
    local inicial="$directorio/inicial" nueva="$directorio/nueva" registro="$directorio/registro"
    esperar_ssh >"$inicial"
    if [[ $(ssh-keygen -lf "$inicial" | awk '{print $2}') != "$XAL_BASE_SSH_FINGERPRINT" ]]; then
      echo "La huella del clon no coincide con la de la base verificada" >&2
      exit 1
    fi
    ssh "${ssh_opciones[@]}" -o UserKnownHostsFile="$inicial" "$destino"       "sudo -n bash -s -- $VM" <"$LAB_DIR/identidad-clon.sh" | tee "$registro"
    ssh "${ssh_opciones[@]}" -o UserKnownHostsFile="$inicial" "$destino"       'sudo -n systemctl poweroff' || true
    for _ in $(seq 35); do
      if VBoxManage showvminfo "$VM" --machinereadable | grep -Fx 'VMState="poweroff"' >/dev/null; then
        break
      fi
      sleep 1
    done
    VBoxManage modifyvm "$VM" --nic2 intnet --intnet2 "$RED"
    VBoxManage startvm "$VM" --type headless
    esperar_ssh >"$nueva"
    local huella
    huella=$(ssh-keygen -lf "$nueva" | awk '{print $2}')
    grep -Fw -- "$huella" "$registro" >/dev/null || {
      echo "La nueva huella no coincide con la obtenida en la sesión autenticada" >&2
      exit 1
    }
    mkdir -p -m 700 "$HOME/.ssh"
    if ssh-keygen -F "[127.0.0.1]:$PUERTO" -f "$HOME/.ssh/known_hosts" >/dev/null 2>&1; then
      echo "Ya existe una entrada en known_hosts para el puerto $PUERTO; verifica su origen" >&2
      exit 1
    fi
    (umask 077; cat "$nueva" >>"$HOME/.ssh/known_hosts")
  )
}

case "${1:-}" in
  crear)
    [[ "$VM" != "$BASE" ]] || { echo "El destino debe ser distinto de la plantilla" >&2; exit 1; }
    [[ "$PUERTO" =~ ^[1-9][0-9]{0,4}$ ]] && (( PUERTO <= 65535 )) || {
      echo "Puerto XAL_SSH_PORT inválido" >&2; exit 1;
    }
    [[ -c /dev/vboxdrv ]] || { echo "VirtualBox: /dev/vboxdrv no está disponible en esta sesión" >&2; exit 1; }
    timeout -k 2 15 VBoxManage list vms >/dev/null
    if ! existe "$VM"; then
      [[ "$VM" =~ ^hq-xal-[a-z0-9]+$ && "${XAL_BASE_SSH_FINGERPRINT:-}" =~ ^SHA256:[A-Za-z0-9+/]{43}$ ]] || {
        echo "Para clonar indica XAL_BASE_SSH_FINGERPRINT (ED25519 de la base) y un nombre hq-xal-* válido" >&2
        exit 1
      }
      if ssh-keygen -F "[127.0.0.1]:$PUERTO" -f "$HOME/.ssh/known_hosts" >/dev/null 2>&1; then
        echo "El puerto $PUERTO tiene una huella registrada; verifica su origen antes de clonar" >&2
        exit 1
      fi
      existe "$BASE" || { echo "No existe la VM base '$BASE'"; exit 1; }
      base_info=$(VBoxManage showvminfo "$BASE" --machinereadable)
      grep -Fxq 'VMState="poweroff"' <<<"$base_info" || {
        echo "Se requiere una plantilla apagada: $BASE" >&2; exit 1;
      }
      VBoxManage clonevm "$BASE" --name "$VM" --register --mode machine
      # El clon hereda reenvíos de la base. No deben competir con otros invitados.
      while IFS= read -r regla; do
        VBoxManage modifyvm "$VM" --natpf1 delete "$regla"
      done < <(VBoxManage showvminfo "$VM" --machinereadable |
        sed -n 's/^Forwarding([0-9]*)="\([^,]*\),.*/\1/p')
      VBoxManage modifyvm "$VM" --memory 3072 --cpus 2 \
        --nic1 nat --natpf1 "ssh,tcp,127.0.0.1,$PUERTO,,22" \
        --nic2 none --nic3 none --nic4 none
      VBoxManage startvm "$VM" --type headless
      aplicar_identidad
    fi
    comprobar_vm
    estado=$(VBoxManage showvminfo "$VM" --machinereadable | sed -n 's/^VMState="\(.*\)"$/\1/p')
    case "$estado" in
      running) echo "VM $VM activa; se reutiliza";;
      poweroff) VBoxManage startvm "$VM" --type headless;;
      *) echo "VM $VM en estado $estado; revisar antes de continuar" >&2; exit 1;;
    esac
    esperar_ssh >/dev/null
    ssh "${ssh_opciones[@]}" "$destino" 'hostname -f; sudo -n true' ;;
  verificar-aislada)
    verificar_aislada ;;
  destruir)
    [[ "${CONFIRMAR_BORRADO_VM:-}" == SI ]] || {
      echo "Requiere CONFIRMAR_BORRADO_VM=SI" >&2; exit 1;
    }
    verificar_aislada
    estado=$(VBoxManage showvminfo "$XAL_VM_UUID" --machinereadable | sed -n 's/^VMState="\(.*\)"$/\1/p')
    [[ "$estado" == poweroff ]] || {
      echo "Apaga la copia limpiamente antes de destruirla: estado $estado" >&2; exit 1;
    }
    VBoxManage unregistervm "$XAL_VM_UUID" --delete
    echo "VM $VM eliminada" ;;
  estado)
    VBoxManage showvminfo "$VM" --machinereadable | grep -E '^(VMState|memory|nic[12]|intnet2|Forwarding)' ;;
  *) echo "Uso: $0 crear|verificar-aislada|destruir|estado"; exit 2 ;;
esac
