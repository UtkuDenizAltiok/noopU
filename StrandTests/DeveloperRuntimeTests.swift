import Foundation
import XCTest
@testable import Strand

final class DeveloperRuntimeTests: XCTestCase {
    func testPhoneBatteryKeepsARealZeroAndDropsUnavailableLevels() {
        XCTAssertEqual(DeveloperRuntime.percent(0), 0)
        XCTAssertEqual(DeveloperRuntime.percent(0.53), 53)
        XCTAssertEqual(DeveloperRuntime.percent(1), 100)
        for invalid in [Float.nan, .infinity, -1, 1.01] {
            XCTAssertNil(DeveloperRuntime.percent(invalid))
        }
    }

    func testMonotonicTimingsIgnoreClockCorrectionAndMissingCpu() {
        let anchor = ContinuousClock.now
        func point(_ ms: Int, _ cpu: Double?) -> DeveloperRuntime.Point {
            .init(instant: anchor.advanced(by: .milliseconds(ms)), unix: Double(2000 - ms),
                  cpu: cpu, memoryMiB: nil, thermal: "nominal", lowPower: false, battery: nil,
                  power: nil, protectedData: nil, refresh: nil, activeCores: 2)
        }
        for last in [nil, 1.0, 3.5] as [Double?] {
            let t = DeveloperRuntime.preparation(start: point(0, 2),
                backupFinished: anchor.advanced(by: .milliseconds(250)),
                logsFinished: anchor.advanced(by: .milliseconds(310)), end: point(1400, last))
            XCTAssertEqual(t["backupMs"], 250)
            XCTAssertEqual(t["diagnosticsMs"], 60)
            XCTAssertEqual(t["readingsMs"], 1090)
            XCTAssertEqual(t["totalMs"], 1400)
            XCTAssertEqual(t["processCpuSeconds"], last == 3.5 ? 1.5 : nil)
        }
        XCTAssertNil(point(0, nil).values["batteryPercent"])
        XCTAssertNil(point(0, nil).values["processCpuSeconds"])
    }

    @MainActor
    func testMacPayloadIsStructuredAndLeavesUnavailablePhoneEvidenceAbsent() async throws {
        let start = DeveloperRuntime.point()
        let data = try await DeveloperRuntime.encode(start: start, backupFinished: .now, logsFinished: .now)
        let root = try XCTUnwrap(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        XCTAssertEqual(root["schema"] as? Int, 1)
        XCTAssertEqual(root["platform"] as? String, "macOS")
        XCTAssertEqual(root["format"] as? String, "noopU.device")
        XCTAssertNil(root["metricKit"])
        let before = try XCTUnwrap(root["start"] as? [String: Any])
        XCTAssertNil(before["batteryPercent"])
        XCTAssertNotNil(before["thermal"])
        XCTAssertNotNil(before["footprintMiB"])
        let timing = try XCTUnwrap(root["preparation"] as? [String: Double])
        XCTAssertGreaterThanOrEqual(try XCTUnwrap(timing["totalMs"]), 0)
        XCTAssertNil(root["deviceName"])
        XCTAssertNil(root["identifierForVendor"])
    }
}
