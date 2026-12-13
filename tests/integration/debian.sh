#!/usr/bin/env bash
# Inside an ephemeral Debian container. No host configuration or Docker socket.
set -euo pipefail
[[ -f /.dockerenv && $EUID == 0 ]]
export DEBIAN_FRONTEND=noninteractive
apt-get -o Acquire::Retries=2 update -qq
apt-get -o Acquire::Retries=2 install -y --no-install-recommends python3-pexpect whiptail tzdata procps >/dev/null
cd /repo
echo "Testing $(dpkg --print-architecture) Debian $(cat /etc/debian_version)"
runuser -u nobody -- bash -ec '
    (cd dist && sha256sum -c SHA256SUMS)
    bash dist/sentinel.sh --self-test
    bash dist/sentinel.sh --info | grep -Fx "Target OS and CPU: yes"
    bash dist/sentinel.sh --config config/example.ini --dry-run
    python3 tests/menu.py
    python3 tests/guide.py
    python3 tests/comparison.py
    python3 tests/config.py
    python3 tests/maintenance.py
    python3 tests/audit.py
'
