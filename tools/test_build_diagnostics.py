import runpy
from pathlib import Path
import unittest

read = runpy.run_path(str(Path(__file__).with_name("build-diagnostics.py")))["read"]


class Logs(unittest.TestCase):
    def test_source_locations_and_cache_are_not_counted_twice(self):
        locations, linker, other, skipped, tasks = read([
            "jobs\tbuild\t2026-01-01T00:00:00.000Z w: file:///tmp/Sample.kt:10:3 example",
            "/tmp/Sample.swift:20:1: warning: example",
            "/tmp/Sample.swift:20:1: warning: example",
            "   | `- warning: example",
            "ld: warning: example",
            "warning: example",
            "> Task :app:compileFullDebugKotlin FROM-CACHE",
            "> Task :app:compileFullDebugKotlin UP-TO-DATE",
            "> Task :app:compileFullDebugUnitTestKotlin",
        ])
        self.assertEqual(locations, ["Sample.kt:10:3", "Sample.swift:20:1"])
        self.assertEqual((linker, other), (1, 1))
        self.assertFalse(skipped)
        self.assertEqual(tasks["compileFullDebugKotlin"], "FROM-CACHE")
        self.assertEqual(tasks["compileFullDebugUnitTestKotlin"], "compiled")

    def test_skip_requires_actual_skip_record(self):
        reports = read([
            "Test Case '-[Suite.Foo testNotSkipped]' passed (0.01 seconds).",
            "Test Case '-[Suite.Foo testMissing]' skipped (0.02 seconds).",
            "Skipped example.Foo.testMissing",
            "Total 90 tests with 1 skipped",
        ])
        self.assertEqual(reports[3], ["Suite.Foo.testMissing", "example.Foo.testMissing"])


if __name__ == "__main__":
    unittest.main()
