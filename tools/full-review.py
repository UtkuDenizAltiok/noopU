"""Offline analysis of a volunteered Apple export. Invoked by lab.py --details.

Only named quantities cross the boundary to these derived files. The database,
private log text, names, identifiers and free-form journal stay in the source.
"""

from collections import Counter, defaultdict
from datetime import date, timedelta
from pathlib import Path
from statistics import median
import json
import math
import os
import re
import runpy
import shutil

HERE = Path(__file__).resolve().parent
SCORES = ("charge", "rest", "stress")
ISSUES = (
    "dayChanged",
    "outsideMorning",
    "syncPending",
    "computing",
    "noDay",
    "sourceChanged",
    "revisionChanged",
    "updating",
)
DAILY = dict(
    charge="recovery",
    rest=None,
    stress=None,
    effort="strain",
    hrvMs="avgHrv",
    sdnnIndexMs="avgSdnn",
    restingBpm="restingHr",
    sleepMinutes="totalSleepMin",
    lightMinutes="lightMin",
    deepMinutes="deepMin",
    remMinutes="remMin",
    efficiency="efficiency",
    disturbances="disturbances",
    heartOnlySleep="sleepHrOnly",
    steps="steps",
    activeKcalEstimate="activeKcalEst",
    exerciseCount="exerciseCount",
    respirationBpm="respRateBpm",
    skinTemperatureC="skinTempC",
    temperatureChangeC=None,
    storedOxygenPercent="spo2Pct",
)
TRANSFER = """unix utcOffsetMinutes connected bonded activeWhoop historyReady historyPendingSync
backfilling syncErrorPresent computing refreshing syncChunks decodedChunks rejectedFrames
unarchivedRejections deepPackets consoleChunks recentHeartSamples recentMotionSamples
recentBeatIntervals strapBatteryPercent strapBatteryMv lastHistoryCompletion strapOldestUnix
strapNewestUnix strictWhoop5 firstRecordedBeat firstScorableBeat""".split()


def number(v):
    return type(v) in (float, int) and math.isfinite(v)


def fields(row, keys):
    return {key: row[key] for key in keys if number(row.get(key)) or type(row.get(key)) is bool}


def calendar(value):
    try:
        d = date.fromisoformat(value)
        return d if d.year >= 1970 and d.isoformat() == value else None
    except (ValueError, TypeError):
        return None


def build_number(value):
    if type(value) is str and value.isascii() and value.isdigit() and len(value) <= 10:
        value = int(value)
    return value if type(value) is int and 0 < value <= 2147483647 else None


def daily_data(lab, stored, series, end):
    """Prefer the app's own resolved day. Never fill a missing screen reading with another source."""
    resolved = isinstance(lab.get("dailyReview"), list)
    rows = defaultdict(dict)
    blocked = set()
    excluded = set()

    def add(day, metric, value):
        d = calendar(day)
        if not d or d > end:
            excluded.add(day)
            return
        row = rows[day]
        if type(value) is bool and metric == "heartOnlySleep":
            value = int(value)
        if not number(value) or (day, metric) in blocked:
            return
        if metric in row and row[metric] != value:
            blocked.add((day, metric))
            del row[metric]
        else:
            row[metric] = value

    if resolved:
        for r in lab["dailyReview"]:
            for key in DAILY:
                add(r.get("day"), key, r.get(key))
    else:
        for d, r in stored.items():
            for key, source in DAILY.items():
                if source:
                    add(d, key, r.get(source))
        for d, v in series.get("sleep_performance", {}).items():
            add(d, "rest", v)
    if lab.get("stressDaily") is not None:
        for r in lab["stressDaily"]:
            add(r.get("day"), "stress", r.get("value"))
    elif not resolved:
        for d, v in series.get("stress", {}).items():
            add(d, "stress", v)
    return dict(sorted(rows.items())), len(blocked), len(excluded)


def describe(values):
    return (
        dict(
            count=len(values),
            minimum=min(values),
            median=median(values),
            maximum=max(values),
            mean=sum(values) / len(values),
        )
        if values
        else dict(count=0)
    )


