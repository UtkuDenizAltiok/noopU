import Foundation
import WhoopProtocol

// HRZones.swift — HR-max + 5 heart-rate zones and time-in-zone from an HR stream.
//
// HR-max uses Tanaka et al. (2001): HRmax = 208 − 0.7 × age (gender-independent),
// with an optional manual override. The five zones are the conventional %HRmax
// bands used across consumer wearables:
//
//   Zone 1 (50–60% HRmax) — very light / recovery
//   Zone 2 (60–70% HRmax) — light / fat-burn
//   Zone 3 (70–80% HRmax) — moderate / aerobic
//   Zone 4 (80–90% HRmax) — hard / threshold
//   Zone 5 (90–100% HRmax) — maximum
//
// NOTE: the Python source (strain.py) uses Karvonen %HRR zones (Edwards 5-zone,
// 50/60/70/80/90 %HRR) for TRIMP/strain. Those are reproduced faithfully in
// StrainScorer.swift. This file provides the simpler, age-only %HRmax zone model
// the task asks for (zones from age, time-in-zone from [HRSample]); it is the
// "display" zone model and is independent of the HRR-based strain math.

/// A single heart-rate zone defined as a bpm interval [lower, upper).
public struct HRZone: Equatable, Sendable {
    /// Zone number 1...5.
    public let number: Int
    /// Lower bound (bpm), inclusive.
    public let lower: Double
    /// Upper bound (bpm); exclusive except for the top zone where it is inclusive.
    public let upper: Double
    /// Fraction-of-HRmax lower bound (e.g. 0.50 for Zone 1).
    public let lowerPct: Double
    /// Fraction-of-HRmax upper bound (e.g. 0.60 for Zone 1).
    public let upperPct: Double

    public init(number: Int, lower: Double, upper: Double, lowerPct: Double, upperPct: Double) {
        self.number = number
        self.lower = lower
        self.upper = upper
        self.lowerPct = lowerPct
        self.upperPct = upperPct
    }
}

/// Five HR zones derived from a max HR or personalized BPM boundaries, plus the max HR itself and
/// its source.
public struct HRZoneSet: Equatable, Sendable {
    /// The five zones, z1...z5, in ascending order.
    public let zones: [HRZone]
    /// Max HR (bpm) the zones were built from.
    public let maxHR: Double
    /// "tanaka" (age formula), "manual" (caller override), or "custom" (personalized boundaries).
    public let source: String

    public init(zones: [HRZone], maxHR: Double, source: String) {
        self.zones = zones
        self.maxHR = maxHR
        self.source = source
    }

    /// Return the zone number (1...5) for a bpm value, or 0 when below Zone 1.
    public func zoneNumber(forBPM bpm: Double) -> Int {
        for z in zones {
            // Top zone is inclusive at its upper edge so HRmax itself lands in z5.
            if z.number == 5 {
                if bpm >= z.lower { return 5 }
            } else if bpm >= z.lower && bpm < z.upper {
                return z.number
            }
        }
        return 0
    }
}

/// Time spent in each zone (seconds), including below-Zone-1 time as `belowZone1`.
public struct TimeInZone: Equatable, Sendable {
    /// Seconds in each of the five zones, indexed z1...z5 (zone[0] == Zone 1).
    public let seconds: [Double]
    /// Seconds spent below Zone 1 (HR under 50% HRmax).
    public let belowZone1: Double

    public init(seconds: [Double], belowZone1: Double) {
        self.seconds = seconds
        self.belowZone1 = belowZone1
    }

    /// Total counted seconds (Zone 1...5 plus below-Zone-1).
    public var total: Double { seconds.reduce(0, +) + belowZone1 }

    /// Seconds in a specific zone (1...5); 0 for out-of-range zone numbers.
    public func seconds(inZone zone: Int) -> Double {
        guard zone >= 1 && zone <= 5 else { return 0 }
        return seconds[zone - 1]
    }
}

public enum HRZones {

    /// %HRmax band edges for zones 1...5: [0.50, 0.60, 0.70, 0.80, 0.90, 1.00].
    public static let zoneEdges: [Double] = [0.50, 0.60, 0.70, 0.80, 0.90, 1.00]

