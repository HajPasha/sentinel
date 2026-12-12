# A fixed display sample. No task dispatch, detection or dependency bootstrap.
persian_preview() {
    local width height shown selected i
    local -a labels=(
        'مشخصات سرور' 'حافظه و فضای دیسک' 'بررسی وضعیت سرور'
        'راه‌اندازی گام‌به‌گام' 'مدیریت حافظهٔ مجازی' 'تنظیمات نام‌سرور'
        'انتخاب مخزن نرم‌افزار' 'مدیریت دسترسی' 'دیوار آتش'
        'امنیت سرور' 'تنظیمات و عیب‌یابی شبکه'
    ) entries=()
    local heading='مدیریت سرور' preview='پیش‌نمایش فارسی'
    for i in "${!labels[@]}"; do entries+=("$((i+1))" "${labels[i]}"); done
    if [[ -t 1 && ${TERM:-dumb} != dumb ]] && command -v whiptail >/dev/null &&
        [[ $(locale charmap 2>/dev/null) == UTF-8 ]] && screen_size </dev/tty; then
        terminal_colors
        export NEWT_COLORS="$NEWT_COLORS textbox=white,black acttextbox=white,black sellistbox=black,cyan actsellistbox=black,cyan"
        shown=$((height-9))
        while selected=$(whiptail --title "$heading" --ok-button 'انتخاب' --cancel-button 'بازگشت' \
            --menu "$preview" "$height" "$width" "$shown" "${entries[@]}" </dev/tty 3>&1 1>&2 2>&3); do
            if [[ $selected == 11 ]]; then
                whiptail --title "${labels[10]}" --ok-button 'بازگشت' --scrolltext \
                    --msgbox $'وضعیت شبکه\nکنترل ازدحام\nصف‌بندی ترافیک\nآزمون عملکرد' \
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
