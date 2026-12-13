swap_line() {
    printf '%s none swap sw,nofail 0 0 # sentinel\n' "$1"
}

managed_swap() {
    local path found=none
    for path in /sentinel.swap /sentinel-alt.swap; do
        if grep -Fqx "$(swap_line "$path")" /etc/fstab; then
            [[ $found == none && -f $path && ! -L $path ]] || return 1
            [[ $(stat -c '%u:%a:%h' "$path") == 0:600:1 ]] || return 1
            found=$path
        elif [[ -e $path || -L $path ]]; then return 1
        fi
    done
    printf '%s\n' "$found"
}

check_space() {
    # Never count space from the old active file toward a resize.
    [[ $1 =~ ^[1-9][0-9]{2,4}$ && $2 =~ ^[0-9]+$ ]] &&
        (( $1 >= 256 && $1 <= 65536 && $2 >= $1 + 1024 ))
}

swap_cleanup() {
    if [[ -n $created ]]; then
        if awk -v p="$created" '$1==p {found=1} END {exit !found}' /proc/swaps; then
            swapoff "$created" || { worker_say swap "$created" >&2; return 1; }
        fi
        rm -f -- "$created"
    fi
    systemctl daemon-reload || :
}

swap_change() {
    local old=$1 size=$2 next=/sentinel.swap used available
    [[ $(managed_swap) == "$old" ]] || return 1
    [[ $old != none || $size != remove ]] || return 1
    [[ $(findmnt -no FSTYPE /) =~ ^(ext4|xfs)$ ]] || return 1
    if [[ $old == /sentinel.swap ]]; then next=/sentinel-alt.swap; fi
    if [[ $old != none ]]; then
        used=$(awk -v p="$old" '$1==p {print $4}' /proc/swaps)
        available=$(awk '/^MemAvailable:/ {print $2}' /proc/meminfo)
        if ! [[ $used =~ ^[0-9]+$ && $available =~ ^[0-9]+$ ]] ||
            (( available <= used + 262144 )); then
            worker_say ram >&2; return 1
        fi
    fi
    save_config /etc/fstab
    awk -v old="$(swap_line "$old")" '$0!=old' /etc/fstab > "$work/fstab.new"
    created=''
    recovery=swap
    if [[ $size != remove ]]; then
        check_space "$size" "$(df -B1M --output=avail / | awk 'NR==2 {print $1}')" || return 1
        if grep -Eq "^[[:space:]]*${next}[[:space:]]" /etc/fstab; then return 1; fi
        (set -C; : > "$next")
        created=$next
        dd if=/dev/zero of="$next" bs=1M count="$size" conv=fsync status=none
        mkswap "$next"
        swapon "$next"
        swap_line "$next" >> "$work/fstab.new"
    fi
    findmnt --verify --tab-file "$work/fstab.new"
    publish_config /etc/fstab "$work/fstab.new"
    systemctl daemon-reload
    if [[ $old != none ]]; then
        swapoff "$old"
        applied=1
        rm -f -- "$old"
    fi
}

# Accept only a dedicated drop-in in our exact format. A marker alone
# cannot protect extra settings appended by an administrator.
tuning_file_ok() {
    local path=$1 current
    [[ ! -L /etc/sysctl.d && ! -L $path ]] || return 1
    [[ -e $path ]] || return 0
    [[ -f $path && -O $path && $(stat -c %h "$path") == 1 ]] || return 1
    [[ $(stat -c %s "$path") =~ ^[0-9]{1,2}$ ]] || return 1
    current=$(sed -n '2s/^vm.swappiness = //p' "$path") || return 1
    [[ $current =~ ^(0|[1-9][0-9]?|1[0-9][0-9]|200)$ ]] || return 1
    cmp -s "$path" <(printf '# Managed by Sentinel\nvm.swappiness = %s\n' "$current")
}

tuning_change() {
    local path=/etc/sysctl.d/99-zz-sentinel-swap.conf
    [[ $1 =~ ^(0|[1-9][0-9]?|1[0-9][0-9]|200)$ ]] || return 1
    tuning_file_ok "$path" || { worker_say unmanaged "$path" >&2; return 1; }
    old_value=$(sysctl -n vm.swappiness)
    [[ $# == 1 || $old_value == "$2" ]] || return 1
    save_config "$path"
    printf '# Managed by Sentinel\nvm.swappiness = %s\n' "$1" > "$work/sysctl"
    printf 'vm.swappiness=%s\n' "$old_value" > "$work/revert"
    recovery=tuning
    publish_config "$path" "$work/sysctl"
    sysctl -w "vm.swappiness=$1"
    [[ $(sysctl -n vm.swappiness) == "$1" ]]
}

swap_menu() {
    local old action size value plan suggested=2048
    if systemd-detect-virt -cq || [[ ! -d /run/systemd/system ]]; then
        notice "Swap changes require a systemd host or VM."; return 1
    fi
    old=$(managed_swap) || { notice "Existing Sentinel swap paths need manual review."; return 1; }
    action=$(pick "Swap • ${swap} MiB total" "Managed: $old" view "Show all swap" \
        file "Create or resize" tune "Swappiness" remove "Remove managed") || return 0
    case $action in
        view) notice "$(cat /proc/swaps; echo "Swappiness: $(cat /proc/sys/vm/swappiness)")"; return ;;
        tune)
            value=$(ui_dialog --inputbox "Swappiness 0-200" "$height" "$width" \
                "$(cat /proc/sys/vm/swappiness)" 3>&1 1>&2 2>&3) || return 0
            [[ $value =~ ^(0|[1-9][0-9]?|1[0-9][0-9]|200)$ ]] || { notice "Invalid value."; return 1; }
            confirm_change "Set vm.swappiness=$value now and in 99-zz-sentinel-swap.conf." || return 0
            apply_change tuning "$value"; return ;;
        remove)
            [[ $old != none ]] || { notice "No Sentinel swap to remove."; return 0; }
            size=remove
            plan="Deactivate and delete $old and remove its fstab entry." ;;
        file)
            if [[ $ram =~ ^[0-9]+$ ]]; then
                if (( ram < 1300 )); then suggested=1024; elif (( ram > 4096 )); then suggested=4096; fi
            fi
            size=$(ui_dialog --inputbox "New size in MiB (256-65536)" "$height" "$width" "$suggested" \
                3>&1 1>&2 2>&3) || return 0
            if ! check_space "$size" "$free_disk" || [[ ! $fs =~ ^(ext4|xfs)$ ]]; then
                notice "Requires ext4/XFS, a valid size and 1 GiB free after allocation."; return 1
            fi
            if [[ $old != none && $(stat -c %s "$old") == "$((size*1048576))" ]]; then
                notice "Already this size."; return 0
            fi
            plan="Allocate $size MiB, enable it and persist in fstab. Replace managed file: $old. All other swap stays in place. Disk swap may contain sensitive data." ;;
        *) return 1 ;;
    esac
    confirm_change "$plan" || return 0
    apply_change swap "$old" "$size"
}
