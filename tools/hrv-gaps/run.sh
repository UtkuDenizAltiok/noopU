#!/bin/bash
# From the app working tree. Build night-lab once per revision (see its README).
set -euo pipefail
cache="$HOME/Library/Caches/noop-handbook/night-lab/.build"
r="$cache/release"
if [[ $# -gt 0 && $1 == --check-shipped ]]; then shift; set -- -DCHECK_SHIPPED "$@"; fi
swiftc -O -I "$r" -I "$cache/checkouts/GRDB.swift/Sources/GRDBSQLite" "$@" \
    "$(dirname "$0")/../ecg-annotations/Annotations.swift" "$(dirname "$0")/main.swift" "$r"/{WhoopProtocol,StrandAnalytics,WhoopStore,OuraProtocol,GRDB}.o \
    -lsqlite3 -o "$cache/hrv-gap-check"
for db in nsr2db nsrdb mitdb; do
    "$cache/hrv-gap-check" "../datasets/$db-1.0.0-ann" "$db"
done
