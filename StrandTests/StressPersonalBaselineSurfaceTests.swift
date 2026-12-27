import XCTest
import StrandAnalytics
import WhoopStore
import WhoopProtocol
@testable import Strand

/// #2430: the personal daytime-stress lens reaches Stress detail and both Apple Today layouts.
///
/// The baseline math has package tests; this pins the app-target wiring that can otherwise compile
/// while silently omitting the preference at one call site.
final class StressPersonalBaselineSurfaceTests: XCTestCase {
    private func source(_ path: String, file: StaticString = #filePath) throws -> String {
        let testFile = URL(fileURLWithPath: "\(file)")
        let root = testFile.deletingLastPathComponent().deletingLastPathComponent()
        return try String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)
    }

    func testDetailAndTodayUseTheSameSelectedMode() throws {
        let detail = try source("Strand/Screens/StressView.swift")
        let producer = try source("Strand/Data/StressDayCurve.swift")
        let today = try source("Strand/Screens/TodayView.swift")
        let liquidToday = try source("Strand/Liquid/LiquidTodayView.swift")

        XCTAssertNotNil(detail.range(
            of: #"DaytimeStressMode\.selected\([\s\S]*?personalBaseline:\s*PuffinExperiment\.stressPersonalBaselineEnabled"#,
            options: .regularExpression
        ))
        XCTAssertNotNil(detail.range(
            of: #"DaytimeStress\.analyze\([\s\S]*?mode:\s*mode,"#,
            options: .regularExpression
        ))
        XCTAssertTrue(producer.contains("let mode = await DaytimeStressMode.selected("))
        XCTAssertTrue(producer.contains("tzOffsetSeconds: tz, mode: mode,"))
        for body in [today, liquidToday] {
            XCTAssertTrue(body.contains(
                "personalBaseline: PuffinExperiment.stressPersonalBaselineEnabled"
            ))
        }
        // A slot per lens, not one slot that compares the lens: comparing made the two surfaces evict
        // each other on every alternation, so the fingerprint gate never held with the toggle on.
        XCTAssertTrue(producer.contains("memos[personalBaseline]"))
    }

    func testWidgetPublisherRetainsTheCheapDefaultMode() throws {
        let widget = try source("StrandiOS/Widgets/WidgetPublish.swift")
        XCTAssertFalse(widget.contains("personalBaseline:"))
    }

    /// A late import can unlock the personal baseline without adding a single pulse today.
    /// Compare with an independent cold pass after each change, including a database replacement.
    @MainActor
    func testPersonalCurveTracksHistoryCalendarAndStore() async throws {
        StressDayCurve.resetForTest()
        StressLensCache.shared.clear()
        defer {
            StressDayCurve.resetForTest()
            StressLensCache.shared.clear()
        }
        let id = "my-whoop"
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let now = ISO8601DateFormatter().date(from: "2026-10-01T12:00:00Z")!
        let start = Int(now.timeIntervalSince1970) - 3_600
        let repo = Repository(deviceId: id)

        func add(_ store: WhoopStore, back: Int, bpm: Int) async throws {
            let first = start - back * 86_400
            let hr = (0..<600).map { HRSample(ts: first + $0, bpm: bpm) }
            try await store.insert(Streams(hr: hr), deviceId: id)
        }

        @MainActor func read(_ personal: Bool = true, cold: Bool = false) async throws -> DaytimeStress.Result {
            if cold {
                StressDayCurve.resetForTest()
                StressLensCache.shared.clear()
            }
            let value = await StressDayCurve.today(repo: repo, now: now, calendar: calendar,
                                                  personalBaseline: personal)
            let result = try XCTUnwrap(value?.result)
            XCTAssertFalse(result.timeline.compactMap(\.level).isEmpty)
            return result
        }

        let store = try await WhoopStore.inMemory()
        try await store.upsertDevice(id: id, mac: nil, name: nil)
        repo.setStoreForTesting(store)
        try await add(store, back: 0, bpm: 84)
        let initial = try await read()
        let dayRelative = try await read(false)
        XCTAssertEqual(initial, dayRelative)
        for back in 1...5 { try await add(store, back: back, bpm: 62) }
        let warm = try await read()
        let plain = try await read(false)
        XCTAssertEqual(plain, initial)
        let fresh = try await read(cold: true)
        XCTAssertNotEqual(fresh, initial, "the test must actually cross the calibration threshold")
        XCTAssertEqual(warm.timeline.compactMap(\.level), fresh.timeline.compactMap(\.level))

        let replacement = try await WhoopStore.inMemory()
        try await replacement.upsertDevice(id: id, mac: nil, name: nil)
        try await add(replacement, back: 0, bpm: 84)
        for back in 1...5 { try await add(replacement, back: back, bpm: 89) }
        repo.setStoreForTesting(replacement)
        let swapped = try await read()
        let reopened = try await read(cold: true)
        XCTAssertNotEqual(reopened, fresh, "same timestamps, different history")
        XCTAssertEqual(swapped.timeline.compactMap(\.level), reopened.timeline.compactMap(\.level))
        calendar.timeZone = TimeZone(secondsFromGMT: 20_700)!
        let shifted = try await read()
        let recalculated = try await read(cold: true)
        XCTAssertNotEqual(recalculated.hours.map(\.startTs), reopened.hours.map(\.startTs))
        XCTAssertEqual(shifted.hours.map(\.startTs), recalculated.hours.map(\.startTs))
    }
}
