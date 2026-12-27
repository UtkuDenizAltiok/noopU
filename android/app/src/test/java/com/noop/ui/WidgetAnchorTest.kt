package com.noop.ui

import com.noop.data.DailyMetric
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

/** The Android widgets have no score date label. They use the same current-day rule
 * as the iPhone widgets and the Android ongoing notification. */
class WidgetAnchorTest {
    private val previous = DailyMetric(deviceId = "a", day = "2026-06-18", recovery = 72.0, strain = 76.0)
    private val current = DailyMetric(deviceId = "a", day = "2026-06-19", strain = 0.0)
    private val future = DailyMetric(deviceId = "a", day = "2026-07-12", recovery = 90.0)

    @Test
    fun currentAndPartialRowsDoNotBorrowChargeOrEffort() {
        for (score in listOf(55.0, 0.0, null)) {
            val today = current.copy(recovery = score)
            val selected = resolveTodayRow(listOf(previous, today, future), current.day, current.day)
            assertEquals(today, selected)
            assertEquals(score, selected?.recovery)
            assertEquals(0.0, selected?.strain)
        }
    }

    @Test
    fun noCurrentRowStaysEmptyDespiteOlderOrFutureScores() {
        for (days in listOf(emptyList(), listOf(previous), listOf(future), listOf(previous, future))) {
            assertNull(resolveTodayRow(days, current.day, current.day))
        }
    }

    @Test
    fun earlyBankedNightWinsEvenBeforeScoring() {
        assertEquals(previous, resolveTodayRow(listOf(previous, current), previous.day, current.day))
        for (score in listOf(66.0, null)) {
            val early = current.copy(recovery = score, totalSleepMin = 430.0)
            assertEquals(early, resolveTodayRow(listOf(previous, early, future), previous.day, current.day))
        }
    }
}
