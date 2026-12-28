import XCTest
@testable import Strand

/// #977 (display half) — the freshness-gated Rest resolution that keeps the Today Rest hero HONEST for a
/// live 5.0 whose sleep never scores (no overnight gravity ⇒ no `sleep_performance` point ever written).
/// The display used to resolve Rest as "today's value, else the LATEST point in the whole series", which
/// pinned Rest to a weeks-old scored night while Charge (recovery) kept advancing — the frozen "93 since
/// forever" the reporter hit. `freshRestScore` gates the tail-fallback on recency: it still carries last
/// night's Rest before today scores, but once the last scored night is STALE it returns nil so the Rest
/// hero falls through to its No-Data / calibrating state instead of freezing on a stale number. Pure +
/// headless. Mirrors the Android `freshRestScoreTest`.
final class RestFreshnessTests: XCTestCase {

    // A fixed "today" so the recency window is deterministic regardless of the test host's wall clock.
    private let todayKey = "2026-06-19"

    func testFutureMalformedAndInvalidRowsCannotHideAUsableNight() {
        let series: [(String, Double)] = [
            ("2026-02-28", 0), ("2026-02-29", 90), ("2026-06-17", 100),
            ("2026-06-18", 88), ("2026-06-19", .nan), ("2026-06-20", 93)
        ]
        let valid = Repository.displayRestHistory(series, through: todayKey)
        XCTAssertEqual(valid.map { $0.day }, ["2026-02-28", "2026-06-17", "2026-06-18"])
        XCTAssertEqual(valid.map { $0.value }, [0, 100, 88])
        XCTAssertEqual(TodayView.freshRestScore(todayValue: nil, lastDay: valid.last?.day,
                                               lastValue: valid.last?.value, isTodaySelected: true,
                                               todayKey: todayKey), 88)
    }

    // The independent calendar and validity reference is in the project handbook.
    func testCarryMatrix() {
        let values: [Double?] = [nil, -1, 0, 1, 49, 88, 93, 100, 101, .nan, .infinity, -.infinity]
        let keys: [String?] = [nil, "2026-06-15", "2026-06-16", "2026-06-17", "2026-06-18",
                               "2026-06-19", "2026-06-20", "2026-6-18", "2026-02-29", "n/a"]
        var count = 0, digest = 0
        for selected in [false, true] {
            for today in values {
                for date in keys {
                    for previous in values {
                        let v = TodayView.freshRestScore(todayValue: today, lastDay: date, lastValue: previous,
                                                         isTodaySelected: selected, todayKey: "2026-06-19")
                        digest = (digest * 31 + ((v ?? -1).isFinite ? Int(v ?? -1) : -2) + 1) % 1_000_000_007
                        count += 1
                    }
                }
            }
        }
        XCTAssertEqual(count, 2_880)
        XCTAssertEqual(digest, 501_908_126)
    }

    func testOnlyScoresOnTheRestScaleCanBeShown() {
        for bad in [-1.0, 100.01, .nan, -.infinity, .infinity] {
            XCTAssertNil(TodayView.freshRestScore(todayValue: bad, lastDay: nil, lastValue: nil,
                                                 isTodaySelected: true, todayKey: todayKey))
            XCTAssertNil(TodayView.freshRestScore(todayValue: nil, lastDay: "2026-06-18", lastValue: bad,
                                                 isTodaySelected: true, todayKey: todayKey))
        }
        for score in [0.0, 93.0, 100.0] {
            XCTAssertEqual(TodayView.freshRestScore(todayValue: score, lastDay: nil, lastValue: nil,
                                                   isTodaySelected: false, todayKey: todayKey), score)
        }
    }

    func testTodaysOwnRow_wins_regardlessOfTail() {
        // Today's own scored Rest is shown even when a (fresher or staler) tail exists.
        XCTAssertEqual(
            TodayView.freshRestScore(todayValue: 71, lastDay: "2026-06-18", lastValue: 93,
                                     isTodaySelected: true, todayKey: todayKey),
            71)
        // …and even with a stale tail present.
        XCTAssertEqual(
            TodayView.freshRestScore(todayValue: 71, lastDay: "2026-06-07", lastValue: 93,
                                     isTodaySelected: true, todayKey: todayKey),
            71)
    }

