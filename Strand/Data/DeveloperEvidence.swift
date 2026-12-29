import Foundation
import CryptoKit
import WhoopStore
import StrandAnalytics
import ZIPFoundation

/// Private, on-demand evidence for the full developer file. This type never feeds
/// the small check-in summary, a health score, a radio command or a network request.
enum DeveloperEvidence {
    struct Capture {
        let device: String
        let revision: Int
        let logicalDay: String
        let facts: [String: Any]

        @MainActor
        init(model: AppModel, live: LiveState, now: Date) {
            device = model.repo.deviceId
            revision = model.repo.refreshSeq
            logicalDay = Repository.logicalDayKey(now)
            var data: [String: Any] = [
                "unix": Int(now.timeIntervalSince1970),
                "logicalDay": logicalDay,
                "readingDay": BodyVitalSigns.readingDayKey(now, days: model.repo.days),
                "utcOffsetMinutes": TimeZone.current.secondsFromGMT(for: now) / 60,
                "connected": live.connected, "bonded": live.bonded, "activeWhoop": live.activeIsWhoop,
                "historyReady": live.historyReady, "historyPendingSync": live.historyPendingSync,
                "backfilling": live.backfilling, "syncErrorPresent": live.lastSyncError != nil,
                "computing": model.intelligence.computing,
                "refreshing": model.intelligence.historyRefresh.updating,
                "syncChunks": live.syncChunksThisSession, "decodedChunks": live.decodedChunksThisSession,
                "rejectedFrames": live.rejectedFramesThisSession, "unarchivedRejections": live.rejectedFramesUnarchived,
                "deepPackets": live.deepPacketsThisSession, "consoleChunks": live.consoleChunksThisSession,
                "recentHeartSamples": live.recentHrSamples.count,
                "recentMotionSamples": live.recentGravitySamples.count,
                "recentBeatIntervals": live.rrRecent.count
            ]
            if live.activeIsWhoop {
                data["strapBatteryPercent"] = live.batteryPct
                data["strapBatteryMv"] = live.batteryMv
                data["lastHistoryCompletion"] = live.lastSyncedAt
                data["strapOldestUnix"] = live.strapRange?.oldestUnix
                data["strapNewestUnix"] = live.strapRange?.newestUnix
                data["firmwareLayout"] = live.strapRange?.firmwareLayout
                data["strictWhoop5"] = live.rrTransport?.strictWhoop5
                data["firstRecordedBeat"] = live.rrTransport?.firstRecordedUnix
                data["firstScorableBeat"] = live.rrTransport?.firstScorableUnix
            }
            // The active identifier and raw error text stay out of the diagnostic JSON.
            facts = data
        }

        func compared(with end: Self) -> [String: Any] {
            ["start": facts, "end": end.facts, "revisionChanged": revision != end.revision,
             "sourceChanged": device != end.device, "dayChanged": logicalDay != end.logicalDay]
        }
    }

    /// Compare the day the app presented with the raw, per-source rows in the backup.
    /// Omit absent keys. A real zero remains numeric. Exclude days beyond the displayed day.
    static func displayedDays(_ rows: [DailyMetric], rest: [String: Double], through day: String) -> [[String: Any]] {
        rows.compactMap { row in
            guard Baselines.isReadingDay(row.day, through: day) else { return nil }
            var values: [String: Any] = ["day": row.day]
            values["charge"] = row.recovery
            values["rest"] = rest[row.day]
            values["effort"] = row.strain
            values["hrvMs"] = row.avgHrv
            values["sdnnIndexMs"] = row.avgSdnn
            values["restingBpm"] = row.restingHr
            values["sleepMinutes"] = row.totalSleepMin
            values["deepMinutes"] = row.deepMin
            values["lightMinutes"] = row.lightMin
            values["remMinutes"] = row.remMin
            values["efficiency"] = row.efficiency
            values["disturbances"] = row.disturbances
            values["heartOnlySleep"] = row.sleepHrOnly
            values["steps"] = row.steps
            values["activeKcalEstimate"] = row.activeKcalEst
            values["exerciseCount"] = row.exerciseCount
            values["respirationBpm"] = row.respRateBpm
            values["skinTemperatureC"] = row.skinTempC
            if let v = row.skinTempDevC {
                if VitalBands.isAbsoluteSkinTemp(v) {
                    if row.skinTempC == nil { values["skinTemperatureC"] = v }
                } else {
                    values["temperatureChangeC"] = v
                }
            }
            values["storedOxygenPercent"] = row.spo2Pct
            return values
        }
    }

