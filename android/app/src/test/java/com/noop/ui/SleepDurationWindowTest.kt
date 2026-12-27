package com.noop.ui

import com.noop.data.DailyMetric
import java.time.LocalDate
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** Today and Sleep must display the same nights, separate from the debt chart. */
class SleepDurationWindowTest {
    private fun night(key: String, minutes: Double?) = DailyMetric(
        deviceId = "demo", day = key, totalSleepMin = minutes,
        deepMin = 80.0, remMin = 90.0, lightMin = 200.0, efficiency = 90.0,
    )

    @Test fun thirtyBarsAndTheirAverageExcludeOlderNights() {
        val first = LocalDate.of(2024, 1, 1)
        val rows = (0L..30L).map {
            night(first.plusDays(it).toString(), if (it == 0L) 180.0 else 480.0)
        }
        val data = sleepDurationTrend(rows, "2024-01-31")
        assertEquals(List(30) { 8.0 }, data.hours)
        assertEquals(480.0, data.averageMinutes!!, 0.0)
        val model = requireNotNull(buildSleepModel(rows, null, todayKey = "2024-01-31"))
        assertEquals(data, model.duration)
        assertEquals(14, model.trendDebtHours.size)
        assertEquals(data.dates.takeLast(14), model.trendDebtDates)
        assertEquals("2024-01-18", model.trendDebtDates.first())
    }

    @Test fun missingDaysDoNotReplaceRecordedNights() {
        val first = LocalDate.of(2024, 1, 1)
        val rows = (0L..55L).map { night(first.plusDays(it).toString(), if (it < 31) 480.0 else null) } +
            night("2024-02-26", 420.0)
        val data = sleepDurationTrend(rows, "2024-03-01")
        assertEquals(30, data.hours.size)
        assertEquals(478.0, data.averageMinutes!!, 0.0)
    }

    @Test fun sortLatestValidCorrectionAndRejectUnusableRows() {
        val data = sleepDurationTrend(listOf(
            night("2024-03-03", 300.0), night("2024-03-01", 420.0), night("2024-03-03", 480.0),
            night("2024-03-03", null), night("2024-03-04", Double.POSITIVE_INFINITY), night("2024-03-05", Double.NaN),
            night("2024-02-30", 240.0), night("2024-03-6", 270.0), night("9999-12-31", 360.0),
            night("2024-03-07", -1.0), night("2024-03-08", 0.0),
        ), "2024-03-09")
        assertEquals(listOf(7.0, 8.0), data.hours)
        assertEquals(listOf("2024-03-01", "2024-03-03"), data.dates)
        assertEquals(450.0, data.averageMinutes!!, 0.0)
    }

    @Test fun noRecordedNightHasNoAverage() {
        val data = sleepDurationTrend(listOf(night("2024-02-29", null), night("2024-03-01", 0.0)), "2024-03-01")
        assertTrue(data.hours.isEmpty())
        assertNull(data.averageMinutes)
    }
}