def coverage(rows, end, days):
    days_in_scope = [(end - timedelta(days=i)).isoformat() for i in reversed(range(days))]
    result = {}
    for key in DAILY:
        values = [rows.get(day, {}).get(key) for day in days_in_scope]
        observed = [v for v in values if v is not None]
        run = maximum = 0
        for v in values:
            run = run + 1 if v is None else 0
            maximum = max(maximum, run)
        result[key] = dict(
            **describe(observed),
            absent=days - len(observed),
            longestMissingRun=maximum,
            recent14=describe([v for v in values[-14:] if v is not None]),
            previous14=describe([v for v in values[-28:-14] if v is not None]),
            valuesLast28=values[-28:],
        )
    return result


def compare_mornings(
    complete, incomplete, snapshots, answers, questions, daily, end, build, allow_later, correlation
):
    """Reproduce check-in summary v1 independently. Preserve the reasons for every exclusion."""
    data = runpy.run_path(str(HERE / "review.py"))
    summary = dict(data["SETTINGS"], format="noopU.checkin-summary", build=build)
    summary.update(dict.fromkeys(data["COUNTS"], 0), timing=dict.fromkeys(data["TIMES"], 0))
    for key in SCORES:
        summary[key] = dict.fromkeys(data["COMPARISON"] | data["ERRORS"], 0)
    history = defaultdict(list)
    excluded, flags = Counter(), Counter()
    entries = []
    for day in sorted(complete | incomplete):
        d = calendar(day)
        if not d or d > end:
            excluded["invalidOrFuture"] += 1
            continue
        age = (end - d).days
        reporting = age < summary["days"]
        note = snapshots.get(day, {})
        ts = note.get("capturedAt")
        midnight = (d - date(1970, 1, 1)).days * 86400
        b = build_number(note.get("build"))
        reasons = [k for k in ISSUES if k in (note.get("captureIssues") or [])]
        flags.update(reasons)
        record = dict(
            day=day,
            build=b,
            reasons=reasons,
            measures={},
            **fields(note, ("capturedAt", "utcOffsetMinutes", "manual", "updating")),
        )
        entries.append(record)
        if day in incomplete:
            record["status"] = "incomplete"
            excluded["incomplete"] += 1
            continue
        a, z = note.get("shownStart"), note.get("shownEnd")
        timing = "absent"
        if all(type(v) is int for v in (a, z, ts)) and 0 <= a < z <= ts:
            record.update(shownStart=a, shownEnd=z)
            if note.get("timing") in ("right", "wrong", "unsure"):
                timing = note["timing"]
            if timing == "wrong":
                for k in ("bedEstimate", "upEstimate"):
                    v = note.get(k)
                    if type(v) is int and 0 <= v < 1440 and v % 15 == 0:
                        record[k] = v
        record["timing"] = timing
        if reporting:
            summary["answered"] += 1
        valid = (
            type(note.get("manual")) is bool
            and type(note.get("updating")) is bool
            and type(ts) is int
            and type(note.get("build")) is int
            and b
        )
        if not valid:
            status = "unknown"
        elif note["manual"]:
            status = "manual"
        elif (
            note["updating"]
            or any(r != "noDay" for r in reasons)
            or not midnight - 36000 <= ts < midnight + 93600
        ):
            status = "updating"
        else:
            status = "stable"
        record.update(status=status, inSummary=bool(reporting and valid and b == build))
        excluded[status] += 1
        if reporting:
            summary[status if valid and b == build else "otherBuild"] += 1
        count = record["inSummary"] and status == "stable"
        if count:
            summary["timing"][timing] += 1
        paired = evaluated = False
        for key, q in zip(SCORES, questions, strict=True):
            stat = summary[key]
            answer = answers.get(q, {}).get(day)
            score = note.get(key)
            ceiling = 3 if key == "stress" else 100
            measure = record["measures"][key] = dict(rating=answer)
            if number(score) and 0 <= score <= ceiling and status == "stable" and "noDay" not in reasons:
                measure["saved"] = score
                later = daily.get(day, {}).get(key)
                if allow_later and number(later) and 0 <= later <= ceiling:
                    measure.update(atExport=later, change=later - score)
            if status != "stable":
                continue
            if not number(answer) or answer not in (1, 2, 3, 4, 5):
                if count:
                    stat["unsure"] += 1
                continue
            if "saved" not in measure:
                if count:
                    stat["missingScore"] += 1
                continue
            paired = True
            if count:
                stat["paired"] += 1
            old = history[b, key]
            old[:] = [item for item in old if 0 < (d - item[0]).days <= 28]
            measure["earlier"] = len(old)
            if len(old) >= 7:
                distances = sorted(abs(s - score) for _, s, _ in old)
                near = [(day0, value) for day0, s, value in old if abs(s - score) <= distances[4]]
                baseline = median(r for _, _, r in old)
                guess = median(r for _, r in near)
                u, v = abs(baseline - answer), abs(guess - answer)
                evaluated = True
                measure.update(
                    usual=baseline,
                    similar=guess,
                    usualError=u,
                    similarError=v,
                    neighborDays=[dt.isoformat() for dt, _ in near],
                )
                if count:
                    stat["evaluated"] += 1
                    stat["usualErrorTotal"] += u
                    stat["similarErrorTotal"] += v
                    stat["better" if v < u else "worse" if v > u else "tied"] += 1
            old.append((d, score, answer))
        if count:
            summary["pairedMornings"] += int(paired)
            summary["comparedMornings"] += int(evaluated)

    agreement = {}
    for key in SCORES:
        eligible = [r["measures"][key] for r in entries if r.get("inSummary") and r["status"] == "stable"]
        valid = [r for r in eligible if "earlier" in r]
        rho = correlation([r["saved"] for r in valid], [r["rating"] for r in valid])
        changes = [abs(r["change"]) for r in eligible if "change" in r]
        agreement[key] = dict(
            rankAgreement=-rho if rho is not None and key == "stress" else rho,
            absoluteChanges=describe(changes),
            changed=sum(v > 1e-9 for v in changes),
        )
    if build:
        data["validate"](summary)
    return dict(
        rows=entries,
        status=dict(excluded),
        agreement=agreement,
        flags=dict(flags),
        summary=summary if build else None,
    )


