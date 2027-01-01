#!/usr/bin/env bash
# Run from app/ after building the current simulator app. Only a new, disposable phone is used.
set -euo pipefail
cache="$HOME/Library/Caches/noop-handbook"
current="$cache/verify/derived/ios/Build/Products/Debug-iphonesimulator/noopU.app"
bundle=com.noopapp.noop
test -f "$current/Info.plist"
# Check the expected build against committed source, independently of the installed app and report.
target=$(git show HEAD:project.yml | sed -n 's/^ *CURRENT_PROJECT_VERSION: "\([0-9][0-9]*\)"$/\1/p')
[[ "$target" =~ ^[0-9]+$ ]]
test "$(plutil -extract CFBundleVersion raw "$current/Info.plist")" = "$target"
test "$(plutil -extract CFBundleIdentifier raw "$current/Info.plist")" = "$bundle"
test "$(plutil -extract DTPlatformName raw "$current/Info.plist")" = iphonesimulator
test "$(plutil -extract CFBundleDisplayName raw "$current/Info.plist")" = noopU
# The original path exercises the rename. --review also checks old diary answers.
case "$*" in
  "") prior=$(git rev-parse --verify '8b9b938c1^{commit}'); oldname=NOOP; number=448 ;;
  --review) prior=$(git rev-parse --verify '766bf566e^{commit}'); oldname=noopU; number=454 ;;
  *) echo "Use demo-upgrade.sh [--review]" >&2; exit 2 ;;
esac
test "$target" -gt "$number"
out=$(mktemp -d "$cache/demo-upgrade.XXXXXXXX")
echo "Upgrade logs in $out"
temp=$(mktemp -d "$out/temporary.XXXXXXXX")
sim=""
clean() {
  if [[ "$sim" =~ ^[A-Fa-f0-9-]{36}$ ]]; then
    xcrun simctl shutdown "$sim" >/dev/null 2>&1 || true
    xcrun simctl delete "$sim"
  fi
  rm -rf "$temp"
}
trap clean EXIT
# Use only committed reference source.
mkdir "$temp/old"
git archive "$prior" | tar -x -C "$temp/old"
(
  cd "$temp/old"
  xcodegen generate
  xcodebuild -project Strand.xcodeproj -scheme NOOPiOS -configuration Debug \
    -destination 'generic/platform=iOS Simulator' -derivedDataPath "$temp/derived" \
    -jobs 4 ARCHS=arm64 CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO build
) > "$out/previous.log" 2>&1
old="$temp/derived/Build/Products/Debug-iphonesimulator/$oldname.app"
test "$(plutil -extract CFBundleIdentifier raw "$old/Info.plist")" = "$bundle"
test "$(plutil -extract CFBundleVersion raw "$old/Info.plist")" = "$number"
device=iPhone-17e
if [ "$*" = --review ]; then device=iPhone-SE-3rd-generation; fi
sim=$(xcrun simctl create "noopU upgrade $(basename "$out")" "com.apple.CoreSimulator.SimDeviceType.$device")
[[ "$sim" =~ ^[A-Fa-f0-9-]{36}$ ]]
xcrun simctl bootstatus "$sim" -b > "$out/boot.log"
xcrun simctl install "$sim" "$old"
launch() {
  xcrun simctl launch --terminate-running-process "$sim" "$bundle" --demo-seed \
    -noop.simpleMode YES -noop.simpleWelcomeSeen YES -checkIn.enabled NO
}
snapshot() {
  local dir
  dir=$(xcrun simctl get_app_container "$sim" "$bundle" data)
  [[ "$dir" == *"/$sim/data/Containers/Data/Application/"* ]]
  python3.12 -I - "$dir" <<'PY'
from pathlib import Path
import hashlib, sqlite3, sys
file = Path(sys.argv[1]) / "Library/Application Support/OpenWhoop/whoop.sqlite"
with sqlite3.connect(file.as_uri()+"?mode=ro",uri=True) as db:
    assert db.execute("PRAGMA quick_check").fetchone()==("ok",)
    found = 0
    for name in ("dailyMetric", "metricSeries", "sleepSession", "workout", "journal", "appleDaily"):
        if not db.execute("SELECT 1 FROM sqlite_master WHERE type='table' AND name=?", (name,)).fetchone():
            continue
        rows = sorted(repr(t) for t in db.execute(f"SELECT * FROM {name}"))
        if name == "dailyMetric":
            assert len(rows) >= 120
        if rows:
            print(name, len(rows), hashlib.sha256("\n".join(rows).encode()).hexdigest())
            found += 1
    assert found >= 3
PY
}
launch
sleep 45
xcrun simctl terminate "$sim" "$bundle"
if [ "$*" = --review ]; then
  python3.12 -I dist/tools/demo-review.py seed "$sim" legacy "$number"
