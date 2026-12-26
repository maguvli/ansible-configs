#!/bin/sh
set -e

SSH_DIR="${HOME}/.ssh"
SSH_CONFIG="${SSH_DIR}/config"

help() {
    cat <<__EOFHELP__
Usage: $0 <command> [arguments]

Commands:
  help
        Show help

  setup
        Migrate existing ${SSH_CONFIG} into modular *.conf files in ${SSH_DIR}

  keygen <key_name> [key_type]
        Generate SSH key pair named 'key_name' using algorithm 'key_type' (default: ed25519 | ecdsa | ecdsa-sk | ed25519-sk | rsa)

  copyto <key_name> "<user@host1[:port[:alias]]> ... <user@hostN[:port[:alias]]>"
        Copy public key to remote host(s) and create ssh client configuration in ${SSH_DIR}/<key_name>.conf
        If port is omitted, defaults to 22. If alias is omitted, defaults to host.

  rotate <key_name>
        Rotate existing key named 'key_name' on each host in ~/.ssh/<key_name>.conf

__EOFHELP__
}

# Migrate monolithic ~/.ssh/config into modular *.conf files
setup_ssh_config() {
    if [ ! -d "${SSH_DIR}" ]; then
        mkdir -p "${SSH_DIR}"
        chmod 700 "${SSH_DIR}"
    fi

    if [ ! -f "${SSH_CONFIG}" ]; then
        printf 'Include *.conf\n' > "${SSH_CONFIG}"
        chmod 600 "${SSH_CONFIG}"
        echo "Info: created ${SSH_CONFIG}"
        exit 0
    fi

    if grep -qE '^[[:space:]]*Include[[:space:]]+\*\.conf' "${SSH_CONFIG}"; then
        echo "Info: ${SSH_CONFIG} already configured"
        exit 0
    fi

    cp -p "${SSH_CONFIG}" "${SSH_CONFIG}.old"
    chmod 600 "${SSH_CONFIG}.old"

    awk -v ssh_d="${SSH_DIR}" '
        function flush_block(target_file, key_name, n, parts) {
            if (block == "") return
            if (identity != "") {
                n = split(identity, parts, "/")
                key_name = parts[n]
                gsub(/["'\'']/, "", key_name)
                target_file = ssh_d "/" key_name ".conf"
            } else {
                target_file = ssh_d "/00-general.conf"
            }
            print block >> target_file
            close(target_file)
            block = ""
            identity = ""
        }
        /^[[:space:]]*Host[[:space:]]+/ { flush_block() }
        {
            if ($0 ~ /^[[:space:]]*IdentityFile[[:space:]]+/) {
                line = $0
                sub(/^[[:space:]]*IdentityFile[[:space:]]+/, "", line)
                sub(/[[:space:]]+$/, "", line)
                identity = line
            }
            block = (block == "" ? $0 : block "\n" $0)
        }
        END { flush_block() }
    ' "${SSH_CONFIG}.old"
    #
    printf 'Include *.conf\n' > "${SSH_CONFIG}"
    # Preserve any pre-existing custom Include directives without failing under set -e
    grep -E '^[[:space:]]*Include[[:space:]]+' "${SSH_CONFIG}.old" | grep -vF 'Include *.conf' >> "${SSH_CONFIG}" || true
    chmod 600 "${SSH_CONFIG}"
    chmod 600 "${SSH_DIR}"/*.conf 2>/dev/null || true
    printf 'Info: backed up old config to %s.old\nInfo: %s configured for modular key management\n\n' "${SSH_CONFIG}" "${SSH_DIR}"
}

# Generate a new SSH key pair in ~/.ssh
ssh_key_generation() {
    KEYNAME=$1
    KEYTYPE=${2:-ed25519}
    KEYPATH="${SSH_DIR}/id_${KEYTYPE}_${KEYNAME}"
    #
    [ -d "${SSH_DIR}" ] || { echo "Error: directory ${SSH_DIR} does not exist (run '$0 setup' first)" >&2; exit 1; }
    [ ! -f "${KEYPATH}" ] || { printf 'Warning: key already exists:\n%s\n\n' ${KEYPATH}; exit 0; }
    #
    ssh-keygen -t "${KEYTYPE}" -f "${KEYPATH}" -N "" -C "${KEYNAME}"
    printf 'Info: new key created:\n%s\n\n' "${KEYPATH}"
}

# Parse target ssh host strings: [user@]host[:port[:alias]] - "login host port alias"
parse_hosts() {
    HOSTS=$1
    CUR_USR=$(id -un)

    for HOST in ${HOSTS}; do
        case "${HOST}" in
            *@*) ;;
            *)
                [ -n "${HOST}" ] || { echo "Error: bad ssh host '${HOST}'" >&2; continue; }
                HOST="${CUR_USR}@${HOST}"
                ;;
        esac
        #
        _login=${HOST%%@*}
        _params=${HOST#*@}
        # _params = host[:port][:alias]
        _host=${_params%%:*}
        #
        [ -n "${_login}" ] && [ -n "${_host}" ] || { echo "Error: bad ssh host '${HOST}'" >&2; continue; }
        #
        if [ "${_host}" = "${_params}" ]; then
            # login@host
            _port="22"
            _alias="${_host}"
        else
            _after=${_params#*:}
            _port=${_after%%:*}
            if [ "${_port}" = "${_after}" ]; then
                # login@host:port
                [ -n "${_port}" ] || _port="22"
                _alias="${_host}"
            else
                # login@host::
                _alias=${_after#*:}
                [ -n "${_port}" ] || _port="22"
                [ -n "${_alias}" ] || _alias="${_host}"
            fi
        fi
        printf '%s %s %s %s\n' "${_login}" "${_host}" "${_port}" "${_alias}"
    done
}

# Deploy public key to remote host(s) and update ~/.ssh/<key_name>.conf
ssh_key_copyto() {
    KEYFILENAME=$1
    shift
    SSH_HOSTS="$*"
    KEYPATH="${SSH_DIR}/${KEYFILENAME}"
    KEYCONFIG="${KEYPATH}.conf"

    [ -f "${KEYPATH}" ] || { echo "Error: private key ${KEYPATH} not found" >&2; exit 1; }
    [ -f "${KEYPATH}.pub" ] || { echo "Error: public key ${KEYPATH}.pub not found" >&2; exit 1; }
    [ -f "${KEYCONFIG}" ] || { touch "${KEYCONFIG}"; chmod 600 "${KEYCONFIG}"; }
    
    _parsed_tmp=$(mktemp "${SSH_DIR}/_tmp_ssh_hosts.XXXXXXXX")
    trap 'rm -f "${_parsed_tmp}"' EXIT
    parse_hosts "${SSH_HOSTS}" > "${_parsed_tmp}"
    #if ! parse_hosts "${SSH_HOSTS}" > "${_parsed_tmp}"; then
    #    rm -f "${_parsed_tmp}"
    #    return 1
    #fi
    #
    while IFS=' ' read -r _login _host _port _alias; do
        if grep -qE "^[[:space:]]*Host[[:space:]]+${_alias}$" "${KEYCONFIG}" 2>/dev/null; then
            echo "Warning: ssh host alias '${_alias}' already exists in '${KEYCONFIG}', skipping" >&2
            continue
        fi
        #
        echo "Info: deploying '${KEYFILENAME}.pub' to ${_login}@${_host}:${_port} ..."
        ssh-copy-id -o PubkeyAuthentication=no \
        -o PreferredAuthentications=password \
        -o StrictHostKeyChecking=accept-new \
        -i "${KEYPATH}.pub" \
        -p "${_port}" "${_login}@${_host}" </dev/null
        {
            printf 'Host %s\n' "${_alias}"
            printf '\tHostName %s\n' "${_host}"
            [ "${_port}" != "22" ] && printf '\tPort %s\n' "${_port}"
            printf '\tUser %s\n' "${_login}"
            printf '\tIdentityFile ~/.ssh/%s\n' "${KEYFILENAME}"
            printf '\tIdentitiesOnly yes\n\n'
        } >> "${KEYCONFIG}"
        echo "Info: added ssh host '${_alias}' to ${KEYCONFIG}"
    done < "${_parsed_tmp}"
}

# Rotate existing SSH key pair across all hosts defined in ~/.ssh/<key_name>.conf
ssh_key_rotate() {
    KEYFILENAME=$1
    KEYPATH="${SSH_DIR}/${KEYFILENAME}"
    KEYCONFIG="${KEYPATH}.conf"
    #
    if [ ! -f "${KEYPATH}" ] || [ ! -f "${KEYPATH}.pub" ] || [ ! -f "${KEYCONFIG}" ]; then
        echo "Error: key pair '${KEYFILENAME}' or config '${KEYCONFIG}' not found." >&2
        echo "Available key files in ${SSH_DIR}:" >&2
        ls -1 "${SSH_DIR}"/*.pub 2>/dev/null | sed 's/\.pub$//' | xargs -n1 basename >&2 || echo " (none)" >&2
        exit 1
    fi
    #
    PUB_ALGO=$(awk '{print $1}' "${KEYPATH}.pub")
    case "${PUB_ALGO}" in
        ssh-ed25519)      KEYTYPE="ed25519" ;;
        ssh-rsa)          KEYTYPE="rsa" ;;
        ecdsa-sha2-*)     KEYTYPE="ecdsa" ;;
        sk-ssh-ed25519@*) KEYTYPE="ed25519-sk" ;;
        sk-ecdsa-sha2-*)  KEYTYPE="ecdsa-sk" ;;
        *)                KEYTYPE="ed25519" ;;
    esac
    #
    OLD_PUB_CORE=$(awk '{print $1 " " $2}' "${KEYPATH}.pub")
    KEY_COMMENT=$(awk '{print $3}' "${KEYPATH}.pub")
    [ -n "${KEY_COMMENT}" ] || KEY_COMMENT="${KEYFILENAME}"
    rm -f "${KAYPATH}_new" "${KAYPATH}_new.pub"
    ssh-keygen -t "${KEYTYPE}" -f "${KEYPATH}_new" -N "" -C "${KEY_COMMENT}" >/dev/null
    NEW_PUB=$(cat "${KEYPATH}_new.pub")
    #
    _parsed_tmp=$(mktemp "${SSH_DIR}/_tmp_rotate_hosts.XXXXXXXX")
    trap 'rm -f "${_parsed_tmp}"' EXIT
    #
    awk '
        function flush_target() {
            if (host != "" && user != "") {
                if (port == "") port = "22"
                if (alias == "") alias = host
                print user, host, port, alias
            }
            alias = ""; host = ""; port = ""; user = ""
        }
        /^[[:space:]]*Host[[:space:]]+/      { flush_target(); alias = $2 }
        /^[[:space:]]*HostName[[:space:]]+/  { host = $2 }
        /^[[:space:]]*Port[[:space:]]+/      { port = $2 }
        /^[[:space:]]*User[[:space:]]+/      { user = $2 }
        END { flush_target() }
    ' "${KEYCONFIG}" > "${_parsed_tmp}"
    #
    if [ ! -s "${_parsed_tmp}" ]; then
        echo "Error: no valid hosts found in ${KEYCONFIG}" >&2
        rm -f "${KEYPATH}_new" "${KEYPATH}_new.pub"
        exit 1
    fi
    # Deploy new public key
    while IFS=' ' read -r _login _host _port _alias; do
        echo "Info: deploying new key to ${_login}@${_host}:${_port} (${_alias})..."
        ssh -i "${KEYPATH}" -o IdentitiesOnly=yes -o BatchMode=yes -p "${_port}" "${_login}@${_host}" \
        "mkdir -p ~/.ssh && chmod 700 ~/.ssh && touch ~/.ssh/authorized_keys && grep -qxF '${NEW_PUB}' ~/.ssh/authorized_keys || printf '%s\n' '${NEW_PUB}' >> ~/.ssh/authorized_keys && chmod 600 ~/.ssh/authorized_keys" </dev/null
    done < "${_parsed_tmp}"
    # Verify login
    while IFS=' ' read -r _login _host _port _alias; do
        echo "Info: verifying new key access on ${_login}@${_host}:${_port} (${_alias})..."
        if ! ssh -i "${KEYPATH}_new" -o IdentitiesOnly=yes -o BatchMode=yes -p "${_port}" "${_login}@${_host}" "true" </dev/null; then
            echo "Error: failed to authenticate with new key on ${_login}@${_host}:${_port}. Aborting rotation (old key preserved)." >&2
            exit 1
        fi
    done < "${_parsed_tmp}"
    # Remove old public key
    while IFS=' ' read -r _login _host _port _alias; do
        echo "Info: removing old key from ${_login}@${_host}:${_port} (${_alias})..."
        ssh -i "${KEYPATH}_new" -o IdentitiesOnly=yes -o BatchMode=yes -p "${_port}" "${_login}@${_host}" \
        "grep -vF '${OLD_PUB_CORE}' ~/.ssh/authorized_keys > ~/.ssh/authorized_keys.tmp && mv ~/.ssh/authorized_keys.tmp ~/.ssh/authorized_keys && chmod 600 ~/.ssh/authorized_keys" </dev/null
    done < "${_parsed_tmp}"
    # Backup old key pair and promote _new
    TS=$(date +%y%m%d%H%M)
    OLD_BACKUP="${KEYPATH}_${TS}_old"
    mv -f "${KEYPATH}" "${OLD_BACKUP}"
    mv -f "${KEYPATH}.pub" "${OLD_BACKUP}.pub"
    chmod 600 "${OLD_BACKUP}"
    mv -f "${KEYPATH}_new" "${KEYPATH}"
    mv -f "${KEYPATH}_new.pub" "${KEYPATH}.pub"
    chmod 600 "${KEYPATH}"
    printf 'Info: key %s rotated successfully\nInfo: old key backed up to %s\n' "${KEYFILENAME}" "${OLD_BACKUP}"
}

case "${1:-}" in
    setup)
        setup_ssh_config
        ;;
    keygen)
        [ -n "${2:-}" ] || { echo "Error: key name required" >&2; exit 1; }
        ssh_key_generation "$2" "${3:-}"
        ;;
    copyto)
        [ -n "${2:-}" ] || { echo "Error: key file name in ${SSH_DIR} required" >&2; exit 1; }
        [ -n "${3:-}" ] || { echo "Error: at least one host required (user@host[:port[:alias]])" >&2; exit 1; }
        shift
        ssh_key_copyto "$@"
        ;;
    rotate)
        [ -n "${2:-}" ] || { echo "Error: key file name in ${SSH_DIR} required" >&2; exit 1; }
        ssh_key_rotate "$2"
        ;;
    help|-h|--help|"")
        help
        ;;
    *)
        echo "Error: unknown command '$1'" >&2
        help >&2
        exit 1
        ;;
esac
