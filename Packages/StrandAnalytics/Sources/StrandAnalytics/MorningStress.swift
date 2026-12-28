import Foundation

/// The existing morning comparison on a 0–3 scale. Separate from the within-day heart-rate timeline.
public enum MorningStress {
    /// Only a usable comparison may contribute a z-score. Missing, flat and invalid inputs do
    /// not imply average activation. Keep the existing spread floor and orientation of each term.
    public static func score(rhr: Double?, meanRHR: Double?, sdRHR: Double,
                             hrv: Double?, meanHRV: Double?, sdHRV: Double) -> Double? {
        var total = 0.0
        var hasEvidence = false
        if let value = rhr, let mean = meanRHR, value.isFinite, mean.isFinite, value > 0, mean > 0,
           sdRHR.isFinite, sdRHR > 0.0001 {
            total += (value - mean) / sdRHR
            hasEvidence = true
        }
        if let value = hrv, let mean = meanHRV, value.isFinite, mean.isFinite, value > 0, mean > 0,
           sdHRV.isFinite, sdHRV > 0.0001 {
            total += (mean - value) / sdHRV
            hasEvidence = true
        }
        guard hasEvidence, total.isFinite else { return nil }
        return min(max(3.0 / (1.0 + exp(-total)), 0), 3)
    }
}
