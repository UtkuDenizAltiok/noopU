import Foundation
import StrandAnalytics
import WhoopProtocol
import WhoopStore

/// Run the app's real cycle reader and calibration book against a new in-memory store.
/// The reference knows the exact walking intervals. No paths or preferences are accepted.
@main @MainActor
struct Replacement {
    typealias Cycle = DayCycleIntelligenceIntegration
    static let epoch = 1_767_225_600
    static let day = "2026-01-01"
    static let a = "original", b = "replacement"
    static let wake = epoch + 8 * 3600
    static let startA = wake + 3600, startB = wake + 4 * 3600
    static let end = startB + 7201

    static func main() async {
        do { try await exercise() }
        catch { print("Replacement check failed", error); exit(1) }
    }

    static func exercise() async throws {
        let store = try await WhoopStore.inMemory()
        let sleep = CachedSleepSession(startTs: epoch, endTs: wake, efficiency: 93, restingHr: 57,
                                        avgHrv: 44, stagesJSON: nil)
        let row = AnalyticsEngine.analyzeDay(day: day, hr: [], dayHr: [], daySteps: [],
                                            profile: UserProfile(), tzOffsetSeconds: 0).daily
        let night = Cycle.Night(daily: row, sleeps: [sleep], workouts: [], owner: a)
        let cache = Cycle.Cache()
        var book = StepCalibration.Book()
        var discrepancies = 0
        func read(_ now: Int, _ memory: Cycle.Cache, automatic: Bool) async -> Int? {
            let scales = book.scales(manual: 1, enabled: automatic)
            let result = await Cycle.compute(
                nights: [night], editedRows: [], store: store, candidates: [(b, 0), (a, 1)],
                physiologyOwners: [b, a], workouts: [], windowStart: epoch - 86400,
                now: now, offsetSec: 0, habitualMidsleepSec: nil,
                ticksPerStep: scales.manual, learnedScales: scales.byOwner, mode: .sleepOnset,
                cache: memory, profile: UserProfile(), maxHROverride: nil, effortMethod: .edwards)
            return result.stepsByWakeDay[day]
        }
        func check(_ description: String, _ expected: Int, now input: Int? = nil, automatic: Bool = true) async throws {
            let now = input ?? end
            let warm = await read(now, cache, automatic: automatic)
            let cold = await read(now, Cycle.Cache(), automatic: automatic)
            print(description, "reused", warm ?? -1, "fresh", cold ?? -1, "reference", expected)
            guard cold == expected else { throw Failure.fixture }
            if warm != cold { discrepancies += 1 }
        }
        func walking(_ start: Int, ticks: Int) -> [StepSample] {
            (0...7200).map { i in
                let counter = (65_000 + i * ticks / 900) % 65_536
                return StepSample(ts: start + i, counter: counter, activityClass: 1)
            }
        }
        func learn(_ owner: String, start: Int) async throws -> StepCalibration.Result? {
            var pairs: [StepCalibration.Pair] = []
            for i in 0..<8 {
                let t = start + i * 900
                let rows = try await store.stepSamples(deviceId: owner, from: t, to: t + 900, limit: 901)
                if let ticks = StepCalibration.pairedTicks(rows, start: t) {
                    pairs.append(.init(start: t, phoneSteps: 800, strapTicks: ticks))
                }
            }
            return StepCalibration.calibrate(pairs, now: end)
        }
        let first = walking(startA, ticks: 1000)
        let second = walking(startB, ticks: 1200)
        let hole = 1001...1599
        _ = try await store.insert(Streams(steps: first), deviceId: a)
        let initial = try await learn(a, start: startA)
        guard initial?.ticksPerStep == 1.25 else { throw Failure.fixture }
        book.record(initial, id: a, now: end, fallback: 1)
        try await check("Original only", 6400)
        _ = try await store.insert(Streams(steps: second.enumerated().compactMap {
            hole.contains($0.offset) ? nil : $0.element
        }), deviceId: b)
        let incomplete = try await learn(b, start: startB)
        guard incomplete == nil else { throw Failure.fixture }
        book.record(incomplete, id: b, now: end, fallback: 1)
        // 800 ticks span the missing region, beyond the reset guard.
        try await check("Replacement incomplete, manual", 6400 + 8800)
        _ = try await store.insert(Streams(steps: Array(second[hole])), deviceId: b)
        try await check("Late fill, manual", 6400 + 9600)
        let replacement = try await learn(b, start: startB)
        guard replacement?.ticksPerStep == 1.5 else { throw Failure.fixture }
        book.record(replacement, id: b, now: end + 86400, fallback: 1)
        try await check("Both learned", 6400 + 6400)
        try await check("Both manual", 8000 + 9600, automatic: false)
        // One continuous bout at onset. Five in-sleep deltas qualify, four do not.
        let gait = (-1...4).map { StepSample(ts: epoch + $0, counter: 65010 + 2 * $0, activityClass: 1) }
        _ = try await store.insert(Streams(steps: Array(gait.dropFirst())), deviceId: a)
        try await check("Before predecessor", 12800)
        _ = try await store.insert(Streams(steps: [gait[0]]), deviceId: a)
        try await check("Previous UTC day filled", 12808)
        // A later sample already in the store can become eligible without another insert.
        let extensionRow = StepSample(ts: end, counter: (65000 + 9600 + 3) % 65536, activityClass: 1)
        _ = try await store.insert(Streams(steps: [extensionRow]), deviceId: b)
        try await check("Exactly at exclusive end", 12808)
        try await check("Open window advances", 12810, now: end + 1)
        try await check("Stable repeat", 12810, now: end + 2)
        guard try await store.stepSamples(deviceId: b, from: startB, to: end - 1, limit: 8000) == second,
              try await store.stepSamples(deviceId: a, from: startA, to: end, limit: 8000) == first,
              book.scales(manual: 1, enabled: true).byOwner == [a: 1.25, b: 1.5] else { throw Failure.fixture }
        // A closed day can receive optical fallback HR with no change to the measured HR stream.
        let ppg = (0..<900).map { PpgHrSample(ts: startB + $0, bpm: 155, conf: 0.9) }
        _ = try await store.insert(Streams(ppgHr: ppg), deviceId: b)
        func effort(_ memory: Cycle.Cache) async -> Double? {
            let result = await Cycle.compute(nights: [night], editedRows: [], store: store,
                candidates: [(b, 0), (a, 1)], physiologyOwners: [b, a], workouts: [],
                windowStart: epoch - 86400, now: end + 2, offsetSec: 0, habitualMidsleepSec: nil,
                ticksPerStep: 1, mode: .sleepOnset, cache: memory, profile: UserProfile(),
                maxHROverride: nil, effortMethod: .edwards)
            return result.strainByWakeDay[day]
        }
        let old = await effort(cache), fresh = await effort(Cycle.Cache())
        print("Late optical HR, effort reused", old ?? -1, "fresh", fresh ?? -1)
        guard let fresh, fresh > 0 else { throw Failure.fixture }
        if old != fresh { discrepancies += 1 }
        let measured = (0..<900).map { HRSample(ts: startB + $0, bpm: 75) }
        _ = try await store.insert(Streams(hr: measured), deviceId: b)
        let revised = await effort(cache), reference = await effort(Cycle.Cache())
        guard let revised, revised == reference, revised < fresh else { throw Failure.fixture }
        print("Measured readings take priority", revised)
        print("Reused and fresh disagreements", discrepancies)
        guard discrepancies == 0 else { throw Failure.stale }
    }

    enum Failure: Error { case fixture, stale }
}
