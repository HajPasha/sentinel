terminal_colors() {
    export NEWT_COLORS='root=cyan,black window=white,black border=cyan,black title=cyan,black button=black,green actbutton=black,cyan listbox=white,black actlistbox=black,cyan compactbutton=green,black'
}

screen_size() {
    local rows cols
    read -r rows cols < <(stty size) || return 1
    (( rows >= 14 && cols >= 36 )) || return 1
    width=$((cols > 74 ? 72 : cols - 2))
    height=$((rows > 22 ? 20 : rows - 2))
}

open_module() {
    detect_system
    if [[ $target != yes ]]; then notice "Unsupported platform. Inspection only."; return 1; fi
    if [[ $1 == --restore ]]; then restore_menu; else module_open "$1"; fi
}

interactive() {
    local width height choice heading body rc previous=1
    if ! screen_size; then echo "$small" >&2; return 1; fi
    if [[ $language == en ]]; then ensure_tool whiptail whiptail || return 1; fi
    terminal_colors
    if [[ $1 == --language ]]; then language_menu; return; fi
    if [[ -n $1 ]]; then open_module "$1"; return; fi
    if [[ -x /usr/bin/python3 ]] && command -v dpkg >/dev/null; then
        saffron home
        return
    fi
    while screen_size; do
        detect_system
        local summary="$intro" visible
        visible=$((height > 15 ? 7 : height - 9))
        if [[ $language == en ]] && (( height >= 18 && width >= 55 )); then
            visible=$((height - 13))
            summary=$(printf "%s\n%.40s | %s\n%s | %s\nRAM %s MiB  Swap %s MiB\nDisk %s MiB  %.22s" "$intro" "$os" "$arch" "$virt" "$zone" "$ram" "$swap" "$disk" "$fs")
        fi
        choice=$(ui_dialog --default-item "$previous" --title "$title" --cancel-button "$exit_label" \
            --menu "$summary" "$height" "$width" "$visible" \
            1 "$overview" 2 "$resources" 3 "$readiness" 4 "Guided setup" \
            5 "Swap management" 6 "DNS settings" 7 "APT mirrors" 11 "Network" 12 "Audit + recovery" 13 "Language" 14 "Profiles" 3>&1 1>&2 2>&3) || {
                rc=$?
                if [[ $rc == 1 || ( $rc == 255 && -z $choice ) ]]; then return 0; fi
                echo "$choice" >&2
                return "$rc"
            }
        detect_system
        previous=$choice
        case "$choice" in
            13) language_menu; continue ;;
            1) heading=$overview; body=$(overview_text) ;;
            2) heading=$resources; body=$(resource_text) ;;
            3) heading=$readiness; body=$(checks_text) ;;
            4|5|6|7|11|12|14) open_module "$choice"; continue ;;
            *) return 1 ;;
        esac
        ui_dialog --title "$heading" --ok-button "$back_label" \
            --scrolltext --msgbox "$body" "$height" "$width" || return 0
    done
    echo "$small" >&2
    return 1
}
