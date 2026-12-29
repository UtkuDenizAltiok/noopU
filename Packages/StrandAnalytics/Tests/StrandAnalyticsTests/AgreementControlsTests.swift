import Foundation
import XCTest
@testable import StrandAnalytics

/// Independent NumPy and SciPy controls shared with the Android agreement tests.
/// These are generated signals. No recordings or app scores are inputs to the generator.
final class AgreementControlsTests: XCTestCase {
    private struct Controls: Decodable {
        let source: String
        let windows: [Window]
        let recovery: [DriverCase]
    }

    private struct Window: Decodable {
        let nn: [Double]
        let refRmssd, refSdnn, refPnn50, refLfHf: Double
    }

    private struct DriverCase: Decodable {
        let hrv, rhr: Double
        let hrvBaselineUsable: Bool
        let hrvBaselineMean, hrvBaselineSpread, rhrBaselineMean, rhrBaselineSpread: Double?
        let resp, respBaselineMean, respBaselineSpread, sleepPerf, skinTempDev, expectedRecovery: Double?
    }

    private func load() throws -> Controls {
        let root = (0..<5).reduce(URL(fileURLWithPath: #filePath)) { dir, _ in dir.deletingLastPathComponent() }
        let url = root.appendingPathComponent("android/app/src/test/resources/agreement_controls.json")
        let data = try JSONDecoder().decode(Controls.self, from: Data(contentsOf: url))
        XCTAssertEqual(data.source, "synthetic")
        XCTAssertEqual(data.windows.count, 14)
        XCTAssertEqual(data.recovery.count, 50)
        return data
    }

    func testBeatStatisticsAndFrequencyRatio() throws {
        for w in try load().windows {
            let flags = w.nn.indices.map { $0 > 0 }
            XCTAssertEqual(try XCTUnwrap(HRVAnalyzer.rmssdRaw(w.nn)), w.refRmssd, accuracy: 1e-6)
            XCTAssertEqual(try XCTUnwrap(HRVAnalyzer.sdnnRaw(w.nn)), w.refSdnn, accuracy: 1e-6)
            XCTAssertEqual(try XCTUnwrap(HRVAnalyzer.pnn50GapAware(w.nn, flags)), w.refPnn50, accuracy: 1e-6)
            let ratio = try XCTUnwrap(HRVFreqDomain.freqDomain(rawRR: w.nn)?.lfhf)
            XCTAssertEqual(ratio, w.refLfHf, accuracy: w.refLfHf * 0.01)
        }
    }

    func testSpikesOnRegularSignals() throws {
        let samples = try load().windows.filter { (8...30).contains($0.refRmssd) }
        XCTAssertEqual(samples.count, 12)
        for every in [20, 10, 5] {
            var plainError = 0.0
            var gapError = 0.0
            for (phase, w) in samples.enumerated() {
                var noisy = w.nn
                for i in stride(from: 1 + phase % every, to: noisy.count - 1, by: every) {
                    noisy[i] = i.isMultiple(of: 2) ? 150 : 5_000
                }
                let plain = try XCTUnwrap(HRVAnalyzer.rmssdRaw(HRVAnalyzer.cleanRR(noisy)))
                let gap = try XCTUnwrap(HRVAnalyzer.analyze(rawRR: noisy).rmssd)
                plainError += abs(plain - w.refRmssd)
                gapError += abs(gap - w.refRmssd)
            }
            XCTAssertLessThan(gapError, plainError)
        }
    }

    func testRecoveryInputsAndMissingBaselines() throws {
        func baseline(_ mean: Double?, _ spread: Double?) -> RecoveryScorer.DriverBaseline? {
            guard let mean, let spread else { return nil }
            return .init(mean: mean, spread: spread)
        }
        for c in try load().recovery {
            let score = RecoveryScorer.recovery(
                hrv: c.hrv, rhr: c.rhr, resp: c.resp,
                hrvBaseline: baseline(c.hrvBaselineMean, c.hrvBaselineSpread),
                rhrBaseline: baseline(c.rhrBaselineMean, c.rhrBaselineSpread),
                respBaseline: baseline(c.respBaselineMean, c.respBaselineSpread),
                sleepPerf: c.sleepPerf, skinTempDev: c.skinTempDev, hrvBaselineUsable: c.hrvBaselineUsable)
            if let expected = c.expectedRecovery {
                XCTAssertEqual(try XCTUnwrap(score), expected, accuracy: 1e-6)
            } else {
                XCTAssertNil(score)
            }
        }
    }
}
