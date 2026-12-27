import Foundation

/// Keeps the ordering between the Health import and the cache that feeds Today.
/// HealthKit writes to the local store first; only then is the visible repository refreshed.
@MainActor
enum HealthSyncRefreshCoordinator {
    static func run(sync: () async -> Void, refresh: () async -> Void) async {
        await sync()
        await refresh()
    }
}

/// Foreground and fresh-strap wakes may overlap. Read share status only once
/// per overlapping group, never on the UI thread. An unknown result is not
/// cached, since permission may change outside the app.
@MainActor
final class HealthGrantProbe {
    private var current: Task<Bool, Never>?

    func anyGrant(_ check: @escaping @Sendable () -> Bool) async -> Bool {
        if let current { return await current.value }
        let probe = Task.detached(priority: .utility) { check() }
        current = probe
        defer { current = nil }
        return await probe.value
    }
}
