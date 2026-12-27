package com.noop.ui

import java.time.LocalDate
import java.time.ZoneId

/** Shared local-day bounds for one rendering of Workouts. Swift twin `WorkoutCalendar`. */
internal class WorkoutCalendar(
    private val zone: ZoneId = ZoneId.systemDefault(),
    private val today: LocalDate = LocalDate.now(zone),
) {
    private val end = today.plusDays(1).atStartOfDay(zone).toEpochSecond()

    fun window(days: Int): LongRange? {
        if (days <= 0) return null
        val start = today.minusDays(days.toLong() - 1).atStartOfDay(zone).toEpochSecond()
        return if (start < end) start until end else null
    }

    /** Choose the first period containing a workout, or two on first open. Never shift an old log to today. */
    fun <Row> select(
        rows: List<Row>,
        choices: List<Int>,
        needsTwo: Boolean = false,
        start: (Row) -> Long,
    ): Pair<Int?, List<Row>> {
        if (choices.isEmpty()) return null to rows
        var latest: Long? = null
        var previous: Long? = null
        for (row in rows) {
            val time = start(row)
            if (time >= end) continue
            if (latest == null || time >= latest) {
                previous = latest
                latest = time
            } else if (previous == null || time > previous) {
                previous = time
            }
        }
        val anchor = (if (needsTwo) previous else latest) ?: return null to rows
        for (days in choices) {
            val bounds = window(days) ?: continue
            if (anchor in bounds) return days to rows.filter { start(it) in bounds }
        }
        return null to rows
    }
}
