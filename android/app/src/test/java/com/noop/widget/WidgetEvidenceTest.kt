package com.noop.widget

import com.noop.ble.LiveState
import java.time.Instant
import java.time.ZoneId
import java.time.ZoneOffset
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertSame
import org.junit.Assert.assertTrue
import org.junit.Test

class WidgetEvidenceTest {
    private val noon = 1_767_268_800_000L

    @Test
    fun overnightEvidenceMatchesSwiftAcrossClocksAndMissingDays() {
        // swiftc -O on WidgetSnapshot.swift, HrTrace.swift and StressTrace.swift.
        // Exact trace in WidgetReadingTests.overnightEvidenceTrace().
        val dates = listOf(1767225600L, 1772928000L, 1774742400L, 1792886400L, 1793491200L, 1798675200L)
        val ages = listOf(-1L, 0L, 120L, 121L, 900L, 901L, 10801L)
        val zones = listOf("UTC", "America/New_York", "America/Los_Angeles", "Europe/Berlin", "Asia/Kathmandu")
        var hash = 14_695_981_039_346_656_037uL
        var count = 0
        for (name in zones) {
            val zone = ZoneId.of(name)
            for (date in dates) {
                for (shift in listOf(-1, 0, 3599, 7200, 10800, 14399, 14400, 17999, 18000, 28800, 32400, 43200)) {
                    val time = (date + shift) * 1000
                    val clock = WidgetReadings(time, zone)
                    val local = Instant.ofEpochMilli(time).atZone(zone).toLocalDate()
                    for (delta in -2L..1L) {
                        val day = local.plusDays(delta).toString()
                        for (age in ages) {
                            val at = time - age * 1000
                            val (hr, stale) = HrDisplay.resolve(63, at, true, time)
                            val bits = local.toEpochDay() * 8 + (if (clock.acceptsScore(day, time)) 4 else 0) +
                                (if (hr == 63) 2 else 0) + (if (stale) 1 else 0)
                            hash = (hash xor bits.toULong()) * 1_099_511_628_211uL
                            count++
                        }
                    }
                }
            }
        }
        assertEquals(10_080, count)
        assertEquals("1952011281482216581", hash.toString())
    }

    @Test
    fun localFourExpiresTheEarlierDayAcrossOffsetChanges() {
        for ((name, date) in listOf("Europe/Berlin" to "2026-03-29", "Europe/Berlin" to "2026-10-25",
            "Australia/Lord_Howe" to "2026-04-05", "Australia/Lord_Howe" to "2026-10-04",
            "America/Santiago" to "2026-09-06")) {
            val zone = ZoneId.of(name)
            val day = java.time.LocalDate.parse(date)
            val previous = day.minusDays(1).toString()
            val end = day.atTime(4, 0).atZone(zone).toInstant().toEpochMilli()
            val before = WidgetReadings(end - 1, zone)
            val after = WidgetReadings(end, zone)
            assertTrue(name, before.acceptsScore(previous, end - 1))
            assertFalse(name, after.acceptsScore(previous, end - 1))
            assertTrue(name, before.acceptsScore(date, end - 1))
            assertTrue(name, after.acceptsScore(date, end - 1))
        }
    }

    @Test
    fun effortRoundingMatchesIntegerArithmeticAndSwiftForEveryHundredth() {
        for (i in 0..10000) {
            val value = i / 100.0
            val whole = WidgetScore.whole(value)
            val tenth = WidgetScore.tenths21(value)
            assertEquals((i + 50) / 100, whole)
            assertEquals((21 * i + 500) / 1000, tenth)
            assertTrue(WidgetScore.compatible(whole, tenth))
        }
        for (bad in listOf(null, -0.1, 100.01, Double.POSITIVE_INFINITY, Double.NEGATIVE_INFINITY, Double.NaN)) {
            assertNull(WidgetScore.whole(bad))
            assertNull(WidgetScore.tenths21(bad))
        }
    }

    @Test
    fun aScaleSwitchKeepsTheExactTenthAndNeverRevivesStaleEffort() {
        val now = Instant.parse("2026-01-01T08:00:00Z").toEpochMilli()
        val saved = mutableMapOf<String, Any>(
            "source" to "fixture", "linkAt" to now, "scoreDay" to "2026-01-01", "effort" to 68,
        )
        fun render(whoop: Boolean, at: Long = now, source: String = "fixture") =
            WidgetSnapshotStore.visible(saved, source, at, ZoneOffset.UTC, whoop)
        assertEquals("68", render(false).effortText)
        assertEquals(100, render(false).effortMax)
        assertNull(render(true).effortText) // Old widget data lost the original fraction.
        saved["effortTenths21"] = WidgetScore.tenths21(67.68)!!
        assertEquals("14.2", render(true).effortText)
        assertEquals(21, render(true).effortMax)
        assertEquals("68", render(false).effortText)
        assertNull(render(true, source = "other").effortText)
        assertNull(render(true, now + 86_400_000).effortText)
        for (bad in listOf(-1, 200, 211, Int.MAX_VALUE)) {
            saved["effortTenths21"] = bad
            assertNull(render(true).effortText)
        }
        saved["effort"] = 0
        saved["effortTenths21"] = 0
        assertEquals("0.0", render(true).effortText)
        assertEquals("0", render(false).effortText)
        saved.remove("effort")
        assertNull(render(true).effortText)
    }

