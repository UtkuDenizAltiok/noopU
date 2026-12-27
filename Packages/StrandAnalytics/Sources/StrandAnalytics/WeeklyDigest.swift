import Foundation

// WeeklyDigest.swift — a deterministic, offline "week in review".
//
// Pure, deterministic, DB-free. Given the daily series for each tracked metric
// (keyed by "yyyy-MM-dd"), this builds a Monday-anchored "this week" summary:
//
//   • per-metric this-week SeriesStat (mean / median / min / max / SD / slope),
//   • week-over-week PeriodComparison (this week vs the immediately preceding
//     Mon–Sun week), reusing ComparisonEngine.compare,
//   • a "vs baseline" delta: this-week mean against a trailing baseline mean
//     (the prior `baselineWeeks` complete weeks before this one),
//   • a sleep-consistency read (SD of the night's values across the week — lower
//     is steadier),
//   • a strain-vs-recovery balance read (is Effort outrunning Charge this week?),
//   • the 1–3 biggest movers ranked by normalised week-over-week change, and
//   • 1–2 plain-English focal points, rendered the way BehaviorInsights.sentence
//     renders an effect.
//
// It deliberately consumes plain [String: Double] day→value maps (not a DB row
// type) so StrandAnalytics stays decoupled from WhoopStore: the UI layer pulls
// recovery/strain/sleep/RHR/HRV out of its own DailyMetric shape and hands them
// in. No AI is required — narration is an optional later layer that can take this
// struct as input.
//
// Week math is timezone/locale-free: weekday is computed from the "yyyy-MM-dd"
// string with a pure Sakamoto/Zeller day-of-week, and week windows are produced
// as inclusive "yyyy-MM-dd" string ranges, so the split matches the day strings
// AnalyticsEngine emits exactly (string comparison is chronological for ISO days).

// MARK: - Tracked metric

/// The five headline metrics a weekly digest reports on.
public enum WeeklyMetric: String, CaseIterable, Sendable {
    case charge   // recovery, 0–100
    case effort   // strain / Effort, 0–100
    case rest     // sleep performance composite, 0–100
    case rhr      // resting heart rate, bpm
    case hrv      // heart-rate variability, ms

    /// Human label for the metric (matches the rest of the app's naming).
    public var label: String {
        switch self {
        case .charge: return "Charge"
        case .effort: return "Effort"
        case .rest:   return "Rest"
        case .rhr:    return "Resting HR"
        case .hrv:    return "HRV"
        }
    }

    /// Display unit suffix (empty for the unitless 0–100 scores).
    public var unit: String {
        switch self {
        case .charge, .effort, .rest: return ""
        case .rhr: return "bpm"
        case .hrv: return "ms"
        }
    }

    /// True when a HIGHER value is the better outcome. Resting HR is the lone
    /// metric where lower is better, so "up" is framed negatively for it.
    public var higherIsBetter: Bool {
        switch self {
        case .rhr: return false
        default:   return true
        }
    }

    /// A coarse "typical day-to-day range" used to normalise week-over-week deltas
    /// so movers on different scales (a 6 ms HRV swing vs a 4 bpm RHR swing) can be
    /// ranked against each other. Deliberately conservative, deterministic constants
    /// (not personal baselines) so ranking is stable and explainable.
    public var typicalSpread: Double {
        switch self {
        case .charge: return 12.0   // recovery points
        case .effort: return 12.0   // Effort points
        case .rest:   return 12.0   // Rest points
        case .rhr:    return 4.0    // bpm
        case .hrv:    return 8.0    // ms
        }
    }
}

// MARK: - Per-metric line

/// One metric's line in the weekly digest.
public struct WeeklyMetricSummary: Equatable, Sendable {
    public let metric: WeeklyMetric
    /// This-week stats (Mon–Sun). `.empty` when the week has no readings.
    public let thisWeek: SeriesStat
    /// This week vs the immediately preceding Mon–Sun week.
    public let weekOverWeek: PeriodComparison
    /// Mean over the trailing baseline window (the `baselineWeeks` complete weeks
    /// before this one), or nil when there were no baseline readings.
    public let baselineMean: Double?
    /// thisWeek.mean − baselineMean, or nil when baselineMean is nil.
    public let vsBaseline: Double?

