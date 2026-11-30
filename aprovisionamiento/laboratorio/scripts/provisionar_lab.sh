#!/usr/bin/env bash
set -euo pipefail

echo "[1/4] Verificando entorno de virtualización..."
if command -v virsh >/dev/null 2>&1; then
virsh net-info br-raiz-lab >/dev/null 2>&1 || echo "Nota: definir red br-raiz-lab en libvirt si aplica."
virsh list --all
elif command -v VBoxManage >/dev/null 2>&1; then
VBoxManage list vms
else
echo "Advertencia: no hay hipervisor virsh/VBoxManage instalado en este host."
fi

echo "[2/4] Validando archivo de red y VMs..."
python3 -c 'import yaml; d = yaml.safe_load(open("aprovisionamiento/laboratorio/red-y-vms.yml")); assert "lab_network" in d and "lab_vms" in d; print("VMs definidas:", [v["name"] for v in d["lab_vms"]])'

echo "[3/4] Verificando script de Windows Server 2025 (ben-cor-dc01)..."
test -f aprovisionamiento/laboratorio/windows/setup-ben-cor-dc01.ps1

echo "[4/4] Aprovisionamiento base de laboratorio verificado."
