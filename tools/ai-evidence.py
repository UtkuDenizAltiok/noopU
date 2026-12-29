"""Index the original private data so an authorized reviewer can drill down without a sample or dashboard."""
from datetime import date, timedelta
import hashlib
import json
import math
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


def runtime(folder, build):
    """Project typed app diagnostics only. Keep unavailable and zero distinct."""
    path = folder / "device.json"
    if not path.is_file():
        return {"available": False}
    raw = json.loads(path.read_bytes())
    if (not isinstance(raw, dict) or raw.get("format") != "noopU.device"
            or type(raw.get("schema")) is not int or raw["schema"] != 1
            or raw.get("platform") not in ("iOS", "macOS") or str(raw.get("build")) != str(build)):
        raise ValueError("Unexpected device evidence or build")

    def numeric(row, names):
        return {k: row[k] for k in names.split()
                if type(row.get(k)) in (int, float) and 0 <= row[k] < 1e25 and math.isfinite(row[k])}

    def flags(row, names):
        return {k: row[k] for k in names.split() if type(row.get(k)) is bool}

    result = dict(available=True, platform=raw["platform"],
                  **numeric(raw, "physicalMemoryBytes processorCount nonFiniteValuesOmitted"),
                  **flags(raw, "simulator externalPower displayMonitorActive"))
    for key in ("start", "end"):
        point = raw[key]
        values = result[key] = dict(
            **numeric(point, "unix processCpuSeconds footprintMiB activeCores batteryPercent"),
            **flags(point, "lowPower protectedDataAvailable"),
        )
        if values.get("batteryPercent", 0) > 100:
            raise ValueError("Invalid phone battery evidence")
        for field, allowed in (("thermal", ("nominal", "fair", "serious", "critical", "unknown")),
                               ("power", ("unplugged", "charging", "full")),
                               ("backgroundRefresh", ("available", "denied", "restricted"))):
            if point.get(field) in allowed:
                values[field] = point[field]
    times = result["preparation"] = numeric(
        raw["preparation"], "backupMs diagnosticsMs readingsMs totalMs processCpuSeconds")
    stages = ("backupMs", "diagnosticsMs", "readingsMs")
    if not all(k in times for k in (*stages, "totalMs")) or not math.isclose(
        sum(times[k] for k in stages), times["totalMs"], abs_tol=0.01
    ):
        raise ValueError("Inconsistent device preparation times")
    if raw["platform"] == "macOS":
        return result

    kit = raw["metricKit"]
    for key, fields in (("windows", "cpuSeconds gpuSeconds foregroundSeconds backgroundSeconds "
                         "peakMemoryBytes logicalWritesBytes hangs wifiUpBytes wifiDownBytes "
                         "cellularUpBytes cellularDownBytes appDataBytes appCacheBytes appBinaryBytes"),
                        ("diagnostics", "crashes cpuExceptions diskWriteExceptions launchDiagnostics")):
        target = result[key] = []
        for obj in kit[key]:
            row = numeric(obj, "startUnix endUnix " + fields)
            if not (0 < row.get("startUnix", 0) <= row.get("endUnix", 0) < END):
                raise ValueError("Invalid MetricKit window")
            if key == "windows":
                row.update(flags(obj, "mixedVersions"))
                if "exits" in obj:
                    row["exits"] = {k: v for k, v in obj["exits"].items()
                                    if k in ("normal", "CPU limit", "memory limit", "memory pressure",
                                             "watchdog", "background task timeout", "locked file", "crash")
                                    and type(v) is int and v >= 0}
                for label in ("firstDraw", "resume", "hangTime"):
                    if label in obj:
                        row[label] = [numeric(b, "fromMs toMs count") for b in obj[label]]
            elif "hangSeconds" in obj:
                row["hangSeconds"] = [v for v in obj["hangSeconds"]
                                      if type(v) in (float, int) and 0 <= v < 1e25]
            target.append(row)
        target.sort(key=lambda row: (row["startUnix"], row["endUnix"]))
    last = overlaps = 0
    for row in result["windows"]:
        overlaps += row["startUnix"] < last
        last = max(last, row["endUnix"])
    result["overlaps"] = overlaps
    result["mixedVersionWindows"] = sum(row.get("mixedVersions") is True for row in result["windows"])
    return result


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
        utcSignals=series, device=runtime(folder, report["build"]),
    )
    guide = (Path(__file__).resolve().parents[1] / "features/ai-review.md").read_text()
    label = "Generated test data" if report["demonstration"] else "Private health data"
    header = (f"**{label} · Build {report['build'] or 'unknown'} · Through {report['through']}**\n\n"
              f"Indexed {sum(counts.values()):,} signal rows across {len(counts)} nonempty streams. "
              f"Read the {len(report['cautions'])} cautions and the transfer checks before drawing conclusions.\n\n")
    device = evidence["device"]
    if device.get("platform") == "iOS":
        header += (f"Apple supplied {len(device['windows'])} metric windows and "
                   f"{len(device['diagnostics'])} diagnostic windows. "
                   f"Overlapping windows {device['overlaps']}. Mixed builds {device['mixedVersionWindows']}.\n\n")
    elif not device["available"]:
        header += "The export predates structured device diagnostics. Inspect available logs.\n\n"
    return (("AI-REVIEW.md", header + guide), ("evidence.json", json.dumps(evidence, allow_nan=False, indent=2)))
