"""Independent Rest carry rule, fixed Gregorian keys and verbatim inputs."""
from datetime import date
from itertools import product
from math import inf, nan

anchor = date(2026, 6, 19)
values = (None, -1, 0, 1, 49, 88, 93, 100, 101, nan, inf, -inf)
keys = (None, "2026-06-15", "2026-06-16", "2026-06-17", "2026-06-18",
        "2026-06-19", "2026-06-20", "2026-6-18", "2026-02-29", "n/a")


def valid(value):
    return value is not None and 0 <= value <= 100


def carry(selected, today, key, previous):
    if valid(today):
        return today
    if not selected or not key or not valid(previous):
        return None
    try:
        when = date.fromisoformat(key)
    except ValueError:
        return None
    if when.isoformat() == key and 0 <= (anchor - when).days <= 2:
        return previous
    return None


digest = 0
for count, args in enumerate(product((False, True), values, keys, values), 1):
    result = carry(*args)
    digest = (digest * 31 + (result if result is not None else -1) + 1) % 1_000_000_007
print(count, digest)
