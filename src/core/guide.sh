# Freeze relevant paths before showing a plan. Never evaluate renderer output.
guide_snapshot() {
    local f
    for f in /etc/apt/sources.list /etc/apt/sources.list.d/*.{list,sources} \
        /etc/systemd/resolved.conf.d/90-sentinel.conf /etc/sysctl.d/99-zz-sentinel-swap.conf /etc/fstab; do
        if [[ -f $f && ! -L $f && -r $f ]]; then sha256sum -- "$f" || return 1; fi
    done
    awk 'NR > 1 {print $1, $2, $3}' /proc/swaps || return 1
    managed_swap || echo conflict
    cat /proc/sys/vm/swappiness
}

guide_inventory() {
    local file url pkg state rc
    guide_distro=$(os_field ID)
    guide_release=$(os_field VERSION_CODENAME)
    guide_arch=$(dpkg --print-architecture) || return 1
    [[ $guide_release =~ ^[a-z][a-z0-9]+$ && $guide_arch =~ ^(amd64|arm64)$ ]] || return 1
    guide_path=$guide_distro
    if [[ $guide_distro == ubuntu && $guide_arch == arm64 ]]; then guide_path=ubuntu-ports; fi
    guide_files='' guide_archive='' guide_installed='' guide_resolved=no guide_swap=no
    for file in /etc/apt/sources.list /etc/apt/sources.list.d/*.{list,sources}; do
        [[ -f $file && ! -L $file && -r $file && $file =~ ^[a-zA-Z0-9./_+-]+$ ]] || continue
        if ! render_sources "$file" https://sentinel.invalid/preview "$guide_path" "$guide_release" |
            cmp -s "$file" -; then
            guide_files+="$file"$'\n'
            if [[ -z $guide_archive ]]; then
                url=$(render_sources "$file" https://sentinel.invalid/preview "$guide_path" "$guide_release" |
                    awk 'NR==FNR {lines[NR]=$0;next} /https:\/\/sentinel.invalid\/preview/ {
                        n=split(lines[FNR],parts); for(i=1;i<=n;i++) if(parts[i]~/^https?:\/\//){print parts[i];exit}
                    }' "$file" -)
                url=${url%/}
                if [[ $url =~ ^https?://[A-Za-z0-9.-]+/[A-Za-z0-9_/-]+$ ]]; then
                    guide_archive="https://${url#*://}"
                fi
            fi
        fi
    done
    for pkg in ca-certificates curl git unzip htop tmux ncdu jq dnsutils mtr-tiny iputils-ping; do
        rc=0
        state=$(dpkg-query -W -f='${db:Status-Status}' "$pkg" 2>/dev/null) || rc=$?
        (( rc <= 1 )) || return 1
        if [[ $state == installed ]]; then guide_installed+="$pkg "; fi
    done
    if resolved_stub; then guide_resolved=yes; fi
    guide_managed=$(managed_swap) || guide_managed=conflict
    guide_size=0
    guide_paths=$(awk 'NR>1 {print $1, int(($3+1023)/1024), "MiB"}' /proc/swaps)
    guide_live=$(< /proc/sys/vm/swappiness) || return 1
    if [[ $guide_managed != conflict && -d /run/systemd/system ]] && ! systemd-detect-virt -cq; then
        guide_swap=yes
        if [[ $guide_managed != none ]]; then
            guide_size=$(stat -c %s "$guide_managed") || return 1
            guide_size=$((guide_size/1048576))
        fi
    fi
}

guide_run() {
    guide_python "$language" "$1" "$os" "$guide_arch" "$virt" "$cpus" "$zone" "$ram" \
        "$swap" "$fs" "$free_disk" "$guide_distro" "$guide_release" "$guide_path" "$guide_archive" \
        "$guide_files" "$guide_managed" "$guide_size" "$guide_paths" "$guide_live" \
        "$guide_resolved" "$guide_swap" "$guide_installed"
}

guide_commit() {
    local requested_tz=$1 resolver=$2 archive=$3 requested_apt=$4 group=$5 size=$6 tuning=$7
    local apt_mode tz plan ip one two actual
    local -a packages=() servers=()
    [[ $requested_apt == keep || $requested_apt == upgrade ]] || return 1
    if [[ $group != skip ]]; then group="pick:$group"; fi
    setup_plan wizard || return 1
    actual=$(guide_snapshot) || return 1
    [[ $zone == "$old_zone" && $actual == "$snapshot" ]] || return 1
    if [[ $resolver != keep ]]; then
        [[ $guide_resolved == yes && $resolver =~ ^[0-9.]+(,[0-9.]+)?$ ]] || return 1
        IFS=, read -r one two <<<"$resolver"
        servers=("$one")
        if [[ -n $two ]]; then servers+=("$two"); fi
        for ip in "${servers[@]}"; do valid_ip "$ip" || return 1; done
    fi
    if [[ $archive != keep ]]; then
        [[ -n $guide_files && $archive =~ ^https://([A-Za-z0-9-]+\.)+[A-Za-z]{2,63}(/[A-Za-z0-9_-]+)+$ ]] || return 1
    fi
    if [[ $size != keep ]]; then
        [[ $guide_swap == yes && $tuning == keep && ( -z $guide_paths || $guide_managed != none ) ]] || return 1
        check_space "$size" "$free_disk" || return 1
    fi
    if [[ $tuning != keep ]]; then
        [[ $guide_swap == yes && $tuning =~ ^(0|[1-9][0-9]?|1[0-9][0-9]|200)$ ]] || return 1
    fi
    # Each worker commits separately. Stop immediately on any failed transaction.
    if [[ $resolver != keep ]]; then apply_change resolver "${servers[@]}" || return 1; fi
    if [[ $archive != keep ]]; then
        apply_change mirror "$archive" "$guide_path" "$guide_release" "$guide_files" guided || return 1
    fi
    if [[ $apt_mode != keep || $tz != keep ]]; then setup_dispatch wizard || return 1; fi
    if [[ $size != keep ]]; then apply_change swap "$guide_managed" "$size" || return 1; fi
    if [[ $tuning != keep ]]; then apply_change tuning "$tuning" "$guide_live" || return 1; fi
    if [[ -e /run/reboot-required ]]; then notice "Completed. Reboot requested by system."
    else notice 'Completed. Check terminal output for details.'; fi
}

saffron() {
    local mode=$1 output old_zone snapshot installed language=$language
    local guide_distro guide_release guide_arch guide_path guide_archive guide_files guide_installed
    local guide_managed guide_size guide_paths guide_live guide_resolved guide_swap
    local -a result
    while true; do
        detect_system
        [[ $target == yes ]] || { notice 'Unsupported platform. Inspection only.'; return 1; }
        guide_inventory || return 1
        snapshot=$(guide_snapshot) || return 1
        old_zone=$zone
        installed=$guide_installed
        output=$(guide_run "$mode") || return 1
        [[ -n $output ]] || return 0
        mapfile -t result <<<"$output"
        [[ $mode != preview ]] || return 1
        valid_language "${result[1]:-}" || return 1
        language=${result[1]}
        if [[ ${result[0]} == menu && $mode == home && ${#result[@]} == 3 ]]; then
            case ${result[2]} in
                language) language_menu ;;
                network|recovery|profiles) open_module "--${result[2]}" ;;
                *) return 1 ;;
            esac
            continue
        fi
        [[ ${result[0]} == apply && ${#result[@]} == 9 ]] || return 1
        detect_system
        if ! guide_inventory || [[ $installed != "$guide_installed" ]] ||
            ! guide_commit "${result[@]:2}"; then
            notice "Setup stopped. Check terminal output for completed actions and backups."
            return 1
        fi
        return 0
    done
}
