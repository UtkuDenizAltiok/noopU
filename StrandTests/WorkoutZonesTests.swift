import XCTest
import WhoopStore
import WhoopProtocol
import StrandAnalytics
@testable import Strand

/// Pins the Workouts HR-zone card's parsing/aggregation to the real stored shapes:
/// the macOS importer/backfill write {"z1".."z5"}, the Android importer writes
/// {"zone1".."zone5"} for the same data — both must parse so a cache moved between
/// platforms still renders. Mirrors the Android WorkoutZonesTest case-for-case.
final class WorkoutZonesTests: XCTestCase {

    @MainActor
    func testLongWorkoutKeepsItsStartAndExcludesTheNextWorkout() async throws {
        let store = try await WhoopStore.inMemory()
        let id = "my-whoop"
        try await store.upsertDevice(id: id, mac: nil, name: nil)
        let repo = Repository(deviceId: id)
        repo.setStoreForTesting(store)
        let t = 1_780_000_000
        let rows = (0...10_800).map { HRSample(ts: t + $0, bpm: $0 < 3600 || $0 == 10_800 ? 184 : 130) }
        try await store.insert(Streams(hr: rows), deviceId: id)
        let zoneSet = HRZones.zones(maxHR: 200)
        let detail = await repo.workoutZoneMinutes(from: t, to: t + 10_800, zoneSet: zoneSet)
        XCTAssertEqual(detail, [0, 120, 0, 0, 60])
        let row = WorkoutRow(startTs: t, endTs: t + 10_800, sport: "Running", source: "whoop",
                             durationS: 10_800, energyKcal: nil, avgHr: nil, maxHr: nil, strain: nil,
                             distanceM: nil, zonesJSON: nil, notes: nil, steps: nil)
        let counted = await repo.workoutEffortMinutes(row, maxHR: 200)
        XCTAssertEqual(counted?.vigorous, 60)
        XCTAssertEqual(counted?.moderate, 120)
        let lastMinute = await repo.workoutZoneMinutes(from: t + 10_740, to: t + 10_800, zoneSet: zoneSet)
        XCTAssertEqual(lastMinute, [0, 1, 0, 0, 0])
    }

    func testParsesMacKeyShape() {
        XCTAssertEqual(WorkoutZones.percents(#"{"z1":12.5,"z5":4.5}"#), [12.5, 0, 0, 0, 4.5])
    }

    func testParsesAndroidKeyShape() {
        XCTAssertEqual(WorkoutZones.percents(#"{"zone1":10,"zone2":20,"zone3":30,"zone4":25,"zone5":15}"#),
                       [10, 20, 30, 25, 15])
    }

    func testRejectsNilEmptyAndAllZero() {
        XCTAssertNil(WorkoutZones.percents(nil))
        XCTAssertNil(WorkoutZones.percents("{}"))
        XCTAssertNil(WorkoutZones.percents(#"{"z1":0}"#))
        XCTAssertNil(WorkoutZones.percents("not json"))
    }

    func testSummaryIsDurationWeighted() {
        func row(_ start: Int, _ durS: Double, _ zones: String?) -> WorkoutRow {
            WorkoutRow(startTs: start, endTs: start + Int(durS), sport: "Running", source: "whoop",
                       durationS: durS, energyKcal: nil, avgHr: nil, maxHr: nil, strain: nil,
                       distanceM: nil, zonesJSON: zones, notes: nil, steps: nil)
        }
        let s = WorkoutZones.summary(from: [
            row(0, 3600, #"{"z1":100}"#),          // 60 min all Z1
            row(10_000, 1800, #"{"zone5":100}"#),  // 30 min all Z5 (Android key shape)
            row(20_000, 1800, nil),                // no zones — excluded from the count
        ])
        XCTAssertEqual(s?.sessionsWithZones, 2)
        XCTAssertEqual(s?.minutes[0] ?? 0, 60, accuracy: 1e-9)
        XCTAssertEqual(s?.minutes[4] ?? 0, 30, accuracy: 1e-9)
        XCTAssertEqual(s?.totalMinutes ?? 0, 90, accuracy: 1e-9)
    }
}
