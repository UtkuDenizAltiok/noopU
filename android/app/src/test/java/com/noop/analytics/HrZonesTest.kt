package com.noop.analytics

import com.noop.data.HrSample
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertNotSame
import org.junit.Assert.assertSame
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * Tests HrZones.timeInZone — time-in-zone accumulation from an HR stream.
 * Pure-function tests; no DB. Kotlin twin of the StrandAnalytics HRZonesTests.
 */
class HrZonesTest {
    @Test fun filledEffortUsesAllReadingsAndRejectsThinOrPartialData() = runBlocking {
        for (method in listOf(StrainScorer.Method.EDWARDS, StrainScorer.Method.BANISTER)) {
            val trace = (0 until 10800).map { HrSample("t", it.toLong(), if (it < 8000) 81 else 167) }
            val filled = StrainScorer.workoutStrain(0, 10800, 190.0, method = method) { first, last, limit ->
                trace.subList(first.toInt(), minOf(last.toInt() + 1, first.toInt() + limit))
            }
            val expected = StrainScorer.strain(trace, maxHR = 190.0, method = method)
            assertTrue(filled != null)
            assertEquals(expected, filled)
            val thin = StrainScorer.workoutStrain(0, 3600, 190.0, method = method) { _, _, _ ->
                (0 until 100).map { HrSample("t", it + (if (it < 50) 0L else 2800L), 183) }
            }
            assertNull(thin)
            val broken = StrainScorer.workoutStrain(0, 10800, 190.0, method = method) { first, _, limit ->
                if (first == 0L) trace.take(limit) else null
            }
            assertNull(broken)
        }
    }

    @Test fun workoutFillsMatch3072OptimizedSwiftReplays() = runBlocking {
        var hash = 14_695_981_039_346_656_037uL
        val steps = intArrayOf(1, 5, 10, 30)
        repeat(3072) { seed ->
            val step = steps[seed % 4]
            val n = 590 / step + (seed / 4) % 40
            val samples = (0 until n).map { i ->
                val hole = if (seed % 7 == 0 && i >= n / 2) 127 else 0
                val bpm = (i * 17 + seed * 31) % 136 + 60
                HrSample("t", (i * step + hole).toLong(), bpm)
            }
            val end = samples.last().ts + step
            val method = if (seed % 3 == 0) StrainScorer.Method.BANISTER else StrainScorer.Method.EDWARDS
            val score = StrainScorer.workoutStrain(
                0, end, 165.0 + seed % 41, 49.0 + seed % 16, method, if (seed % 5 == 0) "female" else "male",
            ) { _, _, _ -> samples }
            if (seed == 0) assertNull(score)
            if (seed == 6) assertEquals(34.98, score!!, 0.0)
            if (seed == 57) assertEquals(34.6, score!!, 0.0)
            hash = (hash xor (score ?: -1.0).toRawBits().toULong()) * 1_099_511_628_211uL
        }
        assertEquals(3_130_016_022_618_136_977uL, hash)
    }

    @Test fun workoutClockExcludesTheNextSessionAndClipsTheTail() {
        val zones = HrZones.zones(maxHR = 200.0)
        val samples = listOf(-1 to 191, 90 to 191, 0 to 111, 0 to 191, 30 to 141, 60 to 128)
            .map { (ts, bpm) -> HrSample("t", ts.toLong(), bpm) }
        val t = HrZones.timeInZone(samples, zones, from = 0, until = 69)
        assertEquals(listOf(30.0, 9.0, 30.0, 0.0, 0.0), t.seconds)
        assertEquals(69.0, t.total, 0.0)
        assertEquals(0.0, HrZones.timeInZone(samples, zones, 60, 60).total, 0.0)
        assertEquals(0.0, HrZones.timeInZone(listOf(HrSample("t", 1L, 0)), zones).total, 0.0)
        val odd = listOf(Long.MAX_VALUE - 1, Long.MIN_VALUE, 1L, 0L, 29L).map { HrSample("t", it, 95) }
        assertEquals(5.0, HrZones.timeInZone(odd, zones, Long.MIN_VALUE, Long.MAX_VALUE).belowZone1, 0.0)
    }

