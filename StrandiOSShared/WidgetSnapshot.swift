import Foundation

/// A steady pulse can arrive without changing the app's median. Track each receipt and offer at
/// most one steady update per minute, with no background timer or observation of UI state.
struct WidgetPulseClock {
    private(set) var receivedAt: Date?
    private var lastOffer: Date?

    mutating func record(at now: Date) -> Bool {
        receivedAt = now
        if let lastOffer, (0..<Double(HrTrace.bucketSec)).contains(now.timeIntervalSince(lastOffer)) {
            return false
        }
        lastOffer = now
        return true
    }
}

/// Keep the raw score until both widget scales have been derived. A corrupt number must
/// never be converted directly to an Int, which traps on nonfinite or overflowing input.
enum WidgetScore {
    static func valid(_ value: Double?) -> Double? {
        guard let value, (0...100).contains(value) else { return nil }
        return value
    }

    static func whole(_ value: Double?) -> Int? {
        valid(value).map { Int($0.rounded()) }
    }

    static func positiveReading(_ value: Double?) -> Int? {
        guard let value, value > 0, let result = Int(exactly: value.rounded()), result > 0 else { return nil }
        return result
    }

    /// The 0–100 integer can differ by half a point and the 0–21 text by half a tenth.
    /// In hundredths of 21, the combined rounding allowance is 10.5 + 5.
    static func compatible(whole: Int, display: String?) -> Bool {
        guard (0...100).contains(whole), let display, let value = Double(display),
              (0...21).contains(value), let tenth = Int(exactly: value * 10) else { return false }
        return abs(whole * 21 - tenth * 10) <= 15
    }
}

/// Small, Codable glance snapshot shared between the iOS app and its widget/Live-Activity extension
/// via an App Group. The app writes it; the widget reads it. Keeping it tiny avoids any cross-process
/// database access — the widget never opens SQLite.
public struct WidgetSnapshot: Codable, Equatable {
    public var recovery: Int?    // Charge (0–100)
    public var bpm: Int?
    public var batteryPct: Int?
    public var bonded: Bool
    public var updated: Date
    // Richer glance fields (#446). All OPTIONAL with nil defaults so a snapshot written by an OLDER app
    // build (which never encoded these keys) still decodes — Codable fills a missing optional with nil.
    public var effort: Int?      // Effort / strain on NOOP's 0–100 axis (ring fill is always this / 100)
    public var rest: Int?        // Rest (sleep_performance) score, 0–100
    public var hrv: Int?         // HRV (ms), whole-number for the glance
    public var restingHr: Int?   // Resting heart rate (bpm)
    // #313 Effort scale for the glance. Pre-formatted at publish time because the widget extension
    // cannot read the app's plain UserDefaults `effort.scale` key (it lives outside the App Group).
    // When nil (older snapshot), the widget falls back to whole-number `effort` on the 0–100 axis.
    public var effortDisplay: String?
    /// True when `effortDisplay` is on WHOOP's 0–21 axis; false/nil means 0–100. Accessibility only.
    public var effortWhoop: Bool?
    /// The last `HrTrace.windowSec` of heart rate, one point per minute, for the trace widget (#1957).
    ///
    /// Folded in by `save()` rather than by the callers that build a snapshot, which is the twin of the
    /// Android store owning it: nothing that publishes had to learn the retention rule. Optional so a
    /// snapshot written by an older build still decodes.
    public var hrSeries: [HrPoint]?
    /// Today's hourly stress curve for the stress widget (#2040), earliest to latest.
    ///
    /// Unlike `hrSeries` this is NOT folded by `save()`. It arrives complete from the publish that
    /// scored the day, so a publish either carries a whole day or says nothing about stress at all, and
    /// the live fast path simply carries the loaded value forward untouched. Optional so a snapshot
    /// written by an older build still decodes.
    public var stressSeries: [StressPoint]?
    /// Local day number `stressSeries` was scored for, or nil when no curve has been published.
    ///
    /// Read back as the staleness check: a curve from any day but today is dropped rather than drawn,
    /// so the widget cannot show yesterday's afternoon under today's date while waiting for the first
    /// scorable hour after midnight.
    public var stressDay: Int?

    // Absent on older installations. A snapshot write can happen for reasons unrelated to any of these.
    public var scoreDay: String?
    public var heartSampleAt: Date?
    public var connected: Bool?
    /// A trace-only write does not renew the timeline already on screen.
    var timelineRequestedAt: Date?
    // Opaque per-selection identifier. Neither the serial nor the private
    // registry ID is encoded in the widget, logs or the watch payload.
    var origin: UUID?

