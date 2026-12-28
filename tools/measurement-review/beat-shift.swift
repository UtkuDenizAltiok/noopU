// Local research only. No wrist data, device access, classifier tuning or HRV edits.
// The same non-overlapping reference windows as the public 447 gap review.
import Foundation
@testable import StrandAnalytics
import WhoopProtocol

private struct Summary {
    var absent = 0, usable = 0, usableRatio = 0, doubled = 0, large = 0
    var keptAllLarge = 0, concentratedLarge = 0, concentrated = 0
    var absChanges: [Double] = []
    var byRecord: [Int: (sum: Double, count: Int)] = [:]

    mutating func record(_ result: Reading, reference: Reading, record: Int) {
        guard let initial = reference.value, let current = result.value else {
            absent += 1
            return
        }
        let delta = current - initial
        usable += 1
        absChanges.append(abs(delta))
        let prior = byRecord[record] ?? (0, 0)
        byRecord[record] = (prior.sum + abs(delta), prior.count + 1)
        if result.concentrated { concentrated += 1 }
        guard initial > 0 else { return }
        usableRatio += 1
        if current > 2 * initial {
            doubled += 1
            if delta >= 10 {
                large += 1
                if result.keptAll { keptAllLarge += 1 }
                if result.concentrated { concentratedLarge += 1 }
            }
        }
    }

    func report(_ dataset: String, _ duration: Int, _ events: Int, _ shift: Int) {
        let sorted = absChanges.sorted()
        let recordMAE = byRecord.keys.sorted().map { key -> Double in
            let r = byRecord[key]!
            return r.sum / Double(r.count)
        }
        let mean = recordMAE.reduce(0, +) / Double(recordMAE.count)
        let p95 = sorted[Int(0.95 * Double(sorted.count - 1))]
        print(dataset, duration, events, shift, recordMAE.count, usable, absent, usableRatio,
              String(format: "%.4f", mean), String(format: "%.4f", p95), doubled, large,
              keptAllLarge, concentratedLarge, concentrated, separator: "\t")
    }
}

private struct Reading {
    let value: Double?
    let keptAll: Bool
    let concentrated: Bool

    init(_ rr: [Double], _ times: [Int], spot: Bool) {
        let result = HRVAnalyzer.analyzeTimed(tsSec: times, rrMs: rr)
        if spot {
            switch SpotHrvReading.compute(rr.map(Int.init)) {
            case let .reading(rmssdMs, _, _, _): value = rmssdMs
            case .insufficient: value = nil
            }
        } else {
            let input = rr.indices.map { RRInterval(ts: times[$0], rrMs: Int(rr[$0])) }
            value = SleepStager.sessionAvgHRV(start: 0, end: 300, rr: input)
        }
        if let value { precondition(value == result.rmssd) }
        keptAll = result.nClean == rr.count
        // Every input interval lasts at most 2.2 seconds here. Check that the
        // whole-second mask agrees with the contiguous replay, including rejections.
        let clean = HRVAnalyzer.cleanRRGapAware(rr)
        precondition(clean.nn.count == result.nClean || result.rmssd == nil)
        var sum = 0.0, largest = 0.0, one = 0.0, two = 0.0
        var count = 0
        for i in clean.nn.indices {
            if !clean.contiguous[i] { one = 0; two = 0; continue }
            let d = clean.nn[i] - clean.nn[i - 1]
            let square = d * d
            sum += square
            count += 1
            largest = max(largest, one + two + square)
            two = one
            one = square
        }
        let enough = clean.nn.count >= HRVAnalyzer.minBeats && count > 0
        precondition(result.rmssd == (enough ? (sum / Double(count)).squareRoot() : nil))
        // Descriptive only. How often do up to three adjacent differences account for
        // a majority of the squared differences? Never reject them on this basis.
        concentrated = 2 * largest > sum
    }
}

private let sizes = [40, 80, 120, 200]

