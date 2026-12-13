"""Live, read-only comparisons. Only a separate detail dialog can stage a pick."""
import queue
from dataclasses import dataclass, field


@dataclass
class Result:
    name: str
    address: str
    stage: str = 'Queued'
    target: str = ''
    finished: bool = False
    passed: int = 0
    attempts: int = 0
    median: int = 0
    p95: int = 0
    counts: dict = field(default_factory=dict)
    errors: dict = field(default_factory=dict)
    signed: bool = False
    apt: bool = False
    age: int = -1
    samples: int = 0
    first: int = 0
    speed: int = 0

    def eligible(self, dns):
        return self.finished and (self.passed == 40 if dns else
                                  self.signed and self.apt and self.samples == 3)


def compare_worker(index, row, events, stop, host, dns):
    def report(**data):
        if stop.is_set():
            raise Stopped
        events.put((index, data))

    _worker.stop = stop
    try:
        if stop.is_set():
            return
        if dns:
            dns_score(PROVIDERS[index], stop, report)
        else:
            check_archive(row.address, host.distro, host.code, host.arch, host.suites, report)
        report(finished=True)
    except Stopped:
        pass
    finally:
        del _worker.stop


def ordered(rows, dns, policy):
    if dns:
        scores = [(r.passed, r.p95, r.median, []) for r in rows]
        return rank_dns(scores, policy)
    return sorted(range(len(rows)), key=lambda i: (not rows[i].eligible(False),
                                                   -rows[i].speed, rows[i].first))


def best(rows, order, dns, policy):
    return next((i for i in order if rows[i].eligible(dns) and
                 (not dns or PROVIDERS[i][3] == policy)), None)


def meter(done, total, size):
    filled = size*done//total
    return '['+'='*filled+' '*(size-filled)+f'] {done}/{total}'


def short(label, span):
    text = ''.join(wrap(label, 1000))
    if sum(map(width, text)) <= span:
        return text
    return next(wrap(text, span-1), '')+'…'


def columns(w, dns, row=None, mark='', live=False):
    wide = w >= 56
    if dns:
        sizes = [8, 8, 7, 12] if wide else [6, 6, 6]
        headers = ['Passed', 'Med ms', 'p95 ms', 'Check'] if wide else ['OK', 'Med', 'p95']
        if row:
            state = ('Passed' if row.eligible(True) else 'Partial') if row.finished else row.stage
            data = [f'{row.passed}/{row.attempts}' if row.attempts else '—',
                    row.median if row.passed else '—', row.p95 if row.passed else '—', T(state)]
    else:
        sizes = [8, 9, 10, 10] if wide else [5, 6, 9]
        headers = ['APT', 'Samples', 'First ms', 'MiB/s'] if wide else ['APT', 'Runs', 'MiB/s']
        if live and wide:
            sizes[2], headers[2] = 11, 'Stage'
        if row:
            data = ['OK' if row.apt else ('!' if row.finished else '—'), f'{row.samples}/3']
            if wide:
                if live:
                    state = ('Passed' if row.eligible(False) else 'Failed') if row.finished else row.stage
                    data.append(T(state))
                else:
                    data.append(row.first if row.samples else '—')
            data.append(f'{row.speed/1024:.2f}' if row.samples else '—')
    label = row.name if row else T('Provider' if dns else 'Mirror')
    space = min(24 if dns else 19, w-2-sum(sizes))
    cells = [(2, mark), (space, short(label, space-1))]
    for span, value in zip(sizes, data if row else map(T, headers)):
        cells.append((span, short(str(value), span-1)))
    remaining = w-sum(n for n, _ in cells)
    if dns and remaining >= 49:
        group = T('Policy')
        if row:
            policy = next((p[3] for p in PROVIDERS if p[0] == row.name), None)
            group = T(POLICIES[policy]) if policy is not None else ''
        cells.append((18, short(group, 17)))
        remaining -= 18
    if remaining:
        extra = ''
        if remaining >= 15:
            extra = (row.address if dns else row.address[8:]) if row else T('Address')
        cells.append((remaining, short(extra, remaining)))
    return cells