    /// Persist the mapping only in the containing app. Switching back starts a
    /// new generation. A process restart with the same source keeps its trace.
    @MainActor
    static func selectionID(for source: String, defaults: UserDefaults = .standard) -> UUID {
        let key = "widget.activeSelection.v1"
        if let pair = defaults.stringArray(forKey: key), pair.count == 2, pair[0] == source,
           let id = UUID(uuidString: pair[1]) { return id }
        let id = UUID()
        defaults.set([source, id.uuidString], forKey: key)
        return id
    }

    /// A legacy snapshot can still render, but it cannot prove which strap owns
    /// its traces. Never carry those traces into the new strap's first reading.
    static func reusable(_ snapshot: Self?, origin: UUID?, at now: Date) -> Self? {
        guard let origin, let snapshot, snapshot.origin == origin,
              snapshot.updated <= now else { return nil }
        return snapshot
    }

    /// A foreground switch can precede the end of an old refresh. The registry,
    /// repository and published rows must agree before a new snapshot can be used.
    static func selectedSource(registry: String?, repository: String, rowsMatch: Bool) -> String? {
        guard rowsMatch, !repository.isEmpty, registry == nil || registry == repository else { return nil }
        return repository
    }

    public init(recovery: Int?, bpm: Int?, batteryPct: Int?, bonded: Bool, updated: Date,
                effort: Int? = nil, rest: Int? = nil, hrv: Int? = nil, restingHr: Int? = nil,
                effortDisplay: String? = nil, effortWhoop: Bool? = nil,
                hrSeries: [HrPoint]? = nil, stressSeries: [StressPoint]? = nil,
                stressDay: Int? = nil) {
        self.recovery = recovery
        self.bpm = bpm
        self.batteryPct = batteryPct
        self.bonded = bonded
        self.updated = updated
        self.effort = effort
        self.rest = rest
        self.hrv = hrv
        self.restingHr = restingHr
        self.effortDisplay = effortDisplay
        self.effortWhoop = effortWhoop
        self.hrSeries = hrSeries
        self.stressSeries = stressSeries
        self.stressDay = stressDay
    }

    /// The curve to DRAW: what was published, unless it belongs to a day that is over.
    ///
    /// Resolved on read rather than cleared on write, the same discipline `HrTrace.prune` applies to
    /// age: nothing runs at midnight to tidy the App Group, so the check has to happen where the value
    /// is used. Calendar is injectable so a test can cross a rollover without waiting for one.
    public func stressCurve(now: Date = Date(), calendar: Calendar = .current) -> [StressPoint] {
        guard updated <= now, let stressDay, let stressSeries,
              stressDay == Self.localDayNumber(now, calendar: calendar) else { return [] }
        // Check the actual hour starts too. Legacy snapshots west of UTC could
        // carry tomorrow's day number, and a time zone change can split a series.
        let lower = Int64(calendar.startOfDay(for: now).timeIntervalSince1970)
        let upper = Int64(now.timeIntervalSince1970)
        return stressSeries.filter { $0.ts >= lower && $0.ts <= upper }
    }

    /// The app and the extension use the same day counter.
    public static func localDayNumber(_ date: Date, calendar: Calendar = .current) -> Int {
        StressTrace.epochDay(at: date, calendar: calendar)
    }

    /// Schedule the disappearance of a scored curve even if the app sleeps
    /// through midnight. The normal 30-minute fallback reload is unchanged.
    func stressTimelineDates(from now: Date, calendar: Calendar = .current) -> [Date] {
        guard !stressCurve(now: now, calendar: calendar).isEmpty,
              let end = calendar.dateInterval(of: .day, for: now)?.end, end > now else { return [now] }
        return [now, end]
    }

    /// App Group suite the app and widget both use. Injected from the `APP_GROUP_ID` build setting
    /// (see project.yml) via the `AppGroupIdentifier` Info.plist key, so the value lives in exactly
    /// one place rather than being duplicated here. Must match the `com.apple.security.application-groups`
    /// entitlement on both targets (which also reads `$(APP_GROUP_ID)`). If the entitlement is missing on
    /// either side, `UserDefaults(suiteName:)` returns nil and every consumer (PendingIntents,
    /// WidgetSnapshot.publish, Live Activity) silently no-ops — see `assertGroupProvisioned` for the
    /// debug-time canary. The fallback is the canonical upstream group and only applies if the Info.plist
    /// key is somehow absent (each process reads its OWN bundle, so the app and the widget extension
    /// each carry the key in their generated Info.plist).
    public static let suiteName: String = {
        resolveSuiteName(infoDictionary: Bundle.main.infoDictionary ?? [:])
    }()
    public static let storageKey = "noop.widget.snapshot"

