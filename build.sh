#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
app=build/WordLens.app
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" build/WordLens.iconset
swiftc -O -whole-module-optimization -target "$(uname -m)-apple-macosx26.0" -module-cache-path build/Modules Sources/*.swift -o "$app/Contents/MacOS/WordLens"
cp Support/Info.plist "$app/Contents/"
plutil -lint Support/*.lproj/*.strings
cp -R Support/*.lproj "$app/Contents/Resources/"
plutil -lint "$app/Contents/Info.plist"
swift -module-cache-path build/Modules Support/Icon.swift
iconutil -c icns build/WordLens.iconset -o "$app/Contents/Resources/WordLens.icns"
codesign --force --options runtime --timestamp=none --sign "${SIGN_IDENTITY:--}" "$app"
codesign --verify --strict --verbose "$app"
