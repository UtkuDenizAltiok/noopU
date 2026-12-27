package com.noop.analytics

import com.noop.data.HrSample
import com.noop.data.RrInterval
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class HrvObservationTest {
    private fun fixture(gap: Int) = (0 until 40).map { i ->
        RrInterval("band", (if (i < 20) i else i - 1 + gap).toLong(), if (i < 20) 800 else 900)
    }

    @Test fun timedPairsMatchOptimizedSwiftOracle() {
        // swiftc -O, HrvObservationTests.observedTrace. Exact IEEE bits.
        var count = 0
        var hash = 127L
        fun put(value: Long) { hash = hash * 1_000_003L + value }
        fun metric(value: Double?) = put(value?.toRawBits() ?: -1L)
        for (seed in 0 until 16) {
            for (n in listOf(0, 1, 19, 20, 21, 40, 81, 120)) {
                for (gap in listOf(-5, 0, 1, 2, 5, 6, 12, 40)) {
                    for (drop in listOf(0, 7, 23)) {
                        val rows = mutableListOf<RrInterval>()
                        var t = 80
                        for (i in 0 until n) {
                            t += if (i % 11 == 0) gap else (i + seed) % 3
                            var v = 810 + (seed * 53 + i * 43) % 108
                            if (drop > 0 && (i + seed) % drop == 0) v = if (i % 2 == 0) 290 else 1540
                            rows.add(RrInterval("band", t.toLong(), v))
                        }
                        val h = HrvAnalyzer.analyze(rows)
                        assertEquals(h, HrvAnalyzer.analyzeTimed(rows.map { it.ts }, rows.map { it.rrMs.toDouble() }))
                        put(h.nInput.toLong())
                        put(h.nClean.toLong())
                        metric(h.rmssd)
                        metric(h.sdnn)
                        metric(h.pnn50)
                        metric(h.meanNN)
                        count++
                    }
                }
            }
        }
        assertEquals(3072, count)
        assertEquals(4_112_186_875_927_729_467L, hash)
    }

    @Test fun missingBlockCannotAddASuccessiveDifferenceOrChangeBeatSpread() {
        val data = fixture(40)
        val old = HrvAnalyzer.analyzeRaw(data.map { it.rrMs.toDouble() })
        val result = HrvAnalyzer.analyze(data)
        assertEquals(40, result.nInput)
        assertEquals(old.nClean, result.nClean)
        assertEquals(old.meanNN, result.meanNN)
        assertEquals(old.sdnn, result.sdnn)
        assertEquals(0.0, result.rmssd!!, 0.0)
        assertEquals(0.0, result.pnn50!!, 0.0)
        assertTrue(old.rmssd!! > 16)
        val window = SleepStager.sessionHrvWindows(0L, 300L, data, emptyList())
        assertEquals(0.0, window.first().rmssd!!, 0.0)
        assertEquals(0.0, HrvAnalyzer.rollingRmssd(data, windowSec = 120).last().second, 0.0)
        for (gap in listOf(0, 1, 2, 5)) {
            val rows = fixture(gap)
            assertEquals(HrvAnalyzer.analyzeRaw(rows.map { it.rrMs.toDouble() }), HrvAnalyzer.analyze(rows))
        }
        for (gap in listOf(-4, 6, 90)) assertEquals(0.0, HrvAnalyzer.analyze(fixture(gap)).rmssd!!, 0.0)
    }

    @Test fun isolatedBeatsGiveNoPairMetricOrDaytimeBaseline() {
        val sparse = (0 until 40).map { RrInterval("band", 7L * it, 800 + it) }
        val r = HrvAnalyzer.analyze(sparse)
        assertEquals(40, r.nClean)
        assertNotNull(r.sdnn)
        assertNull(r.rmssd)
        assertNull(r.pnn50)
        assertNull(SleepStager.sessionHrvWindows(0L, 300L, sparse, emptyList()).first().rmssd)
        assertTrue(HrvAnalyzer.rollingRmssd(sparse, windowSec = 120).isEmpty())
        val hr = (0 until 600).map { HrSample("band", 32_400L + it, 65) }
        val rr = (0 until 120).map { RrInterval("band", 32_400L + 30 * it, 810 + (it % 2) * 80) }
        val agg = DaytimeBaselines.dayDaytimeAggregate(hr, rr, 0L)
        assertEquals(65.0, agg.hr!!, 0.0)
        assertNull(agg.rmssd)
    }
}
