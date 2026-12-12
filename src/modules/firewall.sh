docker_report() {
    if command -v docker >/dev/null && [[ -S /var/run/docker.sock ]]; then
        echo "Docker host publications can bypass UFW. Check both IP families and the provider firewall."
        timeout 6 docker --host unix:///var/run/docker.sock ps --format '{{.Names}}  {{.Ports}}' ||
            echo "Could not read the local Docker engine."
    elif [[ -S /var/run/docker.sock ]] || command -v docker >/dev/null; then
        echo "Docker detected. Published ports could not be inspected."
    else
        echo "No default Docker engine detected. Other runtimes and rootless engines were not inspected."
    fi
}

fw_state() {
    local state
    state=$(ufw status) || return 1
    case "$state" in
        'Status: active'*) echo active ;;
        'Status: inactive'*) echo inactive ;;
        *) echo "Cannot determine UFW state." >&2; return 1 ;;
    esac
}

fw_rule() {
    local op=$1 src=$2 proto=$3 number=$4
    valid_ssh_port "$number" || return 1
    [[ $proto == tcp || $proto == udp ]] || return 1
    if [[ $src != any ]]; then
        [[ $(network_source "$src") == "$src" ]] || return 1
    fi
    if [[ $proto == tcp && $number == "$port" && $op != allow ]]; then
        echo "The SSH listener cannot be blocked." >&2; return 1
    fi
    case $op in allow|deny) ;; *) return 1 ;; esac
    # Insertion skips identical/conflicting tuples instead of rewriting their owner.
    ufw prepend "$op" in proto "$proto" from "$src" to any port "$number" comment "$unit"
}

fw_numbered_rule() {
    [[ $1 =~ ^[1-9][0-9]{0,4}$ ]] || return 1
    ufw status numbered | awk -v n="$1" '
        /^\[/ { id=$0; sub(/^\[ */,"",id); sub(/\].*/,"",id)
                 if (id==n && /# sentinel-fw-[a-zA-Z0-9]+$/) print }'
}

fw_apply() {
    local action=$1 src=$2 proto=$3 number=$4 expected=$5 item
    case $action in
        enable)
            [[ $before == inactive && $proto == tcp && $number == "$port" ]] || return 1
            fw_rule allow "$src" tcp "$port"
            ufw default deny incoming
            ufw logging low
            ufw --force enable ;;
        allow|deny)
            [[ $before == active ]] || return 1
            fw_rule "$action" "$src" "$proto" "$number" ;;
        delete)
            [[ $before == active ]] || return 1
            item=$(fw_numbered_rule "$number")
            [[ -n $item && $item == "$expected" ]] || return 1
            if [[ $item =~ \][[:space:]]+$port/tcp ]]; then
                echo "Refusing to delete the SSH rule." >&2; return 1
            fi
            ufw --force delete "$number" ;;
        *) return 1 ;;
    esac
    [[ $(fw_state) == active ]] || return 1
    if [[ $action != delete ]] && ! ufw status | grep -F "# $unit" >/dev/null; then
        echo "Rule not added. Check existing rules for duplicates or conflicts." >&2
        return 1
    fi
}

fw_finish() {
    printf '%s\n' "$1" > "$work/status"
    rm -f -- "$pending"
    trap - EXIT INT TERM HUP
    systemctl stop "$unit.timer" >/dev/null 2>&1 || :
}

fw_restore() {
    local i path failed=0
    trap - EXIT INT TERM HUP
    set +e
    echo "Restoring UFW settings from $work"
    if [[ $before == inactive ]]; then ufw --force disable || failed=1; fi
    while IFS=$'\t' read -r i path; do
        if [[ -f $work/$i ]]; then
            cp -a -- "$work/$i" "$path" || failed=1
        else
            rm -f -- "$path" || failed=1
        fi
    done < "$work/manifest"
    if [[ $before == active ]]; then ufw --force reload || failed=1; fi
    [[ $(fw_state) == "$before" ]] || failed=1
    if (( failed )); then
        echo "Recovery incomplete. Use the provider console and inspect $work/manifest." >&2
        return 1
    fi
    fw_finish restored
}

fw_resume() {
    set -euo pipefail
    export PATH=/usr/sbin:/usr/bin:/sbin:/bin LC_ALL=C
    exec 8>/run/sentinel-ssh.lock
    flock -w 60 8
    [[ $(readlink "$pending") == "$work" ]] || return 1
    if [[ $1 == rollback ]]; then fw_restore; return; fi
    # A fresh SSH shell with root privileges can confirm the firewall.
    local ready admin=${SUDO_USER:-}
    ready=$(cat "$work/ready")
    if ! fresh_ssh_login || [[ $(fw_state) != active ]]; then
        echo "Use a fresh direct SSH connection on port $port. Rollback remains armed." >&2
        return 1
    fi
    systemctl is-active --quiet "$unit.timer"
    fw_finish confirmed
    echo "Firewall confirmed. Test the services you intend to expose."
}

fw_prepare() {
    local helper path
    install -d -m 700 /var/backups/sentinel
    work=$(mktemp -d /var/backups/sentinel/firewall.XXXXXXXX)
    unit="sentinel-fw-${work##*.}"
    files=()
    for path in /etc/default/ufw /etc/ufw/{ufw.conf,user.rules,user6.rules}; do
        save_config "$path"
    done
    for helper in confirm rollback; do
        {
            printf '#!/bin/bash\n'
            declare -f fw_resume fw_finish fw_restore fw_state fresh_ssh_login
            printf 'work=%q\nunit=%q\npending=%q\nbefore=%q\nport=%q\n' "$work" "$unit" "$pending" "$before" "$port"
            printf 'fw_resume %s\n' "$helper"
        } > "$work/$helper"
        bash -n "$work/$helper"
    done
    systemd-run --quiet --unit="$unit" --on-active=300s --timer-property=AccuracySec=1s \
        /bin/bash "$work/rollback"
    systemctl is-active --quiet "$unit.timer"
    ln -sT "$work" "$pending"
}

