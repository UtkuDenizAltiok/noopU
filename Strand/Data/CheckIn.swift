import Foundation
import StrandAnalytics
import WhoopStore

/// The developer's morning check-in (handbook `features/lab.md`): three questions on 1-to-5 scales, one for each
/// of the three morning numbers NOOP works out, and whether last night's detected sleep times were right, so the
/// developer can compare the scores and the sleep detection with the wearer's own account over weeks.
///
/// Why these three, on these scales: self-reported well-being tracks training load more sensitively and
/// consistently than common objective measures (Saw, Main and Gastin, Br J Sports Med 2016;50:281-291), and the
/// usual short form is a morning questionnaire of a few items scored 1 to 5 (McLean et al., Int J Sports Physiol
/// Perform 2010;5:367-383). Every item is worded so that 5 is the good end, the way McLean's items are, so each
/// answer is compared with its score in the same direction.
///
/// Answers are journal numbers (`Repository.saveJournalNumeric`) under fixed questions: they live in the
/// database, ride every backup and need no new table. Opt-in, default off.
enum CheckIn {

    /// The setting that switches the check-in on. Off unless the wearer turns it on.
    static let enabledKey = "checkIn.enabled"
    /// "Not now" asks again after this moment (unix seconds), so a wearer who opens NOOP in the night and is
    /// going back to sleep is asked again in the morning instead of losing the day's check-in.
    static let snoozedUntilKey = "checkIn.snoozedUntil"
    /// The logical day "Skip today" was chosen for: no more asking that day.
    static let skippedDayKey = "checkIn.skippedDay"
    /// The moment the wearer asked to answer now (the Test Centre's button), as unix seconds.
    static let requestKey = "checkIn.requestedAt"

    /// How long "Not now" waits before asking again.
    static let snoozeMinutes = 60
    /// How long before the wearer's usual wake time the check-in may first be offered. Opening NOOP at 04:30
    /// in the middle of the night is not the morning; 90 minutes before the usual wake still lets an early day
    /// be answered.
    static let wakeLeadMinutes = 90

    /// The answer scale.
    static let unsure = 0  // UI only. Never written as a score.
    static let scale = 1...5

    /// One question.
    enum Item: String, CaseIterable, Identifiable {
        case rested, slept, relaxed
        var id: String { rawValue }

        /// The journal question an answer is stored under. Never translated and never renamed: answers join
        /// on it in the database and in every backup, on both platforms.
        var journalQuestion: String {
            switch self {
            case .rested:  return "Check-in: rested (1-5)"
            case .slept:   return "Check-in: slept well (1-5)"
            case .relaxed: return "Check-in: relaxed (1-5)"
            }
        }

        /// The score this answer is set against: Charge, Rest and Stress.
        var comparedWith: String {
            switch self {
            case .rested:  return "recovery"
            case .slept:   return "sleep_performance"
            case .relaxed: return "stress"
            }
        }
    }

    /// The three journal questions, in order.
    static var journalQuestions: [String] { Item.allCases.map(\.journalQuestion) }

    /// An explicit "Not sure" counts as an answer but is never a number in a correlation.
    static func isComplete<T>(_ answers: [String: T]) -> Bool {
        Item.allCases.allSatisfy { answers[$0.journalQuestion] != nil }
    }

    /// The hours of the local day in which the check-in is offered: from the 04:00 day rollover to 14:00.
    /// Asked later, the answer would describe the afternoon rather than the morning the scores describe.
    static let offerHours = 4..<14

    /// The wearer's usual wake time, in minutes after local midnight: the median of the given nights' wake
    /// times. Nil with fewer than three nights, when it is not yet known.
    static func usualWakeMinute(_ wakeMinutesOfDay: [Int]) -> Int? {
        guard wakeMinutesOfDay.count >= 3 else { return nil }
        let sorted = wakeMinutesOfDay.sorted()
        return sorted[sorted.count / 2]
    }

    /// The first minute of the day the check-in may be offered: 04:00, or `wakeLeadMinutes` before the usual
    /// wake time when that is later.
    static func earliestOfferMinute(usualWakeMinute: Int?) -> Int {
        let rollover = offerHours.lowerBound * 60
        guard let usualWakeMinute else { return rollover }
        return max(rollover, usualWakeMinute - wakeLeadMinutes)
    }

