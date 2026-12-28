#!/bin/bash
# From app/ after night-lab/run.sh. Synthetic settings in a unique domain, no real app launch.
set -euo pipefail
tools=$(cd "$(dirname "$0")" && pwd)
work=$(mktemp -d "${TMPDIR:-/tmp}/noopu-diary.XXXXXXXX")
trap 'rm -rf "$work"' EXIT
{ printf 'import SwiftUI\nimport Foundation\nimport StrandAnalytics\nimport WhoopStore\n'
  sed -n '/^enum SleepClockTimes/,$p' Strand/Screens/SleepModel.swift
  sed -n '/^struct CheckInMorning:/,/^extension CheckInReview {/p' Strand/Screens/CheckInViews.swift | sed '$d'
  sed '/^import /d' Strand/App/ContentView.swift
} >"$work/Root.swift"
bash "$tools/compile.sh" mac-diary "$work/probe" "$work/Root.swift" Strand/Data/CheckIn.swift
# Force morning only for the automatic case. Manual entry must also work outside the offer window.
for mode in automatic manual inactive disabled terms onboarding update; do
    when=22
    if [ "$mode" = automatic ]; then when=10; fi
    offset=$((10#$(date -u +%H) - when))
    if ((offset > 12)); then offset=$((offset-24)); fi
    if ((offset < -12)); then offset=$((offset+24)); fi
    TZ=$(printf 'Etc/GMT%+d' "$offset") "$work/probe" "$mode"
done
