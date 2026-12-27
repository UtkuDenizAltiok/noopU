import XCTest
@testable import StrandAnalytics
import WhoopProtocol

final class HRZonesTests: XCTestCase {

    func testTanakaMaxHR() {
        XCTAssertEqual(HRZones.tanakaMaxHR(age: 30), 187.0, accuracy: 1e-9)
        XCTAssertEqual(HRZones.tanakaMaxHR(age: 40), 180.0, accuracy: 1e-9)
    }

    func testZonesFromAge() {
        let zs = HRZones.zones(age: 30)
        XCTAssertEqual(zs.source, "tanaka")
        XCTAssertEqual(zs.maxHR, 187.0, accuracy: 1e-9)
        XCTAssertEqual(zs.zones.count, 5)
        // Zone 1 lower = 50% of 187 = 93.5; Zone 5 upper = 187.
        XCTAssertEqual(zs.zones[0].lower, 93.5, accuracy: 1e-9)
        XCTAssertEqual(zs.zones[4].upper, 187.0, accuracy: 1e-9)
    }

    func testManualOverride() {
        let zs = HRZones.zones(age: 30, maxHROverride: 200)
        XCTAssertEqual(zs.source, "manual")
        XCTAssertEqual(zs.maxHR, 200.0, accuracy: 1e-9)
        XCTAssertEqual(zs.zones[0].lower, 100.0, accuracy: 1e-9)  // 50% of 200
    }

    func testZonesPartitionContiguously() {
        // Each zone's upper edge must equal the next zone's lower edge (no gaps/overlap).
        let zs = HRZones.zones(maxHR: 200)
        for i in 0..<4 {
            XCTAssertEqual(zs.zones[i].upper, zs.zones[i + 1].lower, accuracy: 1e-9)
        }
    }

    func testZoneNumberForBPM() {
        let zs = HRZones.zones(maxHR: 200)  // edges: 100,120,140,160,180,200
        XCTAssertEqual(zs.zoneNumber(forBPM: 90), 0)    // below zone 1
        XCTAssertEqual(zs.zoneNumber(forBPM: 100), 1)   // zone 1 lower edge
        XCTAssertEqual(zs.zoneNumber(forBPM: 119), 1)
        XCTAssertEqual(zs.zoneNumber(forBPM: 120), 2)
        XCTAssertEqual(zs.zoneNumber(forBPM: 150), 3)
        XCTAssertEqual(zs.zoneNumber(forBPM: 170), 4)
        XCTAssertEqual(zs.zoneNumber(forBPM: 185), 5)
        XCTAssertEqual(zs.zoneNumber(forBPM: 200), 5)   // top edge inclusive
        XCTAssertEqual(zs.zoneNumber(forBPM: 250), 5)   // above max still z5
    }

    func testCustomBPMBoundariesReplacePercentageEdges() {
        let zs = HRZones.zones(maxHR: 200, customLowerBounds: [95, 118, 142, 168, 184])
        XCTAssertEqual(zs.source, "custom")
        XCTAssertEqual(zs.zones.map(\.lower), [95, 118, 142, 168, 184])
        XCTAssertEqual(zs.zoneNumber(forBPM: 117), 1)
        XCTAssertEqual(zs.zoneNumber(forBPM: 118), 2)
        XCTAssertEqual(zs.zoneNumber(forBPM: 167), 3)
        XCTAssertEqual(zs.zoneNumber(forBPM: 168), 4)
        XCTAssertEqual(zs.zoneNumber(forBPM: 184), 5)
        XCTAssertEqual(zs.zoneNumber(forBPM: 230), 5)
    }

    func testInvalidCustomBoundariesFallBackToDefaults() {
        let zs = HRZones.zones(maxHR: 200, customLowerBounds: [100, 120, 120, 160, 180])
        XCTAssertEqual(zs.source, "manual")
        XCTAssertEqual(zs.zones.map(\.lower), [100, 120, 140, 160, 180])
    }

