import SwiftUI
import StrandDesign
import StrandAnalytics
import WhoopStore

/// One dated set of asleep durations for Today and Sleep. A missing reading has no bar or weight.
struct AsleepDurationData {
    let points: [TrendPoint]
    let typicalTotalMin: Double?

    /// A single recorded night can be months old. Name the actual date or range, even in Simple mode.
    var dateLabel: String {
        guard let first = points.first?.date, let last = points.last?.date else { return "—" }
        let format = Date.FormatStyle.dateTime.day().month(.abbreviated).year(.twoDigits)
        let start = first.formatted(format)
        return first == last ? start : "\(start) – \(last.formatted(format))"
    }

    /// Daily rows carry calendar keys. Build each bar at local noon so that a tap west of
    /// Greenwich shows the recorded wake date. Omit a civil date if that time zone skipped it.
    static func build(days: [DailyMetric], now: Date = Date(), timeZone: TimeZone = .current) -> AsleepDurationData {
        let through = BodyVitalSigns.readingDayKey(now, days: days)
        let nights = SleepDurationTrend.recorded(in: days, through: through, day: \.day, minutes: \.totalSleepMin)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        var total = 0.0
        let points = nights.compactMap { night -> TrendPoint? in
            let fields = night.day.split(separator: "-").compactMap { Int($0) }
            guard fields.count == 3 else { return nil }
            let key = DateComponents(year: fields[0], month: fields[1], day: fields[2])
            var noon = key
            noon.hour = 12
            guard let date = calendar.date(from: noon), calendar.date(date, matchesComponents: key) else { return nil }
            total += night.minutes
            return TrendPoint(date: date, value: night.minutes / 60)
        }
        let average = SimpleDayPlan.averageMinutes(total: total, nights: points.count)
        return AsleepDurationData(points: points, typicalTotalMin: average)
    }
}

/// The "Asleep duration" trend card. Renders [AsleepDurationData] with the shared chart components.
struct AsleepDurationCard: View {
    let data: AsleepDurationData
    /// Both views show the same nights and average. Simple mode uses hours and minutes.
    var plain = false

    var body: some View {
        if plain { plainBody } else { fullBody }
    }

