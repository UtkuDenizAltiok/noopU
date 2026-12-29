"""Exercise the real batch driver with a stand-in for swift, including a failing package."""
from pathlib import Path
import os
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
COMMAND = ROOT / "Tools/check-swift-packages.sh"
PROJECTS = ["Packages/" + x for x in ("WhoopProtocol", "OuraProtocol", "PolarProtocol",
            "WhoopStore", "StrandAnalytics", "StrandImport", "StrandDesign", "NoopLocalAccess")]
PROJECTS += ["Tools/SleepBench", "Tools/SleepPSG", "Tools/Backfill"]


class SwiftBatchTests(unittest.TestCase):
    def test_all_builds_and_tests_even_after_failure(self):
        for failing in ("", "WhoopStore", "SleepPSG"):
            with self.subTest(failing=failing), tempfile.TemporaryDirectory() as d:
                command = Path(d, "swift")
                command.write_text("""#!/bin/sh
printf '%s %s\\n' "$PWD" "$1" >> "$OBSERVED"
if [ "$(basename "$PWD")" = "$FAIL" ] && [ "$1" = test ]; then exit 1; fi
""")
                command.chmod(0o755)
                observed = Path(d, "seen")
                env = dict(os.environ, PATH=d + os.pathsep + os.environ["PATH"],
                           FAIL=failing, OBSERVED=str(observed), TMPDIR=d)
                result = subprocess.run(["bash", str(COMMAND)], env=env, cwd=ROOT, capture_output=True, text=True)
                self.assertTrue(observed.exists(), result.stderr)
                self.assertEqual(result.returncode, int(bool(failing)), result.stdout + result.stderr)
                expected = [f"{ROOT / path} {step}" for path in PROJECTS for step in
                            (("build", "test") if path != "Tools/Backfill" else ("build",))]
                self.assertCountEqual(observed.read_text().splitlines(), expected)
                self.assertEqual(sorted(p.name for p in Path(d).iterdir()), ["seen", "swift"])

    def test_job_count_and_triggers(self):
        workflow = (ROOT / ".github/workflows/swift-packages.yml").read_text()
        self.assertEqual(workflow.count("runs-on:"), 1)
        self.assertNotIn("matrix:", workflow)
        self.assertNotIn("continue-on-error", workflow)
        self.assertIn("bash Tools/check-swift-packages.sh", workflow)
        for path in ("Packages/**", *PROJECTS[-3:], "Tools/check-swift-packages.sh",
                     "android/app/src/test/resources/**", "Strand/Liquid/LiquidCore.swift"):
            self.assertGreaterEqual(workflow.count(path), 2)


if __name__ == "__main__":
    unittest.main()