    public init(metric: WeeklyMetric, thisWeek: SeriesStat,
                weekOverWeek: PeriodComparison, baselineMean: Double?,
                vsBaseline: Double?) {
        self.metric = metric
        self.thisWeek = thisWeek
        self.weekOverWeek = weekOverWeek
        self.baselineMean = baselineMean
        self.vsBaseline = vsBaseline
    }

    /// Signed week-over-week change in the metric's own units (this − last).
    public var wowDelta: Double { weekOverWeek.delta }

    /// Direction of the week-over-week change expressed as GOOD / BAD / FLAT,
    /// folding in `higherIsBetter` (so a RHR rise reads as "worse"). 0 when flat
    /// or a period is empty.
    public var wowGoodness: Int {
        guard metric != .effort, weekOverWeek.direction != 0 else { return 0 }
        let up = weekOverWeek.direction > 0
        let good = (up == metric.higherIsBetter)
        return good ? 1 : -1
    }

    /// The week-over-week change scaled by the metric's typical spread, so movers
    /// on different units are comparable. 0 when a period is empty.
    public var normalisedMove: Double {
        guard weekOverWeek.current.n > 0, weekOverWeek.previous.n > 0 else { return 0 }
        let s = metric.typicalSpread
        return s > 0 ? wowDelta / s : 0
    }

    /// True when the week-over-week comparison rests on a sparse side: both weeks
    /// carry at least one reading, but either has fewer than
    /// `WeeklyDigestEngine.minDaysForFocus` days. A rough comparison still shows its
    /// raw arrow + %, but the UI shouldn't dress it in a confident good/bad verdict —
    /// a 43% "drop" off 2 days isn't a trend (the #463 chips-vs-summary contradiction).
    public var isRoughComparison: Bool {
        let cur = weekOverWeek.current.n
        let prev = weekOverWeek.previous.n
        guard cur > 0, prev > 0 else { return false }
        return cur < WeeklyDigestEngine.minDaysForFocus
            || prev < WeeklyDigestEngine.minDaysForFocus
    }
}

// MARK: - Digest

/// The complete week-in-review.
public struct WeeklyDigest: Equatable, Sendable {
    /// The Monday that anchors "this week" ("yyyy-MM-dd").
    public let weekStart: String
    /// The Sunday that ends "this week" ("yyyy-MM-dd").
    public let weekEnd: String
    /// Per-metric summaries, in WeeklyMetric.allCases order.
    public let metrics: [WeeklyMetricSummary]
    /// Number of distinct days this week that carried at least one reading.
    public let daysWithData: Int
    /// Sleep-consistency: SD of this week's Rest values (lower = steadier). nil when
    /// fewer than 2 Rest nights this week. In Rest points.
    public let sleepConsistencySD: Double?
    /// Strain-vs-recovery balance read for the week (see `BalanceRead`).
    public let balance: BalanceRead
    public let training: WeeklyEffortComparison
    /// 1–2 plain-English focal points, most salient first.
    public let focalPoints: [String]

    public init(weekStart: String, weekEnd: String, metrics: [WeeklyMetricSummary],
                daysWithData: Int, sleepConsistencySD: Double?, balance: BalanceRead,
                focalPoints: [String], training: WeeklyEffortComparison = .init()) {
        self.weekStart = weekStart
        self.weekEnd = weekEnd
        self.metrics = metrics
        self.daysWithData = daysWithData
        self.sleepConsistencySD = sleepConsistencySD
        self.balance = balance
        self.training = training
        self.focalPoints = focalPoints
    }

    /// Look up one metric's summary.
    public func summary(_ metric: WeeklyMetric) -> WeeklyMetricSummary? {
        metrics.first { $0.metric == metric }
    }

    /// True when no metric carried a single reading this week (caller can show an
    /// empty state instead of a digest).
    public var isEmpty: Bool { daysWithData == 0 }

    public var hasComparableReading: Bool {
        WeeklyDigestEngine.hasComparableReading(metrics)
    }
}

/// How this week's Effort (strain) sat against this week's Charge (recovery).
public enum BalanceRead: String, Equatable, Sendable {
    // Keep the original raw values for existing diagnostic exports.
    case overreaching, balanced, underloaded, insufficient

