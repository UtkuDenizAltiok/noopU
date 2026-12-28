#!/bin/bash
# From app/. Compile a simulator-only profiling copy of the last committed source.
# No app checkout files are changed. This command neither boots a device nor opens a store.
set -euo pipefail
umask 077
tools=$(cd "$(dirname "$0")" && pwd)
cache="${NOOP_TOOLS_DIR:-$HOME/Library/Caches/noop-handbook}"
test -f project.yml
revision=$(git rev-parse --verify 'HEAD^{commit}')
mkdir -p "$cache/builds"
scratch=$(mktemp -d "$cache/builds/temporary.XXXXXXXX")
trap 'rm -rf "$scratch"' EXIT
mkdir "$scratch/source"
git archive "$revision" | tar -xf - -C "$scratch/source"
(
    cd "$scratch/source"
    git apply --check "$tools/prof.patch"
    git apply "$tools/prof.patch"
    xcodegen generate
    xcodebuild -project Strand.xcodeproj -scheme NOOPiOS -configuration Release \
        -destination 'generic/platform=iOS Simulator' -derivedDataPath "$scratch/derived" \
        -jobs 3 CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO ARCHS="$(uname -m)" \
        'SWIFT_ACTIVE_COMPILATION_CONDITIONS=$(inherited) NOOP_PROFILE_RESCORE' build
)
path=Build/Products/Release-iphonesimulator
app="$scratch/derived/$path/noopU.app"
test "$(plutil -extract DTPlatformName raw "$app/Info.plist")" = iphonesimulator
test "$(plutil -extract CFBundleIdentifier raw "$app/Info.plist")" = com.noopapp.noop
LC_ALL=C grep -aFq -- '--profile-rescore' "$app/noopU"
profile=$(mktemp -d "$cache/builds/replay.XXXXXXXX")
mkdir -p "$profile/$path"
mv "$app" "$profile/$path/"
printf '%s\n' "$revision" > "$profile/revision"
printf 'Profile build %s from %s\n' "$(basename "$profile")" "$revision"
