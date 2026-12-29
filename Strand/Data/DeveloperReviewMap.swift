import Foundation
import SQLite3

/// A portable inventory of the exact committed snapshot, never a second read of the live store.
/// Restricted to the private developer export. Counts use SQLite's count optimization and do
/// not load waveforms, free text, identifiers or individual measurements into the map.
enum DeveloperReviewMap {
    static let filename = "review-map.json"

    static var demoRequested: Bool {
        #if DEBUG
        return AppleDemoSeeder.requested
        #else
        return false
        #endif
    }

    static var simulator: Bool {
        #if targetEnvironment(simulator)
        return true
        #else
        return false
        #endif
    }

    static func revision(_ value: String?) -> String? {
        guard let value, value.utf8.count == 40,
              value.utf8.allSatisfy({ (48...57).contains($0) || (97...102).contains($0) }) else { return nil }
        return value
    }

    static var buildRevision: String? {
        revision(Bundle.main.object(forInfoDictionaryKey: "NoopSourceRevision") as? String)
    }

    static func snapshot(_ url: URL, hasSettings: Bool) throws -> Data {
        var database: OpaquePointer?
        defer { if let database { sqlite3_close(database) } }
        guard sqlite3_open_v2(url.path, &database, SQLITE_OPEN_READONLY, nil) == SQLITE_OK,
              let database,
              sqlite3_exec(database, "PRAGMA trusted_schema=OFF; PRAGMA query_only=ON", nil, nil, nil) == SQLITE_OK
        else { throw CocoaError(.fileReadCorruptFile) }

        func rows(_ sql: String, _ read: (OpaquePointer) throws -> Void) throws {
            var statement: OpaquePointer?
            defer { if let statement { sqlite3_finalize(statement) } }
            guard sqlite3_prepare_v2(database, sql, -1, &statement, nil) == SQLITE_OK, let statement
            else { throw CocoaError(.fileReadCorruptFile) }
            while true {
                switch sqlite3_step(statement) {
                case SQLITE_ROW: try read(statement)
                case SQLITE_DONE: return
                default: throw CocoaError(.fileReadCorruptFile)
                }
            }
        }
        var tables: [String: [String: Any]] = [:]
        let schema = "SELECT name FROM sqlite_master WHERE type='table' AND name NOT GLOB 'sqlite_*' ORDER BY name"
        try rows(schema) { record in
            guard let raw = sqlite3_column_text(record, 0) else { throw CocoaError(.fileReadCorruptFile) }
            let name = String(cString: raw)
            let quoted = "\"" + name.replacingOccurrences(of: "\"", with: "\"\"") + "\""
            var columns: [String] = []
            try rows("PRAGMA table_info(\(quoted))") { column in
                if let field = sqlite3_column_text(column, 1) { columns.append(String(cString: field)) }
            }
            try rows("SELECT COUNT(*) FROM \(quoted)") { total in
                tables[name] = ["rows": sqlite3_column_int64(total, 0), "columns": columns]
            }
        }
        var map: [String: Any] = [
            "format": "noopU.review-map", "schema": 1,
            "appBuild": Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "?",
            "simulator": simulator, "demoSeedRequested": demoRequested,
            "settingsIncluded": hasSettings,
            "tables": tables,
            "time": [
                "backup.manifest.exportedAt": "Unix milliseconds",
                "sensor.ts": "Unix seconds",
                "device.start.unix": "Unix seconds",
                "journal.capturedAt": "Unix seconds",
                "day": "Local YYYY-MM-DD. The check-in and reading dates can differ.",
                "bedEstimate": "Local minutes after midnight",
                "upEstimate": "Local minutes after midnight"
            ],
            "readings": [
                "charge": "dailyMetric.recovery", "effort": "dailyMetric.strain",
                "hrvMs": "dailyMetric.avgHrv", "restingBpm": "dailyMetric.restingHr",
                "sleepMinutes": "dailyMetric.totalSleepMin", "rest": "metricSeries.sleep_performance",
                "stress": "lab.json stressDaily at export"
            ],
            "joins": [
                "device": "Use the exact deviceId within a stream. A stored sleep owner can carry the -noop suffix.",
                "score": "Check scoreInputProvenance and dayOwnership before attributing a daily value.",
                "beats": "Separate rrInterval by deviceId and srcChannel. Keep ord and seq. Inspect tsSuspect.",
                "journal": "Use noop-journal entries. Read the saved snapshot from the rested answer on its own day."
            ]
        ]
        map["sourceRevision"] = buildRevision
        return try DeveloperEvidence.encoded(map)
    }
}
