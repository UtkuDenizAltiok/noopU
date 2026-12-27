package com.noop.analytics

import com.noop.data.DailyMetric
import kotlin.math.exp
import kotlin.math.ln
import kotlin.math.sqrt

/**
 * On-device "Readiness" intelligence.
 *
 * Synthesizes a handful of established, non-medical sports-science signals from the daily-metrics
 * history into a single readiness read plus the drivers behind it. Everything here is a pure,
 * deterministic function of the rows you pass in — no networking, no strap commands, no state.
 *
 * Faithful Kotlin port of
 * Packages/StrandAnalytics/Sources/StrandAnalytics/ReadinessEngine.swift (verified on macOS).
 * Same windows, same thresholds, same outputs.
 *
 * Signals and their references:
 * - **HRV readiness** — z-score of today's HRV against the personal trailing baseline. A drop of
 *   roughly half a standard deviation flags autonomic fatigue (Plews et al. 2013; Buchheit 2014).
 * - **Resting-HR drift** — elevated resting HR vs baseline is a classic overtraining / illness
 *   signal (Lamberts et al. 2004).
 * - **Respiratory-rate drift** — a rise in sleeping respiratory rate is an early illness signal.
 * - **Training load** — compare the last seven days with up to 28 consecutive days.
 *   The ratio describes observed effort. It cannot estimate individual injury risk
 *   (Impellizzeri et al. 2020, PMID 32502973).
 * - **Training monotony** — mean/SD of daily strain over a week (Foster 1998).
 *
 * Not medical advice. These are approximations from a consumer strap; they describe trends in
 * *your own* data, nothing more.
 */
object ReadinessEngine {

    // MARK: Output types

    enum class Level {
        PRIMED,       // signals aligned, load supported
        BALANCED,     // nothing notable either way
        STRAINED,     // one meaningful signal down / load high
        RUNDOWN,      // several recovery signals down
        INSUFFICIENT, // not enough history yet
    }

    enum class Flag { GOOD, NEUTRAL, WATCH, BAD }

    enum class MetricUnit { MS, BPM, RPM }

    /** Semantic display-copy identifiers; Android resources are resolved only in the UI layer. */
    enum class Copy {
        TODAY_READINESS_BALANCED, TODAY_READINESS_BALANCED_SUMMARY,
        TODAY_READINESS_HRV_BAD, TODAY_READINESS_HRV_GOOD, TODAY_READINESS_HRV_WATCH,
        TODAY_READINESS_LOAD_BUILDING_FAST, TODAY_READINESS_LOAD_RAMPING_DOWN,
        TODAY_READINESS_LOAD_SPIKING, TODAY_READINESS_LOAD_SWEET_SPOT,
        TODAY_READINESS_MONOTONY_WATCH, TODAY_READINESS_MORE_NIGHTS,
        TODAY_READINESS_NORMAL_RANGE, TODAY_READINESS_PRIMED, TODAY_READINESS_PRIMED_SUMMARY,
        TODAY_READINESS_RESP_BAD, TODAY_READINESS_RESP_WATCH,
        TODAY_READINESS_RHR_BAD, TODAY_READINESS_RHR_GOOD, TODAY_READINESS_RHR_WATCH,
        TODAY_READINESS_RUN_DOWN, TODAY_READINESS_RUN_DOWN_SUMMARY,
        TODAY_READINESS_SIGNAL_HRV, TODAY_READINESS_SIGNAL_RESPIRATORY,
        TODAY_READINESS_SIGNAL_RESTING_HR, TODAY_READINESS_SIGNAL_TRAINING_LOAD,
        TODAY_READINESS_SIGNAL_TRAINING_VARIETY, TODAY_READINESS_STRAINED,
        TODAY_READINESS_STRAINED_SUMMARY, TODAY_READINESS_TITLE,
        TODAY_READINESS_WEAR_FOR_NIGHTS,
    }

    sealed interface Evidence {
        data class MetricVsBaseline(
            val value: Double,
            val baseline: Double,
            val decimals: Int,
            val unit: MetricUnit,
        ) : Evidence
        data class Monotony(val value: Double) : Evidence
        data class TrainingLoad(val acute: Double, val chronic: Double, val days: Int) : Evidence
    }

    data class Signal(
        val key: String,            // "hrv" | "rhr" | "respRate" | "acwr" | "monotony"
        val labelRes: Copy,
        val detailRes: Copy,
        val flag: Flag,
        // The numbers behind the signal, e.g. "48 vs 55 ms" or "7d 12.1 / 28d 9.4". Optional and
        // backward-compatible (defaults null); rendered as a small caption under the signal in the UI.
        val evidence: Evidence? = null,
    )

