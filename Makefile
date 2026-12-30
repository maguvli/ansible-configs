# BSD Makefile
SSH_KEY_MANAGEMENT?=./ssh_key_management.sh
KEY_TYPE?=ed25519

.SHELL: name=sh path=/bin/sh
.PHONY: help ssh-setup ssk-key-list ssh-key-gen ssh-key-copy ssh-key-rotate newjail rmjail check_jail list-bhyve-cloud list-bhyve-iso newbhyve rmbhyve check_bhyve ansible-sudoers ansible-tasks

help:
	@echo "Configuration management:"
	@printf "\n - - - ssh keys management\n"
	@echo "ssh-setup"
	@echo "ssh-key-list"
	@echo "ssh-key-gen KEY_NAME=<name> [KEY_TYPE=ed25519 | ecdsa | ecdsa-sk | ed25519-sk | rsa]"
	@echo "ssh-key-copy KEY_NAME=<file_name> HOSTS=\"<user@host1[:port[:alias]] ... user@hostN[:port[:alias]]>\""
	@echo "ssh-key-rotate KEY_NAME=<file_name>"
	@printf "\n - - - jail\n"
	@echo "newjail JAIL_NAME=<name> ROOTPWD=<root_password> WORKUSER=<login> WORKPWD=<password> [AUTO_START=0 | 1]"
	@echo "rmjail JAIL_NAME=<name>"
	@printf "\n - - - bhyve\n"
	@echo "list-bhyve-cloud"
	@echo "list-bhyve-iso"
	@echo "newbhyve BHYVE_NAME=<name> VM_CPUS=<1...> VM_RAM=<1g...> VM_IMAGE_SIZE=<1g...> VM_OS=<linux> VM_PROFILE=<ex.:cloud-Debian-13-x86_64> \
	VM_INTERFACE=<ex.:cbsdbr0> WORKUSER=<login> WORKPWD=<password> [AUTO_START=0 | 1]"
	@echo "rmbhyve BHYVE_NAME=<name>"
	@printf "\n - - - ansible\n"
	@echo "ansible-sudoers HOSTS=<host1 ...> ROOTPWD=<password>"
	@echo "ansible-tasks HOSTS=<host1 ...> TASKS=<task1 ...> VARS=<var_name1=value1 ... var_nameN=valueN>"
	@echo

ssh-setup:
	@$(SSH_KEY_MANAGEMENT) setup

