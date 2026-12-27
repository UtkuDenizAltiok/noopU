import XCTest
import Foundation
import WhoopProtocol
@testable import Strand

/// Pins the durable manual-workout codec (#529): the persist -> rehydrate round-trip that lets a
/// manually-started session survive iOS killing the app mid-session so it can still be ended and saved.
/// Pure + `UserDefaults`-backed, mirroring the Android `ActiveWorkoutPersistenceTest` case for case.
final class ActiveWorkoutPersistenceTests: XCTestCase {

    private func sample(_ ts: Int, _ bpm: Int) -> HRSample { HRSample(ts: ts, bpm: bpm) }

    private func snapshot(
        startSec: Int = 1_700_000_000,
        sport: String = "Tennis",
        samples: [HRSample] = [HRSample(ts: 1_700_000_001, bpm: 120), HRSample(ts: 1_700_000_061, bpm: 145)],
        avgHr: Int = 133,
        peakHr: Int = 145,
        liveStrain: Double = 8.4,
        pausedAtSec: Int? = nil,
        pausedDurationSec: Int? = nil
    ) -> ActiveWorkoutPersistence.Snapshot {
        ActiveWorkoutPersistence.Snapshot(startSec: startSec, sport: sport, samples: samples,
                                          avgHr: avgHr, peakHr: peakHr, liveStrain: liveStrain,
                                          pausedAtSec: pausedAtSec, pausedDurationSec: pausedDurationSec)
    }

    /// A throwaway, isolated defaults suite so the test never touches the real store.
    private func freshDefaults() -> UserDefaults {
        let name = "test.activeWorkout.\(UUID().uuidString)"
        let d = UserDefaults(suiteName: name)!
        d.removePersistentDomain(forName: name)
        return d
    }

    // MARK: - pure codec round-trip

    func testEncodeDecodeRoundTripsEveryField() {
        let original = snapshot(pausedAtSec: 1_700_000_120, pausedDurationSec: 45)
        let decoded = ActiveWorkoutPersistence.decode(ActiveWorkoutPersistence.encode(original))
        XCTAssertEqual(decoded, original)
    }

    func testRoundTripWithNoSamples() {
        // A session that started but hasn't captured a sample yet (strap not streaming) must still
        // persist + rehydrate — otherwise a kill right after Start loses the start time.
        let decoded = ActiveWorkoutPersistence.decode(
            ActiveWorkoutPersistence.encode(snapshot(samples: [], avgHr: 0, peakHr: 0, liveStrain: 0)))
        XCTAssertNotNil(decoded)
        XCTAssertTrue(decoded!.samples.isEmpty)
        XCTAssertEqual(decoded!.startSec, 1_700_000_000)
        XCTAssertEqual(decoded!.sport, "Tennis")
    }

    func testRoundTripSportNameWithSpacesPreserved() {
        let decoded = ActiveWorkoutPersistence.decode(
            ActiveWorkoutPersistence.encode(snapshot(sport: "Traditional Strength Training")))
        XCTAssertEqual(decoded!.sport, "Traditional Strength Training")
    }

    // MARK: - UserDefaults store / load / clear

    func testStoreLoadClearRoundTrip() {
        let defaults = freshDefaults()
        XCTAssertNil(ActiveWorkoutPersistence.load(from: defaults))   // nothing yet
        let snap = snapshot()
        ActiveWorkoutPersistence.store(snap, into: defaults)
        XCTAssertEqual(ActiveWorkoutPersistence.load(from: defaults), snap)
        // Ending the session clears it — a relaunch then rehydrates nothing.
        ActiveWorkoutPersistence.clear(from: defaults)
        XCTAssertNil(ActiveWorkoutPersistence.load(from: defaults))
    }

    func testStoreOverwritesPreviousSnapshot() {
        // Each captured sample re-stores; the latest write wins (mirrors the per-sample persist).
        let defaults = freshDefaults()
        ActiveWorkoutPersistence.store(snapshot(samples: [sample(1_700_000_001, 120)], avgHr: 120, peakHr: 120),
                                       into: defaults)
        let later = snapshot(samples: [sample(1_700_000_001, 120), sample(1_700_000_061, 150)],
                             avgHr: 135, peakHr: 150, liveStrain: 9.1)
        ActiveWorkoutPersistence.store(later, into: defaults)
        XCTAssertEqual(ActiveWorkoutPersistence.load(from: defaults), later)
    }

    // MARK: - honest failure (no revived bogus card)

    func testDecodeNilOrEmptyIsNil() {
        XCTAssertNil(ActiveWorkoutPersistence.decode(nil))
        XCTAssertNil(ActiveWorkoutPersistence.decode(Data()))
    }

    func testDecodeGarbageIsNil() {
        XCTAssertNil(ActiveWorkoutPersistence.decode(Data("not json".utf8)))
        XCTAssertNil(ActiveWorkoutPersistence.decode(Data("{\"unexpected\":1}".utf8)))
    }

    func testDecodeRejectsNonPositiveStart() {
        let bad = snapshot(startSec: 0)
        XCTAssertNil(ActiveWorkoutPersistence.decode(ActiveWorkoutPersistence.encode(bad)))
    }

