package com.noop.ui

import com.noop.analytics.WeeklyMetric
import com.noop.data.DailyMetric
import com.noop.data.MetricSeriesRow
import com.noop.data.WhoopDao
import com.noop.data.WhoopRepository
import java.lang.reflect.Proxy
import kotlinx.coroutines.channels.Channel
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.collect
import kotlinx.coroutines.launch
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.withTimeout
import org.junit.Assert.assertEquals
import org.junit.Test

class WeeklyRestReadingsTest {
    private val day = "2026-12-28"
    private val row = DailyMetric(
        "my-whoop", day, totalSleepMin = 431.0, efficiency = 95.0,
        deepMin = 80.0, remMin = 106.0, lightMin = 245.0,
        restingHr = 51, avgHrv = 66.0, recovery = 49.0, strain = 34.0,
    )

    // Mirrors SimpleTrendsV6Tests. Pending history has no Rest, a measured zero counts,
    // and a saved score cannot be replaced by rebuilding the score from a daily row.
    @Test fun sameNightsInChartAndWeek() {
        fun week(scores: Map<String, Double>, through: String = day) =
            buildWeeklyDigest(listOf(row), scores, anchorDay = day, asOfDay = through)
                .metrics.associateBy { it.metric }
        val pending = week(emptyMap())
        assertEquals(0, pending.getValue(WeeklyMetric.REST).thisWeek.n)
        assertEquals(49.0, pending.getValue(WeeklyMetric.CHARGE).thisWeek.mean, 0.0)
        assertEquals(34.0, pending.getValue(WeeklyMetric.EFFORT).thisWeek.mean, 0.0)
        val scores = mapOf(day to 93.0, "2026-12-29" to 0.0, "2026-12-30" to Double.NaN, "2026-12-27" to 41.0)
        val rest = week(scores).getValue(WeeklyMetric.REST)
        assertEquals(1, rest.thisWeek.n)
        assertEquals(93.0, rest.thisWeek.mean, 0.0)
        assertEquals(41.0, rest.weekOverWeek.previous.mean, 0.0)
        val later = week(scores, "2026-12-30").getValue(WeeklyMetric.REST)
        assertEquals(2, later.thisWeek.n)
        assertEquals(46.5, later.thisWeek.mean, 0.0)
        assertEquals(82.0, week(mapOf(day to 82.0)).getValue(WeeklyMetric.REST).thisWeek.mean, 0.0)
    }

    @Test fun storedCorrectionsArriveWithoutDailyChanges() = runBlocking {
        val key = "sleep_performance"
        fun point(source: String, score: Double) = listOf(MetricSeriesRow(source, day, key, score))
        val current = MutableStateFlow(point("new", 93.0))
        val history = MutableStateFlow(point("my-whoop", 74.0))
        val local = MutableStateFlow(point("new-noop", 68.0))
        val empty = MutableStateFlow(emptyList<MetricSeriesRow>())
        val sources = mapOf("new" to current, "my-whoop" to history, "new-noop" to local)
        val dao = Proxy.newProxyInstance(WhoopDao::class.java.classLoader, arrayOf(WhoopDao::class.java)) { _, method, a ->
            when (method.name) {
                "metricSeriesFlow" -> {
                    assertEquals(key, a[1])
                    assertEquals("2026-12-15", a[2])
                    assertEquals(day, a[3])
                    sources[a[0] as String] ?: empty
                }
                "dailyMetricsRange" -> emptyList<DailyMetric>()
                else -> error("Unexpected read " + method.name)
            }
        } as WhoopDao
        val output = Channel<Map<String, Double>>(Channel.UNLIMITED)
        val collector = launch {
            WhoopRepository(dao).resolvedRestFlow("new", "2026-12-15", day).collect { output.send(it) }
        }
        try {
            withTimeout(10_000L) {
                assertEquals(mapOf(day to 93.0), output.receive())
                current.value = point("new", 82.0)
                assertEquals(mapOf(day to 82.0), output.receive())
                current.value = emptyList()
                assertEquals(mapOf(day to 74.0), output.receive())
                history.value = emptyList()
                assertEquals(mapOf(day to 68.0), output.receive())
                local.value = point("new-noop", 0.0)
                assertEquals(mapOf(day to 0.0), output.receive())
                local.value = point("new-noop", 101.0)
                assertEquals(emptyMap<String, Double>(), output.receive())
                local.value = listOf(
                    MetricSeriesRow("new-noop", "2026-12-14", key, 80.0),
                    MetricSeriesRow("new-noop", "2026-12-27", key, 88.0),
                    MetricSeriesRow("new-noop", "2026-12-28", key, Double.NaN),
                    MetricSeriesRow("new-noop", "2026-12-29", key, 93.0),
                )
                assertEquals(mapOf("2026-12-27" to 88.0), output.receive())
            }
        } finally {
            collector.cancel()
            output.close()
        }
    }
}