def result_detail(ui, rows, i, dns, host):
    r = rows[i]
    if dns:
        checks = [T('Passed')+f'  {r.passed}/40 · '+T('Median')+f'  {r.median} ms · p95  {r.p95} ms']
        checks += [f'{key}  {r.counts.get(key, 0)}/{16 if key in DNS_CHECKS[:2] else 2}'
                  for key in DNS_CHECKS]
        checks.extend(f'! {ip}  {key} · {T(reason)} ×{count}'
                      for (ip, key, reason), count in r.errors.items())
        if not r.eligible(True):
            checks.append('! '+T('Incomplete checks. Manual choice only.'))
        if not r.passed:
            notice(ui, r.name, r.address+'\n'+'\n'.join(checks))
            return None
        return pair(ui, PROVIDERS[i], '\n'.join(checks), not r.eligible(True))
    info = [r.address, host.code+' · '+host.arch,
            'InRelease  '+('OK' if r.signed else '—'), 'APT  '+('OK' if r.apt else '—'),
            T('Samples')+f'  {r.samples}/3']
    if r.age >= 0:
        info.append(T('Updates age')+f'  {r.age} min')
    if r.samples:
        info += [T('First byte')+f'  {r.first} ms', T('Median')+f'  {r.speed/1024:.2f} MiB/s']
    if not r.eligible(False):
        info += ['! '+T('Failed at')+'  '+T(r.stage), r.target, T('This mirror cannot be selected.')]
        notice(ui, r.name, '\n'.join(info))
        return None
    if i == 0:
        info.append(T('Current archive')+'  '+host.archive)
    else:
        info.append(T('Security sources stay unchanged.'))
    action = 'Keep current' if i == 0 else 'Add mirror to plan'
    if ui.choose(r.name, ['Back', action], '\n'.join(info)) == 1:
        if i == 0:
            notice(ui, 'Keeping current mirror', host.archive)
            return 'keep'
        return r.address
    return None


