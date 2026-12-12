ssh_policy_entry() {
    set -euo pipefail
    export PATH=/usr/sbin:/usr/bin:/sbin:/bin LC_ALL=C
    umask 077
    exec 9>/run/sentinel-ssh.lock
    flock -w 60 9
    snippet=/etc/ssh/sshd_config.d/00-sentinel.conf
    socket_file=/etc/systemd/system/ssh.socket.d/99-sentinel.conf
    pam_file=/etc/pam.d/sshd
    pending=/var/backups/sentinel/ssh-pending
    temporary=''
    case "$1" in
        status)
            sshd -T | grep -E '^(port|usepam|authenticationmethods|pubkeyauthentication|passwordauthentication|permitrootlogin|kbdinteractiveauthentication) '
            if [[ -L $pending ]]; then echo "Pending SSH trial. Confirm or restore before starting another."; fi ;;
        start) shift; ssh_begin "$@" ;;
        confirm|rollback) ssh_resume "$1" ;;
        *) return 1 ;;
    esac
}

write_ssh_helpers() {
    local action
    for action in confirm rollback; do
        {
            printf '#!/bin/bash\n'
            declare -f ssh_policy_entry ssh_resume ssh_restore ssh_finish ssh_abort ssh_activate \
                ssh_settings ssh_validate ssh_listening ssh_refresh fresh_ssh_login ssh_ticks publish_config
            printf 'admin=%q\nfactor=%q\nport=%q\nold_port=%q\n' "$admin" "$factor" "$port" "$old_port"
            printf 'socket_change=%q\nmanaged=%q\nunit=%q\nwork=%q\n' "$socket_change" "$managed" "$unit" "$work"
            printf 'ssh_policy_entry %s\n' "$action"
        } > "$work/$action"
        bash -n "$work/$action"
    done
}

