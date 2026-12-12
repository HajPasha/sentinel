main() {
    menu_labels
    if (( $# > 1 )); then usage >&2; return 2; fi
    case ${1-} in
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
        ''|--setup|--swap|--dns|--mirrors|--ssh|--firewall|--security|--fail2ban|--network|--benchmark|--restore)
            if [[ -z ${TERM:-} || $TERM == dumb ]] || ! ( : </dev/tty ) 2>/dev/null; then
                echo "$need_tty" >&2
                return 1
            fi
            interactive "${1-}" </dev/tty >/dev/tty 2>&1 ;;
        *) usage >&2; return 2 ;;
    esac
}
main "$@"
