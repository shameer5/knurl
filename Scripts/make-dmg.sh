#!/bin/bash
# Packs the release app into dist/Knurl-<version>.dmg: the app beside a link to /Applications.
#
#   ./Scripts/make-dmg.sh               builds the release app and packs it
#   ./Scripts/make-dmg.sh --universal   the same, with arm64 + x86_64 in one binary
#
# Only an app that this run built is packed. If dist/Knurl.app is already there the script stops: an app it
# did not build could be an older version, a dev build under the release's name, or one signed as no release
# is, and no set of checks on it would be complete. The image is not notarized (that needs a paid Apple
# Developer ID), so Gatekeeper blocks the first open of a downloaded copy; the README says what to do.
#
#   SIGN_ID     code-signing identity for the app inside. Default "-" (ad-hoc), whatever the keychain holds:
#               the certificate build-app.sh picks up for your own builds names its maker in every copy.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

if [[ $# -gt 1 || ( $# -eq 1 && "$1" != "--universal" ) ]]; then
    echo "usage: ./Scripts/make-dmg.sh [--universal]" >&2
    exit 2
fi

APP="$ROOT/dist/Knurl.app"
if [[ -e "$APP" || -L "$APP" ]]; then
    echo "make-dmg: $APP is already there, and only an app that this run built is packed." >&2
    echo "make-dmg: remove it and run this again. Nothing was packed." >&2
    exit 1
fi
SIGN_ID="${SIGN_ID:--}" "$ROOT/Scripts/build-app.sh" ${1:+"$1"}
SIGNER="$(codesign --display --verbose=2 "$APP" 2>&1 | sed -n 's/^Authority=//p' | sed -n 1p)"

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
echo "Signed:      ${SIGNER:-ad-hoc}"
# The update check reads the version out of the tag, so the release has to carry exactly this one.
echo "Tag:         v$VERSION"
