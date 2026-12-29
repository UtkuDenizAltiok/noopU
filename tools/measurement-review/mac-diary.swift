import AppKit
import SwiftUI
import WhoopStore

// An off-screen AppKit window. Keep the actual ContentView and CheckInPresenter,
// replacing BLE, storage, update checks, unrelated windows and the sheet contents.
enum Terms { static let currentVersion = "1" }
enum AppChangelog { static let currentVersion = "2" }
enum UpdateStore {
    struct Mock { func seedWhatsNewIfNeeded() {} }
    static let shared = Mock()
}
enum UpdateWatch {
    static let installedVersion = ""
    static func runIfDue(currentVersion: String, sideloadHint: Bool) {}
}
struct RootView: View { var body: some View { Text("Fixture") } }
struct OnboardingWizard: View {
    let onFinished: () -> Void
    var body: some View { Color.clear }
}
struct TermsGateView: View {
    let onAccept: () -> Void
    var body: some View { Color.clear }
}
struct WhatsNewView: View {
    let onClose: () -> Void
    var body: some View { Text("Update").frame(width: 350, height: 220) }
}
extension View {
    @ViewBuilder
    func onChangeCompat<Value: Equatable>(of value: Value, perform action: @escaping (Value) -> Void) -> some View {
        if #available(macOS 14, *) {
            onChange(of: value) { _, newValue in action(newValue) }
        } else {
            onChange(of: value, perform: action)
        }
    }
}

final class IntelligenceEngine: ObservableObject {}
final class Repository: ObservableObject {
    var deviceId = "demo"
    var refreshSeq = 1
    static func logicalDayKey(_ date: Date) -> String { "2026-03-14" }
    static func dayString(_ date: Date) -> String { "2026-03-14" }
    func nativeJournalAnswers(day: String) async -> [String: Bool] { [:] }
    func sleepBlocksForDisplay(days: Int, completedBy: Int?) async -> [CachedSleepSession] { [] }
}
struct CheckInSheet: View {
    enum Outcome { case saved, skipped, snoozed }
    let day: String
    let manual: Bool
    let evidence: CheckIn.Evidence
    let night: (blocks: [CachedSleepSession], times: SleepClockTimes.Times)?
    let onClose: (Outcome) -> Void
    var body: some View {
        Text("Synthetic check-in").onAppear {
            Probe.shown += 1
            Probe.manual = manual
        }
    }
}

@main
@MainActor
struct Probe {
    static var shown = 0
    static var manual = false
    static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        app.finishLaunching()
        let mode = CommandLine.arguments.last!
        let store = UserDefaults(suiteName: "org.noopu.preview." + UUID().uuidString)!
        store.register(defaults: [
            "noop.onboarded": mode != "onboarding",
            "noop.acceptedTermsVersion": mode == "terms" ? "" : Terms.currentVersion,
            "noop.lastSeenChangelogVersion": mode == "update" ? "" : AppChangelog.currentVersion,
            CheckIn.enabledKey: mode != "disabled"
        ])
        let host = NSHostingView(rootView: ContentView()
            .environmentObject(Repository()).environmentObject(IntelligenceEngine())
            .environment(\.scenePhase, mode == "inactive" ? .background : .active)
            .defaultAppStorage(store))
        let window = NSWindow(contentRect: NSRect(x: -20000, y: -20000, width: 900, height: 760),
                              styleMask: [.titled], backing: .buffered, defer: false)
        window.setFrameOrigin(NSPoint(x: -20000, y: -20000))
        window.ignoresMouseEvents = true
        window.alphaValue = 0
        window.contentView = host
        window.orderBack(nil)
        RunLoop.main.run(until: Date().addingTimeInterval(0.65))
        if mode != "automatic" {
            store.set(Date().timeIntervalSince1970, forKey: CheckIn.requestKey)
            RunLoop.main.run(until: Date().addingTimeInterval(0.75))
        }
        let expected = ["manual", "automatic"].contains(mode)
        print(mode, "presented", shown, "manual", manual)
        store.removeObject(forKey: CheckIn.requestKey)
        if shown != (expected ? 1 : 0) || manual != (mode == "manual") { exit(1) }
        window.orderOut(nil)
    }
}
