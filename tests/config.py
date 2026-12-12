"""Black-box checks for noninteractive parsing and side-effect-free planning."""
from pathlib import Path
import os
import subprocess
import tempfile

app = Path("dist/sentinel.sh").resolve()
example = Path("config/example.ini").read_bytes()
with tempfile.TemporaryDirectory() as tmp:
    root = Path(tmp)
    ini = root / "my server.ini"
    markers = root / "unexpected"
    for name in ("apt-get", "sudo", "whiptail", "flock", "timedatectl", "dpkg-reconfigure"):
        tool = root / name
        tool.write_text('#!/bin/bash\necho "$0" >> "$TRACE"\nexit 88\n')
        tool.chmod(0o755)
    env = dict(os.environ, PATH=f"{root}:/usr/bin:/bin", TERM="dumb", TRACE=str(markers))

    def run(*args, expected=0):
        proc = subprocess.run([app, *args], env=env, stdin=subprocess.DEVNULL, capture_output=True,
                              start_new_session=True, timeout=8)
        assert proc.returncode == expected, (args,proc.returncode,proc.stdout,proc.stderr)
        assert not markers.exists(), (args,markers.read_text())
        return proc.stdout

    result = run("--self-test")
    assert b"PASS Local preflight complete" in result and b"Host:" not in result
    assert run("--config-example") == example
    ini.write_bytes(example)
    ini.chmod(0o600)
    assert b"No changes needed" in run("--unattended", "--config", ini)
    valid = b"[setup]\napt=refresh\ntools=skip\ntimezone=Asia/Tehran"
    ini.write_bytes(valid)
    original = ini.stat()
    plan = run("--config", ini)
    assert b"Dry run." in plan and b"APT: refresh" in plan
    assert run("--setup", "--dry-run", "--config", ini) == plan
    assert ini.stat().st_mtime_ns == original.st_mtime_ns and ini.read_bytes() == valid
    ini.write_bytes(b"; comment\r\n" + valid.replace(b"\n", b"\r\n"))
    assert run("--config",ini,"--dry-run") == plan
    if os.geteuid():
        run("--config",ini,"--unattended",expected=1)
    for args in (["--config"], ["--dry-run"], ["--unattended"], ["--setup","--unattended"],
                 ["--config",ini,"--dry-run","--unattended"], ["--config",ini,"--config",ini],
                 ["--config",ini,"--dry-run","--dry-run"], ["--ssh","--config",ini],
                 ["--config",ini,"--firewall"], ["--config",root], ["--config",root/"missing"]):
        run(*args,expected=2)
    ini.chmod(0o666)
    run("--config",ini,"--unattended",expected=2)
    ini.chmod(0o600)
    link=root/"symlink"
    link.symlink_to(ini)
    run("--config",link,expected=2)
    fifo=root/"fifo"
    os.mkfifo(fifo)
    run("--config",fifo,expected=2)
    for data in (b"", valid + b"\x00", valid+b"\n[setup]", valid + b"\nssh=yes", valid+b"\napt=keep",
                 valid+b"\n#"+b"x"*16384, valid.replace(b"[setup]",b"[unknown]"),
                 valid.replace(b"apt=refresh",b""), valid.replace(b"skip",b"--help"),
                 valid.replace(b"refresh",b"purge"), valid.replace(b"Asia/Tehran",b"select"),
                 valid.replace(b"Asia/Tehran",b"../UTC"), valid.replace(b"Asia/Tehran",b"zone1970.tab"),
                 valid.replace(b"Asia/Tehran",b"Not/AZone"), valid+b'\n$(touch "$TRACE")',
                 valid.replace(b"skip", b'`touch "$TRACE"`'), valid.replace(b"refresh",b"refresh;reboot")):
        ini.write_bytes(data)
        run("--config",ini,expected=2)
    assert set(root.glob("*.ini")) == {ini}
print("CLI flags, dry runs, private files, malformed values, missing fields and injection cases passed")

# The self-test must still work without Whiptail, sudo or network clients.
with tempfile.TemporaryDirectory() as tmp:
    import shutil
    root = Path(tmp)
    for name in ("bash", "awk", "cat", "date", "df", "dpkg-query", "flock", "grep", "nproc",
                 "readlink", "stat", "uname"):
        (root/name).symlink_to(shutil.which(name))
    env = dict(os.environ, PATH=tmp, TERM="dumb")
    result = subprocess.run([app,"--self-test"], env=env, capture_output=True, check=True, timeout=8)
    assert b"Whiptail absent" in result.stdout
    (root/"flock").unlink()
    result = subprocess.run([app,"--self-test"], env=env, capture_output=True, timeout=8)
    assert result.returncode == 1 and b"FAIL Missing commands flock" in result.stdout
print("Self-test ran offline without sudo or Whiptail and detected a missing prerequisite")
