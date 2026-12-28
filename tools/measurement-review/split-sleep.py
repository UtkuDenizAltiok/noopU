"""Compare fixed-clock views of synthetic sleep fragments, including named zones.

The production selector takes one offset. Use the actual zone at onset and wake to
characterize sensitivity. These cases imply no wearer itinerary or clinical labels.
"""
from zoneinfo import ZoneInfo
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
    return on_clock(times, local_clock(offset), target)


def on_clock(times, clock, target):
    first, pause, resume, end = times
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


def named_zones(stream):
    scenarios = [
        ("America/New_York", "2025-03-09", None), ("America/New_York", "2025-11-02", None),
        ("Europe/Berlin", "2025-03-30", None), ("Europe/Berlin", "2025-10-26", None),
        ("Australia/Lord_Howe", "2025-04-06", None), ("Australia/Lord_Howe", "2025-10-05", None),
        ("Asia/Tokyo", "2025-01-15", "America/Los_Angeles"),
        ("Pacific/Honolulu", "2025-01-15", "Pacific/Kiritimati"),
        ("Europe/London", "2025-01-15", "America/Denver"),
    ]
    total = 0
    for name, date, other in scenarios:
        source, destination = ZoneInfo(name), ZoneInfo(other or name)
        midnight = int(datetime.fromisoformat(date).replace(tzinfo=source).timestamp())
        compared = date_moves = bridge = eligibility = corrected = wall = 0
        for slot, gap, seconds in itertools.product(range(-6*3600, 18*3600, 900), GAPS, DURATIONS):
            start = midnight + slot
            end = start + gap + seconds
            times = start, start + 5400, start + 5400 + gap, end
            begin = datetime.fromtimestamp(start, source)
            finish = datetime.fromtimestamp(end, destination)
            initial = int(begin.utcoffset().total_seconds() // 60)
            final = int(finish.utcoffset().total_seconds() // 60)
            if final == initial:
                continue
            mid = time_of_day(datetime.fromtimestamp((start + end) // 2, source))
            for target in (None, mid, (mid + 7200) % 86400, (mid + 7201) % 86400):
                before, after = [expected(times, offset, target) for offset in (initial, final)]
                raw = (start - 600, *times[1:])
                unedited = expected(raw, final, target)
                # The Swift harness also replaces the edited start and tests both explicit naps.
                for intervals, offset, outcome in ((times, initial, before), (times, final, after),
                                                   (raw, final, unedited)):
                    print(*intervals, offset * 60, -1 if target is None else target,
                          int(outcome[0]), int(outcome[1]), file=stream)
                compared += 1
                bridge += before[0] != after[0]
                eligibility += before[1] != after[1]
                corrected += unedited[1] != after[1]
                date_moves += datetime.fromtimestamp(end, local_clock(initial)).date() != finish.date()
                if not other:
                    wall += on_clock(times, source, target) != after
        assert compared > 0 and corrected > 0
        if other == "Pacific/Kiritimati":
            assert date_moves == compared and not (bridge or eligibility)
        if not other:
            assert not (bridge or eligibility or date_moves)
        print(name, date, other or "DST", "comparisons", compared, "wake date", date_moves,
              "bridge", bridge, "eligibility", eligibility, "onset edit", corrected,
              "wall vs wake" if not other else "wall n/a", wall if not other else "", flush=True)
        total += compared
    return total


if __name__ == "__main__":
    if len(sys.argv) != 2:
        raise SystemExit("Supply the split-sleep executable")
    with tempfile.TemporaryFile(mode="w+") as data:
        counts = [cases(a, b, data) for a, b in PAIRS]
        totals = tuple(map(sum, zip(*counts, strict=True)))
        print("Paired inputs, eligibility, bridge and initially aligned changes", totals, flush=True)
        print("Named-clock pairs", named_zones(data), flush=True)
        data.seek(0)
        subprocess.run([sys.argv[1]], stdin=data, check=True)