    public var sentence: String {
        switch self {
        case .overreaching: return "Effort exceeded the daily range on one or more days."
        case .balanced: return "Effort stayed in the daily range on all compared days."
        case .underloaded: return "Effort fell below the daily range on one or more days."
        case .insufficient: return "A comparison needs three finished days with both Charge and Effort."
        }
    }
}

/// Count completed, paired days using the same Charge reference and printed Effort as Today.
/// These are counts, independent of the weekly averages. No conclusion about fitness or illness.
public struct WeeklyEffortComparison: Equatable, Sendable {
    public private(set) var above = 0
    public private(set) var below = 0
    public private(set) var within = 0
    public var count: Int { above + below + within }
    public init() {}

    public func adding(charge: Double?, effort: Double?, on21: Bool) -> Self {
        guard let band = StrainScorer.chargeBand21(charge),
              let effort, (0...100).contains(effort) else { return self }
        let value = on21 ? StrainScorer.roundedEffortTenth(effort * 0.21) : effort.rounded()
        func limit(_ n: Int) -> Double {
            on21 ? Double(n) : StrainScorer.effortValue(fromWhoopStrain: Double(n)).rounded()
        }
        var next = self
        if value > limit(band.upperBound) { next.above += 1 }
        else if value < limit(band.lowerBound) { next.below += 1 }
        else { next.within += 1 }
        return next
    }

    public var balance: BalanceRead {
        guard count >= WeeklyDigestEngine.minDaysForFocus else { return .insufficient }
        if within == count { return .balanced }
        return above >= below ? .overreaching : .underloaded
    }
}

public enum WeeklyDigestEngine {
    /// Kept for compatibility with earlier clients. Weekly summaries now use daily Effort ranges.
    @available(*, deprecated, message: "Use WeeklyEffortComparison for daily ranges.")
    static let balanceBand: Double = 10.0

    public static let noPreviousReadings = "There are no readings from the previous week to compare."
    public static let noSharedReadings = "A comparison needs the same reading on at least three days in each week."

    static func hasComparableReading(_ summaries: [WeeklyMetricSummary]) -> Bool {
        summaries.contains { $0.weekOverWeek.current.n >= minDaysForFocus &&
                             $0.weekOverWeek.previous.n >= minDaysForFocus }
    }

    /// How many complete weeks before "this week" form the vs-baseline comparison.
    public static let baselineWeeks: Int = 4
    /// Minimum days each side needs before a week-over-week move is "real" enough
    /// to surface as a focal point (guards against a 1-day week swinging wildly).
    public static let minDaysForFocus: Int = 3

    // MARK: - Entry point

