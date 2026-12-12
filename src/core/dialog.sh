# The locale affects display only. Dialog values, IDs and confirmations are
# handled separately. External programs retain their own terminal output.
language=en
language_preference() {
    local home=${HOME:-} path code tmp
    [[ $home == /* && -d $home && -O $home ]] || return 1
    path=$home/.sentinel-language
    if [[ $# == 0 ]]; then
        [[ -f $path && ! -L $path && -O $path ]] || return 0
        IFS= read -r -n 3 code < "$path" || return 0
        if valid_language "$code"; then language=$code; fi
        return 0
    fi
    valid_language "$1" || return 1
    [[ ! -e $path || ( -f $path && -O $path && ! -L $path ) ]] || return 1
    tmp=$(mktemp "$path.XXXXXXXX") || return 1
    if ! printf '%s\n' "$1" > "$tmp" || ! mv -fT -- "$tmp" "$path"; then
        rm -f -- "$tmp"
        return 1
    fi
    language=$1
}

translate_text() {
    local line
    while IFS= read -r line; do
        translate_line "$line"
        printf '\n'
    done <<< "$1"
}

# Native UTF-8 keeps labels in logical order. All terminal output goes to
# /dev/tty so that command substitution returns only the selected machine ID.
ui_native() (
    local LC_ALL=C.UTF-8
    local heading=Sentinel default='' key sequence answer box prompt lines max index=0 start=0 i
    local -a tags=() labels=()
    while (( $# )); do
        case $1 in
            --title) heading=$2; shift 2 ;;
            --default-item) default=$2; shift 2 ;;
            --ok-button|--cancel-button) shift 2 ;;
            --defaultno|--scrolltext) shift ;;
            --menu|--inputbox|--msgbox|--yesno) break ;;
            *) return 1 ;;
        esac
    done
    box=$1
    prompt=$2
    shift 4
    if [[ $box == --menu ]]; then
        shift
        while (( $# >= 2 )); do
            [[ $1 != "$default" ]] || index=${#tags[@]}
            tags+=("$1")
            local label
            label=$(translate_line "$2" | LC_ALL=C tr -d '\000-\037\177')
            if [[ $1 =~ ^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$ || $1 =~ ^(cubic|bbr|fq|fq_codel)$ ]]; then label="$1  $label"; fi
            labels+=("$label")
            shift 2
        done
        (( ${#tags[@]} )) || return 1
    fi
    # Keep control characters out of the terminal display.
    heading=$(translate_line "$heading" | LC_ALL=C tr -d '\000-\037\177')
    prompt=$(translate_text "$prompt" | LC_ALL=C tr -d '\000-\011\013-\037\177')
    exec 7<>/dev/tty || return 1
    trap 'printf "\033[0m\033[?1049l" >&7' EXIT
    trap 'exit 130' INT TERM HUP
    printf '\033[?1049h' >&7
    while screen_size <&7; do
        printf '\033[H\033[2J\033[36m%s\033[0m\n' "$heading" >&7
        max=$((height-5))
        if [[ $box == --menu ]]; then
            printf '%s\n' "$prompt" >&7
            lines=$(awk 'END {print NR}' <<< "$prompt")
            max=$((max-lines+1))
            (( max > 0 )) || max=1
            (( index < start )) && start=$index
            (( index >= start + max )) && start=$((index-max+1))
            for ((i=start; i<${#tags[@]} && i<start+max; i++)); do
                (( index != i )) || printf '\033[30;46m' >&7
                printf ' %s\033[0m\n' "${labels[i]}" >&7
            done
            printf '\n%d/%d   ↑ ↓   Enter   Q\n' "$((index+1))" "${#tags[@]}" >&7
            IFS= read -rsn1 key <&7 || return 1
            if [[ $key == $'\e' ]]; then
                IFS= read -rsn2 -t 0.3 sequence <&7 || return 1
                case $sequence in '[A'|OA) key=k ;; '[B'|OB) key=j ;; *) continue ;; esac
            fi
            case $key in
                '') printf '%s\n' "${tags[index]}" >&2; return 0 ;;
                q|Q) return 1 ;;
                j|J) index=$(((index+1)%${#tags[@]})) ;;
                k|K) index=$(((index+${#tags[@]}-1)%${#tags[@]})) ;;
            esac
            continue
        fi
        # Page long reviews before allowing confirmation. Split by characters,
        # not bytes, and never modify the values returned to business logic.
        local line offset piece count=0
        while IFS= read -r line; do
            offset=0
            while :; do
                if (( count >= max )); then
                    printf '%s\n' "$(translate_line 'Enter for more, Q to cancel')" >&7
                    IFS= read -rsn1 key <&7 || return 1
                    [[ -z $key ]] || return 1
                    printf '\033[H\033[2J' >&7
                    count=0
                fi
                piece=${line:offset:width}
                # GNU wc accounts for double-cell glyphs such as Hangul.
                # Prefer shorter rows to splitting a wide glyph at the edge.
                if [[ $piece == *[!\ -~]* ]]; then
                    local cells
                    cells=$(LC_ALL=C.UTF-8 wc -L <<< "$piece") || return 1
                    if (( cells > width )); then piece=${piece:0:width/2}; fi
                fi
                if (( offset + ${#piece} < ${#line} )) && [[ $piece == *" "* && -n ${piece% *} ]]; then
                    piece=${piece% *}
                fi
                printf '%s\n' "$piece" >&7
                ((count+=1))
                offset=$((offset+${#piece}))
                if [[ ${line:offset:1} == ' ' ]]; then ((offset+=1)); fi
                (( offset < ${#line} )) || break
            done
        done <<< "$prompt"
        case $box in
            --msgbox)
                printf '%s\n' "$(translate_line 'Enter to continue, Q to cancel')" >&7
                IFS= read -rsn1 key <&7 && [[ -z $key ]] ;;
            --yesno)
                printf '%s\n' "$(translate_line 'Type YES to confirm. Enter cancels.')" >&7
                IFS= read -r answer <&7 && [[ $answer == YES ]] ;;
            --inputbox)
                printf '%s [%s]\n' "$(translate_line 'Value or /q to cancel')" "${1:-}" >&7
                IFS= read -r answer <&7 || return 1
                [[ $answer != /q ]] || return 1
                printf '%s\n' "${answer:-${1:-}}" >&2 ;;
            *) return 1 ;;
        esac
        return $?
    done
    return 1
)

ui_dialog() {
    if [[ $language == en ]]; then whiptail "$@"
    else ui_native "$@"; fi
}

language_menu() {
    local selected
    selected=$(pick "Language" "Save a language for this account" "${language_choices[@]}") || return 0
    language_preference "$selected" || { notice 'Cannot save language.'; return 1; }
    if [[ $language == en ]]; then ensure_tool whiptail whiptail || return 1; fi
}
