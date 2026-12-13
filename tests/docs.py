"""Offline checks for help links and rehearsal instructions."""
from pathlib import Path
import re
from urllib.parse import unquote, urlsplit

root = Path(__file__).resolve().parents[1]
def local_link(page, target):
    parsed = urlsplit(target)
    if parsed.scheme or parsed.netloc:
        return
    dest = (page.parent / unquote(parsed.path)).resolve() if parsed.path else page
    assert (dest == root or root in dest.parents) and dest.exists(), (page.name, target)
    if parsed.fragment and dest.suffix == ".md":
        anchors = []
        for line in dest.read_text().splitlines():
            if line.startswith("#"):
                title = line.lstrip("# ").strip().lower()
                anchors.append(re.sub(r"[^\w -]", "", title).replace(" ", "-"))
        assert unquote(parsed.fragment) in anchors, (page.name, target)
pages = list(root.glob("*.md")) + list((root/"docs").glob("*.md"))
for page in pages:
    for target in re.findall(r'\]\(([^\s)]+)\)', page.read_text()):
        local_link(page, target)
if (root/"VERSION").read_text().strip() == "1.0.0-rc.1":
    digest = (root/"dist/SHA256SUMS").read_text().split()[0]
    draft = (root/"docs/release-draft.md").read_text()
    assert digest in draft and digest+"  sentinel.sh" in draft
print("Documentation links and candidate digest checked")
