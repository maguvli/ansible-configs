# Configuration Management in FreeBSD

Automated provisioning and configuration management for FreeBSD virtual environments using **CBSD** and **Ansible**.

## Overview

The repository consists of two levels:

1. **CBSD (provisioning) [github.com/cbsd/cbsd](https://github.com/cbsd/cbsd):** fast deployment of clean environments (`jail` and `bhyve`) with a pre-configured base system and SSH access.
2. **Ansible (configuration management) [github.com/ansible/ansible](https://github.com/ansible/ansible):** post-deployment system configuration and software setup across FreeBSD and Linux.

Makefile is the entry point - run `make help` for available targets.

## Project Structure

```text
./
├── CBSD/                # CBSDfile generators and templates
│   ├── ...
│   ├── FreeBSD.conf     # Custom pkg repository mirrors for jails
│   └── CBSDfiles/       # Generated environment directories
├── playbooks/           # Ansible playbooks and roles
└── Makefile             # Build environments and run Ansible playbooks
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
- **Host packages:** `cbsd`, `sysutils/ansible`.

## CBSD

- `CBSDfile-jail.sh` - Generator of `jail` CBSDfile templates to create CBSD environments in ./CBSD/CBSDfiles/.
- `CBSDfile-bhyve.sh` - Generator of `bhyve` CBSDfile templates to create CBSD environments in ./CBSD/CBSDfiles/.

## Ansible playbooks

**TODO:**

- ansible ssh key management
- ansible sudo configuration
