# Privileged helper. The wizard supplies only validated positional arguments.
valid_ssh_port() {
    [[ $1 =~ ^[1-9][0-9]{0,4}$ ]] && (( 10#$1 <= 65535 ))
}

ssh_settings() {
    local phase=$1
    printf '# Sentinel SSH v1\nPort %s\nPubkeyAuthentication yes\n' "$port"
    if [[ $phase == trial && $old_port != "$port" ]]; then
        printf 'Port %s\n' "$old_port"
    fi
    if [[ $phase == final || $managed == yes ]]; then
        printf '%s\n' 'PermitRootLogin no' 'PasswordAuthentication no' 'KbdInteractiveAuthentication no' \
            'AuthenticationMethods publickey' 'PermitEmptyPasswords no' 'X11Forwarding no' \
            'AllowAgentForwarding no' 'MaxAuthTries 4' 'LogLevel VERBOSE'
    fi
    if [[ $phase == trial && $port != "$old_port" ]]; then
        printf 'Match LocalPort %s\n    AllowUsers %s\n' "$port" "$admin"
    fi
    printf 'Match User %s\n    PasswordAuthentication no\n' "$admin"
    if [[ $factor == totp ]]; then
        printf '    KbdInteractiveAuthentication yes\n    AuthenticationMethods publickey,keyboard-interactive:pam\n'
    else
        printf '    KbdInteractiveAuthentication no\n    AuthenticationMethods publickey\n'
    fi
}

ssh_validate() {
    local phase=$1 config expected=publickey ports
    sshd -t
    config=$(sshd -T -C "user=$admin,host=localhost,addr=127.0.0.1,laddr=127.0.0.1,lport=$port")
    if [[ $factor == totp ]]; then
        expected=publickey,keyboard-interactive:pam
        grep -Fxq 'usepam yes' <<<"$config"
        grep -Fxq 'kbdinteractiveauthentication yes' <<<"$config"
    fi
    grep -Fxq "authenticationmethods $expected" <<<"$config"
    grep -Fxq 'pubkeyauthentication yes' <<<"$config"
    grep -Fxq 'passwordauthentication no' <<<"$config"
    ports=$(awk '$1=="port"{print $2}' <<<"$config" | sort -u)
    if [[ $phase == trial ]]; then
        grep -Fxq "$old_port" <<<"$ports"
        grep -Fxq "$port" <<<"$ports"
    else
        [[ $ports == "$port" ]] || { echo "Conflicting Port directives." >&2; return 1; }
        config=$(sshd -T -C "user=root,host=localhost,addr=127.0.0.1,laddr=127.0.0.1,lport=$port")
        grep -Fxq 'permitrootlogin no' <<<"$config"
        grep -Fxq 'passwordauthentication no' <<<"$config"
    fi
}

ssh_listening() {
    local i
    for i in {1..30}; do
        if ss -H -ltnp "sport = :$1" | grep -E '"(sshd|systemd)"' >/dev/null; then return 0; fi
        sleep 0.2
    done
    echo "Expected SSH listener on port $1 missing." >&2
    return 1
}

ssh_refresh() {
    if [[ $socket_change == yes ]]; then
        systemctl daemon-reload || return 1
        systemctl restart ssh.socket ssh.service || return 1
    else
        if systemctl is-active --quiet ssh.service; then
            systemctl reload ssh.service || return 1
        else
            systemctl start ssh.service || return 1
        fi
    fi
}

ssh_activate() {
    local phase=$1
    ssh_settings "$phase" > "$work/new.conf"
    publish_config "$snippet" "$work/new.conf"
    ssh_validate "$phase"
    if [[ $socket_change == yes ]]; then
        mkdir -p /etc/systemd/system/ssh.socket.d
        printf '# Sentinel SSH v1\n[Socket]\nListenStream=\nListenStream=%s\n' "$port" > "$work/socket"
        if [[ $phase == trial ]]; then printf 'ListenStream=%s\n' "$old_port" >> "$work/socket"; fi
        publish_config "$socket_file" "$work/socket"
    fi
    ssh_refresh
    ssh_listening "$port"
    if [[ $phase == trial ]]; then ssh_listening "$old_port"; fi
}

# Check the actual session's root-owned OpenSSH monitor, not SSH_CONNECTION
# or a user-supplied timestamp. Reject old sessions and multiplexed channels.
fresh_ssh_login() {
    local pid=$PPID executable info owner started parent
    [[ ${SUDO_USER:-} == "$admin" ]] || return 1
    while [[ $pid =~ ^[0-9]+$ ]] && (( pid > 1 )); do
        info=$(cat "/proc/$pid/stat") || return 1
        info=${info##*) }
        read -r parent started < <(awk '{print $2,$20}' <<<"$info")
        executable=$(readlink "/proc/$pid/exe" || :)
        case "$executable" in
            /usr/sbin/sshd|/usr/lib/openssh/sshd-session|/usr/libexec/openssh/sshd-session)
                owner=$(awk '/^Uid:/ {print $2}' "/proc/$pid/status")
                if [[ $owner == 0 ]]; then
                    (( started > ready )) || return 1
                    ss -Htnp state established "sport = :$port" | grep -F "pid=$pid," >/dev/null
                    return
                fi ;;
        esac
        pid=$parent
    done
    return 1
}

ssh_ticks() {
    awk -v hz="$(getconf CLK_TCK)" '{printf "%.0f\n",$1*hz}' /proc/uptime
}

ssh_finish() {
    printf '%s\n' "$1" > "$work/status"
    rm -f -- "$pending"
    trap - EXIT INT TERM HUP
    systemctl stop "$unit.timer" >/dev/null 2>&1 || :
}

ssh_restore() {
    local i path failed=0
    trap - EXIT INT TERM HUP
    set +e
    echo "Restoring SSH settings from $work"
    while IFS=$'\t' read -r i path; do
        if [[ -f $work/$i ]]; then
            cp -a -- "$work/$i" "$path" || failed=1
        else
            rm -f -- "$path" || failed=1
        fi
    done < "$work/manifest"
    sshd -t && ssh_refresh && ssh_listening "$old_port" || failed=1
    if [[ -f $work/ufw-added ]] && ufw status | grep -F "$unit" >/dev/null; then
        ufw --force delete allow "$port/tcp" || failed=1
    fi
    if (( failed )); then
        echo "Recovery incomplete. Use the provider console and inspect $work/manifest." >&2
        return 1
    fi
    ssh_finish restored
}

ssh_abort() {
    trap - EXIT
    ssh_restore
    exit 1
}

ssh_resume() {
    local action=$1
    [[ $(readlink "$pending") == "$work" ]] || return 1
    if [[ $action == rollback ]]; then ssh_restore; return; fi
    [[ $action == confirm ]] || return 1
    ready=$(cat "$work/ready")
    if ! fresh_ssh_login; then
        echo "Run sudo from a fresh direct SSH login as $admin on port $port. Rollback remains armed." >&2
        return 1
    fi
    systemctl is-active --quiet "$unit.timer"
    trap ssh_abort EXIT
    trap 'exit 1' INT TERM HUP
    ssh_validate trial
    ssh_activate final
    systemctl is-active --quiet "$unit.timer"
    ssh_finish confirmed
    echo "SSH access verified. Policy committed. Keep this session open while testing another login."
}
