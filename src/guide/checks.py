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


def run(*args, timeout=6, env=None):
    try:
        result = subprocess.run(args, stdin=subprocess.DEVNULL, capture_output=True,
                                timeout=timeout, env=env or dict(os.environ, LC_ALL='C'), check=True)
        return result.stdout.decode('utf-8', 'replace').strip()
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
    if not out or f'status: {status},' not in out:
        return None
    if status == 'NOERROR':
        if signed and not re.search(r'flags:[^;]*\bad\b', out):
            return None
        values = [x.split()[-1] for x in out.splitlines()
                  if re.match(re.escape(name)+r'\s+\d+\s+IN\s+'+kind+r'\s+', x, re.I)]
        if not values:
            return None
        try:
            if not all(ipaddress.ip_address(x).is_global and
                       ipaddress.ip_address(x).version == (6 if kind == 'AAAA' else 4)
                       for x in values):
                return None
        except ValueError:
            return None
    return round((time.monotonic()-start)*1000)


def dns_score(provider, stop=None):
    def probe(*args, **kwargs):
        if stop is not None and stop.is_set():
            return None
        return answer(*args, **kwargs)
    times, checks = [], []
    for ip in provider[1:3]:
        # 16 regular lookups plus four protocol and validation checks per endpoint.
        for _ in range(4):
            for name in ('example.org.', 'example.com.'):
                for kind in ('A', 'AAAA'):
                    value = probe(ip, name, kind)
                    if value is not None:
                        times.append(value)
        checks.append([probe(ip, 'example.org.', 'A', tcp=True),
                       probe(ip, 'absent.example.org.', 'A', status='NXDOMAIN'),
                       probe(ip, 'cloudflare.com.', 'A', signed=True),
                       probe(ip, 'dnssec-failed.org.', 'A', signed=True, status='SERVFAIL')])
    flags = [all(v is not None for v in group) for group in zip(*checks)]
    times += [v for group in checks for v in group if v is not None]
    times.sort()
    return (len(times), times[(95*len(times)-1)//100] if times else 0,
            int(statistics.median(times)) if times else 0, flags)


def rank_dns(scores, policy):
    return sorted(range(len(scores)), key=lambda i: (PROVIDERS[i][3] != policy,
                  -scores[i][0], scores[i][1], scores[i][2]))


def dns_test(ui):
    if not shutil.which('dig'):
        notice(ui, 'Install dnsutils to test DNS. Manual selection is available.')
        return None
    policy = ui.choose('Recommendation policy', POLICIES)
    if policy is None:
        return None
    info = '\n'.join('  '.join(p[:3]) for p in PROVIDERS)
    info += '\n'+T('320 public queries over UDP and TCP. No private hostnames. Results include process time.')
    if ui.choose('Contact these DNS providers?', ['Cancel', 'Run tests'], info) != 1:
        return None
    scores = [None]*len(PROVIDERS)
    ui.status(T('Testing DNS')+' 0/8')
    stop = threading.Event()
    with concurrent.futures.ThreadPoolExecutor(max_workers=4) as pool:
        futures = {pool.submit(dns_score, p, stop): i for i, p in enumerate(PROVIDERS)}
        try:
            for n, task in enumerate(concurrent.futures.as_completed(futures), 1):
                scores[futures[task]] = task.result()
                ui.status(T('Testing DNS')+f' {n}/8')
        finally:
            stop.set()
    order = rank_dns(scores, policy)
    winner = next((i for i in order if scores[i][0] == 40 and PROVIDERS[i][3] == policy), None)
    while True:
        labels = []
        for i in order:
            count, p95, median, flags = scores[i]
            labels.append(f'{PROVIDERS[i][0]} {count}/40  {median}/{p95} ms')
        title = T('Best overall')+' · '+(PROVIDERS[winner][0] if winner is not None else '—')
        i = ui.choose(title, ['Keep current']+labels, T('Median / p95 · Choose a row for checks'))
        if i is None or i == 0:
            return None if i is None else 'keep'
        idx = order[i-1]
        flags = scores[idx][3]
        info = '\n'.join(k+(' OK' if v else ' !') for k, v in zip(
            ('TCP', 'NXDOMAIN', 'DNSSEC AD', 'DNSSEC SERVFAIL'), flags))
        if scores[idx][0] == 40:
            result = pair(ui, PROVIDERS[idx], info)
            if result:
                return result
        else:
            notice(ui, 'Incomplete results', info)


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


def check_archive(url, distro, code, arch, suites):
    if not URL.fullmatch(url):
        return None
    key = f'/usr/share/keyrings/{distro}-archive-keyring.gpg'
    try:
        with tempfile.TemporaryDirectory(prefix='sentinel-apt-') as folder:
            root = Path(folder)
            signed, cleartext = root/'InRelease', root/'Release'
            for suite in suites:
                download(f'{url}/dists/{suite}/InRelease', signed, 2**20)
                cleartext.unlink(missing_ok=True)
                if shutil.which('gpgv'):
                    verified = run('gpgv', '--keyring', key, '--output', str(cleartext), str(signed))
                else:
                    verified = run('sqv', '--keyring', key, '--cleartext', '--output',
                                   str(cleartext), str(signed))
                if verified is None:
                    return None
                data = read(cleartext)
                fields = dict(x.split(': ', 1) for x in data.splitlines()
                              if ': ' in x and not x.startswith(' '))
                match = 'Codename' if distro == 'debian' else 'Suite'
                if fields['Origin'].lower() != distro or fields[match] != suite:
                    return None
                if arch not in fields['Architectures'].split() or not re.search(
                        rf' main/binary-{arch}/Packages\.xz$', data, re.M):
                    return None
                now = datetime.now(timezone.utc)
                age = (now-parsedate_to_datetime(fields['Date'])).total_seconds()
                if age < -10 or (suite.endswith('-updates') and age > 604800):
                    return None
                if 'Valid-Until' in fields and parsedate_to_datetime(fields['Valid-Until']) <= now:
                    return None
            if not isolated_index(root, url, code, arch, key):
                return None
            sample = f'{url}/dists/{code}/main/binary-{arch}/Packages.xz'
            samples = [download(sample, root/'part', 2**20, True) for _ in range(3)]
            return tuple(statistics.median(values) for values in zip(*samples))
    except (ValueError, KeyError, TypeError, OSError, OverflowError):
        return None
