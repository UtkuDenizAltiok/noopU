#!/bin/bash
# Refresh the optimized app library with night-lab/run.sh --demo --count 6 first.
set -euo pipefail
cache="$HOME/Library/Caches/noop-handbook/night-lab/.build"
r="$cache/release"
swiftc -O -I "$r" -I "$cache/checkouts/GRDB.swift/Sources/GRDBSQLite" \
    "$(dirname "$0")/main.swift" "$r"/{WhoopProtocol,StrandAnalytics,WhoopStore,OuraProtocol,GRDB}.o \
    -lsqlite3 -o "$cache/readiness-days"
"$cache/readiness-days" "$@"
