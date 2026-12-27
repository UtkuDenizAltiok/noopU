import XCTest
import StrandAnalytics
import WhoopStore
import WhoopProtocol
@testable import Strand

/// Repeat a pass with the same daily summary. A late raw sample must have the same effect
/// without relaunching the app as it would with an empty cache.
@MainActor
final class CycleInputTests: XCTestCase {
    private typealias Cycle = DayCycleIntelligenceIntegration
    private let start = 1_767_225_600
    private let day = "2026-01-01"

    private func readCycleFixture(_ store: WhoopStore, _ cache: Cycle.Cache, now: Int) async -> Cycle.Result {
        let sleep = CachedSleepSession(startTs: start, endTs: start + 28800, efficiency: 93,
                                       restingHr: 57, avgHrv: 44, stagesJSON: nil)
        let row = AnalyticsEngine.analyzeDay(day: day, hr: [], dayHr: [], daySteps: [],
                                             profile: UserProfile(), tzOffsetSeconds: 0).daily
        let night = Cycle.Night(daily: row, sleeps: [sleep], workouts: [], owner: "active")
        return await Cycle.compute(nights: [night], editedRows: [], store: store,
            candidates: [("active", 0), ("other", 1)], physiologyOwners: ["active", "other"],
            workouts: [], windowStart: start - 86400, now: now, offsetSec: 0, habitualMidsleepSec: nil,
            ticksPerStep: 1, mode: .sleepOnset, cache: cache, profile: UserProfile(),
            maxHROverride: nil, effortMethod: .edwards)
    }

    func testLateCounterBeforeOnsetCanCompleteAGaitBout() async throws {
        let store = try await WhoopStore.inMemory()
        let cache = Cycle.Cache(), now = start + 36000
        let gait = (-1...4).map { StepSample(ts: start + $0, counter: 200 + 2 * $0, activityClass: 1) }
        _ = try await store.insert(Streams(steps: Array(gait.dropFirst())), deviceId: "active")
        let before = await readCycleFixture(store, cache, now: now)
        XCTAssertEqual(before.stepsByWakeDay[day], 0)
        _ = try await store.insert(Streams(steps: [gait[0]]), deviceId: "active")
        let reused = await readCycleFixture(store, cache, now: now)
        let fresh = await readCycleFixture(store, Cycle.Cache(), now: now)
        XCTAssertEqual(fresh.stepsByWakeDay[day], 10)
        XCTAssertEqual(reused.stepsByWakeDay, fresh.stepsByWakeDay)
    }

    func testMovingExclusiveEndAdmitsAlreadyStoredTicksOnce() async throws {
        let store = try await WhoopStore.inMemory()
        let cache = Cycle.Cache(), now = start + 36000
        let steps = (0...2).map { StepSample(ts: now - 2 + $0, counter: 100 + 2 * $0, activityClass: 1) }
        _ = try await store.insert(Streams(steps: steps), deviceId: "active")
        for (end, count) in [(now, 2), (now + 1, 4), (now + 2, 4), (now, 2)] {
            let result = await readCycleFixture(store, cache, now: end)
            XCTAssertEqual(result.stepsByWakeDay[day], count)
        }
    }

    func testReopeningAStoreCannotReuseAnotherStoresLoadWithTheSameTimestamps() async throws {
        let cache = Cycle.Cache(), now = start + 36000
        for bpm in [155, 75] {
            let store = try await WhoopStore.inMemory()
            let rows = (0..<900).map { HRSample(ts: now - 900 + $0, bpm: bpm) }
            _ = try await store.insert(Streams(hr: rows), deviceId: "active")
            let result = await readCycleFixture(store, cache, now: now)
            XCTAssertEqual(result.strainByWakeDay[day], bpm == 155 ? 43.11 : 0)
        }
    }

    func testOpenWindowSeesAnAlreadyStoredHeartRateBurst() async throws {
        let store = try await WhoopStore.inMemory()
        let cache = Cycle.Cache(), now = start + 36000
        let rows = (0..<900).map { HRSample(ts: now + $0, bpm: 155) }
        _ = try await store.insert(Streams(hr: rows), deviceId: "active")
        let earlier = await readCycleFixture(store, cache, now: now)
        let later = await readCycleFixture(store, cache, now: now + 900)
        let repeated = await readCycleFixture(store, cache, now: now + 901)
        XCTAssertNil(earlier.strainByWakeDay[day])
        XCTAssertEqual(later.strainByWakeDay[day], 43.11)
        XCTAssertEqual(repeated.strainByWakeDay, later.strainByWakeDay)
        XCTAssertEqual(repeated.caloriesByWakeDay, later.caloriesByWakeDay)
    }

    func testLateOpticalFallbackRefreshesLoadThenMeasuredHeartRateWins() async throws {
        let store = try await WhoopStore.inMemory()
        let cache = Cycle.Cache(), now = start + 36000
        let before = await readCycleFixture(store, cache, now: now)
        XCTAssertNil(before.strainByWakeDay[day])
        let optical = (0..<900).map { PpgHrSample(ts: now - 900 + $0, bpm: 155, conf: 0.9) }
        _ = try await store.insert(Streams(ppgHr: optical), deviceId: "other")
        let reused = await readCycleFixture(store, cache, now: now)
        let fresh = await readCycleFixture(store, Cycle.Cache(), now: now)
        XCTAssertEqual(fresh.strainByWakeDay[day], 43.11)
        XCTAssertEqual(reused.strainByWakeDay, fresh.strainByWakeDay)
        XCTAssertNotNil(fresh.caloriesByWakeDay[day])
        XCTAssertEqual(reused.caloriesByWakeDay, fresh.caloriesByWakeDay)
        let measured = (0..<900).map { HRSample(ts: now - 900 + $0, bpm: 75) }
        _ = try await store.insert(Streams(hr: measured), deviceId: "other")
        let final = await readCycleFixture(store, cache, now: now)
        XCTAssertEqual(final.strainByWakeDay[day], 0)
        XCTAssertNotEqual(final.caloriesByWakeDay, fresh.caloriesByWakeDay)
    }
}
