#!/usr/bin/env python3
"""Read a NOOP developer file (Test Centre -> Developer export -> Make the developer file) on this Mac.

    python3.12 -I dist/tools/lab.py <noop-lab-....zip> [--days 60]

The protocol is handbook features/lab.md. The file holds the wearer's health data. It is unpacked under
a fresh dist/private/lab/report-*/ folder (ignored, never committed or uploaded). Keep the output private:
  - lab.json: the build and results at export time. --details adds profile, device, dates and screen text.
  - what the file holds (backup tables and row counts, the strap log's size);
  - sleep feedback: the "sleep times right" answers, and the nights the wearer corrected on the Sleep tab (the
    detected onset is kept beside the corrected one, `startTsAdjusted`);
  - the morning check-ins against Charge, Rest and Stress (Spearman rank correlation, n), the subjective comparison of handbook features/checkup.md;
  - how the morning Stress number falls into its bands (finding S12);
  - what each Simple Trends chart would say over the last 30 and 90 days (finding S14);
  - per-day coverage of the main readings.
It discovers tables by their columns rather than by name, because the schema grows through migrations.
Read with python -I (the file is untrusted input); it never executes anything from the file.
"""
import json
import math
import os
import sqlite3
import statistics
import sys
import tempfile
import unicodedata
import zipfile
from pathlib import Path

HERE = Path(__file__).resolve().parent
PRIVATE = HERE.parent / "private" / "lab"
SLEEP_TIMES_Q = "Check-in: sleep times right (1/0)"
CHECKIN = {"Check-in: rested (1-5)": "recovery", "Check-in: slept well (1-5)": "sleep_performance",
           "Check-in: relaxed (1-5)": "stress"}


def unpack(zip_path: Path) -> Path:
    # Never read stale files from a previous same-named export. The outer archive
    # cannot supply files in the inner backup folder.
    PRIVATE.mkdir(parents=True, exist_ok=True, mode=0o700)
    out = Path(tempfile.mkdtemp(prefix="report-", dir=PRIVATE))

    def extract(path, destination, outer=False):
        seen = set()
        with zipfile.ZipFile(path) as z:
            for info in z.infolist():
                key = unicodedata.normalize("NFC", info.filename).casefold().rstrip("/")
                if (not key or "\\" in key or any(p in {"", ".", ".."} for p in key.split("/"))
                        or key in seen or outer and key.split("/")[0] == "backup"):
                    raise SystemExit("Unsafe or ambiguous name in the developer file")
                seen.add(key)
            z.extractall(destination)

    extract(zip_path, out, outer=True)
    backup = out / "noop-backup.noopbak"
    if backup.is_file():
        extract(backup, out / "backup")
    return out


def tables(db):
    rows = db.execute("SELECT name FROM sqlite_master WHERE type='table' ORDER BY name").fetchall()
    out = {}
    for (name,) in rows:
        if not name.replace("_", "").isalnum():
            continue
        cols = [r[1] for r in db.execute(f'PRAGMA table_info("{name}")')]
        count = db.execute(f'SELECT COUNT(*) FROM "{name}"').fetchone()[0]
        out[name] = (cols, count)
    return out


def ranks(values):
    order = sorted(range(len(values)), key=lambda i: values[i])
    r = [0.0] * len(values)
    i = 0
    while i < len(order):
        j = i
        while j + 1 < len(order) and values[order[j + 1]] == values[order[i]]:
            j += 1
        for k in range(i, j + 1):
            r[order[k]] = (i + j) / 2 + 1
        i = j + 1
    return r


def spearman(xs, ys):
    if len(xs) < 3:
        return None
    rx, ry = ranks(xs), ranks(ys)
    mx, my = sum(rx) / len(rx), sum(ry) / len(ry)
    sxy = sum((a - mx) * (b - my) for a, b in zip(rx, ry))
    sx = math.sqrt(sum((a - mx) ** 2 for a in rx))
    sy = math.sqrt(sum((b - my) ** 2 for b in ry))
    return sxy / (sx * sy) if sx > 0 and sy > 0 else None


