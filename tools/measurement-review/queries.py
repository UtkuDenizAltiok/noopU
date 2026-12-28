"""Exercise the exact reads with independent expected values. All databases are in memory."""
from pathlib import Path
from random import Random
import re
import sqlite3

swift = Path("Packages/WhoopStore/Sources/WhoopStore/Reads.swift").read_text()
kotlin = Path("android/app/src/main/java/com/noop/data/WhoopDao.kt").read_text()


def clause(name):
    camel = name.split("_")
    swift_key = camel[0].lower() + "".join(w.title() for w in camel[1:]) + "SQL"
    a, = re.findall(r'static let ' + swift_key + r' = "([^"]+)"', swift)
    b, = re.findall(r'const val ' + name + r'_SQL = "([^"]+)"', kotlin)
    assert a == b
    return a


def run():
    heart = "".join(clause(label) for label in (
        "STRESS_HR_COUNT", "STRESS_HR_LAST", "OPTICAL_HR_COUNT", "OPTICAL_HR_LAST"))
    stress = heart + " || ':' || " + "".join(clause(label) for label in (
        "STRESS_RR_COUNT", "STRESS_RR_LAST", "STRESS_MOTION_COUNT", "STRESS_MOTION_LAST"))
    coverage = swift.split("public func stepTimestampCoverage", 1)[1].split('"""')[1]
    for method, statement in [("hrSeriesFingerprint", heart), ("stressSourceFingerprint", stress)]:
        declaration = kotlin.split("suspend fun " + method + "(")[0].rsplit("@Query(", 1)[1].rsplit(")", 1)[0]
        parts = [p.strip() for p in declaration.split("+")]
        query = "".join(clause(p[:-4]) if p.endswith("_SQL") else p.strip('"') for p in parts)
        assert statement == query
    db = sqlite3.connect(":memory:")
    rng = Random(1313)
    channels = ("hrSample", "ppgHrSample", "rrInterval", "gravitySample", "stepSample")
    owners = ["alpha", "beta", "gamma", "missing"]
    all_rows = {}
    for table in channels:
        db.execute(f"CREATE TABLE {table}(deviceId TEXT, ts INTEGER, value INTEGER)")
        db.execute(f"CREATE INDEX {table}Range ON {table}(deviceId,ts)")
        for owner in owners:
            n = 0 if owner == "missing" else 680
            times = [rng.randrange(-4, 2000) for _ in range(n)]
            if table != "rrInterval":
                times = sorted(set(times))
            all_rows[table, owner] = times
            db.executemany(f"INSERT INTO {table} VALUES(?,?,1)", [(owner, t) for t in times])
    for iteration in range(4096):
        owner = owners[iteration % len(owners)]
        lo = rng.randrange(-8, 2099)
        hi = lo + rng.choice([-1, 0, 1, 60, 1800])
        values = []
        for table in channels[:-1]:
            rows = [v for v in all_rows[table, owner] if lo <= v <= hi]
            values.extend((str(len(rows)), str(max(rows, default=0))))
        params = {"deviceId": owner, "from": lo, "to": hi}
        assert db.execute(heart, params).fetchone()[0] == ":".join(values[:4])
        assert db.execute(stress, params).fetchone()[0] == ":".join(values)
        ticks = [v for v in all_rows["stepSample", owner] if lo <= v < hi]
        bounds = {"id": owner, "lo": lo, "hi": hi}
        assert db.execute(coverage, bounds).fetchone() == (min(ticks, default=None), max(ticks, default=None))
    for label, sql, args, seeks in (("heart", heart, params, 4), ("stress", stress, params, 8),
                                    ("steps", coverage, bounds, 2)):
        plan = [r[3] for r in db.execute("EXPLAIN QUERY PLAN " + sql, args)]
        assert sum("SEARCH " in row for row in plan) == seeks, plan
        assert not any("TEMP B-TREE" in row or any(f"SCAN {table}" in row for table in channels)
                       for row in plan), plan
        print(label, "4096 exact results,", seeks, "indexed ranges")
    db.close()


if __name__ == "__main__":
    run()
