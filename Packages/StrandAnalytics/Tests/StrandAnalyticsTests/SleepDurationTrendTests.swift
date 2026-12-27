import XCTest
@testable import StrandAnalytics

/// Compare the chart with independent calendar arithmetic and the Kotlin port on the same input.
final class SleepDurationTrendTests: XCTestCase {
    func testSparseUnorderedWindowsAndCorrections() {
        let (count, fingerprint) = durationDigest()
        XCTAssertEqual(count, 86457)
        XCTAssertEqual(fingerprint, 0x678c47949d1196b4)
    }

    func testRoundingAppliesOnlyOnceToTheOriginalMinutes() {
        XCTAssertEqual(SleepDurationTrend.decimalHours(minutes: 3), 0.1)
        XCTAssertEqual(SleepDurationTrend.decimalHours(minutes: -3), -0.1)
        XCTAssertEqual(SleepDurationTrend.decimalHours(minutes: 423), 7.1)
        XCTAssertEqual(SleepDurationTrend.decimalHours(minutes: 423.nextDown), 7.0)
        XCTAssertEqual(SleepDurationTrend.decimalHours(minutes: 423.nextUp), 7.1)
    }
}

private func durationDigest() -> (Int, UInt64) {
    var state = UInt32(42), hash = UInt64(0)
    func draw() -> Int {
        state = state &* 1_664_525 &+ 1_013_904_223
        return Int(state >> 8)
    }
    func feed(_ value: Int) { hash = hash &* 31 &+ UInt64(value) }
    func two(_ n: Int) -> String { n < 10 ? "0\(n)" : String(n) }
    let keys = (0..<93).map { "2024-0\($0 / 31 + 1)-\(two($0 % 31 + 1))" } + ["2024-1-2", "2024-00-08", "n/a"]
    var count = 0
    for iteration in 0..<4096 {
        let through = "2024-03-\(two(iteration % 28 + 1))"
        var rows: [(String, Double?)] = []
        for _ in 0..<(iteration % 136) {
            let date = keys[draw() % keys.count]
            let n = draw() % 900
            let minutes: Double?
            switch n % 10 {
            case 0: minutes = nil
            case 1: minutes = .nan
            case 2: minutes = .infinity
            case 3: minutes = -1
            default: minutes = Double(n)
            }
            rows.append((date, minutes))
        }
        if iteration % 2 == 0 { rows.sort { $0.0 < $1.0 } }
        let found = SleepDurationTrend.recorded(in: rows, through: through, day: { $0.0 }, minutes: { $0.1 })
        feed(found.count)
        count += found.count
        for item in found {
            for byte in item.day.utf8 { feed(Int(byte)) }
            feed(Int(item.minutes))
            feed(Int((SleepDurationTrend.decimalHours(minutes: item.minutes) * 10).rounded()))
        }
    }
    return (count, hash)
}
