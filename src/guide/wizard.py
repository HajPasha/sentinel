"""Eight-step guided setup. Only the final confirmed record can reach Bash."""

STEPS = ['Inspection', 'Timezone', 'DNS', 'Mirrors', 'Updates', 'Tools', 'Swap', 'Review']
TOOLS = [
    ('ca-certificates', 'Trusted certificates'), ('curl', 'URL transfers'),
    ('git', 'Version control'), ('unzip', 'Extract ZIP files'),
    ('htop', 'Process monitor'), ('tmux', 'Terminal sessions'),
    ('ncdu', 'Disk usage'), ('jq', 'JSON processing'),
    ('dnsutils', 'DNS queries'), ('mtr-tiny', 'Network paths'), ('iputils-ping', 'Reachability'),
]
GROUPS = [('Essentials', 0, 4), ('Administration', 4, 8), ('Network utilities', 8, 11)]


@dataclass
class Plan:
    zone: str = 'keep'
    dns: str = 'keep'
    mirror: str = 'keep'
    apt: str = 'keep'
    skipped: bool = False
    packages: set = field(default_factory=set)
    swap: str = 'keep'
    tuning: str = 'keep'

    def record(self):
        return [self.zone, self.dns, self.mirror, self.apt,
                ','.join(sorted(self.packages)) or 'skip', self.swap, self.tuning]


def notice(ui, title, info=''):
    ui.choose(title, ['Back'], info)


def display_dns(value):
    if value == 'keep':
        return T('Keep current')
    name = next((name for name, a, b, _ in PROVIDERS if value == a+','+b), T('Custom IPv4'))
    return name+' · '+value.replace(',', ' / ')


def plan_pick(ui, title, options, info, planned):
    if planned == 'keep':
        return ui.choose(title, options, info)
    i = ui.choose(title, ['Continue with plan']+options, info+'\n'+T('In plan')+'  '+planned)
    return None if i is None else i-1


def staged(ui, host, label, value):
    message = T(label)+'  '+value+'\n'
    message += T('Preview only. Nothing applied.') if host.preview else T('Pending final approval.')
    ui.choose('Added to plan', ['Continue'], message)


def pair(ui, provider, checks='', partial=False):
    name, a, b, policy = provider
    info = '\n'.join([T(POLICIES[policy]), a+'  '+b, checks,
                      '! '+T('Global DNS may affect VPN or private names.')])
    action = 'Add manually despite failures' if partial else 'Add DNS pair to plan'
    if ui.choose(name, ['Back', action], info) == 1:
        return a+','+b
    return None


def choose_dns(ui, host, plan):
    while True:
        options = ['Keep current', 'Test DNS providers', 'Choose manually', 'Custom IPv4']
        info = resolver_info()
        if not host.resolved:
            info += '\n! '+T('Testing only. An active systemd-resolved stub is required.')
        i = plan_pick(ui, 'DNS servers', options, info,
                      display_dns(plan.dns) if plan.dns != 'keep' else 'keep')
        if i == -1:
            return plan.dns
        if i is None or i == 0:
            return 'keep' if i == 0 else None
        value = None
        if i == 1:
            value = dns_test(ui, host, plan)
        elif i == 2:
            index = ui.choose('Choose manually', [
                name+' · '+T(POLICIES[p])+'  '+a+' / '+b for name, a, b, p in PROVIDERS])
            if index is not None:
                value = pair(ui, PROVIDERS[index])
        else:
            text = ui.input('One or two IPv4 addresses, separated by a space', 31)
            if text is not None:
                try:
                    ips = [ipaddress.IPv4Address(x) for x in text.split()]
                    if not 1 <= len(ips) <= 2 or len(set(ips)) != len(ips) or any(
                            x.is_multicast or x.is_unspecified for x in ips):
                        raise ValueError
                    value = ','.join(map(str, ips))
                except ValueError:
                    notice(ui, 'Invalid IPv4 addresses')
        if value and value != 'keep' and not host.resolved:
            notice(ui, 'Testing only. An active systemd-resolved stub is required.')
        elif value:
            return value


