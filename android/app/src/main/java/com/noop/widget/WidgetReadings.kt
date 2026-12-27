package com.noop.widget

import com.noop.ui.EffortScale
import com.noop.ui.UnitFormatter
import com.noop.ui.logicalDay
import kotlin.math.roundToInt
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

/** The widget only needs two display integers. Never convert from the rounded percentage. */
internal object WidgetScore {
    fun whole(value: Double?): Int? = value?.takeIf { it in 0.0..100.0 }?.roundToInt()

    fun tenths21(value: Double?): Int? = value?.takeIf { it in 0.0..100.0 }?.let {
        (UnitFormatter.roundedEffortTenth(UnitFormatter.effortValue(it, EffortScale.WHOOP)) * 10).roundToInt()
    }

    /** The two rounded displays must be compatible with the same underlying value.
     * Half a point plus half a tenth is at most 15.5 in hundredths of the 21-point scale. */
    fun compatible(whole: Int?, tenths: Int?): Boolean =
        whole != null && whole in 0..100 && tenths != null && tenths in 0..210 &&
            kotlin.math.abs(whole * 21 - tenths * 10) <= 15
}
