package com.noop.analytics.agreement

import com.noop.analytics.HrvAnalyzer
import org.json.JSONObject
import org.junit.Assert.assertTrue
import org.junit.Test
import java.util.Random
import kotlin.math.abs

/**
 * Replace interior beats with deterministic out-of-range spikes and compare
 * the errors of naive splicing and gap-aware differences on regular rhythms.
 * Generated windows and optional clean chest recordings are scored separately.
 */
class HrvOpticalRobustnessTest {

    private fun goldWindows(inputs: List<JSONObject>): List<Pair<List<Double>, Double>> {
        val out = ArrayList<Pair<List<Double>, Double>>()
        for (obj in inputs) {
            val source = obj.optString("source")
            if (source != "synthetic" && !source.contains("ECG", true) && !source.contains("Polar", true)) continue
            val ws = obj.getJSONArray("windows")
            for (i in 0 until ws.length()) {
                val w = ws.getJSONObject(i)
                val nnArr = w.getJSONArray("nn")
                if (nnArr.length() < 30) continue
                val nn = ArrayList<Double>(nnArr.length())
                for (j in 0 until nnArr.length()) nn.add(nnArr.getDouble(j))
                out.add(nn to w.getDouble("refRmssd"))
            }
        }
        return out
    }

    /** Replace interior beats with an out-of-range spike at [density]; each is cleaned out, splicing its
     *  neighbours. Deterministic per (window index, density). */
    private fun degrade(nn: List<Double>, density: Double, seed: Long): List<Double> {
        val r = Random(seed)
        return nn.mapIndexed { i, v ->
            if (i in 1 until nn.size - 1 && r.nextDouble() < density) (if (r.nextBoolean()) 5000.0 else 150.0) else v
        }
    }

    private fun plain(raw: List<Double>): Double? = HrvAnalyzer.cleanRR(raw).let { if (it.size >= 2) HrvAnalyzer.rmssdRaw(it) else null }
    private fun gap(raw: List<Double>): Double? = HrvAnalyzer.analyzeRaw(raw).rmssd

    // Limit the claim to regular rhythms. Irregular windows are diagnostic only.
    private fun isRegularWindow(goldRmssd: Double) = goldRmssd in 8.0..30.0

    @Test
    fun gapAwareCutsMaeOnRegularRhythmsUnderOpticalArtifacts() = AgreementControls.windows { inputs ->
        val gold = goldWindows(inputs)
        val resting = gold.filter { isRegularWindow(it.second) }
        assertTrue("no regular comparison windows", resting.isNotEmpty())
        println("[M3] reference windows=${gold.size}; regular (8-30ms RMSSD)=${resting.size}")

        // Stratify the FULL set by true RMSSD to show WHERE gap-aware helps (honest boundary), at 10%.
        val bins = listOf(0.0 to 30.0, 30.0 to 60.0, 60.0 to 100.0, 100.0 to 1e9)
        for ((lo, hi) in bins) {
            var pm = 0.0; var gm = 0.0; var n = 0
            for ((wi, pair) in gold.withIndex()) {
                val (nn, goldR) = pair
                if (goldR < lo || goldR >= hi) continue
                val raw = degrade(nn, 0.10, wi * 1315423911L + 17)
                val p = plain(raw) ?: continue; val g = gap(raw) ?: continue
                pm += abs(p - goldR); gm += abs(g - goldR); n++
            }
            if (n == 0) continue
            println("[M3] RMSSD ${lo.toInt()}-${if (hi > 1e8) "inf" else hi.toInt()}ms (n=$n): " +
                "plainMAE=${"%.2f".format(pm / n)}  gapMAE=${"%.2f".format(gm / n)}  " +
                "improvement=${"%.0f".format((pm / n - gm / n) / (pm / n) * 100)}%")
        }

        // Assert on the RESTING regime (the real sleep-HRV use case) across an artifact-density sweep.
        for (d in listOf(0.05, 0.10, 0.20)) {
            var pm = 0.0; var gm = 0.0; var n = 0
            for ((wi, pair) in resting.withIndex()) {
                val (nn, goldR) = pair
                val raw = degrade(nn, d, wi * 1315423911L + 17)
                val p = plain(raw) ?: continue; val g = gap(raw) ?: continue
                pm += abs(p - goldR); gm += abs(g - goldR); n++
            }
            assertTrue("no usable pairs for density $d", n > 0)
            pm /= n; gm /= n
            println("[M3] regular density=${"%.0f".format(d * 100)}%: plainMAE=${"%.2f".format(pm)}  " +
                "gapMAE=${"%.2f".format(gm)}  improvement=${"%.0f".format((pm - gm) / pm * 100)}%  (n=$n)")
            assertTrue("regular density $d: gap-aware MAE ($gm) must be < plain MAE ($pm)", gm < pm)
        }
    }
}
