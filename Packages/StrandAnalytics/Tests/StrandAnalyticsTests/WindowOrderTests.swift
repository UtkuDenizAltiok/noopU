import XCTest
import WhoopProtocol
import StrandAnalytics

/// The step and HRV outputs use the 448 implementation as their reference. Pin the full integer counts
/// and Double bit patterns including unavailable readings and order within a second.
final class WindowOrderTests: XCTestCase {
    func testDistantSegmentsDoNotAdvanceThroughEmptyTimeOrOverflow() {
        let early = (0..<300).map { RRInterval(ts: Int.min + $0, rrMs: 1000 + $0 % 4 * 10) }
        let late = (0..<300).map { RRInterval(ts: Int.max - 299 + $0, rrMs: 1000 + $0 % 4 * 10) }
        XCTAssertEqual(HRVAnalyzer.sdnnIndex(early + late, segmentSec: 512),
                       HRVAnalyzer.sdnnIndex(early, segmentSec: 512))
        XCTAssertNotNil(HRVAnalyzer.sdnnIndex(late))
        XCTAssertNil(HRVAnalyzer.sdnnIndex(late, segmentSec: 0))
    }

    func testWindowOrderFixture() {
        XCTAssertEqual(windowOrderDigest(), "3721/9223cd978b8f4ce1")
    }
}

private func windowOrderDigest() -> String {
    var hash: UInt64 = 14695981039346656037
    var valid = 0
    for seed in 0..<4096 {
        var rr: [RRInterval] = []
        var steps: [StepSample] = []
        let n = (seed * 53) % 249
        let start = 1_762_080_000 + seed * 79
        let width = [30, 60, 127, 300][seed % 4]
        for i in 0..<n {
            let r = (i * 31 + seed * 13) % 97
            let gap = i >= n / 2 && seed % 7 == 0 ? 977 : 0
            let t = start + i + gap - (seed % 3 == 0 && i % 13 == 5 ? 1 : 0)
            let ms = (seed % 5 == 0 && r < 5) ? 270 : 930 + r
            rr.append(RRInterval(ts: t, rrMs: ms))
            let activity = seed % 4 == 0 || r == 5 ? nil : r % 4
            let count = (65500 + i * (1 + seed % 5) + (r == 0 ? 600 : 0)) & 65535
            steps.append(StepSample(ts: t, counter: count, activityClass: activity))
        }
        if seed % 4 == 1 { steps.reverse(); rr.reverse() }
        if seed % 4 == 2 && n > 4 {
            steps.swapAt(n / 2, 1)
            rr.swapAt(n / 2, 1)
        }
        let ordinary = StepsCounter.stepsInWindow(steps)
        let cycle = SleepAwareStepCounter.count(steps, sleepSessions: [])
        let spread = HRVAnalyzer.sdnnIndex(rr, segmentSec: width)
        if spread != nil { valid += 1 }
        let before = seed % 3 == 0 ? nil : steps.first
        let span = PhysiologicalSteps.OwnerCoverage(owner: "a", onset: start, endExclusive: start + n, priority: 1)
        let edges = PhysiologicalSteps.counterEdges(predecessor: before, coverage: seed % 5 == 0 ? [] : [span])
        for byte in edges.utf8 { hash = (hash ^ UInt64(byte)) &* 1099511628211 }
        for value in [ordinary ?? -1, cycle.totalTicks, cycle.rejectedActivityClassTicks, cycle.rejectedImplausibleTicks] {
            hash = (hash ^ UInt64(bitPattern: Int64(value))) &* 1099511628211
        }
        hash = (hash ^ (spread?.bitPattern ?? UInt64.max)) &* 1099511628211
    }
    return "\(valid)/" + String(hash, radix: 16)
}
