"""Index the original private data so an authorized reviewer can drill down without a sample or dashboard."""
from datetime import date, timedelta
import hashlib
import json
from pathlib import Path
import re

EPOCH = date(1970, 1, 1)
END = (date.max - EPOCH).days * 86400 + 86400
IDENTIFIER = re.compile(r"[A-Za-z_][A-Za-z_0-9]{0,95}")


def signals(db, tables, streams, aliases):
    """Keep distinct UTC buckets and count every row, including unusable timestamps."""
    output, checked = {}, {}
    for name in sorted({s["stream"] for s in streams}):
        # The stream inventory is a fixed allowlist in full-review.py.
        columns, expected = tables[name]
        timestamp = "capturedAt" if name == "rawBatch" else "ts"
        flag = "tsSuspect" if "tsSuspect" in columns else "NULL"
        query = (f'SELECT deviceId, {timestamp}, {flag} FROM "{name}" '
                 f'ORDER BY deviceId, {timestamp}')
        groups = output[name] = {}
        previous = current = bucket = None
        for device, time, suspect in db.execute(query):
            alias = aliases[device]
            if alias not in groups:
                groups[alias] = dict(invalidTimestamp=0, days={})
            item = groups[alias]
            if type(time) not in (int, float) or not 0 < time < END:
                item["invalidTimestamp"] += 1
                continue
            ts = int(time)
            key = alias, ts // 86400
            if key != current:
                current = key
                day = (EPOCH + timedelta(days=key[1])).isoformat()
                bucket = item["days"][day] = dict(
                    first=ts, last=ts, rows=0, occupiedMinutes=0,
                    repeatedSeconds=0, maxInternalGapSeconds=None,
                )
                if flag != "NULL":
                    bucket["suspect"] = 0
                previous = None
            bucket["rows"] += 1
            if previous is None or previous // 60 != ts // 60:
                bucket["occupiedMinutes"] += 1
            if previous is not None:
                if ts == previous:
                    bucket["repeatedSeconds"] += 1
                gap = ts - previous
                if bucket["maxInternalGapSeconds"] is None or gap > bucket["maxInternalGapSeconds"]:
                    bucket["maxInternalGapSeconds"] = gap
                    bucket["gapAfterUnix"] = previous
            if suspect == 1:
                bucket["suspect"] += 1
            bucket["last"] = previous = ts
        count = sum(g["invalidTimestamp"] + sum(d["rows"] for d in g["days"].values())
                    for g in groups.values())
        if count != expected:
            raise ValueError("Signal evidence and database count disagree")
        checked[name] = count
    return output, checked


def files(folder, db, tables, report, aliases, review):
    series, counts = signals(db, tables, report["streams"], aliases)
    schema = {
        name: dict(rows=n, columns=[c for c in cols if IDENTIFIER.fullmatch(c)])
        for name, (cols, n) in tables.items() if IDENTIFIER.fullmatch(name)
    }
    index = folder / "export-index.json"
    raw = dict(
        reviewSha256=hashlib.sha256(review.encode("utf-8")).hexdigest(),
        exportIndexSha256=hashlib.sha256(index.read_bytes()).hexdigest() if index.is_file() else None,
        database="backup/*.sqlite",
        userVersion=db.execute("PRAGMA user_version").fetchone()[0],
        sqliteVersion=db.execute("SELECT sqlite_version()").fetchone()[0],
    )
    evidence = dict(
        format="noopU.ai-evidence", version=1, demonstration=report["demonstration"],
        build=report["build"], through=report["through"], input=raw, schema=schema,
        checks=report["checks"], cautions=report["cautions"], signalsChecked=counts,
        utcSignals=series,
    )
    guide = (Path(__file__).resolve().parents[1] / "features/ai-review.md").read_text()
    label = "Generated test data" if report["demonstration"] else "Private health data"
    header = (f"**{label} · Build {report['build'] or 'unknown'} · Through {report['through']}**\n\n"
              f"Indexed {sum(counts.values()):,} signal rows across {len(counts)} nonempty streams. "
              f"Read the {len(report['cautions'])} cautions and the transfer checks before drawing conclusions.\n\n")
    return (("AI-REVIEW.md", header + guide), ("evidence.json", json.dumps(evidence, allow_nan=False, indent=2)))
