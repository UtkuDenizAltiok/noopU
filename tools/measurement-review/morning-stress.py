"""Independent three-night check for derived or saved Stress. No owner data."""
from math import exp, floor, isfinite
from statistics import fmean, pstdev

r = [None, -1, 0, 42, 51, 56, 70, 91]
h = [None, float("nan"), float("inf"), -1, 0, 35, 59, 81]
s = [None, float("nan"), float("-inf"), -1, 0, 2.25, 3, 5]


def valid(value):
    return value if value is not None and isfinite(value) and value > 0 else None


def presentation(idx, require_spread):
    saved = s[(idx // 64) % 8]
    if saved is None or not 0 <= saved <= 3:
        saved = None
    i = idx // 512
    history = [(52, 64), (valid(r[i]), valid(h[7 - i])),
               (valid(r[idx % 8]), valid(h[(idx // 8) % 8]))]
    while saved is None and history[-1] == (None, None):
        history.pop()
    values = [[row[c] for row in history[:-1] if row[c] is not None] for c in (0, 1)]

    def score(row):
        components = []
        for sign, x, sample in zip((1, -1), row, values):
            if x is None or not sample:
                continue
            spread = pstdev(sample)
            if spread > .0001:
                components.append(sign * (x - fmean(sample)) / spread)
            elif not require_spread:
                components.append(0)
        return 3 / (1 + exp(-sum(components))) if components else None

    scores = [score(row) for row in history]
    if saved is not None:
        scores[-1] = saved
    if scores[-1] is None:
        return (-1, 0, -1, -1, -1)
    return (floor(scores[-1] * 1_000_000 + .5), int(saved is not None), history[-1][0] or -1,
            history[-1][1] or -1, sum(x is not None for x in scores))


def digest(rows):
    n = 14695981039346656037
    for row in rows:
        for field in row:
            for b in field.to_bytes(4, "little", signed=True):
                n = ((n ^ b) * 1099511628211) % 2**64
    return n


old = [presentation(i, False) for i in range(4096)]
new = [presentation(i, True) for i in range(4096)]
print("Previous", digest(old), "Current", digest(new))
assert digest(old) == 2532007731697866904
removed = [a for a,b in zip(old, new) if a[0] >= 0 and b[0] < 0]
assert all(x[0] == 1_500_000 and not x[1] for x in removed)
assert all(a[:4] == b[:4] for a,b in zip(old,new) if b[0] >= 0)
print("Midpoints without a contributing signal", len(removed))
print("Comparable or saved", sum(x[0] >= 0 for x in new), "Saved", sum(x[1] for x in new))
