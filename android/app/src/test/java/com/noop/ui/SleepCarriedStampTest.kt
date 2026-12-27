package com.noop.ui

import com.noop.data.DailyMetric
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** #1946: a carried prior-night metric value must be stamped with its day so it is not passed off
 *  as tonight's read. The [Metric] data class now carries `latestDay` alongside `latest`, and
 *  [Metric.carriedMetricCaption] returns a [DisplayText.Resource] when the value is from a prior
 *  day, so the string lives in `strings.xml` where the i18n audit and the locale files can see it.
 *  Byte-parity twin of Swift `SleepCarriedStampTests`. */
class SleepCarriedStampTest {

    private fun day(d: String, resp: Double? = null, eff: Double? = null): DailyMetric =
        DailyMetric(
            deviceId = "test", day = d, totalSleepMin = 420.0, efficiency = eff,
            deepMin = 80.0, remMin = 90.0, lightMin = 200.0, disturbances = null,
            restingHr = null, avgHrv = null, recovery = null, strain = null,
            exerciseCount = null, spo2Pct = null, skinTempDevC = null, respRateBpm = resp,
        )

    // Exercise the screen's real metric reader, including its historical series.
    @Test fun carryIgnoresFutureAndInvalidDatesInTheHeadlineAndTrend() {
        val days = listOf(day("2026-02-27", resp = 14.1), day("2026-02-29", resp = 30.0),
            day("2026-03-01", resp = Double.NaN), day("2026-03-02", resp = 41.0))
        val resp = metric(days, "2026-03-01") { it.respRateBpm }
        assertEquals("2026-02-27", resp.latestDay)
        assertEquals(14.1, resp.latest!!, 0.0)
        assertEquals(listOf(14.1), resp.series)
        assertEquals(14.1, resp.typical!!, 0.0)
        val kept = eligibleVitalRows(days, "2026-03-01")
        assertEquals(listOf("2026-02-27", "2026-03-01"), kept.map { it.day })
        assertNull(kept.last().respRateBpm)
    }

    @Test fun unverifiedOxygenIsOptionalAndNeverSuppliesARange() {
        val days = listOf(day("2026-06-12"), day("2026-06-13"))
        val estimates = mapOf("2026-06-13" to 88.0, "2026-06-14" to 97.0)
        assertNull(latestOxygenRow(days, estimates, false, "2026-06-13"))
        val candidate = latestOxygenRow(days, estimates, true, "2026-06-13")
        assertEquals("2026-06-13", candidate?.day)
        val display = oxygenReading(candidate, estimates, true)
        assertTrue(display.isEstimate)
        assertEquals(88.0, display.value!!, 0.0)
        assertEquals(com.noop.analytics.VitalBands.Band.NO_DATA, display.banding.band)
        val withImported = listOf(days.first().copy(spo2Pct = 98.0), days.last())
        val measured = latestOxygenRow(withImported, estimates, true, "2026-06-13")
        assertEquals("2026-06-12", measured?.day)
        val preferred = oxygenReading(measured, estimates, true)
        assertEquals(98.0, preferred.value!!, 0.0)
        assertEquals(false, preferred.isEstimate)
        assertNull(oxygenReading(candidate, estimates, false).value)
        assertNull(oxygenReading(candidate, mapOf("2026-06-13" to Double.NaN), true).value)
    }