    /// Resolve the App Group the current signature actually grants.
    ///
    /// AltStore / SideStore must make every App Group unique to the user's signing team. During
    /// re-signing they append the team identifier to the group requested by the downloaded app and
    /// publish the resulting, provisioned identifiers in `ALTAppGroups` in each bundle's Info.plist.
    /// Reading only the build-time `AppGroupIdentifier` therefore points at an unprovisioned container
    /// in a sideloaded build, even though the host app and widget extension were both signed correctly.
    ///
    /// Normal Xcode builds don't carry `ALTAppGroups`, so they keep using `AppGroupIdentifier`.
    static func resolveSuiteName(infoDictionary: [String: Any]) -> String {
        let configured = (infoDictionary["AppGroupIdentifier"] as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let altGroups = (infoDictionary["ALTAppGroups"] as? [String])?
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { $0.hasPrefix("group.") && !$0.isEmpty } ?? []

        if let configured, !configured.isEmpty,
           let provisioned = altGroups.first(where: {
               $0 == configured || $0.hasPrefix(configured + ".")
           }) {
            return provisioned
        }
        if altGroups.count == 1, let provisioned = altGroups.first {
            return provisioned
        }
        if let configured, !configured.isEmpty {
            return configured
        }
        return "group.com.noopapp.noop"
    }

    /// Debug-only canary: trips on the first run after a misprovisioning so the silent no-op gets
    /// caught immediately rather than masquerading as "widget shows nothing yet." Release builds do
    /// nothing — App Store apps can't crash on a missing entitlement.
    public static func assertGroupProvisioned() {
        assert(UserDefaults(suiteName: suiteName) != nil,
               "App Group '\(suiteName)' not provisioned on this target — check the entitlement.")
    }

    public static var placeholder: WidgetSnapshot {
        // Gallery / pre-publish stand-in: realistic Charge · Effort · Rest on the 0–100 axis so the
        // three-ring Home Screen layouts (and the large grid) preview with filled arcs, not dashes.
        WidgetSnapshot(recovery: 72, bpm: 58, batteryPct: 84, bonded: true, updated: Date(),
                       effort: 38, rest: 81, hrv: 64, restingHr: 52,
                       effortDisplay: "38", effortWhoop: false)
    }

    /// Honest runtime state when the app has not published a readable snapshot yet. Unlike
    /// `placeholder`, this is user-visible and must never imply that sample data is real.
    static var unavailable: WidgetSnapshot {
        WidgetSnapshot(recovery: nil, bpm: nil, batteryPct: nil, bonded: false, updated: .distantPast)
    }

    /// Read the last-published snapshot from the shared suite, if any.
    public static func load() -> WidgetSnapshot? {
        guard let defaults = UserDefaults(suiteName: suiteName),
              let data = defaults.data(forKey: storageKey),
              let snap = try? JSONDecoder().decode(WidgetSnapshot.self, from: data) else { return nil }
        return snap
    }

    /// Persist this snapshot into the shared suite, folding the live bpm into the trace on the way.
    ///
    /// The fold happens HERE, not in the callers that build a snapshot, so nothing that publishes has to
    /// know the retention rule — the twin of the Android store owning it. A snapshot with no bpm leaves
    /// the stored trace alone rather than truncating it, so a quiet strap does not erase the history the
    /// widget is drawing.
    public func save() {
        save(previousSeries: Self.reusable(Self.load(), origin: origin, at: updated)?.hrSeries ?? [])
    }

    /// As `save()`, for a caller that already holds the stored snapshot.
    ///
    /// The publish path loads `previous` to decide whether anything changed, and `save()` was then
    /// decoding the same App Group blob a second time just to reach the trace. Handing the series in
    /// costs the caller nothing and removes a full JSON decode from every publish.
    public func save(previousSeries: [HrPoint]) {
        guard let defaults = UserDefaults(suiteName: WidgetSnapshot.suiteName) else { return }
        let toStore = recordingTrace(previousSeries)
        guard let data = try? JSONEncoder().encode(toStore) else { return }
        defaults.set(data, forKey: WidgetSnapshot.storageKey)
    }

    /// Saving a score or battery change must never manufacture a heart reading at the time of the save.
    func recordingTrace(_ previous: [HrPoint]) -> Self {
        var result = self
        let nowSec = Int64(updated.timeIntervalSince1970)
        if let bpm, let measured = heartSampleAt, measured <= updated,
           measured.timeIntervalSince1970 > 0, updated.timeIntervalSince(measured) <= Double(HrTrace.windowSec) {
            result.hrSeries = HrTrace.append(previous, ts: Int64(measured.timeIntervalSince1970),
                                             bpm: bpm, nowSec: nowSec)
        } else {
            result.hrSeries = HrTrace.prune(previous, nowSec: nowSec)
        }
        return result
    }

    /// The graph is bucketed by minute and pruned after three hours. Neither event changes the
    /// receipt time of the actual pulse, including when the very last point drops out of the graph.
    func heartReading(at date: Date) -> (bpm: Int?, stale: Bool) {
        guard let measured = heartSampleAt, measured <= updated, updated <= date,
              measured.timeIntervalSince1970 > 0 else { return (nil, false) }
        return HrDisplay.resolve(bpm: bpm, measuredAt: measured, now: date)
    }

    func hasNewHeartPoint(after previous: Self?) -> Bool {
        guard let measured = heartSampleAt, measured <= updated, measured.timeIntervalSince1970 > 0,
              updated.timeIntervalSince(measured) <= Double(HrTrace.windowSec) else { return false }
        return Self.traceNeedsPoint(previous: previous, bpm: bpm, now: measured)
    }

    /// Match Repository.logicalDay exactly, even on a daylight-saving transition. A new banked
    /// night can select the civil day before the four-hour boundary. Only the publisher knows that
    /// exception, so a stored score must belong to one of these two keys.
    private static func key(_ date: Date, calendar: Calendar) -> String {
        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = calendar.timeZone
        let c = gregorian.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    private func scoreExpiry(at date: Date, calendar: Calendar) -> Date? {
        guard let scoreDay, updated <= date else { return nil }
        let anchor = scoreDay == Self.key(date, calendar: calendar) ? date : DisplayDayClock.date(date, calendar: calendar)
        guard scoreDay == Self.key(anchor, calendar: calendar),
              let tomorrow = calendar.dateInterval(of: .day, for: anchor)?.end else { return nil }
        return DisplayDayClock.boundary(on: tomorrow, calendar: calendar)
    }

    /// Compact faces have no room to explain a carry. Leave old fields empty. The dated history
    /// remains available in the app. A paired strap alone cannot establish that it is connected.
    func forDisplay(at date: Date, calendar: Calendar = .current) -> Self {
        var result = self
        if scoreExpiry(at: date, calendar: calendar) == nil {
            result.recovery = nil
            result.effort = nil
            result.effortDisplay = nil
            result.rest = nil
            result.hrv = nil
            result.restingHr = nil
        } else {
            if let recovery, !(0...100).contains(recovery) { result.recovery = nil }
            if let rest, !(0...100).contains(rest) { result.rest = nil }
            if let hrv, hrv <= 0 { result.hrv = nil }
            if let restingHr, restingHr <= 0 { result.restingHr = nil }
            if let effort, (0...100).contains(effort),
               effortWhoop != true || WidgetScore.compatible(whole: effort, display: effortDisplay) {
                if effortWhoop != true { result.effortDisplay = String(effort) }
            } else {
                result.effort = nil
                result.effortDisplay = nil
            }
        }
        let reading = heartReading(at: date)
        result.bpm = reading.stale ? nil : reading.bpm
        if updated > date || date.timeIntervalSince(updated) > HrDisplay.staleCap {
            result.connected = nil
        }
        return result
    }

    private static let timelineSpacing: TimeInterval = 5 * 60

    /// WidgetKit can use a future entry even if the app stays closed. Space entries at least five
    /// minutes apart and keep the existing refresh budget. The system controls actual display times.
    func timelineDates(from now: Date, calendar: Calendar = .current) -> [Date] {
        var dates: [Date] = []
        if let measured = heartSampleAt, heartReading(at: now).bpm != nil {
            dates.append(measured.addingTimeInterval(HrDisplay.liveWindow + 1))
            dates.append(measured.addingTimeInterval(HrDisplay.staleCap + 1))
        }
        if let last = hrSeries?.last, last.ts <= Int64(now.timeIntervalSince1970) {
            dates.append(Date(timeIntervalSince1970: Double(last.ts) + Double(HrTrace.windowSec) + 1))
        }
        if connected != nil, updated <= now { dates.append(updated.addingTimeInterval(HrDisplay.staleCap + 1)) }
        if let dayEnd = scoreExpiry(at: now, calendar: calendar) { dates.append(dayEnd) }
        var entries = [now]
        for date in dates.sorted() where date > now {
            let last = entries[entries.count - 1]
            if date.timeIntervalSince(last) >= Self.timelineSpacing {
                entries.append(date)
            } else if entries.count == 1 {
                entries.append(now.addingTimeInterval(Self.timelineSpacing))
            } else {
                entries[entries.count - 1] = max(last, date)
            }
        }
        return entries
    }

    /// Does the TRACE need a point, even though nothing the header renders has changed?
    ///
    /// `renderedContentChanged` compares bpm, not history, so a steady heart — the ordinary case at rest
    /// — produced no publish and therefore no new trace point. The trace would stop advancing while the
    /// strap streamed happily, and pruning would eventually empty it. Android does not have this problem
    /// because its PushGate re-admits an unchanged key once a minute; this is that rule.
    ///
    /// Keyed on the BUCKET rather than elapsed seconds, so it asks for a write exactly when
    /// `HrTrace.append` would actually record one, and never more often.
    static func traceNeedsPoint(previous: WidgetSnapshot?, bpm: Int?, now: Date) -> Bool {
        guard let bpm, bpm > 0 else { return false }
        guard let last = previous?.hrSeries?.last else { return true }
        return Int64(now.timeIntervalSince1970) / HrTrace.bucketSec > last.ts / HrTrace.bucketSec
    }

    /// Whether publishing `next` would change anything the widget actually renders. `updated` is
    /// deliberately excluded: no widget family displays it, and treating a fresh timestamp as content
    /// would defeat deduplication because every otherwise-identical build creates a new date.
    ///
    /// Shared by the full score publish and the live-only fast path so a redundant foreground, repository,
    /// battery, or connection signal does not rewrite App-Group defaults and ask WidgetKit to rebuild an
    /// identical timeline. nil means the app has never published, so the first snapshot always writes.
    static func renderedContentChanged(from previous: WidgetSnapshot?, to next: WidgetSnapshot) -> Bool {
        guard let previous else { return true }
        // The value can match across days, or after the last visible pulse expired.
        let was = previous.heartReading(at: next.updated)
        let current = next.heartReading(at: next.updated)
        let pulseReturned = (was.bpm == nil || was.stale) && current.bpm != nil && !current.stale
        // The minute-by-minute graph can advance on disk without affecting the entries the system
        // has already scheduled. Renew those entries only for a genuinely newer, still-live pulse.
        let renewSteadyPulse = current.bpm != nil && !current.stale
            && (next.heartSampleAt ?? .distantPast) > (previous.heartSampleAt ?? .distantPast)
            && next.updated.timeIntervalSince(previous.timelineRequestedAt ?? previous.updated) >= timelineSpacing
        let connectionReturned = next.connected != nil
            && next.updated.timeIntervalSince(previous.updated) > HrDisplay.staleCap
        return previous.origin != next.origin || previous.updated > next.updated
            || pulseReturned || renewSteadyPulse || connectionReturned
            || previous.scoreDay != next.scoreDay
            || previous.connected != next.connected
            || previous.recovery != next.recovery
            || previous.bpm != next.bpm
            || previous.batteryPct != next.batteryPct
            || previous.bonded != next.bonded
            || previous.effort != next.effort
            || previous.rest != next.rest
            || previous.hrv != next.hrv
            || previous.restingHr != next.restingHr
            || previous.effortDisplay != next.effortDisplay
            || previous.effortWhoop != next.effortWhoop
            // The curve joins the comparison (#2040): a publish that scored a fresh hour and changed
            // nothing else would otherwise be deduped away, and the widget would sit an hour behind
            // until some unrelated field moved. The DAY joins it too, so the first publish after
            // midnight still reaches WidgetKit even when the new day has no scored hour yet.
            || previous.stressSeries != next.stressSeries
            || previous.stressDay != next.stressDay
    }

    /// The local and logical days roll separately. Either boundary requires a fresh row selection.
    static func liveUpdateRequiresFullBuild(previous: WidgetSnapshot?, now: Date,
                                            calendar: Calendar = .current) -> Bool {
        guard let previous else { return true }
        return previous.updated > now
            || !calendar.isDate(previous.updated, inSameDayAs: now)
            || !calendar.isDate(DisplayDayClock.date(previous.updated, calendar: calendar),
                                inSameDayAs: DisplayDayClock.date(now, calendar: calendar))
    }
}
