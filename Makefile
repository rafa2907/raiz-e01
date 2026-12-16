SHELL := /usr/bin/env bash
.DEFAULT_GOAL := help

USER_HOME := $(shell if [ -n "$$SUDO_USER" ]; then getent passwd "$$SUDO_USER" | cut -d: -f6; else echo "$$HOME"; fi)
TOOLING_ACTIVATE ?= $(USER_HOME)/datos/tooling/activate_raiz.sh
WITH_TOOLING = if [ -f "$(TOOLING_ACTIVATE)" ]; then source "$(TOOLING_ACTIVATE)"; fi;

COMPOSE_CMD := $(shell command -v docker >/dev/null 2>&1 && docker compose version >/dev/null 2>&1 && echo "docker compose" || echo "podman-compose")
TF_DIR := aprovisionamiento/nube
PORTAL_DIR := contenedores/portal

.PHONY: help secrets local-up local-validate local-loadtest local-down \
        nube-plan nube-up nube-validate nube-backup nube-loadtest nube-destroy nube-sso-sync lab-vpn lab-sso-tunel \
        deps deps-verificar up destroy reconstruir up-todo lab-preflight lab-verificar lab-estado \
        lab-preparar lab-reanudar lab-inventario audit-secrets check-red check-all

help: ## Muestra los comandos disponibles
	@grep -hE '^[a-zA-Z_-]+:.*?## .*$$' $(MAKEFILE_LIST) | awk 'BEGIN {FS = ":.*?## "}; {printf "  \033[36m%-18s\033[0m %s\n", $$1, $$2}'

# --- Requisitos del anfitrión (Debian/Ubuntu) ---------------------------------
# VirtualBox y Ansible no se instalan aquí: dependen del repositorio y versión
# que use cada persona; deps solo comprueba que estén.
DEPS_APT := genisoimage xorriso curl gnupg openssh-client openssl coreutils \
            python3 python3-yaml python3-winrm make git
DEPS_CMD := VBoxManage ansible ansible-playbook ansible-galaxy ansible-inventory \
            ansible-vault ansible-doc
DEPS_REQ := configuracion/requirements.yml

deps: ## Instala paquetes del anfitrión (apt) y colecciones de Ansible para make up
	@command -v apt-get >/dev/null && command -v dpkg-query >/dev/null || \
	  { echo "deps: se necesita Debian o Ubuntu (apt-get); instala a mano: $(DEPS_APT)"; exit 1; }
	@faltan=""; \
	for p in $(DEPS_APT); do \
	  dpkg-query -W -f='$${Status}' "$$p" 2>/dev/null | grep -q 'ok installed' || faltan="$$faltan $$p"; \
	done; \
	if [ -n "$$faltan" ]; then \
	  echo "Instalando:$$faltan"; \
	  SUDO=""; [ "$$(id -u)" -eq 0 ] || SUDO=sudo; \
	  $$SUDO apt-get update && $$SUDO apt-get install -y $$faltan; \
	else echo "Paquetes del anfitrión: OK"; fi
	@$(MAKE) --no-print-directory deps-verificar DEPS_SOLO_HERRAMIENTAS=1
	@ansible-galaxy collection install -r $(DEPS_REQ)
	@$(MAKE) --no-print-directory deps-verificar

deps-verificar: ## Comprueba paquetes, VirtualBox, Ansible y colecciones sin instalar nada
	@error=0; \
	for p in $(DEPS_APT); do \
	  dpkg-query -W -f='$${Status}' "$$p" 2>/dev/null | grep -q 'ok installed' || { echo "Falta el paquete $$p (make deps)"; error=1; }; \
	done; \
	for c in $(DEPS_CMD); do \
	  command -v "$$c" >/dev/null || { echo "Falta $$c"; error=1; }; \
	done; \
	command -v VBoxManage >/dev/null || echo "  VirtualBox: https://www.virtualbox.org/wiki/Linux_Downloads (paquete virtualbox-7.x)"; \
	command -v ansible-playbook >/dev/null || echo "  Ansible: sudo apt install ansible-core (>= 2.17) o pipx install ansible-core"; \
	[ -c /dev/vboxdrv ] || { echo "Falta el módulo vboxdrv: sudo /sbin/vboxconfig y reinicia si lo pide"; error=1; }; \
	[ "$$(uname -m)" = x86_64 ] || { echo "El laboratorio requiere un anfitrión x86_64"; error=1; }; \
	if [ -z "$(DEPS_SOLO_HERRAMIENTAS)" ] && command -v ansible-galaxy >/dev/null; then \
	  instaladas=$$(ansible-galaxy collection list 2>/dev/null); \
	  for c in $$(sed -n 's/^  - name: //p' $(DEPS_REQ)); do \
	    grep -q "^$$c " <<<"$$instaladas" || { echo "Falta la colección $$c (make deps)"; error=1; }; \
	  done; \
	fi; \
	ram=$$(awk '/^MemTotal:/ {print int($$2 / 1024)}' /proc/meminfo); \
	[ "$$ram" -ge 8192 ] || { echo "RAM: $$ram MB; make up necesita al menos 8192 MB"; error=1; }; \
	if [ "$$error" -ne 0 ]; then exit 1; fi; \
	echo "Requisitos del anfitrión OK ($$ram MB de RAM, $$(df --output=avail -BG "$$HOME" | tail -1 | tr -d ' ') libres en $$HOME)."

