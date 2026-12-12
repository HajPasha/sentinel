# Only verified single-file sysctl changes made by this format can be restored.
# Bind the saved files and post-change content to the approved plan.
recovery_digest() {
    local dir=$1 dest=$2 name
    for name in manifest revert 0; do
        if [[ $name == 0 && ! -e $dir/0 && ! -L $dir/0 ]]; then
            echo absent
        else
            [[ -f $dir/$name && ! -L $dir/$name ]] || return 1
            sha256sum < "$dir/$name" || return 1
        fi
    done
    [[ -f $dest && ! -L $dest ]] || return 1
    sha256sum < "$dest"
}

seal_settings() {
    [[ ${#files[@]} == 1 ]] || return 1
    [[ -e $work/revert ]] || : > "$work/revert"
    recovery_digest "$work" "${files[0]}" > "$work/checksums"
}

private_store() {
    [[ -d $1 && ! -L $1 && -O $1 && $(stat -c %a "$1") == 700 ]]
}

history_rows() {
    local root=/var/backups/sentinel dir id state mode=$1
    private_store "$root" || return 0
    for dir in "$root"/*; do
        id=${dir##*/}
        [[ $id =~ ^[0-9]{8}T[0-9]{6}Z-(network|kernel|updates|jail|tuning|mirror|resolver|swap|restore)\.[a-zA-Z0-9]{6}$ ]] || continue
        [[ -d $dir && ! -L $dir ]] || continue
        state=incomplete
        if [[ -f $dir/status && ! -L $dir/status ]]; then
            case $(<"$dir/status") in verified) state=verified ;; failed) state=failed ;; esac
        fi
        if [[ $mode == candidates ]]; then
            [[ $state == verified && -f $dir/checksums && ! -e $dir/restored ]] || continue
            case $id in *-network.*|*-kernel.*|*-tuning.*) ;; *) continue ;; esac
        fi
        printf '%s %s\n' "$id" "$state"
    done | sort -r | sed -n '1,50p'
}

restore_plan() {
    local id=$1 root=/var/backups/sentinel dir file dest kind key value live expected stamp action
    [[ $id =~ ^[0-9]{8}T[0-9]{6}Z-(network|kernel|tuning)\.[a-zA-Z0-9]{6}$ ]] || return 1
    kind=${BASH_REMATCH[1]}
    dir="$root/$id"
    private_store "$root" && private_store "$dir" || return 1
    for file in manifest checksums revert status; do
        [[ -f $dir/$file && ! -L $dir/$file ]] || return 1
    done
    [[ $(<"$dir/status") == verified && ! -e $dir/restored && ! -L $dir/restored ]] || return 1
    dest=$(cut -f2- "$dir/manifest") || return 1
    [[ $(<"$dir/manifest") == "0"$'\t'"$dest" ]] || return 1
    case "$kind:$dest" in
        network:/etc/sysctl.d/99-zz-sentinel-tcp.conf|network:/etc/sysctl.d/99-zz-sentinel-queue.conf|\
        kernel:/etc/sysctl.d/99-zz-sentinel-security.conf|tuning:/etc/sysctl.d/99-zz-sentinel-swap.conf) ;;
        *) return 1 ;;
    esac
    [[ ! -L /etc/sysctl.d ]] || return 1
    stamp=$(recovery_digest "$dir" "$dest") || return 1
    [[ $stamp == "$(<"$dir/checksums")" ]] || return 1
    action=Remove
    if [[ -f $dir/0 ]]; then action=Replace; fi
    printf '%s %s\n%s\n' "$action" "$dest" "$id"
    while IFS='=' read -r key value; do
        case "$kind:$key" in
            network:net.ipv4.tcp_congestion_control|network:net.core.default_qdisc)
                [[ $value =~ ^[a-zA-Z0-9_]+$ ]] || return 1 ;;
            kernel:kernel.kptr_restrict|kernel:kernel.dmesg_restrict|kernel:fs.protected_hardlinks|\
            kernel:fs.protected_symlinks|kernel:fs.protected_fifos|kernel:net.ipv4.tcp_syncookies|\
            kernel:net.ipv4.icmp_echo_ignore_broadcasts|tuning:vm.swappiness)
                [[ $value =~ ^[0-9]+$ ]] || return 1 ;;
            *) return 1 ;;
        esac
        live=$(sysctl -n "$key") || return 1
        expected=$(awk -v k="$key" '$1==k && $2=="=" {print $3}' "$dest") || return 1
        [[ -n $expected && $live == "$expected" ]] || return 1
        printf '%s %s -> %s\n' "$key" "$live" "$value"
    done < "$dir/revert"
    printf 'Review ID %s\n' "$(printf '%s' "$stamp" | sha256sum | cut -d' ' -f1)"
}

restore_change() {
    local id=$1 reviewed=$2 actual dir dest key value live
    actual=$(restore_plan "$id") || return 1
    [[ $actual == "$reviewed" ]] || return 1
    dir=/var/backups/sentinel/$id
    dest=$(cut -f2 "$dir/manifest")
    save_config "$dest"
    recovery=kernel
    while IFS='=' read -r key value; do
        live=$(sysctl -n "$key")
        printf '%s=%s\n' "$key" "$live" >> "$work/revert"
        sysctl -w "$key=$value"
        [[ $(sysctl -n "$key") == "$value" ]] || return 1
    done < "$dir/revert"
    if [[ -f $dir/0 ]]; then
        temporary=$(mktemp "$dest.sentinel.XXXXXXXX")
        cp -a -- "$dir/0" "$temporary"
        mv -fT "$temporary" "$dest"
        temporary=''
        cmp -s "$dir/0" "$dest"
    else
        rm -- "$dest"
        [[ ! -e $dest ]] || return 1
    fi
    printf '%s\n' "$id" > "$work/source"
    printf '%s\n' "${work##*/}" > "$dir/restored"
}

recovery_admin() {
    local code
    code=$(declare -f recovery_digest private_store history_rows restore_plan) || return 1
    # shellcheck disable=SC2016
    admin_run /bin/bash -c "$code"$'\n''set -uo pipefail
export PATH=/usr/sbin:/usr/bin:/sbin:/bin LC_ALL=C
case $1 in
    history)
        list=$(history_rows history) || exit 1
        echo "${list:-No readable transaction history.}" ;;
    candidates) history_rows candidates ;;
    plan) restore_plan "$2" ;;
    *) exit 1 ;;
esac' sentinel "$@"
}

restore_menu() {
    local id status rows plan choice
    local -a options=()
    rows=$(recovery_admin candidates) || return 1
    while read -r id status; do
        [[ -n $id ]] || continue
        options+=("$((${#options[@]}/2+1))" "$id")
    done <<< "$rows"
    if (( ! ${#options[@]} )); then notice "No eligible sysctl backups."; return 0; fi
    choice=$(pick "Recovery" "Select a backup" "${options[@]}") || return 0
    [[ $choice =~ ^[1-9][0-9]?$ ]] || return 1
    id=${options[2*choice-1]}
    if ! plan=$(recovery_admin plan "$id"); then
        notice "Backup unavailable or settings changed. Inspect the files manually."; return 1
    fi
    confirm_change "Restore the prior file and live settings? This may weaken hardening."$'\n'"$plan" || return 0
    apply_change restore "$id" "$plan"
}