def comparison_frame(ui, rows, dns, policy, order, index, done, elapsed, planned):
    w, h = ui.dimensions()
    total = len(rows)
    winner = best(rows, order, dns, policy) if done else None
    focus = rows[order[index]]
    lines = []
    if done:
        if winner is not None:
            headline = T('Best overall')+' · '+rows[winner].name
        else:
            headline = T('No 40/40 in this policy') if dns else T('No verified mirror')
        lines.append(('head' if winner is not None else 'warn', headline))
    else:
        count = sum(r.attempts if dns else int(r.finished) for r in rows)
        lines.append(('head', meter(count, total*40 if dns else total, min(30, w-19))+f'  {elapsed}s'))
    if dns:
        hint = T(POLICIES[policy])+' · '+T('Times in ms')
    else:
        hint = T('Current')+' · '+rows[0].name
    lines.append(('dim', hint))
    if h >= 14:
        lines.append(('dim', T('In plan')+'  '+short(planned, w-12)))
        if dns:
            lines.append(('dim', T('Passed / attempted · Lower p95 is better')))
        else:
            lines.append(('dim', T('Three samples · Higher MiB/s is better')))
    lines.append(('head', columns(w, dns, live=not done)))
    room = min(total, max(1, h-len(lines)-3))
    top = max(0, min(index-room//2, total-room))
    for pos in range(top, top+room):
        i = order[pos]
        row = rows[i]
        mark = ('>' if pos == index else ' ')+('*' if i == winner else ' ')
        style = 'active' if pos == index else ('warn' if row.finished and not row.eligible(dns) else 'text')
        lines.append((style, columns(w, dns, row, mark, not done)))
    lines.append(('head', f'{index+1}/{total}  '+focus.name))
    if not focus.finished:
        detail = T(focus.stage)+'  '+focus.target
    elif focus.eligible(dns):
        detail = T('Passed')+' · '+focus.address
    elif dns:
        misses = [k for k in DNS_CHECKS if any(key == k for _, key, _ in focus.errors)]
        detail = T('Failed')+'  '+', '.join(misses)
    else:
        detail = T('Failed at')+'  '+T(focus.stage)+'  '+focus.target
    lines.append(('dim' if not focus.finished or focus.eligible(dns) else 'warn', short(detail, w)))
    if done:
        if len(lines)+1 < h:
            if dns:
                action = 'Enter to review a manual choice' if not focus.eligible(True) else 'Enter to review this pair'
                if not focus.passed:
                    action = 'Enter to inspect failures'
            elif not focus.eligible(False):
                action = 'Enter to inspect failures'
            else:
                action = 'Enter to review this mirror'
            lines.append(('head', T(action)))
        lines.append(('dim', T('F policy · T retry · Esc back' if dns else 'T retry · Esc back')))
    else:
        running = next((r for r in rows if not r.finished and r.stage != 'Queued'), None)
        status = T('Tests in progress')
        if running and running is not focus:
            status = running.name+' · '+T(running.stage)+'  '+running.target
        lines.append(('head', short(status, w)))
    foot = T('↑↓ Move · Enter details · Q quit') if done else T('↑↓ Inspect · Esc stop · Q quit')
    ui.draw(lines, foot)


def comparison(ui, host, dns, rows, planned, policy=0):
    # Workers publish facts. Only the controlling thread draws or reads keys.
    events, stop = queue.SimpleQueue(), threading.Event()
    start = time.monotonic()
    order, index = list(range(len(rows))), 0
    done = False
    with concurrent.futures.ThreadPoolExecutor(max_workers=4 if dns else 1) as pool:
        tasks = [pool.submit(compare_worker, i, row, events, stop, host, dns)
                 for i, row in enumerate(rows)]
        try:
            while True:
                while not events.empty():
                    i, data = events.get()
                    vars(rows[i]).update(data)
                if not done and all(r.finished for r in rows):
                    done = True
                    order = ordered(rows, dns, policy)
                    index = 0
                for task in tasks:
                    if task.done():
                        task.result()
                comparison_frame(ui, rows, dns, policy, order, index, done,
                                 int(time.monotonic()-start), planned)
                key = ui.key(tick=not done).lower()
                if key == 'q':
                    raise Cancel
                if key == 'back':
                    return None
                if ui.size.columns < 36 or ui.size.lines < 14:
                    continue
                if key in ('l','p','r'):
                    ui.mode(key)
                elif key in ('down','j','right','\t'):
                    index = (index+1) % len(rows)
                elif key in ('up','k','left'):
                    index = (index-1) % len(rows)
                elif done and key == 'f' and dns:
                    policy = (policy+1) % len(POLICIES)
                    order, index = ordered(rows, dns, policy), 0
                elif done and key == 't':
                    return ('retry', policy) if dns else 'retry'
                elif done and key in ('\r','\n',' '):
                    while True:
                        try:
                            result = result_detail(ui, rows, order[index], dns, host)
                            break
                        except Redraw:
                            continue
                    if result:
                        return result
        finally:
            stop.set()
            for task in tasks:
                task.cancel()


def dns_test(ui, host, plan):
    if not shutil.which('dig'):
        notice(ui, 'Install dnsutils to test DNS. Manual selection is available.')
        return None
    policy = ui.choose('Recommendation policy', POLICIES)
    if policy is None:
        return None
    info = '\n'.join('  '.join(p[:3]) for p in PROVIDERS)
    info += '\n'+T('320 public queries over UDP and TCP. No private hostnames. Results include process time.')
    while ui.choose('Contact these DNS providers?', ['Cancel', 'Run tests'], info) == 1:
        rows = [Result(name, a+' / '+b) for name, a, b, _ in PROVIDERS]
        result = comparison(ui, host, True, rows, display_dns(plan.dns), policy)
        if not isinstance(result, tuple):
            return result
        policy = result[1]
    return None


def mirror_rows(urls):
    labels = dict(zip(UBUNTU+IRAN, ('Ubuntu Archive', 'Kernel.org', 'Princeton',
                                    'ArvanCloud', 'IranServer', 'Ubuntu IR')))
    return [Result(labels.get(url, url.split('/')[2]), url) for url in urls]
