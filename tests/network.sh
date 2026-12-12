#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=/dev/null
source src/modules/diagnostics.sh
# shellcheck source=/dev/null
source src/modules/network.sh
# shellcheck source=/dev/null
source src/locales/fa.sh
preview=$(persian_preview)
[[ $preview == *"مشخصات سرور"* && $preview == *"تنظیمات و عیب‌یابی شبکه"* ]]

sysctl() {
    case $2 in
        net.ipv4.tcp_available_congestion_control) echo 'reno cubic' ;;
        net.ipv4.tcp_congestion_control) echo cubic ;;
        *) return 1 ;;
    esac
}
modinfo() { return 1; }
ip() { return 1; }
tc() { return 1; }
notice() { echo "$1"; }
[[ $(network_support tcp cubic) == ready ]]
if network_support tcp bbr || network_support tcp unknown; then exit 1; fi
[[ $(network_select tcp) == *"No supported alternatives"* ]]
[[ $(network_select queue) == *"Skipped"* ]]
[[ $(network_report) == *"IPv4 routes unavailable"* ]]
for probe in ram disk cpu dns download ping; do [[ -n $(diagnostic_plan "$probe") ]]; done
if diagnostic_plan invalid; then exit 1; fi
[[ $(diagnostic_run cpu) == *'64 MiB in'* ]]
[[ $(diagnostic_run ram) == *'128 MiB in'* ]]
# Replace remote endpoints and timers with strict offline fixtures.
timeout() {
    [[ $1 == -k && $2 == 1 && $3 == 10 ]] || return 1
    shift 3
    if [[ $1 == ping ]]; then
        [[ $* == 'ping -n -c 4 -w 8 -W 2 1.1.1.1' ]]
        return
    fi
    {
        cat <<'PY'
import os, http.client, socket, shutil
class Fake:
    def __init__(self, hostname, timeout):
        assert hostname == "speed.cloudflare.com" and timeout == 6
    def request(self, method, path):
        assert (method,path) == ("GET","/__down?bytes=1048576")
    def close(self): pass
    def getresponse(self): return self
    status = 200
    def getheader(self, name, default): return default
    def read(self, n):
        assert n == 1048576
        return b"x" * (n if not os.environ.get("SHORT") else n-1)
http.client.HTTPSConnection = Fake
def lookup(host, port, type):
    assert host == "example.org." and port == 443
    return ["ok"]
socket.getaddrinfo = lookup
shutil.disk_usage = lambda path: type("Usage", (), {"free": 1024})
PY
        cat
    } | "$@"
}
diagnostic_run ping
[[ $(diagnostic_run dns) == *'lookup'* ]]
[[ $(diagnostic_run download) == *'1 MiB in'* ]]
if SHORT=1 diagnostic_run download 2>/dev/null; then exit 1; fi
if diagnostic_run disk 2>/dev/null; then exit 1; fi
echo 'Unsupported settings, test limits, short response and low disk checks passed'
