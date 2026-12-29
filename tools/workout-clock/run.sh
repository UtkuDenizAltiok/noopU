#!/bin/bash
# Run from app/ after refreshing night-lab against the revision under test.
set -euo pipefail
cache="$HOME/Library/Caches/noop-handbook/night-lab/.build"
r="$cache/release"
swiftc -O -I "$r" -I "$cache/checkouts/GRDB.swift/Sources/GRDBSQLite" \
    "$(dirname "$0")/../ecg-annotations/Annotations.swift" "$(dirname "$0")/main.swift" \
    "$r"/{WhoopProtocol,StrandAnalytics,WhoopStore,OuraProtocol,GRDB}.o -lsqlite3 -o "$cache/workout-check"
"$cache/workout-check" ../datasets/wrist-1.0.0-ann
