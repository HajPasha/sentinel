#!/usr/bin/env bash
# Exercise the generated worker in a child shell. Replace administrative
# commands before invoking it, even when the suite runs as root.
set -euo pipefail
# shellcheck source=/dev/null
source <(sed '/^main "\$@"/d' dist/sentinel.sh)
root=$(mktemp -d)
trap 'rm -rf -- "$root"' EXIT
export root target=yes zone=UTC height=18 width=70 fail=no
export action=upgrade bundle=base selected=select

pick() {
    case "$1" in
        1*) echo "$action" ;;
        2*) echo "$bundle" ;;
        3*) echo "$selected" ;;
    esac
}
detect_system() { target=yes; zone=UTC; }
dpkg-query() {
    if [[ $3 == git && ! -f $root/git ]]; then return 1; fi
    echo installed
}
whiptail() { return 0; }
notice() { printf '%s\n' "$1"; }
apt-get() {
    printf '%s %s\n' "${DEBIAN_FRONTEND:-interactive}" "$*" >>"$root/actions"
    if [[ $* == *update && $fail == yes ]]; then return 1; fi
    if [[ $* == *'install git' && $fail != verify ]]; then touch "$root/git"; fi
    return 0
}
timedatectl() { echo UTC; }
dpkg-reconfigure() { echo "wizard $*" >>"$root/actions"; }
mock_backup() { echo "$root"; }
mock_copy() { echo "backup $*" >>"$root/actions"; }

admin_run() {
    [[ $1 == /usr/bin/flock && $6 == /run/sentinel.lock && $7 == /bin/bash && $8 == -c ]] || return 1
    local body=$9 mocks
    shift 9
    mocks=$(declare -f apt-get timedatectl dpkg-query dpkg-reconfigure mock_backup mock_copy)
    body=${body//mktemp -d/mock_backup -d}
    body=${body//cp -a/mock_copy -a}
    # Reuse the production lock options on a disposable lock path.
    /usr/bin/flock -n -o -E 75 "$root/lock" /bin/bash -c "$mocks"$'\n'"$body" "$@"
}
fail=yes
if classic_setup; then exit 1; fi
grep -q 'backup -a /etc/localtime' "$root/actions"
grep -q update "$root/actions"
if grep -Eq 'upgrade|wizard' "$root/actions"; then exit 1; fi
: > "$root/actions"
fail=no
classic_setup
grep -q 'upgrade' "$root/actions"
grep -q 'install git' "$root/actions"
grep -q 'wizard tzdata' "$root/actions"
rm "$root/git" "$root/actions"

# Compare the actual wizard preview and config preview byte for byte.
selected=keep
for action in keep refresh upgrade; do
    for bundle in skip base admin net all; do
        printf '[setup]\napt=%s\ntools=%s\ntimezone=keep\n' "$action" "$bundle" >"$root/plan"
        classic_setup preview >"$root/wizard"
        config_setup "$root/plan" preview >"$root/config"
        cmp "$root/wizard" "$root/config"
    done
done
[[ ! -e $root/actions ]]
export requested_apt=keep group=base requested_tz=keep
plan=
setup_plan batch
[[ $plan == *"APT: refresh"* && $plan == *"Install: git"* ]]
# Simulate drift after review and a lock already held by another operation.
touch "$root/git"
if setup_dispatch batch; then exit 1; fi
rm "$root/git"
exec 8>"$root/lock"
flock -n 8
if setup_dispatch batch; then exit 1; fi
exec 8>&-
[[ ! -e $root/actions ]]
fail=verify
if setup_dispatch batch; then exit 1; fi
fail=no
setup_dispatch batch
grep -q 'noninteractive .*--no-remove -y .*--force-confold .*install git' "$root/actions"
setup_plan batch
[[ $plan == 'No changes needed.' ]]
echo 'Wizard and INI parity, lock contention, plan drift, APT failure, verification and repeat setup passed'