    /// Build the weekly digest anchored on the Monday of the week containing
    /// `anchorDay` ("yyyy-MM-dd", typically today).
    ///
    /// - Parameters:
    ///   - byMetric: per-metric day→value maps. Missing metrics / days are simply
    ///     absent; this is robust to sparse data.
    ///   - anchorDay: any "yyyy-MM-dd" in the target week (we snap to its Monday).
    ///     A non-parseable string yields an all-empty digest.
    ///   - effortDisplayFactor: multiplier applied to EFFORT averages (and the pts
    ///     fallback magnitude) in the rendered focal-point sentences ONLY, so a user
    ///     on the 0–21 Effort scale (#268) never reads a stored 0–100 mean in prose.
    ///     Percent changes are scale-invariant and stay untouched. Defaults to 1.0
    ///     (stored scale).
    ///   - asOfDay: Include readings through this day. Exclude it from finished daily comparisons.
    ///     Omit for a completed week supplied by the caller.
    public static func build(byMetric: [WeeklyMetric: [String: Double]],
                             anchorDay: String,
                             effortDisplayFactor: Double = 1.0,
                             asOfDay: String? = nil) -> WeeklyDigest {
        guard let monday = mondayOfWeek(containing: anchorDay) else {
            return emptyDigest(weekStart: anchorDay, weekEnd: anchorDay)
        }
        // Only these 42 dates can contribute. Look them up in order instead of repeatedly
        // sorting and scanning entire imports. A chart can include a partial current day.
        let sunday = addDays(monday, 6)
        func dates(_ offsets: ClosedRange<Int>) -> [String] {
            offsets.map { addDays(monday, $0) }.filter { day in asOfDay.map { day <= $0 } ?? true }
        }
        let current = dates(0...6)
        let previous = dates(-7 ... -1)
        let baseline = dates((-7 * (baselineWeeks + 1)) ... -8)

        var summaries: [WeeklyMetricSummary] = []
        var daysSeen: Set<String>? = []

        for metric in WeeklyMetric.allCases {
            let series = byMetric[metric] ?? [:]

            var noAccum: Set<String>? = nil
            let thisVals = values(series, metric, current, daysSeen: &daysSeen)
            let lastVals = values(series, metric, previous, daysSeen: &noAccum)
            let baseVals = values(series, metric, baseline, daysSeen: &noAccum)

            let thisStat = ComparisonEngine.stat(thisVals)
            let wow = ComparisonEngine.compare(current: thisVals, previous: lastVals)
            let baseMean: Double? = baseVals.isEmpty ? nil
                : baseVals.reduce(0, +) / Double(baseVals.count)
            let vsBase: Double? = thisStat.n > 0 ? baseMean.map { thisStat.mean - $0 } : nil

            summaries.append(WeeklyMetricSummary(
                metric: metric, thisWeek: thisStat, weekOverWeek: wow,
                baselineMean: baseMean, vsBaseline: vsBase))
        }

        // Sleep consistency: SD of this week's Rest series (lower = steadier).
        let restStat = summaries.first { $0.metric == .rest }?.thisWeek
        let restConsistency: Double? = (restStat?.n ?? 0) >= 2 ? restStat?.stdev : nil

        var training = WeeklyEffortComparison()
        for day in current where day != asOfDay {
            training = training.adding(charge: byMetric[.charge]?[day], effort: byMetric[.effort]?[day],
                                       on21: effortDisplayFactor == 0.21)
        }
        let focal = focalPoints(summaries: summaries,
                                consistencySD: restConsistency,
                                effortDisplayFactor: effortDisplayFactor)

        return WeeklyDigest(
            weekStart: monday, weekEnd: sunday, metrics: summaries,
            daysWithData: (daysSeen ?? []).count, sleepConsistencySD: restConsistency,
            balance: training.balance, focalPoints: focal, training: training)
    }

    // MARK: - Week-over-week changes

    static let focusThreshold: Double = 0.5 // Half a typical spread.

    static func focalPoints(summaries: [WeeklyMetricSummary],
                            consistencySD: Double?,
                            effortDisplayFactor: Double = 1.0) -> [String] {
        // Rank movers by |normalised move|, significant (enough days) first.
        let movers = summaries
            .filter { $0.weekOverWeek.current.n >= minDaysForFocus
                   && $0.weekOverWeek.previous.n >= minDaysForFocus
                   && abs($0.normalisedMove) >= focusThreshold }
            .sorted { abs($0.normalisedMove) > abs($1.normalisedMove) }

        var lines: [String] = []

        if let top = movers.first {
            lines.append(moverSentence(top, effortDisplayFactor: effortDisplayFactor))
        }

        // The daily comparison has its own footer, leaving room for the second mover.
        if movers.count >= 2 {
            lines.append(moverSentence(movers[1], effortDisplayFactor: effortDisplayFactor))
        }

        // Nothing cleared the mover bar. Distinguish three very different reasons:
        //   • the CURRENT week is SPARSE (fewer than minDaysForFocus days in) — we simply
        //     can't call a week-over-week trend yet, even though the per-metric chips may
        //     show a big raw swing off 1–2 days. Saying "a steady week — nothing moved"
        //     there flatly contradicts those chips (the #463 report). Be honest instead.
        //   • the PREVIOUS week is SPARSE (typical new user in week 2): movers are gated
        //     on previous.n ≥ minDaysForFocus, so nothing can surface even when the chips
        //     show big raw %s off last week's 1–2 days — the same #463 contradiction,
        //     mirrored. Same honesty, aimed at last week.
        //   • the week has enough days and genuinely held even — the calm "steady" read.
        if lines.isEmpty {
            let currentDays = summaries.map { $0.weekOverWeek.current.n }.max() ?? 0
            let prevDays = summaries.map { $0.weekOverWeek.previous.n }.max() ?? 0
            if currentDays >= 1 && currentDays < minDaysForFocus {
                let dayWord = currentDays == 1 ? "day" : "days"
                lines.append("Only \(currentDays) \(dayWord) into this week so far, too early to "
                    + "call a week-over-week trend yet.")
            } else if currentDays >= minDaysForFocus, prevDays >= 1, prevDays < minDaysForFocus {
                let dayWord = prevDays == 1 ? "day" : "days"
                lines.append("Last week only had \(prevDays) \(dayWord) of data, so week-over-week "
                    + "changes are rough, not a trend.")
            } else if prevDays == 0 {
                lines.append(noPreviousReadings)
            } else if !hasComparableReading(summaries) {
                lines.append(noSharedReadings)
            } else if let sd = consistencySD, sd <= 6.0 {
                lines.append("A steady week: Rest held even (±\(round1(sd)) pts) and nothing moved much.")
            } else {
                lines.append("A steady week: no metric moved meaningfully from last week.")
            }
        }

        return Array(lines.prefix(2))
    }

