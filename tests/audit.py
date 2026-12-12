"""Offline reporting fixtures. No real log contents, network calls or sudo."""
import datetime
import gzip
from pathlib import Path
import subprocess
import tempfile

with tempfile.TemporaryDirectory() as tmp:
    root = Path(tmp)
    source = Path("src/modules/audit.sh").read_text().replace("/var/log/",tmp + "/")

    def read(name):
        return subprocess.check_output(["bash", "-c", source+'\n"$1"', "test", name], text=True)

    assert "unavailable" in read("weekly_report")
    assert "unavailable" in read("lynis_summary")
    now = datetime.datetime.now()

    def entry(days, event="upgrade"):
        stamp = (now-datetime.timedelta(days=days)).strftime("%Y-%m-%d %H:%M:%S")
        return f"{stamp} {event} sensitive:amd64 1.0 2.0\n"

    log = root / "dpkg.log"
    log.write_text(entry(1) + entry(1) + entry(2, "install") + entry(-1))
    assert "1 (partial history)" in read("weekly_report")
    with gzip.open(root / "dpkg.log.2.gz", "wt") as stream:
        stream.write(entry(1) + entry(5) + entry(10))
    result = read("weekly_report")
    assert "2 (observed logs)" in result and "sensitive" not in result, result
    (root / "dpkg.log.3.gz").write_bytes(b"bad")
    assert "partial history" in read("weekly_report")
    report = root / "lynis-report.dat"
    report.write_text("report_datetime_start=2026-12-12 15:01:21\nhardening_index=71\n"
                      "hostname=sensitive\nwarning[]=KRNL-5830|secret|\n"
                      "warning[]=\\x1b[2J|secret|\nsuggestion[]=SSH-7408|admin|\n")
    result = read("lynis_summary")
    assert "2 KRNL-5830" in result and "suggestions: 1" in result and "index: 71" in result, result
    assert all(v not in result for v in ("admin","secret","sensitive","[2J"))
    report.write_text("untrusted")
    assert "invalid" in read("lynis_summary")
print("Rolling history, duplicate records, missing coverage and Lynis redaction passed")
