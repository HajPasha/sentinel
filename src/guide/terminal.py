"""Saffron terminal. All framing and direction choices are display-only."""
import os
import select
import sys
import termios
import tty
import unicodedata
from contextlib import contextmanager


class Cancel(Exception):
    pass


def clean(text):
    return ''.join(c for c in str(text) if c == '\u200c' or
                   unicodedata.category(c)[0] != 'C')


def width(c):
    if unicodedata.combining(c) or c == '\u200c':
        return 0
    return 2 if unicodedata.east_asian_width(c) in 'WF' else 1


def wrap(text, size):
    for line in str(text).splitlines():
        buf, cells = '', 0
        for c in clean(line):
            n = width(c)
            if cells + n > size:
                yield buf
                buf, cells = '', 0
            buf += c
            cells += n
        if buf:
            yield buf


def logical_or_visual(line, visual):
    if not visual or not any(unicodedata.bidirectional(c) == 'AL' for c in line):
        return line
    import ctypes as ct
    # FriBidiChar is a 32-bit Unicode scalar. Keep machine tokens in logical order.
    src = (ct.c_uint32 * len(line))(*map(ord, line))
    dst = (ct.c_uint32 * len(line))()
    direction = ct.c_uint32(0x111)
    try:
        lib = ct.CDLL("libfribidi.so.0")
        if lib.fribidi_log2vis(src, len(line), ct.byref(direction), dst, None, None, None):
            return ''.join(chr(c) for c in dst if c not in (0, 0xfeff))
    except (OSError, AttributeError):
        pass
    return line


@contextmanager
def screen():
    with open('/dev/tty', 'r+b', buffering=0) as stream:
        fd = stream.fileno()
        attrs = termios.tcgetattr(fd)
        try:
            tty.setcbreak(fd)
            stream.write(b'\033[?1049h\033[?25l')
            yield Terminal(stream)
        finally:
            termios.tcsetattr(fd, termios.TCSAFLUSH, attrs)
            stream.write(b'\033[0m\033[?25h\033[?1049l')