    /// A chart point is stored at local noon. Formatting it in UTC can change its date.
    static func dayFormatter(zone: TimeZone = .current) -> DateFormatter {
        let format = DateFormatter()
        format.locale = Locale(identifier: "en_US_POSIX")
        format.calendar = Calendar(identifier: .gregorian)
        format.timeZone = zone
        format.dateFormat = "yyyy-MM-dd"
        return format
    }

    /// One non-finite value must not silently collapse the entire file to {}.
    static func encoded(_ root: [String: Any]) throws -> Data {
        var count = 0
        func safe(_ value: Any) -> Any {
            if let number = value as? NSNumber, !number.doubleValue.isFinite {
                count += 1
                return NSNull()
            }
            if let dict = value as? [String: Any] { return dict.mapValues(safe) }
            if let array = value as? [Any] { return array.map(safe) }
            return value
        }
        var output = root.mapValues(safe)
        output["nonFiniteValuesOmitted"] = count
        // Invalid Foundation objects raise an Objective-C exception at serialization.
        guard JSONSerialization.isValidJSONObject(output) else { throw CocoaError(.propertyListWriteInvalid) }
        return try JSONSerialization.data(withJSONObject: output, options: [.prettyPrinted, .sortedKeys])
    }
}

/// The ZIP inventory lets the private reader check the exact bytes that were staged,
/// including the nested backup. It is a corruption check and carries no signing key.
enum DeveloperArchive {
    static let indexName = "export-index.json"
    static let backupName = "noop-backup.noopbak"

    static func digest(_ url: URL) throws -> String {
        let input = try FileHandle(forReadingFrom: url)
        defer { try? input.close() }
        var hasher = SHA256()
        while let data = try input.read(upToCount: 1_048_576), !data.isEmpty { hasher.update(data: data) }
        return hex(hasher.finalize())
    }

    static func hex(_ digest: SHA256.Digest) -> String {
        digest.map { String(format: "%02x", $0) }.joined()
    }

    /// The backup has already passed the SQLite and container checks.
    static func write(backup: URL, entries: [FileExport.BundleEntry], to output: URL) throws {
        let names = entries.map(\.name)
        let mandatory: Set<String> = ["README.md", "lab.json", "meta.json", "report.txt",
                                      DeveloperRuntime.filename, DeveloperReviewMap.filename]
        let all = names + [indexName, backupName]
        guard mandatory.isSubset(of: Set(names)), Set(all.map { $0.lowercased() }).count == all.count,
              all.allSatisfy({ !$0.isEmpty && $0 != "." && $0 != ".." && !$0.contains("/") && !$0.contains("\\") }),
              DataBackup.writtenBackupIsIntact(at: backup) else { throw CocoaError(.fileWriteUnknown) }
        for entry in entries where ["lab.json", "meta.json", DeveloperRuntime.filename, DeveloperReviewMap.filename].contains(entry.name) {
            guard let json = try JSONSerialization.jsonObject(with: entry.data) as? [String: Any],
                  json["schema"] as? Int == 1 else { throw CocoaError(.fileWriteUnknown) }
            if entry.name == DeveloperReviewMap.filename {
                guard json["format"] as? String == "noopU.review-map",
                      let tables = json["tables"] as? [String: Any], !tables.isEmpty
                else { throw CocoaError(.fileWriteUnknown) }
            }
        }
        let size = try backup.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
        var files = [backupName: ["bytes": size, "sha256": try digest(backup)] as [String: Any]]
        for entry in entries {
            files[entry.name] = ["bytes": entry.data.count, "sha256": hex(SHA256.hash(data: entry.data))]
        }
        let index = try JSONSerialization.data(withJSONObject: [
            "format": "noopU.developer-export", "schema": 1, "files": files
        ], options: [.prettyPrinted, .sortedKeys])
        let listed = entries + [FileExport.BundleEntry(name: indexName, data: index)]
        do {
            let archive = try Archive(url: output, accessMode: .create)
            try archive.addEntry(with: backupName, fileURL: backup, compressionMethod: .none)
            for entry in listed {
                try archive.addEntry(with: entry.name, type: .file, uncompressedSize: Int64(entry.data.count),
                                     compressionMethod: .deflate) { position, count in
                    let start = Int(position)
                    return entry.data.subdata(in: start..<min(start + count, entry.data.count))
                }
            }
        }
        let read = try Archive(url: output, accessMode: .read)
        guard read[backupName]?.uncompressedSize == UInt64(size), read.map(\.path).count == all.count,
              listed.allSatisfy({ read[$0.name]?.uncompressedSize == UInt64($0.data.count) })
        else { throw CocoaError(.fileWriteUnknown) }
    }
}
