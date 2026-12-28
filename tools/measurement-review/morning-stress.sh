#!/bin/bash
# Compile the real Swift score, model, dates, summary and digest loop. Supply only UI/storage types.
set -euo pipefail
tool=$(dirname "$0")
model=Strand/Screens/StressView.swift
pkg=Packages/StrandAnalytics/Sources/StrandAnalytics
temp=$(mktemp -d "${TMPDIR:-/tmp}/noopu-stress.XXXXXXXX")
trap 'rm -rf "$temp"' EXIT
{
    cat <<'SWIFT'
import Foundation
struct DailyMetric { let day: String; let restingHr: Int?; let avgHrv: Double? }
func day(_ key: String, rhr: Int?, hrv: Double?) -> DailyMetric {
    DailyMetric(day: key, restingHr: rhr, avgHrv: hrv)
}
struct TrendPoint { let date: Date; let value: Double }
struct MorningStressReadout { let dayKey: String; let score: Double }
enum BodyVitalSigns {
    static func readingDayKey(_ now: Date, days: [DailyMetric]) -> String { "2026-07-03" }
}
SWIFT
    sed -n '/^enum StressBand {/,/^    var title:/ { /^    var title:/!p; }' "$model"
    echo '}'
    sed -n '/^enum SimpleStressRules {/,/^    struct Marker:/ { /^    struct Marker:/!p; }' Strand/Data/SimpleHealth.swift
    echo '}'
    sed -n '/^struct StressModel {/,/^}/p; /^enum StressMath {/,/^}/p' "$model"
    sed -n '/^        let rates: /,/^        XCTAssertEqual(hash,/ { /^        XCTAssertEqual(hash,/!p; }' StrandTests/StressModelCarryTests.swift
    echo 'print(hash)'
} > "$temp/main.swift"
swiftc -O "$pkg"/{MorningStress,Baselines,TrainingLoadEngine,LocalDayWindows}.swift Strand/Data/ChartReadingDate.swift \
    "$temp/main.swift" -o "$temp/stress"
"$temp/stress" > "$temp/optimized"
python3.12 -I "$tool/morning-stress.py" > "$temp/control"
cat "$temp/control"
awk '/^Previous / {print $4}' "$temp/control" > "$temp/python"
diff -u "$temp/python" "$temp/optimized"
