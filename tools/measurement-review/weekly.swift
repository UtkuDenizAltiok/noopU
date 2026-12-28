// Rebuild the matching optimized night-lab objects before compiling this readout.
import Foundation
import StrandAnalytics

@main
struct WeekReadout {
    static func main() {
        let anchor = "2026-03-29"
        let values = Dictionary(uniqueKeysWithValues: (0..<4000).map { i in
            (WeeklyDigestEngine.addDays(anchor, -i), Double((i * 13 + 50) % 98 + 1))
        })
        let series = Dictionary(uniqueKeysWithValues: WeeklyMetric.allCases.map { ($0, values) })
        let target = WeeklyDigestEngine.build(byMetric: series, anchorDay: anchor)
        var measures: [Double] = []
        var sum = 0.0
        for _ in 0..<9 {
            let start = DispatchTime.now().uptimeNanoseconds
            for _ in 0..<80 {
                let digest = WeeklyDigestEngine.build(byMetric: series, anchorDay: anchor)
                for item in digest.metrics { sum += item.thisWeek.mean + item.wowDelta + (item.baselineMean ?? 0) }
            }
            measures.append(Double(DispatchTime.now().uptimeNanoseconds - start) / 80e6)
        }
        print("rows", values.count * series.count, "days", target.daysWithData, "sum", sum)
        print("median-ms", measures.sorted()[4], "samples", measures)
    }
}
