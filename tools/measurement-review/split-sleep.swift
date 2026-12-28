import Foundation
import StrandAnalytics

/// Exercise the two shipped selectors on generated, sub-three-hour fragments.
/// The caller supplies its own independent expectation for every row.
@main
struct SplitSleepCheck {
    typealias Cycle = PhysiologicalSteps
    typealias Block = Cycle.SleepBlock

    static func fail(_ message: String) -> Never {
        print(message)
        exit(1)
    }

    static func main() {
        var count = 0
        while let row = readLine() {
            count += 1
            let values = row.split(separator: " ").compactMap { Int($0) }
            guard values.count == 8 else { fail("Bad case \(count)") }
            let start = values[0], pause = values[1], resume = values[2], wake = values[3]
            let zone = values[4], target = values[5] < 0 ? nil : values[5]
            let bridged = values[6] == 1, opens = values[7] == 1
            let spans = [SleepStageTotals.NightBlock(start: start, end: pause),
                         SleepStageTotals.NightBlock(start: resume, end: wake)]
            let groups = SleepStageTotals.bridgedNightGroups(spans, offsetSec: zone)
            guard groups.map(\.indices) == (bridged ? [[0, 1]] : [[0], [1]]) else {
                fail("Bridge disagrees at case \(count) (\(row))")
            }
            let head = Block(onset: start, end: pause, id: "head")
            let tail = Block(onset: resume, end: wake, id: "tail")
            let edit = Block(onset: start - 600, end: pause, id: "head", editedOnset: start)
            func asNap(_ block: Block) -> Block {
                Block(onset: block.onset, end: block.end, id: block.id, kind: .nap)
            }
            func mainIDs(_ blocks: [Block]) -> [String] {
                Cycle.classifyForCycle(blocks, offsetSec: zone, habitualMidsleepSec: target)
                    .filter { $0.kind == .mainSleep }.map(\.id).sorted()
            }
            let expected = opens ? ["head", "tail"] : []
            guard mainIDs([head, tail]) == expected, mainIDs([tail, head]) == expected,
                  mainIDs([edit, tail]) == expected else {
                fail("Step cycle disagrees at case \(count) (\(row))")
            }
            // Neither piece alone is long enough. A labelled nap must never supply
            // duration or timing evidence to its neighbour.
            guard mainIDs([asNap(head), tail]).isEmpty, mainIDs([head, asNap(tail)]).isEmpty else {
                fail("Nap changed the step day at case \(count) (\(row))")
            }
        }
        guard count > 0 else { fail("No synthetic cases received") }
        print("Verified \(count) rows, \(3 * count) order and effective-onset checks, \(2 * count) explicit naps")
    }
}
