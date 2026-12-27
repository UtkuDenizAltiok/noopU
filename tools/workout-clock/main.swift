// Time allocation check with ECG reference R peaks from PhysioNet Wrist
// PPG During Exercise 1.0.0. No wrist waveform or vendor HR is used.
import Foundation
import WhoopProtocol
import StrandAnalytics

func oneHz(_ file: URL) throws -> [Int] {
    let header = try String(contentsOf: file.deletingPathExtension().appendingPathExtension("hea"),
                            encoding: .utf8).split(separator: "\n")[0].split(separator: " ")
    let hz = Int(header[2])!
    let end = Int(header[3])!
    let peaks = annotations(Array(try Data(contentsOf: file))).filter(\.normal).map(\.tick)
    precondition(hz == 256 && peaks.count > 6 && peaks.last! < end)
    precondition(zip(peaks, peaks.dropFirst()).allSatisfy { $0 < $1 })
    // A fixed five-interval trailing heart rate at each whole second.
    // Identical preprocessing feeds reference and candidate clocks.
    var values = [Int]()
    var cursor = 5
    for t in ((peaks[5] + hz - 1) / hz)...(peaks.last! / hz) {
        while cursor + 1 < peaks.count && peaks[cursor + 1] <= hz * t { cursor += 1 }
        values.append(Int((Double(hz * 300) / Double(peaks[cursor] - peaks[cursor - 5])).rounded()))
    }
    return values
}

// Build 446, on strictly ordered, distinct timestamps with fewer than 8,000 samples.
func original(_ hr: [HRSample], _ zones: HRZoneSet) -> [Int] {
    let gaps = zip(hr, hr.dropFirst()).map { $1.ts - $0.ts }.filter { $0 > 0 && $0 < 300 }.sorted()
    let tail = gaps.isEmpty ? 1 : gaps[gaps.count / 2]
    var bins = [Int](repeating: 0, count: 6)
    for (i, s) in hr.enumerated() {
        let seconds = i + 1 < hr.count ? min(tail, hr[i + 1].ts - s.ts) : tail
        bins[zones.zoneNumber(forBPM: Double(s.bpm))] += seconds
    }
    return bins
}

struct Stats {
    var n = 0, better = 0, worse = 0
    var prior = 0, candidate = 0, seconds = 0, oldCounted = 0, newCounted = 0
    mutating func record(_ old: [Int], _ new: [Int], _ reference: [Int]) {
        // Missing time, excess time and time assigned to the wrong zone all
        // cost one second. Compare totals in six bins, not beat-level errors.
        func error(_ bins: [Int]) -> Int {
            max(bins.reduce(0,+), reference.reduce(0,+)) - zip(bins, reference).map(min).reduce(0,+)
        }
        let a = error(old), b = error(new)
        n += 1
        prior += a
        candidate += b
        better += b < a ? 1 : 0
        worse += b > a ? 1 : 0
        seconds += reference.reduce(0,+)
        oldCounted += old.reduce(0,+)
        newCounted += new.reduce(0,+)
    }

    var line: String {
        func fraction(_ x: Int) -> String { String(format: "%.3f", 100 * Double(x) / Double(seconds)) }
        return "\(n) \(better) \(worse) \(fraction(prior)) \(fraction(candidate)) \(fraction(oldCounted)) \(fraction(newCounted))"
    }
}

enum Pattern: String, CaseIterable {
    case full, every30, first30, last30, missing30, sparseMissing, irregular
    func stride(_ time: Int, _ size: Int) -> Int {
        switch self {
        case .full, .missing30: 1
        case .every30, .sparseMissing: 30
        case .first30: time < size / 2 ? 30 : 1
        case .last30: time >= size / 2 ? 30 : 1
        case .irregular: [29, 31, 30, 30, 29, 30][(time / 30) % 6]
        }
    }
    func missing(_ t: Int, _ size: Int) -> Bool {
        switch self {
        case .missing30, .sparseMissing:
            let start = (size / 60) * 30
            return (start..<(start + 30)).contains(t)
        default: return false
        }
    }
}

let url = URL(fileURLWithPath: CommandLine.arguments[1])
let files = try FileManager.default.contentsOfDirectory(at: url, includingPropertiesForKeys: nil)
    .filter { $0.pathExtension == "atr" }.sorted { $0.path < $1.path }
precondition(files.count == 19)
let sequences = try files.map(oneHz)
print("reference \(sequences.count) recordings \(sequences.map(\.count).reduce(0,+)) seconds")
print("case trials better worse allocationErrorOld% allocationErrorNew% countedOld% countedNew%")
for pattern in Pattern.allCases {
    var stats = Stats()
    for sequence in sequences {
        for phase in 0..<30 {
            let values = Array(sequence.dropFirst(phase))
            let n = values.count
            precondition(n > 60)
            var samples = [HRSample]()
            var t = 0
            while t < n {
                if !pattern.missing(t, n) { samples.append(HRSample(ts: t, bpm: values[t])) }
                t += pattern.stride(t, n)
            }
            for maximum in [160.0, 180.0, 200.0] {
                let zones = HRZones.zones(maxHR: maximum)
                var truth = [Int](repeating: 0, count: 6)
                for (i, value) in values.enumerated() where !pattern.missing(i, n) {
                    truth[zones.zoneNumber(forBPM: Double(value))] += 1
                }
                let older = original(samples, zones)
                let result = HRZones.timeInZone(samples, zoneSet: zones, from: 0, until: n)
                let newer = ([result.belowZone1] + result.seconds).map { Int($0) }
                precondition(result.total <= Double(n))
                if pattern == .full || pattern == .missing30 { precondition(newer == truth) }
                stats.record(older, newer, truth)
            }
        }
    }
    print("\(pattern.rawValue) \(stats.line)")
}
