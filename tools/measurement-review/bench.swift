import Foundation
import StrandAnalytics
import WhoopProtocol
import WhoopStore

/// Same timed work on both revisions. Release mode, generated data, no disk store.
@main
struct MeasurementBench {
    static func main() async throws {
        let base = 1_767_225_600
        let n = 86400
        let rows: [StepSample] = (0..<n).map { i in
            let pace = i % 14400 < 600
            let counter = 65500 + i / 14400 * 1200 + min(i % 14400, 600) * 2
            return StepSample(ts: base + i, counter: counter & 65535, activityClass: pace ? 1 : 0)
        }
        let rr = (0..<28800).map { RRInterval(ts: base + $0, rrMs: 980 + ($0 % 9) * 5) }
        let sparse = rr.filter { ($0.ts - base) % 3600 < 300 }
        let heart = rows.map { HRSample(ts: $0.ts, bpm: $0.activityClass == 1 ? 130 : 70) }
        let store = try await WhoopStore.inMemory()
        _ = try await store.insert(Streams(hr: heart, steps: rows), deviceId: "test")
        var checksum: UInt64 = 0
        func measure(_ label: String, _ times: Int, _ fn: () async throws -> UInt64) async rethrows {
            let result = try await fn()
            var runs: [Double] = []
            for _ in 0..<7 {
                let start = DispatchTime.now().uptimeNanoseconds
                for _ in 0..<times { checksum &+= try await fn() }
                runs.append(Double(DispatchTime.now().uptimeNanoseconds - start) / Double(times) / 1e6)
            }
            print(label, String(format: "%.6f", runs.sorted()[3]), "ms", result)
        }
        try await measure("step-coverage", 12) {
            let span = try await store.stepTimestampCoverage(deviceId: "test", from: base, to: base + n)
            return UInt64((span.last ?? 0) - (span.first ?? 0))
        }
        try await measure("measured-hr", 10) {
            let fp = try await store.hrFingerprint(deviceId: "test", from: base, to: base + n - 1)
            return UInt64(fp.count + fp.maxTs)
        }
        try await measure("cycle-hr", 10) {
            #if BASELINE
            let fp = try await store.hrFingerprint(deviceId: "test", from: base, to: base + n - 1)
            return UInt64("\(fp.count):\(fp.maxTs):0:0".utf8.count)
            #else
            let fp = try await store.hrSeriesFingerprint(deviceId: "test", from: base, to: base + n - 1)
            return UInt64(fp.utf8.count)
            #endif
        }
        await measure("steps", 50) { UInt64(StepsCounter.stepsInWindow(rows) ?? 0) }
        await measure("cycle-steps", 25) { UInt64(SleepAwareStepCounter.count(rows, sleepSessions: []).totalTicks) }
        await measure("ordered-rr", 60) { UInt64(rr.sortedByTsStable().last?.ts ?? 0) }
        await measure("sdnn", 4) { (HRVAnalyzer.sdnnIndex(rr) ?? -1).bitPattern }
        await measure("sdnn-sparse", 20) { (HRVAnalyzer.sdnnIndex(sparse) ?? -1).bitPattern }
        await measure("rmssd-chart", 1) {
            let series = HRVAnalyzer.rollingRmssd(rr: rr, windowSec: 120, stepSec: 15)
            return UInt64(series.count) &+ (series.last?.rmssd ?? -1).bitPattern
        }
        print("checksum", checksum)
    }
}
