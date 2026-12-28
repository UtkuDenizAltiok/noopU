import Foundation
import WhoopStore

/// Synthetic cases from feedback.py. Use the actual journal writer, note reader and exported JSON.
@main
struct ReviewCheck {
    struct Input: Decodable {
        let day: String
        let now: Int
        let build: Int?
        let manual: Bool
        let busy: Bool
        let scores: [Double?]
        let ratings: [Int]
        let timing: CheckIn.Timing?
    }

    static func main() throws {
        while let line = readLine() {
            let input = try JSONDecoder().decode([Input].self, from: Data(line.utf8))
            let rows = input.flatMap { sample -> [JournalEntry] in
                let t = sample.now
                let snapshot = CheckIn.Snapshot(capturedAt: t, manual: sample.manual, updating: sample.busy,
                    charge: sample.scores[0], rest: sample.scores[1], stress: sample.scores[2],
                    shownStart: t - 25000, shownEnd: t - 600, timing: sample.timing,
                    bedEstimate: nil, upEstimate: nil, build: sample.build)
                return CheckIn.entries(day: sample.day, answers: [.rested: sample.ratings[0],
                    .slept: sample.ratings[1], .relaxed: sample.ratings[2]], snapshot: snapshot)
            }
            let review = CheckInReview(entries: rows, through: "2024-04-15", build: 450)
            guard let json = review.report.json else { fatalError("Missing summary") }
            print(json.replacingOccurrences(of: "\n", with: ""))
        }
    }
}