    func testDefaultEditorBoundsPreserveIntegerClassification() {
        XCTAssertEqual(HRZones.defaultLowerBounds(maxHR: 187), [94, 113, 131, 150, 169])
    }

    func testTimeInZoneAccountsForAllTime() {
        let zs = HRZones.zones(maxHR: 200)  // edges 100/120/140/160/180/200
        // 1 Hz samples: 3 in z1 (110), 2 in z3 (150), 1 below (90).
        let hr = [
            HRSample(ts: 0, bpm: 110),
            HRSample(ts: 1, bpm: 110),
            HRSample(ts: 2, bpm: 110),
            HRSample(ts: 3, bpm: 150),
            HRSample(ts: 4, bpm: 150),
            HRSample(ts: 5, bpm: 90),
        ]
        let tiz = HRZones.timeInZone(hr, zoneSet: zs)
        // Each of the first 5 samples holds 1 s; tail (90 bpm) gets median gap (1 s).
        XCTAssertEqual(tiz.seconds(inZone: 1), 3.0, accuracy: 1e-9)
        XCTAssertEqual(tiz.seconds(inZone: 3), 2.0, accuracy: 1e-9)
        XCTAssertEqual(tiz.belowZone1, 1.0, accuracy: 1e-9)
        XCTAssertEqual(tiz.seconds(inZone: 2), 0.0, accuracy: 1e-9)
        XCTAssertEqual(tiz.total, 6.0, accuracy: 1e-9)
    }

    func testTimeInZoneEmpty() {
        let zs = HRZones.zones(maxHR: 200)
        let tiz = HRZones.timeInZone([], zoneSet: zs)
        XCTAssertEqual(tiz.total, 0.0)
    }

    func testTimeInZoneSortsDefensively() {
        let zs = HRZones.zones(maxHR: 200)
        // Out-of-order, evenly-spaced (1 s) input must sort then partition correctly:
        // ts 0,1,2 at 110 bpm (zone 1) → 3 s in zone 1 (each holds 1 s incl. the tail).
        let hr = [
            HRSample(ts: 2, bpm: 110),
            HRSample(ts: 0, bpm: 110),
            HRSample(ts: 1, bpm: 110),
        ]
        let tiz = HRZones.timeInZone(hr, zoneSet: zs)
        XCTAssertEqual(tiz.seconds(inZone: 1), 3.0, accuracy: 1e-9)
        XCTAssertEqual(tiz.total, 3.0, accuracy: 1e-9)  // all time accounted for
    }

    func testTimeInZoneCapsHugePositiveGap() {
        let zs = HRZones.zones(maxHR: 200)
        // Three 1 Hz zone-1 samples (median gap 1 s), then one sample an HOUR later. The 3600 s
        // gap before the last sample must be capped at the median (1 s) — as the comment promises —
        // not credited in full, so one wear gap / sparse stretch can't blow up a bucket.
        let hr = [
            HRSample(ts: 0, bpm: 110),
            HRSample(ts: 1, bpm: 110),
            HRSample(ts: 2, bpm: 110),
            HRSample(ts: 3602, bpm: 110),
        ]
        let tiz = HRZones.timeInZone(hr, zoneSet: zs)
        XCTAssertLessThan(tiz.total, 10.0,
                          "a huge inter-sample gap must be capped at the median, not credited in full")
        XCTAssertEqual(tiz.seconds(inZone: 1), tiz.total, accuracy: 1e-9)  // all of it is zone 1
    }
}

extension HRZonesTests {
    func testRealClockClipsDuplicatesEndAndLeadingTail() {
        let zones = HRZones.zones(maxHR: 200)
        let samples = [(-1, 191), (90, 191), (0, 111), (0, 191), (30, 141), (60, 128)]
            .map { HRSample(ts: $0.0, bpm: $0.1) }
        let t = HRZones.timeInZone(samples, zoneSet: zones, from: 0, until: 69)
        XCTAssertEqual(t.seconds, [30, 9, 30, 0, 0])
        XCTAssertEqual(t.total, 69)
        XCTAssertEqual(HRZones.timeInZone(samples, zoneSet: zones, from: 60, until: 60).total, 0)
        XCTAssertEqual(HRZones.timeInZone([HRSample(ts: 0, bpm: 0)], zoneSet: zones).total, 0)
    }