    /// Whether to offer the check-in now: switched on, the app open in front of the wearer, inside the morning
    /// hours and not before the earliest minute, not skipped today, not snoozed, and not yet answered today.
    /// "Open in front" matters on a phone: iOS wakes NOOP in the background for the strap's syncs, and nobody
    /// would see a check-in offered then.
    static func shouldOffer(enabled: Bool, appIsActive: Bool, minuteOfDay: Int, earliestMinute: Int,
                            skippedToday: Bool, snoozed: Bool, answeredToday: Bool) -> Bool {
        enabled && appIsActive && offerHours.contains(minuteOfDay / 60) && minuteOfDay >= earliestMinute
            && !skippedToday && !snoozed && !answeredToday
    }

    /// Whether last night's detected sleep times were right: 1 right, 0 wrong. Stored like the answers, under a
    /// fixed question. A correction the wearer then makes on the Sleep tab is stored in the sleep session itself
    /// (`CachedSleepSession.userEdited`, `startTsAdjusted`), next to the detected times, so the developer can
    /// measure the detection's error from the backup.
    static let sleepTimesQuestion = "Check-in: sleep times right (1/0)"

    /// Keep the same groups for both the question and its usual-wake schedule.
    /// Count recorded blocks only. A bridged gap supplies no evidence of sleep.
    private static func nights(_ sessions: [CachedSleepSession], offsetSec: Int) -> [[CachedSleepSession]] {
        var seen = Set<Int>()
        let valid = sessions.filter {
            $0.effectiveStartTs >= 0 && $0.endTs > $0.effectiveStartTs && seen.insert($0.startTs).inserted
        }
        let blocks = valid.map { SleepStageTotals.NightBlock(start: $0.effectiveStartTs, end: $0.endTs) }
        return SleepStageTotals.bridgedNightGroups(blocks, offsetSec: offsetSec).compactMap { group in
            guard group.indices.reduce(0, { $0 + blocks[$1].durationS }) >= minimumNightMinutes * 60 else { return nil }
            return group.indices.map { valid[$0] }.sorted { $0.effectiveStartTs < $1.effectiveStartTs }
        }
    }

    /// Use the same displayed times as Sleep. Keep early fragments of a long night
    /// even if only its final block ended within the last 18 hours.
    static func lastNight(_ sessions: [CachedSleepSession], now: Date,
                          offsetSec: Int) -> (blocks: [CachedSleepSession], times: SleepClockTimes.Times)? {
        let nowTs = Int(now.timeIntervalSince1970)
        let groups = nights(sessions.filter { $0.endTs <= nowTs }, offsetSec: offsetSec)
        guard let last = groups.max(by: { ($0.last?.endTs ?? 0) < ($1.last?.endTs ?? 0) }),
              let times = SleepClockTimes.of(last), times.woke >= nowTs - 18 * 3600 else { return nil }
        return (last, times)
    }

    /// The shortest night the question asks about: a nap is not "last night".
    static let minimumNightMinutes = 180

    /// The wake times (minutes after local midnight) of the nights among `sessions`, for `usualWakeMinute`:
    /// each bridged night of at least `minimumNightMinutes` whose wake falls between 03:00 and 14:00.
    static func wakeMinutes(_ sessions: [CachedSleepSession], offsetSec: Int,
                            calendar: Calendar = .current) -> [Int] {
        nights(sessions, offsetSec: offsetSec).compactMap { blocks -> Int? in
            guard let times = SleepClockTimes.of(blocks) else { return nil }
            let parts = calendar.dateComponents([.hour, .minute],
                                                from: Date(timeIntervalSince1970: TimeInterval(times.woke)))
            guard let hour = parts.hour, let minute = parts.minute, (3..<14).contains(hour) else { return nil }
            return hour * 60 + minute
        }
    }

    // Diary estimates are optional and deliberately separate from measured sleep boundaries.
    enum Timing: String, Codable { case right, wrong, unsure }

    /// The answer belongs to the displayed night. Avoid attaching scores from a
    /// different device or dashboard revision if a sync finishes while the sheet is open.
    struct Evidence: Equatable {
        let device: String
        let revision: Int
    }

    struct Snapshot: Codable, Equatable {
        let capturedAt: Int
        let manual: Bool
        let updating: Bool
        let charge: Double?
        let rest: Double?
        let stress: Double?
        let shownStart: Int?
        let shownEnd: Int?
        let timing: Timing?
        let bedEstimate: Int?
        let upEstimate: Int?

