#!/usr/bin/env bash
# Disposable GitHub runner. The daemon, firewall, backups and client stay in
# a private mount and loopback-only network namespace, including the timer.
set -euo pipefail
export LC_ALL=C
[[ $EUID == 0 && $1 == github-hosted && $2 =~ ^[a-z][a-z0-9_-]*$ && $2 != root ]]
operator=$2
for ns in mnt net; do
    [[ $(readlink "/proc/self/ns/$ns") != "$(readlink "/proc/1/ns/$ns")" ]] || exit 1
done
[[ $(ip -o link show | wc -l) == 1 ]]
ip link set lo up
tmp=$(mktemp -d)
chmod 711 "$tmp"
cleanup() {
    if [[ -f $tmp/daemon.pid ]]; then kill "$(<"$tmp/daemon.pid")" || :; fi
    rm -rf -- "$tmp"
}
trap cleanup EXIT
for path in /etc/ufw /etc/default /etc/ssh /var/backups; do
    cp -a "$path" "$tmp/${path##*/}"
    mount --bind "$tmp/${path##*/}" "$path"
done
for key in client host; do ssh-keygen -q -t ed25519 -N '' -f "$tmp/$key"; done
chmod 644 "$tmp/client.pub"
printf '[127.0.0.1]:2222 %s\n' "$(<"$tmp/host.pub")" > "$tmp/known"
cat >/etc/ssh/sshd_config <<CONFIG
Port 2222
ListenAddress 127.0.0.1
HostKey $tmp/host
AuthorizedKeysFile $tmp/client.pub
AllowUsers $operator
StrictModes no
PasswordAuthentication no
KbdInteractiveAuthentication no
UsePAM yes
PidFile $tmp/daemon.pid
CONFIG
/usr/sbin/sshd -t
/usr/sbin/sshd -f /etc/ssh/sshd_config
login_trial() {
    timeout 15 ssh -F /dev/null -p 2222 -i "$tmp/client" -o BatchMode=yes -o IdentitiesOnly=yes \
        -o StrictHostKeyChecking=yes -o UserKnownHostsFile="$tmp/known" "$operator@127.0.0.1" "$@"
}
# shellcheck source=/dev/null
source <(sed '/^main "\$@"/d' dist/sentinel.sh)
[[ $(detected_ssh_port) == 2222 && $(fw_state) == inactive ]]
login_trial 'sudo -n true'
fixture_pid=$$
# Only shorten the timer and re-enter the two test namespaces. Fail closed if
# the fixture disappeared. The service never calls UFW in the host namespace.
systemd-run() {
    # fw_prepare supplies both variables. The service shell evaluates its own namespace checks.
    # shellcheck disable=SC2154,SC2016
    command systemd-run --expand-environment=no --quiet --unit="$unit" --on-active=20s --timer-property=AccuracySec=1s \
        /usr/bin/nsenter --target "$fixture_pid" --mount --net /bin/bash -ec '
            for ns in net mnt; do
                [[ $(readlink "/proc/self/ns/$ns") != "$(readlink "/proc/1/ns/$ns")" ]]
            done
            [[ -f $1/manifest && $(ip -o link show | wc -l) == 1 ]]
            exec /bin/bash "$1/rollback"
        ' fixture "$work"
}
admin_run() {
    local code=$3
    shift 4
    /bin/bash -c "fixture_pid=$fixture_pid"$'\n'"$(declare -f systemd-run)"$'\n'"$code" fixture "$@"
}
# Exercise persisted Persian confirmations and rollback in the second fixture.
# shellcheck disable=SC2034
language=fa
pending=/var/backups/sentinel/firewall-pending
fw_start 2222 enable any tcp 2222 ''
original=$(readlink "$pending")
grep -Fxq "language=fa" "$pending/confirm"
grep -Fxq "language=fa" "$pending/rollback"
[[ $(fw_state) == active ]]
if /bin/bash "$pending/confirm"; then exit 1; fi
[[ -L $pending ]]
sleep 0.2
login_trial 'sudo -n /bin/bash /var/backups/sentinel/firewall-pending/confirm'
[[ $(<"$original/status") == confirmed && ! -L $pending ]]
fw_start 2222 allow 192.0.2.0/24 tcp 8080 ''
trial=$(readlink "$pending")
ufw status | grep -F '8080'
for _ in {1..70}; do
    [[ -L $pending ]] || break
    sleep 0.5
done
[[ ! -L $pending && $(<"$trial/status") == restored ]]
if ufw status | grep -F '8080'; then exit 1; fi
login_trial true
echo 'Verified a real fresh SSH login, UFW confirmation, timed rule recovery and reconnection on loopback.'
