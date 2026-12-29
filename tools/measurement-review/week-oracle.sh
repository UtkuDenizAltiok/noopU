#!/bin/bash
# Run after the optimized night-lab build. Change the expected digest only after a separate calendar check.
set -euo pipefail
src="Packages/StrandAnalytics/Tests/StrandAnalyticsTests/WeekReadingTests.swift"
tools=$(dirname "$0")
r="$HOME/Library/Caches/noop-handbook/night-lab/.build/release"
t=$(mktemp -d "${TMPDIR:-/tmp}/weekly.XXXXXXXX")
trap 'rm -rf "$t"' EXIT
{
  echo 'import Foundation'
  echo 'import StrandAnalytics'
  sed -n '/^private func weekReadingDigest()/,/^}/p' "$src"
  echo 'let (n, result) = weekReadingDigest()'
  echo 'print(n, String(result, radix: 16))'
  echo 'precondition(n == 3994 && result == 0xdab1bd5a11375d96)'
} > "$t/main.swift"
swiftc -O -I "$r" -I "$HOME/Library/Caches/noop-handbook/night-lab/.build/checkouts/GRDB.swift/Sources/GRDBSQLite" \
 "$t/main.swift" "$r"/{WhoopProtocol,StrandAnalytics,WhoopStore,OuraProtocol,GRDB}.o -lsqlite3 -o "$t/week"
python3.12 -I "$tools/weekly.py"
"$t/week"
