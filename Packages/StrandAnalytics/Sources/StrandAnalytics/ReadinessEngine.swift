import Foundation
import WhoopStore

/// On-device "Readiness" intelligence.
///
/// Synthesizes a handful of established, non-medical sports-science signals from the daily-metrics
/// history into a single readiness read plus the drivers behind it. Everything here is a pure,
/// deterministic function of the rows you pass in — no networking, no strap commands, no state.
///
/// Signals and their references:
/// - **HRV readiness** — z-score of today's HRV against the personal trailing baseline. A drop of
///   roughly half a standard deviation flags autonomic fatigue (Plews et al. 2013; Buchheit 2014).
/// - **Resting-HR drift** — elevated resting HR vs baseline is a classic overtraining / illness
///   signal (Lamberts et al. 2004).
/// - **Respiratory-rate drift** — a rise in sleeping respiratory rate is an early illness signal.
/// - **Training load** — compare the last seven days with up to 28 consecutive days.
///   The ratio describes observed effort. It cannot estimate individual injury risk
///   (Impellizzeri et al. 2020, PMID 32502973).
/// - **Training monotony** — mean/SD of daily strain over a week (Foster 1998).
///
/// Not medical advice. These are approximations from a consumer strap; they describe trends in
/// *your own* data, nothing more.
public enum ReadinessEngine {

    // MARK: Output types

    public enum Level: String, Sendable, Equatable {
        case primed       // signals aligned, load supported
        case balanced     // nothing notable either way
        case strained     // one meaningful signal down / load high
        case rundown      // several recovery signals down
        case insufficient // not enough history yet
    }

    public enum Flag: String, Sendable, Equatable {
        case good, neutral, watch, bad
    }

    /// Locale-free numeric evidence. Clients format and localize it at the display boundary.
    public enum Evidence: Sendable, Equatable {
        case metric(value: Double, baseline: Double, unit: String, decimals: Int)
        case trainingLoad(acute: Double, chronic: Double, days: Int)
        case monotony(Double)
    }

    public struct Signal: Sendable, Equatable {
        public let key: String      // "hrv" | "rhr" | "respRate" | "acwr" | "monotony"
        public let label: String    // short human label
        public let evidence: String?
        public let evidenceData: Evidence?
        public let detail: String   // one-line plain-English read
        public let flag: Flag
        public init(key: String, label: String, evidence: String? = nil,
                    evidenceData: Evidence? = nil, detail: String, flag: Flag) {
            self.key = key; self.label = label; self.evidence = evidence
            self.evidenceData = evidenceData; self.detail = detail; self.flag = flag
        }
    }

    public struct Readiness: Sendable, Equatable {
        public let level: Level
        public let headline: String
        public let summary: String
        public let signals: [Signal]
        /// Acute:chronic workload ratio (nil if not enough strain history).
        public let acwr: Double?
        /// Foster training monotony over the last week (nil if not enough strain history).
        public let monotony: Double?
        /// How much history backs this read (HRV/RHR baseline density) — so the card can show
        /// calibrating / building / solid instead of a confident number off a 7-night baseline.
        public let confidence: ScoreConfidence
        public init(level: Level, headline: String, summary: String,
                    signals: [Signal], acwr: Double?, monotony: Double?,
                    confidence: ScoreConfidence = .calibrating) {
            self.level = level; self.headline = headline; self.summary = summary
            self.signals = signals; self.acwr = acwr; self.monotony = monotony
            self.confidence = confidence
        }
    }

    // MARK: Tunables (named so the thresholds are auditable)

    private static let baselineWindow = 30   // days for HRV / RHR / RR baselines
    private static let minBaseline    = 7    // need at least this many baseline nights
    private static let acuteWindow    = 7
    private static let chronicWindow  = 28
    private static let minChronic     = 14   // need at least this much strain history for ACWR

    // MARK: Entry point

    // One slot per calendar day. Repeated rows may agree on one field but conflict on
    // another. Only keep readings on which all copies agree, independent of input order.
    private struct Observation: Hashable {
        let hrv: Double?
        let pulse: Int?
        let breathing: Double?
        let load: Double?

