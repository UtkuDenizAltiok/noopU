import Foundation

/// The display follows the local wall clock. Four elapsed hours can land at 03:00 or
/// 05:00 after an offset change. Calendar days, sensor timestamps and stored keys stay intact.
enum DisplayDayClock {
    static let hour = 4

    /// A date on the selected day. Only the local calendar date of the result is significant.
    static func date(_ now: Date, calendar: Calendar = .current, rolloverHour: Int = hour) -> Date {
        guard calendar.component(.hour, from: now) < rolloverHour else { return now }
        return calendar.startOfDay(for: now).addingTimeInterval(-1)
    }

    /// Schedule expiration at the first local 04:00, or the next wall time if 04:00 is skipped.
    static func boundary(on day: Date, calendar: Calendar) -> Date? {
        calendar.date(bySettingHour: hour, minute: 0, second: 0, of: day,
                      matchingPolicy: .nextTime, repeatedTimePolicy: .first, direction: .forward)
    }
}
