"""Exercise a full month of generated second-by-second inputs. No device or personal file access."""

from contextlib import redirect_stdout
from datetime import timedelta
from pathlib import Path
from time import monotonic
import io
import json
import runpy
import tempfile

HERE = Path(__file__).resolve().parent
fixture = runpy.run_path(str(HERE.parent / "test_full_review.py"))
BASE = fixture["BASE"]
SOURCE = fixture["TOKEN"]


def generate(db, lab):
    # Replace the short inputs only in this new synthetic test database.
    for table in ("sleepSession", "hrSample", "rrInterval"):
        db.execute("DELETE FROM " + table)
    db.executescript("""
        CREATE INDEX heart ON hrSample(deviceId,ts);
        CREATE INDEX beat ON rrInterval(deviceId,ts,ord,rrMs,seq);
        CREATE TEMP TABLE second(n INTEGER PRIMARY KEY);
        WITH RECURSIVE sample(n) AS (VALUES (0) UNION ALL SELECT n+1 FROM sample WHERE n<28799)
        INSERT INTO second SELECT n FROM sample;
    """)
    for age in range(31):
        end = int((BASE - timedelta(days=age)).timestamp())
        start = end - 28800
        db.execute("INSERT INTO sleepSession VALUES (?,?,NULL,20,60,?,0)", (start, end, SOURCE + "-noop"))
        db.execute("INSERT INTO hrSample SELECT ?+n,?,60 FROM second", (start, SOURCE))
        db.execute("INSERT INTO rrInterval SELECT ?+n,?,990+20*(n%2),5,0,0,0 FROM second", (start, SOURCE))


def main():
    with tempfile.TemporaryDirectory() as root:
        folder = Path(root)
        export = fixture["pack"](folder, fixture["fixture"](folder, change=generate))
        reader = fixture["lab"]["review"]
        reader.__globals__["PRIVATE"] = folder / "private"
        start = monotonic()
        with redirect_stdout(io.StringIO()):
            page = reader(export, 90, True, demonstration=True)
        elapsed = monotonic() - start
        report = json.loads(page.with_suffix(".json").read_bytes())
        print("Archive bytes", export.stat().st_size, "reader seconds", round(elapsed, 3))
        assert report["checks"]["comparison"] == "matches" and report["checks"]["indexVerified"]
        assert len(report["nights"]) == 31
        evidence = json.loads(page.with_name("evidence.json").read_bytes())
        assert evidence["demonstration"] and page.with_name("AI-REVIEW.md").is_file()
        for key in ("hrSample", "rrInterval"):
            assert report["tables"][key] == evidence["signalsChecked"][key] == 892800
            days = evidence["utcSignals"][key]["Source 1"]["days"]
            assert sum(d["occupiedMinutes"] for d in days.values()) == 31 * 480
            assert all(d["repeatedSeconds"] == 0 for d in days.values())
        for session in report["nights"]:
            assert session["durationMinutes"] == session["heartMinutes"] == 480
            assert session["maxHeartGapSec"] == 1
            assert session["beatCount"] == 28800 and session["adjacent"] == 28799
            assert session["diagnosticRMSSD"] == 20 and session["rejected"] == 0
        print("31 nights, 892800 heart readings and 892800 intervals passed")


if __name__ == "__main__":
    main()
