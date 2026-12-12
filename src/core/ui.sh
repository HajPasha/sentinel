screen_size() {
    local rows cols
    read -r rows cols < <(stty size) || return 1
    (( rows >= 14 && cols >= 36 )) || return 1
    width=$((cols > 74 ? 72 : cols - 2))
    height=$((rows > 22 ? 20 : rows - 2))
}

interactive() {
    local width height choice heading body rc
    if ! screen_size; then echo "$small" >&2; return 1; fi
    ensure_tool whiptail whiptail || return 1
    export NEWT_COLORS='root=cyan,black window=white,black border=cyan,black title=cyan,black button=black,green actbutton=black,cyan listbox=white,black actlistbox=black,cyan compactbutton=green,black'
    if [[ $1 == --setup ]]; then detect_system; guided_setup; return; fi
    while screen_size; do
        detect_system
        local summary="$intro"
        if (( height >= 18 && width >= 55 )); then
            summary=$(printf "%s\n%.40s | %s\n%s | %s\nRAM %s MiB  Swap %s MiB\nDisk %s MiB  %.22s" "$intro" "$os" "$arch" "$virt" "$zone" "$ram" "$swap" "$disk" "$fs")
        fi
        choice=$(whiptail --title "$title" --cancel-button "$exit_label" \
            --menu "$summary" "$height" "$width" 3 \
            1 "$overview" 2 "$resources" 3 "$readiness" 4 "Guided setup" 3>&1 1>&2 2>&3) || {
                rc=$?
                if [[ $rc == 1 || ( $rc == 255 && -z $choice ) ]]; then return 0; fi
                echo "$choice" >&2
                return "$rc"
            }
        detect_system
        case "$choice" in
            1) heading=$overview; body=$(overview_text) ;;
            2) heading=$resources; body=$(resource_text) ;;
            3) heading=$readiness; body=$(checks_text) ;;
            4) guided_setup; continue ;;
            *) return 1 ;;
        esac
        whiptail --title "$heading" --ok-button "$back_label" \
            --scrolltext --msgbox "$body" "$height" "$width" || return 0
    done
    echo "$small" >&2
    return 1
}