def verdict(values, decimals=0):
    """SimpleTrendRules.verdict (Strand/Data/SimpleTrends.swift), the same arithmetic."""
    if len(values) < 4:
        return "too few"
    mid = len(values) // 2
    a, b = values[:mid], values[mid:]
    ma, mb = sum(a) / len(a), sum(b) / len(b)
    delta = mb - ma
    ra, rb = [v - ma for v in a], [v - mb for v in b]
    squares = sum(v * v for v in ra + rb)
    sd = math.sqrt(squares / (len(values) - 2))
    lagged = sum(h[i - 1] * h[i] for h in (ra, rb) for i in range(1, len(h)))
    rho = min(0.9, max(0.0, lagged / squares)) if squares > 0 else 0.0
    te = sd * math.sqrt(1 / len(a) + 1 / len(b)) * math.sqrt((1 + rho) / (1 - rho))
    bar = max(0.5 * sd, 2 * te)
    scale = 10 ** decimals
    amount = math.floor(abs(delta) * scale + 0.5) / scale
    if abs(delta) < bar or amount == 0:
        return f"about the same (change {delta:+.1f}, bar {bar:.1f}, r {rho:.2f})"
    return f"{'up' if delta > 0 else 'down'} {amount} (bar {bar:.1f}, r {rho:.2f})"


def night_beats(db, device, start, end):
    """Read one strap. WHOOP 5 history wins over standard BLE for the entire session, as in Reads.swift."""
    registry = db.execute("SELECT model, brand FROM pairedDevice WHERE id = ?", (device,)).fetchone()
    model, brand = ((v or "").lower() for v in (registry or ("", "")))
    tagged = db.execute("SELECT 1 FROM rrInterval WHERE deviceId = ? AND srcChannel IN (5, 6, 7) LIMIT 1",
                        (device,)).fetchone()
    whoop5 = brand in ("", "whoop") and model not in ("4.0", "whoop 4.0") and (
        tagged or model in ("5.0", "5.0 mg", "whoop 5.0", "whoop 5.0 / mg", "mg", "whoop5"))
    where = "deviceId = :id AND ts BETWEEN :a AND :b AND (tsSuspect IS NULL OR tsSuspect <> 1)"
    choice = (f"AND srcChannel = (SELECT MIN(srcChannel) FROM rrInterval WHERE {where} AND srcChannel IN (5, 7))"
              if whoop5 else "")
    return list(db.execute(
        f"SELECT ts, rrMs FROM rrInterval WHERE {where} {choice} ORDER BY ts, ord, rrMs, seq",
        {"id": device, "a": start, "b": end}))


def night_intervals(db, device, start, end):
    return [value for _, value in night_beats(db, device, start, end)]


def diagnostic_rmssd(beats):
    """Check the timed whole-session filter independently. This is not the stored nightly score."""
    ranged = [(i, t, v) for i, (t, v) in enumerate(beats)
              if type(v) in (float, int) and 300 <= v <= 2000]
    kept = []
    for pos, beat in enumerate(ranged):
        near = ranged[max(0, pos - 2):pos] + ranged[pos+1:pos+3]
        if len(near) >= 2:
            center = statistics.median(v for _, _, v in near)
            if abs(beat[2] - center) / center > 0.20:
                continue
        kept.append(beat)
    changes = [(b[2] - a[2]) ** 2 for a, b in zip(kept, kept[1:])
               if b[0] == a[0] + 1 and 0 <= b[1] - a[1] <= 5]
    value = math.sqrt(sum(changes) / len(changes)) if len(kept) >= 20 and changes else None
    return len(beats) - len(kept), len(changes), value


def remember(mapping, ambiguous, group, key, value):
    """Retain a retrospective reading only when sources agree. Never use row order as precedence."""
    if type(value) not in (int, float) or not math.isfinite(value) or (group, key) in ambiguous:
        return
    row = mapping.setdefault(group, {})
    if key in row and row[key] != value:
        ambiguous.add((group, key))
        del row[key]
    else:
        row[key] = value


def snapshots(rows):
    prefix = "NOOP check-in v1 "
    records = {}
    for day, note in rows:
        if not isinstance(note, str) or not note.startswith(prefix):
            continue
        try:
            rec = json.loads(note[len(prefix):])
        except (ValueError, RecursionError):
            continue
        if isinstance(rec, dict):
            records[day] = rec
    return records


def available_scores(records, key):
    """No carry, imputation or fallback to what a later export said."""
    return {day: r[key] for day, r in records.items()
            if r.get("manual") is False and r.get("updating") is False
            and type(r.get(key)) in (int, float) and 0 <= r[key] <= (3 if key == "stress" else 100)}


