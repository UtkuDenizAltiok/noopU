import XCTest
import UserNotifications
@testable import Strand

final class NotificationPermissionTests: XCTestCase {
    // The setup controls live in SwiftUI. Keep navigation independent of system permission callbacks.
    func testContinueNeverAsksForNotifications() throws {
        let wizard = try source("Onboarding/OnboardingWizard.swift")
        let navigation = try XCTUnwrap(wizard.range(of: "private func advance()"))
        let back = try XCTUnwrap(wizard.range(of: "private func back()"))
        XCTAssertLessThan(navigation.lowerBound, back.lowerBound)
        guard navigation.lowerBound < back.lowerBound else { return }
        let actions = wizard[navigation.lowerBound..<back.lowerBound]
        XCTAssertTrue(actions.contains("step = next"))
        XCTAssertFalse(actions.contains("UNUserNotificationCenter"))
        XCTAssertFalse(actions.contains("requestAuthorization"))
        XCTAssertTrue(wizard.contains("Button(\"Set up notifications\")"))
    }

    func testRearmingAnAlarmCannotPromptWithoutAnExplicitChoice() throws {
        let model = try source("App/AppModel.swift")
        let screen = try source("Screens/SmartAlarmView.swift")
        XCTAssertTrue(model.contains("applySmartAlarm(allowNotificationPrompt: Bool = false)"))
        XCTAssertTrue(model.contains("allowNotificationPrompt: allowNotificationPrompt"))
        XCTAssertTrue(model.contains("case .notDetermined where allowNotificationPrompt:"))
        XCTAssertTrue(screen.contains("model.applySmartAlarm(allowNotificationPrompt: true)"))
    }

    private func source(_ path: String) throws -> String {
        let repo = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        return try String(contentsOf: repo.appendingPathComponent("Strand/" + path), encoding: .utf8)
    }
}

private actor NotificationRecorder {
    var batches: [[String]] = []
    private var resume: CheckedContinuation<Void, Never>?
    private var started: CheckedContinuation<Void, Never>?

    func record(_ ids: [String]) async {
        batches.append(ids)
        if batches.count == 1 {
            started?.resume()
            await withCheckedContinuation { resume = $0 }
        }
    }

    func waitForFirst() async {
        if batches.isEmpty { await withCheckedContinuation { started = $0 } }
    }

    func finishFirst() { resume?.resume() }
}

extension NotificationPermissionTests {
    @MainActor
    func testOnlyNewestAlarmSurvivesDelayedPermissionAndOffDuringDelivery() async {
        let recorder = NotificationRecorder()
        let pending = NotificationReplacements { batch in
            XCTAssertFalse(Thread.isMainThread)
            await recorder.record(batch.map(\.identifier))
        }
        func wake(_ id: String) -> UNNotificationRequest {
            UNNotificationRequest(identifier: id, content: UNMutableNotificationContent(), trigger: nil)
        }
        let permission = pending.beginEdit()
        XCTAssertTrue(pending.isCurrent(permission))
        let service = pending.replace(with: [wake("daily")])
        await recorder.waitForFirst()
        let weekday = pending.beginEdit()
        pending.replace(with: [wake("mon"), wake("wed")])
        let off = pending.beginEdit()
        pending.replace(with: [])
        pending.replace(with: [])
        XCTAssertFalse(pending.isCurrent(permission))
        XCTAssertFalse(pending.isCurrent(weekday))
        XCTAssertTrue(pending.isCurrent(off))
        await recorder.finishFirst()
        await service?.value
        let batches = await recorder.batches
        XCTAssertEqual(batches, [["daily"], []])
        XCTAssertNil(pending.replace(with: []))
        await pending.replace(with: [wake("fri")])?.value
        let final = await recorder.batches
        XCTAssertEqual(final, [["daily"], [], ["fri"]])
    }

    @MainActor
    func testFreshProcessWithdrawsLegacyRequestsOnce() async {
        let pending = NotificationReplacements { batch in XCTAssertTrue(batch.isEmpty) }
        let initial = pending.replace(with: [])
        XCTAssertNotNil(initial)
        await initial?.value
        XCTAssertNil(pending.replace(with: []))
    }
}
