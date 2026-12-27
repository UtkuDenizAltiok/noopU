import Foundation
import StrandAnalytics
import WhoopStore

// MARK: - Charge breakdown wiring (pure, testable)
//
// The fold-and-score wiring behind the "What shaped it" sheet, lifted out of the two views that had
// byte-identical private copies of it (TodayView.chargeBreakdown / CoupledView.chargeBreakdown). They
// differed only in which row they display and where their sleep-performance number comes from, both of
// which are inputs, so one function serves both.
//
// Extracted so it can be TESTED. Living inside a `View` struct as a private method meant the only way to
// exercise it was to render the view, so the iOS side of this path had no test at all while the Android
// twin did. Kotlin twin: `TodayScoring.recoveryChargeDrivers`.
//
// Pure: no SwiftUI state, no I/O, no store access. Nothing here invents a number. The drivers come from
// `RecoveryScorer.chargeDrivers` and the tier is SURFACED from `ScoreConfidence.charge` against the same
// HRV baseline the drivers scored with, so the header and the rows agree by construction. The baselines
// themselves are resolved once per refresh by `Repository.chargeBaselines` (#2525).
enum ChargeBreakdownWiring {
    /// Keep one dated row, even if a more recent day contains activity alone.
    static func nightReadings(_ days: [DailyMetric], through: String) -> DailyMetric? {
        days.lazy.filter { row in
            Baselines.isReadingDay(row.day, through: through) &&
                (row.avgHrv?.isFinite == true || row.restingHr != nil ||
                 row.totalSleepMin?.isFinite == true || row.respRateBpm?.isFinite == true)
        }.max { $0.day < $1.day }
    }


    /// Only attribute points to a saved local score reproduced from this exact row.
    /// A later import, changed sleep need or a new baseline can invalidate a projection.
    static func breakdown(baselines: ChargeBaselines.Resolved,
                          row: DailyMetric,
                          sleepPerfPercent: Double?) -> (drivers: [ChargeDriver], confidence: ScoreConfidence)? {
        guard let score = row.recovery, let saved = baselines.savedCharges[row.day],
              !saved.imported, saved.value == score else { return nil }
        return projection(baselines: baselines, row: row, sleepPerfPercent: sleepPerfPercent, matching: score)
    }

    /// The ordered Charge driver rows for `row` plus its confidence tier, scored against `baselines`, or nil
    /// when the night cannot honestly score (missing HRV or resting HR, or an HRV baseline that is not yet
    /// usable) so the sheet hides rather than showing fabricated rows.
    ///
    /// `baselines` is `Repository.chargeBaselines`: the baselines resolved with the engine's own rule
    /// (#2525), so these rows and the tier describe the baseline the Charge headline was scored against.
    /// Before #2525 this folded the whole visible history itself, which kept every imported night and every
    /// stored own night while the headline kept only the recent own nights plus the import; the page could
    /// show one baseline in the rows and score against another. (#2315 had already closed the same gap for
    /// the recalibration epoch; the resolver now applies both epochs.)
    ///
    /// `sleepPerfPercent` is the Rest composite on a 0-100 scale, divided by 100 here to match
    /// `AnalyticsEngine`'s `sleepPerf` form, so the Sleep row scores against the headline's own input.
    ///
    /// The resting-HR and respiration baselines are passed only when usable. `RecoveryScorer` and
    /// `chargeDrivers` both apply that gate themselves since #1990, so these are belt-and-braces rather
    /// than load-bearing; they are kept because they say the intent at the call site, which is where a
    /// reader looks first.
    static func projection(baselines: ChargeBaselines.Resolved, row: DailyMetric,
                           sleepPerfPercent: Double?, matching score: Double? = nil)
        -> (drivers: [ChargeDriver], confidence: ScoreConfidence)? {
        guard let hrv = row.avgHrv, hrv.isFinite, let rhr = row.restingHr,
              row.respRateBpm?.isFinite != false, row.skinTempDevC?.isFinite != false else { return nil }
        let hrvBase = baselines.hrv
        guard hrvBase.usable else { return nil }
        let rhrBase = baselines.restingHR
        let respBase = baselines.resp
        // The same-night Rest series may not be available yet. Follow pass two and
        // Android recoveryChargeDrivers without ever borrowing another night's Rest.
        let rest = sleepPerfPercent ?? AnalyticsEngine.Rest.composite(
            daily: row, needHours: SleepNeed.currentHours(), consistency: SleepRegularity.consistency)
        let sleepPerf = rest.map { $0 / 100.0 } ?? row.efficiency
        guard sleepPerf?.isFinite != false else { return nil }
        if let score {
            guard let replay = RecoveryScorer.recovery(
                hrv: hrv, rhr: Double(rhr), resp: row.respRateBpm,
                hrvBaseline: hrvBase, rhrBaseline: rhrBase, respBaseline: respBase,
                sleepPerf: sleepPerf, skinTempDev: row.skinTempDevC),
                  abs(replay - score) <= 1e-9 else { return nil }
        }
        let drivers = RecoveryScorer.chargeDrivers(
            hrv: hrv, rhr: Double(rhr), resp: row.respRateBpm,
            hrvBaseline: hrvBase,
            rhrBaseline: rhrBase.usable ? rhrBase : nil,
            respBaseline: respBase.usable ? respBase : nil,
            sleepPerf: sleepPerf,
            skinTempDev: row.skinTempDevC)
        return (drivers, ScoreConfidence.charge(recovery: row.recovery, hrvBaseline: hrvBase))
    }
}
