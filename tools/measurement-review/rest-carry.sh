#!/bin/bash
# Pull only the production carry functions into an optimized, standalone executable.
set -euo pipefail
tool=$(dirname "$0")
temp=$(mktemp -d "${TMPDIR:-/tmp}/noopu-rest.XXXXXXXX")
trap 'rm -rf "$temp"' EXIT
{
    echo 'import Foundation'
    echo 'enum TodayView {'
    sed -n '/^    static let carryFreshnessDays = /,/^    static func freshRestScore(/p' Strand/Screens/TodayView.swift
    sed -n '/^    static func freshRestScore(/,/^    }$/ { /static func freshRestScore(/!p; }' Strand/Screens/TodayView.swift
    echo '}'
    sed -n '/^    func testCarryMatrix()/,/^    }$/ { /func testCarryMatrix()/d; /XCTAssert/d; /^    }$/d; p; }' StrandTests/RestFreshnessTests.swift
    echo 'print(count, digest)'
} > "$temp/main.swift"
swiftc -O "$temp/main.swift" -o "$temp/check"
"$temp/check" > "$temp/swift"
python3.12 -I "$tool/rest-carry.py" > "$temp/python"
diff -u "$temp/python" "$temp/swift"
cat "$temp/swift"
