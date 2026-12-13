"""Opt-in public service comparisons. No system configuration writes."""
import concurrent.futures
import ipaddress
import re
import shutil
import statistics
import subprocess
import tempfile
import threading
import time
from datetime import datetime, timezone
from email.utils import parsedate_to_datetime
from pathlib import Path


class Stopped(Exception):
    pass


# Each comparison worker cancels only its own child. Keep normal inventory
# commands outside this context and never read subprocess input from the TTY.
_worker = threading.local()


def run(*args, timeout=6, env=None):
    stop = getattr(_worker, 'stop', None)
    if stop and stop.is_set():
        raise Stopped
    deadline = time.monotonic() + timeout
    try:
        with subprocess.Popen(args, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE,
                              stderr=subprocess.DEVNULL, env=env or dict(os.environ, LC_ALL='C')) as proc:
            try:
                while True:
                    if stop and stop.is_set():
                        raise Stopped
                    remaining = deadline - time.monotonic()
                    if remaining <= 0:
                        return None
                    try:
                        data, _ = proc.communicate(timeout=min(.2, remaining) if stop else remaining)
                        return data.decode('utf-8', 'replace').strip() if proc.returncode == 0 else None
                    except subprocess.TimeoutExpired:
                        continue
            finally:
                if proc.poll() is None:
                    proc.kill()
                    proc.wait()
    except (OSError, subprocess.SubprocessError):
        return None


def read(path):
    try:
        return Path(path).read_text(errors='replace').strip()
    except OSError:
        return ''


PROVIDERS = [
    ('Cloudflare', '1.1.1.1', '1.0.0.1', 0),
    ('Google Public DNS', '8.8.8.8', '8.8.4.4', 0),
    ('DNS.SB', '185.222.222.222', '45.11.45.11', 0),
    ('AdGuard Unfiltered', '94.140.14.140', '94.140.14.141', 0),
    ('Quad9 Secure', '9.9.9.9', '149.112.112.112', 1),
    ('Cloudflare Security', '1.1.1.2', '1.0.0.2', 1),
    ('CleanBrowsing Security', '185.228.168.9', '185.228.169.9', 1),
    ('AdGuard Default', '94.140.14.14', '94.140.15.15', 2),
]
POLICIES = ['Standard', 'Threat blocking', 'Ad blocking']


def resolver_info():
    current = run('resolvectl', 'status') or ''
    active = re.findall(r'Current DNS Server:\s*(\S+)', current)
    saved = run('resolvectl', 'dns') or ''
    override = read('/etc/systemd/resolved.conf.d/90-sentinel.conf')
    configured = re.findall(r'^DNS=(.+)$', override, re.M)
    fallback = re.findall(r'^nameserver\s+(\S+)', read('/etc/resolv.conf'), re.M)
    return '\n'.join([T('Active upstream')+'  '+(', '.join(active) or '?'),
                      T('Saved by Sentinel')+'  '+(', '.join(configured) or '—'),
                      T('Local resolver')+'  '+(', '.join(fallback) or '?'),
                      T('Configured DNS')+'  '+(' / '.join(x for x in saved.splitlines()
                                                           if x.strip().split(':', 1)[-1].strip())
                                                 or ', '.join(fallback) or '?')])


def answer(server, name, kind, tcp=False, signed=False, status='NOERROR'):
    start = time.monotonic()
    out = run('dig', '-r', '@'+server, name, kind, '+tries=1', '+time=2',
              '+tcp' if tcp else '+notcp', '+dnssec' if signed else '+nodnssec',
              '+noall', '+comments', '+answer', timeout=4)
    if not out:
        return 'No reply'
    actual = re.search(r'status: ([A-Z0-9]+),', out)
    if not actual or actual[1] != status:
        return actual[1][:20] if actual else 'Invalid response'
    if status == 'NOERROR':
        if signed and not re.search(r'flags:[^;]*\bad\b', out):
            return 'AD missing'
        values = [x.split()[-1] for x in out.splitlines()
                  if re.match(re.escape(name)+r'\s+\d+\s+IN\s+'+kind+r'\s+', x, re.I)]
        if not values:
            return 'No address'
        try:
            if not all(ipaddress.ip_address(x).is_global and
                       ipaddress.ip_address(x).version == (6 if kind == 'AAAA' else 4)
                       for x in values):
                return 'Invalid address'
        except ValueError:
            return 'Invalid address'
    return round((time.monotonic()-start)*1000)


