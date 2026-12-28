"""Compare the Mac's private report math with the actual app function over generated records."""
import math
from pathlib import Path
import random
import runpy
import subprocess
import sys

diagnostic = runpy.run_path(str(Path(__file__).resolve().parents[1] / "lab.py"))["diagnostic_rmssd"]
rng = random.Random(127)
cases = [[(i, 800) for i in range(length)] for length in range(31)]
for trial in range(2048):
    count = rng.randint(20, 180)
    t = 0
    values = []
    for i in range(count):
        t += rng.choice([-1, 0, 1, 1, 1, 1, 5, 6, 60])
        rr = rng.choice([299, 300, 640, 800, 960, 961, 1220, 1999, 2000, 2001]) if rng.randrange(3) == 0 \
            else rng.randint(710, 890)
        values.append((t, rr))
    cases.append(values)
raw = "".join(" ".join(f"{t},{v}" for t, v in beats) + "\n" for beats in cases)
actual = subprocess.run([sys.argv[1], "--diagnostics"], input=raw, check=True, text=True, capture_output=True)
usable = 0
for i, (beats, row) in enumerate(zip(cases, actual.stdout.splitlines(), strict=True)):
    count, value = row.split()
    dropped, _, expected = diagnostic(beats)
    survivors = len(beats) - dropped
    if survivors >= 20:
        assert int(count) == survivors, i
    if expected is None:
        assert value == "-", i
    else:
        assert math.isclose(float(value), expected, rel_tol=1e-14), i
        usable += 1
print("Timed HRV diagnostic matched", len(cases), "series including", usable, "numeric results")
