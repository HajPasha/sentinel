# Run a fixed set of functions under one root lock. Values are positional args.
change_script() {
    local funcs
    case "$1" in
        restore) funcs='restore_change restore_plan private_store' ;;
        network) funcs="network_change network_key network_support managed_setting" ;;
        kernel) funcs='kernel_change managed_setting hardening_values' ;;
        updates) funcs='updates_change managed_setting remember_unit restore_units' ;;
        jail) funcs='jail_change jail_config managed_setting remember_unit restore_units lock_access detected_ssh_port valid_ssh_port ssh_listening network_source' ;;
        swap) funcs='swap_change managed_swap check_space swap_cleanup swap_line' ;;
        tuning) funcs='tuning_change tuning_file_ok' ;;
        resolver) funcs='resolver_change resolved_stub valid_ip' ;;
        mirror) funcs='mirror_change render_sources known_mirrors' ;;
        *) return 1 ;;
    esac
    worker_bundle || return 1
    # shellcheck disable=SC2086
    declare -f seal_settings recovery_digest change_start change_exit save_config publish_config $funcs
}

apply_change() {
    local code task=$1
    shift
    code=$(change_script "$task") || return 1
    if admin_run /bin/bash -c "$code"$'\n''change_start "$@"' sentinel "$task" "$@"; then
        notice "Verified. Configuration backups: /var/backups/sentinel/"
    else
        notice "Change failed. Check terminal output and /var/backups/sentinel/ before retrying."
        return 1
    fi
}

change_start() {
    set -euo pipefail
    export PATH=/usr/sbin:/usr/bin:/sbin:/bin LC_ALL=C
    umask 077
    exec 9>/run/sentinel.lock
    flock -n 9 || { worker_say locked >&2; exit 1; }
    install -d -m 700 /var/backups/sentinel
    work=$(mktemp -d "/var/backups/sentinel/$(date -u +%Y%m%dT%H%M%SZ)-$1.XXXXXX")
    worker_say backup "$work"
    files=()
    temporary=''
    applied=0
    recovery=''
    trap change_exit EXIT
    trap 'exit 130' INT TERM HUP
    local task=$1
    shift
    "$task"_change "$@"
    case $task in network|kernel|tuning) seal_settings ;; esac
    applied=1
}

save_config() {
    local path=$1
    [[ ! -L $path && ( ! -e $path || -f $path ) ]] || return 1
    if [[ -f $path ]]; then
        cp -a -- "$path" "$work/${#files[@]}"
    fi
    printf '%s\t%s\n' "${#files[@]}" "$path" >> "$work/manifest"
    files+=("$path")
}

publish_config() {
    local path=$1 source_file=$2
    temporary=$(mktemp "$path.sentinel.XXXXXXXX")
    if [[ -f $path ]]; then
        cp -a -- "$path" "$temporary"
    else
        chmod 644 "$temporary"
    fi
    cat "$source_file" > "$temporary"
    mv -fT "$temporary" "$path"
    temporary=''
}

change_exit() {
    local rc=$? i
    trap - EXIT INT TERM HUP
    set +e
    if [[ -n $temporary ]]; then rm -f -- "$temporary"; fi
    if (( applied )); then echo verified > "$work/status"; return 0; fi
    worker_say restore "$work" >&2
    for ((i=${#files[@]}-1;i>=0;i--)); do
        if [[ -f $work/$i ]]; then
            cp -a -- "$work/$i" "${files[i]}" || worker_say failed "${files[i]}" >&2
        else
            rm -f -- "${files[i]}"
        fi
    done
    case $recovery in
        kernel)
            if [[ -f $work/revert ]]; then
                while read -r setting; do sysctl -w "$setting"; done < "$work/revert"
            fi ;;
        units) restore_units ;;
        swap) swap_cleanup ;;
        tuning) sysctl -w "vm.swappiness=$old_value" ;;
        resolver) systemctl restart systemd-resolved ;;
    esac
    echo failed > "$work/status"
    (( rc != 0 )) || rc=1
    exit "$rc"
}

confirm_change() {
    ui_dialog --title "Review" --scrolltext --msgbox "$1" "$height" "$width" &&
        ui_dialog --title "Confirm" --defaultno --yesno "Apply these changes?" "$height" "$width"
}
