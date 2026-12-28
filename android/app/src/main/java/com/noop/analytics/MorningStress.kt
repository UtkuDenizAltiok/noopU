package com.noop.analytics

import kotlin.math.exp

/** The morning score uses a separate comparison from the intraday curve. */
object MorningStress {
    /** Swift twin `MorningStress.score`. A neutral score requires a real comparison. */
    fun score(
        rhr: Double?, meanRHR: Double?, sdRHR: Double,
        hrv: Double?, meanHRV: Double?, sdHRV: Double,
    ): Double? {
        var total = 0.0
        var hasEvidence = false
        if (rhr != null && meanRHR != null && rhr.isFinite() && meanRHR.isFinite() &&
            rhr > 0.0 && meanRHR > 0.0 && sdRHR.isFinite() && sdRHR > 0.0001
        ) {
            total += (rhr - meanRHR) / sdRHR
            hasEvidence = true
        }
        if (hrv != null && meanHRV != null && hrv.isFinite() && meanHRV.isFinite() &&
            hrv > 0.0 && meanHRV > 0.0 && sdHRV.isFinite() && sdHRV > 0.0001
        ) {
            total += (meanHRV - hrv) / sdHRV
            hasEvidence = true
        }
        if (!hasEvidence || !total.isFinite()) return null
        return (3.0 / (1.0 + exp(-total))).coerceIn(0.0, 3.0)
    }
}
