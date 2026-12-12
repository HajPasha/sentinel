# Common checks run again as root immediately before applying an access change.
network_source() {
    [[ $1 =~ ^[0-9A-Fa-f:.]+(/[0-9]+)?$ ]] || return 1
    /usr/bin/python3 -I -c '
import ipaddress, sys
try:
    raw = sys.argv[1]
    src = ipaddress.ip_network(raw, strict=True)
    if src.prefixlen == 0 or src.is_multicast or src.is_unspecified:
        sys.exit(1)
    print(src.network_address if src.num_addresses == 1 else src)
except ValueError:
    sys.exit(1)
' "$1"
}

detected_ssh_port() {
    local actual
    sshd -t || return 1
    actual=$(sshd -T | awk '$1=="port"{print $2}' | sort -u) || return 1
    valid_ssh_port "$actual" && ssh_listening "$actual" || return 1
    printf '%s\n' "$actual"
}

lock_access() {
    exec 8>/run/sentinel-ssh.lock
    flock -n 8 || { echo "An access change is in progress." >&2; return 1; }
    if [[ -L /var/backups/sentinel/ssh-pending || -L /var/backups/sentinel/firewall-pending ]]; then
        echo "Finish or restore the pending access trial first." >&2
        return 1
    fi
}

managed_setting() {
    if [[ -e $1 ]] && ! grep -Fxq '# Managed by Sentinel' "$1"; then
        echo "Refusing to overwrite an unmanaged file: $1" >&2
        return 1
    fi
    save_config "$1"
}

# Independent of the invoking user's PATH (often missing /usr/sbin).
security_admin() {
    local code
    code=$(declare -f detected_ssh_port ssh_listening valid_ssh_port security_report \
        docker_report update_origins hardening_values) || return 1
    # The privileged shell expands its own positional arguments.
    # shellcheck disable=SC2016
    admin_run /bin/bash -c "$code"$'\n''set -uo pipefail
export PATH=/usr/sbin:/usr/bin:/sbin:/bin LC_ALL=C
case $1 in
    port) detected_ssh_port ;;
    report) security_report ;;
    ufw) ufw status verbose && ufw show added ;;
    docker) docker_report ;;
    rules) ufw status numbered ;;
    updates) update_origins ;;
    kernel) hardening_values ;;
esac' sentinel "$1"
}

require_packages() {
    local item
    local -a missing_pkgs=()
    for item in "$@"; do
        if [[ $(dpkg-query -W -f='${db:Status-Status}' "$item" 2>/dev/null) != installed ]]; then
            missing_pkgs+=("$item")
        fi
    done
    (( ${#missing_pkgs[@]} )) || return 0
    confirm_change "Refresh APT and install ${missing_pkgs[*]}? Package installation may start services and is outside configuration rollback." || return 1
    admin_run apt-get update && admin_run apt-get -y --no-install-recommends --no-remove install "${missing_pkgs[@]}"
}

input_number() {
    local result
    result=$(ui_dialog --inputbox "$1 ($3-$4)" "$height" "$width" "$2" 3>&1 1>&2 2>&3) || return 1
    if [[ ! $result =~ ^[1-9][0-9]{0,7}$ ]] || (( result < $3 || result > $4 )); then
        notice "Enter a whole number from $3 to $4." >&2; return 1
    fi
    printf '%s' "$result"
}

ask_source() {
    local result
    result=$(ui_dialog --inputbox "IPv4/IPv6 address or CIDR" "$height" "$width" "" 3>&1 1>&2 2>&3) || return 1
    network_source "$result" || { notice "Invalid address. Use a single host or a network boundary, without /0." >&2; return 1; }
}