    data class Readiness(
        val level: Level,
        val headlineRes: Copy,
        val summaryRes: Copy,
        val signals: List<Signal>,
        /** Acute:chronic workload ratio (null if not enough strain history). */
        val acwr: Double?,
        /** Foster training monotony over the last week (null if not enough strain history). */
        val monotony: Double?,
        /**
         * How much history backs this read (HRV/RHR baseline density) — so the card can show
         * calibrating / building / solid instead of a confident number off a 7-night baseline.
         * Defaults to CALIBRATING to match Swift's default init parameter.
         */
        val confidence: ScoreConfidence = ScoreConfidence.CALIBRATING,
    )

    // MARK: Tunables (named so the thresholds are auditable)

    private const val baselineWindow = 30   // days for HRV / RHR / RR baselines
    private const val minBaseline = 7       // need at least this many baseline nights
    private const val acuteWindow = 7
    private const val chronicWindow = 28
    private const val minChronic = 14       // need at least this much strain history for ACWR

    // Resp-rate signal is sourced from either clean cloud RR or a higher-variance on-device RSA
    // estimate (no source flag on the field), so it uses wider z thresholds than HRV/RHR and a
    // physiologic sanity band. A single noisy RSA night should not reach BAD (which feeds recoveryDown).
    private const val respZWatch = 1.5      // raised vs HRV/RHR (was 1.0) to absorb RSA night-to-night noise
    private const val respZBad = 2.0        // raised vs HRV/RHR (was 1.5) so one off-night can't trigger RUNDOWN
    // Single canonical band, owned by the producer so the stored RSA value can't disagree with this
    // gate (#78): SleepStager.respRateFromRR now NaNs anything outside it before persisting.
    private val respPlausibleRange = SleepStager.respPlausibleRangeBpm // plausible sleeping RR (bpm)

    // MARK: Entry point

    // One slot per calendar day. Conflicting copies invalidate only the disputed field.
    private data class Observation(
        val hrv: Double?, val pulse: Int?, val breathing: Double?, val load: Double?,
    )

    private const val EVALUATE_CACHE_CAP = 16
    private val evaluateCacheLock = Any()
    // Use the bounded window itself. An XOR checksum could cancel matching corrections.
    private val evaluateCache = LinkedHashMap<List<Observation?>, Readiness>(EVALUATE_CACHE_CAP, 0.75f, true)

    /** Evaluate the selected calendar day, or the latest supplied date when omitted. */
    fun evaluate(days: List<DailyMetric>, today: String? = null): Readiness {
        val target = today ?: days.maxOfOrNull { it.day }
        val window = MutableList<Observation?>(baselineWindow + 1) { null }
        val end = target?.let { TrainingLoadEngine.dayOrdinal(it) }
        if (target != null && end != null) {
            val start = end - baselineWindow
            val first = LocalCalendarDate(start).key
            for (row in days) {
                if (row.day < first || row.day > target) continue
                val day = TrainingLoadEngine.dayOrdinal(row.day) ?: continue
                if (day !in start..end) continue
                val index = day - start
                val prior = window[index]
                window[index] = Observation(
                    row.avgHrv?.takeIf { it.isFinite() && it > 0 && (prior == null || prior.hrv == it) },
                    row.restingHr?.takeIf { it > 0 && (prior == null || prior.pulse == it) },
                    row.respRateBpm?.takeIf { it in respPlausibleRange && (prior == null || prior.breathing == it) },
                    row.strain?.takeIf { it.isFinite() && it >= 0 && (prior == null || prior.load == it) },
                )
            }
        }
        synchronized(evaluateCacheLock) { evaluateCache[window] }?.let { return it }
        val result = evaluateUncached(window)
        synchronized(evaluateCacheLock) {
            evaluateCache[window] = result
            if (evaluateCache.size > EVALUATE_CACHE_CAP) evaluateCache.remove(evaluateCache.keys.first())
        }
        return result
    }

