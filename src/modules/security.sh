update_origins() {
    apt-config dump | grep -E '^(APT::Periodic|Unattended-Upgrade::(Allowed-Origins|Origins-Pattern|Automatic-Reboot))' || :
}

hardening_values() {
    local key current minimum
    while read -r key minimum; do
        current=$(sysctl -n "$key" 2>/dev/null) || continue
        [[ $current =~ ^[0-9]+$ ]] || return 1
        if (( current > minimum )); then minimum=$current; fi
        printf '%s %s %s\n' "$key" "$current" "$minimum"
    done <<'VALUES'
kernel.kptr_restrict 2
kernel.dmesg_restrict 1
fs.protected_hardlinks 1
fs.protected_symlinks 1
fs.protected_fifos 2
net.ipv4.tcp_syncookies 1
net.ipv4.icmp_echo_ignore_broadcasts 1
VALUES
}

security_report() {
    local state sshport jailport
    sshport=$(detected_ssh_port || echo 'needs review')
    echo "SSH port: $sshport"
    if [[ -r /etc/fail2ban/jail.d/99-sentinel.local ]]; then
        jailport=$(awk '$1=="port"{print $3}' /etc/fail2ban/jail.d/99-sentinel.local)
        if [[ $jailport != "$sshport" ]]; then
            echo "Check Fail2Ban: Sentinel jail targets $jailport. Reapply the SSH jail after a port change."
        fi
    fi
    if command -v ufw >/dev/null; then ufw status verbose; else echo "UFW not installed"; fi
    if command -v fail2ban-client >/dev/null; then
        fail2ban-client status sshd || echo "SSH jail unavailable"
    else echo "Fail2Ban not installed"; fi
    if [[ -r /sys/module/apparmor/parameters/enabled ]]; then
        echo "AppArmor kernel flag: $(cat /sys/module/apparmor/parameters/enabled)"
    else echo "AppArmor kernel flag unavailable"; fi
    if command -v aa-status >/dev/null; then
        if aa-status --enabled; then
            echo "AppArmor profiles loaded: $(aa-status --profiled)"
            echo "Profiles enforcing: $(aa-status --enforced)"
        else echo "AppArmor disabled or inaccessible"; fi
    else echo "aa-status not installed"; fi
    echo "Kernel: current and target"
    hardening_values
    for state in apt-daily.timer apt-daily-upgrade.timer; do
        printf '%s: ' "$state"; systemctl is-active "$state" || :
    done
    update_origins
    docker_report
}

kernel_change() {
    local path=/etc/sysctl.d/99-zz-sentinel-security.conf key current value
    hardening_values > "$work/values"
    [[ -s $work/values && $(cat "$work/values") == "$1" ]] || return 1
    managed_setting "$path"
    echo '# Managed by Sentinel' > "$work/sysctl"
    while read -r key current value; do
        printf '%s = %s\n' "$key" "$value" >> "$work/sysctl"
    done < "$work/values"
    publish_config "$path" "$work/sysctl"
    recovery=kernel
    while read -r key current value; do
        if [[ $current != "$value" ]]; then
            printf '%s=%s\n' "$key" "$current" >> "$work/revert"
            sysctl -w "$key=$value"
        fi
        [[ $(sysctl -n "$key") == "$value" ]] || return 1
    done < "$work/values"
}

remember_unit() {
    local unit=$1 enabled=no active=no
    if systemctl is-enabled --quiet "$unit"; then enabled=yes; fi
    if systemctl is-active --quiet "$unit"; then active=yes; fi
    printf '%s %s %s\n' "$unit" "$enabled" "$active" >> "$work/units"
}

restore_units() {
    local unit enabled active
    while read -r unit enabled active; do
        if [[ $enabled == no ]]; then systemctl disable "$unit"; fi
        if [[ $active == no ]]; then
            systemctl stop "$unit"
        elif [[ $unit == fail2ban.service ]]; then
            systemctl restart "$unit"
        else systemctl start "$unit"; fi
    done < "$work/units"
}

updates_change() {
    local path=/etc/apt/apt.conf.d/99zz-sentinel-security effective timer
    managed_setting "$path"
    {
        echo '# Managed by Sentinel'
        echo 'APT::Periodic::Enable "1";'
        echo 'APT::Periodic::Update-Package-Lists "1";'
        echo 'APT::Periodic::Unattended-Upgrade "1";'
        echo 'Unattended-Upgrade::Automatic-Reboot "false";'
    } > "$work/apt"
    publish_config "$path" "$work/apt"
    effective=$(apt-config dump)
    grep -Fqx 'APT::Periodic::Enable "1";' <<< "$effective"
    grep -Fqx 'APT::Periodic::Update-Package-Lists "1";' <<< "$effective"
    grep -Fqx 'APT::Periodic::Unattended-Upgrade "1";' <<< "$effective"
    grep -Fqx 'Unattended-Upgrade::Automatic-Reboot "false";' <<< "$effective"
    grep -Eiq '^Unattended-Upgrade::(Allowed-Origins|Origins-Pattern):: .*security' <<< "$effective" ||
        { echo "No security origin found. Review the distribution configuration." >&2; return 1; }
    for timer in apt-daily.timer apt-daily-upgrade.timer; do remember_unit "$timer"; done
    recovery=units
    for timer in apt-daily.timer apt-daily-upgrade.timer; do
        systemctl enable --now "$timer"
        systemctl is-active --quiet "$timer"
        systemctl is-enabled --quiet "$timer"
    done
}

security_menu() {
    local action values settings
    action=$(pick "Security" "Host protection" report "Status + AppArmor" kernel "Kernel baseline" \
        updates "Daily updates" jail "Fail2Ban SSH" test "Update dry run") || return 0
    case $action in
        report) notice "$(security_admin report)" ;;
        kernel)
            values=$(security_admin kernel) || return 1
            [[ -n $values ]] || { notice "No supported kernel settings."; return 1; }
            confirm_change "Apply now and save in 99-zz-sentinel-security.conf? Values show current then target."$'\n'"$values" || return 0
            apply_change kernel "$values" ;;
        updates)
            require_packages unattended-upgrades || return 1
            settings=$(security_admin updates) || return 1
            confirm_change "Enable daily APT updates and unattended upgrades, with no automatic reboot. All configured origins below remain eligible, including non-security sources. Timers may run immediately."$'\n'"$settings" || return 0
            apply_change updates ;;
        jail) jail_menu ;;
        test)
            if ! command -v unattended-upgrade >/dev/null; then
                notice "Install unattended-upgrades before running the simulation."; return 1
            fi
            confirm_change "Run unattended-upgrade --dry-run --verbose? Uses your configured sources. See terminal output." || return 0
            admin_run unattended-upgrade --dry-run --verbose
            local rc=$?
            read -r -p "Exit code $rc. Press Enter to continue." || :
            return "$rc" ;;
    esac
}
