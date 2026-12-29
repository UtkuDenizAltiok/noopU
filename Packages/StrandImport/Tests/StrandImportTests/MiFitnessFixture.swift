import Foundation
#if canImport(SQLite3)
import SQLite3
#else
import GRDBSQLite
#endif

/// Build a minimal Mi Fitness-shaped SQLite file (the columns the importer reads:
/// `sid, key, time, value, zone_offset, time_zero, deleted`) and return its path.
func makeMiFitnessDB(_ rows: [(table: String, time: Int, zone: Int, value: [String: Any], deleted: Int)]) throws -> URL {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    let url = dir.appendingPathComponent("1000000000.db")
    // Use system SQLite so both test hosts can produce an independent input.
    var handle: OpaquePointer?
    defer { sqlite3_close(handle) }
    guard sqlite3_open(url.path, &handle) == SQLITE_OK, let db = handle else {
        throw CocoaError(.fileWriteUnknown)
    }
    func execute(_ sql: String) throws {
        guard sqlite3_exec(db, sql, nil, nil, nil) == SQLITE_OK else {
            throw CocoaError(.fileWriteUnknown)
        }
    }
    try execute("BEGIN")
    for table in Set(rows.map(\.table)).union(["steps"]) {
        guard table.allSatisfy({ $0.isLetter || $0.isNumber || $0 == "_" }) else {
            throw CocoaError(.fileWriteInvalidFileName)
        }
        try execute("""
            CREATE TABLE "\(table)" (sid TEXT, key TEXT, time INTEGER, value TEXT,
                zone_offset INTEGER, time_zero INTEGER, deleted INTEGER DEFAULT 0)
            """)
    }
    for r in rows {
        let data = try JSONSerialization.data(withJSONObject: r.value)
        let json = String(decoding: data, as: UTF8.self).replacingOccurrences(of: "'", with: "''")
        try execute("""
            INSERT INTO "\(r.table)" (sid, key, time, value, zone_offset, time_zero, deleted)
            VALUES ('default', '\(r.table)', \(r.time), '\(json)', \(r.zone), \(r.time), \(r.deleted))
            """)
    }
    try execute("COMMIT")
    return url
}

/// Test-only input shared by the parser and the app's store round-trip tests.
func makeMiFitnessHistory(days: Int) throws -> URL {
    var rows: [(String, Int, Int, [String: Any], Int)] = []
    for index in 0..<days {
        let day = 1_742_601_600 + index * 86_400
        let wake = day + 7 * 3600
        let bed = wake - 8 * 3600
        rows.append(("steps_day", day, 0, ["steps": 4_000 + index], 0))
        rows.append(("heart_rate_day", day, 0, ["avg_rhr": 55 + index % 8], 0))
        rows.append(("sleep_day", day, 0, ["total_duration": 480, "sleep_score": 80 + index % 10], 0))
        let stages = [
            ["start_time": bed, "end_time": bed + 7_200, "state": 3],
            ["start_time": bed + 7_200, "end_time": wake - 5_400, "state": 2],
            ["start_time": wake - 5_400, "end_time": wake, "state": 4],
        ]
        rows.append(("sleep", wake, 0, ["bedtime": bed, "out_bed_timestamp": wake,
                                         "sleep_deep_duration": 120, "sleep_light_duration": 270,
                                         "sleep_rem_duration": 90, "items": stages], 0))
    }
    return try makeMiFitnessDB(rows)
}
