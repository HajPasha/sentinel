"""Run the actual root transaction functions in a disposable filesystem fixture.
No sudo, real package operations, network access or kernel changes.
"""
from pathlib import Path
import subprocess
import tempfile

modules = """
source src/core/changes.sh
source src/core/protection.sh
source src/modules/security.sh
source src/modules/network.sh
source src/modules/mirrors.sh
source src/modules/dns.sh
source src/modules/swap.sh
"""
stubs = r'''
findmnt() { if [[ $1 == -no ]]; then echo ext4; else [[ $FAIL != verify ]]; fi; }
df() { printf 'Avail\n10000\n'; }
stat() { echo 0:600:1; }
dd() { :; }
mkswap() { :; }
swapon() { echo "$1 file 1024 0 -2" >> "$ROOT/proc/swaps"; }
swapoff() {
    if [[ $FAIL == busy && $1 == "$ROOT/sentinel.swap" ]]; then return 1; fi
    grep -v "^$1 " "$ROOT/proc/swaps" > "$ROOT/proc/tmp" || :
    mv "$ROOT/proc/tmp" "$ROOT/proc/swaps"
}
systemctl() { :; }
apt-get() { [[ $FAIL != apt ]]; }
resolved_stub() { return 0; }
resolvectl() { echo 'Global: 1.1.1.1'; }
timeout() { [[ $FAIL != lookup ]]; }
modinfo() { [[ $1 == tcp_bbr || $1 == sch_fq ]]; }
modprobe() {
    [[ $1 == --use-blacklist ]] || return 1
    if [[ $2 == tcp_bbr ]]; then echo "reno cubic bbr" > "$ROOT/net.ipv4.tcp_available_congestion_control"; fi
}
sysctl() {
    local key=${2%%=*}
    if [[ $key == vm.swappiness ]]; then key=value; fi
    if [[ $1 == -n ]]; then
        [[ -s $ROOT/$key ]] && cat "$ROOT/$key"
    else
        if [[ $FAIL == denied && $2 == kernel.dmesg_restrict=1 ]]; then return 1; fi
        echo "${2#*=}" > "$ROOT/$key"
        if [[ $FAIL == misread && $2 == net.ipv4.tcp_congestion_control=bbr ]]; then
            echo "unexpected" > "$ROOT/$key"
        fi
    fi
}
'''


def transaction(task, *args, fail=""):
    code = subprocess.check_output(["bash", "-c", modules + 'change_script "$1"', "test", task], text=True)
    for path in ("/etc/", "/run/", "/var/backups/", "/proc/", "/sentinel.swap", "/sentinel-alt.swap"):
        code = code.replace(path, str(root) + path)
    assert "/run/sentinel.lock" in code and str(root) in code
    # Running as root is unnecessary even in CI.
    invocation = code + "\n" + stubs + '\nROOT=$1; FAIL=$2; shift 2; change_start "$@"'
    result = subprocess.run(["bash", "-c", invocation, "test", root, fail, task, *args],
                            text=True, capture_output=True)
    assert (result.returncode != 0) == bool(fail), (task, result.stdout, result.stderr)
    if fail:
        assert "Restoring changed settings" in result.stderr, result.stderr