private func challenge(_ rr: [Double], ticks: [Int], hz: Int, centers: [Int],
                       record: Int, stats: inout [Summary]) {
    let times = ticks.map { $0 / hz }
    let intact = Reading(rr, times, spot: centers.count == 1)
    stats[0].record(intact, reference: intact, record: record)
    // Move the beat, rather than changing just one interval. Its neighbours stay put.
    // A five-event trial alternates early and late, once per minute.
    for (index, size) in sizes.enumerated() {
        for sign in [-1, 1] {
            var multiple = rr, manyTimes = times
            for (minute, j) in centers.enumerated() {
                let shift = (minute.isMultiple(of: 2) ? sign : -sign) * size
                let stamp = (1000 * ticks[j] + hz * shift) / (1000 * hz)
                var input = rr, shifted = times
                input[j] += Double(shift)
                input[j+1] -= Double(shift)
                shifted[j] = stamp
                precondition(input[j] + input[j+1] == rr[j] + rr[j+1])
                precondition(shifted[j-1] <= stamp && stamp <= shifted[j+1])
                stats[index+1].record(Reading(input, shifted, spot: centers.count == 1), reference: intact, record: record)
                multiple[j] = input[j]
                multiple[j+1] = input[j+1]
                manyTimes[j] = stamp
            }
            if centers.count > 1 {
                stats[index+1+sizes.count].record(Reading(multiple, manyTimes, spot: false), reference: intact, record: record)
            }
        }
    }
}

private func replay(_ dataset: String, _ hz: Int, _ required: Int, _ expected: Int) throws {
    let folder = URL(fileURLWithPath: "../datasets/\(dataset)-1.0.0-ann")
    let files = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
        .filter { $0.pathExtension == (dataset == "nsr2db" ? "ecg" : "atr") }
        .sorted { $0.lastPathComponent < $1.lastPathComponent }
    precondition(files.count == required)
    var full = Array(repeating: Summary(), count: 1 + 2 * sizes.count)
    var short = Array(repeating: Summary(), count: 1 + sizes.count)
    for (record, path) in files.enumerated() {
        let beats = annotations([UInt8](try Data(contentsOf: path)))
        var first = 1
        for origin in stride(from: 0, through: beats.last!.tick - hz * 300, by: hz * 300) {
            var end = first
            while end < beats.count && beats[end].tick < origin + hz * 300 { end += 1 }
            defer { first = end }
            guard end - first >= 100, beats[first-1].tick <= origin, beats[first].tick - origin <= hz * 2,
                  origin + hz * 300 - beats[end-1].tick <= hz * 2,
                  beats[(first-1)..<end].allSatisfy(\.normal) else { continue }
            let raw = (first..<end).map { Double(beats[$0].tick - beats[$0-1].tick) * 1000 / Double(hz) }
            guard raw.allSatisfy({ (300...2000).contains($0) }) else { continue }
            let rr = raw.map { $0.rounded() }
            guard HRVAnalyzer.analyze(rawRR: rr).rmssd != nil else { continue }
            let ticks = (first..<end).map { beats[$0].tick - origin }
            var centers = [Int](), lo = 0
            for minute in 0..<5 {
                var hi = lo
                while hi < ticks.count && ticks[hi] < (minute+1) * 60 * hz { hi += 1 }
                let mid = (60 * minute + 30) * hz
                let center = (lo..<hi).min { abs(ticks[$0] - mid) < abs(ticks[$1] - mid) }!
                precondition(center > lo && center+1 < hi)
                centers.append(center)
                challenge(Array(rr[lo..<hi]), ticks: Array(ticks[lo..<hi]), hz: hz,
                          centers: [center-lo], record: record, stats: &short)
                lo = hi
            }
            challenge(rr, ticks: ticks, hz: hz, centers: centers, record: record, stats: &full)
        }
    }
    precondition(full[0].usable + full[0].absent == expected && short[0].usable + short[0].absent == expected * 5)
    for (duration, stats) in [(60, short), (300, full)] {
        for (i, stat) in stats.enumerated() {
            let n = i == 0 ? 0 : (i > sizes.count ? 5 : 1)
            stat.report(dataset, duration, n, i == 0 ? 0 : sizes[(i-1) % sizes.count])
        }
    }
}

@main
struct BeatShift {
    static func main() throws {
        for n in [75, 375] {
            let stable = Array(repeating: 800.0, count: n)
            let seconds = (0..<n).map { $0 * 800 / 1000 }
            precondition(Reading(stable, seconds, spot: n == 75).value == 0)
            var shifted = stable
            shifted[30] += 120
            shifted[31] -= 120
            let out = Reading(shifted, seconds, spot: n == 75)
            precondition(out.keptAll && out.concentrated)
            precondition(out.value == (6.0 * 120 * 120 / Double(n - 1)).squareRoot())
        }
        print("set\tseconds\tmoved\tms\trecords\tpairs\tabsent\tpositive\tmae\tp95\tdoubled\tlarge\tall_kept_large\tdominant_large\tdominant")
        try replay("nsr2db", 128, 54, 7347)
        try replay("nsrdb", 128, 18, 2615)
        try replay("mitdb", 360, 48, 28)
    }
}
