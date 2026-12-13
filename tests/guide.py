"""Exercise the actual embedded renderer and isolated plans. Never call sudo."""
from pathlib import Path
import os
import pexpect
import re
import subprocess
import types
from unittest.mock import patch

app = 'dist/sentinel.sh'
body = Path(app).read_text().split("<<'SENTINEL_GUIDE'\n", 1)[1].split('\nSENTINEL_GUIDE\n')[0]
guide = types.ModuleType("guide_test")
exec(compile(body, 'guide', 'exec'), guide.__dict__)
env = dict(os.environ, TERM='xterm-256color', LC_ALL='C.UTF-8')
env.pop("NO_COLOR", None)


def walk(locale, size, dry, skip):
    args = [app, '--lang', locale, '--setup'] + (['--dry-run'] if dry else [])
    frames = []
    with pexpect.spawn("bash", args, env=env, encoding='utf-8', dimensions=size,
                       timeout=10) as term:
        for _ in range(50):
            term.expect_exact('\033[0m')
            frame = term.before
            if 'SENTINEL' not in frame:
                break
            frames.append(frame)
            assert 'Type YES' not in frame and 'را وارد کنید' not in frame
            if '05/08' in frame and '> 01' in frame:
                assert ('Yes (recommended)' if locale == 'en' else 'بله (پیشنهادی)') in frame
                assert ('No, skip' if locale == 'en' else 'خیر، رد شو') in frame
                if skip:
                    term.send('j')
                    continue
            term.send('\r')
        term.expect(pexpect.EOF)
    assert term.exitstatus == 0
    data = ''.join(frames)
    assert set(re.findall(r'(\d\d)/08', data)) >= {f'{i:02}' for i in range(1,9)}
    assert ('APT: keep' if skip else 'APT: upgrade') in data
    assert ('APT: upgrade' in data) != skip
    assert ('255;194;91' in data)
    if dry:
        assert ('Dry run.' if locale == 'en' else 'پیش‌نمایش.') in data
    elif not skip:
        assert '> 01 Cancel' in data


for dimensions in ((14,36), (24,80)):
    for language in ('en','fa'):
        for skip in (False, True):
            walk(language, dimensions, True, skip)
walk('en', (24,80), False, False)
walk('en', (24,80), False, True)
with pexpect.spawn('bash',[app],env=env,encoding='utf-8',dimensions=(24,80)) as term:
    term.expect_exact("Choose a task")
    term.expect_exact("Guided setup")
    term.send('\r')
    term.expect_exact('System and display')
    term.setwinsize(14,36)
    term.expect_exact('01/08')
    term.send('q')
    term.expect(pexpect.EOF)
assert term.exitstatus == 0

# Resuming after a too-small terminal must refresh inspection details.
for lang in ['en','fa']:
    with pexpect.spawn("bash",[app, '--lang',lang,'--setup','--dry-run'],env=dict(env, NO_COLOR='1'),dimensions=(24,80),encoding='utf-8',timeout=10) as term:
        term.expect_exact('01/08')
        term.expect_exact('80×24 · Plain')
        assert '255;194;91' not in term.before
        term.setwinsize(13,36)
        term.expect_exact('36 x 14   Q')
        term.send('\r')
        term.expect_exact('36 x 14   Q')
        term.setwinsize(14,36)
        term.expect_exact('01/08')
        term.send('\r')
        term.expect_exact('36×14 · Plain')
        term.send('q')
        term.expect(pexpect.EOF)
    assert term.exitstatus==0
print('Monochrome resize and input pause passed')

# A display change must never convert a pending decline back to the default.
with pexpect.spawn('bash',[app, '--lang', 'en', '--setup', '--dry-run'], env=env,
                   encoding='utf-8', dimensions=(24,80), timeout=10) as term:
    for _ in range(20):
        term.expect_exact('\033[0m')
        if '05/08' in term.before:
            break
        term.send('\r')
    assert '> 01 Yes (recommended)' in term.before
    term.send('j')
    term.expect_exact('> 02 No, skip')
    term.send('L')
    term.expect_exact('> 02 خیر، رد شو')
    term.setwinsize(14,36)
    term.expect_exact('> 02 خیر، رد شو')
    term.send('l')
    term.expect_exact('> 02 No, skip')
    term.send('\r')
    term.expect_exact('06/08')
    term.send('\r')
    term.expect_exact('07/08')
    for _ in range(10):
        term.send('\r')
        term.expect_exact('\033[0m')
        if 'APT: keep' in term.before:
            break
    assert 'APT: keep' in term.before
    term.send('q')
    term.expect(pexpect.EOF)