    /// Simple mode's card (v6, W30): every duration as "7h 18m", never decimal hours; the average is the
    /// mean of the nights the chart shows, so the figure describes the window its label names; and the
    /// change is a sentence with its unit and its comparison, not a signed chip.
    private var plainBody: some View {
        let pts = data.points
        let hours = pts.map(\.value)
        let average = data.typicalTotalMin
        func text(_ minutes: Double?) -> String { minutes.map { SimpleDayPlan.durationText($0) } ?? "—" }
        let change: String?
        switch SimpleDayPlan.nightlyChange(hours: hours) {
        case .more(let minutes)?:
            change = String(localized: "Lately you slept about \(SimpleDayPlan.durationText(Double(minutes))) more a night than earlier in these nights.")
        case .less(let minutes)?:
            change = String(localized: "Lately you slept about \(SimpleDayPlan.durationText(Double(minutes))) less a night than earlier in these nights.")
        case SimpleDayPlan.NightlyChange.none?:
            change = String(localized: "No change between the earlier and the later of these nights.")
        case nil:
            change = nil
        }
        return VStack(alignment: .leading, spacing: NoopMetrics.gap) {
            SectionHeader("Asleep duration", overline: "Trend")
            ChartCard(
                title: "Hours asleep",
                subtitle: data.dateLabel,
                trailing: average.map { String(localized: "average \(SimpleDayPlan.durationText($0))") },
                height: NoopMetrics.chartHeight,
                tint: StrandPalette.restColor,
                chart: {
                    if pts.count >= 2 {
                        TrendChart(points: pts,
                                   gradient: StrandPalette.restGradient,
                                   valueRange: Self.trendRange(pts),
                                   showsBars: true,
                                   height: NoopMetrics.chartHeight,
                                   valueFormat: { SimpleDayPlan.durationText($0 * 60) },
                                   accessibilityLabel: String(localized: "Hours asleep trend"))
                    } else {
                        Self.sparsePlaceholder
                    }
                },
                footer: {
                    VStack(alignment: .leading, spacing: NoopMetrics.space2) {
                        ChartFooter([
                            ("Nights", "\(pts.count)"),
                            ("Lowest", text(hours.min().map { $0 * 60 })),
                            ("Highest", text(hours.max().map { $0 * 60 })),
                        ])
                        if let change {
                            Text(change)
                                .font(StrandFont.footnote)
                                .foregroundStyle(StrandPalette.textSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            )
        }
    }

    private var fullBody: some View {
        let pts = data.points
        let avg = data.typicalTotalMin.map { SleepDurationTrend.decimalHours(minutes: $0) }
        return VStack(alignment: .leading, spacing: NoopMetrics.gap) {
            SectionHeader("Asleep duration", overline: "Trend")
            ChartCard(
                title: "Hours asleep",
                subtitle: data.dateLabel,
                trailing: avg.map { String(localized: "\(String(format: "%.1f", $0)) h avg") },
                height: NoopMetrics.chartHeight,
                tint: StrandPalette.restColor,
                chart: {
                    if pts.count >= 2 {
                        TrendChart(points: pts,
                                   gradient: StrandPalette.restGradient,
                                   valueRange: Self.trendRange(pts),
                                   showsBars: true,
                                   height: NoopMetrics.chartHeight,
                                   valueFormat: { Self.hoursText($0) },
                                   accessibilityLabel: String(localized: "Hours asleep trend"))
                    } else {
                        Self.sparsePlaceholder
                    }
                },
                footer: {
                    HStack {
                        ChartFooter([
                            ("Avg",    avg.map { String(format: "%.1f h", $0) } ?? "—"),
                            ("Min",    pts.map(\.value).min().map(Self.hoursText) ?? "—"),
                            ("Max",    pts.map(\.value).max().map(Self.hoursText) ?? "—"),
                            ("Nights", "\(pts.count)"),
                        ])
                        durationTrendStat(pts)
                    }
                }
            )
        }
    }

    private static func hoursText(_ hours: Double) -> String {
        String(format: "%.1f h", SleepDurationTrend.decimalHours(minutes: hours * 60))
    }

    /// A padded value range so the line isn't flat against the axis (verbatim of `SleepView.trendRange`).
    private static func trendRange(_ pts: [TrendPoint]) -> ClosedRange<Double> {
        let vals = pts.map(\.value)
        let lo = Swift.max(0, (vals.min() ?? 0) - 1)
        let hi = (vals.max() ?? 9) + 1
        return lo...Swift.max(hi, lo + 1)
    }

    private static var sparsePlaceholder: some View {
        Text("Not enough nights yet.")
            .font(StrandFont.subhead)
            .foregroundStyle(StrandPalette.textTertiary)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
            .background(NoopPanelSurface(tint: StrandPalette.restColor, cornerRadius: 12))
    }

    /// Recent-half mean minus earlier-half mean (verbatim of `SleepView.durationTrendChange`). Direction
    /// is neutral: more sleep isn't automatically better, so the chip conveys movement without a verdict.
    private static func durationTrendChange(_ points: [TrendPoint]) -> Double? {
        guard points.count >= 4 else { return nil }
        let midpoint = points.count / 2
        let earlier = points.prefix(midpoint).map(\.value)
        let recent = points.suffix(points.count - midpoint).map(\.value)
        guard !earlier.isEmpty, !recent.isEmpty else { return nil }
        return recent.reduce(0, +) / Double(recent.count)
            - earlier.reduce(0, +) / Double(earlier.count)
    }

    @ViewBuilder
    private func durationTrendStat(_ points: [TrendPoint]) -> some View {
        let delta = Self.durationTrendChange(points)
        let deltaText = delta.map {
            let rounded = SleepDurationTrend.decimalHours(minutes: $0 * 60)
            let sign = rounded == 0 ? "" : (rounded > 0 ? "+" : "−")
            return "\(sign)\(String(format: "%.1f h", abs(rounded)))"
        }
        VStack(alignment: .leading, spacing: NoopMetrics.spaceHalf) {
            Text("Trend")
                .textCase(.uppercase)
                .font(StrandFont.footnote)
                .foregroundStyle(StrandPalette.textTertiary)
            if let deltaText {
                TrendChip(text: deltaText, color: StrandPalette.textTertiary)
            } else {
                Text("—")
                    .font(StrandFont.captionNumber)
                    .foregroundStyle(StrandPalette.textSecondary)
            }
        }
        .fixedSize(horizontal: true, vertical: false)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: "\(String(localized: "Trend")): \(deltaText ?? "—")"))
    }
}