def stored_sources(db, tables, source, daily, end, ready):
    """Compare each exact storage key separately. Numeric equality cannot identify a winner."""
    columns = set(tables.get("dailyMetric", ((),))[0])
    if not {"day", "deviceId"} <= columns:
        return {}
    mapping = [(k, c) for k, c in DAILY.items() if c in columns and c is not None]
    if not mapping:
        return {}
    select = ",".join(f'"{col}"' for _, col in mapping)
    sources = {}
    blocked = set()
    for device, day, *values in db.execute(
        f'SELECT deviceId, day, {select} FROM dailyMetric ORDER BY deviceId, day'
    ):
        if not (date_value := calendar(day)) or date_value > end:
            continue
        alias = source(device)
        entry = sources.setdefault(alias, dict(rows={}, comparison={}))
        row = entry["rows"].setdefault(day, {})
        for (key, _), value in zip(mapping, values):
            token = (alias, day, key)
            if not number(value) or token in blocked:
                continue
            if key in row and row[key] != value:
                blocked.add(token)
                del row[key]
            else:
                row[key] = value
    if ready:
        for entry in sources.values():
            for day, stored in entry["rows"].items():
                for key, value in stored.items():
                    counts = entry["comparison"].setdefault(key, dict(same=0, different=0, noDisplayValue=0))
                    shown = daily.get(day, {}).get(key)
                    counts["noDisplayValue" if shown is None else "same" if shown == value else "different"] += 1
    return sources