ssh-key-list:
	@echo "- - - SSH keys in ~/.ssh"
	@ls -1 $(HOME)/.ssh/*.pub 2>/dev/null | sed 's/\.pub$$//' | xargs -n1 basename || echo "	(no keys found in ~/.ssh)"
	@echo "- - - Modular ssh configs in ~/.ssh"
	@ls -1 $(HOME)/.ssh/*.conf 2>/dev/null | xargs -n1 basename || echo "	(no configs found in ~/.ssh)"

ssh-key-gen:
	@test -n "$(KEY_NAME)" || { echo "'KEY_NAME' is required" >&2; exit 1; }
	@test ! -e "$(HOME)/.ssh/id_$(KEY_TYPE)_$(KEY_NAME)" || { echo "SSH key exists $(HOME)/.ssh/id_$(KEY_TYPE)_$(KEY_NAME) use another 'KEY_NAME' or 'KEY_TYPE'" >&2; exit 1; }
	@$(SSH_KEY_MANAGEMENT) keygen "$(KEY_NAME)" "$(KEY_TYPE)"
	@echo "SSH key: id_$(KEY_TYPE)_$(KEY_NAME)"

ssh-key-copy:
	@test -n "$(KEY_NAME)" || { echo "'KEY_NAME' is required" >&2; exit 1; }
	@test -n "$(HOSTS)" || { echo "'HOSTS' is required" >&2; exit 1; }
	@$(SSH_KEY_MANAGEMENT) copyto "$(KEY_NAME)" "$(HOSTS)"

ssh-key-rotate:
	@test -n "$(KEY_NAME)" || { echo "'KEY_NAME' is required" >&2; exit 1; }
	@$(SSH_KEY_MANAGEMENT) rotate "$(KEY_NAME)"

newjail: check_jail
	@test ! -d "./CBSD/CBSDfiles/$(JAIL_NAME)" || { echo "'$(JAIL_NAME)' directory already exists" >&2; exit 1; }
	mkdir -p ./CBSD/CBSDfiles/$(JAIL_NAME)
	sh ./CBSD/CBSDfile-jail.sh "$(JAIL_NAME)" "$(ROOTPWD)" "$(WORKUSER)" "$(WORKPWD)" "$(AUTO_START)" > ./CBSD/CBSDfiles/$(JAIL_NAME)/CBSDfile
	cp ./CBSD/FreeBSD.conf ./CBSD/CBSDfiles/$(JAIL_NAME)/
	cd ./CBSD/CBSDfiles/$(JAIL_NAME) && sudo cbsd up

rmjail: check_jail
	@test -d "./CBSD/CBSDfiles/$(JAIL_NAME)" || { echo "'$(JAIL_NAME)' directory is absent" >&2; exit 1; }
	-cd ./CBSD/CBSDfiles/$(JAIL_NAME) && sudo cbsd destroy
	rm -rf ./CBSD/CBSDfiles/$(JAIL_NAME)

check_jail:
	@test -n "$(JAIL_NAME)" || { echo "'JAIL_NAME' is required" >&2; exit 1; }

list-bhyve-cloud:
	cbsd get-profiles src=cloud

list-bhyve-iso:
	cbsd get-profiles src=iso

newbhyve: check_bhyve
	@test ! -d "./CBSD/CBSDfiles/$(BHYVE_NAME)" || { echo "'$(BHYVE_NAME)' directory already exists" >&2; exit 1; }
	mkdir -p ./CBSD/CBSDfiles/$(BHYVE_NAME)
	sh ./CBSD/CBSDfile-bhyve.sh "$(BHYVE_NAME)" "$(VM_CPUS)" "$(VM_RAM)" "$(VM_IMAGE_SIZE)" "$(VM_OS)" "$(VM_PROFILE)" "$(VM_INTERFACE)" "$(WORKUSER)" "$(WORKPWD)" "$(AUTO_START)" > ./CBSD/CBSDfiles/$(BHYVE_NAME)/CBSDfile
	cd ./CBSD/CBSDfiles/$(BHYVE_NAME) && sudo cbsd up

rmbhyve: check_bhyve
	@test -d "./CBSD/CBSDfiles/$(BHYVE_NAME)" || { echo "'$(BHYVE_NAME)' directory is absent" >&2; exit 1; }
	-cd ./CBSD/CBSDfiles/$(BHYVE_NAME) && sudo cbsd destroy
	rm -rf ./CBSD/CBSDfiles/$(BHYVE_NAME)

check_bhyve:
	@test -n "$(BHYVE_NAME)" || { echo "'BHYVE_NAME' is required" >&2; exit 1; }

ansible-sudoers:
	@test -n "$(HOSTS)" || { echo "Error: HOSTS is required" >&2; exit 1; }
	@HOST_LIST=$$(printf '%s' "$(HOSTS)" | tr ' ' ','); \
	ansible-playbook -i "$${HOST_LIST}," \
	-e "hosts=$${HOST_LIST}" \
	-e "root_password=$(ROOTPWD)" \
	playbooks/conf_common_sudoers.yml

ansible-tasks:
	@test -n "$(HOSTS)" || { echo "Error: HOSTS is required" >&2; exit 1; }
	@test -n "$(TASKS)" || { echo "Error: TASKS is required" >&2; exit 1; }
	@HOST_LIST=$$(printf '%s' "$(HOSTS)" | tr ' ' ','); \
	ansible-playbook -i "$${HOST_LIST}," \
	-e "hosts=$${HOST_LIST}" \
	-e "tasks=$(TASKS)" \
	-e "$(VARS)" \
	playbooks/run_tasks.yml