    func testSustainedCadenceChangesInEitherDirectionAndSoloGaps() {
        let zones = HRZones.zones(maxHR: 200)
        func split(_ samples: [(Int, Int)], _ end: Int) -> [Double] {
            HRZones.timeInZone(samples.map { HRSample(ts: $0.0, bpm: $0.1) },
                               zoneSet: zones, from: 0, until: end).seconds
        }
        let fast = (0..<120).map { ($0, 111) }
        let slow = (0..<4).map { ($0 * 30, 185) }
        XCTAssertEqual(split(fast + slow.map { ($0.0 + 120, $0.1) }, 240), [120, 0, 0, 0, 120])
        XCTAssertEqual(split(slow + fast.map { ($0.0 + 120, $0.1) }, 240), [120, 0, 0, 0, 120])
        XCTAssertEqual(split(fast + [(149, 185)], 180), [120, 0, 0, 0, 1])
        XCTAssertEqual(split([(0, 111), (240, 185)], 600), [1, 0, 0, 0, 1])
        XCTAssertEqual(split(slow + [(150, 111), (180, 111), (210, 111)], 240), [90, 0, 0, 0, 120])
    }

    func testMissingSecondsCannotOwnTimeBeforeOrAfterTheWorkout() {
        let zones = HRZones.zones(maxHR: 200)
        let samples = [Int.max - 1, Int.min, 1, 0, 29].map { HRSample(ts: $0, bpm: 95) }
        let t = HRZones.timeInZone(samples, zoneSet: zones, from: .min, until: .max)
        XCTAssertEqual(t.belowZone1, 5)
        XCTAssertEqual(t.seconds, [0, 0, 0, 0, 0])
    }
}

extension HRZonesTests {
    func testLongRecordingCarriesSlowAndFastIntervalsAcrossPages() async throws {
        let zones = HRZones.zones(maxHR: 200)
        let fast = (0..<8190).map { HRSample(ts: $0, bpm: 111) }
        let slow = (0..<10).map { HRSample(ts: 8190 + $0 * 30, bpm: 190) }
        let more = (8490..<112000).map { HRSample(ts: $0, bpm: 149) }
        let all = fast + slow + more
        var cursor = 0, calls = 0
        let time = await HRZones.workoutTimeInZone(from: 0, until: 112000, zoneSet: zones) { first, last, limit in
            XCTAssertEqual(last, 111999)
            XCTAssertEqual(first, cursor == 0 ? 0 : all[cursor - 1].ts + 1)
            calls += 1
            // A multi-source union can exceed a single owner's limit.
            let page = Array(all[cursor...].prefix(limit + 12))
            cursor += min(limit, page.count)
            return page
        }
        XCTAssertGreaterThan(calls, 1)
        XCTAssertEqual(time?.seconds, [8190, 0, 103510, 0, 300])
        XCTAssertEqual(time?.total, 112000)
        XCTAssertEqual(time, HRZones.timeInZone(all, zoneSet: zones, from: 0, until: 112000))
    }

    func testFailedPageCannotLeavePartialTimeOnScreen() async {
        let time = await HRZones.workoutTimeInZone(from: 0, until: 86400, zoneSet: HRZones.zones(maxHR: 200)) {
            first, _, limit in
            first == 0 ? (0..<limit).map { HRSample(ts: $0, bpm: 125) } : nil
        }
        XCTAssertNil(time)
    }
}