    /// Sensible editable BPM range for personalized zone starts. The analytics API accepts any
    /// positive finite values; the app UIs use this range to keep steppers practical.
    public static let customBPMRange: ClosedRange<Int> = 30...250

    /// Tanaka (2001) age-predicted max HR: 208 − 0.7 × age (gender-independent).
    public static func tanakaMaxHR(age: Double) -> Double {
        208.0 - 0.7 * age
    }

    /// Build the 5-zone set from age (Tanaka) or a manual `maxHROverride`.
    ///
    /// - Parameters:
    ///   - age: age in years (used only when `maxHROverride` is nil).
    ///   - maxHROverride: explicit HRmax (bpm); when provided, `source == "manual"`.
    public static func zones(age: Double,
                             maxHROverride: Double? = nil,
                             customLowerBounds: [Double]? = nil) -> HRZoneSet {
        let maxHR: Double
        let source: String
        if let override = maxHROverride {
            maxHR = override
            source = "manual"
        } else {
            maxHR = tanakaMaxHR(age: age)
            source = "tanaka"
        }
        return zones(maxHR: maxHR, source: source, customLowerBounds: customLowerBounds)
    }

    /// Build the 5-zone set directly from a known max HR, optionally replacing the conventional
    /// percentage edges with five personalized inclusive lower bounds in BPM. Invalid custom input
    /// falls back to the conventional model, so malformed restored preferences can never create gaps.
    public static func zones(maxHR: Double,
                             source: String = "manual",
                             customLowerBounds: [Double]? = nil) -> HRZoneSet {
        let custom = customLowerBounds.flatMap(validCustomLowerBounds)
        var built: [HRZone] = []
        for i in 0..<5 {
            let lower = custom?[i] ?? zoneEdges[i] * maxHR
            let upper = custom.map { i < 4 ? $0[i + 1] : max(maxHR, $0[i]) }
                ?? zoneEdges[i + 1] * maxHR
            let loPct = maxHR > 0 ? lower / maxHR : 0
            let hiPct = maxHR > 0 ? upper / maxHR : 0
            built.append(HRZone(
                number: i + 1,
                lower: lower,
                upper: upper,
                lowerPct: loPct,
                upperPct: hiPct
            ))
        }
        return HRZoneSet(zones: built, maxHR: maxHR, source: custom == nil ? source : "custom")
    }

    /// The conventional five inclusive lower bounds, rounded up to whole BPM for an editor. Rounding
    /// up preserves the existing integer-sample classification (e.g. a 93.5 edge starts at 94 bpm).
    public static func defaultLowerBounds(maxHR: Double) -> [Int] {
        Array(zoneEdges.prefix(5)).map { Int(ceil($0 * maxHR)) }
    }

    /// Return a valid five-boundary custom model, or nil unless values are positive, finite, and
    /// strictly increasing. Kept public so persistence layers can reject hand-edited backup values
    /// using the exact same invariant as the analytics engine.
    public static func validCustomLowerBounds(_ values: [Double]) -> [Double]? {
        guard values.count == 5,
              values.allSatisfy({ $0.isFinite && $0 > 0 }) else { return nil }
        for i in 1..<values.count where values[i] <= values[i - 1] { return nil }
        return values
    }

    /// One reading owns at most its observed interval, clipped to [from, until).
    /// A steady run of 30 s history can sit next to 1 Hz live data. A single
    /// global cadence would either lose that history or fill gaps in the live run.
    public static func timeInZone(_ hr: [HRSample], zoneSet: HRZoneSet,
                                  from: Int? = nil, until: Int? = nil) -> TimeInZone {
        var bins = ZoneBins(zoneSet: zoneSet)
        var clock = SampleClock(until: until)
        let ordered = zip(hr, hr.dropFirst()).contains { $0.ts > $1.ts }
            ? hr.sorted { $0.ts < $1.ts } : hr
        for sample in ordered where sample.ts >= (from ?? .min) {
            if let until, sample.ts >= until { break }
            clock.append(sample) { bins.add($0, $1) }
        }
        clock.finish { bins.add($0, $1) }
        return bins.result()
    }

