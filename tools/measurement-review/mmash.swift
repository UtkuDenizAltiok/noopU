// Aggregate sensitivity of the shipped sleep routine to mistimed intervals.
// Public chest-strap reference, without personal input, device access or sleep stage claims.
import Foundation
@testable import StrandAnalytics
import WhoopProtocol

private struct Comparison {
    var changes = [Double]()
    var attempted = 0, moved = 0, omitted = 0, unavailable = 0
    mutating func add(_ value: Double?, against reference: Double, planned: Int, placed: Int) {
        attempted += planned
        moved += placed
        guard placed > 0 else { omitted += 1; return }
        guard let value else { unavailable += 1; return }
        changes.append(value - reference)
    }
    func report(_ name: String) {
        let x = changes.map { abs($0) }.sorted()
        guard !x.isEmpty else { print(name, "No paired readings"); return }
        let mean = x.reduce(0, +) / Double(x.count)
        let median = (x[x.count/2] + x[(x.count-1)/2]) / 2
        let format = { (v: Double) in String(format: "%.5f", v) }
        print(name, changes.count, attempted, moved, omitted, unavailable, format(mean), format(median),
              format(x.last!), x.filter { $0 >= 10 }.count, separator: "\t")
    }
}

private func intervals(_ count: Int, duration: Int) -> [RRInterval] {
    var rr = [RRInterval]()
    rr.reserveCapacity(count)
    for _ in 0..<count {
        let fields = readLine()!.split(separator: " ").map { Int($0)! }
        precondition(fields.count == 2 && (0...duration).contains(fields[0]))
        rr.append(RRInterval(ts: fields[0], rrMs: fields[1]))
    }
    return rr
}

/// Nearest valid adjacent pair to the middle of each complete time bin, within five seconds.
/// Omit that edit if its immediate neighbours fall outside 300–2,000 ms or across a clock gap.
private func positions(_ rr: [RRInterval], duration: Int, stride: Int) -> [Int] {
    var lo = 1
    var result = [Int]()
    for bin in 0..<(duration / stride) {
        let center = bin * stride + stride / 2
        while lo < rr.count, rr[lo].ts < center - 5 { lo += 1 }
        var index = lo, winner: Int?
        while index + 2 < rr.count, rr[index].ts <= center + 5 {
            let span = rr[(index-1)...(index+2)]
            if span.allSatisfy({ (300...2000).contains($0.rrMs) }),
               zip(span, span.dropFirst()).allSatisfy({ (0...5).contains($1.ts - $0.ts) }),
               winner.map({ abs(rr[index].ts - center) < abs(rr[$0].ts - center) }) ?? true {
                winner = index
            }
            index += 1
        }
        if let winner { result.append(winner) }
    }
    return result
}

@main
struct WholeSessions {
    static func main() {
        var sessions = 0, rejected = 0, windows = 0
        var samples = Array(repeating: Comparison(), count: 3)
        while let header = readLine() {
            let fields = header.split(separator: " ").map { Int($0)! }
            let duration = fields[0], rr = intervals(fields[1], duration: duration)
            sessions += 1
            func score(_ input: [RRInterval]) -> Double? {
                SleepStager.sessionAvgHRV(start: 0, end: duration, rr: input)
            }
            guard let reference = score(rr) else { rejected += 1; continue }
            let blocks = SleepStager.sessionHrvWindows(start: 0, end: duration, rr: rr, stages: []).compactMap(\.rmssd)
            precondition(!blocks.isEmpty && blocks.reduce(0, +) / Double(blocks.count) == reference)
            windows += blocks.count
            for (i, span) in [duration, 300, 60].enumerated() {
                let centers = positions(rr, duration: duration, stride: span)
                for polarity in [1, -1] {
                    var changed = rr
                    for (k, j) in centers.enumerated() {
                        let amount = 120 * (k.isMultiple(of: 2) ? polarity : -polarity)
                        // Whole-second delivery stamps remain fixed. Move the common endpoint of two
                        // intervals by 120 ms and keep their sum, the row count and the sleep bounds.
                        changed[j] = RRInterval(ts: rr[j].ts, rrMs: rr[j].rrMs + amount)
                        changed[j+1] = RRInterval(ts: rr[j+1].ts, rrMs: rr[j+1].rrMs - amount)
                    }
                    precondition(changed.reduce(0) { $0 + $1.rrMs } == rr.reduce(0) { $0 + $1.rrMs })
                    samples[i].add(score(changed), against: reference, planned: duration / span, placed: centers.count)
                }
            }
        }
        precondition(sessions > rejected)
        print("Submitted, no baseline, eligible five-minute windows including final partial", sessions, rejected, windows)
        print("spacing\tpairs\tplanned\tplaced\tunplaced sessions\tlost readings\tmeanAbs\tmedianAbs\tmaxAbs\tabsAtLeast10")
        for (name, sample) in zip(["once", "300s", "60s"], samples) { sample.report(name) }
    }
}
