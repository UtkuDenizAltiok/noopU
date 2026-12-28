import Foundation

/// A daily key labels a local civil day. Keep it on that date west of Greenwich and across
/// clock changes. Refuse a skipped day instead of shifting the point to the following day.
enum ChartReadingDate {
    static func localNoon(_ day: String, calendar: Calendar) -> Date? {
        let fields = day.split(separator: "-").compactMap { Int($0) }
        guard fields.count == 3 else { return nil }
        let key = DateComponents(year: fields[0], month: fields[1], day: fields[2])
        var noon = key
        noon.hour = 12
        guard let date = calendar.date(from: noon), calendar.date(date, matchesComponents: key) else { return nil }
        return date
    }
}
