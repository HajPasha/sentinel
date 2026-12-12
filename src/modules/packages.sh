choose_packages() {
    local group
    apt_mode=$(pick "1/3  Package maintenance" "APT actions" \
        keep "Keep current" refresh "Refresh indexes" upgrade "Refresh + upgrade") || return 1
    group=$(pick "2/3  Optional tools" "Install missing tools" \
        skip "Skip" base "curl git unzip CA" admin "htop tmux ncdu jq" \
        net "dig mtr ping" all "All three groups") || return 1
    local -a candidates=()
    if [[ $group == base || $group == all ]]; then candidates+=(ca-certificates curl git unzip); fi
    if [[ $group == admin || $group == all ]]; then candidates+=(htop tmux ncdu jq); fi
    if [[ $group == net || $group == all ]]; then candidates+=(dnsutils mtr-tiny iputils-ping); fi
    local pkg
    for pkg in "${candidates[@]}"; do
        if [[ $(dpkg-query -W -f='${db:Status-Status}' "$pkg" 2>/dev/null) != installed ]]; then
            packages+=("$pkg")
        fi
    done
    if (( ${#packages[@]} )) && [[ $apt_mode == keep ]]; then apt_mode=refresh; fi
}

apply_packages() {
    if [[ $apt_mode != keep ]]; then
        admin_run apt-get -o APT::Update::Error-Mode=any update || return 1
        completed+=" Indexes."
    fi
    if [[ $apt_mode == upgrade ]]; then
        admin_run apt-get --no-remove upgrade || return 1
        completed+=" Upgrade."
    fi
    if (( ${#packages[@]} )); then
        admin_run apt-get --no-remove --no-install-recommends install "${packages[@]}" || return 1
        completed+=" Tools."
    fi
}

# Interactive prerequisites only. Prompts and sudo share the controlling terminal.
ensure_tool() {
    local tool=$1 package=$2
    command -v "$tool" >/dev/null && return 0
    case "$(os_field ID)" in
        debian|ubuntu) ;;
        *) echo "Missing $tool. Automatic installation requires Debian or Ubuntu." >&2; return 1 ;;
    esac
    if ! command -v apt-get >/dev/null || { (( EUID != 0 )) && ! command -v sudo >/dev/null; }; then
        echo "Cannot install $package. Check APT and run as root or with sudo available." >&2
        return 1
    fi
    printf 'Sentinel needs %s. Refreshing APT and installing %s with dependencies...\n' "$tool" "$package"
    if ! admin_run apt-get update ||
        ! admin_run apt-get -y --no-remove --no-install-recommends install "$package" ||
        ! command -v "$tool" >/dev/null; then
        echo "Could not install $package. Check APT and permissions. --info works without it." >&2
        return 1
    fi
}