    // Swift twin `ReadinessEngine.evaluateUncached`.
    private fun evaluateUncached(window: List<Observation?>): Readiness {
        val latest = window.last()
        if (latest == null) {
            return Readiness(
                level = Level.INSUFFICIENT,
                headlineRes = Copy.TODAY_READINESS_TITLE,
                summaryRes = Copy.TODAY_READINESS_WEAR_FOR_NIGHTS,
                signals = emptyList(), acwr = null, monotony = null,
            )
        }
        val history = window.dropLast(1)
        val recent = history.takeLast(Baselines.staleDays)
        val hrv = if (recent.any { it?.hrv != null }) history.mapNotNull { it?.hrv } else emptyList()
        val pulse = if (recent.any { it?.pulse != null }) history.mapNotNull { it?.pulse?.toDouble() } else emptyList()

        val signals = mutableListOf<Signal>()

        // HRV readiness ------------------------------------------------------
        val hrvSignal = zSignal(
            value = latest.hrv,
            baseline = hrv,
            key = "hrv", labelRes = Copy.TODAY_READINESS_SIGNAL_HRV,
            unit = MetricUnit.MS, decimals = 0,
            higherIsBetter = true,
            cfg = Baselines.readinessHRVLnCfg,   // RD2: ln-space spine, reject off
            logDomain = true,   // RD1: lnRMSSD — HRV is right-skewed
            goodTextRes = Copy.TODAY_READINESS_HRV_GOOD,
            neutralTextRes = Copy.TODAY_READINESS_NORMAL_RANGE,
            watchTextRes = Copy.TODAY_READINESS_HRV_WATCH,
            badTextRes = Copy.TODAY_READINESS_HRV_BAD,
        )
        if (hrvSignal != null) signals.add(hrvSignal)

        // Resting-HR drift ---------------------------------------------------
        val rhrSignal = zSignal(
            value = latest.pulse?.toDouble(),
            baseline = pulse,
            key = "rhr", labelRes = Copy.TODAY_READINESS_SIGNAL_RESTING_HR,
            unit = MetricUnit.BPM, decimals = 0,
            higherIsBetter = false,
            cfg = Baselines.restingHRCfg,   // RD2: raw-bpm spine, reject off
            goodTextRes = Copy.TODAY_READINESS_RHR_GOOD,
            neutralTextRes = Copy.TODAY_READINESS_NORMAL_RANGE,
            watchTextRes = Copy.TODAY_READINESS_RHR_WATCH,
            badTextRes = Copy.TODAY_READINESS_RHR_BAD,
        )
        if (rhrSignal != null) signals.add(rhrSignal)

        // Respiratory-rate drift (illness early signal) ----------------------
        // respRateBpm may be a clean cloud value OR a higher-variance on-device RSA estimate
        // (WHOOP5 BLE-only) and carries no source flag, so gate conservatively for BOTH: keep the
        // minBaseline + sd>0 guard, only act on physiologically plausible sleeping-RR (~8-25 bpm),
        // and use wider resp-only z thresholds (WATCH 1.5 / BAD 2.0) so a single noisy night can't
        // reach BAD (which would feed recoveryDown), while a sustained genuine rise still flags.
        val rr = latest.breathing
        if (rr != null && recent.any { it?.breathing != null }) {
            val base = history.mapNotNull { it?.breathing }
            val m = mean(base)
            val sd = sampleSD(base)
            if (base.size >= minBaseline && m != null && m in respPlausibleRange && sd != null && sd > 0) {
                val z = (rr - m) / sd
                val respEvidence = Evidence.MetricVsBaseline(rr, m, 1, MetricUnit.RPM)
                if (z >= respZBad) {
                    signals.add(
                        Signal(
                            key = "respRate", labelRes = Copy.TODAY_READINESS_SIGNAL_RESPIRATORY,
                            detailRes = Copy.TODAY_READINESS_RESP_BAD, flag = Flag.BAD,
                            evidence = respEvidence,
                        )
                    )
                } else if (z >= respZWatch) {
                    signals.add(
                        Signal(
                            key = "respRate", labelRes = Copy.TODAY_READINESS_SIGNAL_RESPIRATORY,
                            detailRes = Copy.TODAY_READINESS_RESP_WATCH, flag = Flag.WATCH,
                            evidence = respEvidence,
                        )
                    )
                }
            }
        }

        // Training Stress Balance (ACWR) + monotony --------------------------
        val hasOvernightComparison = signals.isNotEmpty()
        val strainSeries = mutableListOf<Double>()
        for (slot in window.takeLast(chronicWindow).asReversed()) {
            strainSeries.add(slot?.load ?: break)
        }
        strainSeries.reverse()
        var acwr: Double? = null
        var monotony: Double? = null
        if (strainSeries.size >= minChronic) {
            val acute = mean(strainSeries.takeLast(acuteWindow))!!
            val chronic = mean(strainSeries)!!
            if (chronic > 0 && chronic.isFinite() && acute.isFinite()) {
                val ratio = acute / chronic
                acwr = ratio
                signals.add(acwrSignal(ratio, acute, chronic, strainSeries.size))
            }
            // Foster monotony over the last week of strain.
            val week = strainSeries.takeLast(acuteWindow)
            val sd = sampleSD(week)
            val m = mean(week)
            if (week.size >= 4 && sd != null && sd > 0 && m != null) {
                val mono = m / sd
                monotony = mono
                if (mono >= 2.0) {
                    signals.add(
                        Signal(
                            key = "monotony", labelRes = Copy.TODAY_READINESS_SIGNAL_TRAINING_VARIETY,
                            detailRes = Copy.TODAY_READINESS_MONOTONY_WATCH, flag = Flag.WATCH,
                            evidence = Evidence.Monotony(mono),
                        )
                    )
                }
            }
        }

        val (level, headlineRes, summaryRes) = synthesize(
            signals = signals,
            hasOvernightComparison = hasOvernightComparison,
        )
        // RD-confidence: surface how much history backs the read (HRV baseline density, the primary
        // readiness driver). A read off a 7-night baseline must not look as certain as one off the full
        // 30-night window. Insufficient reads carry CALIBRATING.
        val hrvBaselineNights = hrv.count()
        val confidence = ScoreConfidence.readiness(
            hasRead = level != Level.INSUFFICIENT,
            baselineNights = hrvBaselineNights,
            fullWindow = baselineWindow,
        )
        return Readiness(
            level = level, headlineRes = headlineRes, summaryRes = summaryRes,
            signals = signals, acwr = acwr, monotony = monotony,
            confidence = confidence,
        )
    }

