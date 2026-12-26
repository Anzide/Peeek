#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
# Spotlight skips folders named .noindex, so the build does not appear as a second WordLens.
app=build.noindex/WordLens.app
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" build.noindex/WordLens.iconset
# ARCHS="arm64 x86_64" builds for Apple silicon and Intel.
slices=()
for arch in ${ARCHS:-$(uname -m)}; do
    swiftc -O -whole-module-optimization -target "$arch-apple-macosx26.0" -module-cache-path build.noindex/Modules Sources/*.swift -o "build.noindex/WordLens-$arch"
    slices+=("build.noindex/WordLens-$arch")
done
lipo -create "${slices[@]}" -output "$app/Contents/MacOS/WordLens"
cp Support/Info.plist "$app/Contents/"
plutil -lint Support/*.lproj/*.strings
cp -R Support/*.lproj "$app/Contents/Resources/"
plutil -lint "$app/Contents/Info.plist"
swift -module-cache-path build.noindex/Modules Support/Icon.swift
iconutil -c icns build.noindex/WordLens.iconset -o "$app/Contents/Resources/WordLens.icns"
codesign --force --options runtime --timestamp=none --sign "${SIGN_IDENTITY:--}" "$app"
codesign --verify --strict --verbose "$app"
