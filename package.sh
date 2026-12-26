#!/bin/bash
# Builds the universal app and packs it as build.noindex/WordLens.dmg.
set -euo pipefail
cd "$(dirname "$0")"
rm -f build.noindex/certificate*
ARCHS="arm64 x86_64" ./build.sh
# The signing certificate is readable in the app, so it must not carry an email address.
if codesign -d --extract-certificates=build.noindex/certificate build.noindex/WordLens.app 2>/dev/null && [[ -f build.noindex/certificate0 ]]; then
    if openssl x509 -inform der -in build.noindex/certificate0 -noout -subject | grep -q '@'; then
        echo "The signing certificate contains an email address." >&2
        exit 1
    fi
fi
folder=$(mktemp -d build.noindex/dmg.XXXXXX)
trap 'rm -rf "$folder"' EXIT
ditto build.noindex/WordLens.app "$folder/WordLens.app"
ln -s /Applications "$folder/Applications"
hdiutil create -volname WordLens -srcfolder "$folder" -fs HFS+ -format UDZO -ov "build.noindex/WordLens.dmg"
hdiutil verify "build.noindex/WordLens.dmg"
shasum -a 256 "build.noindex/WordLens.dmg"
