import XCTest
@testable import Strand

/// The displayed activity period counts local dates, including a date whose first hour is missing.
final class WorkoutCalendarTests: XCTestCase {
    func testSkippedMidnightDoesNotMoveTheEdgesByAnHour() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "America/Santiago"))
        func local(_ day: Int, _ hour: Int) throws -> Date {
            try XCTUnwrap(calendar.date(from: DateComponents(year: 2024, month: 9, day: day, hour: hour)))
        }
        let week = try XCTUnwrap(SimpleWorkoutRules.window(days: 7, now: local(8, 12), calendar: calendar))
        XCTAssertEqual(week.lowerBound, Int(try local(2, 0).timeIntervalSince1970))
        XCTAssertEqual(week.upperBound, Int(try local(9, 0).timeIntervalSince1970))
        XCTAssertTrue(week.contains(Int(try local(2, 0).timeIntervalSince1970) + 900))
        XCTAssertFalse(week.contains(Int(try local(9, 0).timeIntervalSince1970) + 900))
    }

    func testSparseLogsWidenWithoutShiftingTheEndOfThePeriod() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(secondsFromGMT: 0))
        let midnight = 1_704_067_200
        let now = Date(timeIntervalSince1970: Double(midnight + 43_200))
        let dates = WorkoutCalendar(now: now, calendar: calendar)
        let options = [7, 30, 90, 365]
        let old = midnight - 500 * 86_400, recent = midnight - 6 * 86_400
        let month = midnight - 26 * 86_400, tomorrow = midnight + 86_400
        let rows = [month, old, tomorrow, recent, recent - 1]
        let week = dates.select(rows, choices: options, start: { $0 })
        XCTAssertEqual(week.days, 7)
        XCTAssertEqual(week.rows, [recent])
        let first = dates.select(rows, choices: options, needsTwo: true, start: { $0 })
        XCTAssertEqual(first.days, 30)
        XCTAssertEqual(first.rows, [month, recent, recent - 1])
        let stale = dates.select([old, old - 3600], choices: options, start: { $0 })
        XCTAssertNil(stale.days)
        XCTAssertEqual(stale.rows.count, 2)
        let narrowed = dates.select([month, old], choices: options, start: { $0 })
        XCTAssertEqual(narrowed.days, 30)
        XCTAssertEqual(narrowed.rows, [month])
        let duplicate = dates.select([recent, recent], choices: options, needsTwo: true, start: { $0 })
        XCTAssertEqual(duplicate.days, 7)
        XCTAssertNil(dates.window(days: 0))
        XCTAssertNil(dates.window(days: -1))
    }

    func testEightZonesAcrossLeapAndCommonYears() {
        let (count, digest) = workoutDatesDigest()
        XCTAssertEqual(count, 29_240)
        XCTAssertEqual(digest, 0x403b812391c6b920)
    }
}

private func workoutDatesDigest() -> (Int, UInt64) {
    var count = 0, hash = UInt64(0)
    for id in ["UTC", "America/New_York", "Europe/Berlin", "America/Santiago",
               "Australia/Lord_Howe", "Pacific/Kiritimati", "Asia/Kathmandu", "Europe/Istanbul"] {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: id)!
        let first = calendar.date(from: DateComponents(year: 2024, month: 1, day: 1, hour: 12))!
        for offset in 0..<731 {
            let now = calendar.date(byAdding: .day, value: offset, to: first)!
            let dates = WorkoutCalendar(now: now, calendar: calendar)
            for days in [7, 30, 90, 180, 365] {
                let window = dates.window(days: days)!
                hash = hash &* 31 &+ UInt64(window.lowerBound)
                hash = hash &* 31 &+ UInt64(window.upperBound)
                count += 1
            }
        }
    }
    return (count, hash)
}