        init(_ row: DailyMetric, matching prior: Observation?) {
            let h = row.avgHrv, p = row.restingHr, b = row.respRateBpm, l = row.strain
            hrv = h.flatMap { $0.isFinite && $0 > 0 && (prior == nil || prior?.hrv == $0) ? $0 : nil }
            pulse = p.flatMap { $0 > 0 && (prior == nil || prior?.pulse == $0) ? $0 : nil }
            breathing = b.flatMap {
                SleepStager.respPlausibleRangeBpm.contains($0) && (prior == nil || prior?.breathing == $0) ? $0 : nil
            }
            load = l.flatMap { $0.isFinite && $0 >= 0 && (prior == nil || prior?.load == $0) ? $0 : nil }
        }
    }

    // The exact bounded window is the cache key. XOR fingerprints could cancel a
    // corrected pair of identical rows or miss the exchange of two days' loads.
    private static let evaluateCache = AnalyticsMemoCache<[Observation?], Readiness>(capacity: 16)

    /// Evaluate the selected calendar day, or the latest supplied day when no date is specified.
    public static func evaluate(days: [DailyMetric], today: String? = nil) -> Readiness {
        let target = today ?? days.lazy.map(\.day).max()
        var window = [Observation?](repeating: nil, count: baselineWindow + 1)
        if let target, let end = TrainingLoadEngine.dayOrdinal(target) {
            let start = end - baselineWindow
            let first = LocalCalendarDate(daysSinceEpoch: start).key
            for row in days where row.day >= first && row.day <= target {
                guard let day = TrainingLoadEngine.dayOrdinal(row.day), (start...end).contains(day) else { continue }
                let index = day - start
                window[index] = Observation(row, matching: window[index])
            }
        }
        return evaluateCache.value(window) { evaluateUncached(window) }
    }

    private static func evaluateUncached(_ window: [Observation?]) -> Readiness {
        guard let latest = window[baselineWindow] else {
            return Readiness(level: .insufficient,
                             headline: "Readiness",
                             summary: "Wear the strap for a few nights and your readiness read will appear here.",
                             signals: [], acwr: nil, monotony: nil)
        }
        let history = window.dropLast()
        let recent = history.suffix(Baselines.staleDays)
        let hrv = recent.contains { $0?.hrv != nil } ? history.compactMap { $0?.hrv } : []
        let pulse = recent.contains { $0?.pulse != nil } ? history.compactMap { $0?.pulse.map(Double.init) } : []

        var signals: [Signal] = []

        // HRV readiness ------------------------------------------------------
        let hrvSignal = zSignal(
            value: latest.hrv,
            baseline: hrv,
            key: "hrv", label: "HRV",
            unit: "ms",
            decimals: 0,
            higherIsBetter: true,
            logDomain: true,   // RD1: lnRMSSD — HRV is right-skewed
            cfg: Baselines.readinessHRVLnCfg,   // RD2: ln-space spine, reject off
            goodText: "Above your usual range",
            neutralText: "in your normal range",
            watchText: "a touch below baseline",
            badText: "Below your usual range")
        if let s = hrvSignal { signals.append(s) }

        // Resting-HR drift ---------------------------------------------------
        let rhrSignal = zSignal(
            value: latest.pulse.map(Double.init),
            baseline: pulse,
            key: "rhr", label: "Resting HR",
            unit: "bpm",
            decimals: 0,
            higherIsBetter: false,
            cfg: Baselines.restingHRCfg,   // RD2: raw-bpm spine, reject off
            goodText: "at or below baseline",
            neutralText: "in your normal range",
            watchText: "running a little high",
            badText: "Higher than usual")
        if let s = rhrSignal { signals.append(s) }

        // Respiratory-rate drift (illness early signal) ----------------------
        // respRateBpm may be a clean cloud value OR a higher-variance on-device RSA estimate, so gate
        // BOTH the latest value and the baseline mean to the plausible sleeping-RR band (8–25 bpm) and
        // use wider resp-only z thresholds (WATCH 1.5 / BAD 2.0) than HRV/RHR so a single noisy night
        // can't flip RUNDOWN. Mirrors the Kotlin reference (#78) for cross-platform parity.
        if let rr = latest.breathing, recent.contains(where: { $0?.breathing != nil }) {
            let base = history.compactMap { $0?.breathing }
            if base.count >= minBaseline, let m = mean(base),
               SleepStager.respPlausibleRangeBpm.contains(m), let sd = sampleSD(base), sd > 0 {
                let z = (rr - m) / sd
                if z >= 2.0 {
                    signals.append(Signal(key: "respRate", label: "Respiratory rate",
                        evidence: evidence(value: rr, baseline: m, unit: "rpm", decimals: 1),
                        evidenceData: .metric(value: rr, baseline: m, unit: "rpm", decimals: 1),
                        detail: "Faster than usual", flag: .bad))
                } else if z >= 1.5 {
                    signals.append(Signal(key: "respRate", label: "Respiratory rate",
                        evidence: evidence(value: rr, baseline: m, unit: "rpm", decimals: 1),
                        evidenceData: .metric(value: rr, baseline: m, unit: "rpm", decimals: 1),
                        detail: "slightly raised vs baseline", flag: .watch))
                }
            }
        }

        // Training Stress Balance (ACWR) + monotony --------------------------
        let hasOvernightComparison = !signals.isEmpty
        var strainSeries: [Double] = []
        for slot in window.suffix(chronicWindow).reversed() {
            guard let load = slot?.load else { break }
            strainSeries.append(load)
        }
        strainSeries.reverse()
        var acwr: Double? = nil
        var monotony: Double? = nil
        if strainSeries.count >= minChronic {
            let acute = mean(Array(strainSeries.suffix(acuteWindow)))!
            let chronic = mean(strainSeries)!
            if chronic > 0, chronic.isFinite, acute.isFinite {
                let ratio = acute / chronic
                acwr = ratio
                signals.append(acwrSignal(ratio, acute: acute, chronic: chronic, days: strainSeries.count))
            }
            // Foster monotony over the last week of strain.
            let week = Array(strainSeries.suffix(acuteWindow))
            if week.count >= 4, let sd = sampleSD(week), sd > 0, let m = mean(week) {
                let mono = m / sd
                monotony = mono
                if mono >= 2.0 {
                    signals.append(Signal(key: "monotony", label: "Training variety",
                        evidence: "monotony \(String(format: "%.1f", mono))",
                        evidenceData: .monotony(mono),
                        detail: "Similar effort each day this week", flag: .watch))
                }
            }
        }

        let (level, headline, summary) = synthesize(signals: signals,
                                                    hasOvernightComparison: hasOvernightComparison)
        // RD-confidence: surface how much history backs the read (HRV baseline density, the primary
        // readiness driver). A read off a 7-night baseline must not look as certain as one off the full
        // 30-night window. Insufficient reads carry .calibrating.
        let hrvBaselineNights = hrv.count
        let confidence = ScoreConfidence.readiness(hasRead: level != .insufficient,
                                                   baselineNights: hrvBaselineNights,
                                                   fullWindow: baselineWindow)
        return Readiness(level: level, headline: headline, summary: summary,
                         signals: signals, acwr: acwr, monotony: monotony,
                         confidence: confidence)
    }