def choose_archive(ui, host, plan):
    while True:
        i = plan_pick(ui, 'Package mirrors', ['Keep current', 'Test current mirror',
                      'International', 'Iranian', 'Custom HTTPS mirror'],
                      T('Current archive')+'  '+(host.archive or '—')+'\n'+host.code+' · '+host.arch,
                      plan.mirror)
        if i == -1:
            return plan.mirror
        if i is None or i == 0:
            return 'keep' if i == 0 else None
        if not host.files or not host.archive:
            notice(ui, 'No eligible archive. Mixed or custom sources are preserved.')
            continue
        urls = ['https://'+host.archive.split('://', 1)[-1]]
        if i in (2, 3):
            urls += archive_list(host.distro, host.path, i == 3)
        if i == 4:
            url = ui.input('HTTPS archive root without credentials or query')
            if url is None:
                continue
            url = url.rstrip('/')
            if not URL.fullmatch(url):
                notice(ui, 'Invalid HTTPS archive URL')
                continue
            urls.append(url)
        urls = list(dict.fromkeys(urls))
        if not shutil.which('curl') or not (shutil.which('gpgv') or shutil.which('sqv')):
            notice(ui, 'Mirror checks need curl and gpgv or sqv.')
            continue
        info = T('Current')+' · '+urls[0]+'\n'+'\n'.join(urls[1:])+'\n'
        info += T('Signed indexes, isolated APT, then three 1 MiB samples per mirror.')
        while ui.choose('Contact these mirrors?', ['Cancel', 'Run tests'], info) == 1:
            planned = T('Keep current') if plan.mirror == 'keep' else plan.mirror
            result = comparison(ui, host, False, mirror_rows(urls), planned)
            if result == 'retry':
                continue
            if result:
                return result
            break


def choose_tools(ui, host, plan):
    saved = plan.packages.copy()
    cursor = 0
    while True:
        options = ['Continue', 'Skip all optional tools', 'All missing']
        options += [name for name, _, _ in GROUPS]
        for name, purpose in TOOLS:
            state = T('Installed') if name in host.installed else (
                '[x]' if name in plan.packages else '[ ]')
            options.append(f'{state} {name} · {T(purpose)}')
        choice = ui.choose('Optional tools', options, T('Selected')+f'  {len(plan.packages)}', cursor)
        if choice is None:
            plan.packages = saved
            return False
        if choice < 2:
            if choice == 1:
                plan.packages.clear()
            return True
        cursor = choice
        if choice == 2:
            start, end = 0, len(TOOLS)
        elif choice < 6:
            _, start, end = GROUPS[choice-3]
        else:
            start, end = choice-6, choice-5
        names = {name for name, _ in TOOLS[start:end]} - host.installed
        if names <= plan.packages:
            plan.packages -= names
        else:
            plan.packages |= names


def choose_swap(ui, host, plan):
    options = ['Keep current']
    if host.swap_ok and host.fs in ('ext4', 'xfs') and (host.managed != 'none' or not host.swap_paths):
        options.append('Create swap file' if host.managed == 'none' else 'Resize managed swap')
    if host.swap_ok and host.swap_paths:
        options.append('Review swappiness')
    info = f'RAM {host.ram} MiB · {host.fs} {host.free} MiB\n'
    info += (host.swap_paths or T('No active swap'))+f'\nvm.swappiness = {host.swappiness}'
    if host.swap_paths and host.managed == 'none':
        info += '\n'+T('Existing external swap will be preserved.')
    if not host.swap_ok:
        info += '\n'+T('Inspection only on this system.')
    while True:
        pick = ui.choose('Swap and memory', options, info)
        if pick is None:
            return False
        if not pick:
            plan.swap = plan.tuning = 'keep'
            return True
        tuning = options[pick] == 'Review swappiness'
        if tuning:
            prompt = 'Swappiness 0–200'
        else:
            suggested = 1024 if host.ram < 1300 else (4096 if host.ram > 4096 else 2048)
            prompt = T('New size in MiB · suggested')+f' {suggested}'
        text = ui.input(prompt, 5)
        if text is None:
            continue
        if text.isdecimal():
            size = int(text)
            if tuning and size <= 200:
                plan.tuning = str(size) if str(size) != host.swappiness else 'keep'
                plan.swap = 'keep'
                return True
            if (not tuning and host.fs in ('ext4', 'xfs') and
                    256 <= size <= min(65536, host.free-1024)):
                plan.swap = str(size) if size != host.managed_size else 'keep'
                plan.tuning = 'keep'
                return True
        notice(ui, 'Invalid value or insufficient disk space. Leave 1 GiB free.')


