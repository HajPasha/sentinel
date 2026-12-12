# Reports never run an audit, contact a feed or print raw log text.
weekly_report() {
    if [[ ! -x /usr/bin/python3 ]]; then echo "Package history unavailable (Python 3 missing)"; return; fi
    timeout -k 1 8 /usr/bin/python3 -I - <<'PY'
import datetime, gzip, pathlib, time, zlib
now = time.time()
start = now - 7*86400
entries = set()
seen = covered = partial = False
budget = 32*1024*1024
for suffix in ["", ".1"] + [f".{i}.gz" for i in range(1, 13)]:
    path = pathlib.Path("/var/log/dpkg.log" + suffix)
    if not path.is_file() or path.is_symlink():
        continue
    try:
        with (gzip.open if suffix.endswith(".gz") else open)(path, "rb") as stream:
            while budget > 0:
                row = stream.readline(4097)
                if not row:
                    break
                budget -= len(row)
                if len(row) > 4096:
                    partial = True
                    break
                parts = row.split()
                if len(parts) < 3:
                    partial = True
                    continue
                try:
                    ts = datetime.datetime.fromisoformat(row[:19].decode("ascii")).timestamp()
                except (ValueError, OverflowError):
                    partial = True
                    continue
                seen = True
                if ts <= start:
                    covered = True
                if start <= ts <= now and parts[2] == b"upgrade":
                    if len(parts) == 6 and len(entries) < 50000:
                        entries.add(tuple(parts))
                    else:
                        partial = True
    except (OSError, EOFError, zlib.error):
        partial = True
    if budget <= 0:
        partial = True
        break
if not seen:
    print("7-day dpkg history unavailable")
else:
    coverage = "partial history" if partial or not covered else "observed logs"
    print(f"7-day dpkg upgrade events: {len(entries)} ({coverage})")
PY
}

pulse_report() {
    local failed
    detect_system
    printf '%s\n' "Sentinel Pulse | local snapshot" "RAM available: $available / $ram MiB" \
        "Root free: $free_disk / $disk MiB" "Reboot marker: $reboot"
    if failed=$(systemctl list-units --state=failed --type=service --no-legend --no-pager --plain 2>/dev/null); then
        printf 'Failed services: %s\n' "$(awk 'NF{n++} END{print n+0}' <<<"$failed")"
    else echo 'Failed services: unknown'; fi
    weekly_report 2>/dev/null || echo '7-day dpkg history unavailable'
}

lynis_summary() {
    local report=/var/log/lynis-report.dat
    if [[ ! -f $report || ! -r $report || -L $report ]]; then
        echo 'Lynis report unavailable. Check permissions or run Lynis separately.'
        return
    fi
    LC_ALL=C awk -F '[=|]' '
        $1=="report_datetime_start" && $2 ~ /^[0-9 :-]+$/ { date=substr($2,1,19) }
        $1=="hardening_index" && $2 ~ /^[0-9]+$/ && $2+0<=100 { score=$2+0 }
        $1=="warning[]" || $1=="suggestion[]" {
            if ($1=="warning[]") { w++; if ($2 ~ /^[A-Z]+-[0-9]+$/ && length($2)<=16 && w<=10) ids=ids " " $2 }
            else s++
        }
        END {
            if (date=="" && score=="" && !w && !s) {print "Lynis report unavailable or invalid"; exit}
            print "Saved Lynis scan: " (date==""?"unknown date":date)
            print "Hardening index: " (score==""?"unknown":score)
            print "Recorded warnings: " w+0 ids
            print "Recorded suggestions: " s+0
        }' "$report"
}

audit_report() {
    local unit flag
    pulse_report
    printf '%s\n' "SSH service: $ssh_state" "SSH socket: $socket_state" "UFW package: $ufw_status"
    for unit in fail2ban.service apt-daily-upgrade.timer auditd.service; do
        printf '%s: %s\n' "$unit" "$(unit_state "$unit")"
    done
    flag=unknown
    if [[ -r /sys/module/apparmor/parameters/enabled ]]; then
        case $(cat /sys/module/apparmor/parameters/enabled) in Y) flag=enabled ;; N) flag=disabled ;; esac
    fi
    printf 'AppArmor kernel flag: %s\n' "$flag"
    lynis_summary
}

audit_menu() {
    local action
    action=$(pick "Audit" "Local reports" pulse "Pulse summary" audit "Audit + Lynis" \
        logs "Change history" restore "Restore setting") || return 0
    case $action in
        pulse) notice "$(pulse_report)" ;;
        audit) notice "$(audit_report)" ;;
        logs) notice "$(recovery_admin history)" ;;
        restore) restore_menu ;;
    esac
}
