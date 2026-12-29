"""Small synthetic checks for the private report, without reading any personal records."""
import contextlib
import io
import json
from pathlib import Path
import sqlite3
import sys
import tempfile
import zipfile
import runpy
import unittest

lab = runpy.run_path(str(Path(__file__).with_name("lab.py")))


class FeedbackTests(unittest.TestCase):
    def test_heart_coverage_agrees_with_independent_set_calculation(self):
        import random
        rng = random.Random(1929)
        db = sqlite3.connect(":memory:")
        self.addCleanup(db.close)
        db.executescript("CREATE TABLE hrSample(deviceId, ts); CREATE TABLE ppgHrSample(deviceId, ts);")
        start = 1769817597
        for duration in (1, 59, 60, 61, 119, 120, 121, 3600, 27410):
            for _ in range(12):
                inputs = {}
                for name in ("hrSample", "ppgHrSample"):
                    db.execute(f"DELETE FROM {name}")
                    times = [rng.randint(-100, duration + 99) for i in range(rng.randrange(0, 400))]
                    times += [duration, duration, -1]
                    db.executemany(f"INSERT INTO {name} VALUES ('A',?)", ((start + t,) for t in times))
                    db.execute(f"INSERT INTO {name} VALUES ('B', ?)", (start,))
                    inputs[name] = {t for t in times if 0 <= t < duration}
                for use_optical in (True, False):
                    combined = inputs["hrSample"] | (inputs["ppgHrSample"] if use_optical else set())
                    expected = sorted({0, duration, *combined})
                    minutes = {v // 60 for v in combined}
                    measured = {v // 60 for v in inputs["hrSample"]}
                    self.assertEqual(lab["heart_coverage"](db, "A", start, start + duration, use_optical), dict(
                        heartMinutes=len(minutes), measuredHeartMinutes=len(measured),
                        fallbackOnlyMinutes=len(minutes - measured), measuredHeartSeconds=len(inputs["hrSample"]),
                        fallbackHeartSeconds=len(combined - inputs["hrSample"]),
                        maxHeartGapSec=max(b - a for a, b in zip(expected, expected[1:])),
                    ))

    def test_synthetic_export_separates_answers_and_revision_times(self):
        with tempfile.TemporaryDirectory() as root:
            root = Path(root)
            db = sqlite3.connect(root / "test.sqlite")
            db.executescript("""
                CREATE TABLE journal(day, question, numericValue, notes, deviceId, answeredYes);
                CREATE TABLE dailyMetric(day, recovery, strain);
                INSERT INTO dailyMetric VALUES ('a', 70, 2);
                CREATE TABLE metricSeries(key, day, value);
                INSERT INTO metricSeries VALUES ('sleep_performance', 'a', 65);
            """)
            run = runpy.run_path(str(Path(__file__).with_name("lab.py")))
            for day in ("a", "b", "c", "d"):
                snapshot = {"charge": 60, "rest": 65, "stress": 0.5, "manual": day == "b",
                            "updating": day == "c", "timing": "unsure"}
                for i, key in enumerate(run["CHECKIN"]):
                    note = "NOOP check-in v1 " + json.dumps(snapshot) if i == 0 else None
                    db.execute("INSERT INTO journal VALUES (?, ?, ?, ?, 'noop-journal', 1)",
                               (day, key, None if day == "d" else 3, note))
                    db.execute("INSERT INTO journal VALUES (?, ?, 1, ?, 'import', 1)",
                               (day, key, "NOOP check-in v1 {}"))
                    for extra, answer, active in (("x", 6, 1), ("y", 1, 0)):
                        db.execute("INSERT INTO journal VALUES (?, ?, ?, NULL, 'noop-journal', ?)",
                                   (extra, key, answer, active))
            db.commit()
            db.close()
            with zipfile.ZipFile(root / "backup.zip", "w") as z:
                z.write(root / "test.sqlite", "noop-backup.sqlite")
                z.writestr("settings.json", json.dumps({"profile.heightCm": 165}))
            with zipfile.ZipFile(root / "sample.zip", "w") as z:
                z.write(root / "backup.zip", "noop-backup.noopbak")
                z.writestr("lab.json", json.dumps({"profile": {"heightCm": 166},
                                                  "napFeedback": [{"answer": "unsure"}],
                                                  "stressDaily": [{"day": "a", "value": 2.0}]}))
            run["main"].__globals__["PRIVATE"] = root
            self.addCleanup(setattr, sys, "argv", sys.argv)
            sys.argv = ["lab.py", str(root / "sample.zip")]
            out = io.StringIO()
            with contextlib.redirect_stdout(out):
                run["main"]()
            result = out.getvalue()
            for expected in ["Saved profile differs", "timing unsure 4", "(0, 0, 1)",
                             "n 1, median absolute difference 10.000", "n 1, median absolute difference 1.500"]:
                self.assertIn(expected, result)
            self.assertEqual(result.count("n 1, agreement n/a"), 3)
            self.assertEqual(result.count("(1-5): 3 days"), 3)
            self.assertNotIn("166", result.split("== lab.json")[-1])

    def test_conflicting_days_cannot_depend_on_scan_order(self):
        for scores in ([10, 10, 90], [90, 10, 10], [10, 90, 10]):
            kept, blocked = {}, set()
            for value in scores:
                lab["remember"](kept, blocked, "day", "charge", value)
                lab["remember"](kept, blocked, "day", "rest", 0)
            self.assertEqual(kept["day"], {"rest": 0})
            self.assertEqual(blocked, {("day", "charge")})

    def test_isolated_unpack_and_no_outer_backup_injection(self):
        with tempfile.TemporaryDirectory() as root:
            root = Path(root)
            run = runpy.run_path(str(Path(__file__).with_name("lab.py")))
            run["unpack"].__globals__["PRIVATE"] = root
            src = root / "report.zip"
            with zipfile.ZipFile(src, "w") as archive:
                archive.writestr("lab.json", "{}")
            a = run["unpack"](src)
            self.assertEqual(a.stat().st_mode & 0o777, 0o700)
            with zipfile.ZipFile(src, "w") as archive:
                archive.writestr("notes.txt", "demo")
            b = run["unpack"](src)
            self.assertNotEqual(a, b)
            self.assertFalse((b / "lab.json").exists())
            for name in ("backup/old.sqlite", "Backup/stale.sqlite", "../outside", "/absolute"):
                with zipfile.ZipFile(src, "w") as archive:
                    archive.writestr(name, "demo")
                with self.assertRaises(SystemExit):
                    run["unpack"](src)
            with zipfile.ZipFile(src, "w") as archive:
                archive.writestr("Lab.json", "old")
                archive.writestr("lab.json", "new")
            with self.assertRaises(SystemExit):
                run["unpack"](src)

    def test_rejections_delivery_gaps_and_ranges(self):
        check = lab["diagnostic_rmssd"]
        first = [(i, 900) for i in range(10)]
        last = [(i, 1000) for i in range(10, 20)]
        self.assertEqual(check(first + [(10, 90)] + last), (1, 18, 0))
        self.assertEqual(check(first + [(10, 1600)] + last), (1, 18, 0))
        self.assertEqual(check(first + [(i+5, v) for i, v in last]), (0, 18, 0))
        self.assertGreater(check(first + [(i+4, v) for i, v in last])[2], 0)
        self.assertIsNone(check(first + last[:-1])[2])
        self.assertEqual(check([(i*6, 800) for i in range(30)]), (0, 0, None))
        records = {str(i): dict(updating=False, manual=False, charge=v, stress=v)
                   for i, v in enumerate([0, 3, 100, -1, 101, float("nan"), True, 2**4096])}
        self.assertEqual(lab["available_scores"](records, "charge"), {"0": 0, "1": 3, "2": 100})
        self.assertEqual(lab["available_scores"](records, "stress"), {"0": 0, "1": 3})

    def test_only_same_day_available_numeric_pairs(self):
        rows = [("a", "NOOP check-in v1 {\"stress\":2.1,\"manual\":false,\"updating\":false}"),
                ("b", "NOOP check-in v1 {\"stress\":0.1,\"manual\":true,\"updating\":false}"),
                ("c", "NOOP check-in v1 {\"stress\":1.5,\"manual\":false,\"updating\":true}"),
                ("d", "NOOP check-in v1 {bad"), ("e", None),
                ("f", "NOOP check-in v1 {\"manual\":false,\"updating\":false}")]
        snapshots = lab["snapshots"](rows)
        self.assertEqual(len(snapshots), 4)
        scores = lab["available_scores"](snapshots, "stress")
        self.assertEqual(scores, {"a": 2.1})
        self.assertEqual(lab["available_scores"](snapshots, "charge"), {})

    def test_calibration_rank_matches_phone_and_flags_a_mismatch(self):
        windows = [[900*i, 500, v] for i, v in enumerate([500, 500, 510, 520, 530, 540, 550, 690])]
        windows.extend([[10, 490, 900], [11, 900, 90]])
        self.assertIn("1.06", lab["calibration_summary"]({"windows": windows, "ticksPerStepInUse": 1.0}))
        self.assertIn("8 eligible", lab["calibration_summary"]({"windows": windows}))
        self.assertIn("0 eligible", lab["calibration_summary"]({}))

    def test_last_success_may_precede_the_stored_windows(self):
        windows = [[i * 900, 800, 1000] for i in range(8)]
        result = dict(windows=8, phoneSteps=6400, ticksPerStep=1.25, at=8100)
        def summary(current=windows, **changes):
            return lab["calibration_summary"](dict(windows=current, result=result | changes,
                                                   ticksPerStepInUse=1.0))
        self.assertIn("consistent with last success", summary())
        self.assertIn("check the last completed", summary())
        self.assertIn("fewer than 8", summary(windows[:-1]))
        self.assertIn("cannot explain last success", summary(windows[:-1]))
        for changes in (dict(phoneSteps=6000), dict(windows=9), dict(at=7100), dict(ticksPerStep=1.2)):
            self.assertIn("cannot explain last success", summary(**changes))
        self.assertIn("cannot explain last success", summary([[t+86400, p, k] for t, p, k in windows]))
        self.assertIn("no successful fit recorded", lab["calibration_summary"]({"windows": windows}))

    def test_quarter_evidence_limits_and_malformed_exports(self):
        result = dict(windows=302, phoneSteps=302*800, ticksPerStep=1.25, at=302*900)
        windows = [[i * 900, 800, 1000] for i in range(2, 302)]
        summary = lab["calibration_summary"]
        self.assertIn("possibly truncated", summary(dict(windows=windows, result=result)))
        self.assertNotIn("cannot explain", summary(dict(windows=windows, result=result)))
        self.assertIn("overlap", summary(dict(windows=windows[:8] + [windows[0]])))
        self.assertIn("overlap", summary(dict(windows=windows[:8] + [[2*900+1, 900, 1000]])))
        for bad in [None, "bad", [[1, 2]], [[True, 800, 1000]], [[0, 800, float("inf")]]]:
            self.assertIn("malformed", summary(dict(windows=bad, result=None)))
        self.assertIn("incomplete", summary(dict(windows=windows[:8], result=dict(ticksPerStep=1.25))))

    def test_calibration_disagreement_and_ratio_bounds(self):
        summary = lab["calibration_summary"]
        def explain(ticks):
            return summary(dict(windows=[[i * 900, 500, t] for i, t in enumerate(ticks)]))
        self.assertIn("too variable", explain([300]*4 + [1400]*4))
        for t in (249, 1501):
            self.assertIn("outside range", explain([t]*8))
        for t in (250, 1500):
            self.assertIn("passes fit checks", explain([t]*8))
        self.assertIn("passes fit checks", explain([250]*4 + [500]*4))

    def test_nap_answers_do_not_turn_uncertainty_into_a_negative(self):
        entries = [{"answer": x} for x in ("yes", "no", "unsure", "unsure")]
        self.assertEqual(lab["nap_counts"](entries), (1, 1, 2))

    def test_read_only_settings_check_and_latest_timing(self):
        saved = {"profile.heightCm": 185, "profile.weightKg": 70}
        self.assertEqual(lab["profile_differences"]({"heightCm": 185, "weightKg": 68, "age": 31}, saved),
                         ["weightKg"])
        latest = {"b": {"timing": "unsure"}, "c": {}, "d": {"timing": "wrong"}}
        self.assertEqual(lab["timing_answers"]({"a": 1, "b": 0, "c": 1}, latest), {"a": 1, "d": 0})

    def test_repeated_trends_and_ties(self):
        self.assertIsNone(lab["spearman"]([3, 3, 3], [1, 2, 3]))
        self.assertAlmostEqual(lab["spearman"]([3, 3, 2], [2, 2, 3]), -1)


if __name__ == "__main__":
    unittest.main()
