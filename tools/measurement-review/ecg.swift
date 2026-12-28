// Pair with ../ecg-annotations/Annotations.swift. Each row carries one result, in sorted
// recording order. Use only local copies of the published PhysioNet annotations.
import Foundation
import StrandAnalytics
import WhoopProtocol

@main
struct ECGReplay {
    static func main() throws {
        for (dataset, hz, expected) in [("nsr2db", 128, 54), ("nsrdb", 128, 18), ("mitdb", 360, 48)] {
            let root = URL(fileURLWithPath: "../datasets/\(dataset)-1.0.0-ann")
            let files = try FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)
                .filter { $0.pathExtension == (dataset == "nsr2db" ? "ecg" : "atr") }
                .sorted { $0.lastPathComponent < $1.lastPathComponent }
            precondition(files.count == expected)
            for (record, url) in files.enumerated() {
                let beats = annotations([UInt8](try Data(contentsOf: url)))
                precondition(beats.count > 500)
                // Use successive normal annotations only. Preserve whole-second timestamps and
                // original order. No clinical claim about an annotation file or a wrist measurement.
                let rows = (1..<beats.count).compactMap { i -> RRInterval? in
                    let a = beats[i - 1], b = beats[i]
                    guard a.normal, b.normal, b.tick > a.tick else { return nil }
                    let milliseconds = Int((1000 * Double(b.tick - a.tick) / Double(hz)).rounded())
                    return RRInterval(ts: b.tick / hz, rrMs: milliseconds)
                }
                var lo = 0
                while lo < rows.count {
                    var hi = lo
                    while hi < rows.count && rows[hi].ts < rows[lo].ts + 8 * 3600 { hi += 1 }
                    let full = Array(rows[lo..<hi])
                    let loss = full.filter { $0.ts % 300 >= 30 }
                    let split = full.count / 2
                    let delayed = Array(full.dropFirst(split)) + full.prefix(split)
                    for (kind, rr) in [("observed", full), ("gap", loss), ("delayed", delayed)] {
                        let value = HRVAnalyzer.sdnnIndex(rr)
                        let bits = value.map { String($0.bitPattern, radix: 16) } ?? "-"
                        print(dataset, record, lo, kind, rr.count, bits, value ?? -1)
                    }
                    lo = hi
                }
            }
        }
    }
}
