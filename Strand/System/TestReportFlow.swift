import Foundation
import StrandAnalytics

/// Save only the bundle attached to the review gate. The separate Copy action
/// lives on the review screen. This path never writes to the clipboard.
enum TestReportFlow {

    /// Pure decisions, no side effects, so they are testable on any actor.
    enum Plan {
        /// noop-<profile>-<platform>-v<version>-<yyMMdd-HHmm>.zip (spec section 5.1). Delegates the
        /// stamp to FileExport.bundleName so the filename matches the export layer exactly.
        static func bundleName(profile: TestDomain, platform: String, version: String,
                               date: Date = Date()) -> String {
            FileExport.bundleName(profile: profile.id, platform: platform, version: version, date: date)
        }

        // Preparing a ZIP does not mean the user sent or saved it.
        static func attachToast(savedName: String) -> String {
            String(localized: "Prepared \(savedName). Keep this file private.")
        }

        /// The mobile review offers a separate, explicit text-only copy.
        static func offersCopyFallback(platform: String) -> Bool {
            platform.lowercased() == "ios"
        }
    }

    /// The review gate is mandatory and not skippable (spec section 12): the flow only proceeds once
    /// the user has explicitly confirmed the review.
    static func shouldProceed(gate: ReportReviewGate) -> Bool { gate.isCleared }

    @MainActor
    static func run(profile: TestDomain, version: String, platform: String,
                    gate: ReportReviewGate, showToast: @escaping (String) -> Void) async {
        guard shouldProceed(gate: gate) else { return }
        let name = Plan.bundleName(profile: profile, platform: platform, version: version)
        guard await FileExport.exportBundle(entries: gate.entries, suggestedName: name) != nil else { return }
        showToast(Plan.attachToast(savedName: name))
    }
}
