"""Reproduce the public timing study from app/ after building the synthetic night lab."""
from collections import Counter
import csv
import hashlib
from math import isclose, sqrt
from pathlib import Path
import subprocess
import sys
import tempfile

HERE = Path(__file__).resolve().parent
SETS = {"nsr2db": 7347, "nsrdb": 2615, "mitdb": 28}


def aggregate(rows):
    # Missing readings remain in the denominators of attempted comparisons.
    totals = {}
    seen = set()
    for row in rows:
        cohort = row["set"]
        seconds, n, shift = [int(row[k]) for k in ("seconds", "moved", "ms")]
        trial = seconds, n, shift
        assert (cohort, trial) not in seen
        seen.add((cohort, trial))
        assert seconds in (60, 300) and n in ((0, 1) if seconds == 60 else (0, 1, 5))
        assert shift in ((0,) if n == 0 else (40, 80, 120, 200))
        values = Counter({name: int(row[name]) for name in (
            "pairs", "absent", "positive", "doubled", "large", "all_kept_large", "dominant_large", "dominant")})
        ratio = {0: 300 // seconds, 1: 10, 5: 2}[n]
        assert values["pairs"] + values["absent"] == SETS[cohort] * ratio
        assert 0 <= values["large"] <= values["doubled"] <= values["positive"] <= values["pairs"]
        assert 0 <= values["all_kept_large"] <= values["large"]
        assert 0 <= values["dominant_large"] <= min(values["large"], values["dominant"])
        totals.setdefault(trial, Counter()).update(values)
    assert len(seen) == len(SETS) * 14
    print("seconds moved shift pairs absent doubled large all_kept_large dominant_large dominant")
    for trial, values in sorted(totals.items()):
        print(*trial, *(values[name] for name in (
            "pairs", "absent", "doubled", "large", "all_kept_large", "dominant_large", "dominant")))
    return totals


def control():
    # 75 bpm, with a single shared beat timestamp moved by 120 ms.
    for beats in (75, 375):
        endpoints = [800 * i + (120 if i == 31 else 0) for i in range(beats + 1)]
        rr = [b - a for a, b in zip(endpoints, endpoints[1:])]
        assert len(rr) == beats and sum(rr) == 800 * beats
        measured = sqrt(sum((a - b)**2 for a, b in zip(rr, rr[1:])) / (beats - 1))
        assert isclose(measured, sqrt(6 * 120**2 / (beats - 1)))
        print("Control", beats, "intervals", round(measured, 5), "ms")


def main():
    control()
    with tempfile.TemporaryDirectory() as temp:
        result = Path(temp) / "summary.tsv"
        shift = Path(temp) / "shift"
        mmash = Path(temp) / "session"
        subprocess.run(["bash", HERE / "compile.sh", "beat-shift", shift,
                        HERE.parent / "ecg-annotations/Annotations.swift"], check=True)
        with result.open("wb") as stream:
            subprocess.run([shift], stdout=stream, check=True)
        print("Full aggregate TSV digest", hashlib.sha256(result.read_bytes()).hexdigest())
        with result.open(encoding="utf-8", newline="") as stream:
            aggregate(csv.DictReader(stream, delimiter="\t"))
        sys.stdout.flush()
        subprocess.run(["bash", HERE / "compile.sh", "mmash", mmash], check=True)
        subprocess.run([sys.executable, "-I", HERE / "mmash.py", mmash], check=True)


if __name__ == "__main__":
    main()
