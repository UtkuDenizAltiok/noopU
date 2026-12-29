#!/usr/bin/env bash
# One Mac reservation for all eleven projects. Report every failure and keep going.
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d "${TMPDIR:-/tmp}/noopu-swift.XXXXXXXX")
trap 'rm -rf "$tmp"' EXIT
failures=()
projects=(Packages/{WhoopProtocol,OuraProtocol,PolarProtocol,WhoopStore,StrandAnalytics,StrandImport,StrandDesign,NoopLocalAccess}
          Tools/{SleepBench,SleepPSG,Backfill})

for project in "${projects[@]}"; do
    echo "::group::$project"
    if ! (
        cd "$project" || exit 1
        swift build --scratch-path "$tmp/build" || exit 1
        if [[ "$project" != Tools/Backfill ]] || grep -q 'testTarget' Package.swift; then
            swift test --scratch-path "$tmp/build" || exit 1
        else
            echo "Backfill has no test target"
        fi
    ); then
        failures+=("$project")
        echo "::error::$project did not pass"
    fi
    echo "::endgroup::"
    # A previously built project must never supply products to its successor.
    rm -rf "$tmp/build"
done

if (( ${#failures[@]} )); then
    printf 'Failed: %s\n' "${failures[@]}"
    exit 1
fi
echo "All eleven Swift projects passed"
