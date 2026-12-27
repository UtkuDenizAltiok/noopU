package com.noop.analytics

import com.noop.data.RrInterval
import com.noop.data.StepSample
import java.util.Collections
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Test

class WindowOrderTest {
    @Test fun distantSegmentsDoNotAdvanceThroughEmptyTimeOrOverflow() {
        val early = List(300) { RrInterval("a", Long.MIN_VALUE + it, 1000 + it % 4 * 10) }
        val late = List(300) { RrInterval("a", Long.MAX_VALUE - 299 + it, 1000 + it % 4 * 10) }
        assertEquals(HrvAnalyzer.sdnnIndex(early, 512), HrvAnalyzer.sdnnIndex(early + late, 512))
        assertNotNull(HrvAnalyzer.sdnnIndex(late))
        assertNull(HrvAnalyzer.sdnnIndex(late, 0))
    }

    /** Swift stdout for 4096 inputs, including sparse nights, duplicate seconds, wraps and resets. */
    @Test fun matchSwiftWindowOrderDigest() {
        var hash = 14695981039346656037uL
        var valid = 0
        for (seed in 0 until 4096) {
            val rr = ArrayList<RrInterval>()
            val steps = ArrayList<StepSample>()
            val n = (seed * 53) % 249
            val start = 1_762_080_000L + seed * 79
            val width = listOf(30, 60, 127, 300)[seed % 4]
            for (i in 0 until n) {
                val r = (i * 31 + seed * 13) % 97
                val gap = if (i >= n / 2 && seed % 7 == 0) 977 else 0
                val t = start + i + gap - (if (seed % 3 == 0 && i % 13 == 5) 1 else 0)
                val ms = if (seed % 5 == 0 && r < 5) 270 else 930 + r
                rr.add(RrInterval("a", t, ms))
                val activity = if (seed % 4 == 0 || r == 5) null else r % 4
                val count = (65500 + i * (1 + seed % 5) + (if (r == 0) 600 else 0)) and 65535
                steps.add(StepSample("a", t, count, activity))
            }
            if (seed % 4 == 1) { steps.reverse(); rr.reverse() }
            if (seed % 4 == 2 && n > 4) {
                Collections.swap(steps, n / 2, 1)
                Collections.swap(rr, n / 2, 1)
            }
            val ordinary = StepsCounter.stepsInWindow(steps)
            val cycle = SleepAwareStepCounter.count(steps, emptyList())
            val spread = HrvAnalyzer.sdnnIndex(rr, width)
            if (spread != null) valid++
            val before = if (seed % 3 == 0) null else steps.firstOrNull()
            val span = PhysiologicalSteps.OwnerCoverage("a", start, start + n, 1)
            val edges = PhysiologicalSteps.counterEdges(before, if (seed % 5 == 0) emptyList() else listOf(span))
            for (byte in edges.toByteArray()) hash = (hash xor byte.toULong()) * 1099511628211uL
            for (value in listOf(ordinary ?: -1, cycle.totalTicks, cycle.rejectedActivityClassTicks, cycle.rejectedImplausibleTicks)) {
                hash = (hash xor value.toLong().toULong()) * 1099511628211uL
            }
            hash = (hash xor (spread?.toRawBits()?.toULong() ?: ULong.MAX_VALUE)) * 1099511628211uL
        }
        assertEquals("3721/9223cd978b8f4ce1", valid.toString() + "/" + hash.toString(16))
    }
}
