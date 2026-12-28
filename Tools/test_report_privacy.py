"""User-visible safeguards for preparing a private Test Centre export."""
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
ANDROID = ROOT / "android/app/src/main/java/com/noop"


class ReportPrivacyTests(unittest.TestCase):
    def test_apple_share_does_not_copy(self):
        flow = (ROOT / "Strand/System/TestReportFlow.swift").read_text(encoding="utf-8")
        coordinator = (ROOT / "Strand/System/TestCentreReport.swift").read_text(encoding="utf-8")
        view = (ROOT / "Strand/Screens/TestCentreView.swift").read_text(encoding="utf-8")
        platform = (ROOT / "Strand/System/Platform.swift").read_text(encoding="utf-8")
        self.assertNotIn("copyToPasteboard", flow)
        self.assertNotIn("PlatformPasteboard", coordinator)
        self.assertNotIn("opens a prefilled GitHub issue", view)
        self.assertIn('Label("Copy report.txt"', view)
        self.assertIn("PlatformPasteboard.copyDiagnostic(", view)
        self.assertIn(".localOnly: true", platform)
        self.assertIn(".expirationDate:", platform)

    def test_android_share_does_not_copy(self):
        flow = (ANDROID / "testcentre/TestReportFlow.kt").read_text(encoding="utf-8")
        view = (ANDROID / "ui/TestCentreScreen.kt").read_text(encoding="utf-8")
        self.assertNotIn("setPrimaryClip", flow)
        self.assertNotIn("CLIPBOARD_SERVICE", flow)
        self.assertIn("onCopy =", view)
        self.assertIn("onClick = onCopy", view)
        self.assertIn("EXTRA_IS_SENSITIVE", view)
        self.assertEqual(view.count(".setPrimaryClip("), 1)

    def test_public_template_requires_a_safe_reproduction(self):
        form = (ROOT / ".github/ISSUE_TEMPLATE/bug_report.yml").read_text(encoding="utf-8")
        self.assertNotIn("Attach your exported", form)
        self.assertNotIn("id: log", form)
        self.assertNotIn("ryanbr/noop", form)
        self.assertIn("I removed all personal data", form)
        self.assertIn("Do not upload", form)
        self.assertIn("SECURITY.md", form)


if __name__ == "__main__":
    unittest.main()
