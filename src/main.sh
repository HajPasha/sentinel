main() {
    menu_labels
    local rc
    if [[ ${1:-} == --lang ]]; then
        valid_language "${2:-}" || { echo 'Unsupported language.' >&2; return 2; }
        language=$2
        shift 2
    elif [[ $# == 0 || ${1:-} == --language ]]; then
        language_preference || :
    fi
    if [[ $language != en ]]; then export LC_CTYPE=C.UTF-8; fi
    if [[ ${1:-} == --module ]]; then
        [[ $# == 2 ]] || return 2
        module_run "$2"
        return
    fi
    if (( $# > 1 )) || [[ ${1-} == --config || ${1-} == --unattended || ${1-} == --dry-run ]]; then
        setup_cli "$@" && return 0
        rc=$?
        if (( rc == 2 )); then echo 'Use --config FILE [--dry-run | --unattended] or --setup --dry-run.' >&2; fi
        return "$rc"
    fi
    case ${1-} in
        --modules) module_list ;;
        --self-test) self_test ;;
        --config-example) config_example ;;
        --help|-h) usage ;;
        --version|-V) echo "$title" ;;
        --persian-preview|--persian-whiptail) persian_preview "$1" ;;
        --pulse) pulse_report ;;
        --weekly-report) weekly_report ;;
        --audit) audit_report ;;
        --logs) recovery_admin history ;;
        --network-info) network_report ;;
        --info)
            detect_system
            echo "$title"
            overview_text
            resource_text
            checks_text ;;
        ''|--language|--profiles|--setup|--swap|--dns|--mirrors|--ssh|--firewall|--security|--fail2ban|--network|--benchmark|--restore)
            if [[ -z ${TERM:-} || $TERM == dumb ]] || ! ( : </dev/tty ) 2>/dev/null; then
                echo "$need_tty" >&2
                return 1
            fi
            interactive "${1-}" </dev/tty >/dev/tty 2>&1 ;;
        *) usage >&2; return 2 ;;
    esac
}
main "$@"
