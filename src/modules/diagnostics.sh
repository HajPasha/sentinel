# Single-purpose, bounded probes. No automatic requests or benchmark uploads.
diagnostic_plan() {
    case $1 in
        cpu) echo 'SHA-256 on 64 MiB total, one CPU thread, 1 MiB input buffer.' ;;
        ram) echo 'Copy 8 MiB 16 times using two 8 MiB buffers.' ;;
        disk) echo 'Write and sync one 16 MiB temporary file in /var/tmp. Requires 128 MiB free. Interruption can leave a file.' ;;
        ping) echo 'Send up to four ICMP echo requests to 1.1.1.1. This discloses your source IP.' ;;
        dns) echo 'Resolve example.org once using the system resolver. It may use cached data or contact configured DNS services.' ;;
        download) echo 'Request https://speed.cloudflare.com/__down?bytes=1048576 once via HTTPS. Read up to 1 MiB of body data plus protocol overhead. Shares your IP and uses system DNS.' ;;
        *) return 1 ;;
    esac
}

diagnostic_run() {
    if [[ $1 == ping ]]; then
        LC_ALL=C timeout -k 1 10 ping -n -c 4 -w 8 -W 2 1.1.1.1
        return
    fi
    timeout -k 1 10 /usr/bin/python3 -I - "$1" <<'PY'
import hashlib, http.client, os, shutil, socket, sys, tempfile
from time import perf_counter as clock

test = sys.argv[1]
mib = 1024**2
try:
    if test == "cpu":
        block = bytes(mib)
        start = clock()
        for _ in range(64):
            hashlib.sha256(block).digest()
        size, label = 64, "SHA-256"
    elif test == "ram":
        source, dest = bytearray(b"1") * (8*mib), bytearray(8*mib)
        start = clock()
        for _ in range(16):
            dest[:] = source
        size, label = 128, "RAM copy"
    elif test == "disk":
        if shutil.disk_usage("/var/tmp").free < 128*mib:
            sys.exit("Skipped. Less than 128 MiB free in /var/tmp.")
        block = os.urandom(mib)
        with tempfile.TemporaryFile(dir="/var/tmp") as tmp:
            start = clock()
            for _ in range(16):
                tmp.write(block)
            tmp.flush()
            os.fsync(tmp.fileno())
            size, label = 16, "Write + sync"
    elif test == "dns":
        start = clock()
        answers = socket.getaddrinfo("example.org.", 443, type=socket.SOCK_STREAM)
        if not answers:
            sys.exit("No addresses returned.")
        print(f"System lookup for example.org took {(clock()-start)*1000:.1f} ms")
        sys.exit(0)
    elif test == "download":
        conn = http.client.HTTPSConnection("speed.cloudflare.com", timeout=6)
        start = clock()
        try:
            conn.request("GET", "/__down?bytes=1048576")
            response = conn.getresponse()
            if response.status != 200 or response.getheader("Content-Encoding","identity") != "identity":
                sys.exit("Unexpected response from speed.cloudflare.com.")
            if response.getheader("Content-Length",str(mib)) != str(mib):
                sys.exit("Unexpected sample size.")
            if len(response.read(mib)) != mib:
                sys.exit("Incomplete sample.")
        finally:
            conn.close()
        size, label = 1, "HTTPS sample including setup"
    else:
        sys.exit("Unknown diagnostic.")
    elapsed = clock() - start
    print(f"{label}\n{size} MiB in {elapsed:.3f} s\n{size/elapsed:.2f} MiB/s")
except (OSError, http.client.HTTPException, MemoryError) as exc:
    sys.exit(f"Test failed ({type(exc).__name__}).")
PY
}

diagnostic_menu() {
    local test plan result
    test=$(pick "Diagnostics" "Choose one test" cpu "CPU hashing" ram "RAM copy" disk "Disk write" \
        ping "Latency + loss" dns "DNS timing" download "HTTPS sample") || return 0
    plan=$(diagnostic_plan "$test") || return 1
    if ! command -v timeout >/dev/null ||
        { [[ $test == ping ]] && ! command -v ping >/dev/null; } ||
        { [[ $test != ping ]] && [[ ! -x /usr/bin/python3 ]]; }; then
        notice "Missing prerequisite. Tests require timeout and either ping or Python 3."; return 0
    fi
    ui_dialog --title "Review test" --scrolltext --msgbox "$plan"$'\n'"10 second timeout. This may affect active workloads." "$height" "$width" &&
        ui_dialog --title "Diagnostics" --defaultno --yesno "Run this test now?" "$height" "$width" || return 0
    if result=$(diagnostic_run "$test" 2>&1); then notice "$result"
    else notice "Test failed or timed out."$'\n'"$result"; return 1; fi
}
