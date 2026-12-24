#!/bin/bash
# Packs the release app into dist/Knurl-<version>.dmg: the app beside a link to /Applications.
#
#   ./Scripts/make-dmg.sh
#
# Builds dist/Knurl.app first if it is missing. The image is not notarized (that needs a paid Apple
# Developer ID), so Gatekeeper blocks the first open of a downloaded copy; the README says what to do.
#
#   SIGN_ID     code-signing identity for the app inside. Default "-" (ad-hoc), whatever the keychain holds:
#               the certificate build-app.sh picks up for your own builds names its maker in every copy.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

APP="$ROOT/dist/Knurl.app"
if [[ ! -d "$APP" ]]; then SIGN_ID="${SIGN_ID:--}" "$ROOT/Scripts/build-app.sh"; fi

# An app that was already there may have been built for yourself, and signed with your own certificate.
SIGNER="$(codesign --display --verbose=2 "$APP" 2>&1 | sed -n 's/^Authority=//p' | sed -n 1p)"
if [[ -n "$SIGNER" && "${SIGN_ID:--}" == "-" ]]; then
    echo "make-dmg: $APP is signed with \"$SIGNER\", and a release is ad-hoc unless SIGN_ID names an identity." >&2
    echo "make-dmg: remove it and run this again, or set SIGN_ID. Nothing was packed." >&2
    exit 1
fi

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
