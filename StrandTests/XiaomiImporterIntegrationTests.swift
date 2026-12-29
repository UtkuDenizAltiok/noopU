import XCTest
import Foundation
import WhoopStore
@testable import Strand

/// Exercise the real parser and storage path with generated data on every run.
final class XiaomiImporterIntegrationTests: XCTestCase {
    func testGeneratedExportRoundTripsIntoStoreTwice() async throws {
        let url = try makeMiFitnessHistory(days: 120)
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let store = try await WhoopStore.inMemory()
        for _ in 0..<2 {
            try await checkImport(url, into: store, expected: 120)
        }
    }

    func testRealExportRoundTripsIntoStore() async throws {
        guard let path = ProcessInfo.processInfo.environment["XIAOMI_REAL_DB"] else {
            throw XCTSkip("Set XIAOMI_REAL_DB to verify the full import pipeline")
        }
        try await checkImport(URL(fileURLWithPath: path), into: WhoopStore.inMemory())
    }

    private func checkImport(_ url: URL, into store: WhoopStore, expected: Int? = nil) async throws {
        let summary = try await XiaomiImporter.importExport(url: url, into: store)
        XCTAssertEqual(summary.sourceKind, .xiaomiBand)
        XCTAssertGreaterThan(summary.recordCount, 0)

        let id = XiaomiImporter.deviceId

        // Daily metrics landed and carry resting HR.
        let days = try await store.dailyMetrics(deviceId: id, from: "0000-00-00", to: "9999-99-99")
        XCTAssertGreaterThan(days.count, 100)
        XCTAssertTrue(days.contains { $0.restingHr != nil }, "some days should have resting HR")
        XCTAssertTrue(days.contains { ($0.totalSleepMin ?? 0) > 0 }, "some days should have sleep")

        // Sleep sessions landed with a valid hypnogram JSON.
        let sleeps = try await store.sleepSessions(deviceId: id, from: 0, to: Int(Date.distantFuture.timeIntervalSince1970), limit: 10_000)
        XCTAssertGreaterThan(sleeps.count, 0)
        let withStages = try XCTUnwrap(sleeps.first { ($0.stagesJSON?.count ?? 0) > 2 })
        let data = try XCTUnwrap(withStages.stagesJSON?.data(using: .utf8))
        let segs = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [[String: Any]])
        XCTAssertFalse(segs.isEmpty)
        let stages = Set(segs.compactMap { $0["stage"] as? String })
        XCTAssertTrue(stages.isSubset(of: ["wake", "light", "deep", "rem"]), "unexpected stage label in \(stages)")

        // Generic metric series is queryable by key.
        let keys = try await store.metricKeys(deviceId: id)
        XCTAssertTrue(keys.contains("steps"))
        XCTAssertTrue(keys.contains("sleep_score"))

        if let expected {
            XCTAssertEqual(days.count, expected)
            XCTAssertEqual(sleeps.count, expected)
            XCTAssertEqual(Set(sleeps.map(\.startTs)).count, expected)
        }
    }
}