    // MARK: Signal builders

    /** Build a z-score signal for a metric where the baseline is the trailing window. */
    private fun zSignal(
        value: Double?, baseline: List<Double>,
        key: String, labelRes: Copy, unit: MetricUnit, decimals: Int, higherIsBetter: Boolean,
        cfg: MetricCfg,
        logDomain: Boolean = false,
        goodTextRes: Copy, neutralTextRes: Copy,
        watchTextRes: Copy, badTextRes: Copy,
    ): Signal? {
        if (value == null || baseline.size < minBaseline) return null
        // RD1: right-skewed metrics (HRV/RMSSD) are z-scored in the LOG domain — lnRMSSD is closer to
        // normal, so a symmetric z is statistically valid, whereas a raw-ms z over-weights the long
        // upper tail and misstates tail rarity (Plews/Altini; the app's own HRVReadiness works this
        // way). RHR/resp are ~normal and stay linear. Evidence stays in the metric's own units, but the
        // baseline shown is then the GEOMETRIC mean (exp of the log-mean) — a typical night, not an
        // outlier-inflated arithmetic mean.
        val tv = if (logDomain) ln(maxOf(value, 1.0)) else value
        val tb = if (logDomain) baseline.map { ln(maxOf(it, 1.0)) } else baseline
        // RD2: fold the trailing baseline through the shared Winsorized-EWMA spine — recency-weighted,
        // σ-floored (a tight baseline can't saturate the z), and Winsor-clamped so a single freak night
        // is DAMPED not folded raw — instead of a flat mean + sample SD. Hard-outlier REJECTION is off
        // (`rejectHardOutliers = false`): a re-folded trailing window must ADAPT to a recent sustained
        // shift (fitness change / device swap) rather than reject the new normal as a run of outliers —
        // the window-fold vs incremental-fold distinction, validated on real HRV history. `cfg` is in
        // the SAME space as `tb` (ln for HRV, linear for RHR); center + spread come back σ-floored.
        // Mirrors Swift ReadinessEngine.zSignal.
        val state = Baselines.foldHistory(tb, cfg, rejectHardOutliers = false)
        if (!state.usable) return null
        val sigma = maxOf(1.253 * state.spread, 1e-9)   // robust σ from the EWMA-abs-dev spread
        if (sigma <= 0) return null
        val m = state.baseline
        // Orient z so positive always means "better".
        val z = (if (higherIsBetter) (tv - m) else (m - tv)) / sigma
        val flag: Flag
        val detailRes: Copy
        when {
            z >= 0.5 -> { flag = Flag.GOOD; detailRes = goodTextRes }
            z >= -0.5 -> { flag = Flag.NEUTRAL; detailRes = neutralTextRes }
            z >= -1.0 -> { flag = Flag.WATCH; detailRes = watchTextRes }
            else -> { flag = Flag.BAD; detailRes = badTextRes }
        }
        // The numbers behind the read: today's value vs the baseline mean, in the metric's units. In the
        // log domain the baseline shown is the geometric mean (exp of the log-mean), not arithmetic.
        val baselineShown = if (logDomain) exp(m) else m
        val evidence = Evidence.MetricVsBaseline(value, baselineShown, decimals, unit)
        return Signal(key = key, labelRes = labelRes, detailRes = detailRes, flag = flag, evidence = evidence)
    }