with tempfile.TemporaryDirectory() as tmp:
    root = Path(tmp)
    for d in ("run", "etc/apt/sources.list.d", "etc/sysctl.d", "proc", "var/backups"):
        (root / d).mkdir(parents=True)
    (root / "proc/meminfo").write_text("MemAvailable: 999999 kB\n")
    fst = root / "etc/fstab"
    swaps = root / "proc/swaps"
    existing = "/swapfile none swap sw 0 0\n"
    fst.write_text(existing)
    swaps.write_text("/swapfile file 1024 0 -2\n")
    first = root / "sentinel.swap"
    second = root / "sentinel-alt.swap"
    transaction("swap", "none", "2048", fail="verify")
    assert fst.read_text() == existing and not first.exists()
    transaction("swap", "none", "2048")
    assert first.exists() and str(first) in fst.read_text()
    transaction("swap", first, "4096", fail="busy")
    assert first.exists() and not second.exists() and str(first) in fst.read_text()
    transaction("swap", first, "4096")
    assert second.exists() and not first.exists() and str(second) in fst.read_text()
    transaction("swap", second, "remove")
    assert fst.read_text() == existing and swaps.read_text() == "/swapfile file 1024 0 -2\n"
    (root / "value").write_text("60\n")
    transaction("tuning", "20")
    assert (root / "value").read_text() == "20\n"
    kptr = root / "kernel.kptr_restrict"
    dmesg = root / "kernel.dmesg_restrict"
    kernel = root / "etc/sysctl.d/99-zz-sentinel-security.conf"
    for flag in (kptr, dmesg):
        flag.write_text("0\n")
    plan = "kernel.kptr_restrict 0 2\nkernel.dmesg_restrict 0 1"
    transaction("kernel", plan, fail="denied")
    assert not kernel.exists() and kptr.read_text() == "0\n"
    transaction("kernel", plan)
    assert kptr.read_text() == "2\n" and dmesg.read_text() == "1\n"
    saved = kernel.read_bytes()
    transaction("kernel", plan, fail="stale")
    assert kernel.read_bytes() == saved
    tcp = root / "net.ipv4.tcp_congestion_control"
    available = root / "net.ipv4.tcp_available_congestion_control"
    tcp.write_text("cubic\n")
    available.write_text("reno cubic\n")
    config = root / "etc/sysctl.d/99-zz-sentinel-tcp.conf"
    transaction("network", "tcp", "bbr", "cubic", "ready", fail="changed")
    assert available.read_text() == "reno cubic\n"
    transaction("network", "tcp", "bbr", "cubic", "tcp_bbr", fail="misread")
    assert tcp.read_text() == "cubic\n" and not config.exists()
    config.write_text("# custom\n")
    transaction("network", "tcp", "bbr", "cubic", "ready", fail="unmanaged")
    assert config.read_text() == "# custom\n" and tcp.read_text() == "cubic\n"
    config.unlink()
    transaction("network", "tcp", "bbr", "cubic", "ready")
    assert tcp.read_text() == "bbr\n" and " = bbr" in config.read_text()
    transaction("network", "tcp", "bbr", "cubic", "ready", fail="stale")
    transaction("network", "tcp", "cubic", "bbr", "ready")
    assert tcp.read_text() == "cubic\n"
    queue = root / "net.core.default_qdisc"
    queue.write_text("fq_codel\n")
    transaction("network", "queue", "random", "fq_codel", "ready", fail="unknown")
    assert queue.read_text() == "fq_codel\n"
    dns = root / "etc/systemd/resolved.conf.d/90-sentinel.conf"
    transaction("resolver", "1.1.1.1", fail="lookup")
    assert not dns.exists()
    transaction("resolver", "1.1.1.1")
    assert "DNS=1.1.1.1" in dns.read_text()
    transaction("resolver", "reset")
    assert not dns.exists()
    apt = root / "etc/apt/sources.list.d/os.sources"
    base = "Types: deb\nURIs: http://archive.ubuntu.com/ubuntu\nSuites: noble noble-updates\n"
    mixed = base.replace("noble-updates", "noble-security")
    apt.write_text(base + "\n" + mixed)
    legacy = root / "etc/apt/sources.list"
    security = "deb http://archive.ubuntu.com/ubuntu noble-security main\n"
    legacy.write_text("deb [arch=amd64] http://archive.ubuntu.com/ubuntu noble main\n" + security)
    old = legacy.read_text()
    untouched = root / "etc/apt/sources.list.d/other.list"
    untouched.write_text(old)
    url = "https://mirror.iranserver.com/ubuntu"
    args = ("mirror", url, "ubuntu", "noble", f"{apt}\n{legacy}\n")
    transaction(*args, fail="apt")
    assert apt.read_text() == base + "\n" + mixed and legacy.read_text() == old
    transaction(*args)
    assert apt.read_text() == base.replace("http://archive.ubuntu.com/ubuntu", url) + "\n" + mixed
    assert legacy.read_text() == f"deb [arch=amd64] {url} noble main\n" + security
    assert untouched.read_text() == old

print("Kernel, swap lifecycle, rollback, DNS, Deb822 and legacy APT transaction tests passed")
