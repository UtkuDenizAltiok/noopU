import Foundation
import SwiftUI
import StrandAnalytics

/// Assemble a diagnostic bundle and present the mandatory review. Only an explicit
/// Share hands the reviewed files to the system. The user chooses the destination.
@MainActor
final class TestCentreReport: ObservableObject {

    /// A report pending the user's review. The screen presents a sheet bound to `gate.previewText` while
    /// this is non-nil; confirming calls `confirm()`, cancelling calls `cancel()`.
    struct Pending: Identifiable {
        let id = UUID()
        let profile: TestDomain
        var gate: ReportReviewGate
        /// #1002: true when the selected profile's test mode is NOT on at report time (never activated,
        /// or turned off) - so the bundle carries no capture for the very thing being reported. The
        /// review sheet shows a plain warning off this; the #812 capture_check can't cover it because it
        /// only grades ACTIVE domains. Always false for the master profile (it has no wear-and-capture
        /// mode of its own).
        var modeInactive: Bool = false
    }

    /// Non-nil while a report is awaiting review. Drive a `.sheet(item:)` off this.
    @Published var pending: Pending?

    /// A one-line status banner the screen can show after a share fires (the app has no global toast).
    @Published var lastStatus: String?

    /// Build the redacted bundle for `mode` and stage it for review. Nothing leaves the device yet.
    /// Async under the hood (#1002): the storage probe reads the store actor, so the bundle is staged a
    /// beat after the tap; the sheet presents off `pending` exactly as before. `repo` is the live
    /// Repository for the row-count probe - nil (tests/previews) skips the store read and the meta keeps
    /// the honest zeroed block.
    func start(mode: TestMode, live: LiveState, repo: Repository? = nil) {
        lastStatus = nil
        Task { @MainActor [weak self] in
            let storage = await TestCentreReport.storageProbe(repo: repo, live: live)
            // #1002: the connected model. BLEManager persists the DETECTED family to this key on every
            // connect, so it reflects the strap that actually linked - nil before any strap ever did.
            // Read, never guessed.
            let model = UserDefaults.standard.string(forKey: "selectedWhoopModel")
            let entries = TestBundleAssembler.assemble(profile: mode.domain, live: live,
                                                       storage: storage, strapModel: model)
            self?.pending = Pending(profile: mode.domain,
                                    gate: ReportReviewGate(entries: entries),
                                    modeInactive: mode.domain != .master && !TestCentre.active(mode.domain))
        }
    }

    /// #1002: the REAL storage probe behind meta.json's storage block, replacing the Phase-1 zeros.
    /// - db_bytes: the store's on-disk footprint (whoop.sqlite + its -wal/-shm sidecars), read off the
    ///   filesystem so it is the byte count a maintainer can reason about.
    /// - rows: per-table row counts read via the store (the same COUNTs the store's stats surface runs).
    /// - raw_capture_bytes: the banked rawBatch bytes in the store PLUS the on-disk raw-capture .jsonl
    ///   when the frame recorder is on - the full raw-capture footprint (#590).
    /// Returns nil when nothing was readable (store unopenable AND no file), so the caller's zeroed
    /// fallback stays an honest "unreadable", never a fabricated figure.
    static func storageProbe(repo: Repository?, live: LiveState) async -> TestBundleMeta.Storage? {
        let fm = FileManager.default
        var dbBytes = 0
        if let path = try? StorePaths.defaultDatabasePath() {
            for suffix in ["", "-wal", "-shm"] {
                dbBytes += (try? fm.attributesOfItem(atPath: path + suffix))?[.size] as? Int ?? 0
            }
        }
        var rows: [String: Int] = [:]
        var rowBytes: [String: Int] = [:]
        var rawBytes = 0
        if let store = await repo?.storeHandle() {
            // #1911: every accumulating table, not the nine this used to name. The old shape read eight
            // counts out of a test helper and bolted `steps` on beside them, which silently omitted
            // ppgHr, sleepState, ppgWaveform and v18Aux — the four Android already reports and flags as
            // "can each be large". A footprint that leaves out a blob table cannot attribute the bytes it
            // exists to explain, which is exactly what #1911 needs answered. There are two of them since
            // #2847: `ppgWaveformSample` and `ecgWaveformSample`.
            if let counts = try? await store.storageRowCounts() { rows = counts }
            // #1911: bytes beside the counts. Rows alone cannot say which table holds a large store -
            // ppgWaveformSample's rows carry a BLOB, so it is precisely where a row model misleads, and
            // precisely the table this question is usually about. Estimated (sampled payload, no index or
            // page overhead), so it is a lower bound to compare against db_bytes, not a second file size.
            if let bytes = try? await store.storageByteEstimates(rowCounts: rows) { rowBytes = bytes }
            // `rawOutboxStats`, not `storageStats`: the latter counts all thirteen decoded tables to
            // return a total this probe does not use, and those are full scans on exactly the stores
            // this report is pulled from.
            rawBytes = (try? await store.rawOutboxStats().bytes) ?? 0
        }
        if let url = live.puffinCaptureURL {
            rawBytes += (try? fm.attributesOfItem(atPath: url.path))?[.size] as? Int ?? 0
        }
        guard dbBytes > 0 || !rows.isEmpty || rawBytes > 0 else { return nil }
        return TestBundleMeta.Storage(dbBytes: dbBytes, rows: rows, rawCaptureBytes: rawBytes,
                                      rowBytes: rowBytes)
    }

    /// The user read the report and confirmed: share only what they reviewed.
    func confirm() {
        guard var p = pending else { return }
        p.gate.confirm()
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"
        #if os(iOS)
        let platform = "iOS"
        #else
        let platform = "macOS"
        #endif
        pending = nil
        Task { [weak self] in
            await TestReportFlow.run(profile: p.profile, version: version, platform: platform,
                                     gate: p.gate) { [weak self] msg in self?.lastStatus = msg }
        }
    }

    /// The user cancelled the review: nothing is shared.
    func cancel() { pending = nil }
}
