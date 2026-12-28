"""Exercise the profiling command with a fake simulator and a new, empty SQLite fixture."""
import os
from pathlib import Path
import plistlib
import sqlite3
import subprocess
import tempfile
import unittest

SCRIPT = Path(__file__).with_name("run.sh").resolve()
ID = "ABCDEF01-1111-2222-3333-123456789ABC"


class ProfileSafetyTests(unittest.TestCase):
    def setUp(self):
        self.tmp = Path(self.enterContext(tempfile.TemporaryDirectory()))
        app = self.tmp / "builds/prof/Build/Products/Release-iphonesimulator/noopU.app"
        app.mkdir(parents=True)
        (app / "Info.plist").write_bytes(plistlib.dumps(dict(
            CFBundleIdentifier="com.noopapp.noop", CFBundleExecutable="noopU", DTPlatformName="iphonesimulator"
        )))
        self.executable = app / "noopU"
        self.executable.write_bytes(b"--profile-rescore")
        self.input = self.tmp / "copy.sqlite"
        with sqlite3.connect(self.input) as db:
            db.execute("CREATE TABLE example (id INTEGER)")
        self.before = self.input.read_bytes()
        self.container = self.tmp / ID / "data/Containers/Data/Application/fixture"
        self.container.mkdir(parents=True)
        self.copy = self.container / "Library/Application Support/OpenWhoop/whoop.sqlite"
        self.log = self.tmp / "commands"
        script = self.tmp / "xcrun"
        script.write_text("""#!/bin/bash
set -eu
echo "$*" >> "$COMMANDS"
case "$2" in
    create) echo "$FAKE_ID";;
    bootstatus|install|shutdown|delete) ;;
    get_app_container) echo "$CONTAINER";;
    launch) test "$3" = "$FAKE_ID";;
    spawn) echo 'PROF: pass 7 end';;
    *) exit 82;;
esac
""")
        script.chmod(0o700)
        self.env = dict(HOME=str(self.tmp), PATH=str(self.tmp) + ":" + os.environ["PATH"],
                        NOOP_TOOLS_DIR=str(self.tmp), COMMANDS=str(self.log), FAKE_ID=ID,
                        CONTAINER=str(self.container), BACKUP_DB=str(self.input), WAIT="0")

    def run_fixture(self):
        source = SCRIPT.read_text()
        self.assertNotIn("rm -", source)
        self.assertIn("simctl create", source)
        result = subprocess.run(["bash", str(SCRIPT), "prof"], env=self.env, cwd=self.tmp,
                                capture_output=True, text=True, timeout=20)
        self.assertEqual(self.input.read_bytes(), self.before)
        return result

    def test_missing_input_never_creates_a_simulator(self):
        del self.env["BACKUP_DB"]
        self.assertNotEqual(self.run_fixture().returncode, 0)
        self.assertFalse(self.log.exists())

    def test_ordinary_build_rejected(self):
        self.executable.write_bytes(b"ordinary executable")
        self.assertNotEqual(self.run_fixture().returncode, 0)
        self.assertFalse(self.log.exists())

    def test_live_wal_file_rejected(self):
        Path(str(self.input) + "-wal").write_bytes(b"live")
        self.assertNotEqual(self.run_fixture().returncode, 0)
        self.assertFalse(self.log.exists())

    def test_foreign_container_symlink_rejected(self):
        other = self.tmp / "outside"
        other.mkdir()
        (self.container / "Library").symlink_to(other)
        self.assertNotEqual(self.run_fixture().returncode, 0)
        self.assertEqual(list(other.iterdir()), [])
        self.assertIn("simctl delete " + ID, self.log.read_text())

    def test_only_new_device_gets_a_copy(self):
        result = self.run_fixture()
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("PROF: pass 7 end", result.stdout)
        self.assertEqual(self.copy.read_bytes(), self.before)
        for line in self.log.read_text().splitlines()[1:]:
            self.assertIn(ID, line)
        self.assertIn("simctl delete " + ID, self.log.read_text())

    def test_wrong_container_fails_before_writing(self):
        self.env["CONTAINER"] = str(self.tmp / "other")
        self.assertNotEqual(self.run_fixture().returncode, 0)
        self.assertFalse((self.tmp / "other").exists())
        self.assertIn("simctl delete " + ID, self.log.read_text())
        self.assertNotIn("simctl launch", self.log.read_text())

    def test_existing_output_is_never_replaced(self):
        self.copy.parent.mkdir(parents=True)
        self.copy.write_bytes(b"saved")
        self.assertNotEqual(self.run_fixture().returncode, 0)
        self.assertEqual(self.copy.read_bytes(), b"saved")
        self.assertNotIn("simctl launch", self.log.read_text())
        self.assertIn("simctl delete " + ID, self.log.read_text())


if __name__ == "__main__":
    unittest.main()
