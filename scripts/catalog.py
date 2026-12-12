"""Compile data-only messages to quoted literals. Only the reviewed English
source can define captures, which always match a single display line."""
import json
from pathlib import Path
import re
import shlex
import sys
import unicodedata

ROOT = Path(__file__).resolve().parents[1] / "locales"
TOKEN = re.compile(r"\{([1-9])\}")


def unique(pairs):
    result = {}
    for key, value in pairs:
        if key in result:
            raise ValueError(f"duplicate key {key}")
        result[key] = value
    return result


def read(path):
    data = json.loads(path.read_text(encoding="utf-8"), object_pairs_hook=unique)
    if not isinstance(data, dict):
        raise ValueError("catalog must be an object")
    for value in [*data, *data.values()]:
        if not isinstance(value, str) or not value.strip() or len(value) > 1024:
            raise ValueError("blank, invalid or oversize string")
        if any(unicodedata.category(c).startswith("C") and c != "\u200c" for c in value):
            raise ValueError("control or direction override")
    return data


def compile_catalog():
    source = read(ROOT / "en.json")
    if len(set(source.values())) != len(source):
        raise ValueError("duplicate English message")
    languages = sorted(ROOT.glob("??.json"))
    codes = [p.stem for p in languages]
    if not all(re.fullmatch("[a-z]{2}", c) for c in codes):
        raise ValueError("use a two-letter language code")
    print('valid_language() { case "$1" in ' + '|'.join(codes) + ') return 0 ;; *) return 1 ;; esac; }')
    names = dict(en='English',fa='فارسی',ko='한국어')
    print("language_choices=(" + " ".join(c+' '+names.get(c,c) for c in codes) + ")")
    for path in languages:
        # Keep each worker vocabulary separate to bound the sudo argument size.
        print(f"worker_text_{path.stem}() {{")
        print('    case "$1" in')
        for key, value in read(path).items():
            if key.startswith("worker."):
                if not re.fullmatch(r"worker\.[a-z0-9_]+", key):
                    raise ValueError("invalid worker message id")
                fields = TOKEN.split(value)
                args = " ".join(shlex.quote(s) if i % 2 == 0 else '"${' + str(1 + int(s)) + '}"'
                                for i, s in enumerate(fields))
                print(f"        {key[7:]}) printf '%s' {args} ;;")
        print("        *) return 2 ;;")
        print("    esac")
        print("    printf '\\n'")
        print("}")
    print("translate_line() {")
    print('    local pattern')
    print('    case "$language" in')
    for path in languages:
        if path.name == "en.json":
            continue
        if not re.fullmatch("[a-z]{2}", path.stem):
            raise ValueError("use a two-letter language code")
        data = read(path)
        if data.keys() != source.keys():
            raise ValueError(f"{path.name} missing or extra keys: {source.keys() ^ data.keys()}")
        print(f"        {path.stem})")
        print('            case "$1" in')
        dynamic = []
        for key, english in source.items():
            value = data[key]
            if not re.fullmatch("[a-z][a-z0-9_.]*", key):
                raise ValueError(key)
            ids = TOKEN.findall(english)
            if (ids != list("123456789"[:len(ids)]) or sorted(TOKEN.findall(value)) != ids
                    or any(c in TOKEN.sub("", value) for c in "{}")):
                raise ValueError(f"bad placeholders in {key}")
            if not ids:
                print(f"                {shlex.quote(english)}) printf '%s' {shlex.quote(value)}; return ;;")
            else:
                dynamic.append((english, value))
        print("            esac")
        # Match specific confirmations before shorter, overlapping status labels.
        dynamic.sort(key=lambda pair: len(TOKEN.sub("", pair[0])), reverse=True)
        for english, value in dynamic:
            pattern = "^" + "(.*)".join(re.escape(s).replace(r"\ ", " ") for s in re.split(r"\{[1-9]\}", english)) + "$"
            fields = TOKEN.split(value)
            args = " ".join(shlex.quote(s) if i % 2 == 0 else '"${BASH_REMATCH[' + s + ']}"'
                            for i, s in enumerate(fields))
            print("            pattern=" + shlex.quote(pattern))
            print('            if [[ $1 =~ $pattern ]]; then')
            print("                printf '%s' " + args)
            print("                return")
            print("            fi")
        print("            ;;")
    print("    esac")
    print('    printf \'%s\' "$1"')
    print("}")


if __name__ == "__main__":
    try:
        compile_catalog()
    except ValueError as exc:
        sys.exit(str(exc))