ssh_preflight() {
    local current methods listeners
    sudo_member "$admin" || return 1
    valid_ssh_port "$port" || return 1
    [[ $factor == key || $factor == totp ]] || return 1
    [[ ! -e $pending && ! -L $pending ]] || { echo "An SSH trial is pending." >&2; return 1; }
    [[ ! -L /var/backups/sentinel/firewall-pending ]] || { echo "Finish the firewall trial first." >&2; return 1; }
    systemctl is-active --quiet ssh.service
    sshd -t
    current=$(sshd -T)
    old_port=$(awk '$1=="port"{print $2}' <<<"$current" | sort -u)
    valid_ssh_port "$old_port" || { echo "Multiple SSH ports require manual review." >&2; return 1; }
    ssh_listening "$old_port"
    managed=no
    if [[ -f $snippet ]]; then
        grep -Fxq '# Sentinel SSH v1' "$snippet"
        managed=yes
        if grep -Fq 'keyboard-interactive:pam' "$snippet"; then
            if [[ $factor != totp ]] || ! grep -Fxq "Match User $admin" "$snippet"; then
                echo "Refusing to remove or transfer existing MFA." >&2; return 1
            fi
        fi
    fi
    if ! grep -Fxq 'pubkeyauthentication yes' <<<"$current"; then
        echo "Enable and test public key authentication first." >&2; return 1
    fi
    methods=$(awk '$1=="authenticationmethods"{print $2}' <<<"$current")
    [[ $methods == any || $methods == publickey ]] || { echo "Custom authentication policy detected." >&2; return 1; }
    if grep -Eiq '^[[:space:]]*(Match|Include[[:space:]]+[^/])' /etc/ssh/sshd_config; then
        echo "Custom Match or relative includes require manual review." >&2; return 1
    fi
    local conf
    for conf in /etc/ssh/sshd_config.d/*.conf; do
        [[ -f $conf && $conf != "$snippet" ]] || continue
        if grep -Eiq '^[[:space:]]*(Match|Include|AuthenticationMethods)[[:space:]]' "$conf"; then
            echo "Review custom policy in $conf first." >&2; return 1
        fi
    done
    socket_change=no
    if [[ $port != "$old_port" ]]; then
        for conf in /etc/ssh/sshd_config /etc/ssh/sshd_config.d/*.conf; do
            [[ -f $conf && $conf != "$snippet" ]] || continue
            if grep -Eiq '^[[:space:]]*Port[[:space:]=]' "$conf"; then
                echo "Port explicitly set in $conf. Keep the current port or review it first." >&2
                return 1
            fi
        done
        [[ -z $(ss -Hltn "sport = :$port") ]] || { echo "New port is busy." >&2; return 1; }
        if systemctl is-active --quiet ssh.socket; then
            [[ $(systemctl show -p KillMode --value ssh.service) == process ]] || return 1
            listeners=$(ss -Hltn "sport = :$old_port" | awk '{print $4}')
            if grep -Evq '^(\*|0\.0\.0\.0|\[::\]):[0-9]+$' <<<"$listeners"; then
                echo "Address-specific socket binding requires manual review." >&2; return 1
            fi
            if [[ -f $socket_file ]]; then grep -Fxq '# Sentinel SSH v1' "$socket_file"; fi
            socket_change=yes
        fi
    fi
}

ssh_begin() {
    admin=$1
    factor=$2
    port=$3
    local firewall=$4
    ssh_preflight
    install -d -m 700 /var/backups/sentinel
    work=$(mktemp -d /var/backups/sentinel/ssh.XXXXXXXX)
    unit="sentinel-ssh-${work##*.}"
    files=()
    save_config "$snippet"
    if [[ $socket_change == yes ]]; then save_config "$socket_file"; fi
    if [[ $factor == totp ]]; then
        grep -Eq '^@include[[:space:]]+common-auth' "$pam_file"
        if grep -q 'pam_google_authenticator' "$pam_file"; then
            grep -Fxq "# Sentinel TOTP: $admin" "$pam_file"
        else
            save_config "$pam_file"
            {
                printf '# Sentinel TOTP: %s\n' "$admin"
                printf 'auth [success=1 auth_err=ignore default=die] pam_succeed_if.so user != %s quiet\n' "$admin"
                printf 'auth required pam_google_authenticator.so\n'
                cat "$pam_file"
            } > "$work/pam"
        fi
    fi
    write_ssh_helpers
    systemd-run --quiet --unit="$unit" --on-active=300s --timer-property=AccuracySec=1s \
        /bin/bash "$work/rollback"
    systemctl is-active --quiet "$unit.timer"
    ln -sT "$work" "$pending"
    trap ssh_abort EXIT
    trap 'exit 1' INT TERM HUP
    if [[ $firewall == allow && $old_port != "$port" ]] && command -v ufw >/dev/null; then
        if ufw status | grep -Fx 'Status: active' >/dev/null; then
            if ufw show added | grep -E "(^|[[:space:]])$port(/tcp)?([[:space:]]|$)" >/dev/null; then
                echo "Leaving existing UFW rule in place."
            else
                touch "$work/ufw-added"
                ufw allow "$port/tcp" comment "$unit"
            fi
        fi
    fi
    if [[ -f $work/pam ]]; then publish_config "$pam_file" "$work/pam"; fi
    ssh_activate trial
    systemctl is-active --quiet "$unit.timer"
    ssh_ticks > "$work/ready"
    trap - EXIT INT TERM HUP
    echo "Trial active. Backups: $work"
}

ssh_admin() {
    local source_code
    source_code=$(declare -f valid_admin_name sudo_member valid_ssh_port ssh_policy_entry ssh_begin \
        ssh_preflight write_ssh_helpers ssh_resume ssh_activate ssh_validate ssh_settings \
        ssh_listening ssh_refresh fresh_ssh_login ssh_ticks ssh_finish ssh_restore ssh_abort \
        save_config publish_config) || return 1
    admin_run /bin/bash -c "$source_code"$'\n''ssh_policy_entry "$@"' sentinel "$@"
}

enroll_totp() {
    local name=$1 home=$2
    [[ $(timedatectl show -p NTPSynchronized --value) == yes ]] ||
        { notice "Synchronize the server clock before enrollment."; return 1; }
    ensure_tool google-authenticator libpam-google-authenticator || return 1
    if ! admin_run runuser -u "$name" -- test -e "$home/.google_authenticator"; then
        echo "Enroll on this private terminal. Store recovery codes offline. Never share them."
        admin_run runuser -u "$name" -- google-authenticator -t -d -r 3 -R 30 -w 3 || return 1
    fi
    admin_run runuser -u "$name" -- grep -q '^" TOTP_AUTH' "$home/.google_authenticator"
}

ssh_trial_menu() {
    local name factor port current home mode firewall=keep prompt status
    name=$(admin_name) || return 0
    sudo_member "$name" || { notice "A local non-root sudo member is required."; return 1; }
    home=$(getent passwd "$name" | cut -d: -f6)
    if ! admin_run runuser -u "$name" -- ssh-keygen -lf "$home/.ssh/authorized_keys" >/dev/null; then
        notice "Install and test an SSH public key first."; return 1
    fi
    status=$(ssh_admin status) || { notice "Cannot read SSH settings."; return 1; }
    current=$(awk '$1=="port"{print $2}' <<<"$status" | sort -u)
    valid_ssh_port "$current" || { notice "Multiple ports need manual review."; return 1; }
    factor=$(pick "Authentication" "For $name" key "SSH key" totp "Key + TOTP + PAM") || return 0
    mode="SSH key"
    if [[ $factor == totp ]]; then mode="Key + TOTP + PAM password. May install libpam-google-authenticator and enroll a device."; fi
    port=$(ui_dialog --inputbox "SSH port (now $current)" "$height" "$width" "$current" 3>&1 1>&2 2>&3) || return 0
    valid_ssh_port "$port" || { notice "Use a port between 1 and 65535."; return 1; }
    if [[ $current != "$port" ]]; then
        firewall=$(pick "New port $port" "Open provider port first" keep "Leave UFW alone" allow "Allow TCP globally") || return 0
    fi
    mode=$(translate_line "$mode")
    prompt="Trial for $name on port $port. $mode UFW: $firewall. Keep this session and provider console available. Confirm from a new direct login in 5 minutes or settings revert. Do not reboot. Confirmation disables root SSH and password-only logins for everyone, disables agent/X11 forwarding and retires the previous port if changed. Accounts, installed packages and TOTP enrollment remain."
    if [[ $port != "$current" ]]; then prompt+=$'\n'"After confirmation, update any Fail2Ban SSH jail for the new port."; fi
    confirm_change "$prompt" || return 0
    if [[ $factor == totp ]]; then
        enroll_totp "$name" "$home" || { notice "Enrollment incomplete. No SSH policy applied."; return 1; }
    fi
    if ! ssh_admin start "$name" "$factor" "$port" "$firewall"; then
        notice "Trial failed. Read the terminal output and verify the original access."; return 1
    fi
    notice "Keep this session open. Within 5 minutes open a NEW direct SSH login as $name on port $port. No connection sharing or tmux. In that session run: sudo /bin/bash /var/backups/sentinel/ssh-pending/confirm"
}

ssh_menu() {
    local action result
    action=$(pick "SSH access" "Choose a task" show "Current policy" new "New sudo account" \
        key "Add public key" trial "SSH trial" undo "Restore pending") || return 0
    case $action in
        show) result=$(ssh_admin status) || return 1; notice "$result" ;;
        new) create_admin ;;
        key) install_key ;;
        trial) ssh_trial_menu ;;
        undo)
            confirm_change "Restore settings from the pending SSH trial now?" || return 0
            admin_run /bin/bash /var/backups/sentinel/ssh-pending/rollback || { notice "No trial or restore failed."; return 1; }
            notice "Previous SSH settings restored." ;;
    esac
}
