"""Independent Gregorian date control for both VitalCarryStaleness suites."""
from datetime import date
dates = []
through = date(2100, 3, 1)
index = 0
for year in (1900, 1999, 2000, 2024, 2025, 2026, 2099, 2100, 2400):
    for month in range(14):
        for day in range(33):
            index += 1
            try:
                if date(year, month, day) <= through:
                    dates.append(index)
            except ValueError:
                pass
print(index, len(dates), sum(position**2 for position in dates))
