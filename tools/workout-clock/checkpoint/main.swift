import Foundation
import StrandAnalytics
import WhoopProtocol

let start = 1_780_000_000
let n = Int(CommandLine.arguments[1])!
let original = CommandLine.arguments[2] == "reference"
var bytes = 0
var snap = ActiveWorkoutPersistence.Snapshot(startSec: start, sport: "Running", samples: [], avgHr: 0, peakHr: 0, liveStrain: 0)
let began = Date()
for i in 0..<n {
    let pulse = 100 + (i * 19 / 71) % 80
    snap.samples.append(HRSample(ts: start + i, bpm: pulse))
    snap.avgHr = Int((Double(snap.samples.map(\.bpm).reduce(0, +)) / Double(snap.samples.count)).rounded())
    snap.peakHr = max(snap.peakHr, pulse)
    snap.liveStrain = StrainScorer.strain(snap.samples, maxHR: 190, method: .edwards, sex: "male") ?? 0
    let data = original ? try! JSONEncoder().encode(snap) : ActiveWorkoutPersistence.encode(snap)!
    bytes += data.count
    if i == n - 1 {
        precondition(ActiveWorkoutPersistence.decode(data) == snap)
        print("last snapshot", data.count)
    }
}
print(original ? "reference" : "candidate", n, bytes, snap.avgHr, snap.peakHr, snap.liveStrain, Date().timeIntervalSince(began))
