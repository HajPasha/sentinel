# Only the kernel defaults below can be changed. Never replace a live qdisc.
network_report() {
    local key val tool PATH=$PATH:/usr/sbin:/sbin
    for key in net.ipv4.tcp_congestion_control net.ipv4.tcp_available_congestion_control net.core.default_qdisc; do
        val=$(sysctl -n "$key" 2>/dev/null) || val=unavailable
        printf '%s = %s\n' "$key" "$val"
    done
    for tool in ip tc; do
        if ! command -v "$tool" >/dev/null; then echo "$tool unavailable"; continue; fi
        if [[ $tool == ip ]]; then
            ip -br link show 2>/dev/null || echo 'Link information unavailable'
            ip -4 route show default 2>/dev/null || echo 'IPv4 routes unavailable'
            ip -6 route show default 2>/dev/null || echo 'IPv6 routes unavailable'
        else tc qdisc show 2>/dev/null || echo 'Queue information unavailable'; fi
    done
}

# Classify support without loading a module during inspection.
network_support() {
    local module symbol enabled config
    case "$1/$2" in
        tcp/bbr) module=tcp_bbr ;;
        tcp/cubic) module=tcp_cubic ;;
        queue/fq) module=sch_fq; symbol=NET_SCH_FQ ;;
        queue/fq_codel) module=sch_fq_codel; symbol=NET_SCH_FQ_CODEL ;;
        *) return 1 ;;
    esac
    if [[ $1 == tcp ]]; then
        enabled=$(sysctl -n net.ipv4.tcp_available_congestion_control 2>/dev/null) || return 1
        if [[ " $enabled " == *" $2 "* ]]; then echo ready; return 0; fi
    else
        config="/boot/config-$(uname -r)"
        if [[ -d /sys/module/$module ]] ||
            { [[ -r $config ]] && grep -Fxq "CONFIG_$symbol=y" "$config"; } ||
            { command -v tc >/dev/null && tc qdisc show 2>/dev/null | awk -v q="$2" '$2==q{ok=1} END{exit !ok}'; }; then
            echo ready; return 0
        fi
    fi
    command -v modprobe >/dev/null && modinfo "$module" >/dev/null 2>&1 || return 1
    printf '%s\n' "$module"
}

network_key() {
    case "$1" in
        tcp) echo net.ipv4.tcp_congestion_control ;;
        queue) echo net.core.default_qdisc ;;
        *) return 1 ;;
    esac
}

network_change() {
    local kind=$1 target_value=$2 previous=$3 approved=$4 key support path
    key=$(network_key "$kind") || return 1
    [[ $previous =~ ^[a-zA-Z0-9_]+$ && $previous != "$target_value" ]] || return 1
    [[ $(sysctl -n "$key") == "$previous" ]] || return 1
    support=$(network_support "$kind" "$target_value") || return 1
    [[ $support == "$approved" ]] || return 1
    path="/etc/sysctl.d/99-zz-sentinel-$kind.conf"
    managed_setting "$path"
    if [[ $support != ready ]]; then
        modprobe --use-blacklist "$support"
        [[ $(network_support "$kind" "$target_value") == ready ]] || return 1
    fi
    printf '# Managed by Sentinel\n%s = %s\n' "$key" "$target_value" > "$work/setting"
    printf '%s=%s\n' "$key" "$previous" > "$work/revert"
    recovery=kernel
    sysctl -w "$key=$target_value"
    [[ $(sysctl -n "$key") == "$target_value" ]] || return 1
    publish_config "$path" "$work/setting"
}

network_select() {
    local PATH=$PATH:/usr/sbin:/sbin
    local kind=$1 key current option support chosen impact plan
    local -a candidates choices=(keep 'Keep current')
    key=$(network_key "$kind") || return 1
    current=$(sysctl -n "$key" 2>/dev/null) || { notice "Unavailable on this kernel. Skipped."; return 0; }
    if [[ $kind == tcp ]]; then
        candidates=(bbr cubic)
        impact='Changes the default for new TCP connections.'
    else
        candidates=(fq fq_codel)
        impact='Changes the default for newly created queues. Existing interfaces may keep their current queues.'
    fi
    for option in "${candidates[@]}"; do
        [[ $option != "$current" ]] || continue
        if support=$(network_support "$kind" "$option"); then choices+=("$option" "$support"); fi
    done
    if (( ${#choices[@]} == 2 )); then
        notice "Current $kind default is $current. No supported alternatives detected."; return 0
    fi
    chosen=$(pick "Network" "Current $kind = $current" "${choices[@]}") || return 0
    [[ $chosen != keep ]] || return 0
    support=$(network_support "$kind" "$chosen") || return 1
    plan="$key"$'\n'"$current -> $chosen"$'\n'"$impact Save in /etc/sysctl.d/99-zz-sentinel-$kind.conf. Performance may decrease."
    if [[ $support != ready ]]; then
        plan+=$'\n'"Load $support first. Recovery leaves loaded modules in memory."
    fi
    confirm_change "$plan" || return 0
    apply_change network "$kind" "$chosen" "$current" "$support"
}

network_menu() {
    local action
    action=$(pick "Network" "Network tools" show "Local status" tcp "TCP / BBR" \
        queue "Default queue" test "Diagnostics") || return 0
    case $action in
        show) notice "$(network_report 2>&1)" ;;
        tcp|queue) network_select "$action" ;;
        test) diagnostic_menu ;;
    esac
}
