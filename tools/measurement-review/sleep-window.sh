#!/bin/bash
# Compare the optimized chart selector to Python calendar dates and integer six-minute rounding.
set -euo pipefail
tool=$(dirname "$0")
repo=Packages/StrandAnalytics
t=$(mktemp -d "${TMPDIR:-/tmp}/noopu-durations.XXXXXXXX")
trap 'rm -rf "$t"' EXIT
{
    echo 'import Foundation'
    sed -n '/^private func durationDigest()/,/^}/p' "$repo/Tests/StrandAnalyticsTests/SleepDurationTrendTests.swift"
    echo 'let (n, hash) = durationDigest()'
    echo 'print(n, String(hash, radix: 16))'
} > "$t/main.swift"
swiftc -O "$repo"/Sources/StrandAnalytics/{Baselines,TrainingLoadEngine,LocalDayWindows,SleepDurationTrend}.swift "$t/main.swift" -o "$t/durations"
"$t/durations" > "$t/swift"
python3.12 -I "$tool/sleep-window.py" > "$t/python"
diff -u "$t/python" "$t/swift"
cat "$t/swift"
