pick() {
    local heading=$1 prompt=$2
    shift 2
    ui_dialog --title "$heading" --cancel-button Cancel --menu "$prompt" \
        "$height" "$width" 3 "$@" 3>&1 1>&2 2>&3
}

notice() {
    ui_dialog --title "Sentinel" --scrolltext --msgbox "$1" "$height" "$width" || :
}

admin_run() {
    if (( EUID == 0 )); then "$@"; else sudo -- "$@"; fi
}

# The wizard and INI parser supply the three requested values. Both use this
# planner, including a second pass inside the administrative lock.
setup_plan() {
    local context=$1
    [[ $target == yes ]] || { echo "Setup unavailable on this platform." >&2; return 1; }
    case $requested_apt in keep|refresh|upgrade) ;; *) worker_say apt >&2; return 2 ;; esac
    case $group in
        skip|base|admin|net|all) ;;
        pick:*) [[ $context == wizard ]] || return 2 ;;
        *) worker_say tools >&2; return 2 ;;
    esac
    apt_mode=$requested_apt
    tz=$requested_tz
    packages=()
    case $tz in
        keep) ;;
        select) [[ $context == wizard ]] || { worker_say select >&2; return 2; } ;;
        *)
            valid_zone "$tz" || { worker_say zone >&2; return 2; }
            if [[ $tz == "$zone" || /etc/localtime -ef /usr/share/zoneinfo/$tz ]]; then tz=keep; fi ;;
    esac
    plan_packages || return 1
    if [[ $apt_mode == keep && $tz == keep ]]; then
        plan='No changes needed.'
        return 0
    fi
    plan=$(printf 'APT: %s\nInstall: %s\nZone: %s -> %s' \
        "$apt_mode" "${packages[*]:-none}" "$zone" "$tz")
    if [[ $apt_mode != keep ]]; then
        plan+=$'\nUses configured APT sources. Package changes may restart services and cannot be rolled back.'
    fi
    if [[ $tz != keep ]]; then
        plan+=$'\nRequires timedated. Saves a timezone backup before applying.'
    fi
}

setup_fingerprint() {
    # Compare canonical input and effective state, never translated sentences.
    printf '%s\0' "$requested_apt" "$group" "$requested_tz" "$apt_mode" "$tz" "$zone" "${packages[@]}" | sha256sum
}

setup_worker() {
    local operation=$1 requested_apt=$2 group=$3 requested_tz=$4 reviewed=$5
    local actual_plan apt_mode tz plan backup completed=''
    local -a packages=()
    detect_system
    setup_plan "$operation" || return 1
    actual_plan=$(setup_fingerprint) || return 1
    [[ -n $reviewed && $actual_plan == "$reviewed" ]] || { worker_say stale >&2; return 1; }
    if [[ $tz != keep ]]; then
        if ! timedatectl show -p Timezone --value >/dev/null 2>&1; then
            worker_say timedated >&2; return 1
        fi
        if ! backup=$(mktemp -d /var/backups/sentinel-time.XXXXXXXX) ||
            ! cp -a /etc/localtime "$backup/" ||
            { [[ -e /etc/timezone ]] && ! cp -a /etc/timezone "$backup/"; }; then
            worker_say tzbackup >&2; return 1
        fi
        completed+=" Backup: $backup."
        worker_say tz_saved "$backup"
    fi
    if ! apply_packages || ! apply_timezone; then
        worker_say cancel "$completed" >&2
        return 1
    fi
    if [[ -e /run/reboot-required ]]; then completed+=" Reboot requested by system."; fi
    worker_say complete "$completed"
}

setup_dispatch() {
    local code rc fingerprint
    fingerprint=$(setup_fingerprint) || return 1
    code=$(worker_bundle && declare -f detect_system os_field unit_state valid_zone plan_packages setup_plan setup_fingerprint \
        apply_packages apply_timezone setup_worker) || return 1
    # Values are arguments to a fixed function bundle, never shell source.
    # shellcheck disable=SC2016
    admin_run /usr/bin/flock -n -o -E 75 /run/sentinel.lock /bin/bash -c \
        "$code"$'\n''set -uo pipefail
export PATH=/usr/sbin:/usr/bin:/sbin:/bin
setup_worker "$@"' sentinel "$1" "$requested_apt" "$group" "$requested_tz" "$fingerprint" && return 0
    rc=$?
    if (( rc == 75 )); then worker_say locked >&2; fi
    return 1
}

guided_setup() {
    if [[ -x /usr/bin/python3 ]] && command -v dpkg >/dev/null; then
        saffron "${1:-wizard}"
    else
        classic_setup "$@"
    fi
}

classic_setup() {
    local requested_apt group requested_tz apt_mode tz plan
    local -a packages=()
    if [[ $target != yes ]]; then notice "Setup unavailable on this platform."; return 1; fi
    choose_packages || return 0
    choose_timezone || return 0
    setup_plan wizard || { notice 'Cannot prepare setup. Check package state and timezone.'; return 1; }
    if [[ ${1:-} == preview ]]; then
        notice "$plan"$'\nDry run. No changes applied.'
        return 0
    fi
    if [[ $apt_mode == keep && $tz == keep ]]; then notice "$plan"; return 0; fi
    ui_dialog --title "Review changes" --ok-button Next --scrolltext --msgbox "$plan" "$height" "$width" || return 0
    ui_dialog --title "Confirm" --defaultno --yesno "Apply these changes?" \
        "$height" "$width" || return 0
    if ! setup_dispatch wizard; then
        notice "Setup stopped. Check terminal output for completed actions and backups."; return 1
    fi
    if [[ -e /run/reboot-required ]]; then notice 'Completed. Reboot requested by system.'
    else notice 'Completed. Check terminal output for details.'; fi
}
