#!/usr/bin/env bash
# Disposable GitHub-hosted Ubuntu runner only. Never invoke against a VPS.
set -euo pipefail
[[ ${GITHUB_ACTIONS:-} == true && ${RUNNER_ENVIRONMENT:-} == github-hosted && $EUID != 0 ]]
echo "Testing $(dpkg --print-architecture) $(grep ^PRETTY_NAME= /etc/os-release)"
before=$(timedatectl show -p Timezone --value)
[[ -n $before && $before != Asia/Tehran ]]
work=$(mktemp -d)
cleanup() {
    sudo timedatectl set-timezone "$before"
    rm -rf -- "$work"
}
trap cleanup EXIT
cat > "$work/setup.ini" <<'INI'
[setup]
apt = keep
tools = admin
timezone = Asia/Tehran
INI
chmod 600 "$work/setup.ini"
snapshot() {
    readlink /etc/localtime
    sha256sum /var/lib/dpkg/status
    sudo find /var/backups -maxdepth 1 -name 'sentinel-time.*' | sort
}
snapshot > "$work/before"
(cd dist && sha256sum -c SHA256SUMS)
bash dist/sentinel.sh --config "$work/setup.ini" --export-profile "$work/portable.ini"
cmp config/admin-v1.ini "$work/portable.ini"
[[ $(stat -c %a "$work/portable.ini") == 600 ]]
bash dist/sentinel.sh --self-test </dev/null
bash dist/sentinel.sh --dry-run --config "$work/setup.ini" </dev/null | tee "$work/review"
grep -Fq 'Asia/Tehran' "$work/review"
snapshot > "$work/after"
cmp "$work/before" "$work/after"
sudo bash dist/sentinel.sh --unattended --config "$work/portable.ini" </dev/null | tee "$work/applied"
[[ $(timedatectl show -p Timezone --value) == Asia/Tehran ]]
for pkg in htop tmux ncdu jq; do
    [[ $(dpkg-query -W -f='${db:Status-Status}' "$pkg") == installed ]]
done
backup=$(sed -n 's/^Timezone backup: //p' "$work/applied")
[[ $backup == /var/backups/sentinel-time.* ]]
sudo test -e "$backup/localtime"
snapshot > "$work/done"
sudo bash dist/sentinel.sh --config config/admin-v1.ini --unattended </dev/null | tee "$work/repeat"
grep -Fx 'No changes needed.' "$work/repeat"
snapshot > "$work/repeated"
cmp "$work/done" "$work/repeated"
echo 'Verified dry run, admin tools, timezone backup and idempotent second run.'