assert term.exitstatus == 0

# Validate the actual serialized record and end-to-end decisions with fake
# terminals. Only the reviewed workflow can ever emit an apply record.
host = types.SimpleNamespace(os='Ubuntu',code='noble',arch='amd64',virt='KVM',cpu=2,zone='UTC',
                             ram=2048,swap=2048,fs='ext4',free=24000,resolved=True,
                             archive='https://archive.ubuntu.com/ubuntu',managed='none',
                             installed={'curl'},swap_paths='/swapfile',swappiness='20',
                             swap_ok=True,files='ubuntu.sources',preview=False)
class Demo:
    plain = False
    stream = types.SimpleNamespace(fileno=lambda:0)

    def __init__(self, keys):
        self.keys = iter(keys)

    def choose(self, title, labels, *args):
        if title == 'Swap and memory':
            assert 'Create swap file' not in labels and 'Resize managed swap' not in labels
        if title == 'Optional tools':
            assert len(labels) == 17
        return next(self.keys)

    def input(self, title, limit):
        return next(self.keys)


with patch.object(os, 'get_terminal_size', return_value=(80,24)), \
        patch.object(guide,'resolver_info',return_value='local'):
    keys = [0,0,0,0,1,8,0,0,1,'YES']
    assert guide.wizard(Demo(keys),host) == ['apply','en','keep','keep','keep','keep','git','keep','keep']
    assert guide.wizard(Demo(keys[:-1]+['no',0]),host) == []

with patch.object(guide,'answer',return_value=9) as fake:
    assert guide.dns_score(guide.PROVIDERS[0]) == (40,9,9,[True]*4)
    assert fake.call_count == 40
scores = [(40,40,15,[]) for _ in guide.PROVIDERS]
scores[0] = (39,2,1,[])
scores[1] = (40,10,7,[])
assert guide.rank_dns(scores,0)[0] == 1
assert guide.rank_dns(scores,1)[0] == 4
for invalid in ('http://a.example/ubuntu', 'https://x@y.org/q', 'https://a.org/../x',
                'https://a.org/q?x', 'https://a.org/x\nbad'):
    assert not guide.URL.fullmatch(invalid)
assert guide.URL.fullmatch('https://mirror.example.org/ubuntu')
with patch.object(guide,'download',side_effect=ValueError):
    assert guide.check_archive('https://example.org/ubuntu','ubuntu','noble','amd64',['noble']) is None

# Mock each change boundary. No root calls or external network access.
subprocess.run(['bash','-eu','-c',r'''
source <(sed '/^main "\$@"/d' dist/sentinel.sh)
notice() { :; }
target=yes zone=UTC old_zone=UTC snapshot=ok guide_resolved=yes
guide_swap=yes guide_paths=/swapfile guide_managed=none guide_live=20 free_disk=10000
guide_files=ubuntu.sources guide_release=noble guide_path=ubuntu
guide_snapshot() { echo ok; }
dpkg-query() { return 1; }
log=''
setup_dispatch() { log+=" $apt_mode ${packages[*]}"; }
apply_change() { log+=" $*"; }
guide_commit keep keep keep keep git,jq keep keep
[[ $log == ' refresh git jq' ]]
log=''
guide_commit keep keep keep upgrade skip keep keep
[[ $log == ' upgrade ' ]]
log=''
guide_commit keep 1.1.1.1,1.0.0.1 keep keep skip keep 30
[[ $log == ' resolver 1.1.1.1 1.0.0.1 tuning 30 20' ]]
log=''
if guide_commit keep keep keep upgrade badtool keep keep; then exit 1; fi
if guide_commit keep keep keep upgrade skip 2048 keep; then exit 1; fi
snapshot=stale
if guide_commit keep keep keep upgrade skip keep keep; then exit 1; fi
[[ -z $log ]]
'''], check=True)
print('Saffron terminal, multilingual plans, safe defaults, tests and dispatch passed')
