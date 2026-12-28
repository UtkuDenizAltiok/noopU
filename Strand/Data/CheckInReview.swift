import Foundation
import WhoopStore

/// One local review of native morning entries. Only Report can cross the small export boundary.
/// A rating is a subjective outcome. None of these comparisons feed back into a health score.
struct CheckInReview {
    static var appBuild: Int? {
        (Bundle.main.infoDictionary?["CFBundleVersion"] as? String).flatMap(Int.init)
    }

    /// The full developer file has always shown lifetime counts. Keep them outside the rolling report.
    private(set) var completed = 0
    private(set) var right = 0
    private(set) var wrong = 0
    private(set) var report: Report

    struct Report: Encodable {
        let format = "noopU.checkin-summary"
        let schema = 1
        let build: Int
        let days = 90
        let historyDays = 28
        let minimumHistory = 7
        let neighbors = 5
        var answered = 0
        var otherBuild = 0
        var manual = 0
        var updating = 0
        var stable = 0
        var pairedMornings = 0
        var comparedMornings = 0
        var timing = TimingCounts()
        var charge = Comparison()
        var rest = Comparison()
        var stress = Comparison()

        var json: String? {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            guard let data = try? encoder.encode(self) else { return nil }
            return String(decoding: data, as: UTF8.self)
        }
    }

    struct TimingCounts: Encodable {
        var right = 0
        var wrong = 0
        var unsure = 0
        var absent = 0
    }

    struct Comparison: Encodable {
        var unsure = 0
        var missingScore = 0
        var paired = 0
        var evaluated = 0
        var usualErrorTotal = 0.0
        var similarErrorTotal = 0.0
        var better = 0
        var tied = 0
        var worse = 0
    }

    private struct Pair {
        let day: Int
        let score: Double
        let answer: Double
    }

    private struct History {
        var pairs: [Pair] = []
        var result = Comparison()

        /// Test this morning before adding it. All observations tied at the fifth
        /// distance take part so a constant score gives exactly the usual prediction.
        mutating func add(day: Int, score: Double?, answer: Double?, reporting: Bool, settings: Report) {
            guard let answer, (1...5).contains(answer), answer.rounded() == answer else {
                if reporting { result.unsure += 1 }
                return
            }
            guard let score else {
                if reporting { result.missingScore += 1 }
                return
            }
            pairs.removeAll { $0.day < day - settings.historyDays }
            defer { pairs.append(Pair(day: day, score: score, answer: answer)) }
            guard reporting else { return }
            result.paired += 1
            guard pairs.count >= settings.minimumHistory else { return }
            let distances = pairs.map { abs($0.score - score) }.sorted()
            let limit = distances[settings.neighbors - 1]
            let similar = pairs.filter { abs($0.score - score) <= limit }
            let baseline = abs(Self.median(pairs) - answer)
            let candidate = abs(Self.median(similar) - answer)
            result.evaluated += 1
            result.usualErrorTotal += baseline
            result.similarErrorTotal += candidate
            if candidate < baseline { result.better += 1 }
            else if candidate > baseline { result.worse += 1 }
            else { result.tied += 1 }
        }

        private static func median(_ history: [Pair]) -> Double {
            let ratings = history.map(\.answer).sorted()
            return (ratings[(ratings.count - 1) / 2] + ratings[ratings.count / 2]) / 2
        }
    }

    /// Index the recorded civil date in UTC so a 23-hour or 25-hour day is still one day.
    /// Never reinterpret a saved morning using the phone's current time zone.
    private static func ordinal(_ key: String) -> Int? {
        let fields = key.split(separator: "-", omittingEmptySubsequences: false)
        guard fields.map(\.count) == [4, 2, 2], let y = Int(fields[0]), let m = Int(fields[1]),
              let d = Int(fields[2]), (1970...9999).contains(y), (1...12).contains(m), (1...31).contains(d)
        else { return nil }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        guard let date = calendar.date(from: DateComponents(year: y, month: m, day: d)),
              calendar.component(.day, from: date) == d else { return nil }
        return Int(date.timeIntervalSince1970) / 86400
    }

    init(entries: [JournalEntry], through day: String, build: Int) {
        report = Report(build: build)
        guard let today = Self.ordinal(day) else { return }
        let questions = Set(CheckIn.journalQuestions)
        let grouped = Dictionary(grouping: entries.filter { questions.contains($0.question) }, by: \.day)
        var charge = History(), rest = History(), stress = History()
        for key in grouped.keys.sorted() {
            guard let index = Self.ordinal(key), index <= today,
                  let rows = grouped[key], rows.count == questions.count,
                  rows.allSatisfy(\.answeredYes), Set(rows.map(\.question)) == questions else { continue }
            completed += 1
            let row: (CheckIn.Item) -> JournalEntry? = { item in rows.first { $0.question == item.journalQuestion } }
            let snapshot = CheckIn.Snapshot.read(row(.rested)?.notes)
            var timing: CheckIn.Timing?
            if let snapshot, let start = snapshot.shownStart, let end = snapshot.shownEnd,
               start >= 0, end > start, end <= snapshot.capturedAt {
                timing = snapshot.timing
            }
            // An earlier answer to the optional fourth question may still be in the journal
            // after a manual replacement. Only count the times in the saved snapshot.
            if timing == .right { right += 1 }
            if timing == .wrong { wrong += 1 }
            let age = today - index
            guard age < report.days + report.historyDays else { continue }
            let reporting = age < report.days
            if reporting { report.answered += 1 }
            guard let snapshot, build > 0, snapshot.build == build else {
                if reporting { report.otherBuild += 1 }
                continue
            }
            guard !snapshot.manual else {
                if reporting { report.manual += 1 }
                continue
            }
            // The possible UTC interval for a local 04:00–14:00 answer across UTC+14 to UTC-12.
            let midnight = index * 86400
            guard !snapshot.updating, snapshot.capturedAt >= midnight - 10 * 3600,
                  snapshot.capturedAt < midnight + 26 * 3600 else {
                if reporting { report.updating += 1 }
                continue
            }
            if reporting {
                report.stable += 1
                switch timing {
                case .right: report.timing.right += 1
                case .wrong: report.timing.wrong += 1
                case .unsure: report.timing.unsure += 1
                case nil: report.timing.absent += 1
                }
            }
            let paired = charge.result.paired + rest.result.paired + stress.result.paired
            let tested = charge.result.evaluated + rest.result.evaluated + stress.result.evaluated
            charge.add(day: index, score: snapshot.charge.flatMap { (0...100).contains($0) ? $0 : nil },
                       answer: row(.rested)?.numericValue, reporting: reporting, settings: report)
            rest.add(day: index, score: snapshot.rest.flatMap { (0...100).contains($0) ? $0 : nil },
                     answer: row(.slept)?.numericValue, reporting: reporting, settings: report)
            stress.add(day: index, score: snapshot.stress.flatMap { (0...3).contains($0) ? $0 : nil },
                       answer: row(.relaxed)?.numericValue, reporting: reporting, settings: report)
            if charge.result.paired + rest.result.paired + stress.result.paired > paired { report.pairedMornings += 1 }
            if charge.result.evaluated + rest.result.evaluated + stress.result.evaluated > tested { report.comparedMornings += 1 }
        }
        report.charge = charge.result
        report.rest = rest.result
        report.stress = stress.result
    }
}
