package com.noop.analytics

import com.noop.data.HrSample
import kotlin.math.abs
import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.ensureActive

/*
 * HrZones.kt — HR-max + 5 heart-rate zones and time-in-zone from an HR stream.
 *
 * Faithful Kotlin port of StrandAnalytics/HRZones.swift (verified on macOS).
 *
 * HR-max uses Tanaka et al. (2001): HRmax = 208 − 0.7 × age (gender-independent),
 * with an optional manual override. The five zones are the conventional %HRmax
 * bands used across consumer wearables:
 *
 *   Zone 1 (50–60% HRmax) — very light / recovery
 *   Zone 2 (60–70% HRmax) — light / fat-burn
 *   Zone 3 (70–80% HRmax) — moderate / aerobic
 *   Zone 4 (80–90% HRmax) — hard / threshold
 *   Zone 5 (90–100% HRmax) — maximum
 *
 * This is the "display" zone model (zones from age, time-in-zone from HrSample);
 * it is independent of the HRR-based strain math in StrainScorer.
 *
 * Named [HrZones] (NOT Zones) to avoid clashing with the existing
 * com.noop.analytics.Zones object in Analytics.kt.
 */

/** A single heart-rate zone defined as a bpm interval [lower, upper). Mirrors Swift `HRZone`. */
data class HrZone(
    /** Zone number 1..5. */
    val number: Int,
    /** Lower bound (bpm), inclusive. */
    val lower: Double,
    /** Upper bound (bpm); exclusive except for the top zone where it is inclusive. */
    val upper: Double,
    /** Fraction-of-HRmax lower bound (e.g. 0.50 for Zone 1). */
    val lowerPct: Double,
    /** Fraction-of-HRmax upper bound (e.g. 0.60 for Zone 1). */
    val upperPct: Double,
)

/**
 * Five HR zones derived from a max HR, plus the max HR itself and its source.
 * Mirrors Swift `HRZoneSet`.
 */
data class HrZoneSet(
    /** The five zones, z1..z5, in ascending order. */
    val zones: List<HrZone>,
    /** Max HR (bpm) the zones were built from. */
    val maxHR: Double,
    /** "tanaka" (age formula), "manual" (caller override), or "custom" (personalized boundaries). */
    val source: String,
) {
    /** Return the zone number (1..5) for a bpm value, or 0 when below Zone 1. */
    fun zoneNumber(bpm: Double): Int {
        for (z in zones) {
            // Top zone is inclusive at its upper edge so HRmax itself lands in z5.
            if (z.number == 5) {
                if (bpm >= z.lower) return 5
            } else if (bpm >= z.lower && bpm < z.upper) {
                return z.number
            }
        }
        return 0
    }
}

/**
 * Time spent in each zone (seconds), including below-Zone-1 time as [belowZone1].
 * Mirrors Swift `TimeInZone`.
 */
data class TimeInZone(
    /** Seconds in each of the five zones, indexed z1..z5 (seconds[0] == Zone 1). */
    val seconds: List<Double>,
    /** Seconds spent below Zone 1 (HR under 50% HRmax). */
    val belowZone1: Double,
) {
    /** Total counted seconds (Zone 1..5 plus below-Zone-1). */
    val total: Double get() = seconds.sum() + belowZone1

    /** Seconds in a specific zone (1..5); 0 for out-of-range zone numbers. */
    fun secondsInZone(zone: Int): Double {
        if (zone < 1 || zone > 5) return 0.0
        return seconds[zone - 1]
    }
}

object HrZones {

    /** %HRmax band edges for zones 1..5: [0.50, 0.60, 0.70, 0.80, 0.90, 1.00]. */
    val zoneEdges: List<Double> = listOf(0.50, 0.60, 0.70, 0.80, 0.90, 1.00)

    /**
     * Sensible editable BPM range for personalized zone starts. The analytics API accepts any
     * positive finite values; the app UIs use this range to keep steppers practical.
     */
    val customBPMRange: IntRange = 30..250

    /** Tanaka (2001) age-predicted max HR: 208 − 0.7 × age (gender-independent). */
    fun tanakaMaxHR(age: Double): Double = 208.0 - 0.7 * age

