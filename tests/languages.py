"""Catalog data, translated dialogs and privilege-free language preferences."""
import json
import os
from pathlib import Path
import subprocess
import tempfile

import pexpect

app = str(Path("dist/sentinel.sh").resolve())
source = json.loads(Path("locales/en.json").read_text())
persian = json.loads(Path("locales/fa.json").read_text())
template = json.loads(Path("locales/ko.template.json").read_text())
assert source.keys() == persian.keys() == template.keys()
assert all(source[k] != persian[k] for k in source)
render = r'''
source <(sed '/^main "\$@"/d' "$1")
language=fa
while IFS= read -r line; do translate_line "$line"; echo; done
'''
def values(messages):
    return [s.format(None, "ONE", "TWO", "THREE", "FOUR", "FIVE") for s in messages.values()]

def verify_catalog(script, inputs, expected, code="fa"):
    out = subprocess.check_output(["bash", "-c", render.replace("language=fa", "language="+code), "test", str(script)],
                                  input="\n".join(inputs)+"\n", text=True)
    for a,b,c in zip(inputs, out.splitlines(), expected):
        assert b == c, (a,b,c)
    assert len(out.splitlines()) == len(expected)

verify_catalog(app, values(source)+["fallback"], values(persian)+["fallback"])
with tempfile.TemporaryDirectory() as tmp:
    path=Path(tmp)
    (path/"scripts").mkdir()
    (path/"locales").mkdir()
    compiler=path/"scripts/catalog.py"
    compiler.write_bytes(Path("scripts/catalog.py").read_bytes())
    (path/"locales/en.json").write_text(json.dumps(source))
    def build(data, valid):
        (path/"locales/ko.json").write_text(json.dumps(data))
        result=subprocess.run(["python3",compiler],text=True,capture_output=True)
        assert bool(result.returncode)==(not valid),result.stderr
        return result.stdout
    build(dict(template,setup="bad\x1b"),False)
    build(dict(template,setup="bad\u202e"),False)
    build(dict(template,current="bad {2}"),False)
    build(dict(template,extra="x"),False)
    build({"setup":"only"},False)
    marker=path/"unsafe"
    malicious=dict(template,setup=f"'$(touch {marker})'")
    sample=path/"test.sh"
    sample.write_text(build(malicious,True))
    verify_catalog(sample,values(source),values(malicious),"ko")
    assert not marker.exists()
    env=dict(os.environ, HOME=tmp,TERM="xterm",LC_ALL="C.UTF-8")
    def start(*args,size=(14,36)):
        return pexpect.spawn("bash",[app,*args],env=env,encoding="utf-8",dimensions=size,timeout=8)
    for size in [(14,36),(24,80)]:
        with start("--lang","fa","--setup","--dry-run",size=size) as term:
            for label in ["عملیات مدیریت بسته‌ها","نصب ابزارهای مورد نیاز","منطقهٔ زمانی"]:
                term.expect_exact(label)
                term.send("\r")
            term.expect(r"هیچ\s+تغییری\s+اعمال\s+نشد")
            term.send("\r")
            term.expect(pexpect.EOF)
        assert term.exitstatus==0
    for args, label in [("--ssh","انتخاب کار"),("--network","ابزارهای شبکه"),
                        ("--firewall","دیوار آتش و داکر"),("--security","محافظت از سرور"),
                        ("--dns","گزینه‌های نام‌سرور"),("--mirrors","کدام مخزن‌ها")]:
        with start("--lang","fa",args) as term:
            term.expect_exact(label)
            term.send("q")
            term.expect(pexpect.EOF)
        assert term.exitstatus==0
    with start("--lang","fa","--language") as term:
        term.expect_exact("ذخیرهٔ زبان")
        term.send("j\r")
        term.expect(pexpect.EOF)
    assert (path/".sentinel-language").read_text()=="fa\n"
    with start() as term:
        term.expect_exact("مشخصات سرور")
        term.send("j\r")
        term.expect_exact("کل حافظه")
        term.send("\r")
        term.expect_exact("2/14")
        term.send("q")
        term.expect(pexpect.EOF)
    with start("--lang","fa","--benchmark") as term:
        term.expect_exact("آزمونی انتخاب کنید")
        term.send("\r")
        term.expect_exact("هش SHA-256")
        term.send("\r")
        term.expect_exact("برای تأیید YES")
        term.send("\r")
        term.expect(pexpect.EOF)
    assert term.exitstatus == 0
print("Catalog integrity, inert text, Korean template, mobile Persian workflows and safe defaults passed")

# Compare every privileged message, including the code actually serialized
# into recovery helpers. Use literal arguments with shell punctuation.
for code, catalog in [("fa",persian),("en",source)]:
    snippet=r'''
source <(sed '/^main "\$@"/d' "$1")
language=$2
bundle=$(worker_bundle)
[[ $(printf '%s' "$bundle" | wc -c) -lt 32000 ]]
bash -eu -c "$bundle"$'\n''while read -r key; do worker_say "$key" "A B" "2222"; done'
'''
    records={k[7:]:v for k,v in catalog.items() if k.startswith("worker.")}
    proc=subprocess.run(["bash","-eu","-c",snippet,"test",app,code],
        input="\n".join(records)+"\n",text=True,capture_output=True,check=True)
    assert proc.stdout.splitlines()==[v.format(None,"A B","2222") for v in records.values()]
    assert not proc.stderr
print("English and Persian recovery helper bundles verified")

# Review long Korean strings without breaking UTF-8 under a C parent locale.
wide = '가' * 40
with pexpect.spawn("bash",["-c", r'''
source <(sed '/^main "\$@"/d' "$1")
language=fa
ui_dialog --msgbox "$2" 12 34
''', "test", app, wide],env=dict(os.environ,TERM="xterm",LC_ALL="C"),
        encoding="utf-8",dimensions=(14,36),timeout=10) as term:
    term.expect_exact('가'*17+'\r\n'+'가'*17+'\r\n'+'가'*6+'\r\n')
    term.send("\r")
    term.expect(pexpect.EOF)
assert term.exitstatus == 0
