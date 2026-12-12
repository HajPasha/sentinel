#!/usr/bin/env bash
# GitHub-hosted disposable Ubuntu VM only. Do not run against the host namespace.
set -euo pipefail
export LC_ALL=C
[[ $EUID == 0 && $1 == github-hosted ]]
for ns in mnt net; do
    [[ $(readlink "/proc/self/ns/$ns") != "$(readlink "/proc/1/ns/$ns")" ]] || exit 1
done
# Only loopback may be present. Keep the runner's APT, firewall and jail files untouched.
[[ $(ls /sys/class/net 2>/dev/null) != "" ]]
[[ $(ip -o link show | wc -l) == 1 ]]
ip link set lo up
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
for path in /etc/ufw /etc/default /etc/fail2ban /etc/apt/apt.conf.d /etc/sysctl.d /var/backups; do
    cp -a "$path" "$tmp/${path##*/}"
    mount --bind "$tmp/${path##*/}" "$path"
done
# shellcheck source=/dev/null
source <(sed '/^main "\$@"/d' dist/sentinel.sh)
# Only change the per-network-namespace TCP default. Leave host-wide queues alone.
network_report
netkey=net.ipv4.tcp_congestion_control
if [[ $(network_support tcp cubic) == ready ]]; then
    sysctl -w "$netkey=reno"
    bash -c "$(change_script network)"$'\n''change_start network tcp cubic reno ready'
    [[ $(sysctl -n "$netkey") == cubic ]]
    grep -Fx "$netkey = cubic" /etc/sysctl.d/99-zz-sentinel-tcp.conf
    candidates=$(history_rows candidates)
    read -r backup state <<< "$candidates"
    [[ $state == verified ]]
    reviewed=$(restore_plan "$backup")
    bash -c "$(change_script restore)"$'\n''change_start restore "$@"' test "$backup" "$reviewed"
    [[ $(sysctl -n "$netkey") == reno && ! -e /etc/sysctl.d/99-zz-sentinel-tcp.conf ]]
    echo "TCP default changed, verified and restored in a private namespace."
else
    echo "CUBIC unavailable. Skipped live TCP change."
fi
systemctl() { return 0; }
systemd-run() { return 0; }
ssh_listening() { return 0; }
detected_ssh_port() { echo 2222; }
# The separate loopback job checks the real timer, new session and sudo.
guard() {
    local helper=/var/backups/sentinel/firewall-pending/$1
    [[ -s $helper ]]
    sed '/^fw_resume [a-z]/i fresh_ssh_login() { :; }\nsystemctl() { :; }' "$helper" | bash
}
# Run the exported function bundle, keeping scheduling inside this fixture.
admin_run() {
    local code=$3
    shift 4
    /bin/bash -c "$(declare -f systemctl systemd-run)"$'\n'"$code" fixture "$@"
}
test_fw() {
    fw_start 2222 "$@"
    ufw status numbered
}
[[ $(fw_state) == inactive ]]
ufw allow 443/tcp comment before-sentinel
test_fw enable any tcp 2222 ''
if (lock_access); then echo "Overlapping trial was accepted"; exit 1; fi
guard rollback
[[ $(fw_state) == inactive ]]
ufw show added | grep -F before-sentinel
test_fw enable any tcp 2222 ''
guard confirm
test_fw allow 192.0.2.0/24 tcp 8080 ''
guard rollback
[[ $(fw_state) == active ]]
if ufw status | grep -F '8080'; then exit 1; fi
test_fw deny 2001:db8::/32 udp 5353 ''
guard confirm
row=$(fw_numbered_rule 1)
if [[ $row != *5353* ]]; then
    n=$(ufw status numbered | awk '/5353/ {gsub(/[^0-9]/,"",$2); print $2; exit}')
else n=1; fi
row=$(fw_numbered_rule "$n")
[[ $row == *5353* ]]
test_fw delete any tcp "$n" "$row"
guard confirm
if ufw status | grep -F '5353'; then exit 1; fi
ufw status | grep -F before-sentinel
ufw status | grep -F '2222/tcp'

# Private socket, PID, log and database. Do not talk to the runner's service.
cat > /etc/fail2ban/fail2ban.local <<EOF
[Definition]
logtarget = $tmp/jail.log
dbfile = None
EOF
cat > /etc/fail2ban/jail.d/00-journal.local <<EOF
[sshd]
enabled = true
backend = systemd
EOF
fail2ban-client() {
    command fail2ban-client -s "$tmp/f2b.sock" -p "$tmp/f2b.pid" "$@"
}
fail2ban-client start
trap 'fail2ban-client stop || :; rm -rf -- "$tmp"' EXIT
(change_start jail 2222 5 600 3600 192.0.2.1)
echo -e '[sshd]\nignoreip = 127.0.0.1/8 ::1 203.0.113.1' > /etc/fail2ban/jail.d/01-test.local
(change_start jail 2222 5 600 3600 2001:db8::1)
rules=$(fail2ban-client get sshd ignoreip)
for ip in 192.0.2.1 203.0.113.1 2001:db8::1; do
    grep -F "$ip" <<<"$rules"
done
(change_start updates)
echo "Isolated UFW changes and recovery, Fail2Ban and APT configuration checks passed."
