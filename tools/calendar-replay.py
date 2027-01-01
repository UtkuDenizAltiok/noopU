"""Run from the app checkout. Simulate later clocks only inside disposable copies of committed code."""

from datetime import date, datetime, timezone
import io
from pathlib import Path
import re
import subprocess
import sys
import tarfile
import tempfile
import unittest
from unittest.mock import patch


def governance(root):
    sys.path.insert(0, str(root / "Tools"))
    from tests import test_parity_governance_acceptance as tests

    class Day(date):
        @classmethod
        def today(cls):
            return cls.fromisoformat(when)

    cases = (
        "test_typed_dispositions_require_explicit_platform_and_lifecycle_fields",
        "test_expired_experimental_disposition_blocks",
        "test_exact_compact_exemption_allows_only_its_current_delta",
        "test_unchanged_inherited_exemption_stays_valid_without_refresh",
    )
    for when in ("2026-12-31", "2027-01-01", "2028-02-28", "2028-02-29", "2028-03-01",
                 "2038-01-19", "2099-12-31", "2100-01-01", "2100-03-01", "2400-02-29"):
        with patch.object(tests.parity_ratchet, "date", Day), patch.object(tests, "date", Day):
            suite = unittest.TestSuite(tests.GovernanceRatchetTests(name) for name in cases)
            output = io.StringIO()
            result = unittest.TextTestRunner(stream=output).run(suite)
            if not result.wasSuccessful() or result.skipped or result.testsRun != len(cases):
                raise SystemExit(f"Governance replay on {when} failed\n{output.getvalue()}")
        print(when, "governance", result.testsRun, "passed", flush=True)


def protocols(root):
    # Replace just the default wall clocks in the archived packages. Leave the live
    # fallback test on the same simulated host time and all explicit clocks intact.
    expression = "Date().timeIntervalSince1970"
    files = {}
    targets = {"WhoopProtocol": "testRollingRangeUsesUnsignedSecondsAndKeepsFutureProtection",
               "OuraProtocol": "testRollingAnchorStillRejectsFutureSamplesAndCorruptClocks"}
    for name in targets:
        base = root / "Packages" / name
        for folder in ("Sources", "Tests"):
            for f in (base / folder).rglob("*.swift"):
                text = f.read_text()
                if expression in text:
                    files[f] = text
        if not any((base / "Sources") in path.parents for path in files):
            raise SystemExit(f"Review the default clock in {name} before replaying")
    for day in ("2027-12-28", "2030-03-18", "2038-01-20", "2040-02-29", "2100-03-01"):
        instant = int(datetime.fromisoformat(day).replace(tzinfo=timezone.utc).timestamp())
        for f, original in files.items():
            f.write_text(original.replace(expression, f"Double({instant})"))
        for name, test in targets.items():
            run = subprocess.run(["swift", "test", "--package-path", f"Packages/{name}", "-j", "2"],
                                 cwd=root, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
            counts = re.findall(r"Executed (\d+) tests, with (?:\d+ tests? skipped and )?0 failures", run.stdout)
            if (run.returncode or not counts or not re.search(test + r".* passed", run.stdout)
                    or (name == "WhoopProtocol" and "testAnEpochIsRejectedOnlyWhileBeyondTheFutureMargin" not in run.stdout)):
                print("\n".join(line for line in run.stdout.splitlines() if "error:" in line))
                raise SystemExit(f"{name} replay on {day} needs review\n{run.stdout[-1200:]}")
            print(day, name, counts[-1], "tests, zero failures", flush=True)


def main():
    commit = subprocess.check_output(["git", "rev-parse", "--verify", "HEAD^{commit}"], text=True).strip()
    print("Replaying", commit, flush=True)
    paths = ["Packages/WhoopProtocol", "Packages/OuraProtocol", "android/app/src/test/resources",
             "Tools/tests", "Tools/issue_ref.py", "Tools/parity_ledger.py", "Tools/parity_ratchet.py"]
    with tempfile.TemporaryDirectory(prefix="noopu-calendar-") as folder:
        root = Path(folder)
        with subprocess.Popen(["git", "archive", commit, "--", *paths], stdout=subprocess.PIPE) as export:
            with tarfile.open(fileobj=export.stdout, mode="r|") as archive:
                archive.extractall(root, filter="data")
            if export.wait() != 0:
                raise SystemExit("Unable to export committed fixtures")
        governance(root)
        protocols(root)


if __name__ == "__main__":
    main()