def inventory(db, tables, nights, daily, end, ready):
    """Keep streams separate. Timestamps are Unix seconds. Alias each source only within this review."""

    def has(table, columns):
        return table in tables and set(columns) <= set(tables[table][0])

    aliases = {}

    def source(identifier):
        return aliases.setdefault(identifier, "Source " + str(len(aliases) + 1))

    # Invalid values still contribute to row counts. Do not copy an arbitrary
    # SQLite string or a millisecond value into the first/last timestamp fields.
    def bounds(stamp):
        end_exclusive = ((date.max - date(1970, 1, 1)).days + 1) * 86400
        valid = f"typeof({stamp}) IN ('integer', 'real') AND {stamp}>0 AND {stamp}<{end_exclusive}"
        return f"MIN({stamp}) FILTER (WHERE {valid}), MAX({stamp}) FILTER (WHERE {valid})"

    streams = []
    for name in (
        "hrSample",
        "rrInterval",
        "gravitySample",
        "stepSample",
        "appleStepHour",
        "battery",
        "respSample",
        "spo2Sample",
        "skinTempSample",
        "sleepStateSample",
        "ppgHrSample",
        "rawBatch",
        "ppgWaveformSample",
        "rawImuSample",
        "v18AuxSample",
        "ecgWaveformSample",
        "event",
    ):
        stamp = "capturedAt" if name == "rawBatch" else "ts"
        if has(name, (stamp, "deviceId")):
            for device, n, first, last in db.execute(
                f'SELECT deviceId, COUNT(*), {bounds(stamp)} FROM "{name}" GROUP BY deviceId ORDER BY deviceId'
            ):
                streams.append(dict(stream=name, source=source(device), count=n, first=first, last=last))

    channels = []
    if has("rrInterval", ("deviceId", "srcChannel", "tsSuspect", "rrMs", "ts")):
        for device, channel, count, suspect, outside, first, last in db.execute(
            f"""SELECT deviceId, srcChannel, COUNT(*), SUM(tsSuspect IS 1),
                   SUM(rrMs NOT BETWEEN 300 AND 2000), {bounds("ts")}
                   FROM rrInterval GROUP BY deviceId, srcChannel ORDER BY deviceId, srcChannel"""
        ):
            channels.append(
                dict(
                    source=source(device),
                    code=channel if number(channel) else None,
                    count=count,
                    suspect=suspect,
                    outsideRange=outside,
                    first=first,
                    last=last,
                )
            )

    sessions = []
    for n in nights:
        row = {key: v for key, v in n.items() if number(v)}
        row.update(
            source=source(n["_source"]),
            heartCoverage=100 * n["heartMinutes"] / n["durationMinutes"],
            onsetShiftMinutes=(n["start"] - n["detectedStart"]) / 60,
        )
        sessions.append(row)
    workouts = []
    if has("workout", ("startTs", "endTs", "deviceId")):
        cols = [
            k
            for k in "startTs endTs durationS energyKcal avgHr maxHr strain distanceM steps".split()
            if k in tables["workout"][0]
        ]
        for device, *values in db.execute(
            "SELECT deviceId," + ",".join(cols) + " FROM workout ORDER BY startTs DESC"
        ):
            row = fields(dict(zip(cols, values)), cols)
            workouts.append(dict(row, source=source(device)))
    provenance = []
    if has("scoreInputProvenance", ("day", "key", "sourceId")):
        for device, metric, count in db.execute("""SELECT sourceId, key, COUNT(DISTINCT day)
                FROM scoreInputProvenance GROUP BY sourceId, key ORDER BY sourceId, key"""):
            label = (
                metric
                if metric in {*DAILY, *DAILY.values(), "sleep_performance", "hrv", "rhr", "sleep"}
                else "other"
            )
            provenance.append(dict(source=source(device), metric=label, days=count))
    return dict(
        streams=streams,
        channels=channels,
        nights=sessions,
        workouts=workouts,
        provenance=provenance,
        storedSources=stored_sources(db, tables, source, daily, end, ready),
        tables={key: count for key, (_, count) in tables.items()},
    ), aliases


def extra_context(lab, details, daily, end):
    """Allow only the app's known enums and numbers. Never replay a diagnostic message as HTML."""
    domains = set(
        "universal sleep connection workouts display import steps notifications battery recovery hrv sources stress longevity master".split()
    )
    checks = [
        dict(domain=r["domain"], status=r["status"], count=r["count"])
        for r in details.get("capture_check", [])
        if r.get("domain") in domains
        and r.get("status") in ("ok", "incomplete")
        and type(r.get("count")) is int
    ]
    storage = fields(details.get("storage", {}), ["db_bytes", "raw_capture_bytes"])
    charts = []
    for trend in lab.get("trends", []):
        if trend.get("chart") not in ("charge", "rest", "hrv", "rhr", "effort"):
            continue
        v = str(trend.get("verdict"))
        kind = v.partition("(")[0]
        if kind not in ("tooFew", "aboutTheSame", "up", "down"):
            continue
        chart = dict(
            chart=trend["chart"],
            direction=kind,
            **fields(trend, ["range", "shownRange", "n", "mean", "min", "max"]),
        )
        amount = re.fullmatch(r"(?:up|down)\(amount: (-?[0-9.]+)\)", v)
        if amount and amount[1].count(".") <= 1 and amount[1].strip("-.") and number(float(amount[1])):
            chart["amount"] = float(amount[1])
        charts.append(chart)
    week = lab.get("week", {})
    result = fields(week, ("daysWithData",))
    if calendar(week.get("weekStart")):
        result["weekStart"] = week["weekStart"]
    if week.get("engineBalance") in ("overreaching", "balanced", "underloaded", "insufficient"):
        result["engineBalance"] = week["engineBalance"]
    match = re.fullmatch(
        r"(allInside|above|below)\(days: ([0-7])(?:, of: ([0-7]))?\)", str(week.get("adherence"))
    )
    if match:
        result.update(direction=match[1], days=int(match[2]), total=int(match[3] or match[2]))
    recent = [r for d, r in daily.items() if 0 <= (end - calendar(d)).days < 90]
    stress = [r["stress"] for r in recent if 0 <= r.get("stress", -1) <= 3]
    bands = dict(
        low=sum(v < 1 for v in stress),
        middle=sum(1 <= v < 2 for v in stress),
        high=sum(2 <= v for v in stress),
        missing=90 - len(stress),
    )
    return dict(week=result, trends=charts, stressBands90=bands, captureChecks=checks, storage=storage)


