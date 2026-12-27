import XCTest
import WhoopProtocol
@testable import StrandAnalytics

final class HrvObservationTests: XCTestCase {
    // Valid, clipped, same-second, masked, reversed and missing stretches.
    // Folds the exact IEEE bit pattern, including an explicit marker for missing.
    static func observedTrace() -> (Int, UInt64) {
        var count = 0
        var hash: UInt64 = 127
        func put(_ value: UInt64) { hash = (hash &* 1_000_003) &+ value }
        func metric(_ value: Double?) { put(value?.bitPattern ?? UInt64.max) }
        for seed in 0..<16 {
            for n in [0, 1, 19, 20, 21, 40, 81, 120] {
                for gap in [-5, 0, 1, 2, 5, 6, 12, 40] {
                    for drop in [0, 7, 23] {
                        var rows: [RRInterval] = []
                        var t = 80
                        for i in 0..<n {
                            t += i % 11 == 0 ? gap : (i + seed) % 3
                            var v = 810 + (seed * 53 + i * 43) % 108
                            if drop > 0 && (i + seed) % drop == 0 { v = i % 2 == 0 ? 290 : 1540 }
                            rows.append(RRInterval(ts: t, rrMs: v))
                        }
                        let h = HRVAnalyzer.analyze(rows)
                        put(UInt64(h.nInput))
                        put(UInt64(h.nClean))
                        metric(h.rmssd)
                        metric(h.sdnn)
                        metric(h.pnn50)
                        metric(h.meanNN)
                        count += 1
                    }
                }
            }
        }
        return (count, hash)
    }

    func testTimedPairsMatchTheOptimizedOracle() {
        let (count, bits) = Self.observedTrace()
        XCTAssertEqual(count, 3072)
        XCTAssertEqual(bits, 4_112_186_875_927_729_467)
    }

    func testIsolatedReadingsNeverCreateADaytimeBaseline() {
        let hr = (0..<600).map { HRSample(ts: 32_400 + $0, bpm: 65) }
        let rows = (0..<120).map { RRInterval(ts: 32_400 + 30 * $0, rrMs: 810 + ($0 % 2) * 80) }
        let agg = DaytimeStress.dayDaytimeAggregate(hr: hr, rr: rows, tzOffsetSeconds: 0)
        XCTAssertEqual(agg.hr, 65)
        XCTAssertNil(agg.rmssd)
    }

    private func fixture(_ gap: Int) -> [RRInterval] {
        (0..<40).map { i in
            RRInterval(ts: i < 20 ? i : i - 1 + gap, rrMs: i < 20 ? 800 : 900)
        }
    }

    func testMissingBlockHasNoSuccessiveDifferenceOrChangeInBeatSpread() {
        let data = fixture(40)
        let old = HRVAnalyzer.analyze(rawRR: data.map { Double($0.rrMs) })
        let result = HRVAnalyzer.analyze(data)
        XCTAssertEqual(result.nInput, 40)
        XCTAssertEqual(result.nClean, old.nClean)
        XCTAssertEqual(result.meanNN, old.meanNN)
        XCTAssertEqual(result.sdnn, old.sdnn)
        XCTAssertEqual(result.rmssd, 0)
        XCTAssertEqual(result.pnn50, 0)
        XCTAssertGreaterThan(old.rmssd ?? 0, 16)
        let window = SleepStager.sessionHrvWindows(start: 0, end: 300, rr: data, stages: [])
        XCTAssertEqual(window.first?.rmssd, 0)
        XCTAssertEqual(HRVAnalyzer.rollingRmssd(rr: data, windowSec: 120).last?.rmssd, 0)
    }

    func testSameSecondAndShortBatchesKeepTheOrderButReversalsBreakPairs() {
        for gap in [0, 1, 2, 5] {
            let rows = fixture(gap)
            XCTAssertEqual(HRVAnalyzer.analyze(rows), HRVAnalyzer.analyze(rawRR: rows.map { Double($0.rrMs) }))
        }
        for gap in [-4, 6, 90] {
            XCTAssertEqual(HRVAnalyzer.analyze(fixture(gap)).rmssd, 0)
        }
    }

    func testIsolatedBeatsGiveNoPairMetric() {
        let sparse = (0..<40).map { RRInterval(ts: 7 * $0, rrMs: 800 + $0) }
        let r = HRVAnalyzer.analyze(sparse)
        XCTAssertEqual(r.nClean, 40)
        XCTAssertNotNil(r.sdnn)
        XCTAssertNil(r.rmssd)
        XCTAssertNil(r.pnn50)
        XCTAssertNil(SleepStager.sessionHrvWindows(start: 0, end: 300, rr: sparse, stages: []).first?.rmssd)
        XCTAssertTrue(HRVAnalyzer.rollingRmssd(rr: sparse, windowSec: 120).isEmpty)
    }
}
