#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"

if [[ $# -gt 1 || (${1:-} != "" && ${1:-} != "--zip") ]]; then
    echo "用法：$0 [--zip]" >&2
    exit 2
fi

assets="../dijiang-ark-seedream-5-5"
mkdir -p dist
stage=$(mktemp -d "$PWD/dist/.build.XXXXXXXX")
trap 'rm -rf "$stage"' EXIT
app="$stage/帝江.app"
contents="$app/Contents"
mkdir -p "$contents/MacOS" "$contents/Resources"
plutil -lint Info.plist
cp -X Info.plist "$contents/"
cp -X Artwork/AppIcon.icns "$assets"/stand_0{0..3}.png "$assets"/walk_0{0..5}.png "$contents/Resources/"

xcrun --sdk macosx swiftc -O -swift-version 5 -parse-as-library \
    -target "$(uname -m)-apple-macosx13.0" -module-name Dijiang \
    -framework SwiftUI -framework AppKit -framework CoreGraphics -framework ServiceManagement \
    Sources/*.swift -o "$contents/MacOS/Dijiang"

xattr -cr "$app"
codesign --force --sign - --timestamp=none "$app"
codesign --verify --deep --strict --verbose=2 "$app"

if [[ ${1:-} == "--zip" ]]; then
    ditto -c -k --keepParent --norsrc "$app" "$stage/帝江-macOS.zip"
    mv -f "$stage/帝江-macOS.zip" dist/
    echo "已打包 $PWD/dist/帝江-macOS.zip"
fi
# Only replace the previous build after the new copy passes verification.
if [[ -e dist/帝江.app ]]; then
    mv dist/帝江.app "$stage/previous.app"
fi
mv "$app" dist/
echo "已构建 $PWD/dist/帝江.app"
