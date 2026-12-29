"""Exercise the handoff without a project checkout in the input folder. Generated data only."""
import contextlib
import hashlib
import io
import json
from pathlib import Path
import random
import runpy
import shutil
import subprocess
import sys
import tempfile
import unittest

HERE = Path(__file__).resolve().parent


def receive_simulation(archive):
    """Feed only an independent reader and one small simulated export to a fresh interpreter."""
    reader = (HERE / "measurement-review/read-simulation.py").read_bytes()
    original = hashlib.sha256(archive.read_bytes()).digest()
    with tempfile.TemporaryDirectory() as tmp:
        incoming = Path(tmp) / "incoming.zip"
        shutil.copyfile(archive, incoming)
        result = subprocess.run([sys.executable, "-I", "-S", "-B", "-"], input=reader, cwd=tmp,
                                env={}, capture_output=True, timeout=30)
        if result.returncode:
            raise ValueError("Independent simulation reader rejected this handoff")
        assert hashlib.sha256(incoming.read_bytes()).digest() == original
        return json.loads(result.stdout)


class Handoff(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        self.tools = runpy.run_path(str(HERE / "test_full_review.py"))
        self.analyze = self.tools["lab"]["review"]
        self.analyze.__globals__["PRIVATE"] = self.root / "private"

    def review(self, archive, previous=None):
        with contextlib.redirect_stdout(io.StringIO()):
            page = self.analyze(archive, 90, True, previous=previous)
        machine = page.with_suffix(".json")
        return machine, json.loads(machine.read_bytes()), json.loads(page.with_name("evidence.json").read_bytes())

    def test_two_independent_readers_and_future_period(self):
        # Choose inputs in the parent. Never put the answer key or baseline in the input directory.
        rng = random.Random(454)
        before = rng.randrange(300, 850)
        after = rng.randrange(300, 850)
        crossing = before + after
        anchor = 1769817600
        def insert(db, data):
            for shift, channel in ((-before, 5), (after, 5), (-1, 7), (2, 7)):
                db.execute("INSERT INTO rrInterval VALUES (?, 'extra', 820, ?, 0, 0, 0)", (anchor + shift, channel))
            for shift, source in ((-before, "extra"), (after, "extra"), (0, "secondary")):
                db.execute("INSERT INTO hrSample VALUES (?, ?, 60)", (anchor + shift, source))
            data["dailyReview"][10]["steps"] += 1
        initial = self.tools["mapped_fixture"](self.root, days_ago=7)
        previous, _, _ = self.review(self.tools["pack"](self.root, initial))
        files = self.tools["mapped_fixture"](self.root, change=insert)
        phone = json.loads(files["device.json"])
        phone["metricKit"]["windows"] = [
            dict(startUnix=100, endUnix=160, mixedVersions=True),
            dict(startUnix=140, endUnix=170),
            dict(startUnix=170, endUnix=180),
        ]
        files["device.json"] = self.tools["raw"](phone)
        current = self.tools["pack"](self.root, files)
        cold = receive_simulation(current)
        _, report, ev = self.review(current, previous)
        self.assertTrue(cold["simulator"] and cold["demo"] and report["checks"]["mapVerified"])
        self.assertEqual((cold["nights"], cold["days"], cold["workouts"]), (5, 32, 8))
        self.assertEqual((cold["snapshots"], cold["pending"], cold["chargeDifferences"]), (32, 1, 8))
        self.assertEqual(len(report["diary"]["rows"]), cold["snapshots"])
        self.assertEqual(report["diary"]["flags"]["syncPending"], cold["pending"])
        self.assertEqual(cold["sensorRows"], {"hrSample": 5 * 420 - 24 + 3, "rrInterval": 5 * 604 + 4})
        for name, count in cold["sensorRows"].items():
            self.assertEqual(ev["signalsChecked"][name], count)
            self.assertIn(crossing, cold["midnightGaps"][name])
        self.assertEqual(cold["suspect"], 5)
        self.assertIn(3, cold["midnightGaps"]["rrInterval"])
        rr = ev["utcSignals"]["rrInterval"].values()
        self.assertEqual(sum(ch["suspect"] for r in rr for ch in r["channels"].values()), cold["suspect"])
        gap = next(r for r in rr if r["channels"]["5"]["rows"] == 2)
        self.assertEqual((gap["channels"]["5"]["maxGapSeconds"], gap["channels"]["7"]["maxGapSeconds"]),
                         (crossing, 3))
        self.assertIn(crossing, [d["boundaryGapSeconds"] for stream in ev["utcSignals"]["hrSample"].values()
                                 for d in stream["days"].values()])
        self.assertEqual(cold["phoneStart"], 0)
        self.assertIsNone(cold["phoneEnd"])
        self.assertEqual(ev["device"]["start"]["batteryPercent"], 0)
        self.assertNotIn("batteryPercent", ev["device"]["end"])
        self.assertEqual(cold["mixedVersions"], cold["windowOverlaps"])
        self.assertEqual((cold["mixedVersions"], ev["device"]["mixedVersionWindows"], ev["device"]["overlaps"]), (1, 1, 1))
        follow = report["followUp"]
        self.assertTrue(follow["verifiedTotals"])
        self.assertEqual((follow["freshMornings"], follow["completedDays"]), (7, 6))
        self.assertEqual(follow["revisedReadings"]["steps"]["changed"], 1)
        self.assertEqual(follow["correctedMornings"], 0)
        self.assertNotIn(self.tools["TOKEN"], json.dumps([report, cold, ev]))

    def test_corruption_is_rejected_by_both_readers(self):
        def fault(files):
            files["report.txt"] = b"X" + files["report.txt"][1:]
        bad = self.tools["pack"](self.root, self.tools["mapped_fixture"](self.root), after=fault)
        with self.assertRaisesRegex(ValueError, "rejected"):
            receive_simulation(bad)
        with self.assertRaisesRegex(SystemExit, "digest"):
            self.review(bad)


if __name__ == "__main__":
    unittest.main()
