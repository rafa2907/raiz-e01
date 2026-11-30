#!/usr/bin/env bash
set -euo pipefail

SEARCH_DIR="${1:-$HOME/Descargas}"
[[ -d "$SEARCH_DIR" ]] || SEARCH_DIR="$HOME/Downloads"

ISO_WIN2025="$(find "$SEARCH_DIR" "$HOME" -maxdepth 3 -type f -iname "26100*SERVER_EVAL*es-es.iso" 2>/dev/null | head -n 1 || true)"
ISO_DEBIAN13="$(find "$SEARCH_DIR" "$HOME" -maxdepth 3 -type f -iname "debian-13*.iso" 2>/dev/null | head -n 1 || true)"

echo "[1/4] Validando definición YAML de red y VMs..."
python3 -c 'import yaml; d = yaml.safe_load(open("aprovisionamiento/laboratorio/red-y-vms.yml")); assert "lab_network" in d and "lab_vms" in d'

if ! command -v VBoxManage >/dev/null 2>&1; then
echo "ERROR: VBoxManage no está disponible en este host."
exit 1
fi

echo "ISO Windows Server 2025 detectada: ${ISO_WIN2025:-NO ENCONTRADA}"
echo "ISO Debian 13 detectada: ${ISO_DEBIAN13:-NO ENCONTRADA}"

echo "[2/4] Creando y configurando máquinas virtuales en VirtualBox..."
while IFS='|' read -r vm_name vm_os vm_ip vm_vcpu vm_ram vm_disk; do
if VBoxManage showvminfo "$vm_name" >/dev/null 2>&1; then
echo "VM ya registrada: $vm_name (IP objetivo: $vm_ip)"
else
if [[ "$vm_os" == *"windows"* ]]; then
  ostype="Windows2022_64"
else
  ostype="Debian12_64"
fi
echo "Creando VM $vm_name ($ostype, ${vm_vcpu} vCPU, ${vm_ram} MB RAM, ${vm_disk} GB)..."
VBoxManage createvm --name "$vm_name" --ostype "$ostype" --register
VBoxManage modifyvm "$vm_name" --cpus "$vm_vcpu" --memory "$vm_ram" --vram 64 --nic1 nat
mkdir -p "$HOME/VirtualBox VMs/$vm_name"
hdd_path="$HOME/VirtualBox VMs/$vm_name/${vm_name}.vdi"
VBoxManage createmedium disk --filename "$hdd_path" --size "$((vm_disk * 1024))" --format VDI
VBoxManage storagectl "$vm_name" --name "SATA Controller" --add sata --controller IntelAhci
VBoxManage storageattach "$vm_name" --storagectl "SATA Controller" --port 0 --device 0 --type hdd --medium "$hdd_path"
fi

target_iso=""
if [[ "$vm_os" == *"windows"* ]]; then
target_iso="$ISO_WIN2025"
else
target_iso="$ISO_DEBIAN13"
fi

if [[ -n "$target_iso" && -f "$target_iso" ]]; then
echo "Montando ISO $(basename "$target_iso") en $vm_name..."
VBoxManage storagectl "$vm_name" --name "IDE Controller" --add ide >/dev/null 2>&1 || true
VBoxManage storageattach "$vm_name" --storagectl "IDE Controller" --port 0 --device 0 --type dvddrive --medium "$target_iso"
VBoxManage modifyvm "$vm_name" --boot1 dvd --boot2 disk --boot3 none --boot4 none
fi
done < <(python3 -c 'import yaml; d = yaml.safe_load(open("aprovisionamiento/laboratorio/red-y-vms.yml")); [print(f"{v['\''name'\'']}|{v['\''os'\'']}|{v['\''ip'\'']}|{v['\''vcpu'\'']}|{v['\''ram_mb'\'']}|{v['\''disk_gb'\'']}") for v in d["lab_vms"]]')

echo "[3/4] Verificando script de Windows Server 2025 (ben-cor-dc01)..."
test -f aprovisionamiento/laboratorio/windows/setup-ben-cor-dc01.ps1

echo "[4/4] Aprovisionamiento completado. VMs actuales:"
VBoxManage list vms