    // MARK: Signal builders

    /// Build a z-score signal for a metric where the baseline is the trailing window.
    private static func zSignal(value: Double?, baseline: [Double],
                                key: String, label: String, unit: String, decimals: Int,
                                higherIsBetter: Bool, logDomain: Bool = false,
                                cfg: MetricCfg,
                                goodText: String, neutralText: String,
                                watchText: String, badText: String) -> Signal? {
        guard let v = value, baseline.count >= minBaseline else { return nil }
        // RD1: right-skewed metrics (HRV/RMSSD) are z-scored in the LOG domain — lnRMSSD is closer to
        // normal, so a symmetric z is statistically valid, whereas a raw-ms z over-weights the long
        // upper tail and misstates tail rarity (Plews/Altini; the app's own HRVReadiness works this
        // way). RHR/resp are ~normal and stay linear. Evidence stays in the metric's own units, but the
        // baseline shown is then the GEOMETRIC mean (exp of the log-mean) — a typical night, not an
        // outlier-inflated arithmetic mean.
        let tv = logDomain ? log(max(v, 1.0)) : v
        let tb = logDomain ? baseline.map { log(max($0, 1.0)) } : baseline
        // RD2: fold the trailing baseline through the shared Winsorized-EWMA spine — recency-weighted,
        // σ-floored (a tight baseline can't saturate the z), and Winsor-clamped so a single freak night
        // is DAMPED not folded raw — instead of a flat mean + sample SD. Hard-outlier REJECTION is off
        // (`rejectHardOutliers: false`): a re-folded trailing window must ADAPT to a recent sustained
        // shift (fitness change / device swap) rather than reject the new normal as a run of outliers —
        // the window-fold vs incremental-fold distinction, validated on real HRV history. `cfg` is in
        // the SAME space as `tb` (ln for HRV, linear for RHR); center + spread come back σ-floored.
        let state = Baselines.foldHistory(tb.map { Optional($0) }, cfg: cfg, rejectHardOutliers: false)
        guard state.usable else { return nil }
        let sigma = max(1.253 * state.spread, 1e-9)   // robust σ from the EWMA-abs-dev spread
        guard sigma > 0 else { return nil }
        let m = state.baseline
        // Orient z so positive always means "better".
        let z = (higherIsBetter ? (tv - m) : (m - tv)) / sigma
        let flag: Flag
        let text: String
        switch z {
        case 0.5...:        flag = .good;    text = goodText
        case -0.5..<0.5:    flag = .neutral; text = neutralText
        case -1.0 ..< -0.5: flag = .watch;   text = watchText
        default:            flag = .bad;     text = badText
        }
        return Signal(key: key, label: label,
                      evidence: evidence(value: v, baseline: logDomain ? exp(m) : m,
                                         unit: unit, decimals: decimals),
                      evidenceData: .metric(value: v, baseline: logDomain ? exp(m) : m,
                                            unit: unit, decimals: decimals),
                      detail: text, flag: flag)
    }

