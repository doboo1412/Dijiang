#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
id="local.doboo.DijiangTest.$(uuidgen)"
app="$tmp/LaunchTest.app"
ditto dist/帝江.app "$app"
/usr/bin/plutil -replace CFBundleIdentifier -string "$id" "$app/Contents/Info.plist"
codesign --force --sign - --timestamp=none "$app"
swiftc -parse-as-library Sources/{Timing,Companion}.swift Tests/LaunchTest.swift -o "$tmp/verify"
"$tmp/verify" "$app/Contents/MacOS/Dijiang" "$id"
