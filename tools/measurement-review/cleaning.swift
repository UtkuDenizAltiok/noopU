import Foundation
import StrandAnalytics

/// Compare the exact output from the previous release before timing any replacement.
@main
struct CleaningCheck {
    static func main() {
        if CommandLine.arguments.contains("--diagnostics") {
            while let row = readLine() {
                let pairs = row.split(separator: " ").map { $0.split(separator: ",") }
                let result = HRVAnalyzer.analyzeTimed(tsSec: pairs.map { Int($0[0])! },
                                                       rrMs: pairs.map { Double($0[1])! })
                print(result.nClean, result.rmssd.map { String($0) } ?? "-")
            }
            return
        }
        let grid = [299.0, 300, 640, 799.5, 800, 960, 960.0000000000001, 2000, 2001]
        var hash: UInt64 = 14695981039346656037
        func add(_ n: UInt64) { hash = (hash ^ n) &* 1099511628211 }
        for code in 0..<59049 {
            var n = code
            let values = (0..<5).map { _ -> Double in
                defer { n /= grid.count }
                return grid[n % grid.count]
            }
            let clean = HRVAnalyzer.cleanRRGapAware(values)
            precondition(HRVAnalyzer.cleanRR(values) == clean.nn)
            add(UInt64(clean.nn.count))
            for (ms, adjacent) in zip(clean.nn, clean.contiguous) {
                add(ms.bitPattern)
                add(adjacent ? 1 : 0)
            }
        }
        print("59049", String(hash, radix: 16))
        let rr = (0..<36000).map { i -> Double in
            if i % 53 == 0 { return 120.0 }
            if i % 31 == 0 { return 1300.0 }
            return 800.0 + Double(i * 181 % 601) / 4.0
        }
        let seconds = rr.indices.map { $0 + 40 * ($0 / 3000) }
        var result: UInt64 = 0
        for mode in [0, 1] {
            var batches = [Double]()
            for _ in 0..<9 {
                let t = DispatchTime.now().uptimeNanoseconds
                for _ in 0..<30 {
                    if mode == 0 {
                        result &+= UInt64(HRVAnalyzer.cleanRR(rr).count)
                    } else {
                        let stats = HRVAnalyzer.analyzeTimed(tsSec: seconds, rrMs: rr)
                        result &+= (stats.rmssd ?? -1).bitPattern
                    }
                }
                batches.append(Double(DispatchTime.now().uptimeNanoseconds - t) / 30e6)
            }
            print(mode == 0 ? "clean" : "timed", batches.sorted()[4], result)
        }
    }
}