    private static func acwrSignal(_ ratio: Double, acute: Double, chronic: Double, days: Int) -> Signal {
        let evidence = "7d \(String(format: "%.1f", acute)) / \(days)d \(String(format: "%.1f", chronic))"
        switch ratio {
        case ..<0.8:
            return Signal(key: "acwr", label: "Training load",
                evidence: evidence,
                evidenceData: .trainingLoad(acute: acute, chronic: chronic, days: days),
                detail: "Lower than the longer average", flag: .watch)
        case 0.8..<1.3:
            return Signal(key: "acwr", label: "Training load",
                evidence: evidence,
                evidenceData: .trainingLoad(acute: acute, chronic: chronic, days: days),
                detail: "Close to the longer average", flag: .good)
        case 1.3..<1.5:
            return Signal(key: "acwr", label: "Training load",
                evidence: evidence,
                evidenceData: .trainingLoad(acute: acute, chronic: chronic, days: days),
                detail: "Higher than the longer average", flag: .watch)
        default:
            return Signal(key: "acwr", label: "Training load",
                evidence: evidence,
                evidenceData: .trainingLoad(acute: acute, chronic: chronic, days: days),
                detail: "Much higher than the longer average", flag: .bad)
        }
    }

    private static func evidence(value: Double, baseline: Double, unit: String, decimals: Int) -> String {
        "\(format(value, decimals: decimals)) vs \(format(baseline, decimals: decimals)) \(unit)"
    }

    private static func format(_ value: Double, decimals: Int) -> String {
        decimals == 0
            ? String(format: "%.0f", value.rounded())
            : String(format: "%.\(decimals)f", value)
    }

    // MARK: Synthesis

    private static func synthesize(signals: [Signal], hasOvernightComparison: Bool) -> (Level, String, String) {
        guard hasOvernightComparison else {
            return (.insufficient, "Readiness",
                    "A few more nights of data and your readiness read will sharpen.")
        }
        let bad = signals.filter { $0.flag == .bad }
        let watch = signals.filter { $0.flag == .watch }
        let good = signals.filter { $0.flag == .good }
        let recoveryDown = signals.contains { ["hrv", "rhr", "respRate"].contains($0.key) && ($0.flag == .bad) }
        let loadHigh = signals.contains { $0.key == "acwr" && $0.flag == .bad }

        if bad.count >= 2 || (recoveryDown && loadHigh) {
            return (.rundown, "Run down",
                    "Several signals are down at once. Treat today as recovery - easy movement, real sleep tonight.")
        }
        if recoveryDown || loadHigh || bad.count >= 1 {
            return (.strained, "Strained",
                    "One reading stands out. Consider an easier day.")
        }
        if good.count >= 2 && watch.isEmpty {
            return (.primed, "Primed",
                    "Your readings look favorable. Let how you feel guide the intensity.")
        }
        return (.balanced, "Balanced",
                "Start at a comfortable pace and adjust as you go.")
    }

    // MARK: Stats helpers

    static func mean(_ xs: [Double]) -> Double? {
        xs.isEmpty ? nil : xs.reduce(0, +) / Double(xs.count)
    }

    /// Sample standard deviation (n-1). nil for fewer than 2 points.
    static func sampleSD(_ xs: [Double]) -> Double? {
        guard xs.count >= 2, let m = mean(xs) else { return nil }
        let ss = xs.reduce(0) { $0 + ($1 - m) * ($1 - m) }
        return (ss / Double(xs.count - 1)).squareRoot()
    }
}
