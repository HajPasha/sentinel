jail_config() {
    local trusted=$5
    printf '%s\n' '# Managed by Sentinel' '[sshd]' 'enabled = true' 'backend = systemd'
    printf 'port = %s\nmaxretry = %s\nfindtime = %s\nbantime = %s\n' "$1" "$2" "$3" "$4"
    if [[ $trusted != keep ]]; then
        [[ $(network_source "$trusted") == "$trusted" ]] || return 1
    fi
}

jail_change() {
    local path=/etc/fail2ban/jail.d/99-sentinel.local trusted=$5 inherited='' value
    lock_access
    [[ $(detected_ssh_port) == "$1" ]] || return 1
    for value in "$2" "$3" "$4"; do [[ $value =~ ^[1-9][0-9]{0,7}$ ]] || return 1; done
    (( $2 >= 3 && $2 <= 50 && $3 >= 60 && $3 <= 86400 && $4 >= 60 && $4 <= 604800 )) || return 1
    managed_setting "$path"
    jail_config "$@" > "$work/jail"
    # Start with the site's own inherited settings. Preserve Sentinel's earlier
    # trusted addresses when only the retry or time settings are changed.
    if [[ -f $path ]]; then
        inherited=$(sed -n 's/^# trusted: //p' "$path")
    fi
    if [[ $trusted != keep && " $inherited " != *" $trusted "* ]]; then
        inherited="${inherited:+$inherited }$trusted"
    fi
    publish_config "$path" "$work/jail"
    if [[ -n $inherited ]]; then
        fail2ban-client -d > "$work/effective"
        printf '# trusted: %s\n' "$inherited" >> "$work/jail"
        if grep -Fq "'sshd', 'addignoreip'" "$work/effective"; then
            printf 'ignoreip = %%(known/ignoreip)s %s\n' "$inherited" >> "$work/jail"
        else
            printf 'ignoreip = 127.0.0.1/8 ::1 %s\n' "$inherited" >> "$work/jail"
        fi
        publish_config "$path" "$work/jail"
    fi
    fail2ban-client -t
    remember_unit fail2ban.service
    recovery=units
    systemctl enable --now fail2ban.service
    local _
    for _ in {1..20}; do
        if fail2ban-client ping >/dev/null 2>&1; then break; fi
        sleep 0.5
    done
    fail2ban-client reload
    fail2ban-client status sshd
    [[ $(fail2ban-client get sshd maxretry) == "$2" ]]
    [[ $(fail2ban-client get sshd findtime) == "$3" ]]
    [[ $(fail2ban-client get sshd bantime) == "$4" ]]
}

jail_menu() {
    local retries window duration trusted=keep sshport action
    sshport=$(security_admin port) || { notice "Cannot verify a single live SSH port."; return 1; }
    retries=$(input_number "Failed attempts" 5 3 50) || return 0
    window=$(input_number "Window, seconds" 600 60 86400) || return 0
    duration=$(input_number "Ban, seconds" 3600 60 604800) || return 0
    action=$(pick "SSH jail" "Trusted sources" keep "Keep exclusions" add "Add IP or CIDR") || return 0
    if [[ $action == add ]]; then
        require_packages python3 || return 1
        trusted=$(ask_source) || return 0
    fi
    confirm_change "Enable Fail2Ban for SSH on TCP $sshport via journald. Ban for $duration seconds after $retries failures in $window seconds. Exclusions: $trusted. Keep a console available. This reloads Fail2Ban and may activate other configured jails." || return 0
    require_packages fail2ban python3-systemd || return 1
    apply_change jail "$sshport" "$retries" "$window" "$duration" "$trusted"
}
