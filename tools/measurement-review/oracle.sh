#!/bin/bash
# Run using the optimized Swift objects from the night-lab build for this checkout.
set -euo pipefail
cache="$HOME/Library/Caches/noop-handbook/night-lab/.build"
r="$cache/release"
src="Packages/StrandAnalytics/Tests/StrandAnalyticsTests/WindowOrderTests.swift"
tmp=$(mktemp -d "$cache/order.XXXXXXXX")
trap 'rm -rf "$tmp"' EXIT
{
  printf 'import Foundation\nimport StrandAnalytics\nimport WhoopProtocol\n'
  sed -n '/^private func windowOrderDigest()/,/^}/p' "$src"
  echo 'print(windowOrderDigest())'
} > "$tmp/main.swift"
swiftc -O -I "$r" -I "$cache/checkouts/GRDB.swift/Sources/GRDBSQLite" \
  "$tmp/main.swift" "$r"/{WhoopProtocol,StrandAnalytics,WhoopStore,OuraProtocol,GRDB}.o \
  -lsqlite3 -o "$tmp/orders"
digest=$("$tmp/orders")
echo "$digest"
grep -Fq "XCTAssertEqual(windowOrderDigest(), \"$digest\")" "$src"
grep -Fq "assertEquals(\"$digest\", " android/app/src/test/java/com/noop/analytics/WindowOrderTest.kt
