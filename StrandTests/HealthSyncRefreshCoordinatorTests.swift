import XCTest
@testable import Strand

@MainActor
final class HealthSyncRefreshCoordinatorTests: XCTestCase {
    func testRefrescaElRepositorioDespuesDeSincronizarHealthKit() async {
        var eventos: [String] = []

        await HealthSyncRefreshCoordinator.run(
            sync: { eventos.append("sync") },
            refresh: { eventos.append("refresh") }
        )

        XCTAssertEqual(eventos, ["sync", "refresh"])
    }
}

extension HealthSyncRefreshCoordinatorTests {
    func testForegroundAndStrapWakeShareOneNonBlockingCheckAndNextWakeCanRetry() async {
        let probe = HealthGrantProbe()
        let started = expectation(description: "status lookup began")
        let gate = DispatchSemaphore(value: 0)
        let first = Task {
            await probe.anyGrant {
                XCTAssertFalse(Thread.isMainThread)
                started.fulfill()
                XCTAssertEqual(gate.wait(timeout: .now() + 5), .success)
                return false
            }
        }
        await fulfillment(of: [started], timeout: 5)
        // The first lookup is blocked. The joiner must still be able to run.
        let joined = Task { @MainActor in
            Task { @MainActor in gate.signal() }
            return await probe.anyGrant {
                XCTFail("Repeated the same system lookup while one was in progress")
                return true
            }
        }
        let result = await first.value
        let sameResult = await joined.value
        XCTAssertFalse(result)
        XCTAssertFalse(sameResult)
        let changed = await probe.anyGrant { true }
        XCTAssertTrue(changed)
    }
}