    // MARK: - bound-checked untrusted samples

    func testDecodeDropsOutOfRangeSamples() {
        // A corrupt blob with a bpm=0, bpm=400, and ts<=0 sample — only the in-range one survives.
        let dirty = snapshot(samples: [
            sample(1_700_000_001, 150),   // good
            sample(1_700_000_002, 0),     // bpm 0 — rejected
            sample(1_700_000_003, 400),   // bpm out of range — rejected
            sample(0, 120),               // ts <= 0 — rejected
        ])
        let decoded = ActiveWorkoutPersistence.decode(ActiveWorkoutPersistence.encode(dirty))
        XCTAssertEqual(decoded?.samples, [sample(1_700_000_001, 150)])
    }

    func testDecodeClampsNegativeDerivedStats() {
        let dirty = snapshot(samples: [], avgHr: -5, peakHr: -9, liveStrain: -3)
        let decoded = ActiveWorkoutPersistence.decode(ActiveWorkoutPersistence.encode(dirty))
        XCTAssertNotNil(decoded)
        XCTAssertEqual(decoded!.avgHr, 0)
        XCTAssertEqual(decoded!.peakHr, 0)
        XCTAssertEqual(decoded!.liveStrain, 0, accuracy: 1e-9)
    }

    func testDecodePreservesAbsentPauseDurationAndClampsPresentNegative() {
        let absent = snapshot()
        XCTAssertNil(ActiveWorkoutPersistence.decode(ActiveWorkoutPersistence.encode(absent))?.pausedDurationSec)

        var negative = snapshot()
        negative.pausedDurationSec = -5
        XCTAssertEqual(
            ActiveWorkoutPersistence.decode(ActiveWorkoutPersistence.encode(negative))?.pausedDurationSec,
            0
        )
    }
}

extension ActiveWorkoutPersistenceTests {
    func testLongWorkoutCheckpointIsCompactAndRestoresEveryReadingAndPause() throws {
        let hr = (0..<10_800).map { sample(1_700_000_000 + $0, 95 + $0 % 80) }
        let original = snapshot(sport: "Indoor run\n🏃", samples: hr, pausedAtSec: 1_700_010_800, pausedDurationSec: 43)
        let stored = try XCTUnwrap(ActiveWorkoutPersistence.encode(original))
        XCTAssertLessThan(stored.count, hr.count + 512)
        XCTAssertEqual(ActiveWorkoutPersistence.decode(stored), original)
        XCTAssertNil(ActiveWorkoutPersistence.decode(stored.dropLast()))
        XCTAssertEqual(ActiveWorkoutPersistence.decode(try JSONEncoder().encode(original)), original)
    }

    func testCheckpointPreservesTimeGapsSameSecondAndWidePulse() throws {
        let hr = [sample(1, 1), sample(2, 254), sample(3, 255), sample(3, 88),
                  sample(251, 300), sample(90, 70), sample(.max, 90), sample(9, 140)]
        let original = snapshot(samples: hr)
        let stored = try XCTUnwrap(ActiveWorkoutPersistence.encode(original))
        XCTAssertEqual(ActiveWorkoutPersistence.decode(stored), original)
    }
}

extension ActiveWorkoutPersistenceTests {
    func testPulseBytesMatchOptimizedReplayAcross4096Workouts() {
        var digest: UInt64 = 14_695_981_039_346_656_037
        for seed in 0..<4_096 {
            var ts = 1_700_000_000 + 331 * seed
            var rows: [HRSample] = []
            for i in 0..<(seed % 119) {
                ts += (seed + 7 * i) % 31 == 0 ? 1_337 : 1
                rows.append(HRSample(ts: ts, bpm: (seed + 17 * i) % 300 + 1))
            }
            let bytes = ActiveWorkoutPersistence.packedPulses(rows)
            XCTAssertEqual(ActiveWorkoutPersistence.unpackedPulses(bytes), rows)
            for byte in bytes { digest = (digest ^ UInt64(byte)) &* 1_099_511_628_211 }
        }
        XCTAssertEqual(digest, 15_485_951_238_121_968_500)
        let vector = ActiveWorkoutPersistence.packedPulses([sample(1, 122), sample(2, 112), sample(31, 300)])
        XCTAssertEqual(vector, [0, 0, 0, 3, 0, 0, 0, 0, 0, 0, 0, 0, 1, 0, 122, 112, 0, 0, 0, 0, 0, 0, 0, 0, 31, 1, 44])
        for i in 0..<vector.count {
            XCTAssertNil(ActiveWorkoutPersistence.unpackedPulses(Array(vector.prefix(i))))
        }
        XCTAssertNil(ActiveWorkoutPersistence.unpackedPulses([255, 255, 255, 255]))
        XCTAssertNil(ActiveWorkoutPersistence.unpackedPulses([0, 0, 0, 1, 120]))
        XCTAssertNil(ActiveWorkoutPersistence.unpackedPulses(vector + [255]))
    }
}
