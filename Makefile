# BSD Makefile
.SHELL: name=sh path=/bin/sh
.PHONY: help newjail rmjail check_jail list-bhyve-cloud list-bhyve-iso newbhyve rmbhyve check_bhyve

help:
	@echo Configuration management:
	@echo - - - jail
	@echo newjail JAIL_NAME=[name] ROOTPWD=[root_password] WORKUSER=[login] WORKPWD=[password] [AUTO_START=0\|1]
	@echo rmjail JAIL_NAME=[name]
	@echo - - - bhyve
	@echo list-bhyve-cloud
	@echo list-bhyve-iso
	@echo newbhyve BHYVE_NAME=[name] VM_CPUS=[1..] VM_RAM=[1g..] VM_IMAGE_SIZE=[1g..] VM_OS=[linux] VM_PROFILE=[cloud-Debian-13-x86_64] \
	VM_INTERFACE=[cbsdbr0] WORKUSER=[login] WORKPWD=[password] [AUTO_START=0\|1]
	@echo rmbhyve BHYVE_NAME=[name]

newjail: check_jail
	@test ! -d "./CBSD/CBSDfiles/$(JAIL_NAME)" || { echo "$(JAIL_NAME) directory already exists"; exit 1; }
	mkdir -p ./CBSD/CBSDfiles/$(JAIL_NAME)
	sh ./CBSD/CBSDfile-jail.sh $(JAIL_NAME) $(ROOTPWD) $(WORKUSER) $(WORKPWD) $(AUTO_START) > ./CBSD/CBSDfiles/$(JAIL_NAME)/CBSDfile
	cp ./CBSD/FreeBSD.conf ./CBSD/CBSDfiles/$(JAIL_NAME)/
	cd ./CBSD/CBSDfiles/$(JAIL_NAME) && sudo cbsd up

rmjail: check_jail
	@test -d "./CBSD/CBSDfiles/$(JAIL_NAME)" || { echo "$(JAIL_NAME) directory is absent"; exit 1; }
	-cd ./CBSD/CBSDfiles/$(JAIL_NAME) && sudo cbsd destroy
	rm -rf ./CBSD/CBSDfiles/$(JAIL_NAME)

check_jail:
	@test -n "$(JAIL_NAME)" || { echo "JAIL_NAME is required" >&2; exit 1; }

list-bhyve-cloud:
	cbsd get-profiles src=cloud

list-bhyve-iso:
	cbsd get-profiles src=iso

newbhyve: check_bhyve
	@test ! -d "./CBSD/CBSDfiles/$(BHYVE_NAME)" || { echo "$(BHYVE_NAME) directory already exists"; exit 1; }
	mkdir -p ./CBSD/CBSDfiles/$(BHYVE_NAME)
	sh ./CBSD/CBSDfile-bhyve.sh $(BHYVE_NAME) $(VM_CPUS) $(VM_RAM) $(VM_IMAGE_SIZE) $(VM_OS) $(VM_PROFILE) $(VM_INTERFACE) $(WORKUSER) $(WORKPWD) $(AUTO_START) > ./CBSD/CBSDfiles/$(BHYVE_NAME)/CBSDfile
	cd ./CBSD/CBSDfiles/$(BHYVE_NAME) && sudo cbsd up

rmbhyve: check_bhyve
	@test -d "./CBSD/CBSDfiles/$(BHYVE_NAME)" || { echo "$(BHYVE_NAME) directory is absent"; exit 1; }
	-cd ./CBSD/CBSDfiles/$(BHYVE_NAME) && sudo cbsd destroy
	rm -rf ./CBSD/CBSDfiles/$(BHYVE_NAME)

check_bhyve:
	@test -n "$(BHYVE_NAME)" || { echo "BHYVE_NAME is required" >&2; exit 1; }

