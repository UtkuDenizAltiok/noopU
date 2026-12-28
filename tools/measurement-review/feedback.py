"""Independent rolling comparison on generated answers. No app or owner store is opened."""
import copy
from datetime import datetime, timedelta, timezone
import json
from pathlib import Path
import random
import runpy
from statistics import median
import subprocess
import sys
import tempfile

reader = runpy.run_path(str(Path(__file__).resolve().parents[1] / "review.py"))
TODAY = datetime(2024, 4, 15, 8, tzinfo=timezone.utc)
METRICS = ("charge", "rest", "stress")


def samples(seed):
    rng = random.Random(seed)
    records = {}
    for age in range(-3, 143):
        date = TODAY - timedelta(days=age)
        score = age % 5 if seed == 0 else rng.randint(0, 4)
        scores = [score * 25, 100 - score * 25, 3 - score * 0.75]
        ratings = [score + 1, 5 - score, score + 1]
        build, manual, busy = 450, False, False
        if seed == 1:
            scores = [0, 0, 0]
        if seed == 2:
            scores = [None] * 3
        if seed == 3:
            ratings = [0] * 3
        if seed == 4 and age % 4:
            continue
        if seed == 5 and 0 <= age < 45:
            ratings = [6 - n for n in ratings]
        if seed > 5:
            if rng.randrange(8) == 0:
                continue
            scores = [rng.choice([None, 0, 2, 3, high, high + 1, -1, rng.random() * high,
                                  rng.randint(0, high)]) for high in (100, 100, 3)]
            ratings = [rng.randint(0, 5) for _ in METRICS]
            build = rng.choice([None, 449] + [450] * 12)
            manual = rng.randrange(11) == 0
            busy = rng.randrange(10) == 0
        records[age] = dict(day=date.date().isoformat(), now=int(date.timestamp()), build=build,
                            manual=manual, busy=busy, scores=scores, ratings=ratings,
                            timing=rng.choice(["right", "wrong", "unsure", None]))
    return records


def reference(records):
    # Rebuild each day's evidence by direct calendar lookup. No incremental state or Swift code.
    stable = {i: x for i, x in records.items() if not x["busy"] and not x["manual"] and x["build"] == 450}
    period = [r for age, r in records.items() if 0 <= age < 90]
    current = [r for r in period if r["build"] == 450]
    days = sorted(set(range(90)) & set(stable))
    timing = [stable[i]["timing"] or "absent" for i in days]
    out = dict(format="noopU.checkin-summary", schema=1, build=450, days=90, historyDays=28,
               minimumHistory=7, neighbors=5, answered=len(period), otherBuild=len(period) - len(current),
               manual=sum(r["manual"] for r in current), updating=sum(r["busy"] and not r["manual"] for r in current),
               stable=len(days), timing={k: timing.count(k) for k in ("right", "wrong", "unsure", "absent")})
    tested, paired = set(), set()
    for col, metric in enumerate(METRICS):
        pairs = {}
        for i, r in stable.items():
            value, rating = r["scores"][col], r["ratings"][col]
            if value is not None and 0 <= value <= (3 if col == 2 else 100) and rating:
                pairs[i] = (value, rating)
        eligible = set(days) & set(pairs)
        paired |= eligible
        unsure = sum(not stable[i]["ratings"][col] for i in days)
        errors = []
        for i in eligible:
            history = [pairs[j] for j in range(i + 1, i + 29) if j in pairs]
            if len(history) < 7:
                continue
            tested.add(i)
            score, answer = pairs[i]
            ranked = sorted((abs(value - score), rating) for value, rating in history)
            local = median(rating for d, rating in ranked if d <= ranked[4][0])
            errors.append((abs(median(r for _, r in history) - answer), abs(local - answer)))
        out[metric] = dict(unsure=unsure, missingScore=len(days) - len(eligible) - unsure,
                           paired=len(eligible), evaluated=len(errors), usualErrorTotal=sum(b for b, _ in errors),
                           similarErrorTotal=sum(c for _, c in errors), better=sum(b > c for b, c in errors),
                           tied=sum(b == c for b, c in errors), worse=sum(b < c for b, c in errors))
    out.update(pairedMornings=len(paired), comparedMornings=len(tested))
    return out


def check_rejections(report):
    with tempfile.TemporaryDirectory() as d:
        path = Path(d) / "summary.json"
        raw = json.dumps(report)
        path.write_text(raw)
        assert reader["load"](path) == report
        cases = ['{"build": 99,' + raw[1:], raw + " " * 16385, "[]"]
        for key, value in (("capturedAt", 123), ("build", True), ("stable", -1), ("timing", []),
                           ("reported", "hidden"), ("answered", 91), ("schema", 2)):
            cases.append(json.dumps(dict(report, **{key: value})))
        for key, value in (("better", 999), ("tied", True), ("missingScore", 25), ("usualErrorTotal", 0.1),
                           ("similarErrorTotal", float("nan")), ("raw", [])):
            candidate = copy.deepcopy(report)
            candidate["rest"][key] = value
            cases.append(json.dumps(candidate))
        for raw in cases:
            path.write_text(raw)
            try:
                reader["load"](path)
            except ValueError:
                continue
            raise AssertionError("Invalid input accepted")
        print("Rejected", len(cases), "invalid summaries")
        (path.parent / "noopU-check-in-summary.json").symlink_to(path)
        other = path.parent / "noopU-check-in-summary (2).json"
        other.write_text(json.dumps(report))
        (path.parent / "noopU-check-in-summary-private.json").write_text("decoy")
        assert reader["latest"]([path.parent]) == other
        output = subprocess.run([sys.executable, "-I", str(reader["__file__"]), str(other)],
                                capture_output=True, text=True, check=True)
        assert output.stdout.strip() == reader["describe"](report)
        other.write_text('{"unknown":"private sentinel"}')
        failed = subprocess.run([sys.executable, "-I", str(reader["__file__"]), str(other)],
                                capture_output=True, text=True)
        assert failed.returncode and not failed.stdout and "private sentinel" not in failed.stderr


def main():
    suites = [samples(i) for i in range(128)]
    cases = "".join(json.dumps(list(rows.values())) + "\n" for rows in suites)
    actual = subprocess.run([sys.argv[1]], input=cases, capture_output=True, check=True, text=True)
    total = 0
    for i, (history, raw) in enumerate(zip(suites, actual.stdout.splitlines(), strict=True)):
        expect = reference(history)
        got = reader["validate"](json.loads(raw))
        assert got == expect, (i, got, expect)
        reader["describe"](got)
        total += sum(got[m]["evaluated"] for m in METRICS)
        if i == 0:
            check_rejections(got)
            assert all(got[k]["similarErrorTotal"] == 0 for k in METRICS)
        if i == 1:
            assert all(got[k]["tied"] == 90 for k in METRICS)
        if i in (2, 3):
            assert got["pairedMornings"] == 0
        if i == 5:
            assert got["charge"]["worse"] > 0
    print(len(suites), "synthetic histories,", sum(map(len, suites)), "entries,", total, "held-out ratings matched")


if __name__ == "__main__":
    main()