    @Test fun dashboardBuildsEachDistinctNightOnlyOnce() {
        val today = "2026-03-04"
        val prior = "2026-03-03"
        val keys = listOf("resp", "spo2", "spo2raw", "rhr", "hrv", "skin")
        val calls = mutableListOf<String?>()
        fun resolve(rows: List<DailyMetric>): List<String?> =
            latestVitalTiles(eligibleVitalRows(rows, today), today, emptyMap(), false) { row ->
                calls.add(row?.day)
                keys.associateWith { row?.day }
            }
        val complete = day(today, resp = 14.1).copy(spo2Pct = 98.0, spo2Red = 100, spo2Ir = 200,
            restingHr = 61, avgHrv = 59.0, skinTempC = 34.2)
        assertEquals(List(6) { today }, resolve(listOf(complete)))
        assertEquals(listOf(today), calls)
        calls.clear()
        val recent = complete.copy(avgHrv = null, spo2Pct = null, spo2Red = null, spo2Ir = null)
        val earlier = day(prior).copy(avgHrv = 68.0, skinTempDevC = -0.55)
        val stale = complete.copy(day = "2026-02-24")
        val result = resolve(listOf(recent, complete.copy(day = "2026-03-05"), earlier, stale))
        assertEquals(listOf(today, null, null, today, prior, today), result)
        assertEquals(listOf(today, null, prior), calls)
    }

    /** Resolve a DisplayText to its raw string for assertions. */
    private fun DisplayText?.asString(): String? = when (this) {
        is DisplayText.Resource -> {
            // The test runs under JVM unit tests without Android resources, so resolve the
            // format string manually. The resource is "Carried · %1$s".
            "Carried · ${args.joinToString("")}"
        }
        is DisplayText.Dynamic -> value
        null -> null
    }

    /** A value from TODAY's own day is NOT carried — `latestDay` is null, no stamp. */
    @Test fun todayValueIsNotCarried() {
        val days = listOf(day("2026-08-13", resp = 15.6))
        val resp = metric(days, "2026-08-13") { it.respRateBpm }
        assertEquals(15.6, resp.latest!!, 1e-9)
        assertNull("today's own value must not be marked as carried", resp.latestDay)
        assertNull(Metric.carriedMetricCaption(resp.latestDay, resp.latest))
    }

    /** A value from a PRIOR day within the carry window IS carried — `latestDay` is set, and the
     *  caption stamps it as a DisplayText.Resource pointing at the string resource. */
    @Test fun priorDayValueIsCarriedAndStamped() {
        val days = listOf(day("2026-08-11", resp = 14.1), day("2026-08-12"))
        val resp = metric(days, "2026-08-13") { it.respRateBpm }
        assertEquals(14.1, resp.latest!!, 1e-9)
        assertEquals("the carried value's source day is tracked", "2026-08-11", resp.latestDay)
        val caption = Metric.carriedMetricCaption(resp.latestDay, resp.latest)
        assertNotNull("a carried value must produce a stamp caption", caption)
        assertTrue("caption must be a Resource", caption is DisplayText.Resource)
        val resolved = caption.asString()
        assertTrue("caption must contain 'Carried': $resolved", resolved!!.contains("Carried"))
    }

    /** A nil latest has no stamp — the tile falls through to "vs typical" or "—". */
    @Test fun noValueHasNoStamp() {
        assertNull(Metric.carriedMetricCaption("2026-08-11", null))
        assertNull(Metric.carriedMetricCaption(null, 15.6))
        assertNull(Metric.carriedMetricCaption(null, null))
    }

    /** A stale value (outside the carry window) has no latest and no stamp. */
    @Test fun staleValueHasNoLatestAndNoStamp() {
        val days = mutableListOf(day("2026-07-29", resp = 16.2), day("2026-07-30", resp = 15.6))
        for (i in 1..13) days.add(day(String.format("2026-08-%02d", i)))
        val resp = metric(days, "2026-08-13") { it.respRateBpm }
        assertNull(resp.latest)
        assertNull(resp.latestDay)
        assertNull(Metric.carriedMetricCaption(resp.latestDay, resp.latest))
    }

    /** A fresh sibling metric (efficiency, present every night) is NOT carried when today has a value. */
    @Test fun freshSiblingIsNotCarried() {
        val days = listOf(day("2026-08-12", eff = 90.0), day("2026-08-13", eff = 88.0))
        val eff = metric(days, "2026-08-13") { it.efficiency }
        assertEquals(88.0, eff.latest!!, 1e-9)
        assertNull("today's own efficiency is not carried", eff.latestDay)
    }
}
