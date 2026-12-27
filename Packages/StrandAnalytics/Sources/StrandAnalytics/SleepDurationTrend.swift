/// The nights on the Sleep and Today duration charts. This window does not change a score or debt.
public enum SleepDurationTrend {
    /// Take at most 30 distinct nights through the local reading day. The last usable correction
    /// wins on a repeated date. History normally arrives in date order. Only sort an unordered input.
    public static func recorded<Row>(in rows: [Row], through: String,
                                     day: (Row) -> String, minutes: (Row) -> Double?) -> [(day: String, minutes: Double)] {
        let ordered = zip(rows, rows.dropFirst()).allSatisfy { day($0) <= day($1) }
        let history = ordered ? rows : rows.sorted { day($0) < day($1) }
        var nights: [(day: String, minutes: Double)] = []
        for row in history.reversed() {
            let key = day(row)
            // Bound the sum for the chart's integer-minute conversion, including malformed imports.
            guard key != nights.last?.day, let value = minutes(row), value > 0,
                  value.isFinite, value < Double(Int64.max) / 30,
                  Baselines.isReadingDay(key, through: through) else { continue }
            nights.append((key, value))
            if nights.count == 30 { break }
        }
        return nights.reversed()
    }

    /// One decimal hour per six minutes. Round once on the same unit on both platforms.
    public static func decimalHours(minutes: Double) -> Double {
        (minutes / 6).rounded() / 10
    }
}
