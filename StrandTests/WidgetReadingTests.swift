import XCTest
@testable import Strand

/// Snapshot creation, calendar attribution and receipt of a reading are three different events.
final class WidgetReadingTests: XCTestCase {
    private let noon = Date(timeIntervalSince1970: 1_767_268_800) // 2026-01-01 12:00 UTC
    private var utc: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!
        return cal
    }

    func testOldSnapshotCannotPublishAnInvalidOrOrphanedScore() {
        var snap = sample(noon)
        snap.effort = nil
        snap.recovery = 101
        snap.rest = -1
        snap.hrv = -1
        snap.restingHr = 0
        let blank = snap.forDisplay(at: noon, calendar: utc)
        XCTAssertNil(blank.recovery)
        XCTAssertNil(blank.rest)
        XCTAssertNil(blank.hrv)
        XCTAssertNil(blank.restingHr)
        XCTAssertNil(blank.effortDisplay)
        XCTAssertEqual(blank.bpm, 66)
        snap.effort = 120
        XCTAssertNil(snap.forDisplay(at: noon, calendar: utc).effort)
        snap.effort = 28
        snap.effortDisplay = "28.0" // Out of range on the selected 0–21 scale.
        let invalid = snap.forDisplay(at: noon, calendar: utc)
        XCTAssertNil(invalid.effortDisplay)
        XCTAssertNil(invalid.effort)
        snap.effortWhoop = false
        snap.effortDisplay = "99"
        XCTAssertEqual(snap.forDisplay(at: noon, calendar: utc).effortDisplay, "28")
    }

    func testEffortRoundingMatchesIntegerArithmeticAndAndroidForEveryHundredth() {
        for i in 0...10_000 {
            let score = Double(i) / 100
            let whole = (i + 50) / 100
            let tenth = (21 * i + 500) / 1_000
            let text = UnitFormatter.effortDisplay(score, scale: .whoop)
            XCTAssertEqual(WidgetScore.whole(score), whole)
            XCTAssertEqual(text, "\(tenth / 10).\(tenth % 10)")
            XCTAssertTrue(WidgetScore.compatible(whole: whole, display: text))
        }
        for bad in [nil, -0.1, 100.01, Double.infinity, -Double.infinity, Double.nan] {
            XCTAssertNil(WidgetScore.whole(bad))
        }
        for bad in [nil, -0.1, 0, Double.greatestFiniteMagnitude, Double.infinity, Double.nan] {
            XCTAssertNil(WidgetScore.positiveReading(bad))
        }
    }

    private func sample(_ time: Date) -> WidgetSnapshot {
        var snap = WidgetSnapshot(recovery: 79, bpm: 66, batteryPct: 63, bonded: true, updated: time,
                                  effort: 28, rest: 83, hrv: 48, restingHr: 53,
                                  effortDisplay: "5.9", effortWhoop: true)
        snap.scoreDay = "2026-01-01"
        snap.heartSampleAt = time
        snap.connected = true
        return snap
    }

    @MainActor
    func testNewStrapCannotInheritTheOldGraphOrScoresEvenWhenBpmMatches() throws {
        let domain = "widget-fixture-" + UUID().uuidString
        let prefs = try XCTUnwrap(UserDefaults(suiteName: domain))
        defer { prefs.removePersistentDomain(forName: domain) }
        let first = WidgetSnapshot.selectionID(for: "synthetic-first", defaults: prefs)
        var old = sample(noon).recordingTrace([])
        old.origin = first
        let encoded = try JSONEncoder().encode(old)
        XCTAssertFalse(String(decoding: encoded, as: UTF8.self).contains("synthetic-first"))
        let disk = try JSONDecoder().decode(WidgetSnapshot.self, from: encoded)
        let restarted = try XCTUnwrap(UserDefaults(suiteName: domain))
        XCTAssertEqual(WidgetSnapshot.selectionID(for: "synthetic-first", defaults: restarted), first)
        XCTAssertNotNil(WidgetSnapshot.reusable(disk, origin: first, at: noon)?.hrSeries?.last)
        XCTAssertNil(WidgetSnapshot.reusable(disk, origin: first, at: noon.addingTimeInterval(-1)))
        let second = WidgetSnapshot.selectionID(for: "synthetic-second", defaults: prefs)
        XCTAssertNotEqual(second, first)
        XCTAssertNil(WidgetSnapshot.reusable(disk, origin: second, at: noon))
        XCTAssertNil(WidgetSnapshot.reusable(sample(noon), origin: first, at: noon))
        var sameReadings = disk
        sameReadings.origin = second
        XCTAssertTrue(WidgetSnapshot.renderedContentChanged(from: disk, to: sameReadings))
        let back = WidgetSnapshot.selectionID(for: "synthetic-first", defaults: prefs)
        XCTAssertNotEqual(back, first)
        XCTAssertNil(WidgetSnapshot.reusable(disk, origin: back, at: noon))
    }

    func testSwitchWaitsForRegistryRepositoryAndRowsToAgree() {
        XCTAssertNil(WidgetSnapshot.selectedSource(registry: "new", repository: "old", rowsMatch: true))
        XCTAssertNil(WidgetSnapshot.selectedSource(registry: "new", repository: "new", rowsMatch: false))
        XCTAssertEqual(WidgetSnapshot.selectedSource(registry: "new", repository: "new", rowsMatch: true), "new")
        XCTAssertEqual(WidgetSnapshot.selectedSource(registry: nil, repository: "demo", rowsMatch: true), "demo")
    }

    func testSteadyPulseOffersOnlyRealMinutesAndRecoversAfterClockChange() {
        var clock = WidgetPulseClock()
        var offers: [Int] = []
        for tick in 0..<18_000 {
            let at = noon.addingTimeInterval(Double(tick) / 100)
            if clock.record(at: at) { offers.append(tick) }
        }
        XCTAssertEqual(offers, [0, 6_000, 12_000])
        XCTAssertEqual(clock.receivedAt, noon.addingTimeInterval(179.99))
        XCTAssertTrue(clock.record(at: noon.addingTimeInterval(-15)))
        XCTAssertEqual(clock.receivedAt, noon.addingTimeInterval(-15))
    }

    func testGraphExpiresAndAClockRollbackCannotDrawFuturePoints() {
        let old = sample(noon).recordingTrace([])
        let later = noon.addingTimeInterval(10801)
        XCTAssertTrue(old.timelineDates(from: noon, calendar: utc).contains { $0 >= later })
        let future = [HrPoint(ts: 1_767_268_900, bpm: 68)]
        XCTAssertEqual(HrTrace.prune(future, nowSec: 1_767_268_800), [])
    }

    func testBatteryPublishDoesNotCreateAnotherMinuteOfHeartRate() {
        var first = sample(noon).recordingTrace([])
        let recorded = first.hrSeries ?? []
        XCTAssertEqual(recorded.count, 1)
        for minutes in [2, 8, 15, 16, 60, 181, 240] {
            first.updated = noon.addingTimeInterval(Double(minutes * 60))
            first.batteryPct = 62
            first = first.recordingTrace(first.hrSeries ?? [])
            XCTAssertEqual(first.hrSeries, minutes <= 180 ? recorded : [])
            if minutes > 15 { XCTAssertNil(first.heartReading(at: first.updated).bpm) }
        }
    }

    func testSteadyRealPulseStillMakesANewPointWithoutReloadEveryMinute() {
        let original = sample(noon).recordingTrace([])
        var next = original
        next.updated = noon.addingTimeInterval(80)
        next.heartSampleAt = noon.addingTimeInterval(72)
        XCTAssertFalse(WidgetSnapshot.renderedContentChanged(from: original, to: next))
        let trace = next.recordingTrace(original.hrSeries ?? [])
        XCTAssertEqual(trace.hrSeries?.map(\.bpm), [66, 66])
        XCTAssertEqual(trace.hrSeries?.last?.ts, Int64(noon.timeIntervalSince1970) + 60)
        next.updated = noon.addingTimeInterval(1800)
        next.heartSampleAt = next.updated
        XCTAssertTrue(WidgetSnapshot.renderedContentChanged(from: original, to: next))
    }

    func testAgeUsesReceiptTimeEvenAfterTheEntireTraceHasExpired() {
        let snap = sample(noon.addingTimeInterval(59)).recordingTrace([])
        let exact = noon.addingTimeInterval(59)
        XCTAssertEqual(snap.heartReading(at: exact).bpm, 66)
        XCTAssertFalse(snap.heartReading(at: exact.addingTimeInterval(120)).stale)
        XCTAssertTrue(snap.heartReading(at: exact.addingTimeInterval(121)).stale)
        XCTAssertNil(snap.forDisplay(at: exact.addingTimeInterval(121), calendar: utc).bpm)
        XCTAssertEqual(snap.heartReading(at: exact.addingTimeInterval(900)).bpm, 66)
        for seconds in [901, 10801, 86400] {
            XCTAssertNil(snap.heartReading(at: exact.addingTimeInterval(Double(seconds))).bpm)
        }
    }

    func testUnknownAndFutureReadingsNeverBecomeLive() throws {
        var old = sample(noon)
        old.scoreDay = nil
        old.connected = nil
        old.heartSampleAt = nil
        let legacy = try JSONDecoder().decode(WidgetSnapshot.self, from: JSONEncoder().encode(old))
        XCTAssertNil(legacy.heartReading(at: noon).bpm)
        XCTAssertNil(legacy.forDisplay(at: noon, calendar: utc).recovery)
        XCTAssertEqual(legacy.forDisplay(at: noon, calendar: utc).batteryPct, 63)
        XCTAssertTrue(legacy.recordingTrace([]).hrSeries?.isEmpty == true)
        old.heartSampleAt = noon.addingTimeInterval(90)
        XCTAssertNil(old.heartReading(at: noon).bpm)
        XCTAssertTrue(old.recordingTrace([]).hrSeries?.isEmpty == true)
        old.scoreDay = "2026-01-02"
        XCTAssertNil(old.forDisplay(at: noon, calendar: utc).effort)
    }

    func testLiveRefreshCannotDateOldScoresOrBondAsCurrentConnection() {
        var snap = sample(noon)
        snap.updated = noon.addingTimeInterval(3 * 86400)
        snap.connected = false
        snap.heartSampleAt = snap.updated
        let shown = snap.forDisplay(at: snap.updated, calendar: utc)
        XCTAssertEqual(shown.bpm, 66)
        XCTAssertEqual(shown.connected, false)
        XCTAssertNil(shown.recovery)
        XCTAssertNil(shown.effort)
        XCTAssertNil(shown.effortDisplay)
        XCTAssertNil(shown.rest)
        XCTAssertNil(shown.hrv)
        XCTAssertNil(shown.restingHr)
        XCTAssertNil(snap.forDisplay(at: snap.updated.addingTimeInterval(901), calendar: utc).connected)
        var changed = snap
        changed.scoreDay = "2026-01-04"
        XCTAssertTrue(WidgetSnapshot.renderedContentChanged(from: snap, to: changed))
        changed = snap
        changed.connected = true
        XCTAssertTrue(WidgetSnapshot.renderedContentChanged(from: snap, to: changed))
    }

    func testLogicalRolloverEvenWhenPreviousPublishWasAfterMidnight() {
        let three = noon.addingTimeInterval(15 * 3600)
        let four = three.addingTimeInterval(3600)
        var snap = sample(three)
        XCTAssertEqual(snap.forDisplay(at: three, calendar: utc).recovery, 79)
        XCTAssertNil(snap.forDisplay(at: four, calendar: utc).recovery)
        XCTAssertTrue(WidgetSnapshot.liveUpdateRequiresFullBuild(previous: snap, now: four, calendar: utc))
        snap.scoreDay = "2026-01-02"
        XCTAssertEqual(snap.forDisplay(at: three, calendar: utc).recovery, 79)
        XCTAssertEqual(snap.forDisplay(at: four, calendar: utc).recovery, 79)
    }

    func testTimelineCanRetirePulseAndScoresEvenWhenTheAppStaysClosed() {
        let snap = sample(noon)
        let dates = snap.timelineDates(from: noon, calendar: utc)
        XCTAssertEqual(dates.first, noon)
        XCTAssertTrue(dates.contains { snap.heartReading(at: $0).stale })
        XCTAssertTrue(dates.contains { snap.heartReading(at: $0).bpm == nil })
        XCTAssertTrue(dates.contains { snap.forDisplay(at: $0, calendar: utc).recovery == nil })
        XCTAssertTrue(zip(dates, dates.dropFirst()).allSatisfy { $1.timeIntervalSince($0) >= 300 })
        XCTAssertLessThanOrEqual(dates.count, 5)
    }

    func testAnUnchangedStreamRenewsItsTimelineInfrequentlyAndStopsOnSilence() {
        var stored: WidgetSnapshot?
        var requests: [Int] = []
        for minute in 0...21 {
            var next = sample(noon.addingTimeInterval(Double(minute * 60)))
            if minute > 10 { next.heartSampleAt = stored?.heartSampleAt }
            let reload = WidgetSnapshot.renderedContentChanged(from: stored, to: next)
            if reload { requests.append(minute) }
            if reload || next.hasNewHeartPoint(after: stored) {
                next.timelineRequestedAt = reload ? next.updated : stored?.timelineRequestedAt
                stored = next.recordingTrace(stored?.hrSeries ?? [])
            }
        }
        XCTAssertEqual(requests, [0, 5, 10])
        XCTAssertEqual(stored?.hrSeries?.count, 11)
    }

    func testRollingBackTheClockDoesNotReenableCachedValues() {
        var snap = sample(noon)
        snap.heartSampleAt = noon.addingTimeInterval(-90)
        let earlier = noon.addingTimeInterval(-60)
        let visible = snap.forDisplay(at: earlier, calendar: utc)
        XCTAssertNil(visible.bpm)
        XCTAssertNil(visible.recovery)
        XCTAssertNil(visible.connected)
        XCTAssertNil(snap.heartReading(at: earlier).bpm)
        XCTAssertTrue(WidgetSnapshot.renderedContentChanged(from: snap, to: sample(earlier)))
    }

    /// Both clock changes move the elapsed duration, never the displayed 04:00.
    @MainActor
    func testLogicalDayMatchesTodayAtBothClockChangesWithZeroEffort() throws {
        let cases = [("Europe/Berlin", 3, 29, "2026-03-28", 10_800),
                     ("Europe/Berlin", 10, 25, "2026-10-24", 18_000),
                     ("Australia/Lord_Howe", 4, 5, "2026-04-04", 16_200),
                     ("Australia/Lord_Howe", 10, 4, "2026-10-03", 12_600),
                     ("America/Santiago", 9, 6, "2026-09-05", 10_800)]
        for (zone, month, day, prior, elapsed) in cases {
            var cal = Calendar(identifier: .gregorian)
            cal.timeZone = try XCTUnwrap(TimeZone(identifier: zone))
            let end = try XCTUnwrap(cal.date(from: DateComponents(year: 2026, month: month, day: day, hour: 4)))
            let start = cal.startOfDay(for: end)
            XCTAssertEqual(Int(end.timeIntervalSince(start)), elapsed, zone)
            let justBefore = end.addingTimeInterval(-1)
            let priorStart = cal.startOfDay(for: start.addingTimeInterval(-1))
            XCTAssertEqual(Repository.logicalDayStart(justBefore, calendar: cal), priorStart, zone)
            XCTAssertEqual(Repository.logicalDayStart(end, calendar: cal), start, zone)
            var snap = sample(start)
            snap.scoreDay = prior
            snap.effort = 0
            snap.effortDisplay = "0.0"
            XCTAssertEqual(snap.forDisplay(at: justBefore, calendar: cal).effort, 0, zone)
            XCTAssertNil(snap.forDisplay(at: end, calendar: cal).effort, zone)
            XCTAssertTrue(snap.timelineDates(from: start, calendar: cal).contains(end), zone)
            XCTAssertFalse(WidgetSnapshot.liveUpdateRequiresFullBuild(previous: snap, now: justBefore, calendar: cal), zone)
            XCTAssertTrue(WidgetSnapshot.liveUpdateRequiresFullBuild(previous: snap, now: end, calendar: cal), zone)
            var priorNight = sample(start.addingTimeInterval(-7200))
            priorNight.scoreDay = prior
            XCTAssertTrue(priorNight.timelineDates(from: priorNight.updated, calendar: cal).contains(end), zone)
            // A new local row already banked before 04:00 remains visible across the change.
            snap.scoreDay = String(format: "2026-%02d-%02d", month, day)
            XCTAssertEqual(snap.forDisplay(at: justBefore, calendar: cal).effort, 0, zone)
            XCTAssertEqual(snap.forDisplay(at: end, calendar: cal).effort, 0, zone)
        }
    }

    func testDisconnectThenEmptyCompletionCanNeverRefreshThePreviousNightOrRevivePulse() throws {
        let start = noon.addingTimeInterval(11 * 3600 + 55 * 60)
        var snap = sample(start).recordingTrace([])
        snap.stressDay = WidgetSnapshot.localDayNumber(start, calendar: utc)
        snap.stressSeries = [StressPoint(ts: Int64(start.timeIntervalSince1970) - 3300, level: 1.3)]
        let midnight = start.addingTimeInterval(5 * 60)
        XCTAssertEqual(snap.stressTimelineDates(from: start, calendar: utc), [start, midnight])
        XCTAssertEqual(snap.stressTimelineDates(from: midnight, calendar: utc), [midnight])
        XCTAssertTrue(snap.stressCurve(now: midnight, calendar: utc).isEmpty)
        // A pre-upgrade stamp from west of UTC can match the new date. Its point cannot.
        snap.stressDay = WidgetSnapshot.localDayNumber(midnight, calendar: utc)
        XCTAssertTrue(snap.stressCurve(now: midnight, calendar: utc).isEmpty)
        let restart = start.addingTimeInterval(6 * 3600)
        snap = try JSONDecoder().decode(WidgetSnapshot.self, from: JSONEncoder().encode(snap))
        XCTAssertNil(snap.forDisplay(at: restart, calendar: utc).recovery)
        XCTAssertTrue(snap.stressCurve(now: restart, calendar: utc).isEmpty)
        // A live reading returns. An empty completion, a replay or a battery update may rewrite
        // the snapshot but cannot make yesterday's daily or hourly results current.
        snap.connected = true
        snap.updated = restart
        snap.heartSampleAt = restart
        snap.bpm = 65
        XCTAssertEqual(snap.forDisplay(at: restart, calendar: utc).bpm, 65)
        XCTAssertNil(snap.forDisplay(at: restart, calendar: utc).recovery)
        snap.updated = restart.addingTimeInterval(901)
        XCTAssertNil(snap.heartReading(at: snap.updated).bpm)
        XCTAssertTrue(snap.stressCurve(now: snap.updated, calendar: utc).isEmpty)
        snap.scoreDay = "2026-01-02"
        snap.recovery = 51
        XCTAssertEqual(snap.forDisplay(at: snap.updated, calendar: utc).recovery, 51)
        // Rolling the clock back must not make this result visible early, or relabel a future point.
        snap.stressDay = WidgetSnapshot.localDayNumber(snap.updated, calendar: utc)
        snap.stressSeries = [StressPoint(ts: Int64(snap.updated.timeIntervalSince1970), level: 1.6)]
        XCTAssertTrue(snap.stressCurve(now: restart, calendar: utc).isEmpty)
        XCTAssertEqual(snap.stressCurve(now: snap.updated, calendar: utc).count, 1)
    }

    func testWidgetEndOfDayMatchesAndroidCalendarEvenWestOfGreenwich() throws {
        let knownDay = 20_454 // 2026-01-01, local Gregorian day since 1970-01-01
        for name in ["America/New_York", "America/Los_Angeles", "UTC", "Europe/Berlin", "Asia/Kathmandu"] {
            var cal = utc
            cal.timeZone = try XCTUnwrap(TimeZone(identifier: name))
            let time = try XCTUnwrap(cal.date(from: DateComponents(year: 2026, month: 1, day: 1, hour: 12)))
            XCTAssertEqual(WidgetSnapshot.localDayNumber(time, calendar: cal), knownDay, name)
            XCTAssertEqual(StressDayCurve.localDayNumber(time, calendar: cal), knownDay, name)
        }
    }

    // Hash complete display decisions for real local dates on both sides of clock changes.
    // Mirror the trace in WidgetEvidenceTest.kt. Include exact boundary seconds.
    static func overnightEvidenceTrace() -> (Int, UInt64) {
        var hash: UInt64 = 14_695_981_039_346_656_037
        var count = 0
        let dates = [1767225600, 1772928000, 1774742400, 1792886400, 1793491200, 1798675200]
        let ages = [-1, 0, 120, 121, 900, 901, 10_801]
        let zones = ["UTC", "America/New_York", "America/Los_Angeles", "Europe/Berlin", "Asia/Kathmandu"]
        for name in zones {
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = TimeZone(identifier: name)!
            for midnight in dates {
                for shift in [-1, 0, 3599, 7200, 10_800, 14_399, 14_400, 17_999, 18_000, 28_800, 32_400, 43_200] {
                    let time = Date(timeIntervalSince1970: Double(midnight + shift))
                    let local = WidgetSnapshot.localDayNumber(time, calendar: calendar)
                    for delta in [-2, -1, 0, 1] {
                        let day = calendar.date(byAdding: .day, value: delta, to: time)!
                        let c = calendar.dateComponents([.year, .month, .day], from: day)
                        let key = String(format: "%04d-%02d-%02d", c.year!, c.month!, c.day!)
                        for age in ages {
                            let at = time.addingTimeInterval(-Double(age))
                            var snap = WidgetSnapshot(recovery: 0, bpm: 63, batteryPct: nil,
                                                      bonded: true, updated: time)
                            snap.scoreDay = key
                            snap.heartSampleAt = at
                            let read = snap.heartReading(at: time)
                            let charge = snap.forDisplay(at: time, calendar: calendar).recovery
                            let bits = local * 8 + (charge == 0 ? 4 : 0)
                                + (read.bpm == 63 ? 2 : 0) + (read.stale ? 1 : 0)
                            hash = (hash ^ UInt64(bits)) &* 1_099_511_628_211
                            count += 1
                        }
                    }
                }
            }
        }
        return (count, hash)
    }

    func testOvernightEvidenceMatchesAndroidAcrossClocksAndMissingDays() {
        let (count, hash) = Self.overnightEvidenceTrace()
        XCTAssertEqual(count, 10_080)
        XCTAssertEqual(hash, 1_952_011_281_482_216_581)
    }

    func testUndatedWidgetUsesOnlySelectedDayAndRestFromThatDay() throws {
        let app = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        let source = try String(contentsOf: app.appendingPathComponent("StrandiOS/Widgets/WidgetPublish.swift"), encoding: .utf8)
        XCTAssertTrue(source.contains("Repository.resolveToday("))
        XCTAssertFalse(source.contains("restSeries.last?.value"))
        XCTAssertTrue(source.contains("model.repo.glanceRest(for: day)"))
        let watch = try String(contentsOf: app.appendingPathComponent("Strand/Data/WatchSessionBridge.swift"), encoding: .utf8)
        XCTAssertTrue(watch.contains("model.repo.glanceRest(for: day)"))
        XCTAssertFalse(watch.contains("TodayView.freshRestScore("))
        XCTAssertTrue(source.contains("logicalKey == Repository.logicalDayKey(finished)"))
        XCTAssertTrue(source.contains("model.lastHeartSampleAt"))
        XCTAssertTrue(source.contains("snap.hasNewHeartPoint(after: previous)"))
    }
}