DNS_CHECKS = ('A', 'AAAA', 'TCP', 'NXDOMAIN', 'DNSSEC AD', 'DNSSEC SERVFAIL')


def dns_score(provider, stop=None, report=lambda **kw: None):
    times, counts, errors = [], {}, {}
    total = 0
    for ip in provider[1:3]:
        probes = [(kind, name, kind, {}) for _ in range(4)
                  for name in ('example.org.', 'example.com.') for kind in DNS_CHECKS[:2]]
        probes.extend([('TCP', 'example.org.', 'A', dict(tcp=True)),
                       ('NXDOMAIN', 'absent.example.org.', 'A', dict(status='NXDOMAIN')),
                       ('DNSSEC AD', 'cloudflare.com.', 'A', dict(signed=True)),
                       ('DNSSEC SERVFAIL', 'dnssec-failed.org.', 'A',
                        dict(signed=True, status='SERVFAIL'))])
        for check, name, kind, options in probes:
            if stop and stop.is_set():
                raise Stopped
            report(stage=check, target=ip+'  '+name)
            value = answer(ip, name, kind, **options)
            total += 1
            if isinstance(value, int):
                times.append(value)
                counts[check] = counts.get(check, 0)+1
            else:
                key = (ip, check, value or 'No reply')
                errors[key] = errors.get(key, 0)+1
            times.sort()
            p95 = times[(95*len(times)-1)//100] if times else 0
            median = int(statistics.median(times)) if times else 0
            report(attempts=total, passed=len(times), median=median, p95=p95,
                   counts=counts.copy(), errors=errors.copy())
    return len(times), p95, median, [counts.get(k) == 2 for k in DNS_CHECKS[2:]]


def rank_dns(scores, policy):
    return sorted(range(len(scores)), key=lambda i: (PROVIDERS[i][3] != policy,
                  -scores[i][0], scores[i][1], scores[i][2]))


URL = re.compile(r'https://(?:[a-zA-Z0-9-]+\.)+[a-zA-Z]{2,63}(?:/[a-zA-Z0-9_-]+)+')
UBUNTU = ['https://archive.ubuntu.com/ubuntu', 'https://mirrors.edge.kernel.org/ubuntu',
          'https://mirror.math.princeton.edu/pub/ubuntu']
IRAN = ['https://mirror.arvancloud.ir/ubuntu', 'https://mirror.iranserver.com/ubuntu',
        'https://ir.archive.ubuntu.com/ubuntu']


def archive_list(distro, path, region):
    if path == 'ubuntu':
        return IRAN if region else UBUNTU
    if region:
        return [s.rsplit('/', 1)[0]+'/'+path for s in IRAN[:2]]
    return [('https://deb.debian.org/debian' if distro == 'debian' else
             'https://ports.ubuntu.com/ubuntu-ports'), 'https://mirrors.edge.kernel.org/'+path]


def isolated_index(root, url, suite, arch, key):
    # Load no system hooks, source fragments, credentials or other archives.
    (root/'empty').mkdir()
    (root/'lists/partial').mkdir(parents=True)
    (root/'sources.list').write_text(f'deb [arch={arch} signed-by={key}] {url} {suite} main\n')
    conf = root/'apt.conf'
    conf.write_text(f'''Dir::Etc "{root}";
Dir::Etc::parts "empty";
Dir::Etc::main "none";
Dir::Etc::sourceparts "empty";
Dir::Etc::sourcelist "sources.list";
Dir::State::lists "{root}/lists";
Dir::Cache "{root}";
Dir::Cache::pkgcache "";
Dir::Cache::srcpkgcache "";
Dir::Log "{root}";
Acquire::Languages "none";
Acquire::IndexTargets::deb::Packages::DefaultEnabled "false";
Acquire::https::AllowRedirect "false";
Acquire::Retries "0";
Acquire::https::Timeout "6";
APT::Update::Error-Mode "any";
''')
    env = dict(PATH='/usr/sbin:/usr/bin:/sbin:/bin', LC_ALL='C', APT_CONFIG=str(conf))
    return run('apt-get', 'update', timeout=30, env=env) is not None and any(
        (root/'lists').glob('*_InRelease'))


def download(url, dest, limit, sample=False):
    args = ['curl', '-q', '-fsS', '--proto', '=https', '--connect-timeout', '5',
            '--max-time', '15', '--max-filesize', str(limit), '-o', str(dest),
            '-w', '%{http_code} %{time_starttransfer} %{speed_download} %{size_download}']
    if sample:
        args += ['--range', '0-'+str(limit-1)]
    response = run(*args, url, timeout=17)
    if not response:
        raise ValueError
    status, first, speed, size = map(float, response.split())
    if status != (206 if sample else 200):
        raise ValueError
    if not 0 < size <= limit or (sample and size != limit):
        raise ValueError
    return round(first*1000), int(speed/1024)


def check_archive(url, distro, code, arch, suites, report=lambda **kw: None):
    if not URL.fullmatch(url):
        return None
    key = f'/usr/share/keyrings/{distro}-archive-keyring.gpg'
    try:
        with tempfile.TemporaryDirectory(prefix='sentinel-apt-') as folder:
            root = Path(folder)
            signed, cleartext = root/'InRelease', root/'Release'
            for suite in suites:
                report(stage='Metadata', target=suite)
                download(f'{url}/dists/{suite}/InRelease', signed, 2**20)
                report(stage='Signature')
                cleartext.unlink(missing_ok=True)
                if shutil.which('gpgv'):
                    verified = run('gpgv', '--keyring', key, '--output', str(cleartext), str(signed))
                else:
                    verified = run('sqv', '--keyring', key, '--cleartext', '--output',
                                   str(cleartext), str(signed))
                if verified is None:
                    return None
                report(stage='Suite')
                data = read(cleartext)
                fields = dict(x.split(': ', 1) for x in data.splitlines()
                              if ': ' in x and not x.startswith(' '))
                match = 'Codename' if distro == 'debian' else 'Suite'
                if fields['Origin'].lower() != distro or fields[match] != suite:
                    return None
                report(stage='Architecture')
                if arch not in fields['Architectures'].split() or not re.search(
                        rf' main/binary-{arch}/Packages\.xz$', data, re.M):
                    return None
                report(stage='Freshness')
                now = datetime.now(timezone.utc)
                age = (now-parsedate_to_datetime(fields['Date'])).total_seconds()
                if age < -10 or (suite.endswith('-updates') and age > 604800):
                    return None
                if 'Valid-Until' in fields and parsedate_to_datetime(fields['Valid-Until']) <= now:
                    return None
                if suite.endswith('-updates'):
                    report(age=max(0, int(age/60)))
            report(stage='APT', signed=True, target=code+' · '+arch)
            if not isolated_index(root, url, code, arch, key):
                return None
            sample = f'{url}/dists/{code}/main/binary-{arch}/Packages.xz'
            samples = []
            for n in range(1, 4):
                report(stage='Transfer', apt=True, target=f'Packages.xz · {n}/3')
                samples.append(download(sample, root/'part', 2**20, True))
                first, speed = [round(statistics.median(v)) for v in zip(*samples)]
                report(samples=n, first=first, speed=speed)
            return first, speed
    except (ValueError, KeyError, TypeError, OSError, OverflowError):
        return None
