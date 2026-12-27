package com.noop.analytics

import com.noop.data.DailyMetric
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.util.Locale

class ReadinessTrainingLoadTest {
    private fun metric(day: Int, strain: Double?, hrv: Double = 60.0, rhr: Int = 52): DailyMetric =
        DailyMetric(
            deviceId = "test-device",
            day = String.format(Locale.US, "2026-01-%02d", day),
            restingHr = rhr,
            avgHrv = hrv,
            strain = strain,
            respRateBpm = 14.0,
        )

    @Test
    fun pairedApiLeavesExistingReadinessExactlyUnchanged() {
        val days = (1..28).map { day ->
            metric(
                day,
                strain = if (day <= 21) 5.0 else 15.0,
                hrv = if (day % 2 == 0) 62.0 else 58.0,
                rhr = if (day % 2 == 0) 54 else 50,
            )
        }

        val existing = ReadinessEngine.evaluate(days)
        val paired = ReadinessEngine.evaluateWithTrainingLoad(days)

        assertEquals(existing, paired.readiness)
        assertTrue(paired.trainingLoad.isAvailable)
        assertEquals(TrainingLoadEngine.State.BUILDING, paired.trainingLoad.state)
        assertNotNull(paired.trainingLoad.ctl)
        assertNotNull(paired.trainingLoad.atl)
        assertNotNull(paired.trainingLoad.tsb)
    }

    @Test
    fun existingAcwrAndMonotonyRemainOwnedByReadiness() {
        val days = (1..28).map { day ->
            metric(day, if (day <= 21) 5.0 else (12 + day % 3).toDouble())
        }
        val paired = ReadinessEngine.evaluateWithTrainingLoad(days)

        assertNotNull(paired.readiness.acwr)
        assertNotNull(paired.readiness.monotony)
        assertTrue(paired.trainingLoad.isAvailable)
        assertEquals("2026-01-28", paired.trainingLoad.endDay)
    }

    @Test
    fun missingLoadBreaksTrainingModelWithoutSuppressingReadiness() {
        val days = (1..28).map { metric(it, if (it == 21) null else 10.0) }
        val paired = ReadinessEngine.evaluateWithTrainingLoad(days)

        assertNotEquals(ReadinessEngine.Level.INSUFFICIENT, paired.readiness.level)
        assertEquals(TrainingLoadEngine.State.UNAVAILABLE, paired.trainingLoad.state)
        assertEquals(
            TrainingLoadEngine.UnavailableReason.NOT_ENOUGH_CONTIGUOUS_DAYS,
            paired.trainingLoad.unavailableReason,
        )
        assertEquals(7, paired.trainingLoad.contiguousDays)
    }

    @Test
    fun explicitMissingTodayFailsClosedForBothAnalyses() {
        val days = (1..28).map { metric(it, 10.0) }
        val paired = ReadinessEngine.evaluateWithTrainingLoad(days, today = "2026-02-01")

        assertEquals(ReadinessEngine.Level.INSUFFICIENT, paired.readiness.level)
        assertEquals(TrainingLoadEngine.State.UNAVAILABLE, paired.trainingLoad.state)
        assertEquals(TrainingLoadEngine.UnavailableReason.MISSING_TARGET_DAY, paired.trainingLoad.unavailableReason)
    }

    @Test
    fun explicitTodayIgnoresFutureTrainingRows() {
        val days = (1..28).map { day -> metric(day, if (day <= 20) 10.0 else 100.0) }
        val paired = ReadinessEngine.evaluateWithTrainingLoad(days, today = "2026-01-20")

        assertEquals(ReadinessEngine.evaluate(days.take(20)), paired.readiness)
        assertEquals(1.0, paired.readiness.acwr!!, 0.0)
        assertEquals("2026-01-20", paired.trainingLoad.endDay)
        assertEquals(20, paired.trainingLoad.contiguousDays)
        assertEquals(10.0, paired.trainingLoad.points.last().load, 0.0)
    }

    @Test
    fun observedCalendarDays() {
        val days = (1..28).map { metric(it, 5.0) }
        val control = ReadinessEngine.evaluate(days)
        assertEquals(ReadinessEngine.Level.BALANCED, control.level)
        assertEquals(1.0, control.acwr!!, 0.0)
        assertEquals(control, ReadinessEngine.evaluate(days.reversed()))
        val week = days.takeLast(7).map { it.copy(day = it.day.replace("-01-", "-03-")) }
        assertNull(ReadinessEngine.evaluate(days.take(21) + week).acwr)
        val zero = days.dropLast(1) + metric(28, 0.0)
        assertEquals(8.0 / 9, ReadinessEngine.evaluate(zero).acwr!!, 1e-12)
        val varied = days.dropLast(1) + metric(28, 10.0)
        assertEquals(ReadinessEngine.evaluate(varied), ReadinessEngine.evaluate(varied + varied.last()))
    }

    @Test
    fun conflictingOrMissingLoadsBreakTheWeek() {
        val days = (1..28).map { metric(it, (it % 5).toDouble()) }
        val hole = days.filter { it.day != "2026-01-26" }
        for (rows in listOf(hole, hole + metric(26, null), days + metric(26, 10.0), hole + metric(26, -1.0))) {
            val read = ReadinessEngine.evaluate(rows)
            assertNull(read.acwr)
            assertNull(read.monotony)
            assertEquals(ReadinessEngine.Level.BALANCED, read.level)
            assertEquals(read, ReadinessEngine.evaluate(rows.reversed()))
        }
    }

    @Test
    fun loadAloneCannotSupplyOvernightEvidence() {
        val days = (1..27).map { metric(it, 5.0) }
        val last = metric(28, 5.0)
        val missing = last.copy(avgHrv = null, restingHr = null)
        val stale = last.copy(day = "2026-03-28")
        for (rows in listOf(days + missing, days + stale, days + last.copy(avgHrv = 0.0, restingHr = 0))) {
            val read = ReadinessEngine.evaluate(rows)
            assertEquals(ReadinessEngine.Level.INSUFFICIENT, read.level)
            assertEquals(ScoreConfidence.CALIBRATING, read.confidence)
        }
    }
}
