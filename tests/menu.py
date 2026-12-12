"""Exercise real Whiptail dialogs via a controlling pseudo-terminal."""
from pathlib import Path
import pexpect

script = str(Path(__file__).resolve().parents[1] / "dist/sentinel.sh")
for size in [(14, 36), (24, 80)]:
    with pexpect.spawn("bash", ["-c", 'export TERM=xterm; bash "$1" </dev/null', "test", script],
                       dimensions=size, encoding="utf-8", timeout=10) as terminal:
        for i, marker in enumerate(["Kernel", "RAM total", "Reboot marker"]):
            terminal.expect_exact("Choose a task")
            terminal.send("\x1bOB" * min(i, 1) + "\r")
            terminal.expect_exact(marker)
            terminal.send("\t\r")
        terminal.expect_exact("Choose a task")
        terminal.send("\t\t\r")
        terminal.expect(pexpect.EOF)
    assert terminal.exitstatus == 0
    print("Menu passed", size)

# No-op setup, then review an index refresh and reject it via the default No.
for refresh in [False, True]:
    with pexpect.spawn("bash", ["-c", 'export TERM=xterm; bash "$1" --setup </dev/null', "test", script],
                       dimensions=(14, 36), encoding="utf-8", timeout=5) as terminal:
        terminal.expect_exact("APT actions")
        terminal.send(("\x1bOB" if refresh else "") + "\r")
        terminal.expect_exact("Install missing tools")
        terminal.send("\r")
        terminal.expect_exact("3/3")
        terminal.send("\r")
        if refresh:
            terminal.expect_exact("APT: refresh")
            terminal.send("\t\r")
            terminal.expect_exact("Apply these changes?")
            terminal.send("\r")
        else:
            terminal.expect_exact("No changes needed")
            terminal.send("\t\r")
        terminal.expect(pexpect.EOF)
    assert terminal.exitstatus == 0
    print("Setup passed", refresh)

# Open the maintenance menus and cancel before any network request.
for action, marker in [("--network", "Network tools"), ("--benchmark", "Choose one test"),
                       ("--ssh", "Choose a task"), ("--firewall", "UFW and Docker"),
                       ("--security", "Host protection"), ("--dns", "Resolver options"), ("--mirrors", "Which candidates?")]:
    with pexpect.spawn("bash", ["-c", 'export TERM=xterm; bash "$1" "$2" </dev/null',
                                 "test", script, action], dimensions=(14, 36),
                       encoding="utf-8", timeout=5) as terminal:
        terminal.expect_exact(marker)
        terminal.send("\t\t\r")
        terminal.expect(pexpect.EOF)
    assert terminal.exitstatus == 0
    print("Cancellation passed", action)

# Preview menu is informational, even on a supported platform.
for size in [(14, 36), (24, 80)]:
    with pexpect.spawn("bash", ["-c", 'export LC_ALL=C.UTF-8 TERM=xterm; bash "$1" --persian-whiptail </dev/null',
                                 "test", script], dimensions=size, encoding="utf-8", timeout=5) as terminal:
        terminal.expect_exact(["مشخصات", "ﺕﺎﺼﺨﺸﻣ"])
        terminal.send("\r")
        terminal.expect_exact(["تنظیمات", "ﺕﺎﻤﯿﻈﻨﺗ"])
        terminal.send("\r")
        terminal.expect_exact(["مشخصات", "ﺕﺎﺼﺨﺸﻣ"])
        terminal.send("\t\t\r")
        terminal.expect(pexpect.EOF)
    assert terminal.exitstatus == 0
    print("Persian preview passed", size)

with pexpect.spawn("bash", ["-c", 'export TERM=xterm; bash "$1" --benchmark </dev/null',
                             "test", script], dimensions=(14, 36), encoding="utf-8", timeout=5) as terminal:
    terminal.expect_exact("Choose one test")
    terminal.send("\r")
    terminal.expect_exact("SHA-256")
    terminal.send("\t\r")
    terminal.expect_exact("Run this test now?")
    terminal.send("\r")
    terminal.expect(pexpect.EOF)
assert terminal.exitstatus == 0
print("Benchmark default refusal passed")

# A mobile BiDi client must receive whole logical labels, never presentation
# forms or an already-reversed title. Navigate and scroll without Whiptail.
for size in [(14, 36), (24, 80)]:
    with pexpect.spawn("bash", ["-c", 'export LC_ALL=C.UTF-8 TERM=xterm; bash "$1" --persian-preview </dev/null',
                                 "test", script], dimensions=size, encoding="utf-8", timeout=5) as terminal:
        terminal.expect_exact("مدیریت سرور")
        terminal.expect_exact("پیش‌نمایش فارسی")
        terminal.expect_exact("مشخصات سرور")
        terminal.expect_exact("01/12")
        terminal.send("\x1b[A\x1bOA\r")
        terminal.expect_exact("11/12")
        terminal.expect_exact("تنظیمات و عیب‌یابی شبکه")
        terminal.expect_exact("وضعیت شبکه")
        terminal.send("\r\x1b[B\r")
        terminal.expect_exact("12/12")
        terminal.expect_exact("بازیابی تنظیمات")
        terminal.send("q")
        terminal.expect_exact("\x1b[?1049l")
        terminal.expect(pexpect.EOF)
    assert terminal.exitstatus == 0
    print("Native Persian navigation passed", size)

# Review a real Whiptail dry run. The confirmation prompt must never appear.
with pexpect.spawn("bash", ["-c", 'export TERM=xterm; bash "$1" --setup --dry-run </dev/null',
                             "test", script], dimensions=(24, 80), encoding="utf-8", timeout=5) as terminal:
    terminal.expect_exact("APT actions")
    terminal.send("\x1bOB\r")
    terminal.expect_exact("Install missing tools")
    terminal.send("\r")
    terminal.expect_exact("3/3")
    terminal.send("\r")
    terminal.expect_exact("APT: refresh")
    terminal.expect_exact("Dry run.")
    terminal.send("\t\r")
    terminal.expect(pexpect.EOF)
    assert "Apply these changes?" not in terminal.before
assert terminal.exitstatus == 0
print("Guided dry run passed")