def nap_counts(entries):
    return tuple(sum(r.get("answer") == answer for r in entries) for answer in ("yes", "no", "unsure"))


def profile_differences(live, saved):
    """Compare only shared keys. Missing preferences are common in backups."""
    keys = ("age", "sex", "heightCm", "weightKg", "hrMaxOverride")
    return [k for k in keys if k in live and "profile." + k in saved and live[k] != saved["profile." + k]]


def timing_answers(numeric, records):
    """A later check-in without a timing question supersedes an earlier timing answer on that date."""
    result = dict(numeric)
    for day, record in records.items():
        result.pop(day, None)
        if record.get("timing") in ("right", "wrong"):
            result[day] = int(record["timing"] == "right")
    return result


def calibration_summary(data):
    """The latest attempt can overwrite windows without replacing the last successful fit."""
    if not isinstance(data, dict):
        return "malformed step calibration"
    windows = data.get("windows", [])
    if not isinstance(windows, list) or not all(
        isinstance(row, list) and len(row) == 3 and
        all(type(n) is int and 0 <= n < 2**63 for n in row) for row in windows
    ):
        return "malformed calibration windows, no comparison"
    # Same filtering and positive nearest-rank tie break as StepCalibration.calibrate.
    pairs = sorted((t, p, k) for t, p, k in windows if p >= 500 and k >= 100)
    out = f"{len(pairs)} eligible quarters, {sum(p >= 1000 for _, p, _ in pairs)} with at least 1000 phone steps"
    overlap = any(b[0] - a[0] < 900 for a, b in zip(pairs, pairs[1:]))
    fit = None
    if pairs:
        ratios = sorted(k / p for _, p, k in pairs)
        q1, median, q3 = [ratios[math.floor(q * (len(pairs) - 1) + 0.5)] for q in (0.25, 0.5, 0.75)]
        rounded = math.floor(median * 100 + 0.5) / 100
        out += f", median {rounded:.2f} (middle half {q1:.3f}–{q3:.3f})"
    if overlap:
        out += ", overlapping windows"
    elif len(pairs) < 8:
        out += ", fewer than 8 quarters"
    elif not 0.5 <= median <= 3:
        out += ", median outside range"
    elif (q3 - q1) / median > 0.5:
        out += ", too variable"
    else:
        fit = rounded
        out += ", passes fit checks"

    def scale(value):
        return value if type(value) in (float, int) and 0 < value <= 30 else None

    active = scale(data.get("ticksPerStepInUse"))
    result = data.get("result")
    if result is None:
        return out + f", no successful fit recorded, in profile at export {active}"
    if not isinstance(result, dict):
        return out + ", malformed saved result"
    learned = scale(result.get("ticksPerStep"))
    out += f", last success {learned}, in profile at export {active}"
    # At most the last 300 windows are exported. Even a match cannot prove a particular
    # pass used the factor, or that the wearer still uses the strap that supplied it.
    if learned is None or any(type(result.get(k)) is not int or result[k] <= 0
                              for k in ("at", "windows", "phoneSteps")):
        out += ", incomplete saved result"
    elif len(windows) == 300 and result["windows"] > len(windows):
        out += ", possibly truncated window list, full fit cannot be checked"
    elif (fit != learned or result["windows"] != len(pairs)
          or sum(p for _, p, _ in pairs) != result["phoneSteps"]
          or any(t < result["at"] - 7*86400 or t + 900 > result["at"] for t, _, _ in pairs)):
        out += ", these windows cannot explain last success"
    else:
        out += ", windows consistent with last success"
    if learned and active and abs(learned - active) >= 0.02:
        out += " — differ, check the last completed scoring pass before interpreting totals"
    return out


