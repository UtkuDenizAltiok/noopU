// Line-oriented bridge for compare-days.py. Only synthetic fixtures enter this tool.
import Foundation
import StrandAnalytics
import WhoopStore

while let line = readLine() {
    let fields = line.split(separator: " ")
    let rows = fields.dropFirst().map { record -> DailyMetric in
        let pair = record.split(separator: "=")
        return DailyMetric(day: String(pair[0]), totalSleepMin: nil, efficiency: nil,
                           deepMin: nil, remMin: nil, lightMin: nil, disturbances: nil,
                           restingHr: 52, avgHrv: 60, recovery: nil, strain: Double(pair[1]),
                           exerciseCount: nil, spo2Pct: nil, skinTempDevC: nil, respRateBpm: nil)
    }
    let reading = ReadinessEngine.evaluate(days: rows, today: String(fields[0]))
    var count = 0
    for signal in reading.signals {
        if case .trainingLoad(_, _, let days) = signal.evidenceData { count = days }
    }
    print(count, reading.acwr.map { String($0) } ?? "-", reading.monotony.map { String($0) } ?? "-")
}
