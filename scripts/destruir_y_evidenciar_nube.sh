#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TF_DIR="${ROOT_DIR}/aprovisionamiento/nube"
EVID_DIR="${ROOT_DIR}/docs/evidencias"
mkdir -p "${EVID_DIR}"

TIMESTAMP="$(date -u +%Y%m%d_%H%M%S)"
LOG_FILE="${EVID_DIR}/destruccion_nube_${TIMESTAMP}.log"

export ARM_SUBSCRIPTION_ID="$(az account show --query id -o tsv)"
echo "=== Destrucción de infraestructura en Azure (${TIMESTAMP} UTC) ===" | tee "${LOG_FILE}"
RG_NAME="$(tofu -chdir="${TF_DIR}" output -raw resource_group_name 2>/dev/null || true)"

tofu -chdir="${TF_DIR}" destroy -auto-approve | tee -a "${LOG_FILE}"

echo "" | tee -a "${LOG_FILE}"
echo "=== Verificación de estado OpenTofu tras destroy ===" | tee -a "${LOG_FILE}"
STATE_COUNT="$(tofu -chdir="${TF_DIR}" state list 2>/dev/null | wc -l || echo 0)"
echo "Recursos restantes en estado: ${STATE_COUNT}" | tee -a "${LOG_FILE}"

if [[ -n "${RG_NAME}" ]] && command -v az >/dev/null 2>&1; then
  echo "=== Verificación en Azure CLI para RG: ${RG_NAME} ===" | tee -a "${LOG_FILE}"
  az group exists --name "${RG_NAME}" | tee -a "${LOG_FILE}" || true
fi

echo "Evidencia guardada en: ${LOG_FILE}"
