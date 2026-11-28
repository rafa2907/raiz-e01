SHELL := /usr/bin/env bash
.DEFAULT_GOAL := help

TOOLING_ACTIVATE := /home/rafa/datos/tooling/activate_raiz.sh
WITH_TOOLING = if [ -f "$(TOOLING_ACTIVATE)" ]; then source "$(TOOLING_ACTIVATE)"; fi;

COMPOSE_CMD := $(shell command -v docker >/dev/null 2>&1 && docker compose version >/dev/null 2>&1 && echo "docker compose" || echo "podman-compose")
TF_DIR := aprovisionamiento/nube
PORTAL_DIR := contenedores/portal

.PHONY: help secrets local-up local-validate local-loadtest local-down \
        nube-plan nube-up nube-validate nube-loadtest nube-destroy \
        up destroy audit-secrets

help: ## Muestra los comandos disponibles
	@grep -E '^[a-zA-Z_-]+:.*?## .*$$' $(MAKEFILE_LIST) | awk 'BEGIN {FS = ":.*?## "}; {printf "  \033[36m%-18s\033[0m %s\n", $$1, $$2}'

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
	MY_IP=$$(curl -fsS https://api.ipify.org 2>/dev/null || echo "0.0.0.0"); \
	if [ "$$MY_IP" != "0.0.0.0" ]; then export TF_VAR_ssh_allowed_cidr="$${MY_IP}/32"; fi; \
	tofu -chdir=$(TF_DIR) init -upgrade && \
	tofu -chdir=$(TF_DIR) plan

nube-up: secrets ## Aprovisiona Azure con OpenTofu y configura el portal con Ansible
	@$(WITH_TOOLING) \
	MY_IP=$$(curl -fsS https://api.ipify.org 2>/dev/null || echo "0.0.0.0"); \
	if [ "$$MY_IP" != "0.0.0.0" ]; then export TF_VAR_ssh_allowed_cidr="$${MY_IP}/32"; fi; \
	tofu -chdir=$(TF_DIR) init -upgrade && \
	tofu -chdir=$(TF_DIR) apply -auto-approve && \
	PUBLIC_IP=$$(tofu -chdir=$(TF_DIR) output -raw vm_public_ip) && \
	PORTAL_DOMAIN=$$(tofu -chdir=$(TF_DIR) output -raw portal_domain) && \
	VPN_ENDPOINT=$$(tofu -chdir=$(TF_DIR) output -raw vpn_endpoint) && \
	printf "[nube]\nnube-app01 ansible_host=%s ansible_user=raizadmin ansible_ssh_private_key_file=../../.secrets/ssh/raiz_nube_ed25519\n\n[nube:vars]\nportal_domain=%s\nvpn_endpoint=%s\n" "$$PUBLIC_IP" "$$PORTAL_DOMAIN" "$$VPN_ENDPOINT" > configuracion/inventarios/nube_hosts.ini && \
	ANSIBLE_CONFIG=configuracion/ansible.cfg ansible-playbook -i configuracion/inventarios/nube_hosts.ini configuracion/nube.yml && \
	python3 scripts/actualizar_as_built.py

nube-validate: ## Valida el portal desplegado en Azure por HTTPS
	@$(WITH_TOOLING) \
	URL=$$(tofu -chdir=$(TF_DIR) output -raw portal_https_url) && \
	bash pruebas/verificar_nube.sh "$$URL"

nube-loadtest: ## Ejecuta prueba de carga k6 contra Azure y actualiza informe
	@$(WITH_TOOLING) set -a && source .secrets/portal.env && set +a && \
	URL=$$(tofu -chdir=$(TF_DIR) output -raw portal_https_url) && \
	mkdir -p pruebas/carga/resultados && \
	BASE_URL="$$URL" API_TOKEN="$$LOADTEST_API_TOKEN" QUICK=$${QUICK:-0} \
	k6 run --summary-export=pruebas/carga/resultados/summary.json pruebas/carga/trazabilidad_load.js && \
	python3 pruebas/carga/generar_informe.py "$$URL"

nube-destroy: ## Destruye toda la infraestructura en Azure y guarda evidencia
	@$(WITH_TOOLING) bash scripts/destruir_y_evidenciar_nube.sh

up: nube-up ## Punto de entrada único: construye la infraestructura desde cero

destroy: nube-destroy ## Punto de entrada único: destruye la infraestructura en la nube

audit-secrets: ## Verifica que no existan secretos en Git ni en su historial
	@bash pruebas/auditar_secretos.sh
