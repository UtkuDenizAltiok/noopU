import Foundation
import StrandAnalytics
import WhoopProtocol
import WhoopStore

/// Time repeated foreground refreshes of an open cycle when only the clock advances.
@main @MainActor
struct TimedCycle {
    static func main() async throws {
        let epoch = 1_767_225_600, n = 20 * 3600, day = "2026-01-01"
        typealias Cycle = DayCycleIntelligenceIntegration
        let store = try await WhoopStore.inMemory()
        let heart = (0..<n).map { HRSample(ts: epoch + $0, bpm: $0 > 36000 && $0 < 39000 ? 145 : 70) }
        let steps = (0..<n).map { i in
            StepSample(ts: epoch + i, counter: min(3000, max(0, i - 36000)) * 2, activityClass: 1)
        }
        _ = try await store.insert(Streams(hr: heart, steps: steps), deviceId: "simulated")
        let sleep = CachedSleepSession(startTs: epoch, endTs: epoch + 28800, efficiency: 93,
                                       restingHr: 57, avgHrv: 44, stagesJSON: nil)
        let row = AnalyticsEngine.analyzeDay(day: day, hr: [], dayHr: [], daySteps: [],
                                            profile: UserProfile(), tzOffsetSeconds: 0).daily
        let night = Cycle.Night(daily: row, sleeps: [sleep], workouts: [], owner: "simulated")
        let cache = Cycle.Cache()
        func run(_ now: Int) async -> Cycle.Result {
            await Cycle.compute(nights: [night], editedRows: [], store: store,
                candidates: [("simulated", 0)], physiologyOwners: ["simulated"], workouts: [],
                windowStart: epoch - 86400, now: now, offsetSec: 0, habitualMidsleepSec: nil,
                ticksPerStep: 1, mode: .sleepOnset, cache: cache, profile: UserProfile(),
                maxHROverride: nil, effortMethod: .edwards)
        }
        let control = await run(epoch + n)
        precondition(control.stepsByWakeDay[day] == 6000)
        var times: [Double] = []
        for second in 1...15 {
            let start = DispatchTime.now().uptimeNanoseconds
            let value = await run(epoch + n + second)
            times.append(Double(DispatchTime.now().uptimeNanoseconds - start) / 1e6)
            precondition(value.stepsByWakeDay == control.stepsByWakeDay &&
                         value.caloriesByWakeDay == control.caloriesByWakeDay &&
                         value.strainByWakeDay == control.strainByWakeDay &&
                         value.workoutCountByWakeDay == control.workoutCountByWakeDay)
        }
        print("Median refresh ms", times.sorted()[7], "steps", control.stepsByWakeDay[day]!,
              "Effort", control.strainByWakeDay[day]!, "calories", control.caloriesByWakeDay[day]!)
    }
}