fw_begin() {
    set -euo pipefail
    export PATH=/usr/sbin:/usr/bin:/sbin:/bin LC_ALL=C
    umask 077
    lock_access
    pending=/var/backups/sentinel/firewall-pending
    port=$(detected_ssh_port)
    [[ $port == "$1" ]] || { echo "SSH port changed. Review again." >&2; return 1; }
    shift
    before=$(fw_state)
    if [[ -s /proc/net/if_inet6 || -r /proc/net/if_inet6 || $2 == *:* ]]; then
        grep -Eiq '^IPV6="?yes"?(#.*)?$' /etc/default/ufw ||
            { echo "IPv6 filtering is disabled. Review /etc/default/ufw first." >&2; return 1; }
    fi
    if grep -Eiq '^MANAGE_BUILTINS="?yes' /etc/default/ufw; then
        echo "Review custom MANAGE_BUILTINS configuration first." >&2; return 1
    fi
    fw_prepare
    trap 'fw_restore; exit 1' EXIT
    trap 'exit 1' INT TERM HUP
    fw_apply "$@"
    ssh_listening "$port"
    systemctl is-active --quiet "$unit.timer"
    ssh_ticks > "$work/ready"
    trap - EXIT INT TERM HUP
    echo "Trial active. Backups: $work"
}

fw_start() {
    local code
    code=$(declare -f fw_begin fw_prepare fw_apply fw_state fw_rule fw_numbered_rule \
        fw_restore fw_finish fw_resume save_config lock_access detected_ssh_port \
        ssh_listening valid_ssh_port fresh_ssh_login ssh_ticks network_source) || return 1
    admin_run /bin/bash -c "$code"$'\n''fw_begin "$@"' sentinel "$@"
}

firewall_menu() {
    local op src=any proto=tcp number sshport preview item='' current
    op=$(pick "Firewall" "UFW and Docker" show "Rules" docker "Docker ports" enable "Enable + SSH" \
        allow "Allow traffic" deny "Deny traffic" delete "Remove rule" undo "Restore trial") || return 0
    case $op in
        docker) notice "$(security_admin docker)"; return ;;
        undo)
            confirm_change "Restore the pending firewall trial now?" || return 0
            admin_run /bin/bash /var/backups/sentinel/firewall-pending/rollback ||
                { notice "No pending trial or restore failed."; return 1; }
            notice "Previous UFW settings restored."; return ;;
        show)
            if [[ -x /usr/sbin/ufw ]]; then notice "$(security_admin ufw)"; else notice "UFW is not installed."; fi
            return ;;
    esac
    require_packages ufw python3 || return 1
    sshport=$(security_admin port) || { notice "Need one active, detectable SSH port."; return 1; }
    current=$(security_admin ufw) || return 1
    notice "$current"
    if [[ $op == enable ]]; then
        [[ $current == 'Status: inactive'* ]] || { notice "UFW already active. Use individual rules."; return 0; }
    elif [[ $current != 'Status: active'* ]]; then
        notice "Enable UFW first."; return 1
    fi
    case $op in
        delete)
            current=$(security_admin rules) || return 1
            notice "$current"
            number=$(input_number "Sentinel rule number" "" 1 99999) || return 0
            item=$(awk -v n="$number" '/^\[/ { id=$0; sub(/^\[ */,"",id); sub(/\].*/,"",id)
                 if (id==n && /# sentinel-fw-[a-zA-Z0-9]+$/) print }' <<<"$current")
            [[ -n $item ]] || { notice "Choose a Sentinel-tagged rule."; return 1; }
            preview="Delete this single IPv4 or IPv6 entry? $item" ;;
        enable|allow|deny)
            number=$sshport
            if [[ $op != enable ]]; then
                proto=$(pick "Protocol" "Incoming traffic" tcp TCP udp UDP) || return 0
                number=$(input_number "Destination port" "" 1 65535) || return 0
                if [[ $op == deny && $proto == tcp && $number == "$sshport" ]]; then
                    notice "Refusing to block the SSH port."; return 1
                fi
            fi
            src=$(pick "Source" "$number/$proto" limit "IP or CIDR" any "Any address") || return 0
            if [[ $src == limit ]]; then src=$(ask_source) || return 0; fi
            if [[ $op == enable ]]; then
                preview="Enable UFW with default deny incoming, low logging and an SSH allow from $src on TCP $sshport. Other services need their own rules. Existing allowances stay effective."
            else
                preview="Prepend $op from $src to $number/$proto. First-match ordering can override other rules."
            fi ;;
        *) return 1 ;;
    esac
    preview+=$'\n'"$(security_admin docker)"
    preview+=$'\n'"Keep console access. A NEW SSH connection on port $sshport must confirm within five minutes. Do not reboot or edit UFW during this trial."
    confirm_change "$preview" || return 0
    if ! fw_start "$sshport" "$op" "$src" "$proto" "$number" "$item"; then
        notice "Trial failed. Check terminal output and verify the prior firewall state."; return 1
    fi
    notice "In a new SSH session within five minutes run: sudo /bin/bash /var/backups/sentinel/firewall-pending/confirm"
}
