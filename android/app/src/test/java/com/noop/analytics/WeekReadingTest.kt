package com.noop.analytics

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/** Same calendar, score and display contracts as WeekReadingTests.swift. */
class WeekReadingTest {
    @Test
    fun twoThousandWeeklyWindowsMatchSwiftAndIntegerCalendar() {
        var state = 13L
        var digest = 0L
        var pairs = 0
        fun feed(n: Int) { digest = digest * 31 + n }
        fun compareMean(value: Double) = feed((value * 100 + 0.5000001).toInt())
        for (trial in 0 until 2000) {
            val end = WeeklyDigestEngine.addDays("2026-06-14", -(trial % 160) * 7)
            val start = WeeklyDigestEngine.addDays(end, -6)
            val through = WeeklyDigestEngine.addDays(start, trial % 10)
            val dates = (-35..6).map { WeeklyDigestEngine.addDays(start, it) }
            val series = mutableMapOf<WeeklyMetric, Map<String, Double>>()
            for ((index, metric) in WeeklyMetric.values().withIndex()) {
                val data = mutableMapOf<String, Double>()
                for (date in dates) {
                    state = (state * 1_664_525 + 1_013_904_223) and 0xffff_ffffL
                    if ((state % 7).toInt() < trial % 5) continue
                    val amount = (if (state % 17 == 0L) 0 else (state % 10001).toInt()) + (if (index > 2) 100 else 0)
                    data[date] = amount / 100.0
                }
                series[metric] = data
            }
            val week = WeeklyDigestEngine.build(series, end, if (trial % 2 == 0) 0.21 else 1.0, through)
            pairs += week.training.count
            feed(week.daysWithData)
            feed(week.training.above)
            feed(week.training.below)
            feed(week.training.within)
            for (item in week.metrics) {
                feed(item.thisWeek.n)
                compareMean(item.thisWeek.mean)
                feed(item.weekOverWeek.previous.n)
                compareMean(item.weekOverWeek.previous.mean)
                feed(if (item.baselineMean == null) 0 else 1)
                compareMean(item.baselineMean ?: 0.0)
            }
        }
        assertEquals(3994, pairs)
        assertEquals("dab1bd5a11375d96", digest.toULong().toString(16))
    }

    private fun days(start: Int, count: Int, value: Double) =
        (start until start + count).associate { "2026-06-" + it.toString().padStart(2, '0') to value }

    @Test
    fun dailyTargetsAndWeeklySummaryAgree() {
        for (scale in listOf(1.0, 0.21)) {
            val week = WeeklyDigestEngine.build(mapOf(WeeklyMetric.CHARGE to days(8, 6, 50.0),
                WeeklyMetric.EFFORT to days(8, 6, 65.0)), "2026-06-14", scale)
            assertEquals(BalanceRead.BALANCED, week.balance)
            assertFalse(week.balance.sentence.contains("sustainable"))
            assertFalse(week.balance.sentence.contains("into the red"))
            assertTrue(week.focalPoints.first().contains("previous week"))
        }
    }

    @Test
    fun differentDaysDoNotPairAndDifferentMetricsDoNotCompare() {
        val sparse = WeeklyDigestEngine.build(mapOf(WeeklyMetric.CHARGE to days(8, 3, 20.0),
            WeeklyMetric.EFFORT to days(11, 3, 80.0)), "2026-06-14")
        assertEquals(BalanceRead.INSUFFICIENT, sparse.balance)
        assertEquals(false, sparse.hasComparableReading)
        val disjoint = mapOf(WeeklyMetric.CHARGE to days(8, 5, 20.0), WeeklyMetric.EFFORT to days(1, 5, 80.0))
        val line = WeeklyDigestEngine.build(disjoint, "2026-06-14").focalPoints.joinToString()
        assertFalse(line.contains("steady"))
        assertTrue(line.contains("same reading"))
        val partial = WeeklyDigestEngine.build(disjoint + (WeeklyMetric.HRV to days(5, 5, 70.0)), "2026-06-14")
        assertFalse(partial.focalPoints.joinToString().contains("steady"))
    }

    @Test
    fun effortIsDirectionalAndNeverAValueJudgment() {
        for ((current, previous) in listOf(25.0 to 35.0, 35.0 to 25.0)) {
            val series = days(8, 7, current) + days(1, 7, previous)
            val digest = WeeklyDigestEngine.build(mapOf(WeeklyMetric.EFFORT to series), "2026-06-14", 0.21)
            val line = digest.focalPoints.joinToString()
            assertEquals(0, digest.metrics.single { it.metric == WeeklyMetric.EFFORT }.wowGoodness)
            assertTrue(line.contains(if (current > previous) "up" else "down"))
            assertTrue(line.contains(if (current > previous) "7.4 vs 5.3" else "5.3 vs 7.4"))
            assertFalse(line.contains("good sign"))
            assertFalse(line.contains("worth a look"))
        }
    }

    @Test
    fun unfinishedDayIsVisibleButExcludedFromTheDailyRangeCount() {
        val effort = days(8, 7, 65.0) + ("2026-06-11" to 0.0)
        val data = mapOf(WeeklyMetric.CHARGE to days(8, 7, 50.0), WeeklyMetric.EFFORT to effort,
            WeeklyMetric.HRV to mapOf("2026-06-11" to Double.POSITIVE_INFINITY, "2026-06-10" to Double.NaN))
        val week = WeeklyDigestEngine.build(data, "2026-06-11", asOfDay = "2026-06-11")
        assertEquals(4, week.daysWithData)
        assertEquals(4, week.summary(WeeklyMetric.EFFORT)?.thisWeek?.n)
        assertEquals(48.75, week.summary(WeeklyMetric.EFFORT)!!.thisWeek.mean, 0.0)
        assertEquals(0, week.summary(WeeklyMetric.HRV)?.thisWeek?.n)
        assertEquals(3, week.training.count)
        assertEquals(3, week.training.within)
        assertEquals(BalanceRead.BALANCED, week.balance)
        val previous = WeeklyDigestEngine.build(data, "2026-06-08", asOfDay = "2026-06-15")
        assertEquals(7, previous.training.count)
        assertEquals(1, previous.training.below)
        assertEquals(6, previous.training.within)
    }

    @Test
    fun invalidDaysOrScoresCannotCreateAWeek() {
        val bogus = mapOf("2026-06-08" to -1.0, "2026-06-09" to 101.0, "2026-06-11x" to 10.0, "2026-06-12" to 0.0)
        val digest = WeeklyDigestEngine.build(mapOf(WeeklyMetric.CHARGE to bogus, WeeklyMetric.EFFORT to bogus,
            WeeklyMetric.REST to bogus), "2026-06-14")
        assertEquals(1, digest.daysWithData)
        assertEquals(0.0, digest.metrics.single { it.metric == WeeklyMetric.EFFORT }.thisWeek.mean, 0.0)
        assertEquals(BalanceRead.INSUFFICIENT, digest.balance)
    }
}