def summary(plan, host):
    lines = []
    def show(label, value):
        lines.append(T(label)+'  '+(T('Keep current') if value == 'keep' else value))
    show('Timezone', host.zone+' → '+(plan.zone if plan.zone != 'keep' else host.zone))
    show('DNS', display_dns(plan.dns))
    if plan.dns != 'keep':
        lines.append('/etc/systemd/resolved.conf.d/90-sentinel.conf')
        lines.append('! '+T('Global DNS may affect VPN or private names.'))
    show('Mirrors', plan.mirror)
    if plan.mirror != 'keep':
        lines.append(host.files)
        lines.append(T('Security sources stay unchanged.'))
    refresh = plan.packages or plan.mirror != 'keep'
    apt = 'upgrade' if plan.apt == 'upgrade' else ('refresh' if refresh else 'keep')
    show('Updates', T('Yes (recommended)') if plan.apt == 'upgrade' else T('No, skip'))
    lines.append('APT: '+apt)
    if apt != 'keep':
        lines.append(T('Refresh package indexes'))
    show('Tools', ', '.join(sorted(plan.packages)) or 'keep')
    if plan.packages or plan.apt == 'upgrade':
        lines.append('! '+T('Packages may restart services. Upgrades cannot be rolled back.'))
    show('Swap', plan.swap if plan.swap == 'keep' else plan.swap+' MiB')
    if plan.swap != 'keep':
        new = '/sentinel-alt.swap' if host.managed == '/sentinel.swap' else '/sentinel.swap'
        lines += [new+' → /etc/fstab', '! '+T('Disk swap may contain sensitive data.')]
    show('Swappiness', plan.tuning)
    if plan.tuning != 'keep':
        lines.append('/etc/sysctl.d/99-zz-sentinel-swap.conf')
    if plan.zone != 'keep':
        lines.append('/var/backups/sentinel-time.*')
    if any(v != 'keep' for v in (plan.dns, plan.mirror, plan.swap, plan.tuning)):
        lines.append('/var/backups/sentinel/')
    lines.append(T('A failure stops later actions. Completed changes may remain.'))
    if host.preview:
        lines.append(T('Dry run. No changes applied.'))
    return '\n'.join(lines)


