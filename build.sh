#!/bin/zsh
set -eu
cd "$(dirname "$0")"
dest="${1:-$PWD/.build}"
app="$dest/雾灯查.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" .build/modules
cp -X Info.plist "$app/Contents/"
cp -X Tools/Artwork/Detective.png Resources/* "$app/Contents/Resources/"
swiftc -swift-version 5 -O -whole-module-optimization -module-cache-path "$PWD/.build/modules" -parse-as-library -target arm64-apple-macos14.0 Sources/*.swift Tests/*.swift -o "$app/Contents/MacOS/雾灯查"
plutil -lint "$app/Contents/Info.plist"
codesign --force --sign - --identifier app.wudengcha.mac "$app"
codesign --verify --deep --strict "$app"
