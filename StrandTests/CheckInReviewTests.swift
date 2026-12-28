import XCTest
import WhoopStore
@testable import Strand

/// Generated answers only. Changing a held morning must never change its own prediction.
final class CheckInReviewTests: XCTestCase {
    private func morning(_ day: Int, _ rating: Int = 3, score: Double? = 0, build: Int? = 450,
                         manual: Bool = false, updating: Bool = false,
                         timing: CheckIn.Timing? = .right) -> [JournalEntry] {
        let time = (day - 1) * 86400 + 28800
        let date = Date(timeIntervalSince1970: TimeInterval(time))
        let key = String(ISO8601DateFormatter().string(from: date).prefix(10))
        let snapshot = CheckIn.Snapshot(capturedAt: time, manual: manual, updating: updating,
            charge: score, rest: 100, stress: 0, shownStart: time - 25200, shownEnd: time - 1200,
            timing: timing, bedEstimate: nil, upEstimate: nil, build: build)
        return CheckIn.entries(day: key, answers: [.rested: rating, .slept: 5, .relaxed: 0], snapshot: snapshot)
    }

    private func report(_ rows: [JournalEntry], day: String = "1970-01-31") -> CheckInReview.Report {
        CheckInReview(entries: rows, through: day, build: 450).report
    }

    func testBusyAndInvalidScoresCannotDisappearIntoANoteOrTurnIntoZero() throws {
        let evidence = CheckIn.Evidence(device: "demo", revision: 1)
        let data = CheckIn.Snapshot(capturedAt: 28800, manual: false, updating: false,
            charge: .infinity, rest: 100, stress: -1, shownStart: nil, shownEnd: nil, timing: nil,
            bedEstimate: nil, upEstimate: nil, build: 450).checked(shown: evidence, saved: evidence)
        XCTAssertNil(data.charge)
        XCTAssertNil(data.stress)
        XCTAssertEqual(data.rest, 100)
        XCTAssertEqual(CheckIn.Snapshot.read(data.note), data)
        let busy = try XCTUnwrap(CheckIn.Snapshot.read(morning(2, updating: true).first?.notes))
            .checked(shown: evidence, saved: evidence)
        XCTAssertTrue(busy.updating)
        XCTAssertNil(busy.charge)
        XCTAssertNil(busy.rest)
        XCTAssertNil(busy.stress)
        XCTAssertEqual(busy.build, 450)
    }

    func testOnlyCompletedNativeSnapshotsOnThisBuildContribute() {
        var rows = morning(1) + morning(2, build: nil) + morning(3, build: 449)
        rows += morning(4, manual: true) + morning(5, updating: true)
        rows += morning(6, score: 101, timing: .wrong) + morning(7, score: nil, timing: .unsure)
        rows += morning(8, 0, timing: nil) + morning(9) + morning(9) + morning(32)
        rows += Array(morning(10).prefix(2))
        rows += [JournalEntry(day: "1970-01-08", question: CheckIn.sleepTimesQuestion,
                              answeredYes: true, notes: nil, numericValue: 1)]
        let review = CheckInReview(entries: rows.reversed(), through: "1970-01-31", build: 450)
        let r = review.report
        XCTAssertEqual(review.completed, 8)
        XCTAssertEqual(review.right, 5)
        XCTAssertEqual(r.answered, 8)
        XCTAssertEqual(r.otherBuild, 2)
        XCTAssertEqual(r.manual, 1)
        XCTAssertEqual(r.updating, 1)
        XCTAssertEqual(r.stable, 4)
        XCTAssertEqual([r.timing.right, r.timing.wrong, r.timing.unsure, r.timing.absent], [1, 1, 1, 1])
        XCTAssertEqual([r.charge.paired, r.charge.missingScore, r.charge.unsure], [1, 2, 1])
        XCTAssertEqual(r.stress.unsure, 4)
        XCTAssertEqual(r.pairedMornings, 4)
        XCTAssertEqual(r.comparedMornings, 0)
    }

    func testRollingOriginExcludesTheCurrentAnswerAndIncludesTies() {
        let history = (1...7).flatMap { morning($0, $0 <= 3 ? 5 : 1, score: Double($0)) }
        XCTAssertEqual(report(history).charge.evaluated, 0)
        let better = report(history + morning(8, 5, score: 1))
        let worse = report(history + morning(8, 1, score: 1))
        XCTAssertEqual(better.charge.usualErrorTotal, 4)
        XCTAssertEqual(better.charge.similarErrorTotal, 0)
        XCTAssertEqual(better.charge.better, 1)
        XCTAssertEqual(better.rest.tied, 1)
        XCTAssertEqual(better.comparedMornings, 1)
        XCTAssertEqual(worse.charge.usualErrorTotal, 0)
        XCTAssertEqual(worse.charge.similarErrorTotal, 4)
        XCTAssertEqual(worse.charge.worse, 1)
        let constant = (1...12).flatMap { morning($0, $0 % 5 + 1) }
        XCTAssertEqual(report(constant).charge.tied, 5)
        XCTAssertEqual(report(history + morning(29)).charge.evaluated, 1)
        XCTAssertEqual(report(history + morning(30)).charge.evaluated, 0)
        XCTAssertEqual(report(history + morning(8), day: "1970-04-07").charge.evaluated, 1)
        XCTAssertEqual(report(history + morning(8), day: "1970-04-08").answered, 0)
    }

    func testShareContainsOnlySummaryFields() throws {
        let input = (1...28).flatMap { morning($0, $0 % 5 + 1, score: 73.1234) }
        let text = try XCTUnwrap(report(input).json)
        XCTAssertEqual(text, report(input.reversed()).json)
        let fields = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any])
        XCTAssertEqual(Set(fields.keys), ["format", "schema", "build", "days", "historyDays", "minimumHistory",
            "neighbors", "answered", "otherBuild", "manual", "updating", "stable", "pairedMornings",
            "comparedMornings", "timing", "charge", "rest", "stress"])
        for sensitive in ["1970-", "73.1234", "notes", "shownStart", "capturedAt", "device", "question", "journal"] {
            XCTAssertFalse(text.contains(sensitive))
        }
    }
}