def marker_counts(folder):
    markers = {
        "historyComplete": "session ended — reason=HISTORY_COMPLETE",
        "openFailed": "bootstrap FAILED opening store",
        "backgroundExpired": "background time expired mid-pass",
    }
    counts = dict.fromkeys(markers, 0)
    path = folder / "report.txt"
    if not path.exists():
        return {}
    lines = 0
    with path.open(errors="replace") as f:
        for line in f:
            lines += 1
            for key, text in markers.items():
                counts[key] += int(text in line)
    return dict(lines=lines, **counts)


def compare_exports(old, new):
    """Do not subtract rolling totals. Compare only explicitly selected snapshots."""
    if (
        old.get("format") != "noopU.private-review"
        or old.get("schema") != 1
        or old.get("demonstration") is not new["demonstration"]
    ):
        raise ValueError("Choose two matching private review formats")
    before, after = old.get("origin", {}), new.get("origin", {})
    for key in ("captureKind", "demoSeedRequested"):
        a, b = before.get(key), after.get(key)
        if a not in (None, "unknown") and b not in (None, "unknown") and a != b:
            raise ValueError("Different capture environments")
    boundaries = [calendar(old.get(k)) for k in ("through", "throughCheckIn")]
    if None in boundaries or any(
        calendar(new[k]) < d for k, d in zip(("through", "throughCheckIn"), boundaries)
    ):
        raise ValueError("Check the order of the reports")
    barrier = max(boundaries)
    cutoff = barrier.isoformat()
    completed_days = max(0, (calendar(new["through"]) - barrier).days - 1)
    previous = {x["day"]: x for x in old["diary"]["rows"]}
    current = {x["day"]: x for x in new["diary"]["rows"]}
    if len(previous) != len(old["diary"]["rows"]) or any(
        not calendar(day) or day > cutoff for day in previous.keys() | old["daily"].keys()
    ):
        raise ValueError("Ambiguous earlier review")
    common = previous.keys() & current.keys()
    if not any(
        type(previous[d].get("capturedAt")) is int
        and previous[d]["capturedAt"] == current[d].get("capturedAt")
        and previous[d].get("build") == current[d].get("build")
        for d in common
    ):
        raise ValueError("No shared morning to link these reports")

    def observations(row):
        # Retrained predictions and export-time baselines are not edits to an answer.
        return (
            [
                row.get(k)
                for k in (
                    "capturedAt",
                    "status",
                    "timing",
                    "shownStart",
                    "shownEnd",
                    "bedEstimate",
                    "upEstimate",
                    "build",
                    "reasons",
                )
            ],
            [
                (m, row["measures"].get(m, {}).get("rating"), row["measures"].get(m, {}).get("saved"))
                for m in SCORES
            ],
        )

    fresh = [x for d, x in current.items() if d > cutoff]
    builds = defaultdict(list)
    matches = all(
        x["checks"]["comparison"] == "matches"
        and x["checks"]["indexVerified"]
        and x["checks"].get("changesAvailable") is True
        for x in (old, new)
    )
    if matches:
        for row in fresh:
            if row["status"] == "stable" and row.get("inSummary"):
                builds[str(row["build"])].append(row)
    performance = {}
    for build, entries in builds.items():
        stats = performance[build] = {}
        for key in SCORES:
            readings = [x["measures"][key] for x in entries]
            test = [m for m in readings if "usualError" in m and "similarError" in m]
            wins = sum(m["usualError"] > m["similarError"] for m in test)
            losses = sum(m["usualError"] < m["similarError"] for m in test)
            stats[key] = dict(
                stable=len(entries),
                paired=sum("earlier" in m for m in readings),
                tested=len(test),
                better=wins,
                worse=losses,
                tied=len(test) - wins - losses,
                usual=describe([m["usualError"] for m in test]),
                similar=describe([m["similarError"] for m in test]),
            )
    earlier, later = old["daily"], new["daily"]
    overlap = [d for d in earlier.keys() | later.keys() if d <= cutoff]
    revisions = {}
    for k in DAILY:
        pairs = [(earlier.get(d, {}).get(k), later.get(d, {}).get(k)) for d in overlap]
        revisions[k] = dict(
            added=sum(a is None and b is not None for a, b in pairs),
            absent=sum(a is not None and b is None for a, b in pairs),
            changed=sum(a != b for a, b in pairs if a is not None and b is not None),
            newDays=sum(k in row for d, row in later.items() if cutoff < d < new["through"]),
        )
    return dict(
        after=cutoff,
        completedDays=completed_days,
        freshMornings=len(fresh),
        byBuild=performance,
        newByStatus=dict(Counter(x["status"] for x in fresh)),
        verifiedTotals=matches,
        lateMornings=sum(d <= cutoff and d not in previous for d in current),
        missingMornings=len(previous.keys() - current.keys()),
        correctedMornings=sum(observations(previous[d]) != observations(current[d]) for d in common),
        revisedReadings=revisions if matches else {},
    )


