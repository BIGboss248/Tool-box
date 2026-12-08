SHELL = /bin/bash
.DEFAULT_GOAL := help

# Override for hosts where the current user is not in the docker group:
#   make install-checkmk DOCKER="sudo docker"
DOCKER ?= docker

# Adds the Traefik overlay only when it is enabled in .env. Evaluated inside
# the recipe, so a value written by 'make setup-domain' is picked up.
COMPOSE = $(DOCKER) compose $$(if grep -q '^CHECKMK_TRAEFIK_ENABLE=true' .env 2>/dev/null; then echo "-f docker-compose.yml -f docker-compose.traefik.yml"; else echo "-f docker-compose.yml"; fi)

IMAGE := $(shell grep -E '^CHECKMK_IMAGE=' .env 2>/dev/null | cut -d '=' -f2-)

.PHONY: help init-env check-docker check-traefik setup-all setup-password setup-site setup-domain setup-mail setup-firewall setup-network install-checkmk restart stop down uninstall logs status shell root-shell password backup update report requirements url

# Color definitions
CLR_RESET   = \033[0m
CLR_BOLD    = \033[1m
CLR_RED     = \033[31m
CLR_GREEN   = \033[32m
CLR_YELLOW  = \033[33m
CLR_BLUE    = \033[34m
CLR_MAGENTA = \033[35m
CLR_CYAN    = \033[36m
CLR_WHITE   = \033[37m

help:
	@echo -e "$(CLR_CYAN)$(CLR_BOLD)Checkmk Setup Management$(CLR_RESET)"
	@echo -e "  $(CLR_GREEN)make setup-all$(CLR_RESET)          - Run the interactive setup (skips what is already configured)"
	@echo -e "  $(CLR_GREEN)make setup-password$(CLR_RESET)     - Set or generate the cmkadmin password"
	@echo -e "  $(CLR_GREEN)make setup-site$(CLR_RESET)         - Set the site ID and time zone"
	@echo -e "  $(CLR_GREEN)make setup-domain$(CLR_RESET)       - Choose Traefik HTTPS or direct host access"
	@echo -e "  $(CLR_GREEN)make setup-mail$(CLR_RESET)         - Configure the SMTP relay for notifications"
	@echo -e "  $(CLR_GREEN)make setup-firewall$(CLR_RESET)     - Open the agent receiver port in iptables"
	@echo -e "  $(CLR_GREEN)make setup-network$(CLR_RESET)      - Check that the external Traefik network exists"
	@echo -e "  $(CLR_GREEN)make install-checkmk$(CLR_RESET)    - Run setup-all and start the container"
	@echo -e "  $(CLR_GREEN)make report$(CLR_RESET)             - Show the current configuration and container state"
	@echo -e "  $(CLR_GREEN)make url$(CLR_RESET)                - Print the web UI URL"
	@echo -e "  $(CLR_GREEN)make status$(CLR_RESET)             - Show container status and health"
	@echo -e "  $(CLR_GREEN)make logs$(CLR_RESET)               - Follow the container logs"
	@echo -e "  $(CLR_GREEN)make shell$(CLR_RESET)              - Open a shell as the site user (cmk)"
	@echo -e "  $(CLR_GREEN)make root-shell$(CLR_RESET)         - Open a root shell in the container"
	@echo -e "  $(CLR_GREEN)make password$(CLR_RESET)           - Change the cmkadmin password inside the site"
	@echo -e "  $(CLR_GREEN)make backup$(CLR_RESET)             - Write a site backup to ./backups"
	@echo -e "  $(CLR_GREEN)make update$(CLR_RESET)             - Pull the image and recreate the container (site is updated in place)"
	@echo -e "  $(CLR_GREEN)make restart$(CLR_RESET)            - Recreate the container"
	@echo -e "  $(CLR_GREEN)make stop$(CLR_RESET)               - Stop the container (data is kept)"
	@echo -e "  $(CLR_GREEN)make down$(CLR_RESET)               - Remove the container (data volume is kept)"
	@echo -e "  $(CLR_GREEN)make uninstall$(CLR_RESET)          - Remove the container AND the data volume (destructive)"
	@echo -e "  $(CLR_GREEN)make requirements$(CLR_RESET)       - Print the official hardware sizing table"

# Create .env from the template and keep it private (it holds the admin password).
init-env:
	@if [ ! -f .env ]; then \
		echo -e "$(CLR_YELLOW)[*] Creating .env from .env.example...$(CLR_RESET)"; \
		cp .env.example .env; \
	fi; \
	chmod 600 .env

check-docker:
	@$(DOCKER) version >/dev/null 2>&1 || { \
		echo -e "$(CLR_RED)[!] Docker is not installed, not running, or not accessible.$(CLR_RESET)"; \
		echo -e "$(CLR_YELLOW)[*] Install Docker first: https://docs.docker.com/engine/install/$(CLR_RESET)"; \
		echo -e "$(CLR_YELLOW)[*] If Docker is only available via sudo, run: make <target> DOCKER=\"sudo docker\"$(CLR_RESET)"; \
		exit 1; \
	}

# In Traefik mode the container must join the network owned by the Traefik
# stack. Do not create it here: Compose would label it for this project and the
# Traefik stack would then refuse to use it.
check-traefik: init-env
	@if grep -q '^CHECKMK_TRAEFIK_ENABLE=true' .env 2>/dev/null; then \
		NET=$$(grep -E '^DOCKER_NETWORK=' .env 2>/dev/null | cut -d '=' -f2-); \
		NET=$${NET:-my_network}; \
		if ! $(DOCKER) network inspect "$$NET" >/dev/null 2>&1; then \
			echo -e "$(CLR_RED)[!] Docker network '$$NET' does not exist.$(CLR_RESET)"; \
			echo -e "    Start the Traefik stack first (cd ../traefik && make install-traefik),"; \
			echo -e "    or run 'make setup-domain' and choose direct host access."; \
			exit 1; \
		fi; \
		echo -e "$(CLR_GREEN)[✔] Traefik network '$$NET' found.$(CLR_RESET)"; \
	fi

setup-network: check-traefik

# Set or generate the initial cmkadmin password.
setup-password: init-env
	@PW="$(PASSWORD)"; \
	if [ -z "$$PW" ]; then \
		cur=$$(grep -E '^CHECKMK_ADMIN_PASSWORD=' .env 2>/dev/null | cut -d '=' -f2-); \
		if [ -n "$$cur" ]; then \
			echo -e "$(CLR_GREEN)[✔] A Checkmk admin password is already configured.$(CLR_RESET)"; \
			read -p "Do you want to change it? [y/N]: " re </dev/tty; \
			if [ "$$re" != "y" ] && [ "$$re" != "Y" ]; then exit 0; fi; \
		fi; \
		echo -e "$(CLR_YELLOW)[*] Password of the cmkadmin user:$(CLR_RESET)"; \
		echo "    Blank input generates a random password."; \
		echo "    Allowed characters: A-Z a-z 0-9 . _ @ -"; \
		read -s -p "Enter password: " PW </dev/tty; echo ""; \
		if [ -z "$$PW" ]; then \
			PW=$$(openssl rand -base64 32 2>/dev/null | tr -dc 'A-Za-z0-9' | head -c 24); \
			if [ -z "$$PW" ]; then \
				PW=$$(head -c 32 /dev/urandom | base64 | tr -dc 'A-Za-z0-9' | head -c 24); \
			fi; \
			echo -e "$(CLR_YELLOW)[*] Generated password: $(CLR_BOLD)$$PW$(CLR_RESET)"; \
			echo -e "$(CLR_YELLOW)[*] It is stored in .env; note it down now.$(CLR_RESET)"; \
		fi; \
	fi; \
	case "$$PW" in \
		""|*[!A-Za-z0-9._@-]*) \
			echo -e "$(CLR_RED)[!] Password must be non-empty and use only A-Z a-z 0-9 . _ @ -$(CLR_RESET)"; \
			exit 1 ;; \
	esac; \
	awk -v v="$$PW" 'BEGIN{done=0} /^CHECKMK_ADMIN_PASSWORD=/{print "CHECKMK_ADMIN_PASSWORD=" v; done=1; next} {print} END{if(!done) print "CHECKMK_ADMIN_PASSWORD=" v}' .env > .env.tmp && mv .env.tmp .env; \
	chmod 600 .env; \
	echo -e "$(CLR_GREEN)[✔] Admin password saved to .env.$(CLR_RESET)"

# Site ID and time zone. The site ID is part of the URL and cannot be renamed
# after the site exists.
setup-site: init-env
	@cur_id=$$(grep -E '^CHECKMK_SITE_ID=' .env 2>/dev/null | cut -d '=' -f2-); \
	cur_tz=$$(grep -E '^TZ=' .env 2>/dev/null | cut -d '=' -f2-); \
	cur_id=$${cur_id:-cmk}; \
	cur_tz=$${cur_tz:-UTC}; \
	cname=$$(grep -E '^CHECKMK_CONTAINER_NAME=' .env 2>/dev/null | cut -d '=' -f2-); \
	change_id="y"; \
	if $(DOCKER) ps -a --format '{{.Names}}' 2>/dev/null | grep -qx "$${cname:-checkmk}"; then \
		change_id="n"; \
		echo -e "$(CLR_YELLOW)[!] The container already exists. Changing the site ID does not move existing data;$(CLR_RESET)"; \
		echo -e "    the old site stays in the volume under its old name."; \
		read -p "Change the site ID anyway? [y/N]: " chg </dev/tty; \
		if [ "$$chg" = "y" ] || [ "$$chg" = "Y" ]; then change_id="y"; fi; \
	fi; \
	if [ "$$change_id" = "y" ]; then \
		read -p "Site ID [$$cur_id]: " nid </dev/tty; \
		nid=$${nid:-$$cur_id}; \
		if ! echo "$$nid" | grep -qE '^[a-z][a-z0-9_]*$$'; then \
			echo -e "$(CLR_RED)[!] Invalid site ID. Use lowercase letters, digits and underscore, starting with a letter.$(CLR_RESET)"; \
			exit 1; \
		fi; \
		cur_id="$$nid"; \
	fi; \
	read -p "Time zone [$$cur_tz]: " ntz </dev/tty; \
	ntz=$${ntz:-$$cur_tz}; \
	awk -v v="$$cur_id" 'BEGIN{done=0} /^CHECKMK_SITE_ID=/{print "CHECKMK_SITE_ID=" v; done=1; next} {print} END{if(!done) print "CHECKMK_SITE_ID=" v}' .env > .env.tmp && mv .env.tmp .env; \
	awk -v v="$$ntz" 'BEGIN{done=0} /^TZ=/{print "TZ=" v; done=1; next} {print} END{if(!done) print "TZ=" v}' .env > .env.tmp && mv .env.tmp .env; \
	echo -e "$(CLR_GREEN)[✔] Site ID '$$cur_id', time zone '$$ntz'.$(CLR_RESET)"

# Decide how the web UI is reached: through Traefik (HTTPS) or directly.
setup-domain: init-env
	@cur_en=$$(grep -E '^CHECKMK_TRAEFIK_ENABLE=' .env 2>/dev/null | cut -d '=' -f2-); \
	cur_dom=$$(grep -E '^CHECKMK_DOMAIN=' .env 2>/dev/null | cut -d '=' -f2-); \
	cur_res=$$(grep -E '^CHECKMK_CERTRESOLVER=' .env 2>/dev/null | cut -d '=' -f2-); \
	if [ "$$cur_en" = "true" ] && [ -n "$$cur_dom" ]; then \
		echo -e "$(CLR_GREEN)[✔] Traefik access already configured for '$$cur_dom'.$(CLR_RESET)"; \
		read -p "Do you want to reconfigure it? [y/N]: " re </dev/tty; \
		if [ "$$re" != "y" ] && [ "$$re" != "Y" ]; then exit 0; fi; \
	fi; \
	echo -e "$(CLR_YELLOW)[*] How should the Checkmk web UI be reachable?$(CLR_RESET)"; \
	echo "  1) Through the existing Traefik stack (HTTPS, recommended)"; \
	echo "  2) Directly on the host (no reverse proxy)"; \
	def=2; [ "$$cur_en" = "true" ] && def=1; \
	read -p "Choose [1/2, default $$def]: " mode </dev/tty; \
	mode=$${mode:-$$def}; \
	if [ "$$mode" = "1" ]; then \
		read -p "Public domain (e.g. checkmk.example.com) [$$cur_dom]: " dom </dev/tty; \
		dom=$${dom:-$$cur_dom}; \
		if [ -z "$$dom" ]; then \
			echo -e "$(CLR_RED)[!] A domain is required for Traefik access.$(CLR_RESET)"; \
			exit 1; \
		fi; \
		echo "Certificate resolver:"; \
		echo "  1) Let's Encrypt HTTP-01 (myresolver)"; \
		echo "  2) Cloudflare DNS-01 (cloudflare_resolver)"; \
		res_def=1; [ "$$cur_res" = "cloudflare_resolver" ] && res_def=2; \
		read -p "Choose [1/2, default $$res_def]: " rc </dev/tty; \
		rc=$${rc:-$$res_def}; \
		if [ "$$rc" = "2" ]; then res="cloudflare_resolver"; else res="myresolver"; fi; \
		awk -v v="true" 'BEGIN{done=0} /^CHECKMK_TRAEFIK_ENABLE=/{print "CHECKMK_TRAEFIK_ENABLE=" v; done=1; next} {print} END{if(!done) print "CHECKMK_TRAEFIK_ENABLE=" v}' .env > .env.tmp && mv .env.tmp .env; \
		awk -v v="$$dom" 'BEGIN{done=0} /^CHECKMK_DOMAIN=/{print "CHECKMK_DOMAIN=" v; done=1; next} {print} END{if(!done) print "CHECKMK_DOMAIN=" v}' .env > .env.tmp && mv .env.tmp .env; \
		awk -v v="$$res" 'BEGIN{done=0} /^CHECKMK_CERTRESOLVER=/{print "CHECKMK_CERTRESOLVER=" v; done=1; next} {print} END{if(!done) print "CHECKMK_CERTRESOLVER=" v}' .env > .env.tmp && mv .env.tmp .env; \
		echo -e "$(CLR_GREEN)[✔] Traefik access configured: https://$$dom/ (resolver: $$res).$(CLR_RESET)"; \
		echo -e "$(CLR_YELLOW)[*] The Traefik stack (and its Docker network) must be running before Checkmk starts.$(CLR_RESET)"; \
	else \
		awk -v v="false" 'BEGIN{done=0} /^CHECKMK_TRAEFIK_ENABLE=/{print "CHECKMK_TRAEFIK_ENABLE=" v; done=1; next} {print} END{if(!done) print "CHECKMK_TRAEFIK_ENABLE=" v}' .env > .env.tmp && mv .env.tmp .env; \
		awk -v v="" 'BEGIN{done=0} /^CHECKMK_DOMAIN=/{print "CHECKMK_DOMAIN=" v; done=1; next} {print} END{if(!done) print "CHECKMK_DOMAIN=" v}' .env > .env.tmp && mv .env.tmp .env; \
		bind=$$(grep -E '^CHECKMK_WEB_BIND=' .env 2>/dev/null | cut -d '=' -f2-); \
		port=$$(grep -E '^CHECKMK_WEB_PORT=' .env 2>/dev/null | cut -d '=' -f2-); \
		site=$$(grep -E '^CHECKMK_SITE_ID=' .env 2>/dev/null | cut -d '=' -f2-); \
		echo -e "$(CLR_GREEN)[✔] Direct access configured: http://$${bind:-127.0.0.1}:$${port:-8080}/$${site:-cmk}/$(CLR_RESET)"; \
		echo -e "$(CLR_YELLOW)[*] Bind address is $${bind:-127.0.0.1}; set CHECKMK_WEB_BIND=0.0.0.0 to publish it.$(CLR_RESET)"; \
	fi

# SMTP relay host used for notification emails.
setup-mail: init-env
	@cur=$$(grep -E '^CHECKMK_MAIL_RELAY_HOST=' .env 2>/dev/null | cut -d '=' -f2-); \
	echo -e "$(CLR_YELLOW)[*] SMTP relay for Checkmk notifications:$(CLR_RESET)"; \
	echo "    Blank keeps the current value; type 'none' to disable email."; \
	read -p "Relay host [$$cur]: " host </dev/tty; \
	host=$${host:-$$cur}; \
	if [ "$$host" = "none" ]; then host=""; fi; \
	awk -v v="$$host" 'BEGIN{done=0} /^CHECKMK_MAIL_RELAY_HOST=/{print "CHECKMK_MAIL_RELAY_HOST=" v; done=1; next} {print} END{if(!done) print "CHECKMK_MAIL_RELAY_HOST=" v}' .env > .env.tmp && mv .env.tmp .env; \
	if [ -n "$$host" ]; then \
		echo -e "$(CLR_GREEN)[✔] Notifications will be relayed via '$$host'.$(CLR_RESET)"; \
	else \
		echo -e "$(CLR_GREEN)[✔] Email relay disabled.$(CLR_RESET)"; \
	fi

# Open the ports that must be reachable from the network:
# - agent receiver (8000) always
# - web UI only when it is not bound to loopback
setup-firewall: init-env
	@if ! command -v iptables >/dev/null 2>&1; then \
		echo -e "$(CLR_YELLOW)[!] iptables not found. Open the agent receiver port in your firewall manually.$(CLR_RESET)"; \
		exit 0; \
	fi; \
	SUDO=""; [ "$$(id -u)" -ne 0 ] && SUDO="sudo"; \
	agent=$$(grep -E '^CHECKMK_AGENT_RECEIVER_PORT=' .env 2>/dev/null | cut -d '=' -f2-); \
	agent=$${agent:-8000}; \
	bind=$$(grep -E '^CHECKMK_WEB_BIND=' .env 2>/dev/null | cut -d '=' -f2-); \
	port=$$(grep -E '^CHECKMK_WEB_PORT=' .env 2>/dev/null | cut -d '=' -f2-); \
	port=$${port:-8080}; \
	ports="$$agent"; \
	if [ "$$bind" != "127.0.0.1" ] && [ "$$bind" != "::1" ]; then ports="$$ports,$$port"; fi; \
	echo -e "$(CLR_CYAN)[*] Checking firewall for TCP port(s) $$ports...$(CLR_RESET)"; \
	if $$SUDO iptables -C INPUT -p tcp -m multiport --dports "$$ports" -j ACCEPT 2>/dev/null; then \
		echo -e "$(CLR_GREEN)[✔] Port(s) $$ports already open in iptables.$(CLR_RESET)"; \
	else \
		echo -e "$(CLR_YELLOW)[+] Opening port(s) $$ports in iptables...$(CLR_RESET)"; \
		$$SUDO iptables -I INPUT -p tcp -m multiport --dports "$$ports" -j ACCEPT; \
		if command -v netfilter-persistent >/dev/null 2>&1; then \
			$$SUDO netfilter-persistent save; \
		elif [ -d /etc/iptables ]; then \
			$$SUDO iptables-save | $$SUDO tee /etc/iptables/rules.v4 >/dev/null; \
		fi; \
		echo -e "$(CLR_GREEN)[✔] Port(s) $$ports opened and saved.$(CLR_RESET)"; \
	fi

# Interactive setup. Skips steps that are already configured.
setup-all: init-env setup-password setup-site setup-domain setup-mail setup-firewall report

install-checkmk: check-docker setup-all
	@$(MAKE) --no-print-directory check-traefik
	@echo -e "$(CLR_CYAN)[*] Starting Checkmk with Docker Compose...$(CLR_RESET)"
	@$(COMPOSE) up -d
	@echo -e "$(CLR_GREEN)[✔] Checkmk container started.$(CLR_RESET)"
	@echo -e "$(CLR_YELLOW)[*] First start creates and starts the site; this can take a few minutes.$(CLR_RESET)"
	@echo -e "$(CLR_YELLOW)[*] Follow the progress with: make logs$(CLR_RESET)"
	@$(MAKE) --no-print-directory url

# Print the UI URL for both modes.
url: init-env
	@site=$$(grep -E '^CHECKMK_SITE_ID=' .env 2>/dev/null | cut -d '=' -f2-); site=$${site:-cmk}; \
	if grep -q '^CHECKMK_TRAEFIK_ENABLE=true' .env 2>/dev/null; then \
		dom=$$(grep -E '^CHECKMK_DOMAIN=' .env 2>/dev/null | cut -d '=' -f2-); \
		echo -e "$(CLR_GREEN)https://$$dom/$$site/$(CLR_RESET)"; \
	else \
		bind=$$(grep -E '^CHECKMK_WEB_BIND=' .env 2>/dev/null | cut -d '=' -f2-); \
		port=$$(grep -E '^CHECKMK_WEB_PORT=' .env 2>/dev/null | cut -d '=' -f2-); \
		[ "$$bind" = "0.0.0.0" ] && bind=127.0.0.1; \
		echo -e "$(CLR_GREEN)http://$${bind:-127.0.0.1}:$${port:-8080}/$$site/$(CLR_RESET)"; \
	fi

report: init-env
	@SITE=$$(grep -E '^CHECKMK_SITE_ID=' .env 2>/dev/null | cut -d '=' -f2-); SITE=$${SITE:-cmk}; \
	TZ_VAL=$$(grep -E '^TZ=' .env 2>/dev/null | cut -d '=' -f2-); TZ_VAL=$${TZ_VAL:-UTC}; \
	PW=$$(grep -E '^CHECKMK_ADMIN_PASSWORD=' .env 2>/dev/null | cut -d '=' -f2-); \
	EN=$$(grep -E '^CHECKMK_TRAEFIK_ENABLE=' .env 2>/dev/null | cut -d '=' -f2-); \
	DOM=$$(grep -E '^CHECKMK_DOMAIN=' .env 2>/dev/null | cut -d '=' -f2-); \
	RES=$$(grep -E '^CHECKMK_CERTRESOLVER=' .env 2>/dev/null | cut -d '=' -f2-); \
	BIND=$$(grep -E '^CHECKMK_WEB_BIND=' .env 2>/dev/null | cut -d '=' -f2-); \
	PORT=$$(grep -E '^CHECKMK_WEB_PORT=' .env 2>/dev/null | cut -d '=' -f2-); \
	APORT=$$(grep -E '^CHECKMK_AGENT_RECEIVER_PORT=' .env 2>/dev/null | cut -d '=' -f2-); \
	MAIL=$$(grep -E '^CHECKMK_MAIL_RELAY_HOST=' .env 2>/dev/null | cut -d '=' -f2-); \
	IMG=$$(grep -E '^CHECKMK_IMAGE=' .env 2>/dev/null | cut -d '=' -f2-); \
	if [ "$$EN" = "true" ]; then \
		ACCESS="Traefik: https://$$DOM/$$SITE/ ($$RES)"; \
	else \
		ACCESS="Direct: http://$${BIND:-127.0.0.1}:$${PORT:-8080}/$$SITE/"; \
	fi; \
	if [ -n "$$PW" ]; then PW_STATUS="Configured"; else PW_STATUS="NOT SET"; fi; \
	CNAME=$$(grep -E '^CHECKMK_CONTAINER_NAME=' .env 2>/dev/null | cut -d '=' -f2-); CNAME=$${CNAME:-checkmk}; \
	STATE="not created"; HEALTH="n/a"; \
	if command -v $(DOCKER) >/dev/null 2>&1; then \
		if $(DOCKER) inspect "$$CNAME" >/dev/null 2>&1; then \
			STATE=$$($(DOCKER) inspect --format '{{.State.Status}}' "$$CNAME"); \
			HEALTH=$$($(DOCKER) inspect --format '{{if .State.Health}}{{.State.Health.Status}}{{else}}n/a{{end}}' "$$CNAME"); \
		fi; \
	fi; \
	echo ""; \
	echo -e "$(CLR_CYAN)╔══════════════════════════════════════════════════════════════════════════════╗$(CLR_RESET)"; \
	echo -e "$(CLR_CYAN)║$(CLR_RESET)                    $(CLR_BOLD)$(CLR_WHITE)CHECKMK CONFIGURATION & STATUS REPORT$(CLR_RESET)                     $(CLR_CYAN)║$(CLR_RESET)"; \
	echo -e "$(CLR_CYAN)╠══════════════════════════════════════════════════════════════════════════════╣$(CLR_RESET)"; \
	printf "$(CLR_CYAN)║$(CLR_RESET)  $(CLR_YELLOW)%-24s$(CLR_RESET) : $(CLR_WHITE)%-47s$(CLR_RESET)$(CLR_CYAN)║$(CLR_RESET)\n" "Image" "$$IMG"; \
	printf "$(CLR_CYAN)║$(CLR_RESET)  $(CLR_YELLOW)%-24s$(CLR_RESET) : $(CLR_WHITE)%-47s$(CLR_RESET)$(CLR_CYAN)║$(CLR_RESET)\n" "Site ID" "$$SITE"; \
	printf "$(CLR_CYAN)║$(CLR_RESET)  $(CLR_YELLOW)%-24s$(CLR_RESET) : $(CLR_WHITE)%-47s$(CLR_RESET)$(CLR_CYAN)║$(CLR_RESET)\n" "Web access" "$$ACCESS"; \
	printf "$(CLR_CYAN)║$(CLR_RESET)  $(CLR_YELLOW)%-24s$(CLR_RESET) : $(CLR_WHITE)%-47s$(CLR_RESET)$(CLR_CYAN)║$(CLR_RESET)\n" "Admin password" "$$PW_STATUS"; \
	printf "$(CLR_CYAN)║$(CLR_RESET)  $(CLR_YELLOW)%-24s$(CLR_RESET) : $(CLR_WHITE)%-47s$(CLR_RESET)$(CLR_CYAN)║$(CLR_RESET)\n" "Time zone" "$$TZ_VAL"; \
	printf "$(CLR_CYAN)║$(CLR_RESET)  $(CLR_YELLOW)%-24s$(CLR_RESET) : $(CLR_WHITE)%-47s$(CLR_RESET)$(CLR_CYAN)║$(CLR_RESET)\n" "Agent receiver port" "$${APORT:-8000}"; \
	printf "$(CLR_CYAN)║$(CLR_RESET)  $(CLR_YELLOW)%-24s$(CLR_RESET) : $(CLR_WHITE)%-47s$(CLR_RESET)$(CLR_CYAN)║$(CLR_RESET)\n" "Mail relay" "$${MAIL:-disabled}"; \
	printf "$(CLR_CYAN)║$(CLR_RESET)  $(CLR_YELLOW)%-24s$(CLR_RESET) : $(CLR_WHITE)%-47s$(CLR_RESET)$(CLR_CYAN)║$(CLR_RESET)\n" "Container" "$$STATE (health: $$HEALTH)"; \
	echo -e "$(CLR_CYAN)╚══════════════════════════════════════════════════════════════════════════════╝$(CLR_RESET)"; \
	echo ""

requirements:
	@echo -e "$(CLR_CYAN)$(CLR_BOLD)Checkmk recommended resources (official sizing, per site)$(CLR_RESET)"
	@printf "  %-12s %-16s %-22s %-8s %s\n" "Hosts" "Services" "CPU" "RAM" "Disk"
	@printf "  %-12s %-16s %-22s %-8s %s\n" "100" "3,000" "2 cores @ 2.0 GHz" "8 GB" "120 GB SSD"
	@printf "  %-12s %-16s %-22s %-8s %s\n" "500" "15,000" "4 cores @ 2.0 GHz" "16 GB" "240 GB SSD"
	@printf "  %-12s %-16s %-22s %-8s %s\n" "1,000" "30,000" "4 cores @ 2.4 GHz" "24 GB" "240 GB SSD"
	@printf "  %-12s %-16s %-22s %-8s %s\n" "2,500" "50,000-75,000" "8 cores @ 2.4 GHz" "32 GB" "480 GB SSD"
	@printf "  %-12s %-16s %-22s %-8s %s\n" "5,000" "100,000-150,000" "8 cores @ 3.0 GHz" "48 GB" "480 GB SSD"
	@printf "  %-12s %-16s %-22s %-8s %s\n" "10,000" "300,000-400,000" "12 cores @ 3.0 GHz" "128 GB+" "960 GB SSD"
	@echo ""
	@echo -e "  $(CLR_YELLOW)Source: https://checkmk.com/product/checkmk-system-requirements$(CLR_RESET)"
	@echo -e "  $(CLR_YELLOW)These figures are for the commercial editions. Community uses the Nagios core$(CLR_RESET)"
	@echo -e "  $(CLR_YELLOW)and needs more CPU/RAM for the same number of services.$(CLR_RESET)"
	@echo -e "  $(CLR_YELLOW)For <=10 hosts, 2 vCPU / 4 GB RAM is comfortable for Community.$(CLR_RESET)"

restart: check-docker
	@echo -e "$(CLR_YELLOW)[*] Recreating the Checkmk container...$(CLR_RESET)"
	@$(COMPOSE) up -d --force-recreate
	@echo -e "$(CLR_GREEN)[✔] Checkmk recreated.$(CLR_RESET)"

stop: init-env
	@$(COMPOSE) stop
	@echo -e "$(CLR_GREEN)[✔] Checkmk stopped. Data is preserved.$(CLR_RESET)"

down: init-env
	@$(COMPOSE) down
	@echo -e "$(CLR_GREEN)[✔] Container removed. The data volume was kept.$(CLR_RESET)"

uninstall: init-env
	@echo -e "$(CLR_RED)[!] This removes the container AND the checkmk-sites volume.$(CLR_RESET)"; \
	echo -e "$(CLR_RED)    All configuration, history and RRD data will be lost.$(CLR_RESET)"; \
	read -p "Type DELETE to continue: " answer </dev/tty; \
	if [ "$$answer" != "DELETE" ]; then echo "Aborted."; exit 1; fi; \
	$(COMPOSE) down -v --remove-orphans; \
	echo -e "$(CLR_GREEN)[✔] Checkmk and its data volume removed.$(CLR_RESET)"

logs: init-env
	@$(COMPOSE) logs -f --tail=200 checkmk

status: init-env
	@$(COMPOSE) ps
	@CID=$$($(COMPOSE) ps -q checkmk); \
	if [ -n "$$CID" ]; then \
		echo -e "$(CLR_CYAN)[*] Health:$(CLR_RESET) $$($(DOCKER) inspect --format '{{if .State.Health}}{{.State.Health.Status}}{{else}}n/a{{end}}' "$$CID")"; \
	fi

shell: init-env
	@$(COMPOSE) exec -u cmk checkmk bash

root-shell: init-env
	@$(COMPOSE) exec checkmk bash

password: init-env
	@$(COMPOSE) exec -u cmk checkmk bash -lc 'cmk-passwd cmkadmin'

backup: init-env
	@mkdir -p backups; \
	CID=$$($(COMPOSE) ps -q checkmk); \
	if [ -z "$$CID" ]; then echo -e "$(CLR_RED)[!] Checkmk is not running.$(CLR_RESET)"; exit 1; fi; \
	SITE=$$(grep -E '^CHECKMK_SITE_ID=' .env 2>/dev/null | cut -d '=' -f2-); SITE=$${SITE:-cmk}; \
	NAME="checkmk-$$(date +%Y%m%d-%H%M%S).tar.gz"; \
	echo -e "$(CLR_YELLOW)[*] Creating backup $$NAME ...$(CLR_RESET)"; \
	$(DOCKER) exec -u cmk -e OMD_SITE="$$SITE" "$$CID" bash -lc "omd backup '/tmp/$$NAME'" >/dev/null; \
	$(DOCKER) cp "$$CID:/tmp/$$NAME" "backups/$$NAME" >/dev/null; \
	$(DOCKER) exec -u cmk "$$CID" rm -f "/tmp/$$NAME"; \
	SIZE=$$(du -h "backups/$$NAME" | cut -f1); \
	echo -e "$(CLR_GREEN)[✔] Saved backups/$$NAME ($$SIZE)$(CLR_RESET)"

# A new image version is applied by recreating the container with the same
# volume; the image updates the existing site automatically on start.
update: init-env check-docker
	@if [ -n "$(IMAGE)" ]; then \
		awk -v v="$(IMAGE)" 'BEGIN{done=0} /^CHECKMK_IMAGE=/{print "CHECKMK_IMAGE=" v; done=1; next} {print} END{if(!done) print "CHECKMK_IMAGE=" v}' .env > .env.tmp && mv .env.tmp .env; \
	fi; \
	echo -e "$(CLR_YELLOW)[!] Take a backup before updating: make backup$(CLR_RESET)"; \
	read -p "Continue with the update? [y/N]: " go </dev/tty; \
	if [ "$$go" != "y" ] && [ "$$go" != "Y" ]; then echo "Aborted."; exit 1; fi; \
	image_now=$$(grep -E '^CHECKMK_IMAGE=' .env 2>/dev/null | cut -d '=' -f2-); \
	echo -e "$(CLR_CYAN)[*] Pulling $$image_now ...$(CLR_RESET)"; \
	$(COMPOSE) pull checkmk; \
	$(COMPOSE) up -d; \
	echo -e "$(CLR_GREEN)[✔] Container recreated. The image updates the site on start; watch it with 'make logs'.$(CLR_RESET)"