fi
snapshot > "$out/before"
xcrun simctl install "$sim" "$current"
snapshot > "$out/installed"
cmp "$out/before" "$out/installed"
app=$(xcrun simctl get_app_container "$sim" "$bundle" app)
test "$(plutil -extract CFBundleDisplayName raw "$app/Info.plist")" = noopU
test -d "$app/PlugIns/NOOPWidgets.appex"
launch
sleep 16
xcrun simctl io "$sim" screenshot "$out/upgraded.png" >/dev/null 2>&1
xcrun simctl terminate "$sim" "$bundle"
snapshot > "$out/reopened"
cmp "$out/before" "$out/reopened"
cut -d' ' -f1,2 "$out/reopened"
echo "Same synthetic data before installation, after installation and after launch"
if [ "$*" = --review ]; then
  test "$(plutil -extract CFBundleVersion raw "$app/Info.plist")" = "$target"
  # Add a preview route only in this throwaway copy of the current simulator sources.
  # The upgrade above used the unmodified app. No test route is shipped.
  git archive HEAD | tar -x -C "$temp/old"
  python3.12 -I dist/tools/demo-review.py route "$temp/old"
  (
    cd "$temp/old"
    xcodegen generate
    xcodebuild -project Strand.xcodeproj -scheme NOOPiOS -configuration Debug \
      -destination 'generic/platform=iOS Simulator' -derivedDataPath "$temp/derived" \
      -jobs 4 ARCHS=arm64 CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO build
  ) > "$out/review.log" 2>&1
  test "$(plutil -extract CFBundleVersion raw "$old/Info.plist")" = "$target"
  xcrun simctl install "$sim" "$old"
  python3.12 -I dist/tools/demo-review.py seed "$sim" current "$target"
  for setting in "en light --sample-archive" "de dark" "en dark --bottom"; do
    lang=$(echo "$setting" | cut -d' ' -f1)
    theme=$(echo "$setting" | cut -d' ' -f2)
    xcrun simctl ui "$sim" appearance "$theme"
    xcrun simctl launch --terminate-running-process "$sim" "$bundle" --demo-seed \
      -noop.simpleMode YES -noop.simpleWelcomeSeen YES -checkIn.enabled YES -theme.appearance "$theme" \
      -AppleLanguages "($lang)" --demo-screen review $(echo "$setting" | cut -d' ' -f3)
    sleep 12
    xcrun simctl io "$sim" screenshot "$out/review-$lang-$theme.png" >/dev/null 2>&1
    if [ "$theme" = light ]; then
      dir=$(xcrun simctl get_app_container "$sim" "$bundle" data)
      [[ "$dir" == *"/$sim/data/Containers/Data/Application/"* ]]
      for n in {1..30}; do
        if test -s "$dir/Documents/fixture.zip" || test -s "$dir/Documents/error.txt"; then break; fi
        sleep 1
      done
      if test -s "$dir/Documents/error.txt"; then cat "$dir/Documents/error.txt" >&2; exit 1; fi
      cp "$dir/Documents/protection.txt" "$out/protection.txt"
      verdict=$(cat "$out/protection.txt")
      echo "Simulator archive protection: $verdict"
      [[ "$verdict" = "file and directory match" || "$verdict" = "attributes unavailable" ]]
      cp "$dir/Documents/fixture.zip" "$out/fixture.zip"
      unzip -tq "$out/fixture.zip"
      python3.12 -I dist/tools/demo-review.py verify "$out" "$target"
    fi
  done
fi
