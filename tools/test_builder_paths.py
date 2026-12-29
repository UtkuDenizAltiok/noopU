"""Exercise the preflight check on synthetic archives only."""
import io
from pathlib import Path
import runpy
import unittest
import zipfile


scan = runpy.run_path(str(Path(__file__).with_name("public-release.py")))["check_builder_paths"]


class BuilderPathCheck(unittest.TestCase):
    def check(self, entry, payload):
        data = io.BytesIO()
        with zipfile.ZipFile(data, "w", zipfile.ZIP_DEFLATED) as archive:
            archive.writestr(entry, payload)
        with zipfile.ZipFile(data) as archive:
            scan(archive, home=Path("/Users/author"))

    def test_substring_and_hosted_runner_are_safe(self):
        self.check("Payload/noopU.app/noopU", b"/Users/runner/work/noopU/demo /Users/authors/other")
        self.check("noopU.app/Contents/MacOS/noopU", b"/private/tmp/checkout/Framework/file.swift")

    def test_reject_paths_inside_app_widget_and_nested_frameworks(self):
        for entry in ("Payload/noopU.app/noopU", "Payload/noopU.app/PlugIns/NOOPWidgets.appex/NOOPWidgets",
                      "noopU.app/Contents/Frameworks/Test.framework/Test"):
            for encoding in ("utf-8", "utf-16le", "utf-16be"):
                with self.subTest(entry=entry, encoding=encoding):
                    with self.assertRaisesRegex(SystemExit, "local home path"):
                        self.check(entry, b"\x00binary\x00" + "/Users/author/Library/Build/file.swift".encode(encoding))

    def test_boundary_and_no_disclosure(self):
        with self.assertRaises(SystemExit) as error:
            self.check("noopU", b"." * (2**20 - 4) + b"/Users/author/Library/example")
        self.assertNotIn("author", str(error.exception))

    def test_release_embeds_source_commit(self):
        verify = runpy.run_path(str(Path(__file__).with_name("public-release.py")))["check_revision"]
        verify({"NoopSourceRevision": "a" * 40}, "a" * 40)
        for missing in (None, "", "$(NOOP_SOURCE_REVISION)", "A" * 40, "b" * 40):
            with self.assertRaises(SystemExit):
                verify({"NoopSourceRevision": missing}, "a" * 40)

    def test_header_with_no_contents(self):
        with self.assertRaisesRegex(SystemExit, "local home path"):
            self.check("/Users/author/Library/Build/file", b"")


if __name__ == "__main__":
    unittest.main()
