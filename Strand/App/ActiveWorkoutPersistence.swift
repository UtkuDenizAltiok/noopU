import Foundation
import WhoopProtocol

/// Durable persistence for an in-flight, manually-started workout (#529).
///
/// A manual workout used to live ONLY in `AppModel.activeWorkout` (in memory), so if iOS killed the app
/// mid-session — a backgrounded phone under memory pressure — the whole session was lost and could never
/// be ended + saved. (That parenthetical used to say Apple has no GPS-route session like Android's
/// `GpsSession`, which stopped being true when `GpsWorkoutRecorder` arrived: a distance workout here
/// records a route too, and its fixes are banked by `ActiveRouteStore` rather than by this snapshot,
/// which stays the cheap per-sample write it was built as.) This is the Apple analogue of Android's
/// `ActiveWorkoutStore`/`ActiveWorkoutPersistence`: a tiny `Codable` snapshot (start time, sport, the
/// accumulated HR samples + running stats) is written to `UserDefaults` on start and on every captured
/// sample, and read back on launch so an interrupted session can still be ended and saved.
///
/// On-device only; mirrors the existing `moments` / `sleepMarks` `UserDefaults` persistence in `AppModel`.
/// The encode/decode is pure (no `UserDefaults` dependency on the codec itself) so the persist/rehydrate
/// round-trip is unit-testable — `store(into:)` / `load(from:)` just thread a `UserDefaults` through it.
enum ActiveWorkoutPersistence {

    /// The durable shape of an in-flight manual workout. A small, self-contained `Codable` value — the
    /// minimum needed to rebuild `AppModel.ActiveWorkout` on relaunch and still End + save it.
    struct Snapshot: Codable, Equatable {
        /// Workout start, as unix seconds (stable across encodings; `AppModel` maps to/from `Date`).
        var startSec: Int
        var sport: String
        var samples: [HRSample]
        var avgHr: Int
        var peakHr: Int
        var liveStrain: Double
        var pausedAtSec: Int? = nil
        var pausedDurationSec: Int? = nil
    }

    /// The single `UserDefaults` key (single session checkpoint). Namespaced like `moments`/`sleepMarks`.
    static let defaultsKey = "noop.activeWorkout"

    /// A single atomic preferences value. The compact checkpoint keeps the
    /// existing JSON header. Old all-JSON snapshots still open after upgrades.
    private static let marker = Data("NWA2".utf8)

    /// The pulse payload is identical on iOS, Mac and Android. UInt32 count
    /// followed by one byte for the ordinary consecutive second. Zero escapes
    /// to an absolute UInt64 timestamp and UInt16 bpm (all big endian).
    /// Gaps, pauses, repeats and >254 bpm are represented exactly.
    static func packedPulses(_ samples: [HRSample]) -> [UInt8] {
        var bytes = [UInt8](repeating: 0, count: 4)
        bytes.reserveCapacity(samples.count + 14)
        var last = 0, count = 0
        for sample in samples where sample.ts > 0 && (1...300).contains(sample.bpm) {
            if last > 0, sample.ts - 1 == last, sample.bpm < 255 {
                bytes.append(UInt8(sample.bpm))
            } else {
                bytes.append(0)
                for shift in stride(from: 56, through: 0, by: -8) {
                    bytes.append(UInt8(truncatingIfNeeded: sample.ts >> shift))
                }
                bytes.append(UInt8(sample.bpm >> 8))
                bytes.append(UInt8(truncatingIfNeeded: sample.bpm))
            }
            last = sample.ts
            count += 1
        }
        for i in 0..<4 { bytes[i] = UInt8(truncatingIfNeeded: count >> (24 - 8 * i)) }
        return bytes
    }

    static func unpackedPulses(_ bytes: [UInt8]) -> [HRSample]? {
        guard bytes.count >= 4 else { return nil }
        let count = bytes.prefix(4).reduce(0) { ($0 << 8) | Int($1) }
        guard count <= bytes.count - 4 else { return nil }
        var rows = [HRSample]()
        rows.reserveCapacity(count)
        var i = 4, last = 0
        while i < bytes.count {
            let code = Int(bytes[i])
            i += 1
            let bpm: Int
            if code == 0 {
                guard bytes.count - i >= 10 else { return nil }
                last = bytes[i..<(i + 8)].reduce(0) { ($0 << 8) | Int($1) }
                bpm = Int(bytes[i + 8]) << 8 | Int(bytes[i + 9])
                i += 10
                guard last > 0, (1...300).contains(bpm) else { return nil }
            } else {
                guard code < 255, last > 0, last < Int.max else { return nil }
                last += 1
                bpm = code
            }
            rows.append(HRSample(ts: last, bpm: bpm))
        }
        return rows.count == count ? rows : nil
    }

    static func encode(_ snapshot: Snapshot) -> Data? {
        var header = snapshot
        header.samples = []
        guard let json = try? JSONEncoder().encode(header) else { return nil }
        var data = marker
        data.append(json)
        data.append(10)
        data.append(contentsOf: packedPulses(snapshot.samples))
        return data
    }

    static func decode(_ data: Data?) -> Snapshot? {
        guard let data, !data.isEmpty else { return nil }
        let raw: Snapshot
        if data.starts(with: marker) {
            guard let newline = data.firstIndex(of: 10),
                  let header = try? JSONDecoder().decode(Snapshot.self, from: data[data.startIndex + marker.count..<newline]),
                  header.samples.isEmpty,
                  let samples = unpackedPulses(Array(data[(newline + 1)...])) else { return nil }
            var restored = header
            restored.samples = samples
            raw = restored
        } else {
            guard let legacy = try? JSONDecoder().decode(Snapshot.self, from: data) else { return nil }
            raw = legacy
        }
        guard raw.startSec > 0 else { return nil }
        // Drop any out-of-range persisted HR samples (a real bpm + a positive ts only) — never trust the
        // blob to be clean. Parity with the Android decoder's 1...300 bpm / ts > 0 gate.
        let samples = raw.samples.filter { $0.ts > 0 && (1...300).contains($0.bpm) }
        return Snapshot(
            startSec: raw.startSec,
            sport: raw.sport,
            samples: samples,
            avgHr: max(0, raw.avgHr),
            peakHr: max(0, raw.peakHr),
            liveStrain: raw.liveStrain.isFinite ? max(0, raw.liveStrain) : 0,
            pausedAtSec: raw.pausedAtSec.flatMap { $0 > 0 ? $0 : nil },
            pausedDurationSec: raw.pausedDurationSec.map { max(0, $0) },
        )
    }

    /// Persist (overwrite) the snapshot. Cheap; called on start + each captured sample.
    static func store(_ snapshot: Snapshot, into defaults: UserDefaults = .standard) {
        guard let data = encode(snapshot) else { return }
        defaults.set(data, forKey: defaultsKey)
    }

    /// Read back the persisted snapshot, or nil if none is stored (or it was corrupt).
    static func load(from defaults: UserDefaults = .standard) -> Snapshot? {
        decode(defaults.data(forKey: defaultsKey))
    }

    /// Clear the snapshot — called the instant a session ends (saved or discarded).
    static func clear(from defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: defaultsKey)
    }
}
