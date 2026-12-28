"""Helpers used only by demo-upgrade.sh --review. Only the newly created simulator and cache copy."""
import datetime as dt
import json
from pathlib import Path
import sqlite3
import subprocess
import sys

CACHE = (Path.home() / "Library/Caches/noop-handbook").resolve()
BUNDLE = "com.noopapp.noop"


def route(path):
    path = Path(path).resolve()
    rel = path.relative_to(CACHE).parts
    if len(rel) != 3 or not (rel[0].startswith("demo-upgrade.") and rel[1].startswith("temporary.") and rel[2] == "old"):
        raise SystemExit("Expected the throwaway upgrade folder")
    host = path / "StrandiOS/App/StrandiOSApp.swift"
    text = host.read_text()
    anchor = '        case "today":    return AnyView(TodayView())'
    if text.count(anchor) != 1:
        raise SystemExit("Check the demo route")
    host.write_text(text.replace(anchor, '''        case "review":
            return AnyView(ScrollView {
                DeveloperExportCard().padding()
            }.defaultScrollAnchor(.bottom))
''' + anchor))


def seed(sim, version):
    devices = json.loads(subprocess.check_output(["xcrun", "simctl", "list", "devices", "booted", "-j"]))
    matching = [d for group in devices["devices"].values() for d in group if d["udid"] == sim]
    if len(matching) != 1 or not matching[0]["name"].startswith("noopU upgrade demo-upgrade."):
        raise SystemExit("Use only a new upgrade simulator")
    root = Path(subprocess.check_output(["xcrun", "simctl", "get_app_container", sim, BUNDLE, "data"],
                                         text=True).strip()).resolve()
    if f"/{sim}/data/Containers/Data/Application/" not in str(root):
        raise SystemExit("Unexpected simulator path")
    path = (root / "Library/Application Support/OpenWhoop/whoop.sqlite").resolve(strict=True)
    path.relative_to(root)
    with sqlite3.connect(path.as_uri() + "?mode=rw", uri=True) as db:
        if db.execute("SELECT COUNT(*) FROM dailyMetric").fetchone()[0] < 120:
            raise SystemExit("Seed the throwaway simulator first")
        for age in ([35] if version == "legacy" else range(1, 22)):
            date = dt.date.today() - dt.timedelta(days=age)
            day = date.isoformat()
            ts = int(dt.datetime.combine(date, dt.time(hour=8, tzinfo=dt.timezone.utc)).timestamp())
            rating = 1 + age % 5
            note = dict(capturedAt=ts, manual=age == 2, updating=age == 3, charge=rating * 20,
                        rest=100 - rating * 10, stress=(5 - rating) * 0.6,
                        shownStart=ts - 29000, shownEnd=ts - 600, timing="right")
            if version == "current":
                note.update(build=450)
            for i, question in enumerate(["rested", "slept well", "relaxed"]):
                context = None if i else "NOOP check-in v1 " + json.dumps(note)
                db.execute("INSERT INTO journal (deviceId,day,question,answeredYes,notes,numericValue)"
                           " VALUES ('noop-journal',?,?,1,?,?)",
                           (day, f"Check-in: {question} (1-5)", context, rating))
        print("Inserted demo check-ins", version)
    db.close()


if __name__ == "__main__":
    if sys.argv[1] == "route":
        route(sys.argv[2])
    elif sys.argv[1] == "seed" and sys.argv[3] in ("legacy", "current"):
        seed(sys.argv[2], sys.argv[3])
    else:
        raise SystemExit("Only run this from demo-upgrade.sh --review")
