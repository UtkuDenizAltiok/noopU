#!/bin/bash
# Run after night-lab/run.sh --demo --count 6. Use the test's generator against optimized Swift.
set -euo pipefail
cache="$HOME/Library/Caches/noop-handbook/night-lab/.build"
r="$cache/release"
src="Packages/StrandAnalytics/Tests/StrandAnalyticsTests/ReadinessTrainingLoadTests.swift"
dir=$(mktemp -d "$cache/readiness.XXXXXXXX")
trap 'rm -f "$dir/main.swift" "$dir/readiness"; rmdir "$dir"' EXIT
{
  printf 'import Foundation\nimport StrandAnalytics\nimport WhoopStore\n'
  sed -n '/^private func readinessFixtureDigest()/,/^}/p' "$src"
  echo 'print(readinessFixtureDigest())'
} > "$dir/main.swift"
swiftc -O -I "$r" -I "$cache/checkouts/GRDB.swift/Sources/GRDBSQLite" \
  "$dir/main.swift" "$r"/{WhoopProtocol,StrandAnalytics,WhoopStore,OuraProtocol,GRDB}.o \
  -lsqlite3 -o "$dir/readiness"
digest=$("$dir/readiness")
echo "$digest"
grep -Fq "XCTAssertEqual(readinessFixtureDigest(), \"$digest\")" "$src"
grep -Fq "assertEquals(\"$digest\", hash.toString(16))" \
  android/app/src/test/java/com/noop/analytics/ReadinessTrainingLoadTest.kt