    func testFreshTail_carries_whenNoTodayRow() {
        // No today row + a FRESH last-scored night (yesterday) → tail-fallback carries last night's Rest.
        // Unchanged (legitimate) morning-carry behaviour.
        XCTAssertEqual(
            TodayView.freshRestScore(todayValue: nil, lastDay: "2026-06-18", lastValue: 88,
                                     isTodaySelected: true, todayKey: todayKey),
            88)
    }

    func testStaleTail_doesNotCarry_readsNoData() {
        // No today row + a STALE last-scored night (12 days ago) → NO tail-fallback. This is the frozen-93
        // case: it now reads honestly as no data (nil), so the Rest hero shows its No-Data/calibrating state.
        XCTAssertNil(
            TodayView.freshRestScore(todayValue: nil, lastDay: "2026-06-07", lastValue: 93,
                                     isTodaySelected: true, todayKey: todayKey))
    }

    func testPastDaySelected_neverTailFalls() {
        // A navigated PAST day with no row shows nothing rather than borrowing the newest value.
        XCTAssertNil(
            TodayView.freshRestScore(todayValue: nil, lastDay: "2026-06-18", lastValue: 88,
                                     isTodaySelected: false, todayKey: todayKey))
    }

    func testNoTailAtAll_readsNoData() {
        // Cold start: no today row and no scored night anywhere → no number, no fabrication.
        XCTAssertNil(
            TodayView.freshRestScore(todayValue: nil, lastDay: nil, lastValue: nil,
                                     isTodaySelected: true, todayKey: todayKey))
    }

    // MARK: - #1164 Rest pending-sync (provisional before full offload)

    /// An active offload (`backfilling`) with today's Rest present → the score is captioned as pending.
    /// #2012: "pending" marks the number, it does not withhold it.
    func testPendingSync_backfillingWithRestScore_showsPending() {
        XCTAssertTrue(TodayView.restPendingSync(
            restScore: 72, backfilling: true, historyPendingSync: false, isTodaySelected: true))
    }

    /// The strap has banked records not yet ingested (`historyPendingSync`) even with no active offload →
    /// pending. This is the right-after-connect window before the first offload starts.
    func testPendingSync_historyPendingWithRestScore_showsPending() {
        XCTAssertTrue(TodayView.restPendingSync(
            restScore: 72, backfilling: false, historyPendingSync: true, isTodaySelected: true))
    }

    /// No pending signals and a Rest score → NOT pending. The normal finalized state: the score is real.
    func testPendingSync_noSignalsWithRestScore_notPending() {
        XCTAssertFalse(TodayView.restPendingSync(
            restScore: 72, backfilling: false, historyPendingSync: false, isTodaySelected: true))
    }

    /// No Rest score → never pending (pending suppresses a provisional NUMBER; it does not fabricate one
    /// when there is none — the calibrating/no-data states already cover that).
    func testPendingSync_noRestScore_neverPending_evenWithSignals() {
        XCTAssertFalse(TodayView.restPendingSync(
            restScore: nil, backfilling: true, historyPendingSync: true, isTodaySelected: true))
    }

    /// A PAST day is never pending — its score is final, no more data is coming for it. Even with both
    /// signals true, a navigated past day shows its number.
    func testPendingSync_pastDayNeverPending_evenWithSignals() {
        XCTAssertFalse(TodayView.restPendingSync(
            restScore: 72, backfilling: true, historyPendingSync: true, isTodaySelected: false))
    }

    /// Both signals true → pending (either signal alone is enough; both is the strongest case).
    func testPendingSync_bothSignals_showsPending() {
        XCTAssertTrue(TodayView.restPendingSync(
            restScore: 72, backfilling: true, historyPendingSync: true, isTodaySelected: true))
    }
}
