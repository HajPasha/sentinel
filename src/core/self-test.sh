# A local preflight for an existing server. Never dispatch changes or open TUI.
self_test() {
    local tool count=0 current missing='' requested_apt=keep group=skip requested_tz=keep
    local apt_mode tz plan target zone ram swap free_disk arch dialog_status
    local -a packages=()
    printf 'Sentinel %s | Read-only self-test\n' "$VERSION"
    for tool in awk cat date df dpkg-query flock grep nproc readlink stat uname; do
        command -v "$tool" >/dev/null || missing+=" $tool"
    done
    if [[ -n $missing ]]; then printf 'FAIL Missing commands%s\n' "$missing"; return 1; fi
    detect_system
    if [[ $target == yes ]]; then
        printf 'PASS Target platform %s %s %s\n' "$(os_field ID)" "$(os_field VERSION_ID)" "$arch"
    else
        echo 'FAIL Unsupported distribution, version or CPU'
        ((count+=1))
    fi
    if [[ $ram =~ ^[0-9]+$ && $swap =~ ^[0-9]+$ && $free_disk =~ ^[0-9]+$ ]]; then
        printf 'PASS RAM %s MiB | swap %s MiB | root free %s MiB\n' "$ram" "$swap" "$free_disk"
    else
        echo 'FAIL Cannot read memory or root filesystem statistics'
        ((count+=1))
    fi
    if [[ $target == yes ]]; then
        if setup_plan batch && [[ $plan == 'No changes needed.' && ${#packages[@]} == 0 ]]; then
            echo 'PASS Setup planner preserved the keep profile'
        else
            echo 'FAIL Unexpected setup plan'
            ((count+=1))
        fi
    fi
    if [[ $dialog_status == found ]]; then echo 'PASS Whiptail available'
    else echo 'NOTE Whiptail absent. Normal interactive setup will try to install it.'; fi
    if [[ ! -d /run/systemd/system ]] || systemd-detect-virt -cq 2>/dev/null; then
        echo 'NOTE Limited environment. Use a full VM for system changes.'
    fi
    if [[ -r /etc/fstab ]]; then
        if current=$(managed_swap 2>/dev/null); then
            if [[ $current == none ]]; then echo 'INFO No Sentinel-managed swap file'
            else echo 'INFO Sentinel-managed swap file detected'; fi
        else
            echo 'NOTE Check Sentinel swap paths and fstab before using swap management.'
        fi
    else echo 'NOTE Cannot inspect fstab.'; fi
    if (( count )); then echo 'FAIL Preflight incomplete'; return 1; fi
    echo 'PASS Local preflight complete. No changes applied.'
}
