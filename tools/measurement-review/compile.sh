#!/bin/bash
# First run bash dist/tools/night-lab/run.sh --demo --count 6 for this checkout.
set -euo pipefail
cache="$HOME/Library/Caches/noop-handbook/night-lab/.build"
r="$cache/release"
source="$(dirname "$0")/$1.swift"
out="$2"
shift 2
swiftc -parse-as-library -O -I "$r" -I "$cache/checkouts/GRDB.swift/Sources/GRDBSQLite" \
    "$source" "$@" "$r"/{WhoopProtocol,StrandAnalytics,WhoopStore,OuraProtocol,GRDB}.o \
    -lsqlite3 -o "$out"
