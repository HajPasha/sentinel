# A fixed display sample. No task dispatch, detection or dependency bootstrap.
persian_preview() {
    local width height shown selected i
    local -a labels=(
        'مشخصات سرور' 'حافظه و فضای دیسک' 'بررسی وضعیت سرور'
        'راه‌اندازی گام‌به‌گام' 'مدیریت حافظهٔ مجازی' 'تنظیمات نام‌سرور'
        'انتخاب مخزن نرم‌افزار' 'مدیریت دسترسی' 'دیوار آتش'
        'امنیت سرور' 'تنظیمات و عیب‌یابی شبکه'
        'گزارش و بازیابی'
    ) entries=()
    local heading='مدیریت سرور' preview='پیش‌نمایش فارسی'
    for i in "${!labels[@]}"; do entries+=("$((i+1))" "${labels[i]}"); done
    if [[ -t 1 && ${TERM:-dumb} != dumb ]] && screen_size </dev/tty 2>/dev/null; then
        if [[ ${1:-} != --persian-whiptail ]]; then
            persian_native </dev/tty
            return
        fi
        if ! command -v whiptail >/dev/null || [[ $(locale charmap 2>/dev/null) != UTF-8 ]]; then
            echo "Whiptail needs a UTF-8 terminal. Using native display."
            persian_native </dev/tty
            return
        fi
        terminal_colors
        export NEWT_COLORS="$NEWT_COLORS textbox=white,black acttextbox=white,black sellistbox=black,cyan actsellistbox=black,cyan"
        shown=$((height-9))
        while selected=$(whiptail --title "$heading" --ok-button 'انتخاب' --cancel-button 'بازگشت' \
            --menu "$preview" "$height" "$width" "$shown" "${entries[@]}" </dev/tty 3>&1 1>&2 2>&3); do
            if [[ $selected == 11 ]]; then
                whiptail --title "${labels[10]}" --ok-button 'بازگشت' --scrolltext \
                    --msgbox $'وضعیت شبکه\nکنترل ازدحام\nصف‌بندی ترافیک\nآزمون عملکرد' \
                    "$height" "$width" </dev/tty || break
            elif [[ $selected == 12 ]]; then
                whiptail --title "${labels[11]}" --ok-button 'بازگشت' --scrolltext \
                    --msgbox $'گزارش وضعیت\nرویدادها\nبازیابی تنظیمات' \
                    "$height" "$width" </dev/tty || break
            else
                whiptail --title "$preview" --ok-button 'بازگشت' --msgbox 'تنظیمات سرور تغییر نمی‌کند' \
                    "$height" "$width" </dev/tty || break
            fi
        done
    else
        printf '%s\n' "$preview" "$heading" "${labels[@]}" 'تنظیمات سرور تغییر نمی‌کند'
    fi
}

# Preserve logical Unicode order for clients that already handle bidirectional
# text. Each label is a single uninterrupted run. Keep shortcuts on other lines.
persian_native() (
    local cursor=0 first=0 visible key seq line count=${#labels[@]} detail=no
    trap 'printf "\033[0m\033[?1049l"' EXIT
    trap 'exit 130' INT TERM HUP
    printf '\033[?1049h'
    while screen_size; do
        visible=$((height-5))
        (( cursor < first )) && first=$cursor
        (( cursor >= first+visible )) && first=$((cursor-visible+1))
        printf '\033[H\033[2J\033[1;36m%s\033[0m\n' "$heading"
        if [[ $detail == yes ]]; then
            printf '\033[36m%s\033[0m\n' "${labels[cursor]}"
            if (( cursor == 10 )); then
                printf '%s\n' 'وضعیت شبکه' 'کنترل ازدحام' 'صف‌بندی ترافیک' 'آزمون عملکرد'
            elif (( cursor == 11 )); then
                printf '%s\n' 'گزارش وضعیت' 'رویدادها' 'بازیابی تنظیمات'
            fi
            printf '\n%s\n%s\n' 'تنظیمات سرور تغییر نمی‌کند' 'Enter  Back    Q  Exit'
        else
            printf '%s\n\n' "$preview"
            for ((line=first; line<count && line<first+visible; line++)); do
                if (( line == cursor )); then
                    printf '\033[30;46m %s \033[0m\n' "${labels[line]}"
                else
                    printf ' %s\n' "${labels[line]}"
                fi
            done
            printf '\n\033[32m%02d/%02d   ↑ ↓   Enter   Q Exit\033[0m\n' "$((cursor+1))" "$count"
        fi
        IFS= read -rsn1 key || break
        if [[ $key == $'\e' ]]; then
            IFS= read -rsn2 -t 0.3 seq || break
            case $seq in '[A'|OA) key=k ;; '[B'|OB) key=j ;; *) continue ;; esac
        fi
        case $key in
            q|Q) break ;;
            '') if [[ $detail == yes ]]; then detail=no; else detail=yes; fi ;;
            j|J) if [[ $detail == no ]]; then cursor=$(((cursor+1)%count)); fi ;;
            k|K) if [[ $detail == no ]]; then cursor=$(((cursor+count-1)%count)); fi ;;
        esac
    done
    return 0
)
