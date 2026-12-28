#!/usr/bin/env python3
"""Read one voluntary noopU morning summary on this Mac. No storage or network access.

    python3.12 -I dist/tools/review.py /path/to/noopU-check-in-summary.json

A report is a replacement snapshot. Do not combine counts from overlapping reports.
"""
import argparse
import json
import re
from pathlib import Path

METRICS = ("charge", "rest", "stress")
SETTINGS = dict(schema=1, days=90, historyDays=28, minimumHistory=7, neighbors=5)
COUNTS = {"answered", "otherBuild", "manual", "updating", "stable", "pairedMornings", "comparedMornings"}
TIMES = {"right", "wrong", "unsure", "absent"}
COMPARISON = {"paired", "evaluated", "missingScore", "unsure", "better", "tied", "worse"}
ERRORS = {"usualErrorTotal", "similarErrorTotal"}


def require(ok):
    if not ok:
        raise ValueError("Unexpected summary layout or counts")


def unique(items):
    result = dict(items)
    require(len(items) == len(result))
    return result


def counts(row, fields):
    require(all(type(row[k]) is int and 0 <= row[k] <= 90 for k in fields))


def validate(data):
    require(type(data) is dict and set(data) == set(SETTINGS) | COUNTS | set(METRICS) | {"format", "build", "timing"})
    require(data["format"] == "noopU.checkin-summary")
    require(type(data["build"]) is int and 0 < data["build"] <= 2147483647)
    require(all(type(data[k]) is int and data[k] == v for k, v in SETTINGS.items()))
    counts(data, COUNTS)
    require(data["answered"] == sum(data[k] for k in ("otherBuild", "manual", "updating", "stable")))
    require(data["comparedMornings"] <= data["pairedMornings"] <= data["stable"])
    t = data["timing"]
    require(type(t) is dict and set(t) == TIMES)
    counts(t, TIMES)
    require(sum(t.values()) == data["stable"])
    for metric in METRICS:
        r = data[metric]
        require(type(r) is dict and set(r) == COMPARISON | ERRORS)
        counts(r, COMPARISON)
        require(r["unsure"] + r["paired"] + r["missingScore"] == data["stable"])
        require(r["evaluated"] <= r["paired"] <= data["pairedMornings"])
        require(r["better"] + r["tied"] + r["worse"] == r["evaluated"] <= data["comparedMornings"])
        for k in ERRORS:
            value = r[k]
            require(type(value) in (float, int) and 0 <= value <= r["evaluated"] * 4
                    and int(value * 2) == value * 2)
        diff = r["usualErrorTotal"] - r["similarErrorTotal"]
        require(0.5 * r["better"] - 4 * r["worse"] <= diff <= 4 * r["better"] - 0.5 * r["worse"])
    require(data["pairedMornings"] <= sum(data[m]["paired"] for m in METRICS))
    require(data["comparedMornings"] <= sum(data[m]["evaluated"] for m in METRICS))
    return data


def load(path):
    with path.open("rb") as source:
        raw = source.read(16385)
    require(len(raw) <= 16384)
    return validate(json.loads(raw.decode("utf-8"), object_pairs_hook=unique))


def describe(data):
    validate(data)
    lines = [f"Build {data['build']}, last 90 days. Replace any previous report. Do not add totals.",
             f"{data['answered']} complete, {data['otherBuild']} older or unknown, "
             f"{data['manual']} manual, {data['updating']} unsettled, {data['stable']} eligible.",
             f"{data['pairedMornings']} mornings with pairs. {data['comparedMornings']} tested on earlier evidence."]
    t = data["timing"]
    lines.append(f"Sleep times on eligible mornings. {t['right']} right, {t['wrong']} wrong, "
                 f"{t['unsure']} unsure, {t['absent']} absent.")
    for m in METRICS:
        r = data[m]
        n = r["evaluated"]
        line = f"{m.title()} has {r['paired']} pairs, {r['missingScore']} missing scores, {r['unsure']} unsure."
        if n:
            line += (f" Held out {n}. Mean absolute rating error, usual {r['usualErrorTotal']/n:.2f}, "
                     f"similar {r['similarErrorTotal']/n:.2f}. Similar was closer on {r['better']}, "
                     f"tied on {r['tied']}, farther on {r['worse']}.")
        lines.append(line)
    if data["updating"] or any(data[m]["missingScore"] for m in METRICS):
        action = "Check sync completion and same-day score availability first. Do not fill gaps from later history."
    elif t["wrong"]:
        action = "Test the selected sleep window and wake date before considering score weights."
    elif not data["comparedMornings"]:
        action = "No held mornings yet. Each comparison needs seven earlier usable pairs in four weeks."
    else:
        action = "Choose one question for a fresh forward test. Check whether a few days dominate the difference."
    return "\n".join(lines + [action, "This compares self-reports only. Leave health scores unchanged."])


def latest(roots):
    # Only use after a confirmed handoff. Never fall back to an older file when
    # the newest one cannot be read. AirDrop may add a numeric suffix.
    names = re.compile(r"noopU-check-in-summary(?: \d+| \(\d+\)|-\d+)?\.json")
    candidates = []
    for root in roots:
        if root.is_dir():
            for path in root.glob("noopU-check-in-summary*.json"):
                if names.fullmatch(path.name) and not path.is_symlink() and path.is_file():
                    candidates.append((path.stat().st_mtime_ns, path))
    require(candidates)
    timestamp, newest = max(candidates)
    require(sum(t == timestamp for t, _ in candidates) == 1)
    return newest


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    mode = parser.add_mutually_exclusive_group(required=True)
    mode.add_argument("summary", nargs="?", type=Path)
    mode.add_argument("--latest", action="store_true", help="After handoff, check the inbox and Downloads")
    args = parser.parse_args()
    try:
        inbox = Path(__file__).resolve().parents[1] / "private" / "inbox"
        selected = latest((inbox, Path.home() / "Downloads")) if args.latest else args.summary
        print(describe(load(selected)))
    except (OSError, ValueError, RecursionError, OverflowError):
        raise SystemExit("Cannot read a supported check-in summary. No contents were printed.") from None
