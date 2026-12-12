main() {
    menu_labels
    if (( $# > 1 )); then usage >&2; return 2; fi
    case ${1-} in
        --help|-h) usage ;;
        --version|-V) echo "$title" ;;
        --info)
            detect_system
            echo "$title"
            overview_text
            resource_text
            checks_text ;;
        ''|--setup)
            if [[ -z ${TERM:-} || $TERM == dumb ]] || ! ( : </dev/tty ) 2>/dev/null; then
                echo "$need_tty" >&2
                return 1
            fi
            if ! command -v whiptail >/dev/null; then echo "$missing" >&2; return 1; fi
            interactive "${1-}" </dev/tty >/dev/tty 2>&1 ;;
        *) usage >&2; return 2 ;;
    esac
}
main "$@"
