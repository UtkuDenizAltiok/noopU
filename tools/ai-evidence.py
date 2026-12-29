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


def record_gap(summary, start, stop):
    gap = stop - start
    if summary["maxGapSeconds"] is None or gap > summary["maxGapSeconds"]:
        summary.update(maxGapSeconds=gap, gapAfterUnix=start)


def signals(db, tables, streams, aliases):
    """Keep distinct UTC buckets and count every row, including unusable timestamps."""
    output, checked = {}, {}
    for name in sorted({s["stream"] for s in streams}):
        # The stream inventory is a fixed allowlist in full-review.py.
        columns, expected = tables[name]
        timestamp = "capturedAt" if name == "rawBatch" else "ts"
        flag = "tsSuspect" if "tsSuspect" in columns else "NULL"
        by_channel = name == "rrInterval" and "srcChannel" in columns
        channel = "srcChannel" if by_channel else "NULL"
        query = (f'SELECT deviceId, {timestamp}, {flag}, {channel} FROM "{name}" '
                 f'ORDER BY deviceId, {timestamp}')
        groups = output[name] = {}
        previous = current = bucket = None
        for device, time, suspect, code in db.execute(query):
            alias = aliases[device]
            if alias not in groups:
                groups[alias] = dict(invalidTimestamp=0, days={}, maxGapSeconds=None)
                if by_channel:
                    groups[alias]["channels"] = {}
            item = groups[alias]
            if by_channel:
                key = str(code) if type(code) is int else "unspecified" if code is None else "invalid"
                if key not in item["channels"]:
                    item["channels"][key] = dict(rows=0, invalidTimestamp=0, suspect=0, maxGapSeconds=None)
                stream = item["channels"][key]
                stream["rows"] += 1
                stream["suspect"] += int(suspect == 1)
            if type(time) not in (int, float) or not 0 < time < END:
                item["invalidTimestamp"] += 1
                if by_channel:
                    stream["invalidTimestamp"] += 1
                continue
            ts = int(time)
            if by_channel:
                if "last" in stream:
                    record_gap(stream, stream["last"], ts)
                else:
                    stream["first"] = ts
                stream["last"] = ts
            key = alias, ts // 86400
            if current is None or current[0] != alias:
                previous = None
            if previous is not None:
                record_gap(item, previous, ts)
            if key != current:
                current = key
                day = (EPOCH + timedelta(days=key[1])).isoformat()
                bucket = item["days"][day] = dict(
                    first=ts, last=ts, rows=0, occupiedMinutes=0,
                    repeatedSeconds=0, maxInternalGapSeconds=None,
                    boundaryGapSeconds=None if previous is None else ts - previous,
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


def origin(folder, lab, details, build, tables, nights, device):
    """Check an optional inventory against the backup independently of the outer hashes."""
    simulator = device.get("simulator")
    result = dict(
        captureKind="simulator" if simulator else "device" if simulator is False else "unknown",
        settingsIncluded=(folder / "backup/settings.json").is_file(), demoSeedRequested=None,
        ppgHrRows=tables["ppgHrSample"][1] if "ppgHrSample" in tables else None,
        nightsWithOpticalFallback=sum(bool(n.get("fallbackHeartSeconds")) for n in nights),
        hrRows=tables["hrSample"][1] if "hrSample" in tables else None,
        rrRows=tables["rrInterval"][1] if "rrInterval" in tables else None,
        nightsWithHeart=sum(bool(n.get("heartMinutes")) for n in nights),
        nightsWithUsablePairs=sum(bool(n.get("adjacent")) for n in nights),
        nightsExamined=len(nights), mapVerified=False,
    )
    path = folder / "review-map.json"
    if "reviewMapVersion" not in lab and not path.exists():
        return result
    if type(lab.get("reviewMapVersion")) is not int or lab["reviewMapVersion"] != 1 or not path.is_file():
        raise ValueError("Missing or unsupported review map")
    guide = json.loads(path.read_bytes())
    if (not isinstance(guide, dict) or guide.get("format") != "noopU.review-map"
            or type(guide.get("schema")) is not int or guide["schema"] != 1
            or build is None or guide.get("appBuild") != str(build)
            or type(simulator) is not bool or guide.get("simulator") is not simulator
            or type(guide.get("demoSeedRequested")) is not bool
            or guide.get("settingsIncluded") is not result["settingsIncluded"]
            or not isinstance(guide.get("tables"), dict)):
        raise ValueError("Inconsistent review map metadata")
    manifest = folder / "backup/manifest.json"
    if manifest.exists():
        info = json.loads(manifest.read_bytes())
        if not isinstance(info, dict) or info.get("appBuild") != guide["appBuild"]:
            raise ValueError("Backup build differs from review map")
    channel = details.get("build", {}).get("channel")
    if channel and (channel == "Simulator") != simulator:
        raise ValueError("Capture channel differs from review map")
    if ("Demo session" in details.get("source", [])) != guide["demoSeedRequested"]:
        raise ValueError("Demo request differs from review map")
    if "sourceRevision" in guide:
        revision = guide["sourceRevision"]
        if not isinstance(revision, str) or not re.fullmatch("[0-9a-f]{40}", revision):
            raise ValueError("Invalid review map source revision")
        result["sourceRevision"] = revision
    expected = {name for name in tables if not name.startswith("sqlite_")}
    if not expected or expected != set(guide["tables"]):
        raise ValueError("Backup and review map list different tables")
    for name, row in guide["tables"].items():
        columns, count = tables[name]
        if (not isinstance(row, dict) or type(row.get("rows")) is not int
                or row["rows"] != count or row.get("columns") != columns):
            raise ValueError("Backup and review map have different counts or columns")
    result.update(demoSeedRequested=guide["demoSeedRequested"], mapVerified=True)
    return result


def files(folder, db, tables, report, aliases, review, device):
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
        utcSignals=series, device=device, origin=report["origin"],
    )
    guide = (Path(__file__).resolve().parents[1] / "features/ai-review.md").read_text()
    label = "Generated test data" if report["demonstration"] else "Private health data"
    context = report["origin"]
    if context["captureKind"] == "simulator" and not report["demonstration"]:
        label = "Simulator capture · treat as private"
    elif context["demoSeedRequested"] and not report["demonstration"]:
        label = "Demo requested · treat as private"
    header = (f"**{label} · Build {report['build'] or 'unknown'} · Through {report['through']}**\n\n"
              f"Indexed {sum(counts.values()):,} signal rows across {len(counts)} nonempty streams. "
              f"Read the {len(report['cautions'])} cautions and the transfer checks before drawing conclusions.\n\n")
    def count(k):
        return "Unknown" if context[k] is None else f"{context[k]:,}"
    header += (f"Found {count('hrRows')} heart-rate rows, {count('ppgHrRows')} optical estimates "
               f"and {count('rrRows')} beat intervals in the backup. "
               f"Of {context['nightsExamined']} sleep sessions examined, {context['nightsWithHeart']} had "
               f"heart-rate coverage, {context['nightsWithOpticalFallback']} used optical fallback in this check "
               f"and {context['nightsWithUsablePairs']} had usable adjacent beat pairs. "
               "Stored scores alone cannot verify sensor accuracy.\n\n")
    if context.get("sourceRevision"):
        sha = context["sourceRevision"]
        header += f"[Source for this build](https://github.com/UtkuDenizAltiok/noopU/tree/{sha})\n\n"
    for warning in report["cautions"]:
        header += f"- {warning}\n"
    header += "\n"
    if device.get("platform") == "iOS":
        header += (f"Apple supplied {len(device['windows'])} metric windows and "
                   f"{len(device['diagnostics'])} diagnostic windows. "
                   f"Overlapping windows {device['overlaps']}. Mixed builds {device['mixedVersionWindows']}.\n\n")
    elif not device["available"]:
        header += "The export predates structured device diagnostics. Inspect available logs.\n\n"
    return (("AI-REVIEW.md", header + guide), ("evidence.json", json.dumps(evidence, allow_nan=False, indent=2)))
