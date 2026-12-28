"""Supply the public MMASH 1.0.0 sessions to a local, aggregate-only replay.

Rossi et al. (2020), https://doi.org/10.13026/cerq-fc86, Open Database License 1.0.
Keep the source ZIP and its license outside both repositories. Never extract it.
"""
import csv
from hashlib import file_digest
from io import TextIOWrapper
from math import floor, isfinite
from pathlib import Path
import subprocess
import sys
import tempfile
from zipfile import ZipFile


ROOT = Path("../datasets/mmash-1.0.0")
DIGEST = "ef91ee1b36b5849a6366b1918de82686ab278915d33c7f62133f07f741f70726"


def instant(day, clock):
    hour, minute, *seconds = map(int, clock.split(":"))
    second = seconds[0] if seconds else 0
    assert len(seconds) <= 1 and 0 <= hour < 24 and 0 <= minute < 60 and 0 <= second < 60
    return int(day) * 86400 + hour * 3600 + minute * 60 + second


def records(archive, name):
    with TextIOWrapper(archive.open(name), encoding="utf-8-sig", newline="") as stream:
        yield from csv.DictReader(stream)


def prepare(archive, sink):
    sleeps = sorted(name for name in archive.namelist() if name.endswith("/sleep.csv"))
    assert len(sleeps) == 22
    absent = multiple = invalid = unsorted = supplied = 0
    for path in sleeps:
        spans = []
        for row in records(archive, path):
            a = instant(row["Onset Date"], row["Onset Time"])
            b = instant(row["Out Bed Date"], row["Out Bed Time"])
            if a < b:
                spans.append((a, b))
            else:
                invalid += 1
        if not spans:
            absent += 1
            continue
        multiple += len(spans) > 1
        first, last = max(spans, key=lambda span: span[1] - span[0])
        intervals = []
        for row in records(archive, path.removesuffix("sleep.csv") + "RR.csv"):
            t = instant(row["day"], row["time"])
            if first <= t <= last:
                rr = float(row["ibi_s"])
                assert isfinite(rr)
                intervals.append((t - first, floor(rr * 1000 + 0.5)))
        # Retain relative order for every group of equal whole-second timestamps.
        unsorted += any(a[0] > b[0] for a, b in zip(intervals, intervals[1:]))
        intervals.sort(key=lambda item: item[0])
        print(last - first, len(intervals), file=sink)
        for t, rr in intervals:
            print(t, rr, file=sink)
        supplied += 1
    assert supplied + absent == len(sleeps)
    print("Sleep files, no valid interval, multiple choices, invalid spans, reordered series, submitted",
          len(sleeps), absent, multiple, invalid, unsorted, supplied, flush=True)


if __name__ == "__main__":
    if len(sys.argv) != 2:
        raise SystemExit("Supply the compiled mmash replay")
    with (ROOT / "MMASH.zip").open("rb") as source, tempfile.TemporaryFile(mode="w+") as stream:
        if file_digest(source, "sha256").hexdigest() != DIGEST:
            raise SystemExit("Use the unmodified MMASH 1.0.0 ZIP")
        source.seek(0)
        with ZipFile(source) as archive:
            prepare(archive, stream)
        stream.seek(0)
        subprocess.run([sys.argv[1]], stdin=stream, check=True)
