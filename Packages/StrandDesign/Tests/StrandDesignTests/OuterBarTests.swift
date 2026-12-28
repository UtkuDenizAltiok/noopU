#if !os(watchOS)
import XCTest
@testable import StrandDesign

final class OuterBarTests: XCTestCase {
    private func points(_ offsets: [Double]) -> [TrendPoint] {
        offsets.map { TrendPoint(date: Date(timeIntervalSinceReferenceDate: $0), value: 7) }
    }

    func testCompleteBarsAtBothEdges() throws {
        for count in [2, 7, 30, 90] {
            let data = points((0..<count).map { Double($0) * 86_400 })
            let chart = TrendChart(points: data.reversed(), showsBars: true)
            let range = try XCTUnwrap(chart.barDomain)
            let step = range.upperBound.timeIntervalSince(range.lowerBound) / Double(count)
            XCTAssertEqual(step, 86_400)
            XCTAssertEqual(data[0].date.timeIntervalSince(range.lowerBound), step / 2)
            XCTAssertEqual(range.upperBound.timeIntervalSince(data[count - 1].date), step / 2)
        }
    }

    func testEmptySingleAndIrregularWindows() throws {
        XCTAssertNil(TrendChart(points: [], showsBars: true).barDomain)
        let single = try XCTUnwrap(TrendChart(points: points([0]), showsBars: true).barDomain)
        XCTAssertEqual(single.upperBound.timeIntervalSince(single.lowerBound), 86_400)
        let dates = points([0, 82_800, 169_200, 342_000])
        let span = try XCTUnwrap(TrendChart(points: dates, showsBars: true).barDomain)
        XCTAssertEqual(span.lowerBound.timeIntervalSinceReferenceDate, -57_000)
        XCTAssertEqual(span.upperBound.timeIntervalSinceReferenceDate, 399_000)
    }

    func testPreserveLineAndWorkoutRanges() {
        let data = points([0, 40, 60])
        XCTAssertNil(TrendChart(points: data).barDomain)
        XCTAssertNil(TrendChart(points: data, showsBars: true, workoutTimeAxis: data[0].date...data[2].date).barDomain)
    }
}
#endif
