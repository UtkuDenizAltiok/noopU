#!/bin/bash
# Synthetic one-hour run. Time encoding and live math only, with one final
# round trip. Writes nothing to preferences and makes no claims about I/O.
set -euo pipefail
cache="$HOME/Library/Caches/noop-handbook/night-lab/.build"
r="$cache/release"
swiftc -O -I "$r" -I "$cache/checkouts/GRDB.swift/Sources/GRDBSQLite" \
    Strand/App/ActiveWorkoutPersistence.swift "$(dirname "$0")/main.swift" \
    "$r"/{WhoopProtocol,StrandAnalytics,WhoopStore,OuraProtocol,GRDB}.o -lsqlite3 -o "$cache/checkpoint-check"
for mode in reference candidate candidate reference reference candidate; do
    "$cache/checkpoint-check" 3600 "$mode"
done
