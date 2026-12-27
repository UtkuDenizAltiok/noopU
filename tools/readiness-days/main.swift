// Synthetic calendar checks against the production engines. Figures here are fixtures.
import Foundation
import StrandAnalytics
import WhoopStore

func day(_ month: Int, _ n: Int, _ load: Double?, overnight: Bool = true) -> DailyMetric {
    let key = String(format: "2026-%02d-%02d", month, n)
    return DailyMetric(day: key, totalSleepMin: nil, efficiency: nil, deepMin: nil,
        remMin: nil, lightMin: nil, disturbances: nil,
        restingHr: overnight ? 52 : nil, avgHrv: overnight ? 60 : nil, recovery: nil,
        strain: load, exerciseCount: nil, spo2Pct: nil, skinTempDevC: nil, respRateBpm: nil)
}

let past = (1...28).map { day(1, $0, 5) }
let later = (29...31).map { day(1, $0, 20) } + (1...4).map { day(2, $0, 20) }
let gap = Array(past.prefix(21)) + (22...28).map { day(3, $0, 5) }
let missing = Array(past.dropLast()) + [day(1, 28, 5, overnight: false)]
let interrupted = past.filter { $0.day != "2026-01-26" }

func report(_ title: String, _ rows: [DailyMetric], on date: String) -> ReadinessEngine.Readiness {
    let pair = ReadinessEngine.evaluateWithTrainingLoad(days: rows, today: date)
    let read = pair.readiness
    let ratio = read.acwr.map { String(format: "%.3f", $0) } ?? "absent"
    print(title, date, read.level, ratio, "contiguous days", pair.trainingLoad.contiguousDays)
    return read
}

let selected = "2026-01-28"
let control = report("control", past, on: selected)
let future = report("later", past + later, on: selected)
let split = report("gap", gap, on: "2026-03-28")
let absent = report("no-night", missing, on: selected)
let hole = report("no-26th", interrupted, on: selected)
precondition(control.acwr == 1 && control.level != .insufficient)
precondition(ReadinessEngine.evaluate(days: Array(past.reversed()), today: selected) == control)
let issues = [
    ("later rows changed a past reading", future != control),
    ("seven recent dates and a long gap produced a load ratio", split.acwr != nil),
    ("a missing overnight measurement yielded guidance", absent.level != .insufficient),
    ("a gap inside the acute week yielded a ratio", hole.acwr != nil),
].filter { $0.1 }
for issue in issues { print("Review:", issue.0) }
print("Checks to review:", issues.count)
if CommandLine.arguments.contains("--require-corrected") && !issues.isEmpty { exit(1) }
