import Foundation
import XCTest
@testable import StrandAnalytics

final class WeekReadingTests: XCTestCase {
    func testTwoThousandWeeklyWindowsMatchAndroidAndIntegerCalendar() {
        let (pairs, hash) = weekReadingDigest()
        XCTAssertEqual(pairs, 3994)
        XCTAssertEqual(hash, 0xdab1bd5a11375d96)
    }

    private func days(_ start: Int, _ count: Int, _ value: Double) -> [String: Double] {
        Dictionary(uniqueKeysWithValues: (start..<(start + count)).map { (String(format: "2026-06-%02d", $0), value) })
    }

    func testDailyTargetsAndWeeklySummaryAgree() {
        for scale in [1.0, 0.21] {
            let week = WeeklyDigestEngine.build(byMetric: [.charge: days(8, 6, 50), .effort: days(8, 6, 65)],
                                                anchorDay: "2026-06-14", effortDisplayFactor: scale)
            XCTAssertEqual(week.balance, .balanced)
            XCTAssertFalse(week.balance.sentence.contains("sustainable"))
            XCTAssertFalse(week.balance.sentence.contains("into the red"))
            XCTAssertTrue(week.focalPoints.first?.contains("previous week") == true)
        }
    }

    func testDifferentDaysDoNotPairAndDifferentMetricsDoNotCompare() {
        let sparse = WeeklyDigestEngine.build(byMetric: [.charge: days(8, 3, 20), .effort: days(11, 3, 80)],
                                              anchorDay: "2026-06-14")
        XCTAssertEqual(sparse.balance, .insufficient)
        XCTAssertFalse(sparse.hasComparableReading)
        let disjoint = WeeklyDigestEngine.build(byMetric: [.charge: days(8, 5, 20), .effort: days(1, 5, 80)],
                                                anchorDay: "2026-06-14")
        XCTAssertFalse(disjoint.focalPoints.joined().contains("steady"))
        XCTAssertTrue(disjoint.focalPoints.joined().contains("same reading"))
        let partial = WeeklyDigestEngine.build(byMetric: [.charge: days(8, 5, 20), .effort: days(1, 5, 80),
                                                         .hrv: days(5, 5, 70)], anchorDay: "2026-06-14")
        XCTAssertFalse(partial.focalPoints.joined().contains("steady"))
    }

    func testEffortIsDirectionalAndNeverAValueJudgment() {
        for (current, previous) in [(25.0, 35.0), (35, 25)] {
            let series = days(8, 7, current).merging(days(1, 7, previous), uniquingKeysWith: max)
            let digest = WeeklyDigestEngine.build(byMetric: [.effort: series], anchorDay: "2026-06-14",
                                                   effortDisplayFactor: 0.21)
            let line = digest.focalPoints.joined()
            XCTAssertEqual(digest.summary(.effort)?.wowGoodness, 0)
            XCTAssertTrue(line.contains(current > previous ? "up" : "down"))
            XCTAssertTrue(line.contains(current > previous ? "7.4 vs 5.3" : "5.3 vs 7.4"))
            XCTAssertFalse(line.contains("good sign"))
            XCTAssertFalse(line.contains("worth a look"))
        }
    }

    func testUnfinishedDayIsVisibleButExcludedFromTheDailyRangeCount() {
        var effort = days(8, 7, 65)
        effort["2026-06-11"] = 0
        let data: [WeeklyMetric: [String: Double]] = [
            .charge: days(8, 7, 50), .effort: effort, .hrv: ["2026-06-11": .infinity, "2026-06-10": .nan]
        ]
        let week = WeeklyDigestEngine.build(byMetric: data, anchorDay: "2026-06-11", asOfDay: "2026-06-11")
        XCTAssertEqual(week.daysWithData, 4)
        XCTAssertEqual(week.summary(.effort)?.thisWeek.n, 4)
        XCTAssertEqual(week.summary(.effort)?.thisWeek.mean, 48.75)
        XCTAssertEqual(week.summary(.hrv)?.thisWeek.n, 0)
        XCTAssertEqual(week.training.count, 3)
        XCTAssertEqual(week.training.within, 3)
        XCTAssertEqual(week.balance, .balanced)
        let previous = WeeklyDigestEngine.build(byMetric: data, anchorDay: "2026-06-08", asOfDay: "2026-06-15")
        XCTAssertEqual(previous.training.count, 7)
        XCTAssertEqual(previous.training.below, 1)
        XCTAssertEqual(previous.training.within, 6)
    }

    func testInvalidDaysOrScoresCannotCreateAWeek() {
        let bogus = ["2026-06-08": -1.0, "2026-06-09": 101.0, "2026-06-11x": 10.0, "2026-06-12": 0.0]
        let digest = WeeklyDigestEngine.build(byMetric: [.charge: bogus, .effort: bogus, .rest: bogus],
                                               anchorDay: "2026-06-14")
        XCTAssertEqual(digest.daysWithData, 1)
        XCTAssertEqual(digest.summary(.effort)?.thisWeek.mean, 0)
        XCTAssertEqual(digest.balance, .insufficient)
    }
}

/// Mirror WeekReadingTest.kt. The reference uses integer hundredths and an independent calendar.
private func weekReadingDigest() -> (Int, UInt64) {
    var state: UInt64 = 13
    var digest: UInt64 = 0
    var pairs = 0
    func feed(_ value: Int) { digest = digest &* 31 &+ UInt64(value) }
    // Tiny tolerance in the comparison only. Exact means differ by >= 1/28 of a hundredth.
    func compareMean(_ value: Double) { feed(Int(value * 100 + 0.5000001)) }
    for trial in 0..<2000 {
        let end = WeeklyDigestEngine.addDays("2026-06-14", -(trial % 160) * 7)
        let start = WeeklyDigestEngine.addDays(end, -6)
        let through = WeeklyDigestEngine.addDays(start, trial % 10)
        var series = [WeeklyMetric: [String: Double]]()
        let dates = (-35...6).map { WeeklyDigestEngine.addDays(start, $0) }
        for (index, metric) in WeeklyMetric.allCases.enumerated() {
            var data: [String: Double] = [:]
            for date in dates {
                state = (state * 1_664_525 + 1_013_904_223) & 0xffff_ffff
                if Int(state % 7) < trial % 5 { continue }
                let amount = (state % 17 == 0 ? 0 : Int(state % 10001)) + (index > 2 ? 100 : 0)
                data[date] = Double(amount) / 100
            }
            series[metric] = data
        }
        let week = WeeklyDigestEngine.build(byMetric: series, anchorDay: end,
                                            effortDisplayFactor: trial % 2 == 0 ? 0.21 : 1, asOfDay: through)
        pairs += week.training.count
        feed(week.daysWithData)
        feed(week.training.above)
        feed(week.training.below)
        feed(week.training.within)
        for item in week.metrics {
            feed(item.thisWeek.n)
            compareMean(item.thisWeek.mean)
            feed(item.weekOverWeek.previous.n)
            compareMean(item.weekOverWeek.previous.mean)
            feed(item.baselineMean == nil ? 0 : 1)
            compareMean(item.baselineMean ?? 0)
        }
    }
    return (pairs, digest)
}
