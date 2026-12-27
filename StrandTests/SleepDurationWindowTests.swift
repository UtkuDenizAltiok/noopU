import XCTest
import WhoopStore
@testable import Strand

/// The average, the bars and their date labels must describe the same distinct recorded nights.
final class SleepDurationWindowTests: XCTestCase {
    private func night(_ day: String, _ minutes: Double?) -> DailyMetric {
        DailyMetric(day: day, totalSleepMin: minutes, efficiency: 90,
                    deepMin: 80, remMin: 90, lightMin: 200, disturbances: nil,
                    restingHr: nil, avgHrv: nil, recovery: nil, strain: nil,
                    exerciseCount: nil, spo2Pct: nil, skinTempDevC: nil, respRateBpm: nil)
    }

    func testTheThirtyBarsAndTheirMeanExcludeOlderNights() {
        let rows = (1...31).map { night(String(format: "2024-01-%02d", $0), $0 == 1 ? 180 : 480) }
        let data = AsleepDurationData.build(days: rows)
        XCTAssertEqual(data.points.map(\.value), Array(repeating: 8, count: 30))
        XCTAssertEqual(data.typicalTotalMin, 480)
    }

    func testMissingDaysDoNotReplaceRecordedNights() {
        var rows = (1...31).map { night(String(format: "2024-01-%02d", $0), 480) }
        rows += (1...25).map { night(String(format: "2024-02-%02d", $0), nil) }
        rows.append(night("2024-02-26", 420))
        let data = AsleepDurationData.build(days: rows)
        XCTAssertEqual(data.points.count, 30)
        XCTAssertEqual(data.typicalTotalMin, 478)
    }

    func testSortLatestValidCorrectionAndRejectUnusableRows() {
        let data = AsleepDurationData.build(days: [
            night("2024-03-03", 300), night("2024-03-01", 420), night("2024-03-03", 480),
            night("2024-03-03", nil), night("2024-03-04", .infinity), night("2024-03-05", .nan),
            night("2024-02-30", 240), night("2024-03-6", 270), night("9999-12-31", 360),
            night("2024-03-07", -1), night("2024-03-08", 0)
        ])
        XCTAssertEqual(data.points.map(\.value), [7, 8])
        XCTAssertEqual(data.typicalTotalMin, 450)
    }

    func testWakeDateStaysLocalOnBothSidesOfUTCEvenAtClockChanges() throws {
        for id in ["America/Los_Angeles", "Australia/Lord_Howe", "Pacific/Kiritimati"] {
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = try XCTUnwrap(TimeZone(identifier: id))
            for key in ["2024-02-29", "2024-03-10", "2024-04-07", "2024-10-06", "2024-11-03"] {
                let data = AsleepDurationData.build(days: [night(key, 435)], timeZone: calendar.timeZone)
                let dt = try XCTUnwrap(data.points.first?.date)
                let parts = calendar.dateComponents([.year, .month, .day], from: dt)
                XCTAssertEqual([parts.year, parts.month, parts.day].compactMap { $0 },
                               key.split(separator: "-").compactMap { Int($0) }, "\(id) \(key)")
                XCTAssertEqual(data.typicalTotalMin, 435)
            }
        }
    }

    func testNoRecordedNightHasNoAverage() {
        let data = AsleepDurationData.build(days: [night("2024-02-29", nil), night("2024-03-01", 0)])
        XCTAssertTrue(data.points.isEmpty)
        XCTAssertNil(data.typicalTotalMin)
    }
}
