"""Generate a closed dispatcher for reviewed sources only."""
import json
from pathlib import Path
import re
import sys

ROOT = Path(__file__).resolve().parents[1] / "src"


def require(condition, message):
    if not condition:
        raise ValueError(message)


def unique(items):
    require(len(dict(items)) == len(items), "duplicate manifest field")
    return dict(items)


def compile_modules(root):
    manifest = json.loads((root / "modules.json").read_text(), object_pairs_hook=unique)
    require(set(manifest) == {"api", "helpers", "entries"} and
            type(manifest["api"]) is int and manifest["api"] == 1, "unsupported module API")
    require(isinstance(manifest["entries"], list) and isinstance(manifest["helpers"], list), "bad lists")
    names, menus, sources = set(), set(), {}
    entries = manifest["entries"]
    for row in entries:
        require(set(row) - {"menu"} == {"id", "file", "entry", "mode"}, "invalid metadata")
        require(row["mode"] in ("report", "interactive"), "unsupported mode")
        for key in ("id", "file", "entry"):
            require(re.fullmatch(r"[a-z][a-z0-9_]*", row[key]), "invalid identifier")
        require(row["id"] not in names, "duplicate module ID")
        names.add(row["id"])
        if "menu" in row:
            num = row["menu"]
            require(type(num) is int and row["mode"] == "interactive"
                    and num not in menus, "bad menu number")
            menus.add(num)
    require(menus == {*range(4, 13), 14}, "unmapped menu")
    for name in manifest["helpers"] + [row["file"] for row in entries]:
        require(re.fullmatch(r"[a-z][a-z0-9_]*", name), "bad file")
        path = root / "modules" / (name + ".sh")
        require(path.is_file() and not path.is_symlink() and path.resolve().parent == root / "modules",
                "missing or linked module")
        if name not in sources:
            sources[name] = path.read_text()
    for row in entries:
        require(re.search(r"^" + row["entry"] + r"\(\) \{", sources[row["file"]], re.M),
                "entry point missing")
    for name, body in sources.items():
        print(f"\n# src/modules/{name}.sh\n{body}")
    print('module_list() {')
    for row in entries:
        print(f"    echo '{row['id']}  {row['mode']}'")
    print('}')
    print('module_run() {')
    print('    case "$1" in')
    for row in entries:
        action = row["entry"] if row["mode"] == "report" else 'interactive "--' + row["id"] + '" </dev/tty >/dev/tty 2>&1'
        print(f"        {row['id']}) {action} ;;")
    print('        *) echo "Unknown module." >&2; return 2 ;;\n    esac\n}')
    print('module_open() {\n    case "$1" in')
    for row in entries:
        if row["mode"] == "interactive":
            prefix = f"{row['menu']}|" if "menu" in row else ""
            print(f"        {prefix}--{row['id']}) {row['entry']} ;;")
    print('        *) return 2 ;;\n    esac\n}')


if __name__ == "__main__":
    try:
        compile_modules(ROOT)
    except (ValueError, KeyError, TypeError, OSError) as exc:
        sys.exit(str(exc))
