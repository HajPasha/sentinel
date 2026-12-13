choose_packages() {
    requested_apt=$(pick "1/3  Package maintenance" "APT actions" \
        keep "Keep current" refresh "Refresh indexes" upgrade "Refresh + upgrade") || return 1
    group=$(pick "2/3  Optional tools" "Install missing tools" \
        skip "Skip" base "curl git unzip CA" admin "htop tmux ncdu jq" \
        net "dig mtr ping" all "All three groups") || return 1
}

plan_packages() {
    local -a candidates=()
    if [[ $group == base || $group == all ]]; then candidates+=(ca-certificates curl git unzip); fi
    if [[ $group == admin || $group == all ]]; then candidates+=(htop tmux ncdu jq); fi
    if [[ $group == net || $group == all ]]; then candidates+=(dnsutils mtr-tiny iputils-ping); fi
    local pkg state rc
    if [[ $group == pick:* ]]; then
        [[ $group =~ ^pick:[a-z-]+(,[a-z-]+)*$ ]] || return 2
        IFS=, read -ra candidates <<<"${group#pick:}"
        for pkg in "${candidates[@]}"; do
            case $pkg in
                ca-certificates|curl|git|unzip|htop|tmux|ncdu|jq|dnsutils|mtr-tiny|iputils-ping) ;;
                *) return 2 ;;
            esac
        done
    fi
    for pkg in "${candidates[@]}"; do
        rc=0
        state=$(dpkg-query -W -f='${db:Status-Status}' "$pkg" 2>/dev/null) || rc=$?
        if (( rc > 1 )); then worker_say package >&2; return 1; fi
        if [[ $state != installed ]]; then packages+=("$pkg"); fi
    done
    if (( ${#packages[@]} )) && [[ $apt_mode == keep ]]; then apt_mode=refresh; fi
}

apply_packages() {
    local pkg
    local -a flags=(--no-remove)
    if [[ $operation == batch ]]; then
        export DEBIAN_FRONTEND=noninteractive
        flags+=(-y -o Dpkg::Options::=--force-confold)
    fi
    if [[ $apt_mode != keep ]]; then
        apt-get -o APT::Update::Error-Mode=any update || return 1
        completed+=" Indexes."
    fi
    if [[ $apt_mode == upgrade ]]; then
        apt-get "${flags[@]}" upgrade || return 1
        completed+=" Upgrade."
    fi
    if (( ${#packages[@]} )); then
        apt-get "${flags[@]}" --no-install-recommends install "${packages[@]}" || return 1
        for pkg in "${packages[@]}"; do
            [[ $(dpkg-query -W -f='${db:Status-Status}' "$pkg") == installed ]] || return 1
        done
        completed+=" Tools."
    fi
}

# Interactive prerequisites only. Prompts and sudo share the controlling terminal.
ensure_tool() {
    local tool=$1 package=$2
    command -v "$tool" >/dev/null && return 0
    case "$(os_field ID)" in
        debian|ubuntu) ;;
        *) worker_say missing "$tool" >&2; return 1 ;;
    esac
    if ! command -v apt-get >/dev/null || { (( EUID != 0 )) && ! command -v sudo >/dev/null; }; then
        worker_say install "$package" >&2
        return 1
    fi
    worker_say bootstrap "$tool" "$package"
    if ! admin_run apt-get update ||
        ! admin_run apt-get -y --no-remove --no-install-recommends install "$package" ||
        ! command -v "$tool" >/dev/null; then
        worker_say install_error "$package" >&2
        return 1
    fi
}
