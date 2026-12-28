"""Integer and Python calendar reference for WeekReadingTests on both platforms."""
from datetime import date, timedelta

def compare():
    state = 13
    digest = 0
    comparisons = 0
    def feed(value):
        nonlocal digest
        digest = (digest * 31 + value) % (1 << 64)

    for example in range(2000):
        end = date(2026, 6, 14) - timedelta(weeks=example % 160)
        start = end - timedelta(days=6)
        through = start + timedelta(days=example % 10)
        short = example % 2 == 0
        sample = []
        used = set()
        for metric in range(5):
            by_day = {}
            for offset in range(-35, 7):
                state = (1664525 * state + 1013904223) % (1 << 32)
                if state % 7 < example % 5:
                    continue
                key = start + timedelta(days=offset)
                # Hundredths of a point. Include zeros and exact display ties.
                value = 0 if state % 17 == 0 else state % 10001
                if metric > 2:
                    value += 100
                if key <= through:
                    by_day[key] = value
                    if offset >= 0:
                        used.add(key)
            sample.append(by_day)
        above = below = within = 0
        for day in set(sample[0]) & set(sample[1]):
            if not start <= day < through:
                continue
            charge = sample[0][day]
            effort = sample[1][day]
            low, high = (14, 18) if charge >= 6700 else ((10, 14) if charge >= 3400 else (4, 10))
            if short:
                printed = (21*effort + 500)//1000
                low, high = 10*low, 10*high
            else:
                printed = (effort + 50)//100
                low, high = (100*low + 10)//21, (100*high + 10)//21
            if printed > high:
                above += 1
            elif printed < low:
                below += 1
            else:
                within += 1
        comparisons += above + below + within
        for n in (len(used), above, below, within):
            feed(n)
        for row in sample:
            for low, high in [(0, 6), (-7, -1), (-35, -8)]:
                values = [value for key, value in row.items() if low <= (key-start).days <= high]
                feed(len(values) if low > -35 else int(bool(values)))
                # Round the mean to the nearest hundredth, ties up.
                feed((sum(values)*2+len(values))//(2*len(values)) if values else 0)
    return comparisons, hex(digest)


if __name__ == "__main__":
    print(compare())
