#!/bin/bash
# Generate the release project with the same verified tool on Intel and Apple silicon.
# The Intel runner can spend more than ten minutes compiling Homebrew's formula.
set -euo pipefail
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
version=2.49.1
sha=85a9fc411a8d0c1679093b9cd56f6cc4d6b360758eb8a0819cc730e10730f63b
url="https://github.com/yonaskolb/XcodeGen/releases/download/$version/xcodegen.zip"
curl --fail --silent --show-error --location --proto '=https' --retry 3 --max-time 120 \
    --output "$work/xcodegen.zip" "$url"
(cd "$work" && printf '%s  xcodegen.zip\n' "$sha" | shasum -a 256 -c -)
unzip -q "$work/xcodegen.zip" -d "$work"
bin="$work/xcodegen/bin/xcodegen"
test "$("$bin" --version)" = "Version: $version"
"$bin" generate
