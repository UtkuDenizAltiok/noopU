"""Independent UTC instants and civil-date reference using Python's IANA database.
Compare the full widget fixture and isolate the distinct 04:00 local display contract.
No stored record or assertion was used to derive the civil reference.
"""
from datetime import UTC, date, datetime, timedelta
from zoneinfo import ZoneInfo

ZONES = ("UTC", "America/New_York", "America/Los_Angeles", "Europe/Berlin", "Asia/Kathmandu")
EPOCH = date(1970, 1, 1)
MASK = 2**64-1


def display_day(now, elapsed):
    if elapsed:
        return datetime.fromtimestamp(now.timestamp() - 14400, now.tzinfo).date()
    return now.date() - timedelta(days=int(now.hour < 4))


def widget_trace(elapsed):
    digest, n = 14695981039346656037, 0
    for name in ZONES:
        for start in (1767225600, 1772928000, 1774742400, 1792886400, 1793491200, 1798675200):
            for shift in (-1, 0, 3599, 7200, 10800, 14399, 14400, 17999, 18000, 28800, 32400, 43200):
                now = datetime.fromtimestamp(start+shift, ZoneInfo(name))
                local = now.date()
                logical = display_day(now, elapsed)
                for delta in (-2, -1, 0, 1):
                    keep = local + timedelta(days=delta) in (local, logical)
                    for age in (-1, 0, 120, 121, 900, 901, 10801):
                        bits = (local-EPOCH).days*8 + keep*4 + (0 <= age <= 900)*2 + (120 < age <= 900)
                        digest = ((digest ^ bits) * 1099511628211) & MASK
                        n += 1
    return n, digest


def sweep():
    # At every 15th minute through a common year and a leap year.
    start = int(datetime(2024, 1, 1, tzinfo=UTC).timestamp())
    end = int(datetime(2026, 1, 1, tzinfo=UTC).timestamp())
    total = changes = 0
    digest = 0
    for name in (*ZONES, "Australia/Lord_Howe", "America/Santiago", "Pacific/Auckland"):
        zone = ZoneInfo(name)
        mismatch = 0
        for ts in range(start, end, 900):
            now = datetime.fromtimestamp(ts, zone)
            day = display_day(now, False)
            digest = (digest*31 + (day-EPOCH).days) & MASK
            mismatch += day != display_day(now, True)
            total += 1
        changes += mismatch
        print(name, mismatch)
    return total, changes, hex(digest)


if __name__ == "__main__":
    print("elapsed", widget_trace(True))
    print("civil", widget_trace(False))
    print("sweep", sweep())
