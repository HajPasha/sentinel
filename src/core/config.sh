# Read a bounded snapshot from one descriptor. The grammar is intentionally
# smaller than general INI. No expansions, interpolation or arbitrary keys.
config_read() {
    local LC_ALL=C path=$1 mode=$2 data='' size owner perms section=no schema='' memory=''
    local line key value number=0 fd meta pid=$BASHPID
    [[ -f $path && -r $path && ! -L $path ]] || {
        echo 'Config must be a readable regular file, without a symlink.' >&2; return 2
    }
    exec {fd}<"$path" || return 2
    meta=$(stat -Lc '%s %u %a' "/proc/$pid/fd/$fd") || { exec {fd}<&-; return 2; }
    read -r size owner perms <<< "$meta"
    if [[ $mode == apply ]] &&
        { [[ $owner != "$EUID" && $owner != 0 && $owner != "${SUDO_UID:-}" ]] || (( (8#$perms & 022) != 0 )); }; then
        exec {fd}<&-
        echo 'Apply requires a config owned by root or the sudo caller, without group or other write access.' >&2
        return 2
    fi
    if (( size == 0 || size > 16384 )) ||
        IFS= read -r -d '' -n 16385 data <&"$fd" || (( ${#data} != size )); then
        exec {fd}<&-
        echo 'Expected a complete text file of 1 to 16384 bytes without NULs.' >&2
        return 2
    fi
    exec {fd}<&-
    while IFS= read -r line || [[ -n $line ]]; do
        ((number+=1))
        line=${line%$'\r'}
        if [[ $line =~ ^[[:blank:]]*([#\;].*)?$ ]]; then continue; fi
        if [[ $section == no && $line =~ ^[[:blank:]]*\[setup\][[:blank:]]*$ ]]; then
            section=yes
            continue
        fi
        if [[ $section != yes || ! $line =~ ^[[:blank:]]*([a-z]+)[[:blank:]]*=[[:blank:]]*([A-Za-z0-9_+/-]+)[[:blank:]]*$ ]]; then
            echo "Invalid config syntax or section on line $number." >&2; return 2
        fi
        key=${BASH_REMATCH[1]}
        value=${BASH_REMATCH[2]}
        case $key in
            version) if [[ -z $schema && $value == 1 ]]; then schema=$value; continue; fi ;;
            swappiness)
                if [[ -z $memory && $value =~ ^(keep|0|[1-9][0-9]?|1[0-9][0-9]|200)$ ]]; then
                    memory=$value; continue
                fi ;;
            apt) if [[ -z $requested_apt ]]; then requested_apt=$value; continue; fi ;;
            tools) if [[ -z $group ]]; then group=$value; continue; fi ;;
            timezone) if [[ -z $requested_tz ]]; then requested_tz=$value; continue; fi ;;
        esac
        echo "Unknown or duplicate key on line $number." >&2; return 2
    done <<< "$data"
    if [[ -n $memory && $schema != 1 ]]; then echo "Missing profile version." >&2; return 2; fi
    profile_swap=${memory:-keep}
    if [[ -z $requested_apt || -z $group || -z $requested_tz ]]; then
        echo 'The [setup] section requires apt, tools and timezone.' >&2
        return 2
    fi
}

config_setup() {
    local profile_swap=keep profile_review profile_live out=${3:-}
    local path=$1 mode=$2 requested_apt='' group='' requested_tz='' apt_mode tz plan
    local -a packages=()
    config_read "$path" "$mode" || return 2
    detect_system
    profile_plan || return $?
    if [[ $mode == export ]]; then
        profile_write "$out" || { echo 'Cannot export. Use a new filename in a trusted directory.' >&2; return 1; }
        echo 'Profile saved. No server settings changed.'
        return 0
    fi
    printf '%s\n' "$profile_review"
    if [[ $mode == preview ]]; then
        echo 'Dry run. No changes applied.'
        return 0
    fi
    if [[ $profile_swap != keep ]]; then
        echo 'Swappiness requires --profiles and interactive confirmation.' >&2; return 2
    fi
    if [[ $apt_mode == keep && $tz == keep ]]; then return 0; fi
    if (( EUID != 0 )); then
        echo 'Unattended changes require root. Run the reviewed script with sudo.' >&2
        return 1
    fi
    setup_dispatch batch </dev/null
}

setup_cli() {
    local path='' out='' setup=no dry=no apply=no mode=preview
    while (( $# )); do
        case $1 in
            --export-profile)
                if [[ -n $out || -z ${2-} || $2 == -* ]]; then return 2; fi
                out=$2
                shift ;;
            --config)
                if [[ -n $path || -z ${2-} || $2 == -* ]]; then return 2; fi
                path=$2
                shift ;;
            --dry-run) [[ $dry == no ]] || return 2; dry=yes ;;
            --unattended) [[ $apply == no ]] || return 2; apply=yes ;;
            --setup) [[ $setup == no ]] || return 2; setup=yes ;;
            *) return 2 ;;
        esac
        shift
    done
    if [[ -n $out ]]; then
        [[ $dry == no && $apply == no && $setup == no && -n $path ]] || return 2
        mode='export'
    fi
    if [[ $apply == yes ]]; then
        [[ $dry == no && -n $path ]] || return 2
        mode=apply
    fi
    if [[ -n $path ]]; then
        config_setup "$path" "$mode" "$out"
    elif [[ $dry == yes && $setup == yes ]]; then
        setup_preview_tty
    else return 2; fi
}

setup_preview_tty() {
    local width height
    if [[ -z ${TERM:-} || $TERM == dumb ]] || ! ( : </dev/tty ) 2>/dev/null; then
        echo "$need_tty" >&2; return 1
    fi
    if [[ $language == en ]] && ! command -v whiptail >/dev/null; then
        echo 'Whiptail missing. Use --config FILE --dry-run for a text preview.' >&2
        return 1
    fi
    screen_size </dev/tty || { echo "$small" >&2; return 1; }
    terminal_colors
    detect_system
    guided_setup preview </dev/tty >/dev/tty 2>&1
}