    /// Render one mover as a plain-English sentence, the way BehaviorInsights.sentence
    /// renders an effect. Folds in good/bad framing (a Charge rise is "up — good", a
    /// Resting HR rise is "up — worth a look"). `effortDisplayFactor` rescales the
    /// EFFORT averages (and its pts fallback) for display only — % is scale-invariant.
    static func moverSentence(_ s: WeeklyMetricSummary,
                              effortDisplayFactor: Double = 1.0) -> String {
        let f = s.metric == .effort ? effortDisplayFactor : 1.0
        let directionWord = s.wowDelta > 0 ? "up" : (s.wowDelta < 0 ? "down" : "flat")
        let magnitude: String
        if let pct = s.weekOverWeek.pctChange, abs(pct) >= 1 {
            magnitude = "\(roundedInt(abs(pct)))%"
        } else {
            magnitude = "\(round1(abs(s.wowDelta) * f))\(s.metric.unit.isEmpty ? " pts" : " " + s.metric.unit)"
        }
        let frame: String
        switch s.wowGoodness {
        case 1:  frame = ", a good sign"
        case -1: frame = ", worth a look"
        default: frame = ""
        }
        func average(_ mean: Double) -> String {
            if f == 0.21 { return String(StrainScorer.roundedEffortTenth(mean * f)) }
            return String(roundedInt(mean * f))
        }
        let thisAvg = average(s.thisWeek.mean)
        let lastAvg = average(s.weekOverWeek.previous.mean)
        return "\(s.metric.label) is \(directionWord) \(magnitude) week over week"
            + " (avg \(thisAvg) vs \(lastAvg))\(frame)."
    }

    // MARK: - Range extraction

    static func values(_ series: [String: Double], _ metric: WeeklyMetric, _ dates: [String],
                       daysSeen: inout Set<String>?) -> [Double] {
        dates.compactMap { day in
            guard let value = series[day], value.isFinite else { return nil }
            switch metric {
            case .charge, .effort, .rest: guard (0...100).contains(value) else { return nil }
            case .rhr, .hrv: guard value > 0, value <= Double(Int32.max) else { return nil }
            }
            daysSeen?.insert(day)
            return value
        }
    }

    // MARK: - Pure week math (timezone/locale-free)

    /// The Monday (ISO "yyyy-MM-dd") of the week containing `day`. nil if `day`
    /// can't be parsed as a valid yyyy-MM-dd.
    public static func mondayOfWeek(containing day: String) -> String? {
        guard let (y, m, d) = parseYMD(day), let w = weekday(y, m, d) else { return nil }
        // weekday: 0=Sunday … 6=Saturday. Days since Monday: Mon=0 … Sun=6.
        let sinceMonday = (w + 6) % 7
        return addDays(day, -sinceMonday)
    }

    /// Add `n` days (may be negative) to a "yyyy-MM-dd" day, returning "yyyy-MM-dd".
    /// Falls back to the input string if it can't be parsed.
    public static func addDays(_ day: String, _ n: Int) -> String {
        guard let (y, m, d) = parseYMD(day) else { return day }
        let jdn = julianDayNumber(y, m, d) + n
        let (ny, nm, nd) = fromJulianDayNumber(jdn)
        return formatYMD(ny, nm, nd)
    }

