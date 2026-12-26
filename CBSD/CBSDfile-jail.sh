#!/bin/sh
if [ $# -lt 4 ]; then
    echo "Usage: $0 <JAIL_NAME> <ROOTPWD> <WORKUSER> <WORKPWD> [AUTO_START:default=0|1]"
    exit 1
fi

JAIL_NAME=$1
ROOTPWD=$(openssl passwd -6 $2 | tr -d '\n' | b64encode -r -)
WORKUSER=$3
WORKPWD=$(openssl passwd -6 $4 | tr -d '\n' | b64encode -r -)

AUTO_START=0
if [ -n "${5:-}" ] && [ "${5:-}" != "0" ]; then
    AUTO_START=1
fi

J_DOMAIN=$(hostname -d)

SED_SSHD_PATCH=`cat <<"__PATCH__" | b64encode -r -
sed -i '' -E 's|^(#?[[:space:]]*Port[[:space:]].*)|Include /etc/ssh/sshd_config.d/*.conf\\
\1|' /etc/ssh/sshd_config.local
__PATCH__`

cat <<__EOF__
# Create CBSD jail: "${JAIL_NAME}"
quiet=0
jail_${JAIL_NAME}()
{
    profile="default"
    ip4_addr="DHCP"
    host_hostname="${JAIL_NAME}.${J_DOMAIN}"
    interface="auto"
    ver="native"
    allow_devfs=1
    allow_fusefs=1
    allow_kmem=1
    allow_raw_sockets=1
    allow_sysvipc=1
    allow_vmm=1
    allow_mlock=1
    mount_devfs=1
    mount_fdescfs=1
    mount_procfs=1
    mount_kernel=1
    mount_obj=1
    mount_src=1
    mount_ports=1
    auto_baseupdate=0
    pkg_bootstrap=1
    runasap=1
    astart=${AUTO_START}
    ssh_wait=1
}

postcreate_${JAIL_NAME}()
{
    local _ip
    jexec mkdir -p /usr/local/etc/pkg/repos
    jscp FreeBSD.conf ${JAIL_NAME}:/usr/local/etc/pkg/repos/

    sysrc \\
hostname="${JAIL_NAME}.${J_DOMAIN}" \\
dumpdir="NO" \\
dumdev="NO" \\
savecore_enable="NO" \\
sendmail_enable="NONE" \\
syslogd_flags="-ss -cc" \\
sshd_flags="-oUseDNS=no -f /etc/ssh/sshd_config.local" \\
sshd_enable="YES"

    jexec <<__EOJEXEC__
pw groupadd sudo
echo '${ROOTPWD}' | b64decode -r | pw usermod -u 0 -H 0
echo '${WORKPWD}' | b64decode -r | pw useradd -n ${WORKUSER} -m -M 0750 -s /bin/sh -G wheel,sudo -c 'Administrator' -H 0
cp /usr/share/examples/etc/make.conf /etc/
echo "PKG_FILESITE = false;" >> /usr/local/etc/pkg.conf
env ASSUME_ALWAYS_YES=yes pkg update
env ASSUME_ALWAYS_YES=yes pkg install -y openssl sudo perl5 bash python3
cp /etc/ssh/sshd_config /etc/ssh/sshd_config.local
# Hack for patching /etc/ssh/sshd_config.local
echo '${SED_SSHD_PATCH}' | b64decode -r | /bin/sh
mkdir -p /etc/ssh/sshd_config.d
echo "PermitRootLogin no
MaxAuthTries 3
MaxSessions 3
PubkeyAuthentication yes
PasswordAuthentication yes
AllowTcpForwarding yes
UseDNS no
UseBlacklist yes
AllowUsers ${WORKUSER}" > /etc/ssh/sshd_config.d/10-common.conf
ssh-keygen -A
service sshd restart
__EOJEXEC__
}
__EOF__

exit 0
