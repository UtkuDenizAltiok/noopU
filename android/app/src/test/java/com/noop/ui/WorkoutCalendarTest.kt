package com.noop.ui

import java.time.LocalDate
import java.time.ZoneId
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class WorkoutCalendarTest {
    @Test fun skippedMidnightDoesNotMoveTheEdgesByAnHour() {
        val zone = ZoneId.of("America/Santiago")
        fun local(day: Int) = LocalDate.of(2024, 9, day).atStartOfDay(zone).toEpochSecond()
        val week = requireNotNull(WorkoutCalendar(zone, LocalDate.of(2024, 9, 8)).window(7))
        assertEquals(local(2), week.first)
        assertEquals(local(9), week.last + 1)
        assertTrue(local(2) + 900 in week)
        assertFalse(local(9) + 900 in week)
    }

    @Test fun sparseLogsWidenWithoutShiftingTheEndOfThePeriod() {
        val dates = WorkoutCalendar(ZoneId.of("UTC"), LocalDate.of(2024, 1, 1))
        val options = listOf(7, 30, 90, 365)
        val midnight = 1_704_067_200L
        val old = midnight - 500 * 86_400
        val recent = midnight - 6 * 86_400
        val month = midnight - 26 * 86_400
        val tomorrow = midnight + 86_400
        val rows = listOf(month, old, tomorrow, recent, recent - 1)
        assertEquals(7 to listOf(recent), dates.select(rows, options) { it })
        assertEquals(30 to listOf(month, recent, recent - 1), dates.select(rows, options, needsTwo = true) { it })
        val stale = listOf(old, old - 3600)
        assertEquals(null to stale, dates.select(stale, options) { it })
        assertEquals(30 to listOf(month), dates.select(listOf(month, old), options) { it })
        assertEquals(7, dates.select(listOf(recent, recent), options, needsTwo = true) { it }.first)
        assertNull(dates.window(0))
        assertNull(dates.window(-1))
    }

    /** The optimized Swift output matches the independent Python date calculation. */
    @Test fun eightZonesAcrossLeapAndCommonYears() {
        var count = 0
        var digest = 0L
        for (id in listOf("UTC", "America/New_York", "Europe/Berlin", "America/Santiago",
            "Australia/Lord_Howe", "Pacific/Kiritimati", "Asia/Kathmandu", "Europe/Istanbul")) {
            val zone = ZoneId.of(id)
            val first = LocalDate.of(2024, 1, 1)
            repeat(731) { offset ->
                val dates = WorkoutCalendar(zone, first.plusDays(offset.toLong()))
                for (days in listOf(7, 30, 90, 180, 365)) {
                    val window = requireNotNull(dates.window(days))
                    digest = digest * 31 + window.first
                    digest = digest * 31 + (window.last + 1)
                    count++
                }
            }
        }
        assertEquals(29240, count)
        assertEquals("403b812391c6b920", digest.toULong().toString(16))
    }
}