    @Test fun sustainedCadenceChangesAndIsolatedGaps() {
        val zones = HrZones.zones(maxHR = 200.0)
        fun split(samples: List<Pair<Int, Int>>, end: Long): List<Double> =
            HrZones.timeInZone(samples.map { (ts, bpm) -> HrSample("t", ts.toLong(), bpm) }, zones, 0, end).seconds
        val fast = (0 until 120).map { it to 111 }
        val slow = (0 until 4).map { it * 30 to 185 }
        val expected = listOf(120.0, 0.0, 0.0, 0.0, 120.0)
        assertEquals(expected, split(fast + slow.map { it.first + 120 to it.second }, 240))
        assertEquals(expected, split(slow + fast.map { it.first + 120 to it.second }, 240))
        assertEquals(listOf(120.0, 0.0, 0.0, 0.0, 1.0), split(fast + (149 to 185), 180))
        assertEquals(listOf(1.0, 0.0, 0.0, 0.0, 1.0), split(listOf(0 to 111, 240 to 185), 600))
        assertEquals(listOf(90.0, 0.0, 0.0, 0.0, 120.0),
            split(slow + listOf(150 to 111, 180 to 111, 210 to 111), 240))
    }

    @Test fun longRecordingAcrossSeveralPagesAndAReadFailure() = runBlocking {
        val zones = HrZones.zones(maxHR = 200.0)
        val all = (0L until 8190L).map { HrSample("t", it, 111) } +
            (0L until 10L).map { HrSample("t", 8190 + it * 30, 190) } +
            (8490L until 112000L).map { HrSample("t", it, 149) }
        var cursor = 0
        val t = HrZones.workoutTimeInZone(0, 112000, zones) { first, last, limit ->
            assertEquals(111999L, last)
            assertEquals(if (cursor == 0) 0L else all[cursor - 1].ts + 1, first)
            val page = all.subList(cursor, minOf(cursor + limit + 12, all.size))
            cursor += minOf(limit, page.size)
            page
        }
        assertEquals(listOf(8190.0, 0.0, 103510.0, 0.0, 300.0), t?.seconds)
        assertEquals(HrZones.timeInZone(all, zones, 0, 112000), t)
        val partial = HrZones.workoutTimeInZone(0, 112000, zones) { first, _, limit ->
            if (first == 0L) all.take(limit) else null
        }
        assertNull(partial)
    }

    @Test fun matchesOptimizedSwiftAcross4096MixedCadences() {
        var digest = 14_695_981_039_346_656_037uL
        val steps = intArrayOf(1, 2, 5, 30, 29, 60, 1, 15)
        repeat(4096) { seed ->
            val samples = ArrayList<HrSample>()
            var ts = -3L
            repeat(61) { j ->
                val bpm = (seed * 17 + 61 * j) % 192 + 40
                samples.add(HrSample("t", ts, bpm))
                if ((seed + j) % 17 == 0) samples.add(HrSample("t", ts, 155))
                val group = (seed / 17 + j / 15) % 8
                ts += if ((j + seed) % 19 == 0) 180 else steps[group]
            }
            if (seed % 3 == 0) samples.reverse()
            val end = ts - seed % 71
            val zones = HrZones.zones(maxHR = 152.0 + seed % 54)
            val t = HrZones.timeInZone(samples, zones, 0, end)
            assertTrue(t.total <= end && t.total >= 0)
            val bins = listOf(t.belowZone1) + t.seconds
            if (seed == 0) assertEquals(listOf(115.0, 35.0, 39.0, 7.0, 72.0, 330.0), bins)
            if (seed == 2) assertEquals(listOf(109.0, 41.0, 71.0, 64.0, 35.0, 274.0), bins)
            for (bin in bins) {
                digest = (digest xor bin.toRawBits().toULong()) * 1_099_511_628_211uL
            }
        }
        assertEquals(11_065_511_869_521_961_765uL, digest)
    }