    /**
     * Build the 5-zone set from age (Tanaka) or a manual [maxHROverride].
     *
     * @param age age in years (used only when [maxHROverride] is null).
     * @param maxHROverride explicit HRmax (bpm); when provided, `source == "manual"`.
     */
    fun zones(age: Double, maxHROverride: Double? = null, customLowerBounds: List<Double>? = null): HrZoneSet {
        val maxHR: Double
        val source: String
        if (maxHROverride != null) {
            maxHR = maxHROverride
            source = "manual"
        } else {
            maxHR = tanakaMaxHR(age)
            source = "tanaka"
        }
        return zones(maxHR, source, customLowerBounds)
    }

    /**
     * Build the 5-zone set directly from a known max HR, optionally replacing the conventional
     * percentage edges with five personalized inclusive lower bounds in BPM. Invalid custom input
     * falls back to the conventional model, so malformed restored preferences can never create gaps.
     */
    fun zones(maxHR: Double, source: String = "manual", customLowerBounds: List<Double>? = null): HrZoneSet {
        val custom = customLowerBounds?.let(::validCustomLowerBounds)
        val built = ArrayList<HrZone>(5)
        for (i in 0 until 5) {
            val lower = custom?.get(i) ?: (zoneEdges[i] * maxHR)
            val upper = custom?.let { if (i < 4) it[i + 1] else maxOf(maxHR, it[i]) } ?: (zoneEdges[i + 1] * maxHR)
            val loPct = if (maxHR > 0) lower / maxHR else 0.0
            val hiPct = if (maxHR > 0) upper / maxHR else 0.0
            built.add(
                HrZone(
                    number = i + 1,
                    lower = lower,
                    upper = upper,
                    lowerPct = loPct,
                    upperPct = hiPct,
                )
            )
        }
        return HrZoneSet(zones = built, maxHR = maxHR, source = if (custom == null) source else "custom")
    }

    /**
     * The conventional five inclusive lower bounds, rounded up to whole BPM for an editor. Rounding
     * up preserves the existing integer-sample classification (e.g. a 93.5 edge starts at 94 bpm).
     */
    fun defaultLowerBounds(maxHR: Double): List<Int> = zoneEdges.take(5).map { kotlin.math.ceil(it * maxHR).toInt() }

    /**
     * Return a valid five-boundary custom model, or null unless values are positive, finite, and
     * strictly increasing. Kept public so persistence layers can reject hand-edited backup values
     * using the exact same invariant as the analytics engine.
     */
    fun validCustomLowerBounds(values: List<Double>): List<Double>? {
        if (values.size != 5 || !values.all { it.isFinite() && it > 0 }) return null
        for (i in 1 until values.size) if (values[i] <= values[i - 1]) return null
        return values
    }

    /** A single hold per second, clipped to the half-open workout clock.
     * A local cadence handles 1 Hz live and 30 s history in the same stream.
     * Swift twin `HRZones.timeInZone`. */
    fun timeInZone(
        hr: List<HrSample>,
        zoneSet: HrZoneSet,
        from: Long? = null,
        until: Long? = null,
    ): TimeInZone {
        val bins = ZoneBins(zoneSet)
        val clock = SampleClock(until, bins::add)
        var last = Long.MIN_VALUE
        val ordered = if (hr.any { s ->
                val backwards = s.ts < last
                last = s.ts
                backwards
            }) hr.sortedBy { it.ts } else hr
        for (sample in ordered) {
            if (from != null && sample.ts < from) continue
            if (until != null && sample.ts >= until) break
            clock.append(sample)
        }
        clock.finish()
        return bins.result()
    }

    /** The DAO range is inclusive. Carry the clock across pages, including
     * the two pending readings needed to confirm a cadence change.
     * Swift twin `HRZones.workoutTimeInZone`. */
    suspend fun workoutTimeInZone(
        from: Long,
        until: Long,
        zoneSet: HrZoneSet,
        read: suspend (first: Long, last: Long, limit: Int) -> List<HrSample>?,
    ): TimeInZone? {
        val bins = ZoneBins(zoneSet)
        if (!visitWorkout(from, until, read, bins::add)) return null
        return bins.result().takeIf { it.total > 0.0 }
    }

    private class ZoneBins(private val zoneSet: HrZoneSet) {
        private val seconds = DoubleArray(5)
        private var below = 0.0
        // Swift twin `ZoneBins.result`.
        fun result(): TimeInZone = TimeInZone(seconds.toList(), below)
        // Swift twin `ZoneBins.add`.
        fun add(sample: HrSample, duration: Int) {
            val zone = zoneSet.zoneNumber(sample.bpm.toDouble())
            if (zone in 1..5) seconds[zone - 1] += duration.toDouble() else below += duration
        }
    }

