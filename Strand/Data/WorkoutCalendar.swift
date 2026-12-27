import Foundation

/// Bounds for one rendering of Workouts. Both modes, the week summary and the recovery trend
/// count local calendar dates. Kotlin twin `WorkoutCalendar`.
struct WorkoutCalendar {
    private let calendar: Calendar
    private let today: Date
    private let end: Int

    init(now: Date = Date(), calendar: Calendar = .current) {
        self.calendar = calendar
        today = calendar.startOfDay(for: now)
        end = Int((calendar.dateInterval(of: .day, for: now)?.end ?? today).timeIntervalSince1970)
    }

    /// Include the first instant of the first day. Exclude the first instant of tomorrow.
    /// A day that starts at 01:00 must not move the boundary on a different day.
    func window(days: Int) -> Range<Int>? {
        guard days > 0, let date = calendar.date(byAdding: .day, value: -(days - 1), to: today) else { return nil }
        let start = Int(calendar.startOfDay(for: date).timeIntervalSince1970)
        return start < end ? start..<end : nil
    }

    /// Select the tightest offered period containing a session, or two on first open.
    /// An empty period widens to a longer period and eventually to the entire log.
    func select<Row>(_ rows: [Row], choices: [Int], needsTwo: Bool = false,
                     start: (Row) -> Int) -> (days: Int?, rows: [Row]) {
        guard !choices.isEmpty else { return (nil, rows) }
        var latest: Int?
        var previous: Int?
        for row in rows {
            let time = start(row)
            guard time < end else { continue }
            if latest.map({ time >= $0 }) ?? true {
                previous = latest
                latest = time
            } else if previous.map({ time > $0 }) ?? true {
                previous = time
            }
        }
        guard let anchor = needsTwo ? previous : latest else { return (nil, rows) }
        for days in choices {
            guard let bounds = window(days: days), bounds.contains(anchor) else { continue }
            return (days, rows.filter { bounds.contains(start($0)) })
        }
        return (nil, rows)
    }
}
