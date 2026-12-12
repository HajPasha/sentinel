"""Exercise real Whiptail dialogs via a controlling pseudo-terminal."""
from pathlib import Path
import pexpect

script = str(Path(__file__).resolve().parents[1] / "dist/sentinel.sh")
for size in [(14, 36), (24, 80)]:
    with pexpect.spawn("bash", ["-c", 'export TERM=xterm; bash "$1" </dev/null', "test", script],
                       dimensions=size, encoding="utf-8", timeout=10) as terminal:
        for i, marker in enumerate(["Kernel", "RAM total", "Reboot marker"]):
            terminal.expect_exact("Read-only preview")
            terminal.send("\x1bOB" * i + "\r")
            terminal.expect_exact(marker)
            terminal.send("\t\r")
        terminal.expect_exact("Read-only preview")
        terminal.send("\t\t\r")
        terminal.expect(pexpect.EOF)
    assert terminal.exitstatus == 0
    print("Menu passed", size)
