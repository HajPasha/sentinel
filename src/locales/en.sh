# English strings for the terminal and plain-text views.
usage() {
    printf 'Sentinel %s | Server overview and guided setup\n' "$VERSION"
    printf '%s\n' 'Usage: sentinel.sh [--modules | --module ID | --setup | --swap | --dns | --mirrors | --ssh | --firewall | --security | --fail2ban | --network | --network-info | --benchmark | --persian-preview | --persian-whiptail | --audit | --pulse | --weekly-report | --logs | --restore | --self-test | --info | --version | --help]' \
        '       sentinel.sh [--lang en|fa] [--language | --profiles | interactive option]' \
        '       sentinel.sh --config FILE [--dry-run | --unattended | --export-profile NEWFILE]' \
        '       sentinel.sh --setup --dry-run | --config-example' \
        'Config files default to preview. Only --unattended applies a config.' \
        'Without options, open the menu. Interactive runs install Whiptail via APT if missing.' \
        'Use --info for plain text, including over a pipe.'
}

menu_labels() {
    title="Sentinel $VERSION"
    exit_label='Exit'
    back_label='Back'
    overview='System overview'
    resources='Memory and disk'
    readiness='Setup checks'
    intro='Choose a task'
    small='Enlarge the terminal to 36 columns by 14 rows or use --info.'
    need_tty='Interactive mode needs a terminal. Use --info for plain text.'
}

overview_text() {
    printf '%s\n' "Host: $host" "OS: $os" "Kernel: $kernel" "Architecture: $arch" \
        "Virtualization: $virt" "CPU threads: $cpus" "Timezone: $zone"
}

resource_text() {
    printf '%s\n' "RAM total: $ram MiB" "RAM available: $available MiB" \
        "Swap total: $swap MiB" "Swap free: $swap_free MiB" \
        "Root filesystem: $fs" "Root size: $disk MiB" "Root free: $free_disk MiB"
}

checks_text() {
    printf '%s\n' "Target OS and CPU: $target" "Reboot marker: $reboot" \
        "Swap active: $active" "Whiptail: $dialog_status" \
        "SSH service: $ssh_state" "SSH socket: $socket_state" \
        "UFW package: $ufw_status" "Docker client: $docker_status"
}
