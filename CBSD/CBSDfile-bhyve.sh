#!/bin/sh
if [ $# -lt 9 ]; then
    echo "Usage: $0 <BHYVE_NAME> <VM_CPUS> <VM_RAM> <VM_IMAGE_SIZE> <VM_OS> <VM_PROFILE> <VM_INTERFACE> <WORKUSER> <WORKPWD> [AUTO_START:defualt=0|1]"
    exit 1
fi

BHYVE_NAME=$1
VM_CPUS=$2
VM_RAM=$3
VM_IMAGE_SIZE=$4
VM_OS=$5
VM_PROFILE=$6
VM_INTERFACE=$7
WORKUSER=$8
WORKPWD=$9

AUTO_START=0
if [ -n "${10:-}" ] && [ "${10:-}" != "0" ]; then
    AUTO_START=1
fi

B_DOMAIN=$(hostname -d)
[ -z "${B_DOMAIN}" ] && B_DOMAIN="dev.local"

IP4_GW=$(ifconfig ${VM_INTERFACE} inet | grep inet | head -n1 | awk '{print $2}')
[ -z "$IP4_GW" ] && IP4_GW=$(netstat -rnf inet | grep default | awk '{print $2}')

NS_IP=$(grep 'nameserver' /etc/resolv.conf | awk '{print $2}' | tr "\n" " ")

cat <<__EOF__
# Create CBSD bhyve-vm: "${BHYVE_NAME}"
quiet=0
bhyve_${BHYVE_NAME}()
{
    # VM resources
    vm_cpus="${VM_CPUS}"
    vm_ram="${VM_RAM}"
    imgsize="${VM_IMAGE_SIZE}"

    # VM OS type
    vm_os_type="${VM_OS}"
    vm_os_profile="${VM_PROFILE}"

    interface="${VM_INTERFACE}"
    ip4_addr="DHCP"
    ip4_gw="${IP4_GW}"
    host_hostname="${BHYVE_NAME}.${B_DOMAIN}"
    fqdn="${BHYVE_NAME}.${B_DOMAIN}"

    ci_jname="${BHYVE_NAME}"
    ci_fqdn="\${fqdn}"
    ci_ip4_addr="\${ip4_addr}"
    ci_gw4="\${ip4_gw}"
    ci_nameserver_address="${NS_IP}"

    ci_user_add="${WORKUSER}"
    ci_user_pw_user="${WORKPWD}"
    #ci_user_gecos_${WORKUSER}="Administrator"
    #ci_user_home_${WORKUSER}="/home/${WORKUSER}"
    #ci_user_shell_${WORKUSER}="/bin/sh"
    #ci_user_member_groups_${WORKUSER}="sudo"

    runasap=1
    astart=${AUTO_START}
    ssh_wait=1
}
__EOF__

exit 0
