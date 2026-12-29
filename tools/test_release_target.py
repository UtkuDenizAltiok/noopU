"""Read-only release-identity checks against generated local Git history and synthetic notes."""
import contextlib
import os
from pathlib import Path
import runpy
import subprocess
import tempfile
import unittest
from unittest.mock import patch

release = runpy.run_path(str(Path(__file__).with_name("public-release.py")))
REPO = release["REPO"]


class ReleaseTarget(unittest.TestCase):
    def setUp(self):
        folder = self.enterContext(tempfile.TemporaryDirectory())
        self.enterContext(contextlib.chdir(folder))
        self.enterContext(patch.dict(os.environ, {"GIT_CONFIG_GLOBAL": os.devnull, "GIT_CONFIG_SYSTEM": os.devnull}))
        self.git("init", "-q")
        self.source = self.commit("Strand/App.swift", "initial")
        self.notes = f"[Build source](https://github.com/{REPO}/commit/{self.source})"

    @staticmethod
    def git(*args):
        return subprocess.check_output(["git", "-c", "user.name=Test", "-c", "user.email=test@example.invalid",
                                        "-c", f"core.hooksPath={os.devnull}", *args], text=True).strip()

    def commit(self, path, value):
        file = Path(path)
        file.parent.mkdir(parents=True, exist_ok=True)
        file.write_text(value)
        self.git("add", "--", path)
        self.git("commit", "-qm", "fixture")
        return self.git("rev-parse", "HEAD")

    def test_same_commit_or_metadata(self):
        self.assertEqual(release["build_source"](self.notes, self.source), self.source)
        for path in ("altstore-source.json", "docs/INSTALL.md", "docs/READINGS.md",
                     "docs/releases/testing.md", "Tools/testing-release.py", "Tools/test_testing_release.py"):
            target = self.commit(path, "metadata")
            self.assertEqual(release["build_source"](self.notes, target), self.source)

    def test_readme_presentation_is_independent_of_compiled_apps(self):
        for path in ("README.md", "docs/assets/noopu/simple-today.png", "docs/assets/noopu/hero.png",
                     "marketing/readme-cover.html", "Tools/render-gallery.sh"):
            target = self.commit(path, "updated project presentation")
            self.assertEqual(release["build_source"](self.notes, target), self.source)
        for path in ("docs/assets/noopu/extra.png", "docs/assets/noopu/simple-today.swift",
                     "Strand/Resources/Info.plist"):
            with self.subTest(path=path):
                target = self.commit(path, "unrelated")
                with self.assertRaisesRegex(SystemExit, "outside release metadata"):
                    release["build_source"](self.notes, target)
                self.git("revert", "--no-edit", target)

    def test_reject_code_between_source_and_target(self):
        target = self.commit("Strand/App.swift", "changed")
        with self.assertRaisesRegex(SystemExit, "outside release metadata"):
            release["build_source"](self.notes, target)

    def test_reject_reverse_ancestry(self):
        target = self.commit("docs/INSTALL.md", "new")
        with self.assertRaisesRegex(SystemExit, "ancestor"):
            release["build_source"](self.notes.replace(self.source, target), self.source)

    def test_missing_duplicate_unpinned_and_foreign_links(self):
        for bad in ["", self.notes + "\n" + self.notes, self.notes.replace(self.source, "main"),
                    self.notes.replace(REPO, "other/repository")]:
            with self.subTest(notes=bad), self.assertRaisesRegex(SystemExit, "build source"):
                release["build_source"](bad, self.source)

    def test_generated_notes_and_pinned_instructions(self):
        target = self.commit("docs/INSTALL.md", "new")
        title = "noopU 13.0.0 · iPhone 123 · macOS 70 · Android 245"
        for revision in (self.source, target):
            guide = f"[Installation](https://github.com/{REPO}/blob/{revision}/docs/INSTALL.md)"
            body = f"{title}\n\n{guide} · {self.notes}"
            data = dict(name=title, body=body.replace("\n", "\r\n"))
            with patch("subprocess.check_output", return_value=body + "\n") as generate:
                release["check_notes"](data, Path("packages"), target, self.source)
                command = generate.call_args.args[0]
                self.assertEqual("--guide-revision" in command, revision == target)
                for wrong in [dict(data, name="old"), dict(data, body="outdated")]:
                    with self.assertRaisesRegex(SystemExit, "release notes"):
                        release["check_notes"](wrong, Path("packages"), target, self.source)


if __name__ == "__main__":
    unittest.main()
