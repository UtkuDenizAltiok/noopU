package com.noop.analytics

import kotlin.math.abs
import kotlin.math.floor

/** Duration charts on Sleep and Today. Matches Swift SleepDurationTrend without changing sleep debt. */
object SleepDurationTrend {
    /** The most recent 30 unique nights, in date order. The last usable correction wins. Swift twin `SleepDurationTrend.recorded`. */
    fun <Row> recorded(
        rows: List<Row>,
        through: String,
        day: (Row) -> String,
        minutes: (Row) -> Double?,
    ): List<Pair<String, Double>> {
        val ordered = rows.asSequence().zipWithNext { a, b -> day(a) <= day(b) }.all { it }
        val history = if (ordered) rows else rows.sortedBy(day)
        val nights = ArrayList<Pair<String, Double>>(30)
        for (row in history.asReversed()) {
            val key = day(row)
            val value = minutes(row) ?: continue
            if (key == nights.lastOrNull()?.first || value <= 0.0 || !value.isFinite() ||
                value >= Long.MAX_VALUE.toDouble() / 30 || !Baselines.isReadingDay(key, through)
            ) continue
            nights.add(key to value)
            if (nights.size == 30) break
        }
        nights.reverse()
        return nights
    }

    /** Round once to the nearest six minutes, ties away from zero as in Swift. Swift twin `SleepDurationTrend.decimalHours`. */
    fun decimalHours(minutes: Double): Double {
        val scaled = abs(minutes / 6.0)
        val lower = floor(scaled)
        val tenths = if (scaled - lower >= 0.5) lower + 1 else lower
        return Math.copySign(tenths / 10, minutes)
    }
}
