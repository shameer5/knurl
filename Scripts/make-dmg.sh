#!/bin/bash
# Packs the release app into dist/Knurl-<version>.dmg: the app beside a link to /Applications.
#
#   ./Scripts/make-dmg.sh
#
# Builds dist/Knurl.app first if it is missing. The image is not notarized (that needs a paid Apple
# Developer ID), so Gatekeeper blocks the first open of a downloaded copy; the README says what to do.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

APP="$ROOT/dist/Knurl.app"
if [[ ! -d "$APP" ]]; then "$ROOT/Scripts/build-app.sh"; fi

VERSION="$(plutil -extract CFBundleShortVersionString raw "$APP/Contents/Info.plist")"
DMG="$ROOT/dist/Knurl-$VERSION.dmg"
STAGING="$ROOT/dist/dmg-staging"
trap 'rm -rf "$STAGING"' EXIT

rm -rf "$STAGING"
mkdir "$STAGING"
cp -R "$APP" "$STAGING/"
ln -s /Applications "$STAGING/Applications"
hdiutil create -volname Knurl -srcfolder "$STAGING" -ov -format UDZO "$DMG"
hdiutil verify "$DMG"

echo
echo "Disk image:  $DMG"
echo "Size:        $(du -h "$DMG" | cut -f1 | tr -d ' ')"
echo "Contains:    Knurl.app $VERSION ($(lipo -archs "$APP/Contents/MacOS/Knurl")), not notarized"
