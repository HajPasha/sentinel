valid_admin_name() {
    [[ $1 =~ ^[a-z][a-z0-9_-]{0,30}$ && $1 != root ]]
}

sudo_member() {
    valid_admin_name "$1" && grep -q "^$1:" /etc/passwd &&
        [[ $(id -u "$1") -ge 1000 ]] &&
        id -nG "$1" | tr ' ' '\n' | grep -Fx sudo >/dev/null
}

admin_name() {
    local name
    name=$(ui_dialog --title "Administrator" --inputbox "Local non-root username" \
        "$height" "$width" 3>&1 1>&2 2>&3) || return 1
    if ! valid_admin_name "$name"; then notice "Invalid administrator name." >&2; return 1; fi
    printf '%s' "$name"
}

create_admin() {
    local name
    name=$(admin_name) || return 0
    if getent passwd "$name" >/dev/null; then
        notice "Account exists. Existing accounts are never promoted automatically."; return 1
    fi
    confirm_change "Create $name with a home directory and full sudo privileges? Enter its local password when adduser prompts. This separate account is retained if an SSH trial expires." || return 0
    if admin_run adduser "$name" && admin_run usermod -aG sudo "$name" && sudo_member "$name"; then
        notice "Created $name. Add a public key, then test login and sudo in another session."
    else
        notice "Creation incomplete. Check the account and group before retrying."; return 1
    fi
}

# Accept a plain public key only. Never strip restrictions from an authorized_keys entry.
plain_key() {
    local kind blob _ bits fingerprint rest
    [[ $1 != *$'\n'* && ${#1} -lt 16384 ]] || return 1
    read -r kind blob _ <<< "$1"
    case $kind in
        ssh-ed25519|ssh-rsa|ecdsa-sha2-nistp256|ecdsa-sha2-nistp384|ecdsa-sha2-nistp521|sk-ssh-ed25519@openssh.com|sk-ecdsa-sha2-nistp256@openssh.com) ;;
        *) return 1 ;;
    esac
    [[ $blob =~ ^[A-Za-z0-9+/]+=*$ ]] || return 1
    read -r bits fingerprint rest < <(ssh-keygen -l -E sha256 -f - <<< "$kind $blob" 2>/dev/null) || return 1
    [[ $fingerprint == SHA256:* ]] || return 1
    if [[ $kind == ssh-rsa && $bits -lt 2048 ]]; then return 1; fi
    printf '%s %s %s\n' "$fingerprint" "$kind" "$blob"
}

# Execute as the account owner, never as root in a user-writable directory.
append_public_key() {
    local home=$1 kind=$2 blob=$3 fp=$4
    umask 077
    cd "$home" || return 1
    [[ ! -L .ssh ]] || return 1
    mkdir -p .ssh || return 1
    chmod 700 .ssh || return 1
    cd .ssh || return 1
    exec 8<. || return 1
    flock -n 8 || return 1
    [[ ! -L authorized_keys && ( ! -e authorized_keys || -f authorized_keys ) ]] || return 1
    if [[ -s authorized_keys ]]; then
        if grep -Fq -- "$blob" authorized_keys; then echo duplicate; return 0; fi
        cp -p authorized_keys "authorized_keys.sentinel.$(date +%s%N)" || return 1
    fi
    printf '\n%s %s sentinel-%s\n' "$kind" "$blob" "$fp" >> authorized_keys || return 1
    chmod 600 authorized_keys || return 1
    echo installed
}

install_key() {
    local name source_id account raw line parsed fingerprint kind blob i choice home result
    local -a keys=() choices=()
    name=$(admin_name) || return 0
    sudo_member "$name" || { notice "Select a local sudo group member."; return 1; }
    home=$(getent passwd "$name" | cut -d: -f6)
    source_id=$(pick "Public key" "Source" paste "Paste one key" local "Local account" github "GitHub profile") || return 0
    case $source_id in
        paste)
            translate_text "Paste ONE public key (.pub) only. Never paste a private key."
            IFS= read -r raw || return 1 ;;
        local)
            account=$(ui_dialog --inputbox "Source user (e.g. root)" "$height" "$width" 3>&1 1>&2 2>&3) || return 0
            [[ $account == root ]] || valid_admin_name "$account" || return 1
            grep -q "^$account:" /etc/passwd || return 1
            raw=$(admin_run runuser -u "$account" -- head -c 262145 \
                "$(getent passwd "$account" | cut -d: -f6)/.ssh/authorized_keys") || return 1 ;;
        github)
            account=$(ui_dialog --inputbox "GitHub username" "$height" "$width" 3>&1 1>&2 2>&3) || return 0
            [[ $account =~ ^[A-Za-z0-9][A-Za-z0-9-]{0,38}$ ]] || { notice "Invalid GitHub username."; return 1; }
            ensure_tool curl curl || return 1
            raw=$(curl -q -fsS --proto '=https' --max-filesize 262144 --max-time 20 \
                "https://github.com/$account.keys") || { notice "GitHub key download failed."; return 1; } ;;
        *) return 1 ;;
    esac
    (( ${#raw} <= 262144 )) || return 1
    while IFS= read -r line; do
        parsed=$(plain_key "$line") || continue
        read -r fingerprint kind blob <<< "$parsed"
        keys+=("$parsed")
        choices+=("${#keys[@]}" "$kind ${fingerprint:7:10}")
    done <<< "$raw"
    (( ${#keys[@]} )) || { notice "No valid plain public keys. Restricted entries are skipped."; return 1; }
    choice=$(pick "Public keys" "Choose one fingerprint" "${choices[@]}") || return 0
    i=$((choice-1))
    read -r fingerprint kind blob <<< "${keys[i]}"
    confirm_change "Grant SSH access to sudo account $name via $kind? Compare this full fingerprint independently: $fingerprint. Existing keys stay in place." || return 0
    result=$(admin_run runuser -u "$name" -- /bin/bash -c \
        "$(declare -f append_public_key)"$'\n''append_public_key "$@"' sentinel "$home" "$kind" "$blob" "$fingerprint") ||
        { notice "Could not write authorized_keys. Check ownership."; return 1; }
    notice "Key $result for $name. Test a new SSH session with this key and run sudo -v before hardening."
}
