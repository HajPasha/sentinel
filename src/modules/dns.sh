valid_ip() {
    local octet
    [[ $1 =~ ^([0-9]{1,3}\.){3}[0-9]{1,3}$ ]] || return 1
    for octet in ${1//./ }; do
        [[ $octet == 0 || $octet != 0* ]] && (( 10#$octet < 256 )) || return 1
    done
}

resolved_stub() {
    [[ $(readlink -f /etc/resolv.conf) == /run/systemd/resolve/stub-resolv.conf ]] &&
        systemctl is-active --quiet systemd-resolved
}

resolver_change() {
    local path=/etc/systemd/resolved.conf.d/90-sentinel.conf value
    resolved_stub || return 1
    if [[ -e $path ]] && ! grep -Fxq '# Managed by Sentinel' "$path"; then return 1; fi
    (umask 022; mkdir -p /etc/systemd/resolved.conf.d)
    save_config "$path"
    recovery=resolver
    if [[ $1 == reset ]]; then
        rm -f -- "$path"
    else
        for value in "$@"; do valid_ip "$value" || return 1; done
        printf '# Managed by Sentinel\n[Resolve]\nDNS=\nDNS=%s\nDomains=~.\n' "$*" > "$work/dns"
        publish_config "$path" "$work/dns"
    fi
    systemctl restart systemd-resolved
    if [[ $1 != reset ]]; then
        for value in "$@"; do
            resolvectl dns | awk -v ip="$value" '/^Global:/ {for(i=2;i<=NF;i++) if($i==ip) ok=1} END{exit !ok}'
        done
    fi
    timeout 10 resolvectl query --type=A example.org >/dev/null
}

dns_probe() {
    local server=$1 sample ms count=0 sum=0 i
    for i in 1 2 3; do
        sample=$(dig -r "@$server" example.org A +tries=1 +time=2 +noall +answer +stats 2>/dev/null) || continue
        grep -Eq '^example\.org\..*[[:space:]]A[[:space:]]+[0-9.]+' <<<"$sample" || continue
        ms=$(awk '/^;; Query time:/ {print $4}' <<<"$sample")
        if [[ $ms =~ ^[0-9]+$ ]]; then ((sum+=ms)) || :; ((count+=1)); fi
    done
    (( count )) || return 1
    printf '%s/3, %s ms' "$count" "$((sum/count))"
}

dns_menu() {
    local action answer ip result report='' choice
    local -a servers=() options=(keep "No changes")
    action=$(pick "DNS" "Resolver options" show "Current DNS" test "Test providers" \
        custom "Custom IPv4" reset "Reset Sentinel") || return 0
    case $action in
        show)
            if resolved_stub; then notice "$(resolvectl dns)"; else notice "$(cat /etc/resolv.conf)"; fi
            return ;;
        reset)
            [[ -f /etc/systemd/resolved.conf.d/90-sentinel.conf ]] || { notice "No Sentinel DNS override."; return 0; }
            confirm_change "Remove the Sentinel override, restart resolved and query example.org?" || return 0
            apply_change resolver reset; return ;;
        test) servers=(1.1.1.1 8.8.8.8 9.9.9.9) ;;
        custom)
            answer=$(ui_dialog --inputbox "One IPv4 DNS server" "$height" "$width" 3>&1 1>&2 2>&3) || return 0
            valid_ip "$answer" || { notice "Invalid IPv4 address."; return 1; }
            servers=("$answer") ;;
        *) return 1 ;;
    esac
    ui_dialog --defaultno --yesno "Query example.org 3 times per server: ${servers[*]}? Install dnsutils if missing." \
        "$height" "$width" || return 0
    ensure_tool dig dnsutils || return 1
    for ip in "${servers[@]}"; do
        printf 'Testing DNS %s...\n' "$ip"
        if result=$(dns_probe "$ip"); then
            options+=("$ip" "$result")
        else result='unavailable'; fi
        report+="$ip  $result"$'\n'
    done
    notice "$report"
    if ! resolved_stub; then
        notice "Testing only. Configuration requires the active systemd-resolved stub."; return 0
    fi
    (( ${#options[@]} > 2 )) || return 0
    choice=$(pick "DNS results" "Global resolver" "${options[@]}") || return 0
    [[ $choice != keep ]] || return 0
    confirm_change "Prefer $choice globally (~.). Restarts resolved. This can affect VPN/private DNS. Keep your current settings if you rely on split DNS." || return 0
    apply_change resolver "$choice"
}