def wizard(ui, host):
    plan = Plan()
    ui.steps = STEPS
    step, editing = 1, False
    while True:
        ui.step = step
        try:
            if step == 1:
                cols, rows = os.get_terminal_size(ui.stream.fileno())
                layout = 'Plain' if ui.plain else ('Navigator' if cols >= 80 and rows >= 24 else 'Focus')
                manager = 'systemd-resolved' if host.resolved else '/etc/resolv.conf'
                direction = 'RTL' if language == 'fa' else 'LTR'
                info = (f'{host.os} · {host.arch}\n{host.virt} · {host.cpu} CPU · {host.zone}\n'
                        f'RAM {host.ram} MiB · Swap {host.swap} MiB\n'
                        f'{host.fs} · {host.free} MiB '+T('free')+'\n'
                        f'{cols}×{rows} · {layout} · '+os.getenv('TERM','')+'\n'
                        f'DNS · {manager}\n'
                        f'UTF-8 · {language} {direction} · آزمایش /swapfile\n'+T('L language · R RTL · P plain'))
                choice = ui.choose('System and display', ['Continue'], info)
            elif step == 2:
                zones = ['keep', 'Asia/Tehran', 'select', 'UTC']
                choice = ui.choose('Timezone', ['Keep current', 'Asia/Tehran', T('Other zone')+' · tzdata', 'UTC'],
                                   host.zone, zones.index(plan.zone))
                if choice is not None:
                    plan.zone = zones[choice]
            elif step == 3:
                choice = choose_dns(ui, host, plan)
                if choice:
                    changed = plan.dns != choice
                    plan.dns = choice
                    if changed:
                        staged(ui, host, 'DNS', display_dns(choice))
            elif step == 4:
                choice = choose_archive(ui, host, plan)
                if choice:
                    changed = plan.mirror != choice
                    plan.mirror = choice
                    if changed:
                        staged(ui, host, 'Mirrors', host.archive if choice == 'keep' else choice)
            elif step == 5:
                choice = ui.choose('Start system package updates?',
                                   ['Yes (recommended)', 'No, skip'],
                                   T('Refresh lists and upgrade after final approval.')+'\n! '+
                                   T('Services may restart. A reboot may be needed.'),
                                   1 if plan.skipped else 0)
                if choice is not None:
                    plan.apt = 'keep' if choice else 'upgrade'
                    plan.skipped = bool(choice)
            elif step == 6:
                choice = 0 if choose_tools(ui, host, plan) else None
            elif step == 7:
                choice = 0 if choose_swap(ui, host, plan) else None
            else:
                changed = plan.record() != Plan().record()
                options = ['Finish'] if host.preview or not changed else ['Cancel', 'Confirm changes']
                choice = ui.choose('Review plan', options+STEPS[1:7], summary(plan, host))
                if choice is not None:
                    if choice >= len(options):
                        step = choice-len(options)+2
                        editing = True
                        continue
                    if choice == 1 and changed and not host.preview:
                        if ui.input('Type YES to apply this plan', 8) == 'YES':
                            return ['apply', language]+plan.record()
                        continue
                    return []
            if choice is None and step == 1:
                return []
            step = 8 if editing else step+(-1 if choice is None else 1)
            editing = False
        except Redraw:
            continue


def main(args):
    global language
    from types import SimpleNamespace
    host = SimpleNamespace()
    (language, mode, host.os, host.arch, host.virt, host.cpu, host.zone, host.ram,
     host.swap, host.fs, host.free, host.distro, host.code, host.path, host.archive,
     host.files, host.managed, host.managed_size, host.swap_paths, host.swappiness,
     resolved, swap_ok, installed) = args
    host.free, host.ram, host.managed_size = map(int, (host.free, host.ram, host.managed_size))
    host.resolved, host.swap_ok = resolved == 'yes', swap_ok == 'yes'
    host.preview = mode == 'preview'
    host.installed = set(installed.split())
    host.suites = [host.code, host.code+'-updates']
    if any(host.code+'-backports' in read(f) for f in host.files.splitlines()):
        host.suites.append(host.code+'-backports')
    with screen() as ui:
        if mode == 'home':
            while True:
                try:
                    pick = ui.choose('Sentinel', ['Guided setup', 'Troubleshooting',
                                                 'Audit and recovery', 'Profiles', 'Language', 'Exit'],
                                     host.os+' · '+host.arch)
                    if pick is None or pick == 5:
                        return []
                    if pick:
                        return ['menu', language, ('network','recovery','profiles','language')[pick-1]]
                    break
                except Redraw:
                    continue
        return wizard(ui, host)


if __name__ == '__main__':
    try:
        record = main(sys.argv[1:])
        if record:
            print('\n'.join(record))
    except (Cancel, KeyboardInterrupt):
        pass
    except (ValueError, OSError, termios.error):
        sys.exit(1)
