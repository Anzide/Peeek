#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
: "${SIGN_IDENTITY:?Set SIGN_IDENTITY to the local signing identity used to build the app}"
app=build.noindex/ScreenTest/WordLens.app
trap 'if [[ -d "$app" ]]; then mv "$app" "build.noindex/ScreenTest/test-$(date +%s).bundle"; fi' EXIT
mkdir -p "$app/Contents/MacOS"
cp Support/Info.plist "$app/Contents/"
swiftc -O -module-cache-path build.noindex/Modules Sources/{Recognition,Popup,Hold}.swift Tests/Screen/main.swift -o "$app/Contents/MacOS/WordLens"
codesign --force --options runtime --timestamp=none --sign "$SIGN_IDENTITY" "$app"
echo pending >build.noindex/ScreenTest/result.txt
open -n -W "$app"
cat build.noindex/ScreenTest/result.txt
grep -q 'PASS: captured curiosity' build.noindex/ScreenTest/result.txt

grep -q "PASS: hold fired once" build.noindex/ScreenTest/result.txt
grep -q "PASS: app scan" build.noindex/ScreenTest/result.txt
grep -q "PASS: definition window" build.noindex/ScreenTest/result.txt
