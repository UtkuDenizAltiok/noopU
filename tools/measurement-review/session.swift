// Pure replay. No BLE, scheduler, live data, haptics or write path is used.
// Compare actual arrivals with feeding a previously displayed value on timer ticks.
import StrandAnalytics

@main struct SessionReplay {
    static func main() {
        let config = LiveSessionEngine.Config(restingHR: 55, hrMax: 190, charge: nil)
        for bpm in [110, 148] {
            for (label, lastTick) in [("arrivals", 51), ("heldForNine", 60), ("firstOnly", 0), ("continuous", 90)] {
                var engine = LiveSessionEngine(config: config, startTs: 0)
                var stale: [Int] = []
                var cues: [Int] = []
                var accepted = 0
                var seconds = 0.0
                for tick in 0...90 {
                    let reading = tick <= lastTick || (tick >= 80 && label != "firstOnly") ? bpm : nil
                    let output = engine.update(now: tick, bpm: reading)
                    if output.status == .stale { stale.append(tick) }
                    if output.sampleArrived { accepted += 1 }
                    if output.cue != nil { cues.append(tick) }
                    seconds = output.inBandSeconds
                }
                print("bpm=\(bpm) \(label) accepted=\(accepted) firstStale=\(stale.first ?? -1) staleTicks=\(stale.count) cueTicks=\(cues) secondsInBand=\(seconds)")
                if label == "arrivals" { precondition(stale == Array(60...79)) }
                if label == "heldForNine" { precondition(stale == Array(69...79)) }
                if label == "continuous" { precondition(stale.isEmpty) }
            }
        }
    }
}
