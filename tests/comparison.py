"""Exercise the bundled comparison screens with deterministic local responses."""
import os
from pathlib import Path
import pexpect
import sys
import types
from unittest.mock import patch


def renderer():
    app = Path('dist/sentinel.sh').read_text()
    body = app.split("<<'SENTINEL_GUIDE'\n", 1)[1].split('\nSENTINEL_GUIDE\n')[0]
    guide = types.ModuleType('comparison_test')
    exec(compile(body, 'guide', 'exec'), guide.__dict__)
    return guide


def simulate(lang):
    g = renderer()
    g.language = lang
    host = types.SimpleNamespace(os='Ubuntu', arch='amd64', virt='KVM', cpu=2, zone='UTC',
        ram=2048, swap=2048, fs='ext4', free=24000, resolved=True, distro='ubuntu',
        path='ubuntu', code='noble', suites=['noble', 'noble-updates'],
        archive='http://archive.ubuntu.com/ubuntu', managed='none', installed={'curl'},
        swap_paths='/swapfile', swappiness='20', swap_ok=True, files='ubuntu.sources', preview=True)

    def fake_answer(ip, name, kind, **opts):
        g.time.sleep(.007)
        if opts.get('tcp'):
            return 'No reply'
        return 12 if ip in g.PROVIDERS[0] else 22

    def fake_check(url, distro, code, arch, suites, report):
        report(stage='Signature', target=code)
        g.time.sleep(.1)
        if url == g.IRAN[1]:
            return
        report(stage='APT', signed=True, age=21)
        g.time.sleep(.1)
        for n in range(1, 4):
            report(stage='Transfer', target=f'Packages.xz · {n}/3', apt=True, samples=n, first=70,
                   speed=12288 if url == g.IRAN[0] else 5120)
            g.time.sleep(.04)
        return 70, 5120

    g.resolver_info = lambda: '8.8.8.8'
    g.shutil.which = lambda name: name
    g.answer = fake_answer
    g.check_archive = fake_check
    with g.screen() as ui:
        try:
            assert g.wizard(ui, host) == []
        except g.Cancel:
            assert lang == "fa"


def terminal():
    env = dict(os.environ, TERM='xterm-256color', LC_ALL='C.UTF-8')
    env.pop('NO_COLOR', None)
    with pexpect.spawn(sys.executable, [__file__, 'simulate', 'en'], env=env,
                       encoding='utf-8', dimensions=(30, 110), timeout=12) as t:
        def key(marker, value='\r'):
            t.expect_exact(marker)
            t.send(value)
        key('System and display')
        key('02/08')
        key('Test DNS providers', 'j\r')
        key('Recommendation policy')
        key('Contact these DNS providers?', 'j\r')
        t.expect_exact('/320')
        t.expect_exact('No 40/40 in this policy')
        t.expect_exact('Med ms')
        t.expect_exact('38/40')
        key('F policy', 'f')
        key('Threat blocking', 'f')
        key('Ad blocking', 'f')
        key('Standard', '\r')
        t.expect_exact('TCP  0/2')
        t.expect_exact('1.1.1.1  TCP · No reply')
        key('Add manually despite failures', 'j\r')
        t.expect_exact('Added to plan')
        key('Preview only. Nothing applied.')
        key('Iranian', '4\r')
        key('Contact these mirrors?', 'j\r')
        t.expect_exact('Stage')
        t.expect_exact('Best overall · ArvanCloud')
        t.expect_exact('First ms')
        key('T retry', 'k\r')
        key('This mirror cannot be selected.')
        key('T retry', 'j\r')
        key('Add mirror to plan', 'j\r')
        t.expect_exact('Added to plan')
        key('Preview only. Nothing applied.')
        key('Start system package updates?', '\x1b')
        t.expect_exact('In plan  https://mirror.arvancloud.ir/ubuntu')
        key('Continue with plan', '\x1b')
        t.expect_exact('In plan  Cloudflare')
        key('Continue with plan')
        key('Continue with plan')
        key('Start system package updates?', 'j\r')
        key('Optional tools')
        key('Swap and memory')
        t.expect_exact('DNS  Cloudflare · 1.1.1.1 / 1.0.0.1')
        t.expect_exact('Mirrors  https://mirror.arvancloud.ir/ubuntu')
        t.expect_exact('APT: refresh')
        key('Dry run.')
        t.expect(pexpect.EOF)
    assert t.exitstatus == 0
    with pexpect.spawn(sys.executable, [__file__, 'simulate', 'fa'], env=env,
                       encoding='utf-8', dimensions=(24, 80), timeout=12) as t:
        key('01/08')
        key('02/08')
        key('03/08', 'j\r')
        key('گروه پیشنهادی')
        key('شروع آزمون', 'j\r')
        key('/320', '\x1b')
        key('آزمون سرویس‌دهندگان', '\r')
        key('04/08', '4\r')
        key('شروع آزمون', 'j\r')
        t.expect_exact('MiB/s')
        t.setwinsize(14, 36)
        t.expect_exact('بهترین گزینه')
        key('ArvanCloud', 'q')
        t.expect(pexpect.EOF)
    assert t.exitstatus == 0


def unit():
    g = renderer()
    for lang in ('en', 'fa'):
        g.language = lang
        for w in range(33, 155):
            for dns in (True, False):
                for live in (True, False):
                    for row in (None, g.Result('CleanBrowsing Security', '1.1.1.1')):
                        cells = g.columns(w, dns, row, live=live)
                        assert sum(n for n, _ in cells) == w
                        assert all(sum(map(g.width, s)) <= n for n, s in cells)
    with patch.object(g, 'run', return_value=';; status: NOERROR, id: 2\n;; flags: qr rd;\n'):
        assert g.answer('1.1.1.1', 'example.org.', 'A', signed=True) == 'AD missing'
    with patch.object(g, 'run', return_value=';; status: SERVFAIL, id: 2'):
        assert isinstance(g.answer('1.1.1.1', 'example.org.', 'A', status='SERVFAIL'), int)
    rows = [g.Result(p[0], p[1], passed=38, finished=True) for p in g.PROVIDERS]
    assert g.best(rows, g.ordered(rows, True, 0), True, 0) is None
    rows[1].passed = rows[4].passed = 40
    assert g.best(rows, g.ordered(rows, True, 0), True, 0) == 1
    assert g.best(rows, g.ordered(rows, True, 1), True, 1) == 4
    rows = g.mirror_rows(g.IRAN)
    r = rows[0]
    r.finished = r.signed = r.apt = True
    r.samples = 2
    assert g.best(rows, g.ordered(rows, False, 0), False, 0) is None
    r.samples = 3
    assert g.best(rows, g.ordered(rows, False, 0), False, 0) == 0


if __name__ == '__main__':
    if len(sys.argv) > 1:
        simulate(sys.argv[2])
    else:
        unit()
        terminal()
        print('Live DNS and mirror progress, cancellation, ranking and plan retention passed')
