#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=/dev/null
source src/modules/packages.sh
# shellcheck source=/dev/null
source src/modules/timezone.sh
# shellcheck source=/dev/null
source src/modules/system.sh

export target=yes
export zone=UTC
export height=18
export width=70
actions=()
pick() {
    case "$1" in
        1*) echo upgrade ;;
        2*) echo base ;;
        3*) echo select ;;
    esac
}
dpkg-query() { if [[ $3 == git ]]; then echo absent; else echo installed; fi; }
timedatectl() { echo UTC; }
whiptail() { return 0; }
notice() { echo "$1"; }
admin_run() {
    actions+=("$*")
    if [[ $1 == mktemp ]]; then echo /mock; fi
    if [[ $* == *update && $fail == yes ]]; then return 1; fi
    return 0
}
fail=yes
if guided_setup; then exit 1; fi
[[ ${actions[*]} == *update && ${actions[*]} != *upgrade* ]]
actions=()
fail=no
guided_setup
[[ ${actions[*]} == *"cp -a /etc/localtime /mock/"*update*upgrade*"install git dpkg-reconfigure tzdata" ]]
echo 'Mocked actions passed'
