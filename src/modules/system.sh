pick() {
    local heading=$1 prompt=$2
    shift 2
    whiptail --title "$heading" --cancel-button Cancel --menu "$prompt" \
        "$height" "$width" 3 "$@" 3>&1 1>&2 2>&3
}

notice() {
    whiptail --title "Sentinel" --scrolltext --msgbox "$1" "$height" "$width" || :
}

admin_run() {
    if (( EUID == 0 )); then "$@"; else sudo -- "$@"; fi
}

guided_setup() {
    local apt_mode tz plan completed='' backup=''
    local -a packages=()
    if [[ $target != yes ]]; then notice "Setup unavailable on this platform."; return 1; fi
    choose_packages || return 0
    choose_timezone || return 0
    if [[ $apt_mode == keep && $tz == keep ]]; then notice "No changes needed."; return 0; fi
    if [[ $tz != keep ]] && ! timedatectl show -p Timezone --value >/dev/null 2>&1; then
        notice "Timezone setup requires timedated. Nothing applied."; return 1
    fi
    plan=$(printf 'APT: %s\nInstall: %s\nZone: %s -> %s\nPackages cannot be rolled back.' \
        "$apt_mode" "${packages[*]:-none}" "$zone" "$tz")
    whiptail --title "Review changes" --ok-button Next --scrolltext --msgbox "$plan" "$height" "$width" || return 0
    whiptail --title "Confirm" --defaultno --yesno "Apply these changes?" \
        "$height" "$width" || return 0
    if [[ $tz != keep ]]; then
        if ! backup=$(admin_run mktemp -d /var/backups/sentinel-time.XXXXXXXX) ||
            ! admin_run cp -a /etc/localtime "$backup/" ||
            { [[ -e /etc/timezone ]] && ! admin_run cp -a /etc/timezone "$backup/"; }; then
            notice "Timezone backup failed. Stopping."; return 1
        fi
        completed+=" Backup: $backup."
    fi
    if ! apply_packages || ! apply_timezone; then
        notice "Stopped on error or cancellation. Check terminal output. Changes may remain. Completed:$completed"
        return 1
    fi
    if [[ -e /run/reboot-required ]]; then completed+=" Reboot requested by system."; fi
    notice "Completed:$completed"
}
