package com.noop.widget

import com.noop.ui.logicalDay
import java.time.Instant
import java.time.ZoneId

/** Current calendar dates and clocks for one widget render. A write, a pulse and
 * a completed night can have three different times. No clock polls or wakes the phone. */
internal class WidgetReadings(
    private val nowMs: Long,
    zone: ZoneId = ZoneId.systemDefault(),
) {
    private val now = Instant.ofEpochMilli(nowMs).atZone(zone)
    private val localDate = now.toLocalDate()
    private val localKey = localDate.toString()
    private val logicalKey = logicalDay(now).toString()

    fun acceptsScore(day: String?, savedAtMs: Long): Boolean =
        savedAtMs in 1..nowMs && (day == localKey || day == logicalKey)

    fun acceptsLink(atMs: Long): Boolean =
        atMs in 1..nowMs && nowMs - atMs <= HrDisplay.STALE_CAP_MS

    fun stressDay(day: Long): Long? = day.takeIf { it == localDate.toEpochDay() }

    fun stressPoints(points: List<StressPoint>, day: Long?): List<StressPoint> {
        if (day != localDate.toEpochDay()) return emptyList()
        val lower = localDate.atStartOfDay(now.zone).toEpochSecond()
        val upper = now.toEpochSecond()
        return points.filter { it.ts in lower..upper }
    }
}
