import Foundation
import StrandAnalytics
import WhoopStore
import WhoopProtocol

/// Probe the real Apple recovery path using a new in-memory store for each gap.
/// The time change is a choice at replay. No time zone setting is read or changed.
@main @MainActor
struct SplitRecovery {
    typealias Cycle = DayCycleIntelligenceIntegration
    static let day = "2026-01-01"
    static let epoch = 1_767_225_600
    static let owner = "fixture"
    static let source = owner + "-noop"

    /// Keep the detector output fixed. Exercise the app calculator and the store transaction
    /// with the same single-day marker projection as IntelligenceEngine. No detector is run.
    static func writeWindow(store: WhoopStore, rows: [CachedSleepSession], gap: Int) async throws {
        let snapshot = try await store.sleepSessions(deviceId: source, from: epoch, to: epoch + 86400, limit: 10)
        let cache = Cycle.Cache()
        var saved: [Bool] = []
        for hours in [-5, -4, -5] {
            let offset = hours * 3600
            let daily = AnalyticsEngine.analyzeDay(day: day, hr: [], dayHr: [], daySteps: [],
                                                   profile: UserProfile(), tzOffsetSeconds: offset).daily
            let night = Cycle.Night(daily: daily, sleeps: rows, workouts: [], owner: owner)
            let result = await Cycle.compute(
                nights: [night], editedRows: [], store: store, candidates: [(owner, 0)],
                physiologyOwners: [owner], workouts: [], windowStart: epoch, now: epoch + 86400,
                offsetSec: offset, habitualMidsleepSec: nil, ticksPerStep: 1, mode: .sleepOnset,
                cache: cache, profile: UserProfile(), maxHROverride: nil, effortMethod: .edwards)
            guard case let .replace(points, sourceIds) = result.markerUpdate else {
                print("Unexpected read failure")
                exit(1)
            }
            let projected = result.onsetByWakeDay.map {
                MetricPoint(day: $0.key, key: Cycle.onsetKey, value: Double($0.value))
            }
            try await store.persistComputedScores(
                dailyMetrics: [Cycle.applying(result, to: daily)], metricPoints: projected,
                provenance: [], deviceId: source, from: day, to: day,
                replaceMetricKeys: [Cycle.onsetKey],
                additionalMetricPoints: points.map { SourcedMetricPoint(deviceId: $0.deviceId, point: $0.point) },
                replaceMetricSourceIds: sourceIds)
            let recorded = try await store.metricSeries(deviceId: source, key: Cycle.onsetKey, from: day, to: day)
            let unchanged = try await store.sleepSessions(deviceId: source, from: epoch, to: epoch + 86400, limit: 10)
            let keep = gap < (hours == -5 ? 5400 : 3600)
            guard unchanged == snapshot, recorded.map(\.value) == (keep ? [Double(rows[0].startTs)] : []) else {
                print("Check stored rows and boundary at gap", gap, "offset", hours)
                exit(1)
            }
            saved.append(!recorded.isEmpty)
        }
        print("Gap", gap, "stored boundary UTC-05, UTC-04, UTC-05", saved, "sleep rows unchanged")
    }

    static func main() async throws {
        let start = epoch + 13 * 3600
        let pause = start + 5400
        func row(_ a: Int, _ b: Int) -> CachedSleepSession {
            CachedSleepSession(startTs: a, endTs: b, efficiency: nil, restingHr: nil, avgHrv: nil, stagesJSON: nil)
        }
        for gap in [3599, 3600, 5399, 5400] {
            let store = try await WhoopStore.inMemory()
            let rows = [row(start, pause), row(pause + gap, pause + gap + 5400)]
            let marker = MetricPoint(day: day, key: Cycle.onsetKey, value: Double(start))
            _ = try await store.upsertSleepSessions(rows, deviceId: source)
            _ = try await store.upsertMetricSeries([marker], deviceId: source)
            let reader = Cycle.BoundaryRecoveryReader(
                sleepSessions: { id, from, to in
                    try await store.sleepSessions(deviceId: id, from: from, to: to, limit: 10)
                }, markers: { id, from, to in
                    try await store.metricSeries(deviceId: id, key: Cycle.onsetKey, from: from, to: to)
                })
            for history in [nil, 10 * 3600] as [Int?] {
                var recovered: [Bool] = []
                for hours in [-5, -4, -5] {
                    let restored = try await Cycle.recover(
                        candidates: [(owner, 0)], reader: reader, claimedDays: [],
                        windowStart: epoch, now: epoch + 86400, offsetSec: hours * 3600,
                        habitualMidsleepSec: history)
                    let keep = gap < (hours == -5 ? 5400 : 3600)
                    guard restored.map(\.boundary.onset) == (keep ? [start] : []),
                          restored.map(\.wakeDay) == (keep ? [day] : []) else {
                        print("Review recovery at gap", gap, "and offset", hours)
                        exit(1)
                    }
                    recovered.append(!restored.isEmpty)
                }
                print("Gap", gap, "history", history != nil, "UTC-05, UTC-04, UTC-05", recovered)
            }
            let saved = try await store.metricSeries(deviceId: source, key: Cycle.onsetKey, from: day, to: day)
            guard saved == [marker] else {
                print("The recovery read changed the marker")
                exit(1)
            }
            try await writeWindow(store: store, rows: rows, gap: gap)
        }
    }
}