extension HRZonesTests {
    func testZoneClockMatchesOptimizedReplayAcross4096MixedCadences() {
        var digest: UInt64 = 14_695_981_039_346_656_037
        for seed in 0..<4096 {
            var samples = [HRSample]()
            var ts = -3
            for j in 0..<61 {
                let bpm = (seed * 17 + 61 * j) % 192 + 40
                samples.append(HRSample(ts: ts, bpm: bpm))
                if (seed + j) % 17 == 0 { samples.append(HRSample(ts: ts, bpm: 155)) }
                let group = (seed / 17 + j / 15) % 8
                let cadence = [1, 2, 5, 30, 29, 60, 1, 15][group]
                ts += (j + seed) % 19 == 0 ? 180 : cadence
            }
            if seed % 3 == 0 { samples.reverse() }
            let end = ts - seed % 71
            let zones = HRZones.zones(maxHR: Double(152 + seed % 54))
            let t = HRZones.timeInZone(samples, zoneSet: zones, from: 0, until: end)
            XCTAssertTrue(t.total <= Double(end) && t.total >= 0)
            if seed == 0 { XCTAssertEqual([t.belowZone1] + t.seconds, [115, 35, 39, 7, 72, 330]) }
            if seed == 2 { XCTAssertEqual([t.belowZone1] + t.seconds, [109, 41, 71, 64, 35, 274]) }
            for bin in [t.belowZone1] + t.seconds {
                digest = (digest ^ bin.bitPattern) &* 1_099_511_628_211
            }
        }
        XCTAssertEqual(digest, 11_065_511_869_521_961_765)
    }
}

extension HRZonesTests {
    func testWorkoutEffortMatchesBothFullEquationsAndRequiresRealCoverage() async {
        for method in [StrainScorer.Method.edwards, .banister] {
            let trace = (0..<10_800).map { HRSample(ts: $0, bpm: $0 < 8_000 ? 81 : 167) }
            let filled = await StrainScorer.workoutStrain(from: 0, until: 10_800, maxHR: 190, method: method) {
                first, last, limit in Array(trace[first...last].prefix(limit))
            }
            let expected = StrainScorer.strain(trace, maxHR: 190, method: method)
            XCTAssertNotNil(filled)
            XCTAssertEqual(filled, expected)
            let thin = await StrainScorer.workoutStrain(from: 0, until: 3600, maxHR: 190, method: method) { _, _, _ in
                (0..<100).map { HRSample(ts: $0 + ($0 < 50 ? 0 : 2800), bpm: 183) }
            }
            XCTAssertNil(thin)
            let broken = await StrainScorer.workoutStrain(from: 0, until: 10_800, maxHR: 190, method: method) {
                first, _, limit in first == 0 ? Array(trace.prefix(limit)) : nil
            }
            XCTAssertNil(broken)
        }
    }

    func testWorkoutFillsMatch3072OptimizedClockReplays() async {
        var hash: UInt64 = 14_695_981_039_346_656_037
        for seed in 0..<3072 {
            let step = [1, 5, 10, 30][seed % 4]
            let n = 590 / step + (seed / 4) % 40
            let samples = (0..<n).map { i -> HRSample in
                let hole = seed % 7 == 0 && i >= n / 2 ? 127 : 0
                let bpm = (i * 17 + seed * 31) % 136 + 60
                return HRSample(ts: i * step + hole, bpm: bpm)
            }
            let end = samples.last!.ts + step
            let method: StrainScorer.Method = seed % 3 == 0 ? .banister : .edwards
            let score = await StrainScorer.workoutStrain(
                from: 0, until: end, maxHR: Double(165 + seed % 41),
                restingHR: Double(49 + seed % 16), method: method, sex: seed % 5 == 0 ? "female" : "male"
            ) { _, _, _ in samples }
            if seed == 0 { XCTAssertNil(score) }
            if seed == 6 { XCTAssertEqual(score, 34.98) }
            if seed == 57 { XCTAssertEqual(score, 34.6) }
            hash = (hash ^ (score ?? -1).bitPattern) &* 1_099_511_628_211
        }
        XCTAssertEqual(hash, 3_130_016_022_618_136_977)
    }
}
