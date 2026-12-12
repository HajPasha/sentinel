# Parse selected fields without evaluating shell expressions.
os_field() {
    awk -v key="$1" 'index($0,key "=")==1 {
        sub(/^[^=]*=/,""); gsub(/^"|"$/, ""); print; exit
    }' /etc/os-release 2>/dev/null
}

unit_state() {
    local state
    state=$(systemctl is-active "$1" 2>/dev/null) || :
    printf '%s' "${state:-unknown}"
}

detect_system() {
    local id release
    host=$(uname -n)
    kernel=$(uname -r)
    arch=$(uname -m)
    cpus=$(nproc 2>/dev/null || echo unknown)
    os=$(os_field PRETTY_NAME || :)
    os=${os:-unknown}
    id=$(os_field ID || :)
    release=$(os_field VERSION_ID || :)
    target=no
    case "$id:$release:$arch" in
        ubuntu:22.04:*|ubuntu:24.04:*|ubuntu:26.04:*|debian:12:*|debian:13:*)
            case "$arch" in x86_64|aarch64) target=yes ;; esac ;;
    esac
    virt=$(systemd-detect-virt 2>/dev/null || :)
    virt=${virt:-unknown}
    zone=$(readlink /etc/localtime 2>/dev/null || :)
    case "$zone" in
        */zoneinfo/*) zone=${zone##*/zoneinfo/} ;;
        *) zone=$(date +%Z) ;;
    esac
    read -r ram available swap swap_free active < <(
        awk '/^MemTotal:/ {m=$2} /^MemAvailable:/ {a=$2}
             /^SwapTotal:/ {s=$2} /^SwapFree:/ {f=$2}
             END {printf "%d %d %d %d %s\n",m/1024,a/1024,s/1024,f/1024,s?"yes":"no"}' /proc/meminfo
    ) || { ram='?'; available='?'; swap='?'; swap_free='?'; active=unknown; }
    read -r fs disk free_disk < <(
        LC_ALL=C df -BM --output=fstype,size,avail / | awk 'NR==2 {gsub(/M$/,"",$2); gsub(/M$/,"",$3); print}'
    ) || { fs=unknown; disk='?'; free_disk='?'; }
    reboot=absent
    if [[ -e /run/reboot-required ]]; then reboot=present; fi
    dialog_status=missing
    if command -v whiptail >/dev/null; then dialog_status=found; fi
    ssh_state=$(unit_state ssh.service)
    socket_state=$(unit_state ssh.socket)
    ufw_status=unknown
    if command -v dpkg-query >/dev/null; then
        ufw_status=$(dpkg-query -W -f='${db:Status-Status}' ufw 2>/dev/null || echo absent)
    fi
    docker_status=missing
    if command -v docker >/dev/null; then docker_status=found; fi
}
