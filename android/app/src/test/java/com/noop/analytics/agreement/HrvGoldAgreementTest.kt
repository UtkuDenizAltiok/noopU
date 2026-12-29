package com.noop.analytics.agreement

import com.noop.analytics.HrvAnalyzer
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import kotlin.math.abs

/**
 * Compare identical NN series with independent sample statistics to 1e-6.
 * Always exercise generated series. With NOOP_HRV_FIXTURES, also score external
 * reference windows such as ECG or chest-belt recordings in a separate pass.
 */
class HrvGoldAgreementTest {

    private val tol = 1e-6

    @Test
    fun rmssdSdnnPnn50MatchTextbookReference() = AgreementControls.windows { inputs ->
        var windows = 0
        var maxRmssdErr = 0.0
        var maxSdnnErr = 0.0
        var maxPnnErr = 0.0
        val perSource = StringBuilder()

        for (obj in inputs) {
            val src = obj.optString("source", "external")
            val ws = obj.getJSONArray("windows")
            var srcWin = 0
            for (i in 0 until ws.length()) {
                val w = ws.getJSONObject(i)
                if (!w.has("refRmssd")) continue          // skip non-gold windows (whoop5-real carries a WHOOP-model ref, not a computed gold ref)
                val nnArr = w.getJSONArray("nn")
                if (nnArr.length() < 2) continue
                val nn = ArrayList<Double>(nnArr.length())
                for (j in 0 until nnArr.length()) nn.add(nnArr.getDouble(j))
                val contiguous = List(nn.size) { it > 0 } // fully clean series -> every successive pair valid

                val rmssd = HrvAnalyzer.rmssdRaw(nn)!!
                val sdnn = HrvAnalyzer.sdnnRaw(nn)!!
                val pnn50 = HrvAnalyzer.pnn50GapAware(nn, contiguous)!!

                val refR = w.getDouble("refRmssd")
                val refS = w.getDouble("refSdnn")
                val refP = w.getDouble("refPnn50")
                assertEquals("$src window $i RMSSD", refR, rmssd, tol)
                assertEquals("$src window $i SDNN", refS, sdnn, tol)
                assertEquals("$src window $i pNN50", refP, pnn50, tol)

                maxRmssdErr = maxOf(maxRmssdErr, abs(refR - rmssd))
                maxSdnnErr = maxOf(maxSdnnErr, abs(refS - sdnn))
                maxPnnErr = maxOf(maxPnnErr, abs(refP - pnn50))
                windows++
                srcWin++
            }
            perSource.append("$src=$srcWin ")
        }

        assertTrue("no gold windows scored (fixtures present but empty)", windows > 0)
        println("[M2] HRV agreement: $windows windows [${perSource.toString().trim()}] " +
            "maxErr rmssd=$maxRmssdErr sdnn=$maxSdnnErr pnn50=$maxPnnErr")
    }
}
