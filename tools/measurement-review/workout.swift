// One fresh manual-workout HR each second. Only the running average and Effort are
// timed here. The live UI, durable snapshot encoding, GPS and Bluetooth are outside.
import Foundation
import StrandAnalytics
import WhoopProtocol

@main struct WorkoutTrial {
    static func main() {
        for seconds in [1800, 3600, 7200] {
            for method in [StrainScorer.Method.edwards, .banister] {
                var data = [HRSample]()
                data.reserveCapacity(seconds)
                var folded: UInt64 = 0
                #if INCREMENTAL
                var live = StrainScorer.LiveWorkout()
                #endif
                let start = DispatchTime.now().uptimeNanoseconds
                for second in 0..<seconds {
                    let t = 1720000000 + second + (second / 479) * 7
                    let sample = HRSample(ts: t, bpm: 82 + ((second / 11 + second / 37) % 102))
                    data.append(sample)
                    #if INCREMENTAL
                    let update = live.appending(to: data, maxHR: 190, method: method, sex: "female")
                    let score = update.strain ?? 0
                    let average = update.average
                    #else
                    let score = StrainScorer.strain(data, maxHR: 190, method: method, sex: "female") ?? 0
                    let average = Int((Double(data.reduce(0) { $0 + $1.bpm }) / Double(data.count)).rounded())
                    #endif
                    folded = (folded &* 31) &+ score.bitPattern &+ UInt64(average)
                }
                let ms = Double(DispatchTime.now().uptimeNanoseconds - start) / 1e6
                print(seconds, method, String(folded, radix: 16), String(format: "%.4f ms", ms))
            }
        }
    }
}