    // Swift twin `HRZones.visitWorkout`.
    internal suspend fun visitWorkout(
        from: Long,
        until: Long,
        read: suspend (Long, Long, Int) -> List<HrSample>?,
        visit: (HrSample, Int) -> Unit,
    ): Boolean {
        if (from >= until) return false
        val clock = SampleClock(until, visit)
        val limit = 8_192
        var cursor = from
        while (cursor < until) {
            currentCoroutineContext().ensureActive()
            val page = read(cursor, until - 1, limit) ?: return false
            currentCoroutineContext().ensureActive()
            // Only this prefix is guaranteed complete for every owner.
            for (i in 0 until minOf(page.size, limit)) {
                val sample = page[i]
                if (sample.ts >= cursor && sample.ts < until) clock.append(sample)
            }
            if (page.size < limit) break
            val last = page[limit - 1].ts
            if (last < cursor || last >= until) return false
            cursor = last + 1
        }
        clock.finish()
        return true
    }

    /** Same two-gap confirmation, 10% tolerance and 60 s ceiling as Swift. */
    private class SampleClock(private val until: Long?, private val visit: (HrSample, Int) -> Unit) {
        private var current: HrSample? = null
        private var next: HrSample? = null
        private var older = 0
        private var previous = 0

        // Swift twin `SampleClock.append`.
        fun append(sample: HrSample) {
            val head = current
            val second = next
            val last = second ?: head
            if (last != null && sample.ts <= last.ts) return
            if (head != null && second != null) {
                credit(head, second.ts, sample.ts)
                current = second
            }
            if (current == null) current = sample else next = sample
        }

        // Swift twin `SampleClock.finish`.
        fun finish() {
            current?.let { credit(it, next?.ts, null) }
            next?.let { credit(it, null, null) }
        }

        // Swift twin `SampleClock.gap`.
        private fun gap(a: Long, b: Long?): Int {
            if (b == null || b <= a) return 61
            val d = b - a
            return if (d in 1L..60L) d.toInt() else 61
        }

        // Swift twin `SampleClock.agree`.
        private fun agree(a: Int, b: Int) = a in 1..60 && b in 1..60 && abs(a - b) <= minOf(a, b) / 10

        // Swift twin `SampleClock.credit`.
        private fun credit(sample: HrSample, to: Long?, after: Long?) {
            val step = gap(sample.ts, to)
            val following = to?.let { gap(it, after) } ?: 61
            val hold = when {
                agree(step, previous) || agree(step, following) -> step
                agree(previous, older) -> previous
                else -> 1
            }
            older = previous
            previous = step
            if (sample.bpm <= 0) return
            visit(sample, minOf(step, hold, gap(sample.ts, until)))
        }
    }
}

/**
 * Single-entry memo for [HrZones.zones]. The zone set is a pure function of maxHR (the [HrZones.zoneEdges]
 * are constant), and maxHR changes only when the user edits their profile — orders of magnitude less often
 * than [com.noop.ui.AppViewModel.coachZone] runs, which is every ~1 Hz live-HR sample while zone coaching
 * is active. Rebuilds the 5-zone set only when maxHR changes, so a streaming tick reuses it instead of
 * allocating six objects a second. Not thread-safe by design: touched only from the single coachZone call
 * on the live-state collector.
 */
internal class HrZoneSetCache {
    private var maxHR = Double.NaN
    private var custom: List<Double>? = null
    private var set: HrZoneSet? = null

    /**
     * The effective zone set for [maxHR] and optional [customLowerBounds], rebuilt only when an input
     * differs from the last call — so the 1 Hz coach path reuses it, and personalized zones (#531) are
     * honoured instead of the maxHR-only default.
     */
    fun zones(maxHR: Double, customLowerBounds: List<Double>? = null): HrZoneSet {
        set?.let { if (maxHR == this.maxHR && customLowerBounds == custom) return it }
        return HrZones.zones(maxHR = maxHR, customLowerBounds = customLowerBounds).also {
            this.maxHR = maxHR; custom = customLowerBounds; set = it
        }
    }
}
