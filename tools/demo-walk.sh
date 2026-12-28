#!/usr/bin/env bash
# Capture first use, Today, Sleep, Trends and the morning sheet on a disposable phone.
# Run from app/ after verify.sh. Inspect the PNGs. Launch success alone cannot tell if a screen is legible.
set -euo pipefail
device=${1:-iPhone-17e}
appearance=${2:-light}
case "$appearance" in light|dark) ;; *) echo "Use light or dark" >&2; exit 2 ;; esac
cache="${NOOP_TOOLS_DIR:-$HOME/Library/Caches/noop-handbook}"
app="$cache/verify/derived/ios/Build/Products/Debug-iphonesimulator/noopU.app"
[ -f "$app/Info.plist" ] || { echo "Run verify.sh to build the iOS simulator app" >&2; exit 1; }
bundle=$(plutil -extract CFBundleIdentifier raw "$app/Info.plist")
[ "$bundle" = com.noopapp.noop ] && [ "$(plutil -extract DTPlatformName raw "$app/Info.plist")" = iphonesimulator ] || exit 1
export NOOP_SHOTS
NOOP_SHOTS=$(mktemp -d "$cache/demo-walk.XXXXXXXX")
echo "Screens for $device ($appearance) in $NOOP_SHOTS"
tools=$(cd "$(dirname "$0")" && pwd)
swiftc "$tools/demo-frame.swift" -o "$NOOP_SHOTS/demo-frame"
sim=$(xcrun simctl create "noopU demo $(basename "$NOOP_SHOTS")" "com.apple.CoreSimulator.SimDeviceType.$device")
[[ "$sim" =~ ^[A-Fa-f0-9-]{36}$ ]] || exit 1
cleanup() {
  xcrun simctl shutdown "$sim" >/dev/null 2>&1 || true
  xcrun simctl delete "$sim"
}
trap cleanup EXIT
export NOOP_SIM="$sim"
xcrun simctl bootstatus "$sim" -b > "$NOOP_SHOTS/boot.log"
xcrun simctl ui "$sim" appearance "$appearance"
xcrun simctl install "$sim" "$app"
if [ "${NOOP_GALLERY:-0}" = 1 ]; then
  # Only on the temporary device. The app still runs its real views against demo rows.
  # Match the simulated local hour to the greeting when taking release screenshots.
  local_hour=$(date +%H)
  if [ -n "${SIMCTL_CHILD_TZ:-}" ]; then local_hour=$(TZ="$SIMCTL_CHILD_TZ" date +%H); fi
  xcrun simctl status_bar "$sim" override --time "${NOOP_DEMO_CLOCK:-$local_hour:41}" --dataNetwork wifi \
    --wifiMode active --wifiBars 3 --cellularMode active --cellularBars 4 \
    --batteryState charged --batteryLevel 100 --operatorName ""
  mkdir "$NOOP_SHOTS/native"
fi
launch() {
  xcrun simctl launch --terminate-running-process "$sim" "$bundle" --demo-seed -noop.simpleMode YES "$@"
}
shoot() {
  local delay previous="$NOOP_SHOTS/previous.png" current="$NOOP_SHOTS/$1.png"
  bash "$tools/sim-shot.sh" "$1" "${NOOP_DEMO_WAIT:-8}" >/dev/null
  for delay in 3 4 6 10 15; do
    mv "$current" "$previous"
    bash "$tools/sim-shot.sh" "$1" "$delay" >/dev/null
    if "$NOOP_SHOTS/demo-frame" "$current" "$previous"; then
      rm -f "$previous"
      if [ "${NOOP_GALLERY:-0}" = 1 ]; then
        xcrun simctl io "$sim" screenshot "$NOOP_SHOTS/native/$1.png" >/dev/null 2>&1
      fi
      echo "$current"
      return 0
    fi
    echo "$1 is empty or still changing" >&2
  done
  echo "Inspect $NOOP_SHOTS/$1.png before proceeding" >&2
  return 1
}
launch -checkIn.enabled NO
sleep 45
# Refresh the six published screens on disposable phones. Limit launches to the selected theme.
if [ "${NOOP_GALLERY:-0}" = 1 ] && [ "${NOOP_RELEASE_SHOTS:-0}" = 1 ]; then
  if [ "$appearance" = light ]; then
    launch -noop.simpleWelcomeSeen YES -checkIn.enabled NO
    shoot today
    launch -noop.simpleWelcomeSeen YES -checkIn.enabled NO --demo-screen health
    shoot health
  else
    launch -noop.simpleWelcomeSeen YES -checkIn.enabled NO --demo-open-score charge
    # The sheet opens only after Today has loaded. The first two images can both
    # belong to Today when a simulator is busy. Leave time for the navigation.
    NOOP_DEMO_WAIT="${NOOP_DETAIL_WAIT:-28}" shoot charge
    if [ "${NOOP_CHARGE_ONLY:-0}" = 1 ]; then exit 0; fi
    for screen in sleep trends stress; do
      launch -noop.simpleWelcomeSeen YES -checkIn.enabled NO --demo-screen "$screen"
      shoot "$screen"
    done
  fi
  exit 0
fi
if [ "${NOOP_CHECK_CHARTS:-0}" = 1 ]; then
  for screen in duration workouts; do
    launch -noop.simpleWelcomeSeen YES -checkIn.enabled NO --demo-screen "$screen"
    shoot "$screen"
  done
  launch -noop.simpleWelcomeSeen YES -checkIn.enabled NO --demo-screen stress --demo-daytime-only
  shoot stress-daytime
  for screen in workouts stress; do
    xcrun simctl launch --terminate-running-process "$sim" "$bundle" --demo-seed \
      -noop.simpleMode NO -noop.simpleWelcomeSeen YES -checkIn.enabled NO --demo-screen "$screen"
    shoot "$screen-full"
  done
  exit 0
fi
launch -checkIn.enabled NO
shoot welcome
launch -noop.simpleWelcomeSeen YES -checkIn.enabled NO
shoot today
if [ "${NOOP_TODAY_ONLY:-0}" = 1 ]; then exit 0; fi
if [ "${NOOP_DAY_GUIDE:-0}" = 1 ]; then
  launch -noop.simpleWelcomeSeen YES -checkIn.enabled NO --demo-day-guide
  shoot day-guide
fi
for screen in sleep trends; do
  launch -noop.simpleWelcomeSeen YES -checkIn.enabled NO --demo-screen "$screen"
  shoot "$screen"
done
# Time of day can gate this sheet. Confirm which screen actually appeared.
launch -noop.simpleWelcomeSeen YES -checkIn.enabled YES
shoot check
if [ "${NOOP_GALLERY:-0}" = 1 ]; then
  for score in charge effort rest; do
    launch -noop.simpleWelcomeSeen YES -checkIn.enabled NO --demo-open-score "$score"
    shoot "$score"
  done
  for screen in health stress settings; do
    launch -noop.simpleWelcomeSeen YES -checkIn.enabled NO --demo-screen "$screen"
    shoot "$screen"
  done
fi
