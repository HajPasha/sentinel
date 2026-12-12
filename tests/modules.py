"""Contribute a local fixture without invoking sudo or writing system files."""
import json
from pathlib import Path
import tempfile
import subprocess
import shutil

app = Path("dist/sentinel.sh").resolve()
assert b"pulse  report" in subprocess.check_output([app, "--modules"])
assert b"Sentinel Pulse" in subprocess.check_output([app, "--module", "pulse"])
for args in (["--module"], ["--module", "../setup"], ["--module", "test;echo"], ["--module", "pulse", "x"]):
    assert subprocess.run([app, *args], capture_output=True).returncode == 2

with tempfile.TemporaryDirectory() as work:
    root = Path(work)
    shutil.copytree("src", root / "src")
    (root / "scripts").mkdir()
    compiler = root / "scripts/modules.py"
    shutil.copy("scripts/modules.py", compiler)
    manifest = root / "src/modules.json"
    baseline = json.loads(manifest.read_text())
    def build(row, expected):
        manifest.write_text(json.dumps(dict(baseline, entries=baseline["entries"] + [row])))
        proc = subprocess.run(["python3", compiler], text=True, capture_output=True)
        assert bool(proc.returncode) != expected, proc.stderr
        return proc.stdout
    row = dict(id="sample", file="sample", entry="sample_report", mode="report")
    build(row, False)
    sample = root / "src/modules/sample.sh"
    sample.write_text('sample_report() { echo "read only"; }\n')
    for bad in (dict(id="swap"), dict(menu=4), dict(mode="admin"), dict(shell="run"),
                dict(file="../sample"), dict(entry="other_report"), dict(id="bad|id")):
        build({**row, **bad}, False)
    data = build(row, True)
    script = root / "generated.sh"
    script.write_text(data + '\nmodule_run sample\n')
    assert subprocess.check_output(["bash",script],text=True) == "read only\n"
    # Exercise the contract using a local preference in the isolated checkout.
    # This fixture never sources a plugin from an installed system.
    sample.write_text(r"""
sample_report() {
    [[ $supported == yes ]] || return 3
    [[ $choice == dark || $choice == light ]] || return 2
    local old
    old=$(<preference)
    printf 'plan %s -> %s\n' "$old" "$choice"
    [[ $old != "$choice" ]] || { echo unchanged; return; }
    [[ $confirm == yes ]] || { echo cancelled; return; }
    printf '%s\n' "$choice" >preference || return 1
    if [[ $failure == yes || $(<preference) != "$choice" ]]; then
        printf '%s\n' "$old" >preference || return 1
        echo restored
        return 1
    fi
    echo verified
}
""")
    data=build(dict(row,mode="interactive"),True)
    script.write_text(data + r"""
set -eu
supported=$1 choice=$2 confirm=$3 failure=$4
module_list | grep -Fx 'sample  interactive'
module_open --sample
""")
    pref=root/"preference"
    pref.write_text("light\n")
    def exercise(args, code, last, expected="light"):
        result=subprocess.run(["bash",script,*args.split()],cwd=root,capture_output=True,text=True)
        assert result.returncode==code and result.stdout.splitlines()[-1]==last, result
        assert pref.read_text()==expected+"\n"
    exercise("no dark yes no",3,"sample  interactive")
    exercise("yes bad yes no",2,"sample  interactive")
    exercise("yes dark no no",0,"cancelled")
    exercise("yes dark yes yes",1,"restored")
    exercise("yes dark yes no",0,"verified","dark")
    exercise("yes dark yes no",0,"unchanged","dark")
    build({k:v for k,v in row.items() if k != "mode"},False)
    sample.rename(root/"outside")
    sample.symlink_to(root/"outside")
    build(row, False)
print("Closed module dispatch, contributor report, invalid metadata and symlink rejection passed")
