"""An independent calendar check of the displayed duration bars. Run from app/."""
from datetime import date

state = 42
fingerprint = 0


def draw():
    global state
    state = (state * 1_664_525 + 1_013_904_223) % (2 ** 32)
    return state >> 8


def feed(n):
    global fingerprint
    fingerprint = (fingerprint * 31 + n) % (2 ** 64)


keys = [f'2024-{n // 31 + 1:02}-{n % 31 + 1:02}' for n in range(93)] + ["2024-1-2", "2024-00-08", "n/a"]
total = 0
for iteration in range(4096):
    through = date(2024, 3, iteration % 28 + 1)
    valid = {}
    # Sorting by date before reduction doesn't affect the order of corrections to a day.
    for _ in range(iteration % 136):
        key = keys[draw() % len(keys)]
        minutes = draw() % 900
        if minutes % 10 < 4:
            continue
        try:
            day = date.fromisoformat(key)
        except ValueError:
            continue
        if day <= through:
            valid[day] = minutes
    dates = sorted(valid)[-30:]
    feed(len(dates))
    total += len(dates)
    for day in dates:
        for number in day.isoformat().encode("ascii"):
            feed(number)
        feed(valid[day])
        feed((valid[day] + 3) // 6)
print(total, format(fingerprint, "x"))
