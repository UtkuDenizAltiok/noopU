import Foundation
import XCTest
@testable import StrandAnalytics
import WhoopStore

final class ReadinessTrainingLoadTests: XCTestCase {
    private func metric(day: Int, strain: Double?, hrv: Double? = 60, rhr: Int? = 52, month: Int = 1) -> DailyMetric {
        DailyMetric(
            day: String(format: "2026-%02d-%02d", month, day),
            totalSleepMin: nil, efficiency: nil, deepMin: nil, remMin: nil, lightMin: nil,
            disturbances: nil, restingHr: rhr, avgHrv: hrv, recovery: nil, strain: strain,
            exerciseCount: nil, spo2Pct: nil, skinTempDevC: nil, respRateBpm: 14
        )
    }

    func testPairedAPILeavesExistingReadinessExactlyUnchanged() {
        let days = (1...28).map { day in
            metric(day: day, strain: day <= 21 ? 5 : 15,
                   hrv: day.isMultiple(of: 2) ? 62 : 58,
                   rhr: day.isMultiple(of: 2) ? 54 : 50)
        }

        let existing = ReadinessEngine.evaluate(days: days)
        let paired = ReadinessEngine.evaluateWithTrainingLoad(days: days)

        XCTAssertEqual(paired.readiness, existing)
        XCTAssertTrue(paired.trainingLoad.isAvailable)
        XCTAssertEqual(paired.trainingLoad.state, .building)
        XCTAssertNotNil(paired.trainingLoad.ctl)
        XCTAssertNotNil(paired.trainingLoad.atl)
        XCTAssertNotNil(paired.trainingLoad.tsb)
    }

    func testExistingAcwrAndMonotonyRemainOwnedByReadiness() {
        let days = (1...28).map { day in
            metric(day: day, strain: day <= 21 ? 5 : Double(12 + day % 3))
        }
        let paired = ReadinessEngine.evaluateWithTrainingLoad(days: days)

        XCTAssertNotNil(paired.readiness.acwr)
        XCTAssertNotNil(paired.readiness.monotony)
        XCTAssertTrue(paired.trainingLoad.isAvailable)
        XCTAssertEqual(paired.trainingLoad.endDay, "2026-01-28")
    }

    func testMissingLoadBreaksTrainingModelWithoutSuppressingReadiness() {
        var days = (1...28).map { metric(day: $0, strain: 10) }
        // An unobserved load is not a zero-load rest day. It breaks the model's contiguous suffix, while
        // the existing Readiness engine can still synthesize its other signals from the same history.
        days[20] = metric(day: 21, strain: nil)

        let paired = ReadinessEngine.evaluateWithTrainingLoad(days: days)
        XCTAssertNotEqual(paired.readiness.level, .insufficient)
        XCTAssertEqual(paired.trainingLoad.state, .unavailable)
        XCTAssertEqual(paired.trainingLoad.unavailableReason, .notEnoughContiguousDays)
        XCTAssertEqual(paired.trainingLoad.contiguousDays, 7)
    }

    func testExplicitMissingTodayFailsClosedForBothAnalyses() {
        let days = (1...28).map { metric(day: $0, strain: 10) }
        let paired = ReadinessEngine.evaluateWithTrainingLoad(days: days, today: "2026-02-01")

        XCTAssertEqual(paired.readiness.level, .insufficient)
        XCTAssertEqual(paired.trainingLoad.state, .unavailable)
        XCTAssertEqual(paired.trainingLoad.unavailableReason, .missingTargetDay)
    }

    func testExplicitTodayIgnoresFutureTrainingRows() {
        let days = (1...28).map { day in metric(day: day, strain: day <= 20 ? 10 : 100) }
        let paired = ReadinessEngine.evaluateWithTrainingLoad(days: days, today: "2026-01-20")

        XCTAssertEqual(paired.readiness, ReadinessEngine.evaluate(days: Array(days.prefix(20))))
        XCTAssertEqual(paired.readiness.acwr, 1)
        XCTAssertEqual(paired.trainingLoad.endDay, "2026-01-20")
        XCTAssertEqual(paired.trainingLoad.contiguousDays, 20)
        XCTAssertEqual(paired.trainingLoad.points.last?.load, 10)
    }

    func testObservedCalendarDays() {
        let days = (1...28).map { metric(day: $0, strain: 5) }
        let control = ReadinessEngine.evaluate(days: days)
        XCTAssertEqual(control.level, .balanced)
        XCTAssertEqual(control.acwr, 1)
        XCTAssertEqual(ReadinessEngine.evaluate(days: days.reversed()), control)
        let week = (22...28).map { metric(day: $0, strain: 5, month: 3) }
        XCTAssertNil(ReadinessEngine.evaluate(days: days.prefix(21) + week).acwr)
        let zero = days.dropLast() + [metric(day: 28, strain: 0)]
        XCTAssertEqual(ReadinessEngine.evaluate(days: Array(zero)).acwr ?? -1, 8.0 / 9, accuracy: 1e-12)
        let varied = days.dropLast() + [metric(day: 28, strain: 10)]
        XCTAssertEqual(ReadinessEngine.evaluate(days: Array(varied) + [varied.last!]),
                       ReadinessEngine.evaluate(days: Array(varied)))
    }

    func testConflictingOrMissingLoadsBreakTheWeek() {
        let days = (1...28).map { metric(day: $0, strain: Double($0 % 5)) }
        let hole = days.filter { $0.day != "2026-01-26" }
        for rows in [hole, hole + [metric(day: 26, strain: nil)], days + [metric(day: 26, strain: 10)],
                     hole + [metric(day: 26, strain: -1)]] {
            let read = ReadinessEngine.evaluate(days: rows)
            XCTAssertNil(read.acwr)
            XCTAssertNil(read.monotony)
            XCTAssertEqual(read.level, .balanced)
            XCTAssertEqual(ReadinessEngine.evaluate(days: rows.reversed()), read)
        }
    }

    func testLoadAloneCannotSupplyOvernightEvidence() {
        let days = (1...27).map { metric(day: $0, strain: 5) }
        let missing = metric(day: 28, strain: 5, hrv: nil, rhr: nil)
        let stale = metric(day: 28, strain: 5, month: 3)
        for rows in [days + [missing], days + [stale], days + [metric(day: 28, strain: 5, hrv: 0, rhr: 0)]] {
            let read = ReadinessEngine.evaluate(days: rows)
            XCTAssertEqual(read.level, .insufficient)
            XCTAssertEqual(read.confidence, .calibrating)
        }
    }
}
