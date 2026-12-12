# A profile describes intent. No secrets, inventory or host access rules.
profile_write() (
    local out=$1 tmp dir
    umask 077
    dir=$(dirname -- "$out") || return 1
    [[ -d $dir && -n $out && ! -e $out && ! -L $out ]] || return 1
    tmp=$(mktemp -- "$dir/.sentinel-profile.XXXXXXXX") || return 1
    trap 'rm -f -- "$tmp"' EXIT
    printf '[setup]\nversion = 1\napt = %s\ntools = %s\ntimezone = %s\nswappiness = %s\n' \
        "$requested_apt" "$group" "$requested_tz" "$profile_swap" > "$tmp" || return 1
    # Link only to a new name. Never overwrite or follow a target.
    ln -T -- "$tmp" "$out"
)

profile_plan() {
    setup_plan batch || return $?
    profile_review=$plan
    if [[ $profile_swap != keep ]]; then
        profile_live=$(< /proc/sys/vm/swappiness) || return 1
        [[ $profile_live =~ ^[0-9]+$ ]] || return 1
        if [[ $profile_live != "$profile_swap" ]]; then
            if [[ $apt_mode == keep && $tz == keep ]]; then profile_review=''; else profile_review+=$'\n'; fi
            profile_review+="Swappiness: $profile_live -> $profile_swap (interactive only)"
        fi
    fi
}

profiles_menu() {
    local op path requested_apt='' group='' requested_tz='' profile_swap=keep profile_live='' profile_review
    local apt_mode tz plan
    local -a packages=()
    op=$(pick "Profiles" "Reusable setup choices" save "Save choices" preview "Compare with this server" apply "Review and apply") || return 0
    case $op in
        save)
            choose_packages || return 0
            choose_timezone || return 0
            if [[ $requested_tz == select ]]; then
                notice "Choose a specific timezone or keep the current one for export."
                return 1
            fi
            profile_swap=$(ui_dialog --inputbox "Swappiness 0-200 or keep" "$height" "$width" keep 3>&1 1>&2 2>&3) || return 0
            if [[ ! $profile_swap =~ ^(keep|0|[1-9][0-9]?|1[0-9][0-9]|200)$ ]]; then notice "Invalid value."; return 1; fi ;;
        preview|apply) ;;
        *) return 1 ;;
    esac
    path=$(ui_dialog --inputbox "Profile path" "$height" "$width" "sentinel.ini" 3>&1 1>&2 2>&3) || return 0
    [[ -n $path ]] || return 0
    if [[ $op == save ]]; then
        profile_write "$path" || { notice "Cannot save. Use a new filename in a trusted directory."; return 1; }
        notice "Profile saved. No server settings changed."
        return
    fi
    if ! config_read "$path" "$op" || ! profile_plan; then notice 'Invalid or unavailable profile.'; return 1; fi
    if [[ $op == preview ]]; then notice "$profile_review"; return; fi
    if [[ $apt_mode != keep || $tz != keep ]]; then
        confirm_change "$plan" || return 0
        setup_dispatch batch || { notice "Setup stopped. Check terminal output for completed actions and backups."; return 1; }
    fi
    if [[ $profile_swap != keep && $profile_live != "$profile_swap" ]]; then
        if systemd-detect-virt -cq || [[ ! -d /run/systemd/system ]]; then
            notice "Swap changes require a systemd host or VM."; return 1
        fi
        confirm_change "Set vm.swappiness=$profile_swap now and in 99-zz-sentinel-swap.conf." || return 0
        apply_change tuning "$profile_swap" "$profile_live" || return 1
    fi
    notice "Completed. Check terminal output for details."
}
