"""Independent test reader for a disposable, generated ZIP only. Run by test_zip_handoff.py.

This process is given one input and standard Python. It deliberately has no fixture,
answer key, project imports, previous report or user workspace configuration.
Use lab.py for actual exports. This bounded check is for small simulations.
"""
import hashlib
import io
import json
from pathlib import Path
import sqlite3
import zipfile


def members(archive):
    entries = archive.infolist()
    assert len(entries) == len(set(archive.namelist()))
    assert sum(f.file_size for f in entries) < 64 * 1024 * 1024
    return {f.filename: archive.read(f) for f in entries}


def inspect():
    assert list(Path.cwd().iterdir()) == [Path.cwd() / "incoming.zip"]
    with zipfile.ZipFile("incoming.zip") as archive:
        files = members(archive)
    recorded = json.loads(files.pop("export-index.json"))["files"]
    assert {k: {"bytes": len(v), "sha256": hashlib.sha256(v).hexdigest()}
            for k, v in files.items()} == recorded
    app = json.loads(files["lab.json"])
    guide = json.loads(files["review-map.json"])
    phone = json.loads(files["device.json"])
    meta = json.loads(files["meta.json"])
    with zipfile.ZipFile(io.BytesIO(files["noop-backup.noopbak"])) as inner:
        backup = members(inner)
    manifest = json.loads(backup["manifest.json"])
    assert manifest["appBuild"] == guide["appBuild"] == phone["build"] == app["app"]["build"]
    assert guide["settingsIncluded"] == ("settings.json" in backup)
    assert guide["simulator"] == phone["simulator"] == (meta["build"]["channel"] == "Simulator")
    assert guide["demoSeedRequested"] == ("Demo session" in meta["source"])
    db = sqlite3.connect(":memory:")
    try:
        db.deserialize(backup["noop-backup.sqlite"])
        db.execute("PRAGMA trusted_schema=OFF")
        db.execute("PRAGMA query_only=ON")
        assert db.execute("PRAGMA quick_check").fetchall() == [("ok",)]
        schema = {}
        for name, in db.execute("SELECT name FROM sqlite_schema WHERE type='table' AND name NOT GLOB 'sqlite_*'"):
            ident = '"' + name.replace('"', '""') + '"'
            schema[name] = dict(columns=[row[1] for row in db.execute(f"PRAGMA table_info({ident})")],
                                rows=db.execute(f"SELECT COUNT(*) FROM {ident}").fetchone()[0])
        assert schema == guide["tables"]
        # SQL window functions independently reconstruct the longest cross-date gaps.
        gaps = {}
        for table in ("hrSample", "rrInterval"):
            extra = ",srcChannel" if table == "rrInterval" else ""
            rows = db.execute(f"""
                WITH ordered AS (
                  SELECT ts, LAG(ts) OVER (PARTITION BY deviceId{extra} ORDER BY ts) AS prev
                  FROM {table} WHERE typeof(ts) IN ('integer','real') AND ts > 0)
                SELECT ts - prev FROM ordered
                WHERE CAST(ts/86400 AS INT) != CAST(prev/86400 AS INT) ORDER BY 1 DESC""")
            gaps[table] = [delta for delta, in rows]
        suspect = db.execute("SELECT COUNT(*) FROM rrInterval WHERE tsSuspect=1").fetchone()[0]
        # A missing rating, a pending transfer and a changed display are distinct facts.
        saved = {}
        prefix = "NOOP check-in v1 "
        for day, note in db.execute("SELECT day,notes FROM journal WHERE deviceId='noop-journal'"):
            if note and note.startswith(prefix):
                assert day not in saved
                saved[day] = json.loads(note[len(prefix):])
        daily = {r["day"]: r for r in app["dailyReview"]}
        changes = sum(n["charge"] != daily[d]["charge"] for d, n in saved.items()
                      if d in daily and n.get("charge") is not None and daily[d].get("charge") is not None)
    finally:
        db.close()
    windows = phone["metricKit"]["windows"]
    overlaps = sum(any(w["startUnix"] < a["endUnix"] and w["endUnix"] > a["startUnix"]
                       for a in windows[:i]) for i, w in enumerate(windows))
    return dict(build=guide["appBuild"], simulator=guide["simulator"], demo=guide["demoSeedRequested"],
                tables=len(schema), nights=schema["sleepSession"]["rows"], workouts=schema["workout"]["rows"],
                days=len(daily), snapshots=len(saved), pending=sum("syncPending" in n.get("captureIssues", [])
                                                                  for n in saved.values()),
                chargeDifferences=changes, sensorRows={k: schema[k]["rows"] for k in gaps},
                suspect=suspect, midnightGaps=gaps, windowOverlaps=overlaps,
                mixedVersions=sum(bool(w.get("mixedVersions")) for w in windows),
                phoneStart=phone["start"].get("batteryPercent"), phoneEnd=phone["end"].get("batteryPercent"))


if __name__ == "__main__":
    print(json.dumps(inspect(), allow_nan=False))