    /// Sakamoto's day-of-week: 0=Sunday, 1=Monday … 6=Saturday. nil for an invalid
    /// calendar date.
    static func weekday(_ y: Int, _ m: Int, _ d: Int) -> Int? {
        guard (1...12).contains(m), d >= 1, d <= daysInMonth(y, m) else { return nil }
        let t = [0, 3, 2, 5, 0, 3, 5, 1, 4, 6, 2, 4]
        var yy = y
        if m < 3 { yy -= 1 }
        return (yy + yy / 4 - yy / 100 + yy / 400 + t[m - 1] + d) % 7
    }

    /// Days in a month, leap-year aware.
    static func daysInMonth(_ y: Int, _ m: Int) -> Int {
        switch m {
        case 1, 3, 5, 7, 8, 10, 12: return 31
        case 4, 6, 9, 11:           return 30
        case 2: return isLeap(y) ? 29 : 28
        default: return 0
        }
    }

    static func isLeap(_ y: Int) -> Bool { (y % 4 == 0 && y % 100 != 0) || (y % 400 == 0) }

    /// Parse "yyyy-MM-dd" into integer components, validating the date is real.
    /// Public so UI layers can format week-range labels without re-implementing the
    /// (timezone-free) date parse.
    public static func parseYMD(_ s: String) -> (Int, Int, Int)? {
        let parts = s.split(separator: "-", omittingEmptySubsequences: false)
        guard parts.count == 3,
              let y = Int(parts[0]), let m = Int(parts[1]), let d = Int(parts[2]),
              (1...12).contains(m), d >= 1, d <= daysInMonth(y, m) else { return nil }
        return (y, m, d)
    }

    /// Zero-padded "yyyy-MM-dd".
    static func formatYMD(_ y: Int, _ m: Int, _ d: Int) -> String {
        let yy = y < 1000 ? String(format: "%04d", y) : "\(y)"
        let mm = m < 10 ? "0\(m)" : "\(m)"
        let dd = d < 10 ? "0\(d)" : "\(d)"
        return "\(yy)-\(mm)-\(dd)"
    }

    /// Convert a proleptic-Gregorian date to a Julian Day Number (integer-only,
    /// timezone-free). Used purely for date arithmetic.
    static func julianDayNumber(_ y: Int, _ m: Int, _ d: Int) -> Int {
        let a = (14 - m) / 12
        let yy = y + 4800 - a
        let mm = m + 12 * a - 3
        return d + (153 * mm + 2) / 5 + 365 * yy + yy / 4 - yy / 100 + yy / 400 - 32045
    }

    /// Inverse of `julianDayNumber`.
    static func fromJulianDayNumber(_ jdn: Int) -> (Int, Int, Int) {
        let a = jdn + 32044
        let b = (4 * a + 3) / 146097
        let c = a - (146097 * b) / 4
        let dd = (4 * c + 3) / 1461
        let e = c - (1461 * dd) / 4
        let mm = (5 * e + 2) / 153
        let day = e - (153 * mm + 2) / 5 + 1
        let month = mm + 3 - 12 * (mm / 10)
        let year = 100 * b + dd - 4800 + mm / 10
        return (year, month, day)
    }

    // MARK: - Empty digest

    static func emptyDigest(weekStart: String, weekEnd: String) -> WeeklyDigest {
        let summaries = WeeklyMetric.allCases.map { m in
            WeeklyMetricSummary(metric: m, thisWeek: .empty,
                                weekOverWeek: ComparisonEngine.compare(current: [], previous: []),
                                baselineMean: nil, vsBaseline: nil)
        }
        return WeeklyDigest(weekStart: weekStart, weekEnd: weekEnd, metrics: summaries,
                            daysWithData: 0, sleepConsistencySD: nil,
                            balance: .insufficient, focalPoints: [])
    }

    // MARK: - Formatting helpers (mirror BehaviorInsights)

    static func roundedInt(_ x: Double) -> Int { Int(x.rounded()) }
    static func round1(_ x: Double) -> Double { (x * 10).rounded() / 10 }
}
