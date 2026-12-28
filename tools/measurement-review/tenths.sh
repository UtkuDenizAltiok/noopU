#!/bin/bash
# Compare Swift compiled with optimization to integer-only expected output, with and without a sign.
set -euo pipefail
tool=$(dirname "$0")
repo=Packages/StrandAnalytics
temp=$(mktemp -d "${TMPDIR:-/tmp}/noopu-precision.XXXXXXXX")
trap 'rm -rf "$temp"' EXIT
{
    echo 'import Foundation'
    sed -n '/^private func readingDigest()/,/^}/p' "$repo/Tests/StrandAnalyticsTests/ReadingNumberTests.swift"
    echo 'let (n, digest) = readingDigest()'
    echo 'print(n, String(digest, radix: 16))'
} > "$temp/main.swift"
swiftc -O "$repo/Sources/StrandAnalytics/ReadingNumber.swift" "$temp/main.swift" -o "$temp/read"
"$temp/read" > "$temp/swift"
python3.12 -I "$tool/tenths.py" > "$temp/python"
diff -u "$temp/python" "$temp/swift"
cat "$temp/swift"
