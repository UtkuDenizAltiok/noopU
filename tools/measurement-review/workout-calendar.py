"""Workout date boundaries with Python zoneinfo. Run from app/."""
from datetime import date, datetime, timedelta, time
from zoneinfo import ZoneInfo

digest, count = 0, 0
for name in ("UTC", "America/New_York", "Europe/Berlin", "America/Santiago",
             "Australia/Lord_Howe", "Pacific/Kiritimati", "Asia/Kathmandu", "Europe/Istanbul"):
    zone = ZoneInfo(name)
    for i in range(731):
        today = date(2024, 1, 1) + timedelta(days=i)
        for span in [7, 30, 90, 180, 365]:
            lower = today - timedelta(days=span - 1)
            upper = today + timedelta(days=1)
            for day in [lower, upper]:
                ts = int(datetime.combine(day, time.min, tzinfo=zone).timestamp())
                digest = (digest * 31 + ts) % 2**64
            count += 1
print(count, format(digest, "x"))
