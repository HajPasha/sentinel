"""Portable profiles can only express approved preferences."""
import os
from pathlib import Path
import subprocess
import tempfile

app=Path("dist/sentinel.sh").resolve()
with tempfile.TemporaryDirectory() as work:
    root=Path(work)
    ini=root/"original.ini"
    out=root/"my preferences.ini"
    src=Path("config/example.ini").read_text()
    def run(*args,code=0):
        proc=subprocess.run([app,*args], cwd=root, stdin=subprocess.DEVNULL,
                            capture_output=True, timeout=8, text=True)
        assert proc.returncode==code,(args,proc.stderr)
        return proc.stdout
    ini.write_text(src+'\n# sensitive marker should never be copied\n')
    run("--config",ini,"--export-profile",out)
    assert out.stat().st_mode & 0o777==0o600
    initial=out.read_text()
    assert "version = 1" in initial and "sensitive" not in initial
    assert "No changes needed." in run("--config",out,"--dry-run")
    run("--config",ini,"--export-profile",out,code=1)
    assert initial==out.read_text()
    link=root/"link"
    link.symlink_to(root/"absent")
    run("--config",ini,"--export-profile",link,code=1)
    assert not (root/"absent").exists()
    for flag in ["--unattended","--dry-run","--setup"]:
        run("--config",ini,"--export-profile",root/"new",flag,code=2)
    for extra in ["version=2","swappiness=5","version=1\nswappiness=201","version=1\nversion=1",
                  "version=1\nswappiness=10\nswappiness=11","password=foo","ssh=enable","firewall=on"]:
        ini.write_text(src+extra+"\n")
        run("--config",ini,"--export-profile","bad",code=2)
    assert not (root/"bad").exists()
    value=0 if int(Path("/proc/sys/vm/swappiness").read_text()) else 1
    ini.write_text(initial.replace("swappiness = keep",f"swappiness = {value}"))
    assert "interactive only" in run("--config",ini)
    run("--config",ini,"--unattended",code=2)
    assert not list(root.glob(".sentinel-profile.*"))
print("Versioned profile export, legacy replay, no overwrite, access exclusions and memory policy passed")

# Exercise the actual save wizard as an unprivileged user in a private directory.
import pexpect
with tempfile.TemporaryDirectory() as work:
    env=dict(os.environ, HOME=work, TERM="xterm", LC_ALL="C.UTF-8")
    with pexpect.spawn("bash",[str(app),"--lang","fa","--profiles"],cwd=work,
                       env=env,dimensions=(24,80),encoding="utf-8",timeout=8) as term:
        for label in ["گزینه‌های راه‌اندازی","عملیات مدیریت بسته‌ها","نصب ابزارهای مورد نیاز",
                      "منطقهٔ زمانی","مقدار ۰", "مسیر فایل نمایه"]:
            term.expect_exact(label)
            term.send("\r")
        term.expect_exact("نمایه ذخیره شد")
        term.send("\r")
        term.expect(pexpect.EOF)
    assert term.exitstatus==0
    assert (Path(work)/"sentinel.ini").read_text()==initial
    print("Persian wizard choices match the exported English template")
