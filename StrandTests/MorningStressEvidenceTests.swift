import XCTest
import WhoopStore
@testable import Strand

final class MorningStressEvidenceTests: XCTestCase {
    private func row(_ key: String, _ rhr: Int?, _ hrv: Double?) -> DailyMetric {
        DailyMetric(day: key, totalSleepMin: nil, efficiency: nil, deepMin: nil, remMin: nil,
                    lightMin: nil, disturbances: nil, restingHr: rhr, avgHrv: hrv, recovery: nil,
                    strain: nil, exerciseCount: nil, spo2Pct: nil, skinTempDevC: nil, respRateBpm: nil)
    }

    func testNoComparisonCannotMasqueradeAsTheMidpoint() {
        let first = row("2024-02-27", 55, 60)
        let second = row("2024-02-28", 55, 60)
        let latest = row("2024-02-29", 61, 44)
        XCTAssertNil(StressModel(days: [first, latest], stored: []))
        XCTAssertNil(StressModel(days: [first, second, latest], stored: []))
        let saved = StressModel(days: [first, second, latest], stored: [(latest.day, 1.5)])
        XCTAssertEqual(saved?.score, 1.5)
        XCTAssertTrue(saved?.usingStored == true)
        XCTAssertEqual(saved?.fullTrend.count, 1)
    }

    func testMeasuredMidpointAndOneValidChannelAreStillUsable() throws {
        let prior = [row("2024-02-27", 54, 60), row("2024-02-28", 56, 60)]
        let latest = row("2024-02-29", 55, 1)
        let m = try XCTUnwrap(StressModel(days: prior + [latest], stored: []))
        XCTAssertEqual(m.score, 1.5)
        let partial = StressModel(days: prior + [row(latest.day, 55, nil)], stored: [])
        XCTAssertEqual(partial?.score, 1.5)
        XCTAssertNil(StressModel(days: prior + [row(latest.day, nil, 61)], stored: []))
    }

    func testFutureOrImpossibleDaysCannotReplaceTheMorningOrEnterItsHistory() throws {
        let prior = [row("2024-02-27", 54, 60), row("2024-02-28", 56, 62)]
        let rows = prior + [row("2024-02-29", 55, 61), row("2024-02-30", 90, 2), row("9999-12-31", 120, 1)]
        let m = try XCTUnwrap(StressModel(days: rows, stored: [("9999-12-31", 3)]))
        XCTAssertEqual(m.dayKey, "2024-02-29")
        XCTAssertFalse(m.usingStored)
        XCTAssertEqual(m.fullTrend.count, 3)
        XCTAssertEqual(m.score, 1.5)
    }

    @MainActor
    func testPinnedCardCarriesTheFractionAndTheDate() {
        let reading = MorningStressReadout(dayKey: "2024-02-29", score: 1.5)
        XCTAssertEqual(reading.text, "1.5")
        XCTAssertEqual(reading.subtitle(for: "2024-02-29", fallback: "usual"), "usual")
        XCTAssertNotEqual(reading.subtitle(for: "2024-03-01", fallback: "usual"), "usual")
        XCTAssertEqual(MorningStressReadout(dayKey: reading.dayKey, score: 0).text, "0.0")
        XCTAssertEqual(MorningStressReadout(dayKey: reading.dayKey, score: 2.25).text, "2.3")
    }

    func testLabelsDoNotDiagnoseOrPrescribeTraining() {
        for band in [StressBand.low, .medium, .high] {
            for delta in [-2.0, 0, 2] {
                let text = StressMath.explanation(band: band, rhrDelta: delta, hrvDelta: -delta,
                                                  usingStored: false).lowercased()
                for advice in ["nothing alarming", "push", "prioritise", "overreach", "great day", "effort light"] {
                    XCTAssertFalse(text.contains(advice))
                }
            }
        }
        let a = StressMath.explanation(band: .high, rhrDelta: nil, hrvDelta: nil, usingStored: true)
        let b = StressMath.explanation(band: .high, rhrDelta: 9, hrvDelta: -12, usingStored: true)
        XCTAssertEqual(a, b, "A saved value alone cannot reveal which signals produced it.")
    }
}
