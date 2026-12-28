#!/bin/bash
set -euo pipefail
tools=$(cd "$(dirname "$0")" && pwd)
work=$(mktemp -d "${TMPDIR:-/tmp}/noopu-feedback.XXXXXXXX")
trap 'rm -rf "$work"' EXIT
{ printf 'import Foundation\nimport StrandAnalytics\nimport WhoopStore\n'
  sed -n '/^enum SleepClockTimes/,$p' Strand/Screens/SleepModel.swift
} >"$work/Clock.swift"
bash "$tools/compile.sh" feedback "$work/check" "$work/Clock.swift" Strand/Data/CheckIn{,Review}.swift
python3.12 -I "$tools/feedback.py" "$work/check"
