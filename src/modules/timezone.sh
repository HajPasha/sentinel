choose_timezone() {
    tz=$(pick "3/3  Timezone" "Current: $zone" keep "Keep current" \
        select "tzdata wizard" UTC "UTC" Iran "Asia/Tehran" custom "Enter zone") || return 1
    case "$tz" in
        keep|select) return 0 ;;
        Iran) tz=Asia/Tehran ;;
        custom)
            tz=$(whiptail --title "Timezone" --inputbox "Example: Europe/Paris" \
                "$height" "$width" 3>&1 1>&2 2>&3) || return 1
            if ! valid_zone "$tz"; then notice "Unknown timezone. Setup cancelled."; return 1; fi ;;
    esac
    if [[ $tz == "$zone" ]]; then tz=keep; fi
}

valid_zone() {
    [[ $1 =~ ^[A-Za-z0-9_+-]+(/[A-Za-z0-9_+-]+)*$ ]] &&
        timedatectl list-timezones --no-pager | grep -Fx -- "$1" >/dev/null
}

apply_timezone() {
    local actual
    case "$tz" in
        keep) return 0 ;;
        select) admin_run dpkg-reconfigure tzdata || return 1 ;;
        *) admin_run timedatectl set-timezone "$tz" || return 1 ;;
    esac
    actual=$(timedatectl show -p Timezone --value) || return 1
    [[ -n $actual && ( $tz == select || $actual == "$tz" ) ]] || return 1
    completed+=" Timezone: $actual."
}
