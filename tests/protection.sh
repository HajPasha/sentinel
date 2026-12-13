#!/usr/bin/env bash
# shellcheck disable=SC1091
set -euo pipefail
# shellcheck source=/dev/null
source <(python3 scripts/catalog.py)
source src/core/messages.sh
# shellcheck source=/dev/null
source src/core/protection.sh
source src/core/ssh-guard.sh
source src/modules/security.sh
source src/modules/firewall.sh
source src/modules/fail2ban.sh

reject() {
    if "$@"; then echo "Unexpected acceptance of $*" >&2; exit 1; fi
}
[[ $(network_source 2001:0db8::1) == 2001:db8::1 ]]
[[ $(network_source 192.0.2.0/24) == 192.0.2.0/24 ]]
for bad in '0.0.0.0/0' '::/0' '192.0.2.12/24' '999.11.0.1' 'foo' '--help' '127.0.0.1;exit'; do
    reject network_source "$bad"
done

port=2222
unit=sentinel-fw-test
export unit port
ufw() {
    case "$*" in
        'status numbered')
            printf '%s\n' '[ 1] 2222/tcp ALLOW IN Anywhere # sentinel-fw-a001' \
                '[ 2] 443/tcp ALLOW IN Anywhere # do-not-touch' \
                '[ 3] 8080/tcp ALLOW IN Anywhere # sentinel-fw-A123' ;;
        *) echo "Unexpected command: ufw $*" >&2; exit 2 ;;
    esac
}
reject fw_rule deny any tcp 2222
reject fw_rule allow any tcp 0
reject fw_rule allow 2001:db8::/129 udp 53
[[ -z $(fw_numbered_rule 2) ]]
[[ $(fw_numbered_rule 3) == *sentinel-fw-A123 ]]
export before=active
reject fw_apply delete any tcp 1 "$(fw_numbered_rule 1)"
reject fw_apply delete any tcp 3 "stale rule"

sshd() {
    if [[ $1 == -T ]]; then printf '%s\n' "$config"; fi
}
ssh_listening() { [[ $1 == 2222 ]]; }
config="port 2222"
[[ $(detected_ssh_port) == 2222 ]]
config="port 22"
reject detected_ssh_port
config=$'port 2222\nport 2200'
reject detected_ssh_port

sysctl() {
    case "$2" in
        kernel.kptr_restrict) echo 0 ;;
        net.ipv4.tcp_syncookies) echo 2 ;;
        *) return 1 ;;
    esac
}
[[ $(hardening_values) == $'kernel.kptr_restrict 0 2\nnet.ipv4.tcp_syncookies 2 2' ]]
jail_config 2222 5 600 3600 keep | grep -Fx 'port = 2222'
echo "Protection input, SSH listener, rule safety and kernel checks passed"
