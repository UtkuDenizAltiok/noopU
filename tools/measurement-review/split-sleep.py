"""Compare fixed-clock views of the same synthetic fragments. No device or local history.

A fixed offset represents what the step-day selector receives for a single evaluation.
The second evaluation changes that input. This does not infer an itinerary or a sleep
label, or model a zone transition occurring within an individual fragment.
"""
from datetime import datetime, timedelta, timezone
import itertools
import subprocess
import sys
import tempfile

# UTC offsets in minutes. Include ordinary clock changes, half-hour changes,
# travel in both directions and a pair separated by a full calendar day.
PAIRS = ((-300, -240), (-240, -300), (630, 660), (660, 630),
         (0, 345), (345, 0), (-600, 840), (840, -600))
GAPS = (3599, 3600, 5399, 5400)
DURATIONS = (10799, 10800, 14400)


def local_clock(minutes):
    return timezone(timedelta(minutes=minutes))


def time_of_day(instant):
    return (instant.hour * 60 + instant.minute) * 60 + instant.second


def overnight(instant):
    return instant.hour >= 20 or instant.hour < 11


def expected(times, offset, target):
    first, pause, resume, end = times
    clock = local_clock(offset)
    tail = datetime.fromtimestamp(resume, clock)
    gap = resume - pause
    joined = gap < 3600 or (gap < 5400 and overnight(tail))
    # The wake gap cannot help clear the three-hour minimum.
    asleep = (pause - first) + (end - resume)
    if not joined or asleep < 10800:
        return joined, False
    start = datetime.fromtimestamp(first, clock)
    wake = datetime.fromtimestamp(end, clock)
    if overnight(start) or wake.date() > start.date():
        return joined, True
    if target is None:
        return joined, False
    middle = datetime.fromtimestamp((first + end) // 2, clock)
    distance = abs(time_of_day(middle) - target)
    return joined, min(distance, 86400 - distance) <= 7200


def cases(source, destination, stream):
    start = int(datetime(2025, 1, 1, tzinfo=local_clock(source)).timestamp())
    count = changed = joins = aligned = 0
    for slot, gap, seconds in itertools.product(range(0, 86400, 900), GAPS, DURATIONS):
        first = start + slot
        pause = first + 5400
        resume = pause + gap
        end = first + gap + seconds
        times = first, pause, resume, end
        mid = time_of_day(datetime.fromtimestamp((first + end) // 2, local_clock(source)))
        for target in (None, mid, (mid + 7200) % 86400, (mid + 7201) % 86400):
            outcomes = [expected(times, offset, target) for offset in (source, destination)]
            before, after = outcomes
            for offset, (bridge, opens) in zip((source, destination), outcomes, strict=True):
                print(*times, offset * 60, -1 if target is None else target, int(bridge), int(opens), file=stream)
            count += 1
            joins += before[0] != after[0]
            changed += before[1] != after[1]
            aligned += target == mid and before[1] != after[1]
    if abs(source - destination) == 1440:
        assert not (joins or changed or aligned)
    print(f"{source:+} to {destination:+} minutes, {count} pairs, {joins} bridge changes, "
          f"{changed} eligibility changes, {aligned} with an initially exact midpoint", flush=True)
    return count, changed, joins, aligned


if __name__ == "__main__":
    if len(sys.argv) != 2:
        raise SystemExit("Supply the split-sleep executable")
    with tempfile.TemporaryFile(mode="w+") as data:
        counts = [cases(a, b, data) for a, b in PAIRS]
        totals = tuple(map(sum, zip(*counts, strict=True)))
        print("Paired inputs, eligibility, bridge and initially aligned changes", totals, flush=True)
        data.seek(0)
        subprocess.run([sys.argv[1]], stdin=data, check=True)