class Terminal:
    def __init__(self, stream):
        self.stream = stream
        self.visual = False
        self.plain = 'NO_COLOR' in os.environ or os.getenv('TERM') in ('linux', 'dumb')
        self.size = None
        self.step = 0
        self.steps = []
        self.resume = None

    def key(self, tick=False):
        while not select.select([self.stream], [], [], .2)[0]:
            if os.get_terminal_size(self.stream.fileno()) != self.size:
                return 'resize'
            if tick:
                return 'tick'
        k = self.stream.read(1)
        if k and os.get_terminal_size(self.stream.fileno()) != self.size:
            # Drop a key pressed while the old frame was disappearing.
            return 'resize'
        if not k or k == b'\x04':
            raise Cancel
        if k == b'\x1b':
            if select.select([self.stream], [], [], .08)[0]:
                if self.stream.read(1) in (b'[', b'O') and select.select([self.stream], [], [], .08)[0]:
                    return {b'A': 'up', b'B': 'down', b'C': 'right', b'D': 'left'}.get(self.stream.read(1), '')
            return 'back'
        return k.decode('ascii', 'ignore')

    def draw(self, lines, foot):
        cols, rows = self.size
        gold, dark = '38;2;255;194;91', '48;2;33;29;25'
        styles = dict(head=gold, dim='38;2;207;193;175', text='38;2;255;247;233',
                      active='1;38;2;33;29;25;48;2;255;194;91', warn='38;2;255;164;139')
        out = ['\033[H\033[2J']
        rtl = language == 'fa'
        wide = cols >= 80 and rows >= 24 and not self.plain and self.step
        rail = 20 if wide else 0
        body = cols - rail - 3

        def put(row, col, span, text, style):
            line = next(wrap(text, span), '')
            line = logical_or_visual(line, self.visual)
            pad = ' ' * max(0, span - sum(map(width, line)))
            if self.plain:
                color = '\033[0m'
            else:
                color = '\033[0;' + dark + ';' + styles[style] + 'm'
            out.append(f'\033[{row};{col}H' + color + (pad + line if rtl else line + pad))

        self.body = body
        if cols < 36 or rows < 14:
            put(1, 1, max(1, cols-1), '36 x 14   Q', 'warn')
        else:
            title = 'SENTINEL   ' + (f'{self.step:02}/08   ' + T(self.steps[self.step-1])
                                       if self.step else T('Choose a task'))
            put(1, 2, cols-3, title, 'head')
            n = int((cols-3) * self.step / 8)
            put(2, 2, cols-3, '=' * n + '-' * (cols-3-n), 'head')
            for i in range(rows-4):
                if wide:
                    v = f'{i+1:02} {T(self.steps[i])}' if i < 8 else ''
                    put(i+3, cols-rail if rtl else 2, rail-2, v,
                        'head' if self.step == i+1 else 'dim')
                style, text = lines[i] if i < len(lines) else ('text', '')
                col = 2 if rtl else 2+rail
                if isinstance(text, list):
                    # Position each field separately, including in visual RTL.
                    for span, value in (reversed(text) if rtl else text):
                        put(i+3, col, span, value, style)
                        col += span
                else:
                    put(i+3, col, body, text, style)
            put(rows-1, 2, cols-3, foot, 'head')
        self.stream.write((''.join(out)+'\033[0m').encode())

    def dimensions(self):
        self.size = os.get_terminal_size(self.stream.fileno())
        w, h = self.size
        return (max(12, w-3-(20 if w >= 80 and h >= 24 and self.step and not self.plain else 0)),
                max(4, h-4))

    def mode(self, key):
        global language
        if key == 'l':
            language = 'en' if language == 'fa' else 'fa'
        if key == 'r':
            self.visual = not self.visual
        if key == 'p':
            self.plain = not self.plain

    def choose(self, title, opts, info='', index=0):
        # Wrap facts separately. Page through long reviews before exposing consent.
        # A language change recomputes labels from source data. Restore a
        # highlight only when reopening the same question and action list.
        identity = (self.step, title, len(opts))
        if self.resume and self.resume[0] == identity:
            index = self.resume[1]
        self.resume = None
        start, top = 0, 0
        while True:
            w, h = self.dimensions()
            lines = [('head', s) for s in wrap(T(title), w)]
            lines += [('warn' if s.startswith('!') else 'dim', s) for s in wrap(info, w)]
            per = max(1, h-4)
            start = min(start, max(0, len(lines)-1))
            if len(lines)-start > per:
                self.draw(lines[start:start+per], T('Enter more · Esc back · Q quit'))
                k = self.key().lower()
                if k == 'q':
                    raise Cancel
                if k == 'back':
                    return None
                if k != 'resize' and (self.size.columns < 36 or self.size.lines < 14):
                    continue
                if k in ('\n','\r',' ','down','j','right'):
                    start += per
                if k in ('up','k','left'):
                    start = max(0, start-per)
                if k in ('resize', 'p', 'r', 'l'):
                    self.mode(k)
                    if k == 'l' or self.step == 1:
                        self.resume = (identity, index)
                        raise Redraw
                    start = 0
                continue
            shown = lines[start:]
            room = h - len(shown)
            items = []
            for n, label in enumerate(opts):
                value = ('> ' if n == index else '  ') + f'{n+1:02} ' + T(label)
                items.append([( 'active' if n == index else 'text', s) for s in wrap(value, w)])
            top = min(top, index)
            while top < index and sum(map(len, items[top:index+1])) > room:
                top += 1
            rest = [line for group in items[top:] for line in group]
            count = f'{index+1}/{len(opts)}'
            self.draw(shown+rest[:room], count+'  '+T('Enter OK · Esc · Q quit'))
            key = self.key().lower()
            if key == 'q':
                raise Cancel
            if key == 'back':
                return None
            if key != 'resize' and (self.size.columns < 36 or self.size.lines < 14):
                continue
            if key in ('j','down','right','\t'):
                index = (index+1) % len(opts)
            elif key in ('k','up','left'):
                index = (index-1) % len(opts)
            elif key in ('\r','\n',' '):
                return index
            elif key and key in '123456789' and int(key) <= len(opts):
                index = int(key)-1
            elif key == 'b':
                start = max(0, start-per)
            elif key in ('p','r','resize','l'):
                self.mode(key)
                if key == 'l' or self.step == 1:
                    self.resume = (identity, index)
                    raise Redraw
                start = 0

    def input(self, title, limit=120):
        value = ''
        while True:
            w, h = self.dimensions()
            lines = [('head', s) for s in wrap(T(title), w)]
            lines += [('text', s) for s in wrap('> '+value+'_', w)]
            self.draw(lines[-h:], T('Enter OK · Esc back'))
            k = self.key()
            if k == 'back':
                return None
            if self.size.columns < 36 or self.size.lines < 14:
                if k.lower() == 'q':
                    raise Cancel
                continue
            if k in ('\n','\r'):
                return value.strip()
            if k in ('\x7f','\b'):
                value = value[:-1]
            elif len(k) == 1 and k.isprintable() and len(value) < limit:
                value += k

    def status(self, line):
        self.dimensions()
        self.draw([('head', clean(line))], 'Ctrl+C')


class Redraw(Exception):
    pass