    @Test
    fun timeInZone_capsHugePositiveGap() {
        // Regression (#366): three 1 Hz zone-1 samples (median gap 1 s), then one sample an HOUR
        // later. The 3600 s gap before the last sample must be capped at the median (1 s) — as the
        // comment promises — not credited in full, so one wear gap / sparse stretch can't blow up a
        // bucket.
        val zs = HrZones.zones(maxHR = 200.0)
        val hr = listOf(
            HrSample(deviceId = "t", ts = 0L, bpm = 110),
            HrSample(deviceId = "t", ts = 1L, bpm = 110),
            HrSample(deviceId = "t", ts = 2L, bpm = 110),
            HrSample(deviceId = "t", ts = 3602L, bpm = 110),
        )
        val tiz = HrZones.timeInZone(hr, zs)
        assertTrue(
            "a huge inter-sample gap must be capped at the median, not credited in full",
            tiz.total < 10.0,
        )
        assertEquals(tiz.total, tiz.secondsInZone(1), 1e-9) // all of it is zone 1
    }

    // --- HrZoneSetCache: coachZone runs ~1 Hz but the zone set only changes when maxHR does. ---

    /** The same maxHR reuses the exact zone-set instance (identity, not just equality) across ticks. */
    @Test fun hrZoneSetCache_reusesSetWhileMaxHrUnchanged() {
        val cache = HrZoneSetCache()
        val first = cache.zones(190.0)
        repeat(1_000) { assertSame(first, cache.zones(190.0)) }
        assertEquals(190.0, first.maxHR, 0.0)
    }

    /** A changed maxHR rebuilds. Single-entry by design (coachZone's maxHR is stable), so returning to a
     *  previous value rebuilds again rather than restoring an older instance. */
    @Test fun hrZoneSetCache_rebuildsWhenMaxHrChanges() {
        val cache = HrZoneSetCache()
        val a = cache.zones(190.0)
        val b = cache.zones(180.0)
        assertNotSame(a, b)
        assertEquals(180.0, b.maxHR, 0.0)
        val a2 = cache.zones(190.0)
        assertNotSame(a, a2)               // single-entry: not restored, rebuilt
        assertEquals(a, a2)                // but value-equal — same pure output for the same maxHR
    }

    @Test
    fun customBpmBoundariesReplacePercentageEdges() {
        val zs = HrZones.zones(
            maxHR = 200.0,
            customLowerBounds = listOf(95.0, 118.0, 142.0, 168.0, 184.0),
        )
        assertEquals("custom", zs.source)
        assertEquals(listOf(95.0, 118.0, 142.0, 168.0, 184.0), zs.zones.map { it.lower })
        assertEquals(1, zs.zoneNumber(117.0))
        assertEquals(2, zs.zoneNumber(118.0))
        assertEquals(4, zs.zoneNumber(168.0))
        assertEquals(5, zs.zoneNumber(184.0))
        assertEquals(5, zs.zoneNumber(230.0))
    }

    @Test
    fun invalidCustomBoundariesFallBackToDefaults() {
        val zs = HrZones.zones(
            maxHR = 200.0,
            customLowerBounds = listOf(100.0, 120.0, 120.0, 160.0, 180.0),
        )
        assertEquals("manual", zs.source)
        assertEquals(listOf(100.0, 120.0, 140.0, 160.0, 180.0), zs.zones.map { it.lower })
    }

    @Test
    fun defaultEditorBoundsPreserveIntegerClassification() {
        assertEquals(listOf(94, 113, 131, 150, 169), HrZones.defaultLowerBounds(187.0))
    }
}
