#!/usr/bin/env bash
# Runs strictly inside the offline two-boot QEMU fixture.
set -Eeuo pipefail
[[ $EUID == 0 && $(cat /sys/class/dmi/id/product_name) == SentinelDisposable ]]
[[ $(cat /var/lib/cloud/data/instance-id) == sentinel-guest ]]
# Keep test output separate from the login console and cloud-init messages.
exec >/dev/ttyS1 2>&1
phase=initialization
finish_guest() {
    local rc=$?
    trap - EXIT
    if (( rc != 0 )); then
        echo "GUEST-FAIL $phase status $rc"
        systemctl --no-block poweroff
    fi
}
trap finish_guest EXIT
trap 'echo "GUEST-ERROR $phase line $LINENO"' ERR
trap 'exit 129' HUP
trap 'exit 143' TERM
export LC_ALL=C
app=/root/sentinel.sh
# shellcheck source=/dev/null
source <(sed '/^main "\$@"/d' "$app")
run_task() {
    local task=$1
    shift
    /bin/bash -c "$(change_script "$task")"$'\n''change_start "$@"' test "$task" "$@"
}
check_swap() {
    [[ $(stat -c '%u:%a:%s' "$1") == "0:600:$2" ]]
    awk -v file="$1" '$1==file && $2=="file" {active=1} END{exit !active}' /proc/swaps
    grep -Fxq "$(swap_line "$1")" /etc/fstab
}
boot=$(cat /proc/sys/kernel/random/boot_id)
if [[ ! -e /root/first-boot ]]; then
    bash "$app" --version
    bash "$app" --self-test
    awk '/MemTotal/ {print "Guest RAM (KiB)",$2; exit !($2>1600000 && $2<=2097152)}' /proc/meminfo
    grep '^PRETTY_NAME=' /etc/os-release
    [[ $(managed_swap) == none ]]
    cp /etc/fstab /root/original-fstab
    awk 'NR>1{print $1}' /proc/swaps | sort > /root/original-swap
    sysctl -n vm.swappiness > /root/original-value
    phase=create
    run_task swap none 2048
    check_swap /sentinel.swap 2147483648
    run_task tuning 20
    [[ $(sysctl -n vm.swappiness) == 20 ]]
    echo "$boot" >/root/first-boot
    echo "GUEST-CREATED 2048 MiB active, 0600, swappiness 20"
    sync
    systemctl --no-block reboot
else
    phase=persistence
    [[ $(</root/first-boot) != "$boot" ]]
    check_swap /sentinel.swap 2147483648
    [[ $(sysctl -n vm.swappiness) == 20 ]]
    echo "GUEST-PERSISTED swap and swappiness after reboot"
    phase=resize
    run_task swap /sentinel.swap 512
    check_swap /sentinel-alt.swap 536870912
    [[ ! -e /sentinel.swap ]]
    echo "GUEST-RESIZED verified 512 MiB"
    phase=remove
    run_task swap /sentinel-alt.swap remove
    [[ ! -e /sentinel-alt.swap ]]
    cmp /root/original-fstab /etc/fstab
    awk 'NR>1{print $1}' /proc/swaps | sort | cmp /root/original-swap -
    echo "GUEST-REMOVED verified original fstab and swap list"
    phase=history
    rows=$(history_rows candidates)
    read -r backup state <<< "$rows"
    [[ $state == verified && $backup == *-tuning.* ]]
    phase=plan
    plan=$(restore_plan "$backup")
    phase=restore
    run_task restore "$backup" "$plan"
    [[ $(sysctl -n vm.swappiness) == "$(< /root/original-value)" ]]
    [[ ! -e /etc/sysctl.d/99-zz-sentinel-swap.conf ]]
    echo "GUEST-PASS resize, removal, fstab and swappiness restored"
    systemctl --no-block poweroff
fi