def main():
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    if not args:
        raise SystemExit(__doc__)
    details = "--details" in sys.argv
    days = 60
    if "--days" in sys.argv:
        days = int(sys.argv[sys.argv.index("--days") + 1])
    folder = unpack(Path(args[0]).expanduser())
    print(f"unpacked into {folder} (private, ignored)")
    lab_path = folder / "lab.json"
    lab = {}
    if lab_path.exists():
        lab = json.loads(lab_path.read_text())
        print(f"\n== lab.json (schema {lab.get('schema')})")
        if details:
            for key in ("exportedAt", "app", "device", "profile", "strap", "checkIn", "workouts"):
                print(f"  {key}: {lab.get(key)}")
        settings = folder / "backup/settings.json"
        if settings.is_file():
            mismatch = profile_differences(lab.get("profile", {}), json.loads(settings.read_text()))
            if mismatch:
                print("  Saved profile differs from live export for", ", ".join(mismatch))
        if "stepCalibration" in lab:
            print("  steps:", calibration_summary(lab["stepCalibration"]))
        if "napFeedback" in lab:
            print("  nap answers (yes, no, unsure):", nap_counts(lab["napFeedback"]))
        else:
            print("  nap answers unavailable in this export")
        if details:
            week = lab.get("week", {})
            print(f"  week {week.get('weekStart')}: engine balance {week.get('engineBalance')}; "
                  f"Simple adherence {week.get('adherence')}")
            for line in week.get("engineFocalPoints", []):
                print(f"    engine: {line}")
            for line in week.get("simpleLines", []):
                print(f"    simple: {line}")
        changed = [t for t in lab.get("trends", []) if not str(t.get("verdict", "")).startswith(("aboutTheSame", "tooFew"))]
        print(f"  Simple Trends verdicts: {len(lab.get('trends', []))} chart-ranges, {len(changed)} say up or down"
              + "".join(f"\n    {t['chart']} over {t['range'] or 'all'} days: {t['verdict']}" for t in changed))
    for f in sorted(folder.iterdir()):
        if f.is_file():
            print(f"  {f.name}: {f.stat().st_size:,} bytes")
    dbs = list((folder / "backup").glob("*.sqlite"))
    if len(dbs) != 1 or any((folder / "backup").glob("*.sqlite-wal")):
        raise SystemExit("Expected one self-contained database in the backup")
    db = sqlite3.connect(dbs[0].resolve().as_uri() + "?mode=ro&immutable=1", uri=True)
    db.execute("PRAGMA trusted_schema = OFF")
    t = tables(db)
    print("\n== tables (rows)")
    for name, (cols, count) in t.items():
        print(f"  {name}: {count:,}")

    # The day rows: the table with day, recovery and strain columns.
    daily = next((n for n, (c, _) in t.items() if {"day", "recovery", "strain"} <= set(c)), None)
    day_rows, conflicts = {}, set()
    if daily:
        cols = t[daily][0]
        for row in db.execute(f'SELECT * FROM "{daily}" ORDER BY day'):
            rec = dict(zip(cols, row))
            day_rows.setdefault(rec["day"], {})
            for key, value in rec.items():
                if key not in {"deviceId", "day"}:
                    remember(day_rows, conflicts, rec["day"], key, value)
        if conflicts:
            print("  Distinct daily fields with conflicting values withheld", len(conflicts))
    recent = sorted(day_rows)[-days:]
    print(f"\n== day rows ({daily}): {len(day_rows)} days, showing the last {len(recent)}")
    for key in ["recovery", "strain", "restingHr", "avgHrv", "totalSleepMin", "respRateBpm", "spo2Pct", "skinTempDevC"]:
        present = sum(1 for d in recent if key in day_rows[d])
        print(f"  {key}: {present} of {len(recent)} days")

    # Metric series (stress, sleep_performance): a table with key/day/value-like columns.
    series, disagreements = {}, set()
    for name, (cols, _) in t.items():
        lc = [c.lower() for c in cols]
        if "day" in lc and "value" in lc and ("key" in lc or "metric" in lc):
            kcol = cols[lc.index("key")] if "key" in lc else cols[lc.index("metric")]
            for k, d, v in db.execute(f'SELECT "{kcol}", day, value FROM "{name}"'):
                remember(series, disagreements, k, d, v)
    if disagreements:
        print("  Conflicting series readings withheld", len(disagreements))
    if series:
        print(f"\n== metric series keys: {', '.join(sorted(series)[:30])}")

    # Historical chart recomputed with the current baseline. This is not a morning snapshot.
    if lab_path.exists() and lab.get("stressDaily"):
        reported, disagreements = {}, set()
        for row in lab["stressDaily"]:
            remember(reported, disagreements, "stress", row["day"], row["value"])
        series["stress"] = reported.get("stress", {})

    # Check-ins: journal rows under the fixed questions, with a numeric value.
    journal = next((n for n, (c, _) in t.items() if {"day", "question"} <= set(c)), None)
    checkins = {}
    records = {}
    if journal:
        cols = t[journal][0]
        vcol = next((c for c in cols if c.lower() in ("numericvalue", "value")), None)
        value = f'"{vcol}"' if vcol else "NULL"
        note = "notes" if "notes" in cols else "NULL"
        where = " WHERE deviceId = 'noop-journal'" if "deviceId" in cols else ""
        if "answeredYes" in cols:
            where += (" AND " if where else " WHERE ") + "answeredYes = 1"
        rows = {}
        for q, d, v, n in db.execute(f'SELECT question, day, {value}, {note} FROM "{journal}"{where}'):
            if q in CHECKIN or q == SLEEP_TIMES_Q:
                key = q, d
                rows[key] = (v, n) if key not in rows else None
        notes = []
        for (q, d), pair in rows.items():
            if pair is None:
                continue
            v, n = pair
            if q == next(iter(CHECKIN)):
                notes.append((d, n))
            scale = (0, 1) if q == SLEEP_TIMES_Q else (1, 2, 3, 4, 5)
            if type(v) in (int, float) and v in scale:
                checkins.setdefault(q, {})[d] = v
        records = snapshots(notes)
    print(f"\n== morning check-ins: {', '.join(f'{q}: {len(v)} days' for q, v in checkins.items()) or 'none'}")
    if records:
        print(f"  at save: {len(records)} snapshots, {sum(r.get('manual') is True for r in records.values())} manual, "
              f"{sum(r.get('updating') is True for r in records.values())} updating")
        print("  timing unsure", sum(r.get("timing") == "unsure" for r in records.values()),
              "without timing answer", sum(r.get("timing") is None for r in records.values()),
              "rough bed/up estimates", sum(r.get("bedEstimate") is not None for r in records.values()),
              sum(r.get("upEstimate") is not None for r in records.values()))
        for q, key in zip(CHECKIN, ("charge", "rest", "stress")):
            current = available_scores(records, key)
            later = {d: r["recovery"] for d, r in day_rows.items() if "recovery" in r} if key == "charge" \
                else series.get(CHECKIN[q], {})
            changes = [abs(current[d] - later[d]) for d in current.keys() & later.keys()]
            if changes:
                print(f"  {key} at save vs export, n {len(changes)}, median absolute difference "
                      f"{statistics.median(changes):.3f}, max {max(changes):.3f}")
            answers = checkins.get(q, {})
            days_with_both = sorted(set(answers) & set(current))
            rho = spearman([answers[d] for d in days_with_both], [current[d] for d in days_with_both])
            shown = "n/a" if rho is None else f"{(-rho if key == 'stress' else rho):+.2f}"
            print(f"  {key} at automatic check-in, excluding known updates: n {len(days_with_both)}, agreement {shown}")
    else:
        print("  No scores captured at check-in. Retrospective comparisons only.")
    right = timing_answers(checkins.get(SLEEP_TIMES_Q, {}), records)
    if right:
        wrong_days = sorted(d for d, v in right.items() if v < 1)
        print(f"  sleep times right on {len(right) - len(wrong_days)} of {len(right)} mornings")
        if details:
            print("  Wrong on", ", ".join(wrong_days) or "none")
    sessions = next((n for n, (c, _) in t.items() if {"startTs", "endTs", "userEdited"} <= set(c)), None)
    if sessions:
        cols = t[sessions][0]
        edited = db.execute(f'SELECT startTs, endTs, startTsAdjusted FROM "{sessions}" WHERE userEdited = 1').fetchall()
        long_edits = [(start, adj) for start, end, adj in edited
                      if end - (adj if adj is not None else start) >= 10800]
        shifts = sorted((adj - start) / 60 for start, adj in long_edits if adj is not None)
        print(f"  edited or manual sessions: {len(edited)}, of which {len(long_edits)} lasted at least 3 h"
              + (f"; onset moved by median {statistics.median(shifts):+.0f} min (range {shifts[0]:+.0f} to {shifts[-1]:+.0f})"
                 if shifts else "")
              + ". The corrected wake time replaces the detected one, so wake errors show only as 'wrong' answers.")
    print("  Retrospective scores at export. Stress uses the export-time baseline. Answers are subjective.")
    for q, score in CHECKIN.items():
        answers = checkins.get(q, {})
        source = {d: r["recovery"] for d, r in day_rows.items() if "recovery" in r} if score == "recovery" \
            else series.get(score, {})
        shared = sorted(set(answers) & set(source))
        rho = spearman([answers[d] for d in shared], [source[d] for d in shared])
        sign = -1 if score == "stress" else 1   # relaxed (5 = calm) against stress (3 = strained)
        shown = "n/a" if rho is None else f"{sign * rho:+.2f}"
        print(f"  {q} against {score}: n {len(shared)}, rank agreement {shown}"
              + (" (sign flipped: a calm answer should meet a low stress)" if score == "stress" else ""))

    stress = series.get("stress", {})
    if stress:
        vals = [stress[d] for d in sorted(stress)[-days:]]
        high = sum(v >= 2.0 for v in vals)
        low = sum(v < 1.0 for v in vals)
        print(f"\n== S12, retrospective Stress bands over {len(vals)} days: high {high}, medium {len(vals) - high - low}, low {low}")

    print("\n== S14, what each Simple Trends chart would say")
    charts = {"Charge": "recovery", "Resting heart rate": "restingHr", "HRV": "avgHrv", "Effort": "strain"}
    for window in (30, 90):
        keys = sorted(day_rows)[-window:]
        for title, key in charts.items():
            vals = [day_rows[d][key] for d in keys if key in day_rows[d]]
            print(f"  last {window} days, {title}: {verdict(vals)} over {len(vals)} days")
        rest = series.get("sleep_performance", {})
        vals = [rest[d] for d in keys if d in rest]
        print(f"  last {window} days, Rest: {verdict(vals)} over {len(vals)} days")

    # Per-night coverage of the raw streams: is the strap's data complete and clean enough to trust a night?
    # Check timed pairs independently. Never splice across a rejected beat or a long gap.
    if sessions and "hrSample" in t and "rrInterval" in t:
        nights = db.execute(f'SELECT deviceId, startTs, endTs, startTsAdjusted, avgHrv, restingHr FROM "{sessions}" '
                            f'WHERE endTs - COALESCE(startTsAdjusted, startTs) >= 10800 ORDER BY endTs DESC LIMIT 30').fetchall()
        print(f"\n== raw streams, last {len(nights)} sessions of 3 h or more")
        print("  Diagnostic RMSSD covers the entire session. Stored HRV can use different periods.")
        print("  night              HR cover  HR gap  R-R n    R-R flagged   pairs   RMSSD    stored HRV  SpO2 n  resp n  skin n")
        for owner, start, end, adj, stored_hrv, stored_rhr in nights:
            device = owner.removesuffix("-noop")
            a = adj if adj is not None else start
            minutes = max(1, (end - a + 59) // 60)
            hr = [r[0] for r in db.execute("SELECT ts FROM hrSample WHERE deviceId = ? AND ts >= ? AND ts < ? ORDER BY ts",
                                          (device, a, end))]
            covered = len({(ts - a) // 60 for ts in hr})
            gaps = [b - x for x, b in zip([a] + hr, hr + [end])]
            rr = night_beats(db, device, a, end)
            flagged, pairs, rmssd = diagnostic_rmssd(rr)
            counts = [db.execute(f"SELECT COUNT(*) FROM {tb} WHERE deviceId = ? AND ts BETWEEN ? AND ?",
                                 (device, a, end)).fetchone()[0]
                      if tb in t else 0 for tb in ("spo2Sample", "respSample", "skinTempSample")]
            from datetime import datetime
            when = datetime.fromtimestamp(end).strftime("%Y-%m-%d %H:%M") if details else " " * 16
            print(f"  {when}  {100 * covered / minutes:6.1f} %  {max(gaps) / 60:5.0f} m  {len(rr):6d}  "
                  f"{(100 * flagged / len(rr)) if rr else 0:8.1f} %  "
                  f"{pairs:6d}  {rmssd if rmssd is not None else float('nan'):7.1f}  "
                  f"{stored_hrv if stored_hrv is not None else float('nan'):10.1f}  "
                  f"{counts[0]:6d}  {counts[1]:6d}  {counts[2]:6d}")

    db.close()
    log = folder / "report.txt"
    if log.exists():
        text = log.read_text(errors="replace").splitlines()
        print(f"\n== strap log: {len(text):,} lines")
        for marker in ("session ended — reason=HISTORY_COMPLETE", "bootstrap FAILED opening store",
                       "background time expired mid-pass"):
            print(f"  {marker}: {sum(marker in line for line in text)}")


if __name__ == "__main__":
    main()
