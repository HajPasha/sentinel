"""Run the actual root transaction functions in a disposable filesystem fixture.
No sudo, real package operations, network access or kernel changes.
"""
from pathlib import Path
import os
import subprocess
import tempfile

modules = """
source <(python3 scripts/catalog.py)
source src/core/messages.sh
source src/core/recovery.sh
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
stat() { if [[ $2 == %a || $2 == %h || $2 == %s ]]; then command stat "$@"; else echo 0:600:1; fi; }
dd() { if [[ $FAIL == interrupt ]]; then kill -TERM "$$"; fi; }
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
        if [[ $FAIL == restore_error && $2 == kernel.dmesg_restrict=0 ]]; then return 1; fi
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


def inspect_backup(action, backup=None, good=True):
    code = subprocess.check_output(["bash", "-c", modules +
        "declare -f recovery_digest private_store history_rows restore_plan"], text=True)
    for path in ("/etc/", "/var/backups/"):
        code = code.replace(path, str(root) + path)
    result = subprocess.run(["bash","-c", code + "\n" + stubs +
        '\nROOT=$1; FAIL=""; shift; "$@"', "test", root, action,
        backup.name if backup else "history"], text=True, capture_output=True)
    assert (result.returncode == 0) == good, (result.stderr, result.stdout)
    return result.stdout.strip()


def verified_backup(kind):
    items = [d for d in (root / "var/backups/sentinel").glob("*-" + kind + ".*")
             if (d/"status").read_text().strip() == "verified"]
    assert len(items) == 1
    return items[0]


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
    transaction("swap", "none", "2048", fail="interrupt")
    assert fst.read_text() == existing and not first.exists()
    assert swaps.read_text() == "/swapfile file 1024 0 -2\n"
    transaction("swap", "none", "65536", fail="space")
    assert fst.read_text() == existing and not first.exists()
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
    tuning = root/"etc/sysctl.d/99-zz-sentinel-swap.conf"
    managed = b"# Managed by Sentinel\nvm.swappiness = 60\n"
    for content in [b"", b"vm.swappiness = 60\n",
                    b"# admin note\nvm.swappiness = 60\nvm.dirty_ratio = 15\n",
                    managed + b"vm.dirty_ratio = 15\n", managed + b"\n",
                    managed + b"\0", managed.replace(b"60", b"201")]:
        tuning.write_bytes(content)
        transaction("tuning", "20", fail="unmanaged")
        assert tuning.read_bytes() == content and (root/"value").read_text() == "60\n"
    tuning.unlink()
    other = root/"other"
    other.write_bytes(managed)
    tuning.symlink_to(other)
    transaction("tuning", "20", "60", fail="linked")
    assert tuning.is_symlink() and other.read_bytes() == managed
    tuning.unlink()
    os.link(other, tuning)
    transaction("tuning", "20", fail="linked")
    assert tuning.samefile(other) and other.read_bytes() == managed
    tuning.unlink()
    transaction("tuning", "20")
    assert tuning.read_bytes() == managed.replace(b"60", b"20")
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
    # Restore a newly-created file, with tamper, stale-plan and live drift checks.
    backup = verified_backup("tuning")
    value = root / "value"
    plan = inspect_backup("restore_plan",backup)
    assert "vm.swappiness 20 -> 60" in plan
    transaction("restore",backup.name,plan+"x",fail="drift")
    value.write_text("21\n")
    inspect_backup("restore_plan",backup,False)
    value.write_text("20\n")
    (backup/"0").symlink_to(root/"value")
    inspect_backup("restore_plan",backup,False)
    (backup/"0").unlink()
    manifest = backup / "manifest"
    original = manifest.read_bytes()
    manifest.write_text("0\t/etc/shadow\n")
    inspect_backup("restore_plan",backup,False)
    manifest.write_bytes(original)
    transaction("restore",backup.name,plan)
    assert value.read_text() == "60\n"
    assert not (root/"etc/sysctl.d/99-zz-sentinel-swap.conf").exists()
    inspect_backup("restore_plan",backup,False)
    transaction("restore","../../",plan,fail="unsafe")
    # Reconfigure a dedicated file from this build and undo the change.
    tuning.write_bytes(managed)
    transaction("tuning", "25", "60")
    assert tuning.read_bytes() == managed.replace(b"60", b"25")
    again = next(p.parent for p in (root/"var/backups/sentinel").glob("*-tuning.*/0")
                 if p.read_bytes() == managed)
    transaction("restore",again.name,inspect_backup("restore_plan",again))
    assert tuning.read_bytes() == managed and value.read_text() == "60\n"
    print("Swappiness conflict refusal, managed update and byte-exact restore passed")
    # Restore the previous file and simulate a mid-restore failure.
    kernel_backup = verified_backup("kernel")
    plan = inspect_backup("restore_plan",kernel_backup)
    transaction("restore",kernel_backup.name,plan,fail="restore_error")
    assert kptr.read_text() == "2\n" and dmesg.read_text() == "1\n" and kernel.exists()
    transaction("restore",kernel_backup.name,plan)
    assert kptr.read_text() == dmesg.read_text() == "0\n" and not kernel.exists()
    net = next(d.parent for d in (root/"var/backups/sentinel").glob("*-network.*/0")
               if (d.parent/"status").read_text().strip()=="verified")
    plan = inspect_backup("restore_plan",net)
    copy = net/"0"
    content = copy.read_bytes()
    copy.write_text("corrupted\n")
    inspect_backup("restore_plan",net,False)
    copy.write_bytes(content)
    transaction("restore",net.name,plan)
    assert config.read_bytes() == content and tcp.read_text() == "bbr\n"
    (backup/"status").write_text("password=needle\n")
    history = inspect_backup("history_rows")
    assert "needle" not in history and "incomplete" in history and "restore." in history
    print("Restore integrity, rollback, stale state and history tests passed")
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
