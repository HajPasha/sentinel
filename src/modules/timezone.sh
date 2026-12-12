choose_timezone() {
    requested_tz=$(pick "3/3  Timezone" "Current: $zone" keep "Keep current" \
        select "tzdata wizard" UTC "UTC" Iran "Asia/Tehran" custom "Enter zone") || return 1
    case "$requested_tz" in
        keep|select) return 0 ;;
        Iran) requested_tz=Asia/Tehran ;;
        custom)
            requested_tz=$(ui_dialog --title "Timezone" --inputbox "Example: Europe/Paris" \
                "$height" "$width" 3>&1 1>&2 2>&3) || return 1
            valid_zone "$requested_tz" || { notice "Unknown timezone. Setup cancelled."; return 1; } ;;
    esac
}

valid_zone() {
    local LC_ALL=C
    [[ $1 =~ ^[A-Za-z][A-Za-z0-9_+-]*(/[A-Za-z0-9_+-]+)*$ ]] || return 1
    case $1 in localtime|posixrules|posix/*|right/*) return 1 ;; esac
    [[ -f /usr/share/zoneinfo/$1 && $(head -c4 "/usr/share/zoneinfo/$1") == TZif ]]
}

apply_timezone() {
    local actual
    case "$tz" in
        keep) return 0 ;;
        select) dpkg-reconfigure tzdata || return 1 ;;
        *) timedatectl set-timezone "$tz" || return 1 ;;
    esac
    actual=$(timedatectl show -p Timezone --value) || return 1
    [[ -n $actual && ( $tz == select || $actual == "$tz" ) ]] || return 1
    completed+=" Timezone: $actual."
}
