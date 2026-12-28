#!/bin/bash
# Compare the real display calendar against independent local-date boundaries.
set -euo pipefail
tool=$(dirname "$0")
t=$(mktemp -d "${TMPDIR:-/tmp}/noopu-workouts.XXXXXXXX")
trap 'rm -rf "$t"' EXIT
{
    echo 'import Foundation'
    sed -n '/^private func workoutDatesDigest()/,/^}/p' StrandTests/WorkoutCalendarTests.swift
    echo 'let (n, hash) = workoutDatesDigest()'
    echo 'print(n, String(hash, radix: 16))'
} > "$t/main.swift"
swiftc -O Strand/Data/WorkoutCalendar.swift "$t/main.swift" -o "$t/workouts"
"$t/workouts" > "$t/swift"
python3.12 -I "$tool/workout-calendar.py" > "$t/python"
diff -u "$t/python" "$t/swift"
cat "$t/swift"
