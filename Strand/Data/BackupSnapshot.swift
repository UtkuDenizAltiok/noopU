import Foundation
import SQLite3

/// Export from a fixed read transaction. A checkpoint alone can't protect a file
/// from a second checkpoint during compression. The source is always read-only.
enum BackupSnapshot {
    static func write(from database: URL, to target: URL) throws {
        guard database.isFileURL, target.isFileURL,
              !FileManager.default.fileExists(atPath: target.path) else { throw CocoaError(.fileWriteFileExists) }
        var input: OpaquePointer?
        var output: OpaquePointer?
        defer {
            sqlite3_close(output)
            sqlite3_close(input)
        }
        guard sqlite3_open_v2(database.path, &input, SQLITE_OPEN_READONLY, nil) == SQLITE_OK,
              sqlite3_exec(input, "BEGIN", nil, nil, nil) == SQLITE_OK else { throw CocoaError(.fileReadUnknown) }
        defer { sqlite3_exec(input, "ROLLBACK", nil, nil, nil) }
        guard sqlite3_open_v2(target.path, &output, SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE, nil) == SQLITE_OK,
              let copy = sqlite3_backup_init(output, "main", input, "main") else { throw CocoaError(.fileWriteUnknown) }
        // The first step pins the reader's view. Limit contention on the live store.
        var result: Int32
        var waits = 0
        repeat {
            result = sqlite3_backup_step(copy, 256)
            if result == SQLITE_BUSY || result == SQLITE_LOCKED {
                guard waits < 15 else { break }
                waits += 1
                sqlite3_sleep(20)
            }
        } while result == SQLITE_OK || result == SQLITE_BUSY || result == SQLITE_LOCKED
        let finished = sqlite3_backup_finish(copy)
        if result == SQLITE_FULL || finished == SQLITE_FULL { throw CocoaError(.fileWriteOutOfSpace) }
        guard result == SQLITE_DONE, finished == SQLITE_OK,
              sqlite3_exec(output, "PRAGMA journal_mode=DELETE", nil, nil, nil) == SQLITE_OK
        else { throw CocoaError(.fileWriteUnknown) }
    }
}