    /**
     * Format a metric value with the given number of decimals. Mirrors Swift's helper char-for-char:
     * the 0-decimal case uses round-half-AWAY-from-zero (Swift `Int(x.rounded())`, here `Math.round`)
     * — NOT printf's "%.0f" which is round-half-to-EVEN and would disagree at an exact .5; the >0 case
     * uses "%.Nf" (round-half-to-even) to match Swift's `String(format:)`. Locale.US so the separator
     * is always ".".
     */
    // Swift twin `ReadinessEngine.acwrSignal`.
    private fun acwrSignal(ratio: Double, acute: Double, chronic: Double, days: Int): Signal {
        val evidence = Evidence.TrainingLoad(acute, chronic, days)
        return when {
            ratio < 0.8 -> Signal(
                key = "acwr", labelRes = Copy.TODAY_READINESS_SIGNAL_TRAINING_LOAD,
                detailRes = Copy.TODAY_READINESS_LOAD_RAMPING_DOWN, flag = Flag.WATCH,
                evidence = evidence,
            )
            ratio < 1.3 -> Signal(
                key = "acwr", labelRes = Copy.TODAY_READINESS_SIGNAL_TRAINING_LOAD,
                detailRes = Copy.TODAY_READINESS_LOAD_SWEET_SPOT, flag = Flag.GOOD,
                evidence = evidence,
            )
            ratio < 1.5 -> Signal(
                key = "acwr", labelRes = Copy.TODAY_READINESS_SIGNAL_TRAINING_LOAD,
                detailRes = Copy.TODAY_READINESS_LOAD_BUILDING_FAST, flag = Flag.WATCH,
                evidence = evidence,
            )
            else -> Signal(
                key = "acwr", labelRes = Copy.TODAY_READINESS_SIGNAL_TRAINING_LOAD,
                detailRes = Copy.TODAY_READINESS_LOAD_SPIKING, flag = Flag.BAD,
                evidence = evidence,
            )
        }
    }

    // MARK: Synthesis

    private fun synthesize(signals: List<Signal>, hasOvernightComparison: Boolean): Triple<Level, Copy, Copy> {
        if (!hasOvernightComparison) {
            return Triple(
                Level.INSUFFICIENT, Copy.TODAY_READINESS_TITLE,
                Copy.TODAY_READINESS_MORE_NIGHTS,
            )
        }
        val bad = signals.filter { it.flag == Flag.BAD }
        val watch = signals.filter { it.flag == Flag.WATCH }
        val good = signals.filter { it.flag == Flag.GOOD }
        val recoveryDown = signals.any { it.key in listOf("hrv", "rhr", "respRate") && it.flag == Flag.BAD }
        val loadHigh = signals.any { it.key == "acwr" && it.flag == Flag.BAD }

        if (bad.size >= 2 || (recoveryDown && loadHigh)) {
            return Triple(
                Level.RUNDOWN, Copy.TODAY_READINESS_RUN_DOWN,
                Copy.TODAY_READINESS_RUN_DOWN_SUMMARY,
            )
        }
        if (recoveryDown || loadHigh || bad.size >= 1) {
            return Triple(
                Level.STRAINED, Copy.TODAY_READINESS_STRAINED,
                Copy.TODAY_READINESS_STRAINED_SUMMARY,
            )
        }
        if (good.size >= 2 && watch.isEmpty()) {
            return Triple(
                Level.PRIMED, Copy.TODAY_READINESS_PRIMED,
                Copy.TODAY_READINESS_PRIMED_SUMMARY,
            )
        }
        return Triple(
            Level.BALANCED, Copy.TODAY_READINESS_BALANCED,
            Copy.TODAY_READINESS_BALANCED_SUMMARY,
        )
    }

    // MARK: Stats helpers

    fun mean(xs: List<Double>): Double? =
        if (xs.isEmpty()) null else xs.sum() / xs.size

    /** Sample standard deviation (n-1). null for fewer than 2 points. */
    fun sampleSD(xs: List<Double>): Double? {
        if (xs.size < 2) return null
        val m = mean(xs) ?: return null
        val ss = xs.fold(0.0) { acc, x -> acc + (x - m) * (x - m) }
        return sqrt(ss / (xs.size - 1))
    }
}
