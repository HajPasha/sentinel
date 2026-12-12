"""Real loopback SSH using disposable keys and a private sshd_config.

By default run without sudo and emulate systemd locally. The dedicated GitHub
runner job uses the real root monitor, sudo identity and a shortened systemd timer.
"""
import getpass
import os
from pathlib import Path
import shlex
import shutil
import signal
import socket
import subprocess as sp
import tempfile
import time

live = os.getenv("SENTINEL_TEST_SYSTEMD") == "1"
if live:
    assert os.getenv("RUNNER_ENVIRONMENT") == "github-hosted"
assert os.geteuid() != 0
user = getpass.getuser()
sudo = ["sudo", "-n"] if live else []
sshd = "/usr/sbin/sshd"


def port():
    with socket.socket() as sock:
        sock.bind(("127.0.0.1", 0))
        return sock.getsockname()[1]


def wait_until(check, seconds=6):
    deadline = time.monotonic() + seconds
    while time.monotonic() < deadline:
        if check():
            return
        time.sleep(0.1)
    raise RuntimeError("Timed out waiting for fixture")


def run(args, **kw):
    return sp.run(args, check=True, timeout=25, text=True, **kw)


def fixture_code():
    functions = run(["bash", "-c", """
        source <(python3 scripts/catalog.py)
        source src/core/messages.sh
        source src/core/changes.sh
        source src/modules/users.sh
        source src/core/ssh-guard.sh
        source src/modules/ssh.sh
        admin_run() { printf '%s' "$3"; }
        ssh_admin
    """], capture_output=True).stdout
    assert "ssh_policy_entry" in functions
    # Keep ALL managed paths in the disposable fixture, including the lock.
    for path in ("/etc/ssh/", "/var/backups/", "/etc/pam.d/", "/etc/systemd/", "/run/sentinel-ssh.lock"):
        functions = functions.replace(path, str(root) + path)
    assert "/etc/ssh/sshd_config" in functions
    functions = functions.replace("300s", "15s").replace("ssh.service", "dummy.service")
    functions = functions.replace("declare -f ssh_policy_entry", "declare -f systemctl sshd ssh_policy_entry")
    stubs = """
sshd() { /usr/sbin/sshd -f ROOT/etc/ssh/sshd_config "$@"; }
systemctl() {
    case "$*" in
        'is-active --quiet dummy.service') return 0 ;;
        'is-active --quiet ssh.socket') return 1 ;;
        'reload dummy.service') kill -HUP "$(cat ROOT/daemon.pid)"; sleep .3 ;;
        *sentinel-ssh-*.timer*) TIMER ;;
        *) echo "Unexpected systemctl: $*" >&2; return 1 ;;
    esac
}
""".replace("ROOT", str(root)).replace("TIMER", 'command systemctl "$@"' if live else "return 0")
    if live:
        # Hosted runners can get sudo directly via sudoers rather than the sudo group.
        run(["sudo", "-n", "true"])
        stubs += 'sudo_member() { [[ $1 == runner ]]; }\n'
        stubs += """set -E
trap 'echo "Fixture error: ${FUNCNAME[*]} at $LINENO, $BASH_COMMAND" >&2' ERR
"""
    if not live:
        # Non-root daemon in local development. No privileged operations here.
        functions = functions.replace("$owner == 0", f"$owner == {os.geteuid()}")
        stubs += "sudo_member() { return 0; }\nsystemd-run() { return 0; }\n"
    return functions.replace('ssh_policy_entry "$@"', stubs + '\nssh_policy_entry "$@"')


def client_args(p, command):
    return ["ssh", "-F", "/dev/null", "-o", "BatchMode=yes", "-o", "ConnectTimeout=3",
                   "-o", "StrictHostKeyChecking=yes", "-o", f"UserKnownHostsFile={root}/known",
                   "-o", "IdentitiesOnly=yes", "-p", str(p), "-i", str(root / "client"),
                   f"{user}@127.0.0.1", command]


def connect(p, command, **kw):
    return sp.run(client_args(p, command), check=False, timeout=15, text=True, **kw)


with tempfile.TemporaryDirectory() as name:
    root = Path(name)
    config = root / "etc/ssh/sshd_config"
    directory = root / "etc/ssh/sshd_config.d"
    directory.mkdir(parents=True)
    (root / "run").mkdir()
    first, second = port(), port()
    while first == second:
        second = port()
    for key in ["host", "client"]:
        run(["ssh-keygen", "-q", "-t", "ed25519", "-N", "", "-f", root / key])
    pub = (root / "host.pub").read_text()
    (root / "known").write_text("".join(f"[127.0.0.1]:{p} {pub}" for p in (first, second)))
    # An explicit baseline port is removed from this fixture when testing migration.
    config.write_text(f"""Include {directory}/*.conf
ListenAddress 127.0.0.1
HostKey {root}/host
AuthorizedKeysFile {root}/client.pub
AllowUsers {user}
StrictModes no
PasswordAuthentication no
KbdInteractiveAuthentication no
UsePAM {'yes' if live else 'no'}
PidFile {root}/daemon.pid
""")
    snippet = directory / "00-sentinel.conf"
    baseline = f"# Sentinel SSH v1\nPort {first}\n"
    snippet.write_text(baseline)
    start = sudo + ["bash", "-c", fixture_code(), "fixture", "start", user, "key", str(second), "keep"]
    pending = root / "var/backups/sentinel/ssh-pending"
    proof = shlex.join((sudo if live else ["env", f"SUDO_USER={user}"]) + ["bash", str(pending / "confirm")])
    daemon = sp.Popen(sudo + [sshd, "-D", "-e", "-f", str(config)], stderr=sp.DEVNULL)
    try:
        wait_until(lambda: (root / "daemon.pid").exists())
        assert connect(first, "true").returncode == 0
        run(start)
        assert connect(first, proof).returncode != 0, "old port must not confirm"
        assert connect(second, proof).returncode == 0
        assert connect(second, "true").returncode == 0
        assert "PermitRootLogin no" in snippet.read_text()
        assert f"Port {first}\n" not in snippet.read_text()
        saved = snippet.read_bytes()
        run(start[:-2] + [str(first), "keep"])
        if live:
            wait_until(lambda: snippet.read_bytes() == saved, 28)
        else:
            run(["bash", pending / "rollback"])
        wait_until(lambda: snippet.read_bytes() == saved)
        time.sleep(1)
        assert connect(second, "true").returncode == 0
        # A shell that predates a new same-port trial cannot cancel its timer.
        with sp.Popen(client_args(second, f"echo connected; read -r line; {proof}"),
                      stdin=sp.PIPE, stdout=sp.PIPE, text=True) as stale:
            assert stale.stdout.readline().strip() == "connected"
            run(start)
            stale.communicate(input="continue\n", timeout=10)
            assert stale.returncode != 0, "pre-trial shell was able to confirm"
        assert connect(second, proof).returncode == 0
        print("Verified SSH confirmation, stale session rejection, port migration and rollback",
              "systemd" if live else "local")
    finally:
        if (root / "daemon.pid").exists():
            sp.run(sudo + ["kill", "-TERM", (root / "daemon.pid").read_text().strip()], check=False)
        try:
            daemon.wait(timeout=4)
        except sp.TimeoutExpired:
            daemon.send_signal(signal.SIGTERM)
        if live:
            run(sudo + ["rm", "-rf", "--", str(root / "var")])
