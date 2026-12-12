"""Prove missing Whiptail is bootstrapped over a tty without a real package change."""
import os
from pathlib import Path
import shutil
import tempfile
import pexpect

script = str(Path(__file__).resolve().parents[1] / "dist/sentinel.sh")
with tempfile.TemporaryDirectory() as directory:
    root = Path(directory)
    for tool in ("bash", "stty", "awk", "uname", "nproc", "readlink", "date", "df", "ln", "cat"):
        (root / tool).symlink_to(shutil.which(tool))
    for name, body in {
        "sudo": 'test "$1" = -- || exit 9; shift; exec "$@"',
        "apt-get": '''echo "$*" >>"$PATH/log"
[[ -z ${FAIL:-} ]] || exit 1
if [[ $1 != update ]]; then ln -s "$REAL" "$PATH/whiptail"; fi''',
    }.items():
        tool = root / name
        tool.write_text("#!/bin/bash\n" + body + "\n")
        tool.chmod(0o755)
    env = dict(os.environ, PATH=directory, TERM="xterm", REAL=shutil.which("whiptail"))
    for mode in ("info", "dry", "fail", "install", "present"):
        args = ["-c", 'bash <(cat "$1") ' + {"info": "--info", "dry": "--setup --dry-run"}.get(mode, ""), "test", script]
        with pexpect.spawn("/bin/bash", args, env=dict(env, FAIL="1" if mode == "fail" else ""),
                           encoding="utf-8", dimensions=(24, 80), timeout=5) as session:
            if mode == "info":
                session.expect_exact("Whiptail: missing")
                assert not (root / "log").exists()
            elif mode == "dry":
                session.expect_exact("Whiptail missing")
                assert not (root / "log").exists()
            elif mode == "fail":
                session.expect_exact("Could not install whiptail")
            else:
                session.expect_exact("Choose a task")
                session.send("\t\t\r")
            session.expect(pexpect.EOF)
        assert session.exitstatus == int(mode in ("fail", "dry"))
    assert (root / "log").read_text().splitlines() == [
        "update", "update", "-y --no-remove --no-install-recommends install whiptail"]
print("First-run bootstrap, APT failure, --info and repeat run passed")
