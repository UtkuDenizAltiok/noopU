#!/bin/bash
# Timing harness for separately instrumented simulator builds. From app/ use a standalone,
# offline SQLite copy. Run build.sh first to compile a separate profile from committed source.
# BACKUP_DB=/path/to/copy.sqlite bash dist/tools/rescore-profile/run.sh <build-name>
# Profiles, inputs and traces are private. Use measurement-review/run.sh for routine checks.
set -euo pipefail
umask 077
: "${BACKUP_DB:?set BACKUP_DB to a standalone copy of the test database}"
name=${1:-prof}
wait_seconds=${WAIT:-75}
[[ "$name" =~ ^[a-zA-Z0-9][a-zA-Z0-9_.-]*$ && "$wait_seconds" =~ ^[0-9]+$ ]] || exit 2
cache="${NOOP_TOOLS_DIR:-$HOME/Library/Caches/noop-handbook}"
products="$cache/builds/$name/Build/Products/Release-iphonesimulator"
app="$products/noopU.app"
if [ ! -d "$app" ]; then app="$products/NOOP.app"; fi
bundle=com.noopapp.noop
test "$(plutil -extract CFBundleIdentifier raw "$app/Info.plist")" = "$bundle"
test "$(plutil -extract DTPlatformName raw "$app/Info.plist")" = iphonesimulator
executable=$(plutil -extract CFBundleExecutable raw "$app/Info.plist")
case "$executable" in
    noopU) LC_ALL=C grep -aFq -- '--profile-rescore' "$app/$executable" ;;
    NOOP|"NOOP Staging") LC_ALL=C grep -aFq -- 'PROF: pass' "$app/$executable" ;;
    *) exit 2 ;;
esac
python3.12 -I - "$BACKUP_DB" <<'PY'
from pathlib import Path
import sys
db = Path(sys.argv[1])
if not db.is_file() or db.is_symlink() or any(Path(str(db) + suffix).exists() for suffix in ("-shm", "-wal", "-journal")):
    raise SystemExit("Use an offline standalone copy")
with db.open("rb") as f:
    if f.read(16) != b"SQLite format 3\0":
        raise SystemExit("Expected an SQLite backup copy")
PY
sim=$(xcrun simctl create "noopU profiling $$" com.apple.CoreSimulator.SimDeviceType.iPhone-17e)
[[ "$sim" =~ ^[a-fA-F0-9]{8}-[a-fA-F0-9]{4}-[a-fA-F0-9]{4}-[a-fA-F0-9]{4}-[a-fA-F0-9]{12}$ ]] || exit 1
cleanup() {
    xcrun simctl shutdown "$sim" >/dev/null 2>&1 || true
    xcrun simctl delete "$sim"
}
trap cleanup EXIT
xcrun simctl bootstatus "$sim" -b >/dev/null
xcrun simctl install "$sim" "$app"
container=$(xcrun simctl get_app_container "$sim" "$bundle" data)
python3.12 -I - "$BACKUP_DB" "$container" "$sim" <<'PY'
from pathlib import Path
import shutil
import sys
source, folder, device = sys.argv[1:]
container = Path(folder).resolve(strict=True)
if container.parent.parts[-5:] != (device, "data", "Containers", "Data", "Application"):
    raise SystemExit("Unexpected simulator container")
folder = container / "Library/Application Support/OpenWhoop"
if folder.resolve() != folder:
    raise SystemExit("Unexpected link inside simulator container")
folder.mkdir(parents=True, exist_ok=True)
if any(folder.glob("whoop.sqlite*")):
    raise SystemExit("Refusing to replace existing simulator data")
with Path(source).open("rb") as incoming, (folder / "whoop.sqlite").open("xb") as dest:
    shutil.copyfileobj(incoming, dest)
PY
start=$(date "+%Y-%m-%d %H:%M:%S")
xcrun simctl launch "$sim" "$bundle" --profile-rescore >/dev/null
sleep "$wait_seconds"
xcrun simctl spawn "$sim" log show --start "$start" --style compact \
    --predicate "process == \"$executable\" AND eventMessage CONTAINS \"PROF\"" \
    | sed -E 's/^([0-9-]+ [0-9:.]+).*\(Foundation\) /\1 /;s/PROF: inserted .* under .*/PROF: inserted samples/' \
    | grep -E "PROF: |re-score: (trigger|done|cost)|analyzeRecent (cost|dayCache|postLoop|storeProbes|windows|stepsMotion)|sleep-detect|Dedup" \
    | cut -c1-260
