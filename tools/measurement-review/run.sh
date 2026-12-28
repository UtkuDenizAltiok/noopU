#!/bin/bash
# Run once from app/. Use generated records only, without a paired device or a personal store.
set -euo pipefail
tools=$(cd "$(dirname "$0")" && pwd)
work=$(mktemp -d "${TMPDIR:-/tmp}/noopu-review.XXXXXXXX")
trap 'rm -rf "$work"' EXIT
test -f project.yml
bash "$tools/../night-lab/run.sh" --demo --count 6
bash "$tools/compile.sh" cleaning "$work/cleaning"
"$work/cleaning" | tee "$work/cleaning.log"
grep -qx '59049 fc6391cd94e61805' "$work/cleaning.log"
python3.12 -I "$tools/diagnostics.py" "$work/cleaning"
bash "$tools/feedback.sh"
swift "$tools/labels.swift"
for mode in coverage replacement split-recovery; do
    echo "Step $mode"
    bash "$tools/../step-window/run.sh" "--$mode"
done
for check in queries reading-days rollover; do
    echo "Reference $check"
    python3.12 -I "$tools/$check.py"
done
for check in oracle rollover week-oracle sleep-window workout-calendar tenths morning-stress rest-carry; do
    echo "Compare $check"
    bash "$tools/$check.sh"
done
bash "$tools/compile.sh" split-sleep "$work/split-sleep"
python3.12 -I "$tools/split-sleep.py" "$work/split-sleep"
bash "$tools/compile.sh" effort "$work/effort" Strand/Data/Units.swift
"$work/effort"
bash "$tools/compile.sh" workout "$work/workout" -D INCREMENTAL
"$work/workout" > "$work/updates"
cat "$work/updates"
grep -q '^7200 edwards 4b84d2a65daa6a9e ' "$work/updates"
grep -q '^7200 banister efe29b7e9b622f55 ' "$work/updates"
bash "$tools/compile.sh" session "$work/session"
"$work/session"
echo "Measurement review passed"