def generate(
    *,
    folder,
    db,
    tables,
    lab,
    days,
    nights,
    snapshots,
    answers,
    questions,
    stored,
    series,
    conflicts,
    correlation,
    calibration,
    complete,
    incomplete,
    demonstration=False,
    previous=None,
):
    meta = folder / "meta.json"
    details = json.loads(meta.read_bytes()) if meta.exists() else {}
    if (folder / "export-index.json").exists() and (details.get("schema") != 1 or lab.get("schema") != 1):
        raise ValueError("Unsupported app export")
    if "deviceEvidenceVersion" in lab and (
        lab["deviceEvidenceVersion"] != 1 or not (folder / "device.json").is_file()
    ):
        raise ValueError("Missing or unsupported device evidence")
    context = lab.get("transfer", {})
    start, stop = (context.get(k, {}) for k in ("start", "end"))
    # The display can legitimately use a different day from the 04:00 morning cutoff.
    display_end = calendar(lab.get("asOfDay")) or calendar(str(lab.get("exportedAt", ""))[:10])
    check_end = calendar(start.get("logicalDay")) or display_end
    if display_end is None:
        display_end = check_end or date.today()
    check_end = check_end or display_end
    build = build_number(lab.get("app", {}).get("build"))
    transfer = dict(
        start=fields(start, TRANSFER),
        end=fields(stop, TRANSFER),
        **fields(context, ("sourceChanged", "dayChanged", "revisionChanged")),
    )
    # The displayed date can advance without crossing the morning cutoff.
    for key, snapshot in (("start", start), ("end", stop)):
        for name in ("readingDay", "logicalDay"):
            if parsed := calendar(snapshot.get(name)):
                transfer[key][name] = parsed.isoformat()

    def changed(field):
        a, b = (transfer[side].get(field) for side in ("start", "end"))
        return a != b and (a is not None or b is not None)

    offset_changed = changed("utcOffsetMinutes")
    reading_changed = changed("readingDay")
    daily, blocked, dropped = daily_data(lab, stored, series, display_end)
    # Keep the exact evidence paths so a reviewer can tell a missing capture
    # from a pending history read, an active recalculation or a changed day.
    blockers = []
    if not isinstance(lab.get("dailyReview"), list):
        blockers.append("dailyReview.missing")
    if lab.get("checkInReadFailed"):
        blockers.append("checkInReadFailed")
    for key in ("utcOffsetMinutes", "readingDay", "logicalDay"):
        if changed(key):
            blockers.append(f"transfer.{key}.changed")
    for key in ("dayChanged", "revisionChanged", "sourceChanged"):
        if context.get(key) is not False:
            blockers.append(f"transfer.{key}" if context.get(key) is True else f"transfer.{key}.unknown")
    for edge, row in (("start", start), ("end", stop)):
        for key in ("historyPendingSync", "computing", "refreshing", "backfilling", "syncErrorPresent", "unarchivedRejections"):
            if row.get(key):
                blockers.append(f"transfer.{edge}.{key}")
    ready = not blockers
    diary = compare_mornings(
        complete, incomplete, snapshots, answers, questions, daily, check_end, build, ready, correlation
    )
    actual = lab.get("checkInReview")
    match = "absent"
    if actual is not None:
        try:
            runpy.run_path(str(HERE / "review.py"))["validate"](actual)
        except (KeyError, TypeError, ValueError):
            match = "invalid"
        else:
            match = "matches" if actual == diary["summary"] else "different"
    data, aliases = inventory(db, tables, nights, daily, display_end, ready)
    evidence = runpy.run_path(str(HERE / "ai-evidence.py"))
    device = evidence["runtime"](folder, build)
    origin = evidence["origin"](folder, lab, details, build, tables, nights, device)
    warnings = []
    if origin["captureKind"] == "simulator":
        warnings.append("Simulator capture. Imported records may be private. Do not infer physical phone behavior.")
    if origin["demoSeedRequested"]:
        warnings.append("A demo was requested. Verify which rows were generated before interpreting history.")
    if not origin["hrRows"] and not origin["ppgHrRows"]:
        warnings.append("There are no heart-rate samples. Stored scores cannot substitute for missing samples.")
    if not origin["rrRows"]:
        warnings.append("Beat intervals are absent. A recorded HRV value cannot be reconstructed here.")
    if origin["nightsWithOpticalFallback"]:
        warnings.append("Heart coverage includes optical estimates. Inspect measured and fallback coverage separately.")
    if not origin["settingsIncluded"]:
        warnings.append("The backup omits settings. Do not assume default preferences.")
    if device.get("platform") == "iOS" and not device["windows"]:
        warnings.append("No iOS performance windows were supplied. Energy use and responsiveness remain unknown.")
    if not (folder / "export-index.json").exists():
        warnings.append("This older export has no file inventory. File hashes cannot be checked.")
    if offset_changed or reading_changed:
        warnings.append("UTC offset or displayed day changed during transfer. Use the original sample times.")
    if not ready:
        warnings.append(
            "Saved versus later differences are withheld. Check " + ", ".join(blockers) + "."
        )
    if match in ("invalid", "different") or lab.get("checkInReadFailed"):
        warnings.append(
            "The diary and app totals could not be reconciled. Check the snapshot before interpreting comparisons."
        )
    if conflicts + blocked:
        warnings.append("Some sources disagree. Conflicting values have been withheld within each series.")
    if details.get("truncated"):
        warnings.append("The Test Centre limited the raw log. Its counts may cover only part of the session.")
    if stop.get("unarchivedRejections", 0) or stop.get("syncErrorPresent"):
        warnings.append("Inspect the sync diagnostics for incomplete transfers or rejected data.")
    if not data["nights"]:
        warnings.append("No eligible recorded nights with this schema. Sleep signal coverage is unknown.")
    elif any(not n.get("adjacent") for n in data["nights"]):
        warnings.append(
            "At least one sleep period has no usable adjacent intervals. Review source and sampling gaps."
        )
    if len({n["source"] for n in data["nights"]}) > 1:
        warnings.append("Multiple sleep sources appear. Check dates before attributing a change to the app.")
    if not diary["summary"] or not diary["summary"]["comparedMornings"]:
        warnings.append(
            "No same-build morning has enough earlier answers yet. Accumulate automatic check-ins before comparing."
        )
    if not daily:
        warnings.append("No resolved days were available. Empty columns are unknown.")
    if dropped or lab.get("nonFiniteValuesOmitted", 0):
        warnings.append("Invalid dates, future days or non-finite readings were set aside.")
    step = lab.get("stepCalibration", {})
    windows = step.get("windows", []) if isinstance(step, dict) else []
    # Keep only the numeric calibration observations. A phone/strap pair is a comparison, not ground truth.
    windows = [x for x in windows if isinstance(x, list) and len(x) == 3 and all(number(n) for n in x)]
    batteries = sorted(
        [
            fields(x, ("unix", "percent"))
            for x in lab.get("batterySamples", [])
            if number(x.get("unix")) and number(x.get("percent")) and 0 <= x["percent"] <= 100
        ],
        key=lambda x: x["unix"],
    )
    nap = Counter(x["answer"] for x in lab.get("napFeedback", []) if x.get("answer") in ("yes", "no", "unsure"))
    export = {}
    for f in sorted(folder.iterdir()):
        if f.is_file():
            key = (
                f.name
                if f.name
                in {
                    "lab.json",
                    "meta.json",
                    "review-map.json",
                    "device.json",
                    "report.txt",
                    "README.md",
                    "export-index.json",
                    "noop-backup.noopbak",
                }
                else "additionalDiagnostics"
            )
            export[key] = export.get(key, 0) + f.stat().st_size
    raw = {}
    for day, record in sorted(stored.items()):
        if calendar(day) and calendar(day) <= display_end:
            raw[day] = {key: record[col] for key, col in DAILY.items() if col and number(record.get(col))}
    profile = fields(lab.get("profile", {}), ("age", "weightKg", "heightCm", "effortHRmax", "hrMaxOverride"))
    settings = folder / "backup/settings.json"
    saved = json.loads(settings.read_bytes()) if settings.is_file() else {}
    differences = [k for k in profile if "profile." + k in saved and saved["profile." + k] != profile[k]]
    if differences:
        warnings.append("Saved and active profile inputs differ. Check configuration before evaluating scores.")
    context_data = extra_context(lab, details, daily, display_end)
    if checks_missing := sum(c["status"] == "incomplete" for c in context_data["captureChecks"]):
        warnings.append(
            f"{checks_missing} diagnostic areas lack an expected log marker. Check whether the action ran."
        )
    report = dict(
        format="noopU.private-review",
        schema=1,
        demonstration=demonstration,
        origin=origin,
        build=build,
        through=display_end.isoformat(),
        throughCheckIn=check_end.isoformat(),
        days=days,
        checks=dict(
            indexVerified=(folder / "export-index.json").exists(),
            mapVerified=origin["mapVerified"],
            database="quick_check passed",
            comparison=match,
            changesAvailable=ready,
            changeBlockers=blockers,
            offsetChanged=offset_changed,
            readingDayChanged=reading_changed,
            ambiguousRaw=conflicts,
            ambiguousDaily=blocked,
            withheldDates=dropped,
            nonFinite=lab.get("nonFiniteValuesOmitted", 0),
            rawLogTruncated=details.get("truncated"),
            profileDifferences=differences,
        ),
        capture=transfer,
        log=marker_counts(folder),
        fileSizes=export,
        cautions=warnings,
        coverage=coverage(daily, display_end, days),
        daily=daily,
        storedDaily=raw,
        diary=diary,
        calibration=dict(
            explanation=calibration(step),
            windows=windows,
            **fields(step, ("enabled", "phoneStepsAllowed", "ticksPerStepInUse")),
        ),
        battery=batteries,
        napFeedback=dict(nap),
        profileInputs=profile,
        exercise=fields(
            lab.get("workouts", {}),
            """last7Count last7Minutes previous7Count moderateMinutes
                        vigorousMinutes guidelineMinutes withoutHeartRate strengthDays rowsLast30Days""".split(),
        ),
        **data,
        **context_data,
    )
    if previous is not None:
        try:
            if previous.is_symlink() or not previous.is_file():
                raise ValueError
            with previous.open("rb") as stream:
                report["followUp"] = compare_exports(json.load(stream), report)
        except (OSError, ValueError, KeyError, IndexError, TypeError, AttributeError, RecursionError):
            warnings.append(
                "The earlier review could not be matched safely. Check its dates and shared history. This review stands alone."
            )
    page = runpy.run_path(str(HERE / "review-page.py"))["render"](report)
    out = folder / "private-review"
    out.mkdir(mode=0o700)
    try:
        review = json.dumps(report, allow_nan=False, indent=2, ensure_ascii=False)
        for name, contents in (
            ("review.json", review),
            ("review.html", page),
            *evidence["files"](folder, db, tables, report, aliases, review + "\n", device),
        ):
            with os.fdopen(os.open(out / name, os.O_WRONLY | os.O_EXCL | os.O_CREAT, 0o600), "w", encoding="utf-8") as out_file:
                out_file.write(contents + "\n")
    except BaseException:
        shutil.rmtree(out)
        raise
    return out / "review.html"