secrets: ## Genera secretos locales idempotentes en .secrets/ (fuera de Git)
	@$(WITH_TOOLING) python3 scripts/ensure_secrets.py

local-up: secrets ## Levanta el portal de trazabilidad en local (puerto 8080)
	@set -a && source .secrets/portal.env && set +a && \
	export NODE_NAME=local-app01 SITE_ADDRESS=":80" HTTP_PORT=8080 HTTPS_PORT=8443 OIDC_DEMO_FALLBACK=true && \
	(cd $(PORTAL_DIR) && $(COMPOSE_CMD) -f compose.yaml up -d --build)
	@echo "Esperando a que el portal responda en http://127.0.0.1:8080/api/health ..."
	@for i in $$(seq 1 20); do \
		if curl -fsS http://127.0.0.1:8080/api/health >/dev/null 2>&1; then \
			echo "Portal local listo en http://127.0.0.1:8080"; exit 0; \
		fi; \
		sleep 2; \
	done; \
	echo "Timeout esperando portal local"; exit 1

local-validate: ## Valida endpoints, integridad SHA-256 y métricas en local
	@bash pruebas/verificar_nube.sh http://127.0.0.1:8080

local-loadtest: ## Ejecuta prueba de carga k6 en local y genera gráficas PNG
	@$(WITH_TOOLING) set -a && source .secrets/portal.env && set +a && \
	mkdir -p pruebas/carga/resultados && \
	BASE_URL=http://127.0.0.1:8080 API_TOKEN="$$LOADTEST_API_TOKEN" QUICK=$${QUICK:-1} \
	k6 run --summary-export=pruebas/carga/resultados/summary.json pruebas/carga/trazabilidad_load.js && \
	python3 pruebas/carga/generar_informe.py http://127.0.0.1:8080

local-down: ## Detiene y elimina los contenedores locales
	@set -a && [ -f .secrets/portal.env ] && source .secrets/portal.env; set +a; \
	(cd $(PORTAL_DIR) && $(COMPOSE_CMD) -f compose.yaml down)

