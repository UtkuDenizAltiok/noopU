import XCTest

/// Preserve every profile and importer. A public issue must not request private data.
final class BugReportTemplateTests: XCTestCase {

    private func templateText() -> String {
        // The repo root is two levels above StrandTests at build time; resolve from this file.
        let here = URL(fileURLWithPath: #filePath)
        let repoRoot = here.deletingLastPathComponent().deletingLastPathComponent()
        let yml = repoRoot.appendingPathComponent(".github/ISSUE_TEMPLATE/bug_report.yml")
        return (try? String(contentsOf: yml, encoding: .utf8)) ?? ""
    }

    func testHasTestProfileDropdownWithId() {
        let t = templateText()
        XCTAssertTrue(t.contains("id: test_profile"))
        XCTAssertTrue(t.contains("type: dropdown"))
    }

    func testTestProfileOptionsCoverAllProfilesPlusEscapes() {
        let t = templateText()
        for label in ["Sleep & Rest", "Connection & Sync", "Workouts & GPS",
                      "Display & Performance", "Import & Data Ingest", "Steps",
                      "Notifications, Alarm & Wake", "Battery & Charging", "Recovery (Charge)",
                      "HRV & Autonomic", "Sources, Fusion & Metric Decode",
                      "Stress & Illness", "Longevity, Cycles & Haptics",
                      "Log everything", "Not a test-mode bug"] {
            XCTAssertTrue(t.contains(label), "missing test_profile option: \(label)")
        }
    }

    func testSourceDropdownGainsImporters() {
        let t = templateText()
        for label in ["Oura import", "Fitbit import", "Garmin import",
                      "Xiaomi import", "FIT / GPX / TCX import"] {
            XCTAssertTrue(t.contains(label), "missing source importer: \(label)")
        }
    }

    func testPrivacyWarningReplacesTheArchiveUpload() {
        let t = templateText()
        XCTAssertTrue(t.contains("Do not upload"))
        XCTAssertTrue(t.contains("SECURITY.md"))
        XCTAssertFalse(t.contains("Attach your exported"))
        XCTAssertFalse(t.contains("id: log"))
    }

    func testPrivateDataCheckboxAndOwnSupportPage() {
        let t = templateText()
        XCTAssertTrue(t.contains("I removed all personal data"))
        XCTAssertTrue(t.contains("UtkuDenizAltiok/noopU/blob/main/SUPPORT.md"))
        XCTAssertFalse(t.contains("ryanbr/noop"))
    }
}