    @Test
    fun midnightDisconnectRestartEmptySyncThenActualHistory() {
        val old = noon + (11 * 3600 + 55 * 60) * 1000
        val restart = old + 6 * 3600_000L
        val history = mutableMapOf<String, Any>(
            "source" to "watch-one", "scoreDay" to "2026-01-01", "updatedAt" to old, "linkAt" to old,
            "connected" to true, "hrLive" to true, "hrAt" to old, "hr" to 66, "recovery" to 79,
            "rest" to 83, "effort" to 28, "battery" to 61, "stressDay" to 20_454L,
            "stressSource" to "watch-one",
            "stressSeries" to StressTrace.encode(listOf(StressPoint(old / 1000 - 3300L, 1.3))),
        )
        fun read(at: Long, id: String = "watch-one") =
            WidgetSnapshotStore.visible(history, id, at, ZoneOffset.UTC)
        assertEquals(1, read(old).stressSeries.size)
        assertNull(read(restart).recoveryPct)
        assertNull(read(restart).heartRate)
        assertFalse(read(restart).connected)
        assertTrue(read(restart).stressSeries.isEmpty())
        history["linkAt"] = restart
        history["updatedAt"] = restart
        history["hrAt"] = restart
        history["hr"] = 65
        assertEquals(65, read(restart).heartRate)
        assertNull(read(restart).recoveryPct)
        history["updatedAt"] = restart + 901_000L
        history["linkAt"] = restart + 901_000L
        assertNull(read(restart + 901_000L).heartRate)
        assertNull(read(restart + 901_000L).restPct)
        history["scoreDay"] = "2026-01-02"
        history["recovery"] = 51
        history["effort"] = 0
        val filled = read(restart + 901_000L)
        assertEquals(51, filled.recoveryPct)
        assertEquals(0, filled.effortPct)
        assertNull(read(restart).recoveryPct)
        val newOwner = read(restart + 901_000L, "watch-two")
        assertNull(newOwner.batteryPct)
        assertNull(newOwner.recoveryPct)
        assertFalse(newOwner.connected)
        assertNull(read(old, "watch-two").heartRate)
        history.remove("scoreDay")
        assertNull(read(restart + 901_000L).recoveryPct)
    }

    @Test
    fun aReplayedPacketAndClockChangesCannotForgePulseOrGraphTime() {
        val initial = LiveState(connected = true).receivingHeart(66, noon)
        assertSame(initial, initial.receivingHeart(142, noon + 123_000L, replay = true))
        assertSame(initial, initial.receivingHeart(66, noon + 59_999L))
        assertSame(initial, initial.receivingHeart(0, noon + 60_000L))
        val renewed = initial.receivingHeart(66, noon + 60_000L)
        assertEquals(noon + 60_000L, renewed.heartSampleAtMs)
        assertEquals(noon + 1L, renewed.receivingHeart(66, noon + 1L).heartSampleAtMs)
        assertEquals(0L, renewed.clearedBiometrics().heartSampleAtMs)
        assertNull(HrDisplay.resolve(66, 0, true, noon).first)
        assertTrue(HrTrace.prune(listOf(HrPoint(noon / 1000L + 1L, 66)), noon / 1000L).isEmpty())
        assertTrue(WidgetReadings(noon, ZoneOffset.UTC)
            .stressPoints(listOf(StressPoint(noon / 1000 + 1L, 2.0)), 20_454L).isEmpty())
    }

    @Test
    fun sameTailAndCountButRevisedMiddleRefreshesOnce() {
        PushGate.resetForTest()
        RenderedGate.resetForTest()
        val old = WidgetSnapshot(
            source = "band", stressDay = 20_454L, updatedAtMs = noon,
            stressSeries = listOf(StressPoint(1L, 0.8), StressPoint(2L, 1.3), StressPoint(3L, 1.5)),
        )
        val revision = old.copy(
            stressSeries = listOf(StressPoint(1L, 0.8), StressPoint(2L, 2.1), StressPoint(3L, 1.5)),
            updatedAtMs = noon + 1000,
        )
        PushGate.markPushed(old)
        assertTrue(RenderedGate.changed(old, false))
        assertTrue(PushGate.admit(revision))
        assertTrue(RenderedGate.changed(revision, false))
        PushGate.markPushed(revision)
        assertFalse(PushGate.admit(revision))
        assertFalse(RenderedGate.changed(revision, false))
        assertFalse(PushGate.admit(revision.copy(stressDay = null, stressSeries = emptyList())))
        assertTrue(PushGate.admit(revision.copy(updatedAtMs = noon - 1)))
        assertTrue(PushGate.admit(revision.copy(source = "second")))
        PushGate.markPushed(revision.copy(source = "second", stressDay = null, stressSeries = emptyList()))
        assertTrue(PushGate.admit(revision.copy(source = "second")))
        assertTrue(StressWidgetProducer.shouldRescore(noon, noon + 1L, 900_000L))
    }
}