nube-plan: secrets ## Muestra el plan de infraestructura en Azure con OpenTofu
	@$(WITH_TOOLING) \
	export ARM_SUBSCRIPTION_ID="$$(az account show --query id -o tsv)"; \
	MY_IP=$$(curl -fsS https://api.ipify.org 2>/dev/null || echo "0.0.0.0"); \
	if [ -z "$${TF_VAR_ssh_allowed_cidr:-}" ] && [ "$$MY_IP" != "0.0.0.0" ]; then export TF_VAR_ssh_allowed_cidr="$${MY_IP}/32"; fi; \
	if [ -z "$${TF_VAR_vpn_allowed_cidr:-}" ] && [ "$$MY_IP" != "0.0.0.0" ]; then export TF_VAR_vpn_allowed_cidr="$${MY_IP}/32"; fi; \
	tofu -chdir=$(TF_DIR) init -upgrade && \
	tofu -chdir=$(TF_DIR) plan

nube-up: secrets ## Aprovisiona Azure con OpenTofu y configura el portal con Ansible
	@$(WITH_TOOLING) \
	SECONDS=0; \
	export ARM_SUBSCRIPTION_ID="$$(az account show --query id -o tsv)"; \
	MY_IP=$$(curl -fsS https://api.ipify.org 2>/dev/null || echo "0.0.0.0"); \
	if [ -z "$${TF_VAR_ssh_allowed_cidr:-}" ] && [ "$$MY_IP" != "0.0.0.0" ]; then export TF_VAR_ssh_allowed_cidr="$${MY_IP}/32"; fi; \
	if [ -z "$${TF_VAR_vpn_allowed_cidr:-}" ] && [ "$$MY_IP" != "0.0.0.0" ]; then export TF_VAR_vpn_allowed_cidr="$${MY_IP}/32"; fi; \
	tofu -chdir=$(TF_DIR) init -upgrade && \
	tofu -chdir=$(TF_DIR) apply -auto-approve && \
	PUBLIC_IP=$$(tofu -chdir=$(TF_DIR) output -raw vm_public_ip) && \
	PORTAL_DOMAIN=$$(tofu -chdir=$(TF_DIR) output -raw portal_domain) && \
	TIENDA_DOMAIN=$$(tofu -chdir=$(TF_DIR) output -raw tienda_domain) && \
	VPN_ENDPOINT=$$(tofu -chdir=$(TF_DIR) output -raw vpn_endpoint) && \
	printf "[nube]\nnube-app01 ansible_host=%s ansible_user=raizadmin ansible_ssh_private_key_file=$(CURDIR)/.secrets/ssh/raiz_nube_ed25519\n\n[nube:vars]\nportal_domain=%s\ntienda_domain=%s\nvpn_endpoint=%s\n" "$$PUBLIC_IP" "$$PORTAL_DOMAIN" "$$TIENDA_DOMAIN" "$$VPN_ENDPOINT" > configuracion/inventarios/nube_hosts.ini && \
	EXTRA_OIDC=""; \
	if [ "$${OIDC_CLOUD_ENABLED:-false}" = "true" ]; then \
	  python3 scripts/sincronizar_sso_nube.py --if-available && \
	  if [ -f .secrets/nube_oidc.yml ]; then EXTRA_OIDC="-e @.secrets/nube_oidc.yml"; fi; \
	fi; \
	ANSIBLE_CONFIG=configuracion/ansible.cfg ansible-playbook -i configuracion/inventarios/nube_hosts.ini $$EXTRA_OIDC configuracion/nube.yml && \
	python3 scripts/actualizar_as_built.py && \
	echo "Tiempo total nube-up: $${SECONDS}s"

nube-validate: ## Valida el portal desplegado en Azure por HTTPS
	@$(WITH_TOOLING) \
	URL=$$(tofu -chdir=$(TF_DIR) output -raw portal_https_url) && \
	bash pruebas/verificar_nube.sh "$$URL"

nube-backup: ## Ejecuta respaldo de BD, prueba --restore-test y sube a Azure Blob Storage
	@$(WITH_TOOLING) \
	PUBLIC_IP=$$(tofu -chdir=$(TF_DIR) output -raw vm_public_ip) && \
	RG_NAME=$$(tofu -chdir=$(TF_DIR) output -raw resource_group_name) && \
	STORAGE_ACC=$$(tofu -chdir=$(TF_DIR) output -raw storage_account_name) && \
	STORAGE_CONT=$$(tofu -chdir=$(TF_DIR) output -raw storage_container_name) && \
	ssh -i "$(CURDIR)/.secrets/ssh/raiz_nube_ed25519" -o StrictHostKeyChecking=no "raizadmin@$$PUBLIC_IP" \
	  "sudo /opt/raiz/portal/backup_trazabilidad.sh && sudo /opt/raiz/portal/backup_trazabilidad.sh --restore-test" && \
	mkdir -p .secrets/tmp_backup && \
	LATEST_FILE=$$(ssh -i "$(CURDIR)/.secrets/ssh/raiz_nube_ed25519" -o StrictHostKeyChecking=no "raizadmin@$$PUBLIC_IP" \
	  "ls -1t /var/backups/raiz-trazabilidad/trazabilidad_*.sql.gz | head -n 1") && \
	scp -i "$(CURDIR)/.secrets/ssh/raiz_nube_ed25519" -o StrictHostKeyChecking=no \
	  "raizadmin@$${PUBLIC_IP}:$${LATEST_FILE}" "raizadmin@$${PUBLIC_IP}:$${LATEST_FILE}.sha256" .secrets/tmp_backup/ && \
	ACC_KEY=$$(az storage account keys list -g "$$RG_NAME" -n "$$STORAGE_ACC" --query '[0].value' -o tsv) && \
	for f in .secrets/tmp_backup/trazabilidad_*.sql.gz .secrets/tmp_backup/trazabilidad_*.sha256; do \
	  az storage blob upload --account-name "$$STORAGE_ACC" --account-key "$$ACC_KEY" --container-name "$$STORAGE_CONT" --file "$$f" --name "$$(basename "$$f")" --overwrite true >/dev/null; \
	done && \
	az storage blob list --account-name "$$STORAGE_ACC" --account-key "$$ACC_KEY" --container-name "$$STORAGE_CONT" -o table && \
	rm -rf .secrets/tmp_backup

nube-loadtest: ## Ejecuta prueba de carga k6 contra Azure y actualiza informe
	@$(WITH_TOOLING) set -a && source .secrets/portal.env && set +a && \
	URL=$$(tofu -chdir=$(TF_DIR) output -raw portal_https_url) && \
	mkdir -p pruebas/carga/resultados && \
	BASE_URL="$$URL" API_TOKEN="$$LOADTEST_API_TOKEN" QUICK=$${QUICK:-0} \
	k6 run --summary-export=pruebas/carga/resultados/summary.json pruebas/carga/trazabilidad_load.js && \
	python3 pruebas/carga/generar_informe.py "$$URL"

nube-destroy: ## Destruye toda la infraestructura en Azure y guarda evidencia
	@$(WITH_TOOLING) bash scripts/destruir_y_evidenciar_nube.sh

nube-sso-sync: ## Sincroniza clientes OIDC en Keycloak y habilita SSO en la nube
	@$(WITH_TOOLING) \
	python3 scripts/sincronizar_sso_nube.py && \
	if VBoxManage list runningvms 2>/dev/null | grep -q hq-xal-idp01; then \
	  SEDE=xalapa XALAPA_VARS_FILE=.secrets/xalapa_nube_oidc.yml ./aprovisionamiento/lab/xalapa-vm.sh xalapa; \
	else \
	  echo "AVISO: hq-xal-idp01 no está encendido. Cuando arranque, ejecuta: SEDE=xalapa XALAPA_VARS_FILE=.secrets/xalapa_nube_oidc.yml ./aprovisionamiento/lab/xalapa-vm.sh xalapa"; \
	fi && \
	ANSIBLE_CONFIG=configuracion/ansible.cfg ansible-playbook -i configuracion/inventarios/nube_hosts.ini -e @.secrets/nube_oidc.yml configuracion/nube.yml

lab-sso-tunel: ## Expone Keycloak (443) en 127.0.0.1 y 10.10.240.2 hacia hq-xal-idp01 (usar con sudo)
	@XAL_DIR="$(USER_HOME)/.local/state/raiz-e01/xalapa"; \
	pkill -f "2211 ansible@127.0.0.1" 2>/dev/null || true; \
	BIND_WG=""; \
	if ip -4 addr show wg-raiz 2>/dev/null | grep -q "10.10.240.2"; then BIND_WG="-L 10.10.240.2:443:10.10.1.11:443"; fi; \
	ssh -fN -L 127.0.0.1:443:10.10.1.11:443 $$BIND_WG \
	  -i "$$XAL_DIR/ansible_ed25519" \
	  -o UserKnownHostsFile="$$XAL_DIR/known_hosts" \
	  -o StrictHostKeyChecking=yes \
	  -o ExitOnForwardFailure=yes \
	  -p 2211 ansible@127.0.0.1 && \
	echo "Túnel HTTPS hacia Keycloak (hq-xal-idp01:443) activo en 127.0.0.1:443 $${BIND_WG:+y 10.10.240.2:443}"

lab-vpn: ## Instala y activa WireGuard en el nodo gateway del laboratorio
	@$(WITH_TOOLING) ANSIBLE_CONFIG=configuracion/ansible.cfg ansible-playbook configuracion/lab_vpn.yml && \
	if timeout 1 bash -c '</dev/tcp/127.0.0.1/2212' 2>/dev/null; then \
	  ANSIBLE_CONFIG=configuracion/ansible.cfg ansible -i configuracion/inventarios/integrante_c.yml hq-xal-mon01 -b -m shell -a "ip route replace 10.10.240.0/24 via 10.0.2.2 && ip route replace 10.20.0.0/16 via 10.0.2.2" || true; \
	fi

# Laboratorio local completo (A, B y C en VirtualBox). No requiere az login:
# la nube (D) va aparte con nube-up / nube-destroy.
RAIZ_LAB := ./scripts/raiz-lab.sh

up: deps-verificar ## Levanta y verifica TODO el laboratorio local: Xalapa -> Coatepec -> DKIM -> Huatusco/monitoreo -> Córdoba
	@$(RAIZ_LAB) up

destroy: ## Borra el laboratorio local de A, B y C (CONFIRMAR_BORRADO_VM=SI); no toca Azure
	@$(RAIZ_LAB) destroy

reconstruir: deps-verificar ## valida insumos, preflight, destroy y up (CONFIRMAR_BORRADO_VM=SI)
	@$(RAIZ_LAB) preflight && $(MAKE) --no-print-directory lab-c-preparar && \
		CONFIRMAR_BORRADO_VM="$(CONFIRMAR_BORRADO_VM)" $(RAIZ_LAB) destroy && \
		RAIZ_LAB_INPUTS_READY=SI $(RAIZ_LAB) up

lab-preflight: ## Comprobaciones previas a make up sin tocar VMs
	@$(RAIZ_LAB) preflight

lab-preparar: deps-verificar ## Valida llaves y descarga/verifica bases o comprueba ISOs antes de crear o borrar VMs
	@$(MAKE) --no-print-directory lab-c-preparar

lab-verificar: ## Verificación integral del laboratorio local (por sede y DNS cruzado)
	@$(RAIZ_LAB) verificar

lab-estado: ## Estado de las seis VMs, RAM libre y VMs pausadas
	@$(RAIZ_LAB) estado

lab-reanudar: ## Reanuda las VMs pausadas por RAM mientras quepan
	@$(RAIZ_LAB) reanudar

lab-inventario: ## Grafo del inventario unificado (C + Coatepec + Xalapa)
	@$(RAIZ_LAB) inventario

up-todo: up nube-up ## Laboratorio local y después la nube (requiere az login)

audit-secrets: ## Verifica que no existan secretos en Git ni en su historial
	@bash pruebas/auditar_secretos.sh

check-red: ## Verifica portabilidad entre redes, escuchas seguras y cero rutas personales
	@bash pruebas/verificar_portabilidad.sh

check-all: audit-secrets check-red ## Valida OpenTofu, sintaxis Ansible de las 4 sedes y scripts Bash
	@$(WITH_TOOLING) \
	tofu -chdir=$(TF_DIR) init -backend=false >/dev/null && \
	tofu -chdir=$(TF_DIR) validate && \
	ANSIBLE_CONFIG=ansible.cfg ansible-playbook --syntax-check configuracion/sitio.yml configuracion/destruir-idp.yml && \
	ANSIBLE_CONFIG=configuracion/ansible.cfg ansible-playbook -i configuracion/inventarios/ejemplo_hosts.ini --syntax-check configuracion/site.yml configuracion/nube.yml configuracion/almacenamiento.yml configuracion/correo.yml configuracion/monitoreo.yml && \
	ANSIBLE_CONFIG=configuracion/ansible.cfg ansible-playbook -i localhost, --syntax-check configuracion/lab_vpn.yml && \
	ANSIBLE_CONFIG=configuracion/ansible.cfg ansible-playbook -i configuracion/inventarios/integrante_c.yml -i configuracion/inventarios/coatepec_lab.yml --syntax-check configuracion/laboratorio_c.yml && \
	for s in aprovisionamiento/lab/*.sh aprovisionamiento/laboratorio/scripts/*.sh pruebas/*.sh scripts/*.sh; do \
	  bash -n "$$s"; \
	done && \
	echo "CHECK_ALL_OK"

include aprovisionamiento/lab/Makefile.xalapa
include aprovisionamiento/laboratorio/Makefile.cordoba

.PHONY: coatepec-up coatepec-down coatepec-destroy

coatepec-up: secrets ## Crea (si no existen), enciende y configura Coatepec en VirtualBox
	./aprovisionamiento/laboratorio/scripts/coatepec_vbox.sh
	ANSIBLE_CONFIG=configuracion/ansible.cfg ansible -i .secrets/coatepec_vbox_hosts.ini almacenamiento:correo -m ping
	ANSIBLE_CONFIG=configuracion/ansible.cfg ansible-playbook -i .secrets/coatepec_vbox_hosts.ini configuracion/site.yml --tags coatepec

coatepec-down: ## Apaga limpiamente las VMs locales de Coatepec en VirtualBox
	VBoxManage controlvm ben-coa-nas01 acpipowerbutton 2>/dev/null || true
	VBoxManage controlvm ben-coa-mail01 acpipowerbutton 2>/dev/null || true

coatepec-destroy: ## Apaga y elimina por completo las VMs y discos de Coatepec en VirtualBox
	for vm in ben-coa-nas01 ben-coa-mail01; do \
		VBoxManage controlvm "$$vm" poweroff 2>/dev/null || true; \
		sleep 2; \
		VBoxManage unregistervm "$$vm" --delete 2>/dev/null || true; \
	done
	rm -rf "$${XDG_DATA_HOME:-$$HOME/.local/share}/raiz-e01/coatepec-vbox" .secrets/coatepec_vbox_hosts.ini
