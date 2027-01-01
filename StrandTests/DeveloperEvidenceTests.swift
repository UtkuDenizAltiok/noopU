import Foundation
import SQLite3
import WhoopStore
import XCTest
import ZIPFoundation
@testable import Strand

final class DeveloperEvidenceTests: XCTestCase {
    private var dir: URL!

    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        if let dir { try FileManager.default.removeItem(at: dir) }
    }

    private func extract(_ name: String, in zip: URL) throws -> Data {
        let archive = try Archive(url: zip, accessMode: .read)
        let entry = try XCTUnwrap(archive[name])
        var data = Data()
        let crc = try archive.extract(entry) { data.append($0) }
        XCTAssertEqual(entry.checksum, crc)
        return data
    }

    @MainActor
    func testDisconnectedCaptureDoesNotClaimLiveData() throws {
        let live = LiveState()
        for connected in [false, true] {
            live.connected = connected
            let entries = TestBundleAssembler.assemble(profile: .master, live: live)
            let raw = try XCTUnwrap(entries.first { $0.name == "meta.json" })
            let meta = try XCTUnwrap(JSONSerialization.jsonObject(with: raw.data) as? [String: Any])
            let sources = try XCTUnwrap(meta["source"] as? [String])
            XCTAssertEqual(sources.contains("Live Bluetooth"), connected)
        }
    }

    func testSourceContextAndRevisionAreExplicit() {
        XCTAssertEqual(TestBundleAssembler.captureSource(connected: true, simulator: true, demo: true), ["Demo session"])
        XCTAssertEqual(TestBundleAssembler.captureSource(connected: false, simulator: true, demo: false), ["Simulator"])
        let sha = String(repeating: "ab012", count: 8)
        XCTAssertEqual(DeveloperReviewMap.revision(sha), sha)
        for invalid in [nil, "", "0123", sha + "c", String(repeating: "z", count: 40)] {
            XCTAssertNil(DeveloperReviewMap.revision(invalid))
        }
    }

    private func createBackup(inspect: ((URL, Bool) throws -> Void)? = nil) throws -> URL {
        let db = dir.appendingPathComponent("source.sqlite")
        let output = dir.appendingPathComponent(DeveloperArchive.backupName)
        var handle: OpaquePointer?
        XCTAssertEqual(sqlite3_open(db.path, &handle), SQLITE_OK)
        defer { sqlite3_close(handle) }
        let sql = """
        PRAGMA journal_mode=WAL;
        PRAGMA wal_autocheckpoint=0;
        CREATE TABLE device(id TEXT PRIMARY KEY);
        CREATE TABLE grdb_migrations(identifier TEXT PRIMARY KEY);
        INSERT INTO device VALUES ('first');
        PRAGMA wal_checkpoint(TRUNCATE);
        INSERT INTO device VALUES ('committed');
        BEGIN;
        INSERT INTO device VALUES ('uncommitted');
        """
        XCTAssertEqual(sqlite3_exec(handle, sql, nil, nil, nil), SQLITE_OK)
        try DataBackup.writeVerifiedBackupZip(dbURL: db, to: output, settingsJSON: nil, inspectSnapshot: inspect)
        return output
    }

    func testSnapshotIncludesNewCommittedPagesAndNoOpenTransaction() throws {
        let backup = try createBackup()
        let database = dir.appendingPathComponent("restored.sqlite")
        try extract("noop-backup.sqlite", in: backup).write(to: database)
        var db: OpaquePointer?
        XCTAssertEqual(sqlite3_open_v2(database.path, &db, SQLITE_OPEN_READONLY, nil), SQLITE_OK)
        defer { sqlite3_close(db) }
        var query: OpaquePointer?
        XCTAssertEqual(sqlite3_prepare_v2(db, "SELECT id FROM device ORDER BY id", -1, &query, nil), SQLITE_OK)
        defer { sqlite3_finalize(query) }
        var rows = [String]()
        while sqlite3_step(query) == SQLITE_ROW { rows.append(String(cString: sqlite3_column_text(query, 0))) }
        XCTAssertEqual(rows, ["committed", "first"])
    }

    func testFailedSavePreservesExistingDestinationAndSuccessReplacesIt() throws {
        let file = dir.appendingPathComponent("previous.noopbak")
        try Data("known".utf8).write(to: file)
        XCTAssertThrowsError(try FileExport.install(at: file) { tmp in
            try Data("partial".utf8).write(to: tmp)
            throw CocoaError(.fileWriteOutOfSpace)
        })
        XCTAssertEqual(try Data(contentsOf: file), Data("known".utf8))
        XCTAssertThrowsError(try DataBackup.writeVerifiedBackupZip(dbURL: file, to: file, settingsJSON: nil))
        XCTAssertThrowsError(try DataBackup.writeVerifiedBackupZip(
            dbURL: dir.appendingPathComponent("missing"), to: file, settingsJSON: nil))
        XCTAssertEqual(try Data(contentsOf: file), Data("known".utf8))
        try FileExport.install(at: file) { try Data("next".utf8).write(to: $0) }
        XCTAssertEqual(try Data(contentsOf: file), Data("next".utf8))
    }

    func testReportRejectsMissingInvalidAndAmbiguousFilesAndIndexesEveryMember() throws {
        var map = Data()
        let backup = try createBackup { url, settings in
            map = try DeveloperReviewMap.snapshot(url, hasSettings: settings)
        }
        let inventory = try XCTUnwrap(JSONSerialization.jsonObject(with: map) as? [String: Any])
        let tables = try XCTUnwrap(inventory["tables"] as? [String: [String: Any]])
        XCTAssertEqual(tables["device"]?["rows"] as? Int, 2)
        XCTAssertEqual(tables["device"]?["columns"] as? [String], ["id"])
        XCTAssertEqual(inventory["settingsIncluded"] as? Bool, false)
        XCTAssertFalse(String(decoding: map, as: UTF8.self).contains("committed"))
        let zip = dir.appendingPathComponent("private.zip")
        typealias Entry = FileExport.BundleEntry
        let schema = Data(#"{"schema":1}"#.utf8)
        let filesWithSchema = ["README.md", "report.txt", "meta.json", "device.json", "lab.json"]
        let entries = [Entry(name: DeveloperReviewMap.filename, data: map)]
            + filesWithSchema.map { Entry(name: $0, data: schema) }

        func assertRejected(_ files: [Entry], file: StaticString = #filePath, line: UInt = #line) {
            XCTAssertThrowsError(try DeveloperArchive.write(backup: backup, entries: files, to: zip),
                                 file: file, line: line)
            XCTAssertFalse(FileManager.default.fileExists(atPath: zip.path), file: file, line: line)
        }

        let withoutMap = entries.filter { $0.name != DeveloperReviewMap.filename }
        let withoutLab = entries.filter { $0.name != "lab.json" }
        let withoutDevice = entries.filter { $0.name != "device.json" }
        let emptyObject = Data("{}".utf8)
        assertRejected(withoutMap)
        assertRejected(withoutLab)
        assertRejected(withoutDevice)
        assertRejected(entries + [entries[0]])
        assertRejected(withoutMap + [Entry(name: DeveloperReviewMap.filename, data: schema)])
        assertRejected(entries + [Entry(name: "../escape", data: Data())])
        assertRejected(withoutDevice + [Entry(name: "device.json", data: emptyObject)])
        assertRejected(withoutLab + [Entry(name: "lab.json", data: emptyObject)])

        try DeveloperArchive.write(backup: backup, entries: entries, to: zip)
        let index = try XCTUnwrap(JSONSerialization.jsonObject(with:
            extract(DeveloperArchive.indexName, in: zip)) as? [String: Any])
        let files = try XCTUnwrap(index["files"] as? [String: [String: Any]])
        XCTAssertEqual(Set(files.keys), Set(entries.map(\.name) + [DeveloperArchive.backupName]))
        for (name, info) in files {
            let temp = dir.appendingPathComponent("member")
            let content = try extract(name, in: zip)
            try content.write(to: temp)
            XCTAssertEqual(info["sha256"] as? String, try DeveloperArchive.digest(temp))
            XCTAssertEqual(info["bytes"] as? Int, content.count)
        }
    }

    func testMissingAndNonFiniteValuesRemainSeparateFromZero() throws {
        let raw: [String: Any] = ["zero": 0.0, "bad": [Double.nan, .infinity], "day": "2026-02-01"]
        let report = try XCTUnwrap(JSONSerialization.jsonObject(with: DeveloperEvidence.encoded(raw)) as? [String: Any])
        XCTAssertEqual(report["zero"] as? Int, 0)
        XCTAssertEqual((report["bad"] as? [NSNull])?.count, 2)
        XCTAssertEqual(report["nonFiniteValuesOmitted"] as? Int, 2)
        XCTAssertThrowsError(try DeveloperEvidence.encoded(["unexpected": Date()]))
    }

    func testDisplayedDaysRetainActualZerosButExcludeFutureAndInvalidDays() {
        let input = ["2026-03-01", "2026-03-02", "2026-03-03", "2026-02-30"].enumerated().map { i, day in
            DailyMetric(day: day, totalSleepMin: nil, efficiency: nil, deepMin: nil, remMin: nil,
                        lightMin: nil, disturbances: nil, restingHr: nil, avgHrv: nil, recovery: 0,
                        strain: nil, exerciseCount: nil, skinTempDevC: i == 0 ? 34 : 0.5)
        }
        let days = DeveloperEvidence.displayedDays(input, rest: ["2026-03-01": 0], through: "2026-03-02")
        XCTAssertEqual(days.map { $0["day"] as? String }, ["2026-03-01", "2026-03-02"])
        XCTAssertEqual(days.first?["charge"] as? Double, 0)
        XCTAssertEqual(days.first?["rest"] as? Double, 0)
        XCTAssertNil(days.last?["rest"])
        XCTAssertEqual(days.first?["skinTemperatureC"] as? Double, 34)
        XCTAssertNil(days.first?["temperatureChangeC"])
        XCTAssertEqual(days.last?["temperatureChangeC"] as? Double, 0.5)
    }

    func testStressCalendarKeysRoundTripOnBothSidesOfTheDateLine() throws {
        for name in ["Pacific/Kiritimati", "Australia/Lord_Howe", "Pacific/Honolulu", "America/New_York"] {
            var cal = Calendar(identifier: .gregorian)
            cal.timeZone = try XCTUnwrap(TimeZone(identifier: name))
            let fmt = DeveloperEvidence.dayFormatter(zone: cal.timeZone)
            for day in ["2026-01-01", "2026-03-08", "2026-11-01"] {
                let noon = try XCTUnwrap(ChartReadingDate.localNoon(day, calendar: cal))
                XCTAssertEqual(fmt.string(from: noon), day, name)
            }
        }
    }

    func testInterruptedRefreshAndDayChangeKeepAnswersButNeverAttachOtherScores() throws {
        let day = "2026-12-01"
        let issues = CheckIn.captureIssues(day: day, atOpen: day, atSave: "2026-12-02", manual: false,
            morning: false, syncing: true, computing: true, hasRow: false)
        let snapshot = CheckIn.Snapshot(capturedAt: 1_800_000_000, manual: false, updating: true,
            charge: 74, rest: 64, stress: 0, shownStart: nil, shownEnd: nil, timing: nil,
            bedEstimate: nil, upEstimate: nil, build: 451, captureIssues: issues, utcOffsetMinutes: 60)
            .checked(shown: .init(device: "first", revision: 1), saved: .init(device: "second", revision: 2))
        XCTAssertEqual(snapshot.captureIssues, ["dayChanged", "outsideMorning", "syncPending",
            "computing", "noDay", "sourceChanged", "revisionChanged"])
        XCTAssertNil(snapshot.rest)
        XCTAssertNil(snapshot.charge)
        XCTAssertNil(snapshot.stress)
        let rows = CheckIn.entries(day: day, answers: [.rested: 2, .slept: 3, .relaxed: 4], snapshot: snapshot)
        XCTAssertEqual(rows.compactMap(\.numericValue), [2, 3, 4])
        XCTAssertEqual(CheckIn.Snapshot.read(rows.first?.notes), snapshot)
        let r = CheckInReview(entries: rows, through: day, build: 451).report
        XCTAssertEqual(r.updating, 1)
        XCTAssertEqual(r.pairedMornings, 0)
        XCTAssertFalse(try XCTUnwrap(r.json).contains("sourceChanged"))
    }
}
