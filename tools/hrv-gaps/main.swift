// PhysioNet NSR2DB, MIT-BIH Normal Sinus Rhythm and MIT-BIH Arrhythmia v1.0.0.
// This reads reviewed annotation times only, without trying to detect beats.
// See https://physionet.org/physiotools/wag/annot-5.htm for the MIT representation.
import Foundation
import StrandAnalytics
import WhoopProtocol

let dataset = CommandLine.arguments[2]
let hz = dataset == "mitdb" ? 360 : 128

func mean(_ x: [Double]) -> Double { x.reduce(0, +) / Double(x.count) }
func fmt(_ a: Double) -> String { String(format: "%.5f", a) }
func p(_ xs: [Double], _ q: Double) -> Double { xs.sorted()[Int(Double(xs.count - 1) * q)] }

struct Stats {
    var pairs = 0, used = 0, dropped = 0
    var oldBias = 0.0, newBias = 0.0
    var old = 0.0, revised = 0.0
    var vsFullOld = 0.0, vsFullRevised = 0.0
    var absMoves = [Double]()
    mutating func record(_ a: Double, _ b: Double, annotation: Double, full: Double, cuts: Int) {
        pairs += cuts
        used += 1
        oldBias += a - annotation
        newBias += b - annotation
        old += abs(a - annotation)
        revised += abs(b - annotation)
        vsFullOld += abs(a - full)
        vsFullRevised += abs(b - full)
        absMoves.append(abs(a-b))
    }
}

// Fixed conditions. No fitting, threshold search or discarding unfavorable results.
let cases = [(0,0), (1,30), (5,6), (1,60), (3,20)]
let repeats = Int(ProcessInfo.processInfo.environment["NOOP_REPLAY_PHASES"] ?? "1") ?? 1
precondition((1...32).contains(repeats))
let root = URL(fileURLWithPath: CommandLine.arguments[1])
var people = [[Stats]]()
var total = 0, usable = 0, read = 0, reference = [Double]()
let paths = try FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)
    .filter { $0.pathExtension == (dataset == "nsr2db" ? "ecg" : "atr") }
    .sorted { $0.lastPathComponent < $1.lastPathComponent }
precondition(paths.count == (dataset == "nsr2db" ? 54 : dataset == "nsrdb" ? 18 : 48))
for (index, path) in paths.enumerated() {
    let subject = index + 1
    let beats = annotations([UInt8](try Data(contentsOf: path)))
    precondition(beats.count > 500 && beats.last!.tick / hz > 1_200)
    read += beats.count
    var stats = Array(repeating: Stats(), count: cases.count)
    var lo = 1
    for start in stride(from: 0, through: beats.last!.tick - hz * 300, by: hz * 300) {
        total += 1
        var hi = lo
        while hi < beats.count && beats[hi].tick < start + hz * 300 { hi += 1 }
        defer { lo = hi }
        guard hi - lo >= 100, beats[lo-1].tick <= start, beats[lo].tick - start <= hz * 2,
              start + hz * 300 - beats[hi-1].tick <= hz * 2,
              beats[(lo-1)..<hi].allSatisfy({ $0.normal }) else { continue }
        let ms = (lo..<hi).map { Double(beats[$0].tick - beats[$0-1].tick) * 1000 / Double(hz) }
        guard ms.allSatisfy({ (300...2000).contains($0) }) else { continue }
        let annotation = HRVAnalyzer.rmssdRaw(ms)!
        let raw = ms.map { $0.rounded() }
        guard let full = HRVAnalyzer.analyze(rawRR: raw).rmssd else { continue }
        let sec = (lo..<hi).map { (beats[$0].tick - start) / hz }
        usable += 1
        reference.append(annotation)
        for (idx, scenario) in cases.enumerated() {
            let (count, duration) = scenario
            let stride = 300 / max(1,count)
            for trial in 0..<(count == 0 ? 1 : repeats) {
                // A repeatable start in each bin, away from both edges.
                let span = stride - duration - 10
                let shift = trial * span / repeats
                let origin = 5 + (subject * 37 + start / (300 * hz) * 17 + shift) % span
                var oldRR = [Double](), candidateRR = [Double](), input = [RRInterval]()
                var priorIndex = -1
                for j in raw.indices {
                    let pos = sec[j] % stride
                    if pos >= origin && pos < origin + duration { continue }
                    let gap = priorIndex >= 0 && sec[j] - sec[priorIndex] > 5
                    // For these specific deletions the clock identifies exactly
                    // which original differences cannot be computed.
                    precondition(gap == (priorIndex >= 0 && j != priorIndex + 1))
                    if gap { candidateRR.append(.nan) } // index break in the legacy cleaner
                    oldRR.append(raw[j])
                    candidateRR.append(raw[j])
                    input.append(RRInterval(ts: sec[j], rrMs: Int(raw[j])))
                    priorIndex = j
                }
                let old = HRVAnalyzer.cleanRRGapAware(oldRR)
                let expected = HRVAnalyzer.cleanRRGapAware(candidateRR)
                precondition(expected.nn == old.nn)
                let cuts = old.contiguous.filter { $0 }.count - expected.contiguous.filter { $0 }.count
                let a = HRVAnalyzer.rmssdGapAware(old.nn, old.contiguous)
                let b = HRVAnalyzer.rmssdGapAware(expected.nn, expected.contiguous)
                #if CHECK_SHIPPED
                let got = HRVAnalyzer.analyze(input)
                precondition(got.rmssd == b && got.nInput == input.count && got.nClean == old.nn.count)
                precondition(got.pnn50 == HRVAnalyzer.pnn50GapAware(expected.nn, expected.contiguous))
                #endif
                if let a, let b {
                    stats[idx].record(a, b, annotation: annotation, full: full, cuts: cuts)
                } else { stats[idx].dropped += 1 }
            }
        }
    }
    if stats.allSatisfy({ $0.used == 0 }) { continue }
    precondition(stats.allSatisfy({ $0.used > 0 }))
    people.append(stats)
}
print(dataset, "records \(people.count) annotations \(read) full 5min \(total) eligible \(usable) reference p05,p50,p95 ms \(fmt(p(reference,0.05))) \(fmt(p(reference,0.5))) \(fmt(p(reference,0.95)))")
print("loss  windows  omitted  splices_removed  MAEvsAnnotated(old,new)  bias(old,new)  better_records  MAEvsFullApp(old,new)  changeP99  max  >1ms")
for (idx, pair) in cases.enumerated() {
    let a = people.map { $0[idx] }
    func avg(_ k: KeyPath<Stats,Double>) -> String { fmt(mean(a.map { $0[keyPath:k] / Double($0.used) })) }
    func sum(_ k: KeyPath<Stats,Int>) -> Int { a.map { $0[keyPath:k] }.reduce(0,+) }
    let moves = a.flatMap(\.absMoves)
    print("\(pair.0)x\(pair.1)s",sum(\.used),sum(\.dropped),sum(\.pairs),
          avg(\.old),avg(\.revised),avg(\.oldBias),avg(\.newBias),a.filter { $0.revised < $0.old }.count,
          avg(\.vsFullOld),avg(\.vsFullRevised),fmt(p(moves,0.99)),fmt(moves.max()!),moves.filter { $0 > 1 }.count)
}
