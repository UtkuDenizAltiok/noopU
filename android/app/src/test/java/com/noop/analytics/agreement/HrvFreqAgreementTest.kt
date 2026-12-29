package com.noop.analytics.agreement

import com.noop.analytics.HrvFreqDomain
import org.json.JSONArray
import org.junit.Assert.assertTrue
import org.junit.Test
import kotlin.math.abs

/**
 * Compare the LF/HF ratio with SciPy Lomb–Scargle on the same irregular time grid.
 * Absolute power normalization differs across implementations. The ratio cancels it.
 */
class HrvFreqAgreementTest {

    @Test
    fun lfHfRatioAgreesWithScipyReference() =
        AgreementControls.cases("windows", "hrv_freq_cases.json", ::compare)

    private fun compare(arr: JSONArray) {
        var compared = 0
        var sumRel = 0.0
        var maxRel = 0.0
        for (i in 0 until arr.length()) {
            val c = arr.getJSONObject(i)
            val nnArr = c.getJSONArray("nn")
            val nn = ArrayList<Double>(nnArr.length())
            for (j in 0 until nnArr.length()) nn.add(nnArr.getDouble(j))
            val bands = HrvFreqDomain.freqDomainRaw(nn) ?: continue
            val lfhf = bands.lfhf ?: continue
            if (c.isNull("refLfHf")) continue
            val ref = c.getDouble("refLfHf")
            if (ref <= 0.0) continue
            val rel = abs(lfhf - ref) / ref
            sumRel += rel; maxRel = maxOf(maxRel, rel); compared++
        }
        assertTrue("no LF/HF-comparable windows", compared > 0)
        if (AgreementControls.isGeneratedWindows(arr)) {
            assertTrue("missing generated LF/HF results", compared == arr.length())
            assertTrue("generated LF/HF differs from SciPy by more than 1%", maxRel <= 0.01)
        }
        val meanRel = sumRel / compared
        println("[freq] LF/HF ratio vs scipy: $compared windows, mean rel err=${"%.3f".format(meanRel)}, max=${"%.3f".format(maxRel)}")
        // Two independent Lomb-Scargle implementations agree on the ratio to within a modest tolerance
        // (windowing/detrend differ). Assert the MEAN relative error is bounded — the ratio is right, not noise.
        assertTrue("mean LF/HF relative error too high ($meanRel) — spectral shape diverges", meanRel < 0.5)
    }
}