    /// Read ascending pages from the store, which uses an inclusive upper
    /// endpoint. Keep the two pending readings across pages so neither a long
    /// workout nor a change of sampling interval depends on the page size.
    public static func workoutTimeInZone(
        from: Int, until: Int, zoneSet: HRZoneSet,
        read: (_ first: Int, _ last: Int, _ limit: Int) async -> [HRSample]?
    ) async -> TimeInZone? {
        var bins = ZoneBins(zoneSet: zoneSet)
        let complete = await visitWorkout(from: from, until: until, read: read) { bins.add($0, $1) }
        guard complete else { return nil }
        let result = bins.result()
        return result.total > 0 ? result : nil
    }

    private struct ZoneBins {
        let zoneSet: HRZoneSet
        var seconds = [Double](repeating: 0, count: 5)
        var below = 0.0
        func result() -> TimeInZone { TimeInZone(seconds: seconds, belowZone1: below) }

        mutating func add(_ sample: HRSample, _ duration: Int) {
            let zone = zoneSet.zoneNumber(forBPM: Double(sample.bpm))
            if (1...5).contains(zone) { seconds[zone - 1] += Double(duration) }
            else { below += Double(duration) }
        }
    }

    /// Zone minutes and a missing workout Effort use the same page cursor
    /// and the same supported intervals. Reject a partial replay on error.
    static func visitWorkout(
        from: Int, until: Int,
        read: (Int, Int, Int) async -> [HRSample]?,
        visit: (HRSample, Int) -> Void
    ) async -> Bool {
        guard from < until else { return false }
        var clock = SampleClock(until: until)
        let limit = 8_192
        var cursor = from
        while cursor < until {
            guard !Task.isCancelled, let page = await read(cursor, until - 1, limit),
                  !Task.isCancelled else { return false }
            // A union of several devices may yield more rows than the limit.
            // Only this prefix is guaranteed complete for all owners.
            for sample in page.prefix(limit) where sample.ts >= cursor && sample.ts < until {
                clock.append(sample, visit: visit)
            }
            guard page.count >= limit else { break }
            let last = page[limit - 1].ts
            guard last >= cursor, last < until else { return false }
            cursor = last + 1
        }
        clock.finish(visit: visit)
        return true
    }

    /// Infer a cadence only when two adjacent gaps agree (10% clock
    /// tolerance, 60 s maximum). A lone gap cannot establish a hold.
    /// Durations are whole seconds and no interval is counted twice.
    private struct SampleClock {
        let until: Int?
        var current: HRSample?
        var next: HRSample?
        var older = 0
        var previous = 0

        mutating func append(_ sample: HRSample, visit: (HRSample, Int) -> Void) {
            if let last = next ?? current, sample.ts <= last.ts { return }
            if let current, let next {
                credit(current, to: next.ts, after: sample.ts, visit: visit)
                self.current = next
            }
            if current == nil { current = sample } else { next = sample }
        }

        mutating func finish(visit: (HRSample, Int) -> Void) {
            if let current { credit(current, to: next?.ts, after: nil, visit: visit) }
            if let next { credit(next, to: nil, after: nil, visit: visit) }
        }

        /// A wide interval, including one overflowing from an invalid import,
        /// cannot corroborate a cadence. 61 is a sentinel larger than every hold.
        func gap(_ a: Int, _ b: Int?) -> Int {
            guard let b, b > a else { return 61 }
            let (delta, overflow) = b.subtractingReportingOverflow(a)
            return overflow ? 61 : min(delta, 61)
        }

        func agree(_ a: Int, _ b: Int) -> Bool {
            a > 0 && b > 0 && a <= 60 && b <= 60 && abs(a - b) <= min(a, b) / 10
        }

        mutating func credit(_ sample: HRSample, to: Int?, after: Int?, visit: (HRSample, Int) -> Void) {
            let step = gap(sample.ts, to)
            let following = to.map { gap($0, after) } ?? 61
            let hold: Int
            if agree(step, previous) || agree(step, following) {
                hold = step
            } else {
                hold = agree(previous, older) ? previous : 1
            }
            older = previous
            previous = step
            guard sample.bpm > 0 else { return }
            visit(sample, min(step, hold, gap(sample.ts, until)))
        }
    }
}
