#!/bin/bash
# Builds the universal app and packs it as build/WordLens.dmg.
set -euo pipefail
cd "$(dirname "$0")"
rm -f build/certificate*
ARCHS="arm64 x86_64" ./build.sh
# The signing certificate is readable in the app, so it must not carry an email address.
if codesign -d --extract-certificates=build/certificate build/WordLens.app 2>/dev/null && [[ -f build/certificate0 ]]; then
    if openssl x509 -inform der -in build/certificate0 -noout -subject | grep -q '@'; then
        echo "The signing certificate contains an email address." >&2
        exit 1
    fi
fi
folder=$(mktemp -d build/dmg.XXXXXX)
ditto build/WordLens.app "$folder/WordLens.app"
ln -s /Applications "$folder/Applications"
hdiutil create -volname WordLens -srcfolder "$folder" -fs HFS+ -format UDZO -ov "build/WordLens.dmg"
hdiutil verify "build/WordLens.dmg"
shasum -a 256 "build/WordLens.dmg"
