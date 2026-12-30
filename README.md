# Configuration Management in FreeBSD

Automated provisioning and configuration management for FreeBSD virtual environments using **CBSD** and **Ansible**.

## Overview

The repository consists of three levels:

1. **Provisioning CBSD [github.com/cbsd/cbsd](https://github.com/cbsd/cbsd):** fast deployment of clean environments (`jail` and `bhyve`) with a pre-configured base system and SSH access.
2. **SSH key management (`./ssh_key_management.sh`):** modular `~/.ssh` configuration, key generation, deployment to hosts, and zero-downtime key rotation.
3. **Configuration management Ansible [github.com/ansible/ansible](https://github.com/ansible/ansible):** post-deployment system configuration and software setup across FreeBSD and Linux.

Makefile is the entry point - run `make help` for available targets.

## Project Structure

```text
./
├── CBSD/                  # CBSDfile generators and templates
│   ├── ...
│   ├── FreeBSD.conf       # Custom pkg repository mirrors for jails
│   └── CBSDfiles/         # Generated environment directories
├── playbooks/             # Ansible playbooks and roles
├── ssh_key_management.sh  # SSH key management utility
└── Makefile               # Build environments and run Ansible playbooks
```

## System Requirements

Tested and verified on the following stack:

- **OS:** FreeBSD `amd64`.
- **Hardware:** CPU with hardware virtualization support (Intel VT-x with EPT or AMD-V with RVI).
- **Kernel modules:**
  - `vmm` - `bhyve` hypervisor;
  - `nmdm` - virtual null-modem serial ports for VM console access;
  - `if_bridge`, `if_tap`, `if_epair` - network bridges and virtual interfaces.
- **Build tools:** standard BSD `make` (GNU `make` optional).
- **Host packages:** `cbsd`, `lang/python3`, `sysutils/ansible`.

## CBSD

- `CBSDfile-jail.sh` - generator of `jail` CBSDfile templates to create CBSD environments in `./CBSD/CBSDfiles/`.
- `CBSDfile-bhyve.sh` - generator of `bhyve` CBSDfile templates to create CBSD environments in `./CBSD/CBSDfiles/`.

## SSH key management

- `ssh_key_management.sh` - CLI helper to split `~/.ssh/config` into modular `*.conf` files, generate key pairs, deploy public keys to hosts, and rotate existing keys with timestamped backups (`_yymmddHHMM_old`).

## Ansible playbooks

- `conf_common_sudoers.yml` - common `sudoers` configuration. Accepts `hosts` as a comma/space-separated list and `root_password` for `su` fallback.
- `run_tasks.yml` - apply selected role tasks to hosts. Accepts `hosts` and `tasks` as a comma/space-separated lists.
