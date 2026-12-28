#!/bin/bash
# Run from the app checkout. Compare to rollover.py and the two Android tests.
set -euo pipefail
tmp=$(mktemp -d "${TMPDIR:-/tmp}/rollover.XXXXXXXX")
trap 'rm -rf "$tmp"' EXIT
{
    printf 'import Foundation\n@main struct RolloverReference {\n'
    sed -n '/^    static func overnightEvidenceTrace()/,/^    }$/p' StrandTests/WidgetReadingTests.swift
    cat <<'SWIFT'
    static func main() {
        let (n, evidence) = overnightEvidenceTrace()
        print("Widget", n, evidence)
        precondition(n == 10_080 && evidence == 1_952_011_281_482_216_581)
        var hash: UInt64 = 0
        var count = 0
        for name in ["UTC", "America/New_York", "America/Los_Angeles", "Europe/Berlin", "Asia/Kathmandu",
                     "Australia/Lord_Howe", "America/Santiago", "Pacific/Auckland"] {
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = TimeZone(identifier: name)!
            for ts in stride(from: 1704067200, to: 1767225600, by: 900) {
                let now = Date(timeIntervalSince1970: Double(ts))
                let day = DisplayDayClock.date(now, calendar: calendar)
                hash = hash &* 31 &+ UInt64(WidgetSnapshot.localDayNumber(day, calendar: calendar))
                count += 1
            }
        }
        print("Calendar", count, String(hash, radix: 16))
        precondition(count == 561_408 && hash == 0xf73dd7932a09d17b)
    }
}
SWIFT
} > "$tmp/Rollover.swift"
swiftc -parse-as-library -O -D NOOP_WIDGET Packages/StrandAnalytics/Sources/StrandAnalytics/ReadingNumber.swift \
    StrandiOSShared/{DisplayDayClock,WidgetSnapshot,HrTrace,StressTrace,WidgetTelemetry}.swift \
  "$tmp/Rollover.swift" -o "$tmp/check"
"$tmp/check"
