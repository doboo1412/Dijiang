#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
swiftc -parse-as-library Sources/Timing.swift Tests/TimingTests.swift -o "$tmp/clock"
"$tmp/clock"
swiftc -parse-as-library Sources/{Timing,Companion}.swift Tests/CompanionTests.swift -o "$tmp/reminders"
"$tmp/reminders"
if [[ ${1:-} == "--visual" ]]; then
    mkdir -p .test-images
    cp ../dijiang-ark-seedream-5-5/{stand,walk}_0*.png "$tmp/"
    swiftc -parse-as-library Sources/{Timing,Companion,Pet,Views}.swift Tests/VisualTests.swift -o "$tmp/views"
    "$tmp/views" "$PWD/.test-images"
fi
