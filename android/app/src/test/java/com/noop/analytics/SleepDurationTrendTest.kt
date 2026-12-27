package com.noop.analytics

import kotlin.math.roundToInt
import org.junit.Assert.assertEquals
import org.junit.Test

/** Use the optimized Swift and independent Python result from the duration chart check. */
class SleepDurationTrendTest {
    @Test fun sparseUnorderedWindowsAndCorrections() {
        var state = 42L
        var hash = 0L
        fun draw(): Int {
            state = (state * 1_664_525 + 1_013_904_223) and 0xffff_ffffL
            return (state shr 8).toInt()
        }
        fun feed(value: Int) { hash = hash * 31 + value }
        fun two(n: Int) = if (n < 10) "0$n" else n.toString()
        val keys = (0 until 93).map { "2024-0${it / 31 + 1}-${two(it % 31 + 1)}" } +
            listOf("2024-1-2", "2024-00-08", "n/a")
        var count = 0
        repeat(4096) { iteration ->
            val through = "2024-03-${two(iteration % 28 + 1)}"
            val rows = mutableListOf<Pair<String, Double?>>()
            repeat(iteration % 136) {
                val key = keys[draw() % keys.size]
                val n = draw() % 900
                val minutes = when (n % 10) {
                    0 -> null
                    1 -> Double.NaN
                    2 -> Double.POSITIVE_INFINITY
                    3 -> -1.0
                    else -> n.toDouble()
                }
                rows.add(key to minutes)
            }
            if (iteration % 2 == 0) rows.sortBy { it.first }
            val found = SleepDurationTrend.recorded(rows, through, { it.first }, { it.second })
            feed(found.size)
            count += found.size
            for ((day, minutes) in found) {
                for (c in day) feed(c.code)
                feed(minutes.toInt())
                feed((SleepDurationTrend.decimalHours(minutes) * 10).roundToInt())
            }
        }
        assertEquals(86457, count)
        assertEquals("678c47949d1196b4", hash.toULong().toString(16))
    }

    @Test fun roundingAppliesOnlyOnceToTheOriginalMinutes() {
        assertEquals(0.1, SleepDurationTrend.decimalHours(3.0), 0.0)
        assertEquals(-0.1, SleepDurationTrend.decimalHours(-3.0), 0.0)
        assertEquals(7.1, SleepDurationTrend.decimalHours(423.0), 0.0)
        assertEquals(7.0, SleepDurationTrend.decimalHours(Math.nextDown(423.0)), 0.0)
        assertEquals(7.1, SleepDurationTrend.decimalHours(Math.nextUp(423.0)), 0.0)
    }
}
