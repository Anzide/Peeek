#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
app=build/WordLens.app
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" build/WordLens.iconset
# ARCHS="arm64 x86_64" builds for Apple silicon and Intel.
slices=()
for arch in ${ARCHS:-$(uname -m)}; do
    swiftc -O -whole-module-optimization -target "$arch-apple-macosx26.0" -module-cache-path build/Modules Sources/*.swift -o "build/WordLens-$arch"
    slices+=("build/WordLens-$arch")
done
lipo -create "${slices[@]}" -output "$app/Contents/MacOS/WordLens"
cp Support/Info.plist "$app/Contents/"
plutil -lint Support/*.lproj/*.strings
cp -R Support/*.lproj "$app/Contents/Resources/"
plutil -lint "$app/Contents/Info.plist"
swift -module-cache-path build/Modules Support/Icon.swift
iconutil -c icns build/WordLens.iconset -o "$app/Contents/Resources/WordLens.icns"
codesign --force --options runtime --timestamp=none --sign "${SIGN_IDENTITY:--}" "$app"
codesign --verify --strict --verbose "$app"
