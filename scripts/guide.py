"""Bundle the Python standard-library UI and inert translation data."""
import json
from pathlib import Path
import re
from catalog import read

root = Path(__file__).resolve().parents[1]
i18n = root / 'locales' / 'guide'
texts = {'fa': read(i18n/'fa.json')}
for path in sorted(i18n.glob('??.json')):
    if not re.fullmatch('[a-z]{2}', path.stem):
        raise ValueError(path.name)
    texts[path.stem] = read(path)
    if texts[path.stem].keys() != texts['fa'].keys():
        raise ValueError('Mismatched guide catalog')

body = 'translations = '+repr(texts)+'\n'
body += '''
language = 'en'


def T(label):
    return translations.get(language, {}).get(label, label)


'''
for file in ('terminal', 'checks', 'comparison', 'wizard'):
    body += (root/'src'/'guide'/(file+'.py')).read_text()+'\n\n'
compile(body, 'guide', 'exec')
if 'SENTINEL_GUIDE' in body.splitlines():
    raise ValueError('Unexpected heredoc delimiter')
print('guide_python() {')
print("    /usr/bin/python3 -I -S -X utf8 - \"$@\" <<'SENTINEL_GUIDE'")
print(body)
print("SENTINEL_GUIDE\n}")