        // Older notes decode without this field and stay out of build-specific comparisons.
        var build: Int? = nil
        // Only retained in the journal and full backup. Never included in Report.
        var captureIssues: [String]? = nil
        var utcOffsetMinutes: Int? = nil

        static let prefix = "NOOP check-in v1 "

        func checked(shown: Evidence, saved: Evidence) -> Self {
            var reasons = captureIssues ?? []
            if shown.device != saved.device { reasons.append("sourceChanged") }
            if shown.revision != saved.revision { reasons.append("revisionChanged") }
            if updating && reasons.isEmpty { reasons.append("updating") }
            let unstable = updating || shown != saved || reasons.contains(where: { $0 != "noDay" })
            let valid: (Double?, Double) -> Double? = { value, high in
                guard !unstable, !reasons.contains("noDay"), let value, value.isFinite, (0...high).contains(value) else { return nil }
                return value
            }
            return Self(capturedAt: capturedAt, manual: manual, updating: unstable,
                        charge: valid(charge, 100), rest: valid(rest, 100), stress: valid(stress, 3),
                        shownStart: shownStart, shownEnd: shownEnd, timing: timing,
                        bedEstimate: bedEstimate, upEstimate: upEstimate, build: build,
                        captureIssues: reasons.isEmpty ? nil : reasons, utcOffsetMinutes: utcOffsetMinutes)
        }

        static func read(_ note: String?) -> Self? {
            guard let note, note.hasPrefix(prefix) else { return nil }
            return try? JSONDecoder().decode(Self.self, from: Data(note.dropFirst(prefix.count).utf8))
        }

        var note: String? {
            guard let data = try? JSONEncoder().encode(self) else { return nil }
            return Self.prefix + String(decoding: data, as: UTF8.self)
        }
    }

    /// Record simultaneous causes, including a sync interrupted by a day change.
    static func captureIssues(day: String, atOpen: String, atSave: String, manual: Bool,
                              morning: Bool, syncing: Bool, computing: Bool, hasRow: Bool) -> [String] {
        var issues = [String]()
        if day != atOpen || day != atSave { issues.append("dayChanged") }
        if !manual && !morning { issues.append("outsideMorning") }
        if syncing { issues.append("syncPending") }
        if computing { issues.append("computing") }
        if !hasRow { issues.append("noDay") }
        return issues
    }

    /// Keep a time on the local clock, in quarter hours from midnight. Midnight is a valid answer.
    static func diaryMinute(_ minute: Int?, timing: Timing?) -> Int? {
        guard timing == .wrong, let minute, (0..<1440).contains(minute), minute % 15 == 0 else { return nil }
        return minute
    }

    /// A check-in belongs to exactly one day. It can soften a suggestion, never encourage more exertion.
    static func easeOff(rested: Double?, day: String?, today: String, level: ReadinessEngine.Level) -> Bool {
        guard day == today, rested == 1 || rested == 2 else { return false }
        return level == .primed || level == .balanced
    }

    static let didSave = Notification.Name("NOOP.checkInSaved")

    /// One transaction keeps each set of answers and the score context together, even across a sync.
    static func entries(day: String, answers: [Item: Int], snapshot: Snapshot) -> [JournalEntry] {
        guard let note = snapshot.note else { return [] }
        var rows: [JournalEntry] = []
        for item in Item.allCases {
            guard let value = answers[item], value == unsure || scale.contains(value) else { return [] }
            rows.append(JournalEntry(day: day, question: item.journalQuestion, answeredYes: true,
                                     notes: item == .rested ? note : nil, numericValue: value == unsure ? nil : Double(value)))
        }
        if let timing = snapshot.timing, snapshot.shownStart != nil, snapshot.shownEnd != nil {
            rows.append(JournalEntry(day: day, question: sleepTimesQuestion, answeredYes: true,
                                     notes: nil, numericValue: timing == .unsure ? nil : (timing == .right ? 1 : 0)))
        }
        return rows
    }

    static func completedDays(_ entries: [JournalEntry]) -> Int {
        let answers = entries.filter { journalQuestions.contains($0.question) }
        return Dictionary(grouping: answers, by: \.day).values.filter {
            Set($0.map(\.question)).count == journalQuestions.count
        }.count
    }
}
